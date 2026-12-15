-- Sparkrun server setup for Supabase.
-- Paste all of this into your Supabase project's SQL Editor and click Run.
-- It is safe to run again later: it only adds what is missing and refreshes the functions.
--
-- What it makes:
--   profiles  one row per runner: the name on the board and the plan (free or pro)
--   runs      every run; the score is added up here on the server, not sent by the phone
--   pickups   which sparks and orbs each runner has collected, and when, so the respawn
--             timer (12 hours on Free, 3 minutes on Pro) is checked on the server
-- The phone can only read its own rows. Every change goes through the functions below.

create table if not exists public.profiles (
  id uuid primary key references auth.users (id) on delete cascade,
  name text not null default 'Runner' check (char_length(name) between 1 and 20),
  plan text not null default 'free' check (plan in ('free', 'pro')),
  created_at timestamptz not null default now()
);

create table if not exists public.runs (
  id bigint generated always as identity primary key,
  user_id uuid not null references auth.users (id) on delete cascade,
  status text not null default 'open' check (status in ('open', 'done')),
  score integer not null default 0,
  sparks integer not null default 0,
  km numeric(7, 2) not null default 0,
  ms bigint not null default 0,
  is_test boolean not null default false,  -- run used Test mode (tap to move)
  hidden boolean not null default false,   -- test or implausibly fast: only its owner sees it
  last_orb_at timestamptz,
  last_catch_at timestamptz,
  started_at timestamptz not null default now(),
  finished_at timestamptz
);
create index if not exists runs_board_idx on public.runs (finished_at desc) where status = 'done';
create index if not exists runs_user_idx on public.runs (user_id, status);

create table if not exists public.pickups (
  user_id uuid not null references auth.users (id) on delete cascade,
  spark_id text not null check (char_length(spark_id) <= 64),
  orb boolean not null default false,
  collected_at timestamptz not null default now(),
  primary key (user_id, spark_id)
);

alter table public.profiles enable row level security;
alter table public.runs enable row level security;
alter table public.pickups enable row level security;

drop policy if exists "read own profile" on public.profiles;
create policy "read own profile" on public.profiles for select to authenticated using (id = (select auth.uid()));
drop policy if exists "read own runs" on public.runs;
create policy "read own runs" on public.runs for select to authenticated using (user_id = (select auth.uid()));
drop policy if exists "read own pickups" on public.pickups;
create policy "read own pickups" on public.pickups for select to authenticated using (user_id = (select auth.uid()));

-- A profile is made for every new account, named from the name the runner typed in the game.
create or replace function public.handle_new_user() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  insert into public.profiles (id, name)
  values (new.id, coalesce(nullif(left(trim(new.raw_user_meta_data ->> 'name'), 20), ''), 'Runner'))
  on conflict (id) do nothing;
  return new;
end $$;
drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created after insert on auth.users
  for each row execute function public.handle_new_user();

-- Change your name or plan; pass null to keep a value. Returns your profile.
-- The plan switch is a preview. When app store billing is added, the plan will be set
-- by the billing server instead, and p_plan will be removed from here.
create or replace function public.set_profile(p_name text default null, p_plan text default null)
returns public.profiles
language plpgsql security definer set search_path = public as $$
declare
  uid uuid := auth.uid();
  n text := nullif(left(trim(coalesce(p_name, '')), 20), '');
  me public.profiles;
begin
  if uid is null then raise exception 'Sign in first'; end if;
  if p_plan is not null and p_plan not in ('free', 'pro') then raise exception 'Unknown plan'; end if;
  insert into public.profiles (id, name, plan) values (uid, coalesce(n, 'Runner'), coalesce(p_plan, 'free'))
  on conflict (id) do update
    set name = coalesce(n, profiles.name), plan = coalesce(p_plan, profiles.plan)
  returning * into me;
  return me;
end $$;

create or replace function public.start_run() returns bigint
language plpgsql security definer set search_path = public as $$
declare rid bigint;
begin
  if auth.uid() is null then raise exception 'Sign in first'; end if;
  insert into public.runs (user_id) values (auth.uid()) returning id into rid;
  return rid;
end $$;

-- Collect a spark (10 points) or power orb (50 points) during a run.
-- Returns the points the server gave: 0 if the spark hasn't come back yet for this runner.
create or replace function public.collect_spark(p_run bigint, p_spark text, p_orb boolean default false)
returns integer
language plpgsql security definer set search_path = public as $$
declare
  uid uuid := auth.uid();
  r public.runs;
  wait interval;
  v_orb boolean := coalesce(p_orb, false);
  n integer;
  pts integer;
