# Sparkrun

A running game prototype played on a real map. Sparks are scattered all over the map around you; run past them to collect points, grab rare power orbs, and dodge the storm clouds that drift toward you.

Open the GitHub Pages site on your phone (iPhone or Android), allow location, and tap **Start run**. Indoors, switch to **Test** and tap the map to move.

**Phone apps:** the same game also builds as iPhone and Android apps that keep tracking with the screen locked. See [APPS.md](APPS.md).

Map data © OpenStreetMap contributors. Leaflet 1.9.4 is inlined (BSD-2).

## Accounts and the shared leaderboard (Supabase)

The game works on its own, saving runs on the phone. To turn on accounts, a shared leaderboard and server-side spark timers:

1. Create a free project at [supabase.com](https://supabase.com).
2. In the project, open **SQL Editor**, paste all of [`supabase/setup.sql`](supabase/setup.sql) and click **Run**.
3. Open **Authentication > URL Configuration**. Set **Site URL** to `https://thegumprunner.github.io/sparkrun/` and add the same address under **Redirect URLs**.
4. Optional: in **Authentication > Emails**, edit the **Magic Link** template and add `{{ .Token }}`, so the email also has a code runners can type into the game.
5. Open **Project Settings > API Keys**, then put the **Project URL** and the **publishable key** into [`config.js`](config.js).

The publishable key is meant to be public. Runners can only read their own rows; scores and respawn timers change only through the functions in `setup.sql`.

Supabase's built-in email sender only sends a few sign-in emails an hour. Before inviting lots of runners, add your own email sender under **Authentication > Emails > SMTP Settings**.

`supabase.js` is the supabase-js 2.120.1 browser build (MIT).
