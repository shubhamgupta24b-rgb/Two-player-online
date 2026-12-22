# RivalRooms

RivalRooms is a Flutter mini-game collection for solo play, shared-device games and multiplayer rooms. Its Node.js server runs online lobbies, relays game state, and records eligible results for accounts and the leaderboard.

## Version 24.0.6 · Android version code 52

- Refreshed the RivalRooms logo, Android launcher icon and Android 12+ splash mark.
- Added **Brick Blast**, a solo game where you aim a volley at numbered bricks and clear them before they reach the bottom.
- Removed **Hill Climb** and **Bike Racing** from the playable catalogs.
- Refined **Area Capture / Turf Takeover** with shared movement and capture rules for human and bot riders, pixel trails, boundary crossings, smoother turns and diagonal territory.
- Carried forward the version 47 server, ad placement and coin rules. This source distribution reads ad settings from build-time configuration. Sweet Swap and Piano Tiles use their version 47 implementations.

The Android version comes from [mobile/pubspec.yaml](mobile/pubspec.yaml). Android uses the default package configured in [the app Gradle file](mobile/android/app/build.gradle.kts).

## Play modes

| Mode | How it works |
| --- | --- |
| Solo | Play on one phone. Open the solo catalog to find Brick Blast and other single-player games. |
| Shared device and bots | Use a local game on one phone. Player counts, pass-and-play and bot availability depend on the game. |
| Same Wi-Fi | From Home, choose **Same Wi-Fi** and **Host on this phone**, then have friends on the same network or hotspot choose **Join a friend**. |
| Online | Open **Play online**, create or join a room by code, pick a compatible game and ready up. A room's supported size depends on the game. |
| Party | Run a five-game series for the room and see cumulative scores between rounds. |

Crazy Colours and Crazy Colours No Mercy support online and Same Wi-Fi rooms. Brick Blast appears in the solo catalog. Online wins and leaderboard credit use the server's eligibility checks.

## Repository layout

| Path | Contents |
| --- | --- |
| [mobile/lib/](mobile/lib/) | Flutter app, game logic, catalogs, lobby UI and phone-hosted LAN rooms |
| [mobile/assets/](mobile/assets/) | Game artwork, fonts and runtime game assets |
| [mobile/android/](mobile/android/) | Android app, launcher resources and Gradle configuration |
| [mobile/test/](mobile/test/) | Flutter logic, widget and relay tests |
| [server/src/](server/src/) | Express routes, Socket.IO rooms, authentication and persistence |
| [server/tests/](server/tests/) | Game, account, leaderboard and multiplayer server tests |

## Prerequisites

- Flutter 3.47.6 with Dart 3.13.5 is the tested mobile toolchain. Run **flutter doctor -v** to check your installation.
- For Android, install the Android SDK with platform 36, accept the SDK licenses, and have an emulator or USB-connected phone. The Android project targets Java 17. The Windows launcher uses Gradle 8.14.3 and downloads it if needed. On macOS or Linux, install Gradle 8.14.3 on your PATH and run **chmod +x android/gradlew** from the **mobile** directory.
- Node.js 20 or newer and npm for the server. The Dockerfile uses Node 20 and the tests were run with Node 22.

## Run locally

From the repository root, start the development server in one terminal.

~~~sh
cd server
npm ci
npm start
~~~

The server listens on port 3000 by default. Open **http://localhost:3000/health** to check that it is running. The local default uses development authentication. A database is optional for local play, and account and leaderboard data use an in-memory store when no database is configured.

In a second terminal at the repository root, start the Flutter app.

~~~sh
cd mobile
flutter pub get
flutter devices
flutter run --dart-define=SERVER_URL=http://10.0.2.2:3000
~~~

The Android emulator uses **10.0.2.2** to reach the development machine. For a physical phone on the same network, replace it with the host computer's LAN address, such as **http://192.168.1.20:3000**. The host firewall must allow the phone to reach that port. Use an HTTPS endpoint you administer for a public build. **SERVER_URL** is the client build-time URL for Play online. Same Wi-Fi rooms use the address discovered or selected in the app.

### Server settings

Set these in the server process environment or through the hosting platform's environment settings. The [example environment file](server/.env.example) lists names and local defaults. The server reads process variables, so copying the example file alone does not load it.

