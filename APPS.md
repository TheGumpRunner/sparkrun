# Sparkrun phone apps (iPhone and Android)

The same game that GitHub Pages serves is packed into real iPhone and Android apps with
[Capacitor](https://capacitorjs.com). The apps add three things the website can't do:

- **Tracking with the screen locked.** While a run is going (after **Start run**, until **Pause**),
  GPS keeps working in your pocket. Android shows a "Sparkrun is tracking your run" notification;
  iPhone shows the blue location pill. Paused or not started, the app only uses GPS while it's open.
- **Sign-in links open the app.** In the app, the sign-in email's link is `sparkrun://auth…`, which
  opens Sparkrun and signs you in. Typing the code from the email still works too.
- **Haptics on iPhone**, which the website can't use.

You don't need a Mac or any software on your computer: GitHub builds both apps in the cloud
(the **Actions** tab of the repository) every time the code changes.

## Do this once in Supabase

Open **Authentication > URL Configuration** and, under **Redirect URLs**, add:

```
sparkrun://auth
```

Keep the website address that's already there. Without this line, the link in the email opens the
website instead of the app (the code in the email still works either way).

## Android: try it today, no account needed

1. Open the repository's **Actions** tab, then the newest **Android app** run.
2. At the bottom, under **Artifacts**, download **sparkrun-android-test-apk** and unzip it.
3. Send `app-debug.apk` to your Android phone (email, Google Drive…) and open it there.
   Android asks you to allow installing from that app: allow it.

### Publishing on Google Play ($25 USD, once)

1. Sign up at [play.google.com/console](https://play.google.com/console). New personal accounts must
   run a **closed test with at least 12 testers for 14 days** before Google lets the app go public.
2. Make an upload key. On any computer with Java (or ask Claude to walk you through it):
   ```
   keytool -genkeypair -v -keystore upload.jks -alias upload -keyalg RSA -keysize 2048 -validity 10000
   ```
   Keep `upload.jks` and its password somewhere safe and **never put them in the repository**.
3. In GitHub, open **Settings > Secrets and variables > Actions** and add these repository secrets:
   - `ANDROID_KEYSTORE_BASE64`: the file, as text (`base64 -i upload.jks` on a Mac, `base64 -w0 upload.jks` on Linux)
   - `ANDROID_KEYSTORE_PASSWORD`: the keystore password
   - `ANDROID_KEY_ALIAS`: `upload`
   - `ANDROID_KEY_PASSWORD`: the key password (often the same)
4. Run the **Android app** workflow again (Actions > Android app > Run workflow). It now also makes
   **sparkrun-android-play-bundle** (`app-release.aab`). Upload that in the Play Console under
   **Test and release > Testing > Internal testing** (and later Closed testing, then Production).
5. Google asks about background location in **App content**. Say it is used only during an active
   run the user starts, to track the route and collect in-game items, and link a short video of it.

## iPhone: TestFlight first ($99 USD a year)

Apple only lets apps onto an iPhone through its developer program, so this part needs the account.

1. Join at [developer.apple.com/programs](https://developer.apple.com/programs/). Approval can take a
   day or two.
2. In [App Store Connect](https://appstoreconnect.apple.com), go to **Apps > +** > **New App**.
   Platform iOS, name Sparkrun, bundle ID `com.thegumprunner.sparkrun` (register it first under
   Certificates, Identifiers & Profiles > Identifiers if it isn't offered), any SKU.
3. Still in App Store Connect: **Users and Access > Integrations > App Store Connect API > Team Keys**,
   click **+**, give it **Admin** access (needed for the cloud to create signing certificates), and
   download the `.p8` file (you can only download it once). Note the **Key ID** and the **Issuer ID**.
4. Find your **Team ID** at [developer.apple.com/account](https://developer.apple.com/account)
   under Membership details.
5. Add these repository secrets in GitHub (Settings > Secrets and variables > Actions):
   - `APPLE_TEAM_ID`: the Team ID
   - `APPLE_API_KEY_ID`: the Key ID
   - `APPLE_API_ISSUER_ID`: the Issuer ID
   - `APPLE_API_KEY_P8_BASE64`: the `.p8` file, as text (`base64 -i AuthKey_XXXX.p8`)
6. Run the **iPhone app** workflow (Actions > iPhone app > Run workflow). It signs the app and
   uploads it. After Apple processes it (10 to 30 minutes), it appears under **TestFlight** in App
   Store Connect. Add yourself as an internal tester and install it with Apple's **TestFlight** app.
7. For the App Store, fill in the listing, screenshots and privacy details, then submit for review.
   Explain in the review notes that location runs in the background only during a run the user starts.

## Before going public

- **Map tiles.** The map uses OpenStreetMap's free volunteer tile servers, which are fine for testing
  but not meant for a popular app. Before a big launch, switch to a tile provider with a plan
  (for example MapTiler, Stadia Maps or Thunderforest).
- **App ID.** The apps are `com.thegumprunner.sparkrun`. It can't change after the first upload to
  either store, so change it now if you want a different one (ask Claude).
- **Icon.** The icon and splash screen are a simple placeholder made from the runner arrow. Replace
  `assets/icon-only.png` (1024×1024), `assets/icon-foreground.png` and `assets/splash.png`, then run
  `npm run assets` and commit the result.
- **Privacy policy.** Both stores require a privacy policy URL that says the app uses location during
  runs and stores email, name and scores in Supabase.

## For developers

Needs Node 24+. `npm ci`, then `npm run sync` copies `index.html`, `config.js` and `supabase.js`
into `www/` (adding `capacitor.js`) and updates both native projects. Open `android/` in
Android Studio, or `ios/App/App.xcodeproj` in Xcode 27+. The website at the repository root is
unchanged: GitHub Pages serves the same `index.html`, and the app-only code is skipped there.