begin
  select * into r from public.runs where id = p_run and user_id = uid and status = 'open' for update;
  if not found then return 0; end if;
  select case when plan = 'pro' then interval '3 minutes' else interval '12 hours' end
    into wait from public.profiles where id = uid;
  wait := coalesce(wait, interval '12 hours');
  -- orbs are rare (about 1 spark in 60); more than one a minute is treated as a plain spark
  if v_orb and r.last_orb_at > now() - interval '60 seconds' then v_orb := false; end if;

  insert into public.pickups as pk (user_id, spark_id, orb, collected_at)
  values (uid, left(p_spark, 64), v_orb, now())
  on conflict (user_id, spark_id) do update set orb = excluded.orb, collected_at = now()
    where pk.collected_at < now() - wait;
  get diagnostics n = row_count;
  if n = 0 then return 0; end if;

  pts := case when v_orb then 50 else 10 end;
  update public.runs
     set score = score + pts,
         sparks = sparks + case when v_orb then 0 else 1 end,
         last_orb_at = case when v_orb then now() else last_orb_at end
   where id = p_run;
  -- now and then, tidy away pickups that have come back on every plan
  if random() < 0.02 then
    delete from public.pickups where user_id = uid and collected_at < now() - interval '12 hours';
  end if;
  return pts;
end $$;

-- Catch a shadow (200 points). Only counts within 30 seconds (plus a little GPS slack) of an orb.
create or replace function public.catch_shadow(p_run bigint) returns integer
language plpgsql security definer set search_path = public as $$
declare r public.runs;
begin
  select * into r from public.runs where id = p_run and user_id = auth.uid() and status = 'open' for update;
  if not found or r.last_orb_at is null or r.last_orb_at < now() - interval '35 seconds' then return 0; end if;
  if r.last_catch_at > now() - interval '2 seconds' then return 0; end if;
  update public.runs set score = score + 200, last_catch_at = now() where id = p_run;
  return 200;
end $$;

-- Finish a run. Returns the final score as the server counted it.
create or replace function public.finish_run(p_run bigint, p_km numeric, p_ms bigint, p_test boolean default false)
returns integer
language plpgsql security definer set search_path = public as $$
declare
  r public.runs;
  v_km numeric := greatest(0, least(coalesce(p_km, 0), 500));
  v_ms bigint := greatest(0, coalesce(p_ms, 0));
begin
  update public.runs
     set status = 'done', finished_at = now(), km = v_km, ms = v_ms,
         is_test = coalesce(p_test, false),
         -- faster than 30 km/h on average isn't running
         hidden = coalesce(p_test, false) or (v_km > 0.2 and v_km / greatest(v_ms, 1) * 3600000 > 30)
   where id = p_run and user_id = auth.uid() and status = 'open'
  returning * into r;
  if not found then raise exception 'Run not found or already finished'; end if;
  return r.score;
end $$;

drop function if exists public.leaderboard(timestamptz);
-- The board: each runner's best finished run since p_since (null means all time).
-- Test runs and implausible runs are shown only to the runner who made them.
create or replace function public.leaderboard(p_since timestamptz default null)
returns table (rank integer, name text, score integer, km numeric, is_me boolean, only_you boolean)
language sql stable security definer set search_path = public as $$
  select (row_number() over (order by b.score desc, b.finished_at))::integer,
         p.name, b.score, b.km, coalesce(b.user_id = auth.uid(), false), b.hidden
  from (
    select distinct on (user_id) *
    from public.runs
    where status = 'done'
      and finished_at >= coalesce(p_since, '-infinity'::timestamptz)
      and (not hidden or user_id = auth.uid())
    order by user_id, score desc, finished_at
  ) b
  join public.profiles p on p.id = b.user_id
  order by b.score desc, b.finished_at
  limit 50
$$;

revoke all on function public.handle_new_user() from public, anon, authenticated;
revoke all on function public.set_profile(text, text) from public, anon;
revoke all on function public.start_run() from public, anon;
revoke all on function public.collect_spark(bigint, text, boolean) from public, anon;
revoke all on function public.catch_shadow(bigint) from public, anon;
revoke all on function public.finish_run(bigint, numeric, bigint, boolean) from public, anon;
grant execute on function public.set_profile(text, text) to authenticated;
grant execute on function public.start_run() to authenticated;
grant execute on function public.collect_spark(bigint, text, boolean) to authenticated;
grant execute on function public.catch_shadow(bigint) to authenticated;
grant execute on function public.finish_run(bigint, numeric, bigint, boolean) to authenticated;
grant execute on function public.leaderboard(timestamptz) to anon, authenticated;