| Variable | Local default or purpose |
| --- | --- |
| NODE_ENV | **development** locally. Use **production** for deployment. |
| PORT | **3000** |
| AUTH_MODE | **dev** locally. Configure **firebase** and Firebase Admin application-default credentials for Firebase authentication. |
| MONGO_URI | Unset locally. Supply a private MongoDB connection string for persistence. |
| JWT_SECRET | Unset locally. Supply a strong random secret in the server environment for persistent production accounts. |
| BCRYPT_ROUNDS | **12** |
| RECONNECT_GRACE_MS | **60000** milliseconds |
| TRUST_PROXY | **1** by default. Set it to match the actual reverse proxy arrangement. |
| GOOGLE_APPLICATION_CREDENTIALS | Optional local path used by Google application-default credentials. Keep the file outside the repository. |
| FIREBASE_PROJECT_ID | Project setting listed in the example environment. Set your project through the Firebase Admin application-default setup. |
| CONTEST_ORGANISER, PRIVACY_CONTACT | Public text shown on the server's rules and privacy pages. |

### Optional Android ad configuration

Ads are disabled when **ADMOB_APP_ID** is unset. Supply configurations with Flutter **--dart-define=NAME=VALUE** or **--dart-define-from-file** pointing to a local file outside the repository. Only client-side settings belong in Flutter defines.

| Purpose | Flutter defines |
| --- | --- |
| Android AdMob app | ADMOB_APP_ID |
| Release units | ADMOB_INTERSTITIAL_ID, ADMOB_REWARDED_ID, ADMOB_REWARDED_INTERSTITIAL_ID, ADMOB_NATIVE_ID |
| Test units for debug/profile | ADMOB_TEST_INTERSTITIAL_ID, ADMOB_TEST_REWARDED_ID, ADMOB_TEST_REWARDED_INTERSTITIAL_ID, ADMOB_TEST_NATIVE_ID |
| Test units in a release-mode test build | ADMOB_USE_TEST_ADS=true |
| Optional Unity LevelPlay fallback | LEVELPLAY_APP_KEY, LEVELPLAY_INTERSTITIAL_ID, LEVELPLAY_REWARDED_ID, LEVELPLAY_NATIVE_ID. Use LEVELPLAY_ENABLE=true to opt into the fallback outside release mode. |

Each unconfigured placement skips requests. The app retains its consent flow and the configured ad networks keep their existing placement and reward behavior. If you configure Firebase for Android, supply your own local **mobile/android/app/google-services.json**. Android applies the Google services plugin when that file is present.

## Validate the release

Run the full Flutter suite and the static analyzer from **mobile**.

~~~sh
flutter analyze
flutter test
~~~

Run the server suite from **server**. With the local development server running, the smoke command checks two guests joining a room and receiving game state and results.

~~~sh
npm test
npm run smoke -- http://localhost:3000
~~~

On a phone, check that the launcher and splash show the updated mark, Brick Blast starts from Solo, both removed racing titles are absent from the catalogs, and Area Capture draws and closes trails correctly across turns and diagonal boundaries. Check an online room and a Same Wi-Fi room separately.

## Build and sign an Android App Bundle

Keep the upload keystore outside the repository. Create **mobile/android/key.properties** locally with these property names and your own values.

~~~properties
storeFile=LOCAL_KEYSTORE_PATH
storePassword=LOCAL_STORE_PASSWORD
keyAlias=LOCAL_KEY_ALIAS
keyPassword=LOCAL_KEY_PASSWORD
~~~

Use an absolute keystore path. On Windows use forward slashes or escape backslashes in the properties file. From **mobile**, build the bundle with the intended server URL and, if needed, your private local defines file.

~~~sh
flutter pub get
flutter build appbundle --release --dart-define=SERVER_URL=https://server.example.org
~~~

The output is **mobile/build/app/outputs/bundle/release/app-release.aab**. Verify the manifest with **bundletool dump manifest** and confirm version name **24.0.6**, version code **52**, and the intended package. Use **jarsigner -verify** to check the bundle signature and compare the signer with your upload certificate before distribution. The Gradle project falls back to debug signing if the local signing properties are absent. Keep signing inputs, service credentials, build defines and artifacts on your machine or in your private build system.
