# Hydra iOS: conventions for everyone working in `ios/`

Read [the root AGENTS.md](../AGENTS.md) first. Its main rule applies to every change here: Android
and iOS have 1:1 feature parity, so what you change in `ios/` also changes in `android/`.

The iOS app is native Swift/SwiftUI, built from the Android app in this repo. **Android is the
spec**: every screen, state, action, string, edge case and API call in the Kotlin code exists here
too, unless this file or [PARITY.md](PARITY.md) says otherwise. When this file and your own habits
disagree, follow this file. When the Kotlin and this file disagree about *behaviour*, follow the
Kotlin and say so in the pull request.

- Minimum iOS 26, Swift 6 language mode (strict concurrency), Xcode 27. No fallbacks for older iOS.
- Apple frameworks only. One exception: PostHog's iOS SDK (`posthog-ios`) for analytics, as Android
  uses `posthog-android`. Push goes through APNs directly (no Firebase); crash reports use MetricKit.
- Dark only. English, Brazilian Portuguese, Russian and Spanish, like Android: the app follows the
  iPhone's language, and Settings > Apps > Hydra > Language picks one for Hydra alone. See
  [Localization](#localization).

## Layout

Arrows point to the Android module in `../android/`.

```
ios/
  Hydra.xcodeproj        the app and its notification extension; App/ and NotificationService/ are
                         synchronized folders (new files need no project edit)
  App/                   @main, RootView, TabShell, RouteDestination, AppModel, ToastHost
  NotificationService/   Notification Service Extension: the friend's avatar on chat pushes. Links
                         HydraShared only and has no session; iOS gives it about 24 MB of memory
  Packages/HydraKit/     UI-free, builds on macOS too (swift build on the host)
    HydraShared                              what the app and the extension share: push keys, avatar
                                             rules, environment
    HydraModel           ← core/model        domain types
    HydraNetwork         ← core/network      HTTPClient, HydraAPI (+ DTOs, endpoints)
    HydraData            ← core/data         repositories, session, local stores
  Packages/HydraDesign/  iOS only
    HydraDesign          ← core/designsystem tokens, glass, components
    HydraUI              ← core/ui           AppRoute, AppTab, environment actions, shared composites
  Features/<Name>/       ← feature/<name>    one package per Android feature module
```

Dependency rules (enforced by the package graph): features depend on HydraKit + HydraDesign and
**never on each other**. Cross-feature navigation goes through `AppRoute` (HydraUI); the app target
maps routes to screens in `App/RouteDestination.swift`.

## Kotlin → Swift mapping

| Kotlin | Swift |
|---|---|
| `data class X(...)` | `public struct X: Sendable, Hashable` with an explicit `public init` (Swift doesn't synthesize public inits) keeping Kotlin's default values |
| `enum class X` | `public enum X: String, Sendable, CaseIterable` (raw value = the API value when there is one) |
| `sealed interface/class` | `public enum` with associated values (or a protocol when cases carry behaviour) |
| `object X` with helpers | `public enum X` with `static` members |
| `X?` | `X?` |
| `Long` / `Int` / `Double` / `Float` | `Int64` / `Int` / `Double` / `Double`; keep Kotlin's units (millis stay millis) |
| `Instant` | `Date` |
| `List`/`Set`/`Map` | `[T]` / `Set<T>` / `[K: V]` |
| `suspend fun f(): T` | `func f() async throws -> T` |
| `Flow<T>` | `AsyncThrowingStream<T, any Error>` (`AsyncStream<T>` when it can't fail) |
| `StateFlow<T>` / `MutableStateFlow` | `ValueBroadcast<T>` inside, `AsyncStream<T>` from `stream()` outside (replays the current value) |
| `runCatching` / `attempt { }` | `try await attempt { }` / `attemptResult { }` (`HydraData/LoadState.swift`): never swallow `CancellationError` |
| `NotFoundException` | `NotFoundError` |
| `LoadState` | `LoadState<Value>` (`.loading`, `.loaded`, `.failed`) |
| `@Inject constructor(a, b)` | `init(a:b:)`; wire it in `HydraDependencies.live` |
| `@Serializable data class FooDto` + `@SerialName` | `public struct FooDTO: Decodable, Sendable` + `CodingKeys` |
| DataStore preferences | `UserDefaults(suiteName: "gg.hydralauncher.mobile")` behind a small protocol, in memory for fake runs |
| Keystore-encrypted session | Keychain (`kSecClassGenericPassword`, `kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`) |
| `ConnectivityManager` | `NWPathMonitor` |
| OkHttp WebSocket | `URLSessionWebSocketTask` |
| Coil `AsyncImage` | `RemoteImage` (HydraDesign) |
| `stringResource(R.string.x)` | the same English text, localized: `Text("Add to library", bundle: #bundle)` (see [Localization](#localization)) |
| `pluralStringResource` | one key with the count: `String(localized: "\(count) games", bundle: #bundle)`, plural variations in the catalog |
| `contentDescription` | `.accessibilityLabel(...)` with the same words |

Keep Kotlin names (types, methods, parameters, cases) unless Swift naming demands otherwise
(`Dto` → `DTO`, `Url` → `URL`, `Id` → `ID` only in type names; properties stay `id`, `gameId`, `avatarURL`).
Port the KDoc comments that explain *why*; drop the ones that restate the code.

## Localization

Every target that shows text has its own String Catalog: `Resources/Localizable.xcstrings` in a
package target (`resources: [.process("Resources")]`), `App/Localizable.xcstrings` in the app. Keys
are the English text, which is verbatim from Android's `values/strings.xml`; the pt-BR, ru and es
values are Android's `values-pt-rBR`, `values-ru` and `values-es` for the same string.

One pattern everywhere, the app target included:

- `Text("Add to library", bundle: #bundle)` for a `Text`.
- `String(localized: "Add to library", bundle: #bundle)` for everything else: `Button`, `Label`,
  `.navigationTitle`, `.alert`, `.accessibilityLabel`, toasts, a component's `String` parameter,
  view-model state, enum labels. Localize where the string is made, not where it's shown.
- Never pass a bare literal. `Text("Retry")` or `Button("Retry")` look in the app's main bundle and
  stay English in a package; a literal passed to a `String` parameter is never localized at all.
- Interpolate counts as `Int` (`%lld`, grouped for the language: "12 345") and text as `String`
  (`%@`). Never interpolate a `Double` (it prints "4,500000"): format it first, then interpolate
  the `String`. A number that isn't an amount (a year, an id) goes in as `String(year)`.
- Plurals are one key with the count, `String(localized: "\(count) games", bundle: #bundle)`, and
  plural variations in the catalog (Russian needs one, few, many and other). No `count == 1 ?`
  branches and no `^[…](inflect: true)`, which doesn't know Russian.
- A sentence is one key with placeholders, never fragments glued together
  (`"\(count) \(count == 1 ? "game" : "games")"`), because word order changes between languages.
- When the English can't be the key (the same English needs two translations, or a plural whose
  English has no number), the key is the Android resource name and the English goes in
  `defaultValue`: `String(localized: "cloud_games_with_saves", defaultValue: "\(count) games with saves", bundle: #bundle)`.
- People's and the API's text (game titles, reviews, chat, names) is shown as is: `Text(verbatim:)`
  or `Text(someString)`. Previews, `#if DEBUG` code and fakes stay plain English.
- Dates and numbers go through HydraUI's formatters, which use `DeviceLocale.current`, the language
  Android's `Locale.getDefault()` reports. Never `en_US_POSIX` for text people read.

A new or changed string goes into its target's catalog in all four languages in the same change.
Copy that exists on Android takes Android's translations; copy that is new to iOS needs all three
written and called out in the pull request for a native speaker to check.

To check a string in another language, resolve a `LocalizedStringResource` with its `locale` set
(`String(localized:locale:)` only changes number formatting, not the language).

## Network layer

- `HTTPClient` (HydraNetwork) signs API requests and refreshes on 401. Don't touch auth in endpoints.
- One method per Retrofit method of `HydraApi`, **same name, parameters and defaults**, in
  `extension HydraAPI` files grouped by domain: `HydraAPI+Catalogue.swift`, `HydraAPI+Profile.swift`, …
  Steam store and steam250 calls go on `SteamStoreAPI` / `Steam250API`.
- Paths are relative with no leading slash, exactly as in the Retrofit annotation.
- Query: `query: .query(.q("take", take), .q("skip", skip))` (nil values drop out).
- Bodies: `try HTTPRequest.json(.post, "catalogue/search", body: request)`.
- `Dto?` return → `client.decodeIfPresent(...)`; `Unit`/`Response<Unit>` → `try await client.send(...)`.
- DTO fields the API may omit or send as `null` are optional, even where Kotlin gives a default; the
  mapper applies the default (`dto.count ?? 0`). Dates stay `String` and mappers parse with `HydraDates.parse`.

## Data layer

- Each repository protocol in `HydraData/Repositories/` gets the same members as its Kotlin interface,
  translated with the table above.
- Implementations: `final class Network<X>Repository: <X>Repository` (or `actor` when it holds mutable
  state). Everything is `Sendable`; protect mutable state with an actor or `Mutex` (`Synchronization`).
- Mappers (`Mappers.kt`) become `extension FooDTO { func toModel() -> Foo }` or static functions in
  `HydraData/Mapping/<Domain>Mapping.swift`.

## UI layer

Screens follow one pattern. Copy it; don't invent another.

```swift
// Entry point the app routes to. Signature is the contract in App/RouteDestination.swift.
public struct LibraryScreen: View {
    @State private var model: LibraryViewModel
    public init(dependencies: HydraDependencies) {
        _model = State(initialValue: LibraryViewModel(library: dependencies.library))
    }
    public var body: some View {
        LibraryContent(model: model)
            .task { await model.start() }   // loading and stream observation start here, never in init
    }
}

@MainActor @Observable
final class LibraryViewModel {
    private(set) var state: LoadState<LibraryContent> = .loading
    private let library: any LibraryRepository
    init(library: any LibraryRepository) { self.library = library }   // cheap: stores dependencies only
    func start() async { for await games in library.games() { state = .loaded(...) } }
    func retry() async { ... }
}
```

- View models are `@MainActor @Observable final class`, one per Android `ViewModel`, with the same
  state and intents. Their init only stores dependencies (SwiftUI may call it more than once).
- Long-lived observation runs in `.task { }`, so it's cancelled when the screen goes away.
- Navigation: `NavigationLink(value: AppRoute.game(gameId: id))` or `@Environment(\.navigate)`.
  Tab switches: `@Environment(\.selectTab)`. Sign-in gating: `@Environment(\.account)`
  (`account.signedIn`, `account.requestSignIn()`). Snackbars: `@Environment(\.toast)`.
- Loading / error / empty states exist wherever Android has them, with the same copy and actions.
- Sheets → `.sheet` with `.presentationDetents`; `AlertDialog` → `.alert` / `.confirmationDialog`;
  `DropdownMenu` → `Menu`; snackbar → `toast`; bottom bar visibility on full-screen screens →
  `.toolbarVisibility(.hidden, for: .tabBar)`.
- Top bars: `.navigationTitle` (+ `.navigationSubtitle`), `.toolbar { ToolbarItem/ToolbarItemGroup }`.
  Toolbar buttons are glass automatically; don't add backgrounds, and never fill the bar on scroll
  (Android's fill-on-scroll becomes `.scrollEdgeEffectStyle(.soft, for: .top)`). The profile is the
  one exception: its bar fills solid like Android's, so its pinned tabs don't sit under a blurred strip.
  Tab roots end their toolbar with HydraUI's `MyAvatarToolbarItem` (Android's `MyAvatarButton`), so
  your avatar looks the same and sits in the same place on every tab.
- Glass is for the navigation layer only (toolbars, floating buttons, sheets, menus, toasts, composer).
  Content (cards, rows, chips, covers) is never glass. Use system styles first:
  `.hydraButton(.primary | .outline | .danger | .cloud)`, `.hydraIconButton()`, then `hydraGlass()`.
- Colours and type only from `HydraColors` and `HydraFont`. No hard-coded colours, no fixed font sizes
  for text that should scale. No system blue anywhere: tint is `HydraColors.muted` (toggles: `brandTeal`).
- Every icon-only control has an accessibility label. Touch targets ≥ 44 pt.
- Motion: where Android animates (add-to-library morph, favourite burst, hero parallax), animate here
  with SwiftUI springs; respect `accessibilityReduceMotion`.
- Each screen file ends with `#Preview`s for its main states, using fake data.

## Building and checking

There are no tests, and new ones aren't wanted (see the root [AGENTS.md](../AGENTS.md)). Build the app and
look at the screens you changed.

In the commands below, `<dd>` is a DerivedData folder of your own, so parallel builds don't collide,
and `<sim>` is the name of your simulator.

```sh
# HydraKit: fast, on the host
cd ios/Packages/HydraKit && swift build

# HydraDesign / a feature package, for the simulator
cd ios/Packages/HydraDesign && xcodebuild -scheme HydraDesign-Package -destination 'generic/platform=iOS Simulator' -derivedDataPath <dd> build
cd ios/Features/Library && xcodebuild -scheme LibraryFeature -destination 'generic/platform=iOS Simulator' -derivedDataPath <dd> build

# The whole app
xcodebuild -project ios/Hydra.xcodeproj -scheme Hydra -destination 'generic/platform=iOS Simulator' -derivedDataPath <dd> build
```

Pipe build output through `grep -E 'error:|warning:|BUILD'`; the raw log is huge.

**Seeing your screens.** Debug builds launched with `-HydraFakes YES` run on `HydraDependencies.fake()`
(every repository an in-memory fake seeded with `FakeData`, signed in, onboarded), so any screen can be
reached without a server. Install the app you built and screenshot it:

```sh
xcrun simctl install "<sim>" <dd>/Build/Products/Debug-iphonesimulator/Hydra.app
xcrun simctl launch --terminate-running-process "<sim>" gg.hydralauncher.mobile -HydraFakes YES
sleep 4 && xcrun simctl io "<sim>" screenshot /path/out.png
```

Add `-HydraRoute <case>` to open a pushed screen directly (`achievements`, `leaderboardStats`,
`settings.privacy`, …; the list is in `ios/App/DebugRoutes.swift`), or `-HydraRoute tab.settings`
(`home`, `library`, `friends`, `ranking`, `settings`) to open a tab root.

Add `-AppleLanguages "(pt-BR)" -AppleLocale pt_BR` (or `ru`/`ru_RU`, `es`/`es_ES`) to see a language.

Add `-HydraSignedOut YES` to see a guest, `-HydraOffline YES` to see no network, `-HydraOnboarded NO`
to see onboarding.

Fake runs start fresh; add `-HydraRestore YES` to let them restore the tab stacks saved when iOS
last ended the app (`SavedNavigation`), and `-HydraRoute` always wins over a saved stack.

Add `-HydraFail <area>[,<area>]` to make those fake repositories throw (a "no connection" error; streams of
data finish without a value), or `-HydraHang <area>[,<area>]` to make them never answer, to reach error and
loading states: `-HydraFail library,friends`, `-HydraHang notifications`. Areas: `library`, `hiddenGames` (only the
library's hidden games), `catalogue`, `friends`, `chat`, `officialChat`, `profile`, `recompilations`, `cloud`,
`leaderboards`, `screenshots`, `notifications`, `settings`, or `all`. HydraKit reads both itself (`FakeFaults`,
Debug only). Add `-HydraGift YES` to put a cloud gift in the fake inbox, so
the gift prompt opens over the tabs on launch.

Screenshots from the command line can't tap, so a state behind a tap (a sheet, a dialog, a menu,
a selected tab or segment) is opened with `-HydraOpen <feature>.<state>`, for example
`-HydraOpen search.filter`. Several states combine with commas (`-HydraOpen
subpages.fixtures,compare.comparing`). Each feature reads it through HydraUI's `DebugOpen`, Debug
only, and opens that state once per launch:

```swift
#if DEBUG
.task { if DebugOpen.take("search.filter") { showFilter = true } }
#endif
```

`DebugOpen.contains(_:)` checks without consuming, and `DebugOpen.state(in: "search")` returns the
first state for a feature. Try taps, swipes and long-presses by hand.

List the states your feature supports in a comment at the top of its entry screen.

Previews use the same fakes (`FakeLibraryRepository()`, `HydraDependencies.fake()`).
Look at what you built, next to the Android screen's code, and fix what's off before you open a pull
request.

## Definition of done

1. Everything in the matching Kotlin files is here: no stubs, no `fatalError`, no `TODO`, no screens
   or states left out.
2. Builds with **zero warnings** (strict concurrency included).
3. `PARITY.md` has a line for each behaviour you added or changed.
4. The pull request says what differs from Android and why, and what you couldn't verify.
