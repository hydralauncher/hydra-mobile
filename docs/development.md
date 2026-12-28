# Development

Notes for the team working on Hydra Mobile: how to build and release the two apps. [AGENTS.md](../AGENTS.md) has the rules for changing them, [android/AGENTS.md](../android/AGENTS.md) and [ios/AGENTS.md](../ios/AGENTS.md) the conventions of each one.

## Environments

Both apps talk to Hydra's API and open Hydra's hosted sign-in page. There are two environments, and accounts and sessions don't carry over between them.

| | Production | Staging |
| --- | --- | --- |
| API | `hydra-api-us-east-1.losbroxas.org` | `api-staging.hydralauncher.gg` |
| Sign-in page | `auth.hydralauncher.gg` | `auth-staging.hydralauncher.gg` |
| Android | the default | `-Phydra.env=staging` |
| iOS | `HYDRA_ENVIRONMENT=production` | the default |

## Android

You need JDK 17 or later (Android Studio's bundled one works) and the Android SDK with platform 37. Run everything from `android/`:

```sh
cd android
./gradlew :app:assembleDebug           # APK in app/build/outputs/apk/debug
./gradlew :feature:library:lintDebug   # lint one module, missing translations included
```

`./gradlew :app:assembleRelease` signs with the debug key unless `SIGNING_STORE_FILE`, `SIGNING_STORE_PASSWORD` and `SIGNING_KEY_ALIAS` point at a keystore.

A staging build is a separate app: its ID is `gg.hydralauncher.mobile.staging` and it's called "Hydra Staging", so it installs next to the normal one.

Push and Crashlytics need `android/app/google-services.json` (gitignored) from the Firebase project that matches the environment. A file from the wrong project fails the build with "No matching client found". Without the file the app builds, but has no push.

## iOS

You need a Mac with Xcode 27. Open `ios/Hydra.xcodeproj`, or build from the command line:

```sh
(cd ios/Packages/HydraKit && swift build)   # models, network and data, on the Mac itself
xcodebuild -project ios/Hydra.xcodeproj -scheme Hydra -destination 'generic/platform=iOS Simulator' build
```

Crashlytics needs `ios/App/GoogleService-Info.plist` (gitignored) from the production Firebase project: Firebase console > Project settings > Your apps > the iOS app `gg.hydralauncher.mobile`. Without the file the app builds and runs, but sends no crash reports. With it, reports are still off, except in a Release build for production that also gets `HYDRA_CRASHLYTICS_ENABLED=YES`, which only the TestFlight workflow passes. Debug and staging builds never send any. Push doesn't use Firebase on iOS.

Debug builds started with `-HydraFakes YES` run on fake data, signed in, without a server. [ios/AGENTS.md](../ios/AGENTS.md) lists the other launch arguments.

## Where the data comes from

| Area | Source |
| --- | --- |
| Home, search, similar games | Hydra API `/catalogue/*` |
| Game page: artwork, stats, HowLongToBeat, achievements, reviews | Hydra API `/games/{shop}/{objectId}/*` |
| Game page: description, developer, release date, screenshots, trailers | Steam store `appdetails`, as on desktop |
| Sign-in and sign-up | Hydra's hosted page in a web view. The app catches its `hydralauncher://auth?payload=…` redirect, keeps the tokens encrypted on the device (Android Keystore, iOS Keychain), refreshes them through `/auth/refresh` and revokes them with `/auth/logout` on sign-out |
| Your account, library and collections | `/profile/me`, `/profile/games` (steam and epic, then launchbox in its own call, as desktop does), `/profile/games/collections` |
| Profiles | `/users/{id}/*` with your session, so friends-only profiles open for friends |
| Friends, requests, blocking | `/profile/friends`, `/profile/friend-requests`, `/users/{id}/block`. A friend code is the user's ID, which is case-sensitive |
| Chat | `/profile/chats/*`, and a WebSocket authorised by `/auth/realtime` |
| Review threads | `/games/{shop}/{objectId}/reviews/{id}/answers`, oldest first, 20 a page. Replying needs an hour of playtime, as on desktop |
| Review languages | The API's machine translation for the device language, with a "Show original" toggle. Base languages are compared, so pt-BR reads pt reviews as written |
| Achievement unlocks | `/users/{your id}/games/achievements`. Without Hydra Cloud the API only reports the current session's unlocks |
| Rankings | `/leaderboards/*`. The tab shows while `/features` lists `GLOBAL_LEADERBOARDS` |
| Recent searches | On the device |

## CI

The workflows only build and release. There are no automated tests.

| Workflow | Runs on | Does |
| --- | --- | --- |
| `release-apk.yml` | pushes that touch `android/` (Markdown files don't count) or the workflow, on demand | a signed Android APK; on main, also the Play release |
| `release-play.yml` | on demand, main only | sends the build on internal testing to production on Google Play, with release notes, once someone approves it |
| `release-testflight.yml` | pushes to main that touch `ios/` or the workflow, on demand | a TestFlight build |
| `analytics-control.yml` | on demand, main only | changes the share of devices that send usage data |

Don't rename `release-apk.yml` or `release-testflight.yml`. Their run numbers are the Android `versionCode` and the iOS build number, and a renamed workflow starts again at 1, which the stores refuse.

CI gets every key and credential from repository secrets, which are managed outside this repository. Push your branches here, not to a fork, which can't read them. Dependabot can't either, so its builds get a throwaway signing key and no push.

### Android builds

Each run keeps two artifacts for 7 days: `hydra-mobile-<versionName>.apk`, unzipped so it installs straight from the phone, and `hydra-mobile-<versionName>-mapping`, the R8 mapping that makes crash stack traces readable.

CI runs Gradle on JDK 25, because it builds faster than on 17. The app still targets Java 17, and a build on JDK 17 makes the same code.

A branch's first build starts from main's cache, and later ones from the branch's own. The first build after a change to the build scripts takes longer, because Gradle has to work out the tasks again.

Only main builds the real app, against production. Every other branch builds Hydra Staging.

| Build | `versionName` | `versionCode` |
| --- | --- | --- |
| release from main | `0.1.9` | workflow run number |
| main between releases, any other branch | `0.1.9-<branch>-<sha>` | workflow run number |
| local | `0.1.9-local` | `1` |

Settings > App > About Hydra shows the version and the build. Every build of the same app shares one signing key, so a newer one installs over an older one without losing data. Never replace that key: installed apps couldn't update.

### iOS builds

Each TestFlight run saves what the compiler made and starts from what the last one saved, so only the modules that changed, and the ones that use them, compile again. A change to a feature is quick; a change to `HydraModel`, `HydraData` or `HydraDesign` still compiles most of the app.

The app is the same with or without that cache. If a build fails with it, the run tries once more without it. To start clean, delete the caches that begin with `testflight-build-` under Actions > Caches.

The workflow writes `GoogleService-Info.plist` from the secret `GOOGLE_SERVICE_INFO_PLIST_BASE64` (the file in base64). It stops if the secret is missing or belongs to another app, because a broken file crashes the app at launch and another app's file sends the reports to the wrong place.

It also sends the dSYMs of the app and the extension to Crashlytics. If that fails, the build still goes to TestFlight and the run shows a warning: the dSYMs are also kept as an artifact, so they can be sent later. Until then those crash reports show addresses instead of names. Download the artifact and run the tool from the Firebase package, which Xcode keeps in the project's DerivedData folder:

```sh
SourcePackages/checkouts/firebase-ios-sdk/Crashlytics/upload-symbols -gsp ios/App/GoogleService-Info.plist -p ios -- <the unzipped dSYMs>
```

## Releases

Each app has its own version, in `android/VERSION` and `ios/VERSION`. Changing one doesn't build or release the other app, and the two numbers don't have to match.

**Android.** Change `android/VERSION` in a pull request: `0.1.8` to `0.1.9`, then `0.2.0`. When it reaches main, CI uploads that build to Google Play's internal testing track and tags the commit `v0.1.9`. These tags are for Android only. While the version already has a tag, merges to main only build an APK. If a release fails or is cancelled before the upload there is no tag, so the next merge to main that touches `android/` releases it. To release it sooner, run [Release APK](https://github.com/hydralauncher/hydra-mobile/actions/workflows/release-apk.yml) on main from the Actions tab. A version lower than the latest release fails the build on main.

If a merge lands while a release is still uploading, its APK is also named like a release, but it isn't uploaded or tagged. The tag shows which commit was released.

**Android, to everyone.** Once the build on internal testing is good, run [Release to Google Play](https://github.com/hydralauncher/hydra-mobile/actions/workflows/release-play.yml) from the Actions tab. Nothing is rebuilt: production gets the build that was tested, and Google reviews it before people do.

The run waits until chubbygrannychaser, zamitto, Moyasee or Hachi-R approves it: open the run, then **Review deployments**. One approval is enough, and they can approve their own runs. The reviewers belong to the `play-production` environment, which is managed outside this repository.

- `version` must be the one on internal testing.
- The release notes are up to 500 characters per language. English is required; add the others when the app's users should read them in their own language. Type `\n` for a new line.
- `rollout` below 100 gives the update to that share of people. Run it again with a higher number to go further. To stop a rollout, halt it in Play Console.
- `check-only` asks Google Play whether it accepts the release, and sends nothing. It needs no approval.

It stops if Google is already reviewing something, so it never cancels a review. The upload to internal testing doesn't have that guard: don't merge a new `android/VERSION` while a production release is in review, because Google would start the review over.

The service account needs the Play Console permission to release this app to production.

**iOS.** Every push to main that touches `ios/` ships to TestFlight; it doesn't wait for the version to change. The version comes from `ios/VERSION`. The build number is `<workflow run>.<attempt>`, and dSYMs are kept as an artifact for 90 days. The app contains a second target, the `NotificationService` extension (`gg.hydralauncher.mobile.NotificationService`), signed in the same run with the same version and build number. The app's App ID needs the Push Notifications and Communication Notifications capabilities; a build that lost either entitlement, or the extension, stops before the upload. Apple holds the distribution certificate (cloud signing), so CI only needs an App Store Connect API key. It must be a team key with the Admin role: lower roles can upload, but cloud signing refuses them.
