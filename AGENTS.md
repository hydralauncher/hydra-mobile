# Hydra Mobile: rules for everyone working in this repo

Hydra Mobile is one product built as two native apps: `android/` (Kotlin, Jetpack Compose) and `ios/` (Swift, SwiftUI). These rules are for the Hydra team and its coding agents. The code is public, but the repo takes no pull requests from outside the team.

Before you change a platform, read its conventions too: [android/AGENTS.md](android/AGENTS.md) or [ios/AGENTS.md](ios/AGENTS.md). [docs/development.md](docs/development.md) covers environments, CI and releases.

## The main rule: 1:1 feature parity

**Android and iOS have the same features and behave the same way.** Someone who switches phones finds the same screens, the same options, the same words and the same results. Neither app is the main one, and neither is a port that can lag behind.

A feature, a fix or a removal is finished when it's on both platforms. A change to only one of them is half done, even if that half is perfect.

### What has to match

- **Screens and navigation:** every screen, tab, sheet, dialog and menu, and how you get from one to another.
- **Actions:** everything a person can do, including long-presses, swipes, pull to refresh and undo.
- **States:** loading, empty, error, offline, signed out, not subscribed to Hydra Cloud. If one app has a state, the other has it, with the same way out of it.
- **Words:** the same text, letter for letter, in every language both apps support. This includes error messages and accessibility labels.
- **Rules:** sorting, filtering, limits, validation, rounding, date and number formats, what's hidden or blurred, what needs an account, an hour of playtime or Hydra Cloud.
- **API use:** the same endpoints, parameters, page sizes, retries and feature flags. The server shouldn't be able to tell the apps apart, except by platform.
- **Edge cases:** race guards, double taps, rollback when the API refuses an edit, what survives a restart.
- **Analytics:** the same events and screen names, with the same sampling.

### What may differ

Only how the platform does it, never what it does:

| | Android | iOS |
| --- | --- | --- |
| Look of the system chrome | Material 3, tinted with Hydra's colours | Liquid Glass |
| Icons | `HydraIcons`, Lucide strokes | SF Symbols, with a few custom glyphs |
| Back | system back and predictive back | navigation bar and edge swipe |
| Snackbar, bottom sheet, dropdown | Material components | toast, `.sheet`, `Menu` |
| Push | Firebase Cloud Messaging, with channels and groups | APNs |
| Crash reports | Crashlytics | MetricKit |
| Session storage | Android Keystore | Keychain |

If the platform makes a behaviour impossible or wrong, leave it out on that platform and write down why in `ios/PARITY.md`. "Not ported yet" isn't a reason, it's a gap.

### When the two disagree

The Android code is the written reference, because the iOS app was built from it. If the apps behave differently and nothing explains why, treat it as a bug: follow Android, unless Android is the one that's wrong. Then fix both.

## No automated tests

**Don't write tests.** Neither app has any, and CI runs none. That covers unit tests, UI tests, test targets, test dependencies, JSON fixtures and code that exists only so a test can reach it.

Check a change by building the app and using the screens it touches, then say in the pull request what you looked at.

## How to make a change

1. **Look at both sides first.** Find the code on each platform with the map below, and read its section of [ios/PARITY.md](ios/PARITY.md).
2. **Change both in the same pull request.** If the work has to be split, open the second pull request right away and link the two.
3. **Fixing a bug? Check the other app for the same bug**, even if the report names only one platform.
4. **Update `ios/PARITY.md`**: add, change or remove the line for each behaviour you touched. `[x]` means the iOS side has been checked against Android, `[ ]` that it hasn't.
5. **Say what you verified.** iOS only builds on a Mac. If you couldn't build or run one side, write that in the pull request, and don't merge it until someone has.

A change that has nothing to match (a Gradle upgrade, an Xcode setting, a fix to an Android-only channel) needs no counterpart. Say so in the pull request.

### Before you call it done

- [ ] The same screens, states and actions exist on both platforms.
- [ ] The text is identical, and translated where the platform has translations.
- [ ] Both call the same endpoints with the same parameters.
- [ ] Both apps build and you used the changed screens, or the pull request says which side you couldn't check.
- [ ] `ios/PARITY.md` matches the code.

## Where things are

The two apps are split the same way, so every piece has a counterpart:

| What | Android (in `android/`) | iOS (in `ios/`) |
| --- | --- | --- |
| App shell, tabs, navigation, push, analytics | `app` | `App` |
| Domain models | `core/model` | `Packages/HydraKit` → `HydraModel` |
| API clients and DTOs | `core/network` | `Packages/HydraKit` → `HydraNetwork` |
| Repositories, session, local storage | `core/data` | `Packages/HydraKit` → `HydraData` |
| Colours, type, components | `core/designsystem` | `Packages/HydraDesign` → `HydraDesign` |
| Shared pieces that know the models | `core/ui` | `Packages/HydraDesign` → `HydraUI` |
| A feature | `feature/<name>` | `Features/<Name>` |
| Versions of dependencies | `gradle/libs.versions.toml` | `Hydra.xcodeproj`, `Package.swift` |

The features are `cloud`, `friends`, `game`, `home`, `leaderboards`, `library`, `notifications`, `onboarding`, `profile`, `recompilations`, `screenshots`, `search` and `settings`. A new feature gets a module with the same name on both sides.

Features never depend on each other on either platform. The app shell connects them.

Types keep the same names where the language allows it: `LibraryRepository`, `LibraryViewModel` and `LoadState` exist in both. Keep it that way, so a search for a name finds both halves.

Each app has its own version, in `android/VERSION` and `ios/VERSION`, and is released on its own.

Shared by both apps, at the root: `.github/workflows/`, `docs/` and the license files.

## Known gaps

They're in `ios/PARITY.md`, under "Possible gaps" in each section and "Cross-cutting gaps" at the end. Closing one is always welcome. Adding one needs a reason.

Both apps are in English, Brazilian Portuguese, Russian and Spanish. A new string ships in all four on both platforms; iOS takes its translations from Android's `values-*` folders.

## Public to read, closed to outside changes

Everything here is visible to anyone, history, pull requests and CI logs included. Only the repository's collaborators can open pull requests, as in hydralauncher/hydra, so don't write docs, templates or workflows that invite or expect outside ones. [CONTRIBUTING.md](CONTRIBUTING.md) tells everyone else how they can help.

- Never commit credentials: keystores, `.p8` or `.p12` files, `google-services.json`, tokens, `.env` files. CI gets them from repository secrets. If one slips in, tell the maintainers at once: it has to be replaced, because deleting the commit isn't enough.
- Never print a secret in a workflow, and don't use `pull_request_target`, which gives secrets to code from a pull request.
- Sample data and screenshots hold no real people: no real names, user IDs, avatars, messages or emails.
- Pin GitHub Actions to a commit, with the version in a comment.
- Don't rename `release-apk.yml` or `release-testflight.yml`: their run numbers are the build numbers the stores see.
