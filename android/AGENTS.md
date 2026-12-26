# Hydra Android: conventions for everyone working in `android/`

Read [the root AGENTS.md](../AGENTS.md) first. Its main rule applies to every change here: Android and iOS have 1:1 feature parity, so what you change in `android/` also changes in `ios/`.

The Android code is the reference the iOS app is checked against. Write it so someone can port it: clear names, rules in plain functions instead of inside composables, and comments that explain why.

## Stack

| Concern | Choice |
| --- | --- |
| UI | Jetpack Compose, Material 3 |
| Architecture | Single activity, MVVM with one-way data flow: a `StateFlow` of UI state per screen |
| DI | Hilt |
| Navigation | Navigation Compose with type-safe `@Serializable` routes, one back stack per tab |
| Network | Retrofit, OkHttp, kotlinx.serialization |
| Images | Coil 3 |
| Build | AGP 9 with built-in Kotlin, KSP, a version catalog in `gradle/libs.versions.toml` |

Minimum Android 8.0 (API 26). Portrait only. Dark only.

## Modules

```
app                    Activity, theme host, NavHost, bottom bar, push, analytics
core/model             Pure Kotlin domain models
core/network           Retrofit clients for the Hydra API and Steam, DTOs, auth interceptor
core/data              Repositories, session, mappers, LoadState, Hilt bindings
core/designsystem      Hydra tokens, typography (Noto Sans), icons, reusable components
core/ui                UI that knows the models: avatars, game cards, reviews, formatters
feature/onboarding     Splash, three swipeable steps, web-view sign-in
feature/home           Featured game, recently played, friends playing, catalogue
feature/search         Catalogue search, filters, recent searches
feature/library        Library grid and list, filters, sort, collections, game properties
feature/friends        Friends, requests, messages and conversations
feature/leaderboards   Rankings, game boards, your stats
feature/notifications  Notifications list
feature/profile        Own and visited profiles
feature/game           Game page, achievements, comparison, reviews and their threads
feature/screenshots    Screenshots, comments
feature/recompilations PC versions of classic games
feature/cloud          Hydra Cloud saves, backups, gifts
feature/settings       Account, privacy, content, classics, app info
```

Feature modules depend on `core/*` only, never on each other. Each exposes its route and a `NavGraphBuilder` extension from its `navigation` package, and `app` wires them together. Onboarding is the exception: it sits outside the NavHost, and `app` shows `OnboardingRoute` instead of the tabs until it's done. To see it again, clear the app's data.

Only `app` applies the Hilt Gradle plugin. The plugin rewrites `@AndroidEntryPoint` classes, and they all live in `app`. The other modules need just `hilt-android` and the KSP compiler.

## Data layer

- Repository interfaces live in `core/data/repository/Repositories.kt`, their implementations are `Network<X>Repository`, and `core/data/di/DataModule.kt` binds them.
- `HydraAuthInterceptor` signs API requests with the session's token. Endpoints don't deal with auth.
- Account repositories load when the session starts and empty when it ends, so nothing leaks from one account to the next.
- Edits show at once and roll back if the API refuses them.
- Never swallow `CancellationException`. Use `attempt { }` instead of `runCatching`.
- DTOs stay in `core/network`. Mappers in `core/data` turn them into `core/model` types.

## UI

- Hydra's desktop tokens map onto Material 3 colour roles in `core/designsystem/theme`. Take colours and type from there, not from literals.
- Hydra's own components (buttons, chips, search field, game card, tags) follow the desktop look. System chrome keeps the Material 3 structure, tinted with Hydra's colours: navigation bar, top app bar, sheets, dialogs, switches, snackbars.
- Avatars are square with small rounded corners. Presence uses the desktop's status orb, `#1C9749` online and `#6D6D6D` offline.
- Icons are stroke paths in `HydraIcons`. Every icon-only button has a content description.
- The app icon has several variants, each an `activity-alias` of `HydraActivity` in `app/src/main/AndroidManifest.xml`. Keep the `.MainActivity` alias name: icons already on people's home screens point to it. The choice is saved at once, but the launcher entry changes when the person leaves the app, because Android closes an app whose entry is disabled.

## Strings

All text is in string resources, in four languages: `values`, `values-pt-rBR`, `values-ru` and `values-es`. A new string goes in all four. `./gradlew :<module>:lintDebug` reports the ones left out; CI doesn't run lint.

The English text in `values` is also the iOS text. When you change it, change it there too.

## Building

```sh
./gradlew :app:assembleDebug
./gradlew :app:assembleDebug -Phydra.env=staging
```

There are no tests, and new ones aren't wanted (see the root [AGENTS.md](../AGENTS.md)). Build the app and use the screens you changed.

R8 shrinks release builds. If you add something it can't see (reflection, a class named only in a string), check a release build too: `./gradlew :app:assembleRelease`.
