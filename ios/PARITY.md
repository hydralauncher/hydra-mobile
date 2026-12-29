# Hydra iOS parity checklist

Acceptance checklist for the iOS port (`ios/`) against the Android app (`app/`, `core/` and `feature/*` in `android/`). Android is the spec (see `ios/AGENTS.md`). One section per module; each line is a user-visible behaviour a reviewer can verify on the simulator or in code. Citations are `File.kt:line` in the Android tree. `⚠︎` marks easy-to-miss behaviour (subtle state rules, race guards, special cases). Each section or screen ends with a **Possible gaps** list: Android behaviours with no iOS equivalent evident in `ios/AGENTS.md` or `AppRoute.swift`.

Reviewer tip: run the simulator with `-HydraFakes YES` and `-HydraRoute <case>` (see `ios/AGENTS.md`) to reach a screen directly.

## Platform mapping

| Android mechanism | iOS equivalent the port uses | Source |
|---|---|---|
| Snackbar | `@Environment(\.toast)` toast (glass) | AGENTS.md "UI layer" |
| ModalBottomSheet | `.sheet` with `.fittedSheet(header:footer:)` (HydraDesign): the sheet is as tall as its content up to the large detent and scrolls past that, header and footer pinned, content starting 48 pt down like Android's drag-handle area. Sheets meant to be tall keep `.presentationDetents` | AGENTS.md, here |
| AlertDialog | `.alert` / `.confirmationDialog` | AGENTS.md |
| DropdownMenu | `Menu` | AGENTS.md |
| Bottom bar hidden on full-screen screens | `.toolbarVisibility(.hidden, for: .tabBar)` | AGENTS.md |
| Top bar (fills on scroll) | `.navigationTitle`/`.navigationSubtitle` + `.toolbar`; fill-on-scroll becomes `.scrollEdgeEffectStyle(.soft, for: .top)`; no bar backgrounds | AGENTS.md |
| Navigation routes (`@Serializable` routes) | `AppRoute` + `NavigationLink(value:)` / `@Environment(\.navigate)`; mapped in `App/RouteDestination.swift` | AGENTS.md, AppRoute.swift |
| Tab switching | `@Environment(\.selectTab)` with `AppTab` (home, library, friends, ranking, settings) | AGENTS.md, AppRoute.swift |
| Sign-in gating | `@Environment(\.account)` (`signedIn`, `requestSignIn()`) | AGENTS.md |
| Back-to-Home on system back from non-Home tab | dropped: iOS has no system back | here |
| FCM push | APNs directly (no Firebase) | AGENTS.md |
| Firebase Crashlytics | Firebase Crashlytics (`CrashReports`). MetricKit stays for hangs, CPU and disk writes, written to the device log only | AGENTS.md |
| posthog-android | `posthog-ios` | AGENTS.md |
| DataStore preferences | `UserDefaults(suiteName: "gg.hydralauncher.mobile")` behind a protocol | AGENTS.md |
| Keystore-encrypted session | Keychain (`kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`) | AGENTS.md |
| ConnectivityManager | `NWPathMonitor` | AGENTS.md |
| OkHttp WebSocket | `URLSessionWebSocketTask` | AGENTS.md |
| Coil `AsyncImage` | `RemoteImage` (HydraDesign) | AGENTS.md |
| `stringResource` / `pluralStringResource` | `Text("…", bundle: #bundle)` / `String(localized: "\(n) games", bundle: #bundle)` with plural variations in the target's String Catalog | AGENTS.md |
| `contentDescription` | `.accessibilityLabel` with the same words | AGENTS.md |
| Add-to-library morph, favourite burst, hero parallax | SwiftUI springs; respect `accessibilityReduceMotion` | AGENTS.md |
| Material buttons / chips | `.hydraButton(.primary/.outline/.danger/.cloud)`, `.hydraIconButton()`, `hydraGlass()` (navigation layer only) | AGENTS.md |
| Material toggles / tint | tint `HydraColors.muted`, toggles `brandTeal`; no system blue | AGENTS.md |
| Theme (dark only), `values-*` locales, `generateLocaleConfig` | dark only; en, pt-BR, ru and es String Catalogs; `CFBundleLocalizations` | AGENTS.md |

Not covered by AGENTS.md (reviewers should treat as open decisions; see each section's gaps): predictive-back motion, shared-element avatar transitions, notification channels, chat sound, photo pickers, share sheet, keyboard-height emoji panel, orientation policy, AVPlayer trailers, HTML rendering, WebView sign-in callback interception.

## app (shell)

### Launch and root state
- [x] Launch state machine: `Loading` until session restored; then `Main` if onboarding completed else `Onboarding` — `HydraAppViewModel.kt:93`
- [x] ⚠︎ `Loading` shows only a `SurfaceLowest` blank (system splash covers it); iOS must hold launch screen until `sessionRepository.restored` — `HydraApp.kt:128`, `MainActivity.kt:25`
- [x] Launch-state change cross-fades: fadeIn 400 ms togetherWith fadeOut 300 ms — `HydraApp.kt:123`
- [x] Onboarding replaces whole app (no tabs); onboarding owns the first-entrance animated splash (the system splash is a blank #0D0D0D) — `HydraApp.kt:129`, `MainActivity.kt:23`
- [x] ⚠︎ Guest "Sign in" = `onboardingRepository.reset()` which sends app back to Onboarding (state `Onboarding` again) — `HydraAppViewModel.kt:170`
- [x] Dark-only, light status/nav bar icons, edge-to-edge transparent bars — `MainActivity.kt:26`
- [ ] Portrait only (`screenOrientation=portrait`); soft input adjustResize — `AndroidManifest.xml:24`
  ↳ iOS: iPhone is portrait through `OrientationLock` (Info.plist lists landscape so full-screen media can unlock it); an iPad runs the iPhone app (see "Cross-cutting gaps"). SwiftUI's keyboard avoidance stands in for adjustResize
- [x] Android declares no deep links / URL intent filters (only MAIN/LAUNCHER); only push-intent opening — `AndroidManifest.xml:27`
- [x] Permissions: INTERNET, ACCESS_NETWORK_STATE, POST_NOTIFICATIONS — `AndroidManifest.xml:5`

### Languages
- [x] Copy in English, Brazilian Portuguese, Russian and Spanish, with Android's `values`, `values-pt-rBR`, `values-ru` and `values-es` text for every string both apps share — `app/build.gradle.kts` (`localeFilters`)
  ↳ iOS: one `Localizable.xcstrings` per target (app, HydraModel, HydraData, HydraDesign, HydraUI, each feature); plurals carry Russian's one/few/many/other
- [x] The app follows the device language and can have its own: Android 13+ per-app language (`generateLocaleConfig`) — `app/build.gradle.kts`
  ↳ iOS: `CFBundleLocalizations` lists the four, so Settings > Apps > Hydra > Language picks one; changing it restarts the app
- [x] Language sent to the API, Steam and the hosted pages is the device's (`Locale.getDefault()`): catalogue, Steam store and genres, notifications, official chat, badges, profile language, account pages, sign-in, push registration, analytics `locale` — `Mappers.kt` (`deviceLanguage`, `steamLanguage`), `AccountRepository.kt` (`profileLanguage`)
  ↳ iOS: `DeviceLocale` (`Locale.preferredLanguages.first`, which includes the per-app choice) everywhere Android reads `Locale.getDefault()`
- [x] Dates, relative times, playtime, compact numbers, ratings and percentages in the device language — `Formatters.kt`
- [ ] Counts inside plural strings print as Android's `%d` does, ungrouped ("1080 hours")
  ↳ iOS: the String Catalog's `%lld` groups them for the language ("1 080 часов"); playtime outside plurals ("1080h") stays ungrouped as on Android
- [ ] Strings iOS has and Android doesn't are translated on iOS only; the pull request that added the translations lists them for a native check

### Tab shell
- [x] Five tabs in order Home, Library, Friends, Ranking, Settings; labels `nav_home` "Home", `nav_library` "Library", `nav_friends` "Friends", `nav_ranking` "Ranking", `nav_settings` "Settings" — `HydraNavigationBar.kt:29`
- [x] ⚠︎ Ranking tab only present when `leaderboardsRepository.features.enabled`; initial value computed from current features — `HydraAppViewModel.kt:62`
- [x] ⚠︎ If features become `known` and the selected tab is no longer in destinations (Ranking removed while selected) reset selection to Home — `HydraApp.kt:156`
- [x] Selected tab survives rotation/process (rememberSaveable); tabs are sections, not stacks: switching keeps each tab's scroll/filter state (saveable state per tab) — `HydraApp.kt:155`, `HydraTabsShell.kt:66`
  ↳ iOS: the tab comes back from `@SceneStorage("hydra.tab")`, and since each tab has its own stack, every tab's pushed screens come back too (`SavedNavigation`, see Cross-cutting gaps).
- [ ] Detail screens sit above the shell (bar hidden, tab selection untouched) — `HydraTabsShell.kt:22`
  ↳ iOS: by decision the tab bar stays on pushed screens (each tab has its own NavigationStack); only chat and full-screen media hide it with `.toolbarVisibility(.hidden, for: .tabBar)`. Tab selection is untouched, as on Android
- [x] ⚠︎ Tapping the already-selected tab emits a "reselect" for that tab only → screen scrolls to top (see `ScrollToTopOnTabReselect`) — `HydraTabsShell.kt:54`
  ↳ iOS: a re-tap on a pushed stack pops it to the root first, as in Apple's apps; at the root it scrolls to the top. Once scrolling has minimized the bar (`tabBarMinimizeBehavior(.onScrollDown)`), iOS spends the next tap on growing it back without reporting a selection, so the shell watches the bar's taps itself (`MinimizedTabBarTaps`, `TabNavigation.tapMinimizedBar`): at a tab's root that first tap scrolls to the top, as Android's does; over a pushed screen it only grows the bar back, so reaching for another tab never drops screens.
- [ ] ⚠︎ Back on a non-Home tab returns to Home (tab's own back handlers win, e.g. search/overlays) — `HydraTabsShell.kt:43`
  ↳ iOS: dropped: iOS has no system back (see Platform mapping)
- [x] Friends tab badge = received friend requests + chat `totalUnread` + official chat unread; red badge, shows "99+" above 99; a11y `nav_friends_badge` "%1$d new"; hidden at 0 — `HydraAppViewModel.kt:77`, `HydraNavigationBar.kt:56`
- [ ] Selected label bold, unselected medium; 1 dp top divider on bar — `HydraNavigationBar.kt:48`
  ↳ iOS: the system Liquid Glass tab bar draws the selection pill and label weights, with no divider ("Tab bar spec" artboard)
- [x] Notifications badge (unread count) is passed to Home and Ranking top bars (not a tab badge); also to leaderboard sub-screens — `HydraApp.kt:258`, `HydraApp.kt:279`, `HydraApp.kt:312`
  ↳ iOS: the shell provides `@Environment(\.notificationsBadge)`, following `unreadCount` and refreshed on foreground. Home's bell (`HomeScreen.swift`) and Ranking's toolbar bell, on the board and its sub-screens (`BoardUi.swift` `RankingToolbar`, `HydraTopBarButton` with `CountBadge`), both read it; neither observes the repository itself.
- [x] Tab-switch shortcuts from content: Home "see library" → Library tab, "see friends" → Friends tab — `HydraApp.kt:256`
- [x] ⚠︎ `onFindFriends` (leaderboards), `onLibraryClick` (leaderboards), profile `onFriendsClick`, profile `onSettingsClick`: pop back to the tab shell root (only if pop succeeded) THEN select Friends/Library/Friends/Settings tab — `HydraApp.kt:304`, `HydraApp.kt:307`, `HydraApp.kt:336`, `HydraApp.kt:346`
  ↳ iOS: the chosen tab goes back to its root; the tab you came from keeps its stack (iOS tab conventions, user's call).

### Foreground, offline, badges
- [x] Foreground lifecycle (start/stop): chat + official chat sockets live only while on screen (`setForeground`); on foreground also `notificationsRepository.refreshCount()` — `HydraAppViewModel.kt:86`, `HydraApp.kt:173`
- [x] ⚠︎ On foreground the account is read again (`GET /profile/me`), so a change to "Show 18+ games" made on the web shows up; a failed read keeps the last known value — `HydraAppViewModel.kt`, `AccountRepository.kt`
- [x] ⚠︎ `Hydra-Adult-Filter: 1` on every Hydra API request, guests and token refresh included, and on no other host (Steam, steam250, upload addresses, images) — `NetworkModule.kt`
- [x] ⚠︎ When the setting changes, or someone else signs in with another value: saved copies with games in them are deleted and in-flight answers are dropped, the library, friends and catalogue load again, and navigation goes back to a fresh Home — `AccountRepository.kt`, `OfflineStore.kt`, `HydraApp.kt`
- [x] Turning 18+ games off also clears the delivered notifications and the image cache — `ImagePrefetcher.kt`
- [x] Launch waits for the saved account, so a restart draws the right games at once — `HydraAppViewModel.kt`
- [ ] Offline banner shows `offline_banner` "You're offline · showing saved data" with wifi-off icon (16 dp) on `SurfaceHigh` strip; fade + expand/shrink from bottom — `OfflineBanner.kt:28`
  ↳ iOS: same text and wifi-off icon, fading and moving up from the bottom, but in a glass capsule rather than a `SurfaceHigh` strip (canvas)
- [x] ⚠︎ Offline is debounced: goes offline only after 1500 ms (`OFFLINE_GRACE_MILLIS`); coming online hides immediately (0 ms); hides while no subscribers 5 s — `HydraAppViewModel.kt:113`
- [x] Banner sits at bottom above tab bar (on tabs) or above system nav bar (detail screens), inset animates between the two — `HydraApp.kt:164`, `HydraApp.kt:385`
- [ ] Banner overlays the screens with no content inset: at the end of a scroll it sits on the last rows, and on a detail screen over its bottom bar (comment bar, composer) — `HydraApp.kt:385`, `ScreenshotScreen.kt:806`
  ↳ iOS: while the banner shows, the shell gives every screen of every tab its reach as bottom safe area (`ShellInsets.bannerClearance`, applied per screen in `TabShell`), so a scroll's last row and a screen's own bottom bar rest on the banner as they rest on the tab bar; none while the keyboard is up (the banner stays behind it). iOS's capsule floats higher than Android's strip, so it would hide a whole row
- [x] Snackbar/toast host sits above bar and stacks above banner height while banner shows — `HydraApp.kt:187`
  ↳ iOS: the toast is drawn in a window of its own over the app's (`ToastHost`, `ToastCenter`), so one fired while a sheet or full-screen cover is up shows over it; that window takes only touches on the toast, and VoiceOver still announces each message. On Android a `ModalBottomSheet` is a window of its own, so there a snackbar fired from a sheet draws under it. Debug: `-HydraOpen shell.toastOverSheet`
  ↳ iOS: on a screen with a message field at the bottom (chat, review replies, screenshot comments) the toast rests above the field (`toastsRestAbove`), with or without the keyboard.
- [ ] Toast look: black `Background` card, 4 px radius, 1 dp `BorderStrong` hairline, `Muted` text, action label in `Muted` text button — `HydraApp.kt:188`
  ↳ iOS: glass toast per the "Sheets, dialogs & toasts" artboard (Platform mapping), action as an outline button. Every toast holds 4 s and a new one replaces the last; Android queues them, and its sign-in snackbar (an action with no duration) stays until the screen leaves
- [x] App-wide environment provided: snackbar host, app-lifetime coroutine scope (toasts/actions outlive screens), account access, display preferences, shared-transition scope — `HydraApp.kt:211`

### Chat sound
- [ ] ⚠︎ Any incoming chat message (`chatRepository.incomingMessages`) plays a short sound at volume 0.35, 1 stream max, notification-communication usage (respects silent mode); runs app-wide while VM alive, regardless of screen — `HydraAppViewModel.kt:57`, `ChatMessageSound.kt:13`, `ChatMessageSound.kt:29`

### Navigation graph and transitions
- [ ] Motion: every push slides new screen in from right over old; old drifts 1/4 left and fades to alpha 0.6; pop is the mirror; 400 ms emphasized-decelerate (0.2,0,0,1); predictive-back uses linear so screen follows finger — `NavMotion.kt:22`
  ↳ iOS: the system NavigationStack push and pop, with the interactive edge swipe
- [ ] ⚠︎ Tabs ⇄ Search uses fade (SearchFadeIn/Out) instead of slide — `HydraApp.kt:235`
  ↳ iOS: search is a normal push on the tab's stack, with no fade
- [ ] Avatars fly between destinations (shared element) and search header shared bounds (400 ms emphasized) — `HydraApp.kt:210`, `SharedAvatar.kt:39`, `SharedAvatar.kt:53`
  ↳ iOS: left out on purpose, the profile and search are normal pushes (see the shared avatar line in core/ui)
- [x] ⚠︎ All navigate/pop go through `navigateOnce/popOnce/popToOnce`: ignored while current entry not RESUMED (blocks double-tap double-push and mid-transition pops) — `SettledNavigation.kt:7`
- [x] Route table (Android destination → iOS): Tabs(root); recompilation → `AppRoute.recompilation`; cloud → `.cloudSaves/.gameCloud/.cloudGift`; leaderboards → `.leaderboard/.leaderboardStats`; search → `.search`; game → `.game/.achievements/.compareAchievements/.reviews/.reviewThread`; profile → `.profile/.profileFriends`; conversation → `.conversation/.officialChat`; notifications → `.notifications`; screenshots → `.gameScreenshots/.screenshot`; hiddenGames → `.hiddenGames`; settings section → `.settingsSection`; blockedUsers → `.blockedUsers` — `HydraApp.kt:224`
- [ ] Cross-screen edges wired in shell (verify each pushes the right `AppRoute`): game→achievements/reviews/review thread/screenshot/game screenshots/game leaderboard/game cloud/recompilation/next suggestion; recompilation→game (`navigateBackToGame`)/recompilation reviews; leaderboards→profile/game(back-to)/search/notifications; search→game/surprise game; profile→game/review thread/conversation/screenshot/compare/profile friends/profile; notifications→profile/my profile/game/review/screenshot/cloud gift/souvenir; settings section→blocked users; blocked users→profile; cloud→game cloud/profile — `HydraApp.kt:290`
  ↳ iOS: iOS has no shell callbacks: each feature pushes its own `AppRoute` through `\.navigate` or `\.stack`, so each edge is checked in its feature's section. The shell maps every route in `RouteDestination`
- [x] ⚠︎ `navigateBackToGame` (recompilation/leaderboard game taps) is back-to-existing-game, not a new push — `HydraApp.kt:292`, `HydraApp.kt:303`
- [x] ⚠︎ `replaceWithSurpriseGame` (game "next suggestion") replaces current game in the stack; `navigateToSurpriseGame` from search pushes `.game(fromSurprise: true)`; `replaceScreenshot` (screenshot browse) replaces instead of pushing — `HydraApp.kt:317`, `HydraApp.kt:331`, `HydraApp.kt:370`
- [x] ⚠︎ My profile = `ProfileRoute(ProfileRepository.SELF)`; souvenir = profile route with `souvenirId` — `HydraApp.kt:178`
- [x] `CloudGiftPrompt` overlay rendered over whole app (always mounted); its profile tap pushes profile — `HydraApp.kt:392`
- [x] Back handling: system/gesture back pops one screen (predictive back enabled); no custom exit confirmations — `AndroidManifest.xml:14`

### Analytics screen names
- [x] ⚠︎ Screen event fired when back-stack entry or name changes (not on every recomposition); on tabs the name is the lowercased tab (`home`,`library`,`friends`,`ranking`,`settings`); otherwise derived from route class name — `HydraApp.kt:160`
- [x] Route→name: strip package, `/`/`?` params, `Route` suffix, camelCase→snake_case lowercase, must match `^[a-z0-9_]{1,64}$` else `other` (e.g. `ProfileRoute`→`profile`, `HiddenGamesRoute`→`hidden_games`) — `AnalyticsRules.kt:29`
- [x] Onboarding fires `screen("onboarding")` and `app_start` once when launchState leaves Loading — `HydraAppViewModel.kt:101`
- [x] `app_start` event with `start_ms` (process start→now) only if ≤ 60 000 ms; once per process; then update check — `Analytics.kt:68`, `Analytics.kt:246`
  ↳ iOS: a reply from a notification starts the app in the background, scene included, so `app_start` and the screen views wait until the app is on screen
- [x] `update_installed` {from,to} when stored app version differs and previous existed; version must match `^[0-9][A-Za-z0-9.+-]{0,31}$` else `other` — `Analytics.kt:211`, `AnalyticsRules.kt:42`
- [x] `push_open` {kind} for kinds chat_message / official_message / notification — `HydraAppViewModel.kt:130`, `Analytics.kt:80`
- [x] `sign_in` / `sign_out` events on user change; sign_out sends summary first; identify with public id only if matches `^[A-Za-z0-9_-]{1,200}$`; while signed in with a placeholder profile id (`me`, `guest`) nothing is sent until the real id arrives — `Analytics.kt:161`, `AnalyticsRules.kt:48`
- [x] `ui_summary` {screens: counts, screen_seconds, duration_s} sent 2 s after backgrounding; skipped if empty (no screens and < 1 s); seconds rounded to 0.1 — `Analytics.kt:192`, `AnalyticsRules.kt:54`
- [x] ⚠︎ Sampling: remote settings JSON (version must be 1, `enabled`, `mobile.percent`/`detailPercent` in 0..100), per-install random bucket 0..9999 persisted; usage on if bucket < percent*100; detail (screens) on if < detailPercent*100; fetch timeout 15 s; any failure = off — `AnalyticsRules.kt:21`, `Analytics.kt:135`
- [x] ⚠︎ Daily cap (UTC day): 60 events/day, 40 for `$screen` events; `$identify` exempt — `AnalyticsRules.kt:46`, `Analytics.kt:155`
- [x] Opt-out via `DisplayPreferences.usageAnalytics` (default true): optOut + reset + clear queue + clear identified id; disabled in debug/no token — `Analytics.kt:50`, `Analytics.kt:82`
- [x] Common props `app=mobile`, `environment=production`, `platform=android` (→ ios), `locale` (2-3 letter, default `en`), `app_version`; device/network detail props stripped; autocapture, replay, surveys, flags all off; identified-only person profiles — `Analytics.kt:104`, `Analytics.kt:111`, `Analytics.kt:247`

### Crash reports
- [x] One custom key, `screen`: the same names at the same moments as the screen event, `onboarding` included, whether or not usage analytics is on. No user id, name, email, message or game title — `CrashReports.kt:14`, `HydraAppViewModel.kt:130`
  ↳ iOS: `AppServices.showScreen` sets both. Like the screen event, the key waits until the app is on screen when a notification reply starts it in the background
- [x] Collected only from CI's production builds with the Firebase file; Debug builds and builds without the file send nothing — `build.gradle.kts:15`, `build.gradle.kts:51`, `AndroidManifest.xml:170`
  ↳ iOS: `HYDRA_CRASHLYTICS_ENABLED` and `GoogleService-Info.plist`. Staging sends nothing either: Android's staging builds from CI report to the staging Firebase project, and CI makes no iOS staging builds
- [x] A freeze is reported on Android (ANR) and not on iOS, where Crashlytics doesn't collect hangs: MetricKit logs them on the device

### Push handling
- [x] Push payload kinds: `chat_message` (senderId, senderDisplayName, seq, title, body, hasAttachments; optional messageText, attachmentCount, senderProfileImageUrl, createdAt), `official_message` (messageId, title, body, preview), `notification` (notificationId, type, variables, url, pictureUrl, title, body); all carry `recipientId` — `PushMessage.kt:3`
- [x] ⚠︎ Foreground app: push is NOT shown (live data covers it) — `HydraMessagingService.kt:23`
- [ ] ⚠︎ Only shown if payload `recipientId` == signed-in user id (checked before render and again under lock at post time, so sign-out/switch never leaks) — `HydraMessagingService.kt:27`, `PushNotifier.kt:70`
  ↳ iOS: iOS draws an alert push without running the app, and the Notification Service Extension can change it but not drop it, and has no session to check it against. The recipient is checked when it's tapped: a push for another account, or with no `recipientId`, opens nothing
- [ ] Render budget 8 s (`RENDER_TIMEOUT_MILLIS`) — `HydraMessagingService.kt:33`
  ↳ iOS: nothing to budget: the server writes the alert text (`PUSH_BACKEND.md`)
- [x] Notification not posted without notification permission — `PushNotifier.kt:63`
- [x] Chat push as a conversation: `MessagingStyle` with the sender as a `Person` (name = `title` ?: senderDisplayName, none → drop); each push appends to the friend's notification (read back from the active one, last 6 lines, duplicate `seq` dropped); line = `messageText`, else `body`, else `push_chat_image` "Sent you an image" / `push_chat_message` "Sent you a message"; text with attachments adds the `body` line after it; `setWhen` from `createdAt`; private, public version `push_chat_hidden` "New message"; channel Messages — `ChatNotifications.kt:98`, `ChatPush.kt:7`
  ↳ iOS: a communication notification. The `NotificationService` extension builds an `INSendMessageIntent` (sender `INPerson` with the avatar as `INImage`, `conversationIdentifier` = `chat:<senderId>`, no message text), donates it as incoming and delivers `content.updating(from:)`; when anything fails or time runs out, the original notification shows. Only `chat_message` pushes change. Each message stays its own notification with the server's text, and `thread-id` stacks them by friend. No name shows the plain notification instead of none, and iOS decides what a lock screen with hidden previews says
- [x] Chat sender avatar: `senderProfileImageUrl`, else the cached friends list (1 s), loaded through Coil's disk cache with a 2 s timeout and circle-cropped; fallback = initials (first letter of up to two words) on a colour picked from the user id. Your own lines have your picture, loaded the same way from the saved profile (1 s); no profile for that account = no picture — `ChatNotifications.kt:186`, `ChatNotifications.kt:190`, `ChatNotifications.kt:195`
  ↳ iOS: the same extension downloads it with the same 2 s cap and initials fallback (`ChatAvatar`). It can't read the app's friends list, so when the API leaves `senderProfileImageUrl` out of an oversized push, a friend with a picture gets the generated avatar. An extension has about 24 MB of memory: pictures over 5 MB, or over 16 megapixels (JPEG, PNG), 2.5 (WebP) or 1 (the rest), get the initials. iOS can't decode SVG, so `PixelAvatar` draws the generated avatar's pixels. Your own reply is never shown in a notification, so there is no picture of yours to load
- [x] Long-lived dynamic shortcut per friend (`chat:<id>`, `Person`, `LocusId`, opens the conversation), set on the notification from Android 11, so it lands in Conversations (on Android 10 that left an empty row in the app icon's menu); removed when the friend leaves the friends list and all of them on push unavailable/sign-out — `ChatNotifications.kt:229`, `ChatNotifications.kt:164`, `PushRegistrar.kt:66`
  ↳ iOS: no shortcuts; the donated `INSendMessageIntent` plays that role, grouped as `chat:<id>`. A friend who leaves the friends list loses their donations and notifications (`followDepartures`, `PushNotifier.forgetChat`), and push unavailable/sign-out deletes them all (`PushNotifier.clearAll`). A push that arrives after sign-out is donated again, because the extension has no session, and goes with the next sign-out. A Siri suggestion made from a donation opens the app, not the conversation
- [x] Chat actions: Mark as read (`ChatRepository.markRead(friendId, seq)` with the newest `seq` shown, then cancel) and Reply (`RemoteInput`, sent through `ChatRepository.send`, then marks read; the reply is appended as "You" silently, or with an italic `push_chat_reply_failed` "Couldn't send" line); both do nothing but cancel when another account is signed in, and Reply shows the failure when signed out — `ChatActionReceiver.kt:31`, `ChatNotifications.kt:139`
  ↳ iOS: Reply only. Leaving out Mark as read is a product decision; Android has it. The extension sets the category, the app registers it at launch (`ChatReplyCategory.swift`), and `ChatReplies` follows Android's rules in the background. The button in the field says "Send". A sent reply marks the chat read up to the newest `seq` among the friend's delivered notifications for the same account and the one answered. iOS can't edit a notification, so the reply isn't appended: once sent, the friend's notifications go. A reply that fails, or isn't sent within 22 s (Android puts no limit on the send, iOS gives a background action about 30), shows a silent local notification in the friend's stack with the text and "Couldn't send". If the reply still arrives after that, that notification goes and the reply counts as sent. iOS removes the notification answered by itself, also when nothing was sent. On a locked phone Reply asks to unlock, as Android's does
- [x] Notification push: body = server `body` (+ `title` only then) else locally rendered text from `fromPush(...)`/`notificationText(kind)`; big-text style; channel by type (`PushChannels.forNotificationType`) — `PushNotifier.kt:165`, `PushChannels.kt:20`
- [x] Official push: body = `body` ?: `preview` ?: `push_official_message` "You have a new message from Hydra"; title = `title` ?: `push_official_sender` "Hydra"; channel Hydra announcements — `PushNotifier.kt:107`
- [x] ⚠︎ Replace-by-tag: chat per `chat:<senderId>` (rebuilt with the new line appended), notification per `notification:<id>`, official per `official:<messageId>` (same tag replaces; separate id per conversation) — `PushMessage.kt:34`
  ↳ iOS: `apns-collapse-id` replaces notifications and official messages the same way. Chat messages don't replace each other: each has its own ID (`chat:<senderId>:<seq>`) and iOS stacks them by friend with `thread-id` (`PUSH_BACKEND.md`)
- [x] ⚠︎ Opening a friend's chat clears that friend's chat notifications, and only those: each time the chat comes on top with the app on screen (from the list, a profile or a push, back from a screen over it, or back to the app), without waiting for messages to load or for the bottom of the list. Under another screen or in the background it clears nothing. A message still being drawn when its chat opens isn't posted (`ConversationScreen.kt:210`, `HydraAppViewModel.kt:182`, `PushNotifier.kt:97`)
  ↳ iOS: Android has one notification per friend and iOS one per message, so iOS picks them from the delivered ones by `kind` and `senderId` (`PushMessage.chatNotificationIDs`), through the `\.clearChatNotifications` environment action. iOS draws the notification itself, so there's nothing pending to drop
- [ ] Channels (Android-only concept; iOS = categories/none), all in a "Hydra" channel group: "Messages" (high), "Friend requests", "Replies and comments", "Likes and upvotes", "Badges and gifts", "Other notifications" (unknown types, at most low), "Hydra announcements" (default) — `PushNotifier.kt:41`
  ↳ iOS: iOS has no channels; pushes group by the server's `thread-id`, and all but chat messages replace by `apns-collapse-id` (`PUSH_BACKEND.md`)
- [ ] ⚠︎ The old "Activity" channel's importance (including blocked) is copied to the five channels replacing it (capped at low for Other notifications) on the first run, then Activity is deleted; runs once (`channelsVersion`) — `PushNotifier.kt:41`, `PushChannels.kt:27`
- [ ] RetroAchievements notification types are dropped, not shown — `PushChannels.kt:20`
- [ ] Activity kinds and announcements group per channel with an InboxStyle summary (alerts only through children), rebuilt on post, dismiss and open, cancelled with its last child; chats stay ungrouped — `PushNotifier.kt:201`, `PushNotifier.kt:220`
- [x] `FRIEND_REQUEST_RECEIVED` with a sender id gets Accept and Decline, answered with that id only if the push's recipient is signed in, with repeat taps ignored while one is pending; success replaces it with "You're now friends with …" (accept) or removes it (decline); failure says it didn't work and opens the friend requests sheet — `PushNotifier.kt:165`, `PushNotifier.kt:114`, `PushActionReceiver.kt:33`
  ↳ iOS: no Accept or Decline on the notification, by product decision; Android has them. Tapping it opens the sender's profile, as on Android
- [ ] Non-chat pushes show `createdAt` as their time when it parses (capped at now) — `PushNotifier.kt:201`, `PushMessage.kt:31`
- [ ] Lock screen with hidden content shows the channel name for activity kinds and announcements — `PushNotifier.kt:213`
- [x] `clearAll()` on push unavailable/sign-out removes every delivered notification — `PushRegistrar.kt:62`
- [x] Registration: when `push.availability` is true → register token/installation id, retry with exponential backoff 5 s ×2 up to 5 min; when false → unregister, mark preference `registered` false — `PushRegistrar.kt:35`, `PushRegistrar.kt:77`, `PushRegistrar.kt:94`
- [x] Tap handling `openPush(data)`: parse kind → set `PushTarget`: chat → friend lookup (500 ms timeout on `friendsRepository.friends`) else fallback `UserSummary(senderId, senderDisplayName, no avatar, not subscriber)`; official → official chat; notification → `fromPush` + **markRead(id)** then target by kind; unknown kind/missing ids ignored — `HydraAppViewModel.kt:129`, `HydraAppViewModel.kt:176`
- [x] ⚠︎ Navigation runs only after nav is settled (waits frames); chat → `AppRoute.conversation(friendId:displayName:avatarURL:isCloudSubscriber:)`, official → `.officialChat`, notification → same target as tapping it in the list via `openNotificationTarget`, falling back to `.notifications` when it has no target; then target consumed — `PushEffects.kt:43`
- [x] ⚠︎ Intent ignored when re-launched from history (don't replay old push); handled on cold start only when no saved state, and on `onNewIntent` — `MainActivity.kt:32`, `MainActivity.kt:45`
- [x] Push pushes on top of current stack (no reset to tabs) — `PushEffects.kt:47`
  ↳ iOS: the same friend's chat already on top stays the only one, also when the push knows the friend by another name, picture or Cloud state (`AppRoute.isSameChat`).
- [x] Notification permission prompt: asked at most once ever (`permissionAsked` pref), only when push is available and not already granted, API 33+ — `PushEffects.kt:68`, `HydraAppViewModel.kt:163`

### Image cache / prefetch
- [x] Disk image cache 250 MB at `image_cache`; images served from disk offline — `HydraApplication.kt:43`, `HydraApplication.kt:55`
- [x] ⚠︎ Prefetch only when online AND unmetered (Wi-Fi), re-checked per image; debounce 3 s after library burst; order: own avatar + banner (only if profile has friendCode), all covers, then heroes+logos; dedupe, skip blank; stops at 70% of cache; decode size 64 px; skips ones already on disk — `ImagePrefetcher.kt:40`, `ImagePrefetcher.kt:49`, `ImagePrefetcher.kt:89`

## core/ui

### Account gating and toasts
- [x] `AccountAccess(signedIn, signIn)` environment; default signed-in (previews) — `Account.kt:18`
- [x] `SignInPrompt(icon,title,message)`: empty state with "Sign in" (`core_ui_sign_in`) button + log-in icon calling `signIn` — `Account.kt:25`
- [x] ⚠︎ `rememberSignInSnackbar`: toast with message and action "Sign in"; tapping the action performs signIn; scoped to caller's scope — `Account.kt:49`
- [x] Snackbar host + app coroutine scope are app-wide (toasts survive screen exit) — `UserUi.kt:33`, `UserUi.kt:35`

### Navigation helpers
- [x] Settled-navigation guard (see shell) — `SettledNavigation.kt:7`
- [ ] `ScrollToTopOnTabReselect`: no-op if list empty; if first visible index > 6 jump to item 6 first, then animate to 0 — `TabReselect.kt:14`, `TabReselect.kt:19`
  ↳ iOS: animates straight to the top edge (status-bar-tap style) without the jump-to-item-6 step; a reselect on a pushed screen first pops to the root, and a tap on the minimized bar counts at the root (see the shell) — `TabReselect.swift` (shell-owned). A `List` ignores `ScrollPosition`, so it uses `scrollToTopOnTabReselect(firstRow:)`, which scrolls the row with that `.id` to the top (nothing while no row has it, as Android's no-op on an empty list)
- [ ] Shared avatar (flies between destinations, key `avatar-<userId>`, once per user per screen, never inside sheet/dialog) and `search-header` shared bounds, 400 ms emphasized — `SharedAvatar.kt:39`, `SharedAvatar.kt:26`
  ↳ iOS: left out on purpose. SwiftUI has no shared element between pushed screens, and its nearest thing, the zoom navigation transition, lets a drag down close the page: at the top of a profile that took the pull to refresh, and it closed Search too. SwiftUI can't turn off only that drag, so both open with the normal push. The badges sheet uses the normal push too: inside a sheet the zoom hides the whole sheet while it runs

### LaunchGuard (external launches)
- [x] ⚠︎ `launch(key)` ignored while one pending; pending released when app resumes after leaving it, or after 2000 ms if the app never paused; exception releases immediately — `LaunchGuard.kt:25`, `LaunchGuard.kt:79`

### 18+ games
- [x] ⚠︎ Spoiler cover (`matureCover`): blur(radius) + black scrim of `dim`; on Android < 12 (no blur) opaque-ish 0.92 scrim instead — `MatureContent.kt:55`
- [x] ⚠︎ A hidden 18+ game: eye-off icon, "This game isn't available in the app" (`core_ui_adult_hidden_title`) / "18+ games are hidden. You can change this in your account settings on app.hydralauncher.gg." (`core_ui_adult_hidden_message`), outline "Back" button that closes the page. Shown when the API answers 404 `game/adult-content-hidden`, by the game page, achievements, comparison, reviews, review thread, game screenshots, a screenshot and the game's leaderboard; any other 404 keeps its own text. Recompilation pages keep "not found" — `AdultContent.kt`
- [x] Note under a list that left games out: plural `core_ui_adult_hidden_games`, centred, nothing at 0 — `AdultContent.kt`

### Gallery viewer (souvenirs + screenshots)
- [x] Full-screen black dialog, horizontal pager (keyed by item key), starts at `initialIndex` clamped — `GalleryViewer.kt:147`, `GalleryViewer.kt:179`
- [x] ⚠︎ Item types: souvenir (full = `screenshotUrl`) / screenshot (full = `imageUrl`→`thumbnailUrl`; filmstrip thumb = `thumbnailUrl`→`imageUrl`) — `GalleryViewer.kt:96`, `GalleryViewer.kt:111`
- [x] ⚠︎ Zoom: pinch 1×–5×, double-tap toggles 2.5× zooming toward finger, reset to 1× on every page change; pan clamped to frame; pager swipe disabled while zoomed (>1.01×); single finger only pans when zoomed — `GalleryViewer.kt:89`, `GalleryViewer.kt:161`, `GalleryViewer.kt:182`, `GalleryViewer.kt:281`, `GalleryViewer.kt:304`
  ↳ iOS: the pan that zooms and drags down to close is a UIKit pan (`ViewerPan`, HydraDesign) that only takes a drag that is vertical at 1×, or any drag while zoomed, and the pager's own scroll waits for it, so a sideways drag at 1× always pages (a SwiftUI drag on each page used to keep the pager from moving). `FullscreenImageViewer` uses the same pan
- [x] Single tap toggles chrome (top bar, dots, filmstrip, info) with fade; a11y action label `core_ui_souvenir_hide_details` "Hide details"/`core_ui_souvenir_show_details` "Show details"; chrome state saved across rotation — `GalleryViewer.kt:148`, `GalleryViewer.kt:199`
- [x] Zoom pill while zoomed: `core_ui_souvenir_zoom` "%1$s×" (1 decimal) + `core_ui_souvenir_zoom_reset` "Double-tap to reset" — `GalleryViewer.kt:232`, `GalleryViewer.kt:646`
- [x] ⚠︎ Load more: when current page ≥ size − 3 call `onLoadMore` (fires on every page/size change in that window) — `GalleryViewer.kt:94`, `GalleryViewer.kt:164`
- [x] Top bar: close (`core_ui_close` "Close"); counter `core_ui_souvenir_counter` "%1$d of %2$d" only when >1 item; screenshot Info button (`core_ui_screenshot_details` "Screenshot details") if handler given; souvenir "More options" menu (`core_ui_souvenir_more`) only if any of visibility/delete/report handlers exist — `GalleryViewer.kt:339`
- [x] Souvenir menu order: "Change visibility" (`core_ui_souvenir_visibility`, lock icon), "Delete souvenir" (`core_ui_souvenir_delete`, red), "Report souvenir" (`core_ui_souvenir_report`); each shown only if its handler is provided; menu closes before invoking — `GalleryViewer.kt:400`
- [x] Page dots: max 5 window centred on current, selected dot wide (18×6), others 6×6 at 0.35 alpha; hidden when <2 items — `GalleryViewer.kt:91`, `GalleryViewer.kt:436`
- [x] Filmstrip: 72×41 thumbs, current at full alpha with 2 dp border, others 0.6; auto-scrolls so selected sits 3rd; tap animates pager to page; a11y label counter; hidden when <2 items — `GalleryViewer.kt:457`
- [x] Info panel: icon (souvenir achievement icon / screenshot game icon), title (achievement name / `screenshotGameTitle`), line `"<game title> · <relative time of unlockedAt>"` for souvenir or `core_ui_gallery_screenshot_line` "Screenshot · %1$s" (relative capturedAt) for screenshot; tapping line opens game via `onGameClick(gameId)` only when both id and handler exist; souvenir tier pill; souvenir description up to 2 lines if not blank — `GalleryViewer.kt:496`
- [x] Like buttons: souvenir (`core_ui_souvenir_like` "Like souvenir"/`core_ui_souvenir_unlike` "Unlike souvenir", plural `core_ui_souvenir_likes`); screenshot (`core_ui_screenshot_like`/`unlike`, plural `core_ui_screenshot_likes`); heart filled in `Favorite` colour when liked; ⚠︎ no handler (or screenshot not approved) = static non-interactive pill — `GalleryViewer.kt:571`, `GalleryViewer.kt:580`, `GalleryViewer.kt:609`
- [x] Screenshot comments pill (message icon + count, a11y plural `core_ui_screenshot_comments`) only if `onScreenshotComments` given — `GalleryViewer.kt:587`
- [x] ⚠︎ Spoiler screenshot (`isSpoiler`, not revealed): covered, label "Spoiler, tap to reveal" (`core_ui_screenshot_spoiler`) with eye-off icon; tap reveals — `GalleryViewer.kt:154`, `GalleryViewer.kt:200`, `ScreenshotUi.kt:121`
- [x] Image a11y: souvenir `core_ui_souvenir_screenshot` "Screenshot for %1$s" (achievement name); screenshot uses its description — `GalleryViewer.kt:275`
- [x] Viewer draws under display cutout; back/outside dismisses — `GalleryViewer.kt:142`

### Screenshot components
- [x] Spoiler reveal state saved per screenshot id — `ScreenshotUi.kt:53`
- [x] Media 16:9; tap on covered = reveal, else open (a11y `core_ui_screenshot_open` "Open screenshot"); mature-style cover blur 18 dp dim 0.55; large uses `imageUrl`→thumb with thumbnail preview until full loads; no url → image icon placeholder; cache key = url without query — `ScreenshotUi.kt:61`, `ScreenshotUi.kt:118`
- [x] Stats chips: like chip (heart, filled+white when liked) toggleable only if `onLike` given AND `isApproved`; else static; comments chip only when `showComments` — `ScreenshotUi.kt:164`
- [x] Visibility badge only for own screenshots: Private → lock `core_ui_screenshot_only_me` "Only me"; FriendsOnly → friends icon `core_ui_screenshot_friends_only` "Friends only"; public no badge — `ScreenshotUi.kt:202`
- [x] ScreenshotCard: with `showAuthor` shows author avatar+name and relative createdAt chip over image; otherwise a game row below (icon, title, relative capturedAt) that opens the screenshot — `ScreenshotUi.kt:223`
  ↳ iOS: the author's avatar is the shared `UserAvatar` (the seeded picture on the user's colour, their letter when it can't load), as every other avatar. Android draws `owner.avatarUrl` on a blank `SurfaceLow` tile, which stays dark for someone with no picture — `ScreenshotUi.kt:259`
- [x] Game title fallback: title ?: "Custom game" (`core_ui_screenshot_custom_game`) if custom else "Unknown game" (`core_ui_screenshot_unknown_game`) — `ScreenshotUi.kt:308`

### Review components
- [x] ReviewCard: header author (avatar shared-element) or game (cover); score tag "N/5"; "Played for %1$s" (`core_ui_review_played_for`, hidden when 0 min); "Played with %1$s" (`core_ui_review_played_with`) when recompilation; date medium locale format — `SocialUi.kt:63`, `SocialUi.kt:137`, `SocialUi.kt:143`, `SocialUi.kt:251`
- [x] Body is HTML, trimmed, collapsed to 3 lines on card; if machine translated: toggle "Show original (translated from %1$s)" / "Hide original" (language name from code); original shown beneath in secondary colour tagged with its language and lifts line limit; toggle state saved per review id — `ReviewText.kt:51`, `ReviewText.kt:101`, `SocialUi.kt:146`
- [x] Card tap (when `onClick`) opens thread, a11y `core_ui_review_open` "Open review"; header tap opens author/game — `SocialUi.kt:100`
- [x] Votes: thumbs up/down counts with plurals (`core_ui_upvotes`/`downvotes`), highlighted when `myVote` matches; interactive only if `onVote` given; tapping own current vote still sends (view model decides toggle) — `SocialUi.kt:161`
- [x] "Reply"/"%d reply|replies" text button shown only for author header with `onClick` — `SocialUi.kt:179`
- [x] ⚠︎ Blocked author: card replaced by notice `core_ui_review_blocked` "Review from blocked user" (reply variant `core_ui_reply_blocked`) with "Show"; once shown a "Hide" button appears; state saved per review — `SocialUi.kt:73`, `SocialUi.kt:176`, `SocialUi.kt:254`
- [x] Options menu (`core_ui_review_options`) only if report or delete handler: "Report review" (flag) then "Delete review" (red); delete asks dialog `core_ui_review_delete_title` "Delete your review?" / `core_ui_review_delete_text` "Your review and every reply to it will be removed. This can't be undone." with "Delete review" (red) / "Cancel" — `SocialUi.kt:79`, `SocialUi.kt:191`
- [x] ReviewActions: ⚠︎ vote gated on signed in — guests get toast `core_ui_review_sign_in_to_vote` "Sign in to vote on reviews" + Sign in action — `ReviewActions.kt:33`, `ReviewActions.kt:103`
- [x] ⚠︎ One vote per review id per 500 ms, and none while one is in flight (`ActionCooldown`, second tap ignored); failure toast `core_ui_review_vote_failed` "Couldn't save your vote. Try again." — `ReviewActions.kt:86`
- [x] Delete: only if `canDelete` (default own review); toast `core_ui_review_deleted` "Review deleted" or `core_ui_review_delete_failed` "Couldn't delete your review. Try again." (Short duration) — `ReviewActions.kt:97`
- [x] ⚠︎ Report available only when signed in AND not own AND not deletable by you; opens report sheet; result toast from `ReviewReportResult` — `ReviewActions.kt:38`
- [x] Report sheet: title `core_ui_report_review` "Report review" / `core_ui_report_reply` "Report reply"; subtitle `core_ui_report_review_reason` "Why are you reporting this review?" / `core_ui_report_reply_reason`; radio reasons in order Hate speech, Sexual content, Violence, Spam, Personal information, Other (default Hate speech selected); details field placeholder "Details (optional)" (3–6 lines, sentence caps), hard cap 255 chars with counter "%1$d/%2$d"; "Report" button (flag icon); reason+text saved across rotation; submit closes sheet, then toast — `ReviewReport.kt:45`, `ReviewReport.kt:53`
- [x] Report toasts: Sent "Report sent. Thanks, moderators will review it."; AlreadyReported "You already reported this"; RateLimited "You've sent too many reports. Try again later."; Gone "This is no longer available"; Failed "Couldn't send the report. Try again." — `ReviewReport.kt:104`
- [x] Score tag, tier pill: Platinum (cyan gradient) / Rare (amber) / none — `SocialUi.kt:236`, `SocialUi.kt:307`

### Sort & filter helpers
- [x] `SortFilterAction` icon button "Sort & filter" (`core_ui_sort_and_filter`); when filters active shows 10 dp dot and state description "Filters on" — `SortFilter.kt:48`
- [x] Sheet title/subtitle, section (overline + optional action/footer + wrapping chips), chip: selected = white fill, unselected outlined, same size either way (no check, same weight), optional icon; optional long-press (collection options) with a11y label; radio role by default — `SortFilter.kt:74`, `SortFilter.kt:97`, `SortFilter.kt:119`

### Game cards
- [x] LibraryGameCard (2:3): cover with Steam cover fallbacks (`library_600x900_2x.jpg` → `library_600x900.jpg` → `header.jpg`, small first on cards, large first on `GameCover`) — `GameUi.kt:96`
- [x] ⚠︎ Classic games with no custom cover use ClassicsCover: blurred backdrop (Android 12+ only), art fit at 80% with 4 dp corner, aspect from loaded image — `GameUi.kt:182`, `GameUi.kt:113`
- [x] ⚠︎ Every small `GameCover` of a classic follows the same rule, at that place's own size and corner. Places that know your artwork show a custom cover cropped: game sheet header, Library search suggestions, hidden games, collection order, Home's recently played, the profile's game sheet and its recent games (`hasCustomCover` = `customLibraryImageUrl` is set). Places with only the catalogue's cover go by the shop alone: similar games, search results, trending, both leaderboards and a review's game header — `GameUi.kt:66`, `Mappers.kt:303`, `Mappers.kt:307`, `ProfileScreen.kt:1480`
- [x] Top-left: green "Playing" pill (`core_ui_library_playing`) when `playingNow`, else playtime pill; playtime short form when card < 200 dp wide; ⚠︎ manual-playtime shows warning triangle with a11y `core_ui_library_manual_playtime` "This playtime has been manually updated" instead of clock — `GameUi.kt:198`, `GameUi.kt:319`
- [x] Playtime text: <120 min → "N minute(s)" (short "Nm"); ≥120 → "N hour(s)" floored (short "Nh") — `GameUi.kt:465`
- [x] Top-right badges: store badge (Steam logo / Epic logo, "+" when both; a11y `core_ui_library_steam_badge`/`epic_badge`/`steam_and_epic_badge`) then console badge from `classicsBadgeLabel` (PS, PS2, PS3, PSP, GC, Wii, GB, GBC, GBA, N64, SNES, NES via regexes) only for classics — `GameUi.kt:350`, `GameUi.kt:481`
- [x] Achievement strip when total > 0: trophy, "X / Y", "NN%" (`achievementPercent`), or trophy icon once complete (gold; platinum cyan on profiles with `showPlatinum`/`isPlatinum` = total>0 and unlocked ≥ total); progress bar (platinum gradient when platinum) — `GameUi.kt:413`, `GameUi.kt:217`
- [x] Card a11y: "%1$s, %2$s played" + ", X of Y achievements" + ", Platinum"; long-press (when provided) labelled `core_ui_library_card_actions` "Game actions" — `GameUi.kt:283`
- [x] LibraryGameLargeCard: hero (→cover) art, centred logo (60% width, 45% height) or 2-line bold title when no logo; store, playtime, console badges top-right; default height 188 dp — `GameUi.kt:225`
- [x] 2:3 `GameCover` with gamepad placeholder icon — `GameUi.kt:63`

### Users, leaderboards, misc
- [x] ⚠︎ Avatar: `avatarUrl` else generated pixel avatar `<API>avatars?seed=<urlencoded id>`; tile colour deterministic from id hash over 12-colour palette, `me` = BrandBlue; presence orb: null/Unknown none, Offline grey, InGame/Online green — `UserUi.kt:37`, `UserUi.kt:44`, `UserUi.kt:52`, `UserUi.kt:73`
- [x] `GameActivityLine`: game icon (→cover), title, " · <formatPlaytime(sessionMinutes)>" — `UserUi.kt:93`
- [x] Leaderboard values: Duration < 120 min → "N min" (≥1 if >0, 0 if 0) else "N h" with 1 decimal when <10 h else 0 decimals; Days plural `core_ui_leaderboard_days`; Count locale integer — `LeaderboardUi.kt:74`, `LeaderboardUi.kt:81`
- [x] LeaderboardRow 56 dp: rank strip (gold/silver/bronze gradient for ranks 1–3 when `medal`), banner background, avatar, name bold, "You" chip (`core_ui_you`) for viewer, trend subtitle, value right; viewer row has distinct surface — `LeaderboardUi.kt:93`, `LeaderboardUi.kt:176`
- [x] `RankGapMarker`: three dots between non-adjacent ranks — `LeaderboardUi.kt:191`
- [x] Tested medal (Platinum/Gold/Silver/Bronze/Untested) labels `core_ui_tested_*`; Untested uses dash mark — `RecompilationUi.kt:34`, `RecompilationUi.kt:61`
- [x] RowPageButtons: prev/next chevrons ("Show previous" / "Show more") page a horizontal row by items fully in view; hidden when row fits; each disabled at its edge — `RowPageButtons.kt:25`, `RowPageButtons.kt:58`
- [x] Formatters, in the device language: `formatPlaytime` ("8m", "1h 12m" only when hours<10 and minutes≠0, else "18h"; "18 ч" in Russian); `formatRelativeTime` ("Now" under 1 min, else system relative span, `resolution` and `inSentence` as Android); `formatCompact` (the language's compact units, one decimal at most: "1.2M", "1,2 млн"); rating 1 decimal; percent integer ≥10 else 1 decimal, with the language's decimal separator; `languageName` title-cased display name, unknown → upper-cased code — `Formatters.kt:8`, `Formatters.kt:16`, `Formatters.kt:22`, `Formatters.kt:30`, `Formatters.kt:32`, `Formatters.kt:39`
- [x] Legal links: `https://legal.hydralauncher.gg/{privacy-policy,terms-of-use}.html`, with `/pt-BR` prefix when device language is `pt` — `LegalLinks.kt:5`
- [x] Display preferences environment (`LocalDisplayPreferences`) provided from `displayPreferencesRepository.preferences` — `DisplayPreferencesUi.kt:6`, `HydraApp.kt:215`

### core/designsystem behaviours worth checking
- [x] ⚠︎ `rememberAnimationsEnabled`: false when system animation scale is 0 ("Remove animations") — decorative motion must stay still (iOS: `accessibilityReduceMotion`) — `Motion.kt:10`
- [x] Favorite heart: fill 150 ms, pop (scale 0.82, 350 ms spring-ish), 8-dot burst (25 dp reach, ±16° jitter, up to 70 ms delay, 600 ms); animates on taps only, not on initial favorited state; `enabled=false` dims but stays tappable to explain why — `FavoriteButton.kt:46`, `FavoriteButton.kt:110`
- [x] Fullscreen image viewer: pinch 1–5×, double-tap 2.5× toward tap, pan while zoomed, vertical drag at 1× to dismiss (threshold 280 px, backdrop fades while dragging, snaps back otherwise), close button, draws under cutout — `FullscreenImageViewer.kt:36`, `FullscreenImageViewer.kt:62`, `FullscreenImageViewer.kt:104`
  ↳ iOS: a swipe from the left edge stands in for Android's system back in the full-screen covers (`EdgeSwipe`, `closesOnEdgeSwipe`): this viewer, the gallery viewer, the trailer viewer and the classic's cover. The picture follows the finger and springs back when the swipe is taken back; while a picture is zoomed the drag pans it instead.
- [x] Section headers: a count that is only a number shows in `CountBadge` (Indicator background, Body text), a count in words stays grey text; title and count are read as one heading — `Layout.kt` `SectionHeader`
- [x] Hero scroll fade: hero stays pinned, fades into background over fade distance with parallax; top-bar fill over 48 dp and title fade over 24 dp — `HeroScroll.kt:22`, `HeroScroll.kt:44`
- [ ] Pull-to-refresh box styled `SurfaceHighest` container, `Muted` indicator — `PullToRefresh.kt:29`
  ↳ iOS: native `.refreshable` refresh control; no Material container to style (tint would have to come from the app)
- [x] ⚠︎ `HydraHaptics`: haptics named by outcome (tap, tick, toggle on/off, threshold, success, error, celebrate), one shared 60 ms throttle that outcomes override and hold for 180 ms (celebrate 450 ms); main buttons, tabs, segments, chips, sheet chips, favorites, votes and likes (signed in, switching on only) and reactions, both only when the tap counts and not during the 500 ms pause, review stars (tap and slide), swipe-to-reply, media thumbnails, timeline notches; success/error on library adds, review posts, friend and profile results, friend code copies; celebrate on a new friend and on finishing onboarding — `Haptics.kt`, `VoteHaptics.kt`
  ↳ iOS: `HydraHaptics` (HydraDesign) queues cues that `hydraHapticsHost()` on the root view plays with `sensoryFeedback`, so the System Haptics setting governs them as Android's touch feedback setting does. Android's composed patterns map to the system impacts, `.selection`, `.success` and `.error`; celebrate plays three rising impacts. Pull-to-refresh keeps the system refresh control's own haptic instead of Android's threshold tick. Radio rows, the composer shake, long presses and the gallery's like keep their local `sensoryFeedback`.
- [ ] `HydraTabRow` labels (`titleSmall`, in sp) grow with the font scale, on one line — `Tabs.kt:136`, `Tabs.kt:170`
  ↳ iOS: the system segmented control's titles keep one size, so up to the largest standard size (`HydraTabRowLayout.segmentedLargestSize`, xxxLarge) the native control stays, and at the accessibility sizes the row draws as capsule tabs, whose labels grow and scroll sideways rather than truncate
- [x] Tabs with a `count` show it as a `CountBadge` beside the label — `Tabs.kt`
  ↳ iOS: the segmented control can't draw a badge, so rows with counts (achievements, notifications, a recompilation's Overview and Releases) are capsule tabs at every text size. The last two stay capsules while their count is hidden at 0 or still loading, so the row doesn't change shape. The selected tab is scrolled into view when the row appears, as Android's scrollable row does. One white pill slides between the tabs (`HydraMotion.quick`), so it never fades on the way
- [x] `FlowRow` measures each child with the row's width, so a long label wraps and its row grows (sort & filter chips, game tags) — `SortFilter.kt:108`
  ↳ iOS: `FlowLayout` measures a child wider than the row again at the row's width, so its wrapped height counts
- [ ] Icons are sized in dp, so they keep their size at any font scale — `HydraIcons.kt`
  ↳ iOS: `HydraIconImage` scales `size` with Dynamic Type (relative to a text style), SF Symbols included: with no font around it, the symbol gets a font from `size`, so it follows `.dynamicTypeSize` inside `List` rows too. A font set around it still sizes the symbol. A screen that needs Android's fixed size pins it (`.dynamicTypeSize(.large)`)

### Possible gaps (no iOS equivalent planned)
- Chat message sound (`SoundPool`, 0.35 volume, plays on every incoming chat message app-wide): no AVAudio/AudioToolbox usage found in `ios/` — `ChatMessageSound.kt:12`, `HydraAppViewModel.kt:57`
- Android back handling: tab "back goes to Home" (`BackHandler`) has no iOS equivalent (no system back); decide whether to keep or drop — `HydraTabsShell.kt:43`
- Predictive back / `enableOnBackInvokedCallback`: iOS interactive pop gesture only; confirm custom slide-over motion is dropped in favour of the native push — `NavMotion.kt:22`, `AndroidManifest.xml:14`
- Notification channels (Messages / Activity / Hydra announcements) with importance levels: iOS has no channels; confirm whether categories/thread identifiers are needed — `PushNotifier.kt:28`
- Android 12- blur fallback scrim (0.92) for spoiler covers: iOS always blurs, fine unless min target differs — `MatureContent.kt:55`
- Image prefetch gated on "unmetered" network (Wi-Fi): iOS has `RemoteImagePrefetcher`/`NetworkPath`, verify it uses `isConstrained/isExpensive` and the 3 s settle, 70% share, 64 px decode — `ImagePrefetcher.kt:40`
- `FileProvider` / `shared_files` XML paths (file sharing) and `allowBackup`/`dataExtractionRules` backup configuration have no iOS counterpart declared — `AndroidManifest.xml:12`, `AndroidManifest.xml:32`
- Firebase installation-id registration, `FirebaseApp` guard and `awaitResult` bridging: replaced by APNs token flow; verify the iOS registrar still posts an installation id/token through `push.register` with same 5 s→5 min backoff — `PushRegistrar.kt:35`, `PushRegistrar.kt:49`
- Push `ACTION_OPEN` single-top intents and "launched from history" guard: iOS needs an equivalent to avoid replaying a stale push on relaunch — `PushIntents.kt:9`, `MainActivity.kt:45`
- Portrait lock (`screenOrientation=portrait`): confirm iOS Info.plist restricts orientation — `AndroidManifest.xml:24`
- Remove-animations (`ANIMATOR_DURATION_SCALE`) honouring: map to `accessibilityReduceMotion` everywhere motion is decorative — `Motion.kt:10`
## game (`feature/game`)

Scope: everything except Achievements*/CompareAchievements*. Strings in `android/feature/game/src/main/res/values/strings.xml`. No analytics calls exist anywhere in this module (grep: none). Routes in `GameNavigation.kt`.

### Navigation / routes (GameNavigation.kt)
- [x] `GameRoute(gameId, fromSurprise=false)` -> `AppRoute.game(gameId:fromSurprise:)`; `ReviewsRoute(gameId, recompilationSlug?, recompilationName?)` -> `AppRoute.reviews`; `ReviewThreadRoute(gameId, reviewId, recompilationSlug?)` -> `AppRoute.reviewThread` — `GameNavigation.kt:23`
  ↳ iOS: `RouteDestination` maps `.game`, `.achievements`, `.compareAchievements`, `.reviews` and `.reviewThread` to their screens with every parameter (including `fromSurprise`, slug and name).
- [x] Recompilation reviews open `ReviewsRoute("classics:<objectId>", slug, name)` (gameId prefixed with `LibraryGame.CLASSICS_SHOP`) — `GameNavigation.kt:65`
  ↳ iOS: `RecompilationRoutes.reviews` builds `.reviews(gameId: "launchbox:<objectId>", slug, name)`; the Reviews page uses the slug and name for the title, the port summary and its reviews, and hands the slug on to the thread. Tested.
- [x] Game page's review tap passes slug=null; Reviews page's review tap passes its own `recompilationSlug` on to the thread — `GameNavigation.kt:94`, `GameNavigation.kt:120`
  ↳ iOS: `GameRoutes.reviewThread` is used by both: the game page passes no slug, the Reviews page passes `model.recompilationSlug`. Tested.
- [x] ⚠︎ "Next suggestion" REPLACES the current game (pops it inclusive, pushes `game(fromSurprise:true)`), not a plain push — `GameNavigation.kt:42`
  ↳ iOS: `GameViewModel.rollSuggestion(on:)` calls `\.stack.replaceTop(.game(gameId:fromSurprise: true))`; tested with a capturing `StackAction`. `TabShell` keys each pushed screen by its route (`.id(route)`), so the replaced route builds a new game page instead of keeping the old one's state.
- [x] ⚠︎ `navigateBackToGame`: pops if previous entry is the same game, else pushes `game` (used by sibling screens) — `GameNavigation.kt:49`
  ↳ iOS: Android's two callers are the recompilation page and the leaderboard screens; both call `@Environment(\.stack).back(to:orPush:)` matching `.game` with the same id (classics ids keep their `launchbox:` prefix, so they match only themselves). `CompareAchievementsScreen` and the other Game screens use a plain push, as Android's `navigateToGame` does. Tested for the recompilation page.
- [x] Every destination wrapped in `ProvideNavTransition` (shared-avatar transitions) — `GameNavigation.kt:87`
  ↳ iOS: each tab stack provides the shared namespace once (`TransitionScope` in `TabShell`), so no per-destination wrapper is needed. Game's avatar sources match Android's `shared = true` uses: the review card author, the thread's review author and each replier's first reply. No Game destination is a shared-avatar target.

### Game page (GameScreen / GameViewModel)
States
- [x] Loading: skeleton (hero block 280dp, title/byline/button/16:9 media/72dp blocks, no shimmer) + top bar with back, empty title — `GameScreen.kt:378`, `GameScreen.kt:1390`
- [x] NotFound (details load returned not-found): `EmptyState` search icon, "Game not found" (`game_not_found`) / "This game isn't in the catalogue." (`game_not_found_message`), Outline button "Back" (`game_back`) = onBack — `GameScreen.kt:383`, `GameViewModel.kt:124`
- [x] Error: info icon, "Couldn't load this game" (`game_error`) / "Check your connection and try again." (`game_error_message`), button "Retry" (`game_retry`) -> `viewModel.retry()` AND `recompilationsViewModel.retry()` — `GameScreen.kt:397`, `GameScreen.kt:282`
- [x] Success: scrolling page with hero, fading transparent top bar that fills solid as hero scrolls under it — `GameScreen.kt:409`
  ↳ iOS: the system bar over an edge-to-edge hero; its soft scroll-edge effect stays hidden until the hero has gone under the bar, which reads as Android's fill.
- [x] Details load via `catalogueRepository.gameDetails(gameId)` with retry + quiet refresh (`LoadAttempts`) — `GameViewModel.kt:119`
Top bar (`GameTopBar`)
- [x] 64dp bar: back button (a11y `game_back`), title = game title fades in+rises 8dp as page title slides under bar; scrim behind buttons fades out as bar fills — `GameScreen.kt:676`, `GameScreen.kt:170`
  ↳ iOS: the title is the bar's principal item, faded and raised by `HeroBarState`. The heart and More draw their own glass circles (`sharedBackgroundVisibility(.hidden)`) where Android has scrim circles, and keep them as the bar fills.
- [x] Heart button: label `game_favorite_add` "Add to favorites" / `game_favorite_remove` "Remove from favorites"; disabled when signed out; tap = `toggleFavorite` if in library else `onAddAsFavorite` — `GameScreen.kt:456`
- [x] "More" (`game_options` "Game options") button shown only when `inLibrary`; opens options sheet — `GameScreen.kt:465`
- [x] Options sheet: the Library's game sheet, from Collection down to "Remove from library", with its dialogs and its Properties page; its header doesn't open the page it's on. It opens once the library is loaded — `GameScreen.kt:370`, `GameMenu.kt:45`
  ↳ iOS: a system `Menu` that opens from the button (`GameMenuItems` in `GameMenu.swift`), the same content as the long press on a Library card. `libraryGameMenu`, which the app target puts around `GameScreen`, hands it to the page through `@Environment(\.gameMenu)`. Its `LibraryViewModel` starts with the page, listens to the library already in memory, makes no request and skips the grid's sorting. The button shows once the library says the game is yours, as on Android, and stays disabled until the menu has the game too, so the menu never opens empty.
- [x] What the options change shows on the page at once: favourite, playtime and "Set manually", custom hero and logo, your unlocks after a reset of the achievements, and "Add to library" in place of the options once the game is removed or hidden — `NetworkCatalogueRepository.kt:390`, `GameViewModel.kt:159`
Library actions
- [x] Add (button or heart-when-not-in-library): signed out -> sign-in snackbar `game_sign_in_to_add` "Sign in to add games to your library" (heart: `game_sign_in_to_favorite` "Sign in to favorite games"), snackbar has "Sign in" action that triggers sign-in — `GameScreen.kt:287`, `GameScreen.kt:305`, `Account.kt:49`
- [x] ⚠︎ Offline guard: offline -> snackbar `game_offline` "You're offline. Try again once you're connected." and NO action; applies to add, favorite toggle — `GameScreen.kt:290`, `GameViewModel.kt:169`
- [x] Add success -> snackbar `game_added_snackbar` "Added to your library" with action "Undo" (`game_undo`) -> `undoAdd` (remove). Snackbar duration Short — `GameScreen.kt:293`, `GameScreen.kt:225`
- [x] ⚠︎ Heart on a game not in library = `addToLibrary(favorite=true)`: add, then toggle favorite only if add returned true; shows added snackbar+undo — `GameViewModel.kt:176`
- [x] ⚠︎ Library ops are serialised by an atomic busy flag: a 2nd tap while busy returns false (no snackbar); Undo taps while busy are QUEUED (last wins) and run after the current op — `GameViewModel.kt:196`
- [x] Favorite toggle has no snackbar — `GameScreen.kt:303`
Hero & header
- [x] Hero 280dp: artwork (`heroUrl`) pinned and fades out on scroll (collapse at 280-96dp), top scrim gradient, bottom fade into background, logo (200x96, bottom-start, fades as it slides under bar) — `GameScreen.kt:740`, `GameScreen.kt:152`
- [x] ⚠︎ Text title shown only when no logo URL or logo failed to load (`onLogoError`) or non-classics layout rule — `GameScreen.kt:558`
- [x] Byline (1 line, secondary) if non-empty — `GameScreen.kt:928`
- [x] Stats line (if stats != null): people icon + "`%s` playing" (`game_stat_players_inline`, `formatCompact(activePlayers)`), then if rating != null star + "`%s` rating" (`game_stat_rating_inline`, `formatRating` 1 decimal) — `GameScreen.kt:949`
- [x] ⚠︎ Library line crossfades: not owned -> "Add to library" button (`game_add_to_library`, plus icon) tinted with ARTWORK ACCENT; owned -> playtime line; both min 48dp so nothing jumps — `GameScreen.kt:938`
- [x] Playtime line: clock icon + "Played for `%s`" (`game_played_for`, `formatPlaytime`) or "You haven't played this yet" (`game_not_played_yet`) when 0 min; second line "Last played `%s`" (`game_last_played`, relative day string) only if played and lastPlayedAt set; "Set manually" pill (`game_playtime_manual`) when manualPlaytime && played — `GameScreen.kt:975`
- [x] ⚠︎ Artwork accent: Palette vibrant -> darkVibrant -> dominant of hero (256px), HSL: skip if sat<0.2; sat>=0.45, light clamp 0.40-0.55, text white vs #151515 by contrast>=4.5, darken 0.03 up to 8 steps, else fallback white button; animates 450ms — `ArtworkAccent.kt:41`, `ArtworkAccent.kt:74`
  ↳ iOS: `ArtworkPalette` ports `ColorCutQuantizer` and the vibrant targets in Android's order, sampling as Coil's 256 decode plus `scaleBitmapDown` do. The label takes the accent's WCAG ink, not the button's luminance rule.
Classics (shop == classics shop)
- [x] ⚠︎ Classics hero layout (unless display pref `classicsUseHeroLayout`): blurred cover (24dp blur, 1.1x scale, dark overlay .48, .72 w/o blur support), cover art fitted in 110x132 with its border, corners and shadow on the art itself (no bars beside it), no cover when the game has none, 2-line title, platform badge (`classicsBadgeLabel(platform) ?: platform`) — `GameScreen.kt:811`, `GameScreen.kt:588`, `GameUi.kt:148`
- [x] ⚠︎ Classics bookmark: 5 diagonal colour bands (F8C802, FC5812, FB0026, C80078, 7300A4) from the screen's own corner, under the status bar, staggered 120ms, 320ms each, easing (0.33,1,0.68,1); alternate band direction; plays once per game (`bookmarkPlayed` saved); hidden by pref `hideClassicsBookmark`. Each band plays the desktop's tv-effect clip (`classics_tv_effect.webp`, 160dp of it centred on the band) blended `overlay` at 0.3, has a 1.5dp white 25% highlight on its inner edge, and a black 42% shade fades from the top of the screen to 16dp below the status bar over the bands — `ClassicsBookmark.kt`
  ↳ iOS: Canvas in a TimelineView; the clip's frames are decoded once with ImageIO and keep their own delays. The clip pauses once the hero has faded out, and holds one frame with Reduce Motion.
- [x] ⚠︎ Classics strip: the same 5 bands, 1dp each, along the bottom of the top bar once it is solid (`fill` reaches 1): they draw in from alternating ends with the bookmark's timing and play the same clip, tiled every 160dp; they fade with `fill`, a band cut short carries on from where it was without its delay, and at `fill` 0 they reset. Shown when the bookmark would be — `ClassicsBookmark.kt`, `GameScreen.kt` (`GameTopBar(classic)`)
  ↳ iOS: under the glass bar, at the top of the safe area, driven by `HeroBarState.fill`.
Hidden 18+ game
- [x] The hidden page replaces the whole content, with no trailer and no actions — `GameScreen.kt`
- [x] ⚠︎ Steam is asked only after the API has answered for the game, and for a game the API doesn't know, Steam's own marks 3 and 4 (`content_descriptors.ids`) hide it while 18+ games are hidden — `NetworkCatalogueRepository.kt`
Sections (order, each conditional)
- [x] 1 media carousel if `media` non-empty — `GameScreen.kt:571`
- [x] ⚠︎ Review prompt balloon if `reviewGate.showPrompt` and no own review: floats over the bottom of the page (12dp sides, 16dp above the navigation bar, max 560dp wide, fades in and out), "Maybe later" borderless and "Yes" (min 72dp) at the end; the list's end scrolls clear of it; "Next suggestion" hides while it shows — `GameReviews.kt` (`ReviewPromptBalloon`), `GameScreen.kt`
  ↳ iOS: a glass balloon in the scroll view's bottom `safeAreaInset`.
- [x] 3 achievements preview if `achievementsTotal > 0` — `GameScreen.kt:583`
- [x] 4 About if description non-blank or genres non-empty — `GameScreen.kt:593`
- [x] 5 PC versions (recompilations) if any — `GameScreen.kt:597`
- [x] 6 Ranking if `ranking.visible` — `GameScreen.kt:600`
- [x] 7 Cloud entry if `cloudActive` — `GameScreen.kt:603`
- [x] 8 Screenshots if preview != null — `GameScreen.kt:606`
- [x] 9 Reviews header + up to 3 review cards + "See all" — `GameScreen.kt:615`
- [x] 10 Similar games if non-empty; 11 Languages if non-empty; 12 System requirements if present; 13 Details (always evaluated, hidden if no rows and no pegi) — `GameScreen.kt:656`
- [x] Bottom padding 24dp + nav bar inset; section gap 24dp — `GameScreen.kt:549`, `GameScreen.kt:177`
About
- [x] "About" header; genre tags (flow, 8/6 gaps); description 5 lines collapsed with 24dp bottom fade when overflowing; "Read more" (`game_read_more`, chevron down) / "Show less" (`game_show_less`, chevron up) only if overflowing or expanded; expanded state saved — `GameScreen.kt:1066`, `GameScreen.kt:731`
Achievements preview (tap "See all achievements" `game_see_all_achievements` -> `AppRoute.achievements(gameId:)`)
- [x] Header "Achievements" + count plural `game_achievements_count` ("1 achievement"/"N achievements") — `GameScreen.kt:1126`
- [x] Progress bar = unlocked/total (0 if not in library); label: in library -> plural `achievements_unlocked_of` "N of M unlocked"; signed in but not in library -> `game_achievements_track_hint` "Add to library to track progress"; signed out -> `game_achievements_sign_in_hint` "Sign in to track progress" — `GameScreen.kt:1138`
- [x] ⚠︎ Cloud note under the progress bar, the same one with the same rule as on the achievements screen (`GameUiState.Success.showCloudNote`). See `GameScreen.kt` (`AchievementsSection`), `GameViewModel.kt`
- [x] ⚠︎ Preview rows: drop hidden && locked achievements unless pref `showHiddenAchievementDescriptions`; if in library sort by unlockedAt desc (nil last); take 4 — `GameScreen.kt:1156`, `GameScreen.kt:175`
- [x] Row (64dp): 44dp icon (locked: 0.2 saturation, 0.6 alpha, lock badge "Locked"; unlocked in library: check badge "Unlocked" — a11y `game_achievement_locked/unlocked`), name, secondary = "`%s` of players" (`game_achievement_rarity`, `formatPercent`: >=10 integer% else 1 decimal) else description; trailing badge "Rare" (`game_achievement_rare`, warning tone) if `isRare`, else if rarity nil and points != nil "`N` pts" (`game_achievement_points`) — `GameScreen.kt:1182`
Recompilations ("PC versions", `game_pc_versions`)
- [x] Card per recompilation: 44dp icon, name, tested medal + "`<tested level label>` · `<author>`", chevron; tap -> `AppRoute.recompilation(objectId:slug:)` — `GameRecompilations.kt:83`
- [x] ⚠︎ Loads `repository.forGame(gameId)` only if recompilations feature `enabled`; reloads when enabled/online/retry changes; failures swallowed silently; empty list when disabled — `GameRecompilations.kt:62`
Ranking section ("Ranking", `game_ranking_title`)
- [x] ⚠︎ Visible only if leaderboards features.enabled AND `hasBoard(gameId)` (shop in steam/epic/launchbox and non-blank object id) AND a board resolved (if no metric/board, section hides) — `GameRankingViewModel.kt:65`, `GameRankingViewModel.kt:102`
- [x] Segmented Global/Friends (`game_ranking_global`/`game_ranking_friends`) only if `features.extended && signedIn`; scope forced Global otherwise; segmented This week/All time (`game_ranking_week`/`game_ranking_all_time`), default Week+Global — `GameRanking.kt:60`, `GameRankingViewModel.kt:69`
- [x] Metric chips (scroll row) only if >1 metric and extended; titles "Playtime" (`game_ranking_metric_playtime`) / "Play streak" (`game_ranking_metric_streak`) else metric.label; selecting uses cached boards (no refetch), remembered in `metricId`; falls back to playtime then first metric — `GameRanking.kt:80`, `GameRankingViewModel.kt:122`
- [x] Board fetch `gameBoards(gameId, period, scope, CARD_BOARD_SIZE=10)`; viewer fetched first if signed in (errors -> nil); any filter/retry change resets to Loading — `GameRankingViewModel.kt:85`
- [x] Loading: 3 skeleton rows 56dp; Failed: "Couldn't load the ranking." (`game_ranking_error`) + outline "Try again" (`game_ranking_retry`) — `GameRanking.kt:92`
- [x] Rows: top 5 entries (`CARD_ROWS`), medals+tinted; viewer row appended if not in top 5 (from entries or `board.viewer` standing with rank); gap marker if viewer rank > last top rank + 1; row tap -> `AppRoute.profile` for that user — `GameRanking.kt:148`
- [x] ⚠︎ Viewer nudge subtitle: rank 1 -> "You lead this ranking" (`game_ranking_leading`); gap to rank above >0 -> "`%1$s` to reach #`%2$d`" (`game_ranking_to_rank`); else (global only) gap to `viewer.toTop` -> "`%1$s` to reach the top `%2$d`" (`game_ranking_to_top`); values formatted by metric kind — `GameRanking.kt:187`
- [x] Empty (no entries and viewer has no rank): Friends -> "None of your friends are on this ranking yet." (`game_ranking_empty_friends`); Week -> "No one played this week." (`game_ranking_empty_week`) + button "View all-time ranking" (`game_ranking_see_all_time`) switching period to AllTime; else "No one on this ranking yet." (`game_ranking_empty_all`) — `GameRanking.kt:136`
- [x] After rows: Friends scope and nobody else -> empty_friends; else nobody else -> "Only you so far." (`game_ranking_solo`) — `GameRanking.kt:160`
- [x] "View full ranking" (`game_ranking_view_full`) -> `AppRoute.leaderboard(period:scope:metricId:gameId:title:coverURL:)` with current period/scope/metric, game title+cover — `GameRanking.kt:114`, `GameScreen.kt:275`
Cloud entry
- [x] Removed: the game page no longer links to its cloud saves — `GameScreen.kt`
Screenshots preview
- [x] ⚠︎ Preview loads only if screenshots `features.enabled` (re-collected on feature change/reload): first `myGameScreenshots(gameId)`; if mine non-empty show up to 4 as "My Screenshots" (`game_screenshots_mine`); else community `gameScreenshots(gameId, Top)` up to 4 as "Community Screenshots" (`game_screenshots_community`); on community failure section hidden; errors swallowed — `GameViewModel.kt:141`, `GameViewModel.kt:153`
- [x] ⚠︎ Live changes (`screenshotsRepository.changes`) applied to preview; if "mine" preview becomes empty, reload preview (falls to community) — `GameViewModel.kt:145`
- [x] ⚠︎ Pref `hideCommunityScreenshots` + community preview: heading flips to "My Screenshots", body shows "No screenshots for this game yet." (`game_screenshots_empty`) — `GameScreenshots.kt:36`
- [x] 2-column grid; thumbnails with reveal (spoiler) + stats overlay (likes read-only, comments count if `showComments`); tap -> `AppRoute.screenshot(ownerId:screenshotId:browse:)` with browse = all shown refs; "View all" (`game_screenshots_view_all`) shown if preview non-empty -> `AppRoute.gameScreenshots(gameId:title:mine:)` — `GameScreenshots.kt:50`, `GameScreenshots.kt:65`
Similar games / Languages / Requirements / Details
- [x] "Similar games" (`game_similar`): horizontal row of 2:3 covers (112dp, 12 gap) + 1-line title; tap -> `AppRoute.game(gameId:)`; wide layouts size covers from width and show paging chevrons — `GameScreen.kt:1345`
- [x] "Languages" table (`game_languages`): header Language / Captions / Audio; each row has captions check always, audio check or X (a11y `game_languages_audio`/`game_languages_no_audio`); first 6 rows, "Show more" (`game_languages_show_more`) / "Show less" toggles when >6 — `GameCompatibility.kt:35`, `GameCompatibility.kt:62`
- [x] "System requirements" (`game_requirements`): collapsed by default; header row tappable (chevron; a11y `game_requirements_show` / `game_show_less`); expanded: segmented Minimum/Recommended (`game_requirements_minimum`/`_recommended`) only if both exist, default first available; body = HTML rendered as styled text in a card — `GameScreen.kt:1300`
- [x] "Details" card rows (omit blank): Platform, Regions (comma-joined: USA/Europe/Japan/Korea/Asia), Developer, Publisher, Release date; last row Age rating if pegi; whole section hidden if no rows and no pegi — `GameScreen.kt:1251`
Review prompt / gate (GameReviews.kt, GameViewModel)
- [x] ⚠︎ `reviewGate`: reviewed = `hasReviewed == true` || any own review in details; enoughPlaytime = playtime >= 60 min; `canRate = !reviewed && (!signedIn || enoughPlaytime)`; `locked = signedIn && !reviewed && !enoughPlaytime`; `showPrompt = signedIn && inLibrary && enoughPlaytime && hasReviewed == false && now - dismissedAt < 7 days is false` — `GameReviews.kt:91`, `GameReviews.kt:104`
- [x] ⚠︎ `hasReviewed` re-fetched on every resume and on sign-in change (nil when signed out; failure keeps previous); re-fetched when a review is deleted elsewhere (`deletedReviews.drop(1)`) if currently true — `GameScreen.kt:239`, `GameViewModel.kt:90`, `GameViewModel.kt:136`
  ↳ iOS: on appear, sign-in change and scene activation; each check cancels the one before, so a late answer never overwrites a newer one.
- [x] Prompt card: "You seem to have enjoyed this game" (`game_review_prompt_title`) / "Would you like to leave a review?" (`game_review_prompt_message`); buttons "Maybe later" (outline, `game_review_prompt_later`) -> `dismissReviewPrompt` (stores now millis in display prefs `reviewPromptDismissedAt`), "Yes" (`game_review_prompt_yes`) -> opens composer with score 0 — `GameReviews.kt:125`, `GameViewModel.kt:98`, `GameScreen.kt:578`
Reviews header on game page
- [x] "Reviews" header with compact count (only if count>0) — `GameReviews.kt:71`
- [x] Summary card when count>0 (see Summary card below); if `locked` -> lock notice; else if `onRate` allowed (canRate && no own review) -> rate prompt — `GameReviews.kt:73`, `GameScreen.kt:618`
- [x] Locked notice: lock icon, "Review locked" (`game_review_locked`) / plural "Play for 1 hour to leave a review for this game" (`game_review_locked_message`, always count 1) — `GameReviews.kt:108`
- [x] Rate prompt: "Leave a review" (`game_leave_review`) / "Tap a star to rate" (`game_tap_star`) + 5 stars (36x48 hit), a11y plural `game_rate_stars` ("Rate 1 star"/"Rate N stars"); tap = onRate(score) -> signed in: open composer with that score; signed out: snackbar "Sign in to review games" (`game_sign_in_to_review`) with Sign in action — `GameReviews.kt:295`, `GameScreen.kt:318`
  ↳ iOS: 44x48 star targets (Apple's minimum) instead of 36x48.
- [x] Empty: message icon "No reviews yet" (`game_no_reviews`) / "Be the first to review this game." (`game_no_reviews_message`) — `GameScreen.kt:623`
- [x] Else first 3 reviews (`PREVIEW_REVIEWS`) as `ReviewCard` (author header; header tap -> `AppRoute.profile`; card tap -> `AppRoute.reviewThread(gameId:reviewId:recompilationSlug:nil)`; vote/delete/report via shared review actions) then outline button plural `game_see_all_reviews` ("See 1 review" / "See all N reviews", N = max(summary.count, reviews.size)) -> `AppRoute.reviews(gameId:)` — `GameScreen.kt:632`, `GameScreen.kt:644`
- [x] Vote/delete/report go through `catalogueRepository.voteReview/deleteReview/reportReview(gameId, review.id, ...)` via `ReviewActionsHost` — `GameViewModel.kt:240`, `GameScreen.kt:236`
Summary card
- [x] Average big text `formatRating` or "—" (`game_no_value`) if nil; star row (fractional fill of last star); count plural `game_reviews_count` ("1 review"/"N reviews"); a11y "Rated `%s` out of 5, N reviews" (`game_rating_description`) — `GameReviews.kt:153`
- [x] If distribution empty: compact card (avg + 16dp stars + count); else avg column (min 96dp, 14dp stars) + 5..1 score bars: score, star, bar width = count/total (min 3dp sliver when count>0), count (tabular); a11y "`N star(s)`, `M review(s)`" (`game_score_stars`+`game_reviews_count`) — `GameReviews.kt:160`, `GameReviews.kt:215`
Review composer sheet (shared with Reviews page)
- [x] Sheet: "Leave a review" title + game title; 5 star buttons (48dp, 28dp icon) filled up to score; a11y "`Rate N stars`, `<label>`" (`game_rate_star_with_label`); selected label beside stars: 1 "Very negative", 2 "Negative", 3 "Neutral", 4 "Positive", 5 "Very positive" — `GameReviews.kt:331`, `GameReviews.kt:413`
- [x] Text field min 140dp, placeholder "What did you think of the game?" (`game_review_placeholder`), counter "`N`/1000" (`game_review_counter`, right aligned) — `GameReviews.kt:376`
- [x] ⚠︎ Text hard-capped at 1000 chars via `take(1000)`; Submit enabled only if score in 1..5 && text non-blank && !submitting; posts `text.trim()` — `ReviewComposer.kt:15`, `ReviewComposer.kt:32`, `ReviewComposer.kt:45`
- [x] ⚠︎ Submit result: success clears draft (`ReviewDraft()`), failure keeps draft for retry; dismissing keeps text/score (only `isOpen=false`); `open(score)` sets score but keeps old text — `ReviewComposer.kt:35`, `ReviewComposer.kt:49`
- [x] Game page submit: success -> `reviewed = true`, quiet refresh of details (so review shows), snackbar "Review submitted" (`game_review_submitted`); failure snackbar "Couldn't post your review. Try again." (`game_review_submit_failed`). Submit posts `catalogueRepository.submitReview(gameId, score, text)` — `GameViewModel.kt:226`, `GameScreen.kt:213`
  ↳ iOS: the toasts carry the app's success and failure glyphs (`Toast.Style`).
Surprise mode
- [x] If `fromSurprise`: bottom-end floating Outline button "Next suggestion" (`game_next_suggestion`, shuffle icon, 44dp, background-filled) -> `takeSuggestion` -> `replaceWithSurpriseGame`; hidden otherwise — `GameScreen.kt:326`
  ↳ iOS: a glass outline button above the tab bar; `-HydraGameSurprise YES` shows it in debug builds.
- [x] ⚠︎ Next suggestion prefetched on entry; `surpriseGameId()` tried up to 3 times, rejecting the current game id; tap uses prefetched value immediately, else fetches (ignored if a fetch is already in flight); null result = nothing happens — `GameViewModel.kt:100`, `GameViewModel.kt:110`, `GameViewModel.kt:134`

### Media carousel (MediaCarousel.kt, TrailerPlayer.kt)
- [x] Trailer-first pager, 16:9 pages, 8dp radius, page spacing 8dp, peek (start pad 16, end pad 40) — `MediaCarousel.kt:97`
- [x] Each page: image (`imageUrl` = thumbnail for videos, full for images); video pages get dimmed overlay + 56dp round play button (a11y `game_play_trailer`) + title pill bottom-start; top-start pill "`n` / `N`" (`game_media_counter`); top-end fullscreen button (a11y `game_fullscreen` "Fullscreen"); whole page tappable (a11y label `game_media_open` "Open fullscreen") — `MediaCarousel.kt:104`
- [x] ⚠︎ Inline autoplay: only if pref autoplayTrailers == Always, or WifiOnly && network `unmetered`; only the SETTLED page, only when no fullscreen is open, and not previously failed; muted, looping, no controller; thumbnail stays until first frame renders, then video; error -> page added to failed set (falls back to poster) — `MediaCarousel.kt:92`, `MediaCarousel.kt:112`, `TrailerPlayer.kt:42`
- [x] ⚠︎ Player pauses on app stop; inline+autoplay resumes on start — `TrailerPlayer.kt:55`
  ↳ iOS: also pauses while a pushed screen covers the page and resumes the same player on return (Android rebuilds it). Full screen uses a playback audio session (heard on silent); the inline preview stays ambient. The preview pauses once the page has scrolled past it and goes on from there on the way back; Android's list disposes the player and starts over.
  ↳ iOS: the player's own full screen button hands the same player to the system, which goes on from that second, rotates, and comes back playing or paused as it was; the player is released when our viewer closes. Android's controller has no such button.
- [x] Thumbnail strip (only if >1 item): 72x48 thumbs, 6 gap, selected has 2dp muted border and full alpha (others 0.35, 1dp border); video thumbs show play glyph; tap scrolls pager (jump if >1 page away, else animate); strip auto-centres on current page (first position without animation) — `MediaCarousel.kt:179`, `MediaCarousel.kt:302`
- [x] Fullscreen viewer: black dialog, close button (`game_close`) + "n / N" counter, horizontal pager from tapped page, images fit; only settled video page holds a player (stops on swipe), autoplay = pref != Off, with stock controls (not inline) — `MediaCarousel.kt:238`, `MediaCarousel.kt:266`
- [x] ⚠︎ Fullscreen unlocks orientation (`SCREEN_ORIENTATION_FULL_USER`) and restores previous on close; draws under display cutout; fullscreen index saved across rotation — `MediaCarousel.kt:244`, `MediaCarousel.kt:91`
  ↳ iOS: `OrientationLock.allow(.allButUpsideDown)` on appear, `reset()` on disappear (iPhone's usual set; Android's FULL_USER also allows upside down where the user permits). The close row sits in a top safe-area inset clear of the system player's controls; the page index is view state, so it survives rotation.

### PEGI rating (PegiRating.kt)
- [x] Details card last row "Age rating" (`game_age_rating`) + descriptors joined ", " (1 line) + chip + chevron; tap opens sheet (a11y `game_age_rating_show` "Show age rating") — `PegiRating.kt:108`
- [x] Chip "PEGI" + coloured age box; tone: age>=18 red E2001A, >=12 amber F39200, else green 57A639; 20dp tall, 50% border — `PegiRating.kt:54`, `PegiRating.kt:66`
- [x] Sheet: 56dp badge (age over small "PEGI", decorative), heading "PEGI `N`" (`game_pegi_rating`), "Suitable for ages `N` and over" (`game_pegi_suitability`); if descriptors: overline "CONTENT" (`game_pegi_content` uppercased) + tags; divider; note "PEGI rates games for Europe. Ratings in other regions can differ." (`game_pegi_region_note`); outline button "What PEGI ratings mean" (`game_pegi_learn_more`, external-link icon) opens `https://pegi.info/what-do-the-labels-mean` in the system browser — `PegiRating.kt:137`, `PegiRating.kt:51`, `PegiRating.kt:185`

### Reviews (ReviewsScreen / ReviewsViewModel)
- [x] Route: `AppRoute.reviews(gameId:recompilationSlug:recompilationName:)`; loads game details (for hero/title/playtime) + first review page at init — `ReviewsViewModel.kt:71`, `ReviewsViewModel.kt:141`
- [x] Loading: `SubpageLoading` skeleton + top bar; NotFound: search icon `game_not_found`/`game_not_found_message` (no button); Error: `game_error`/`game_error_message` + "Retry" -> `retry()` (also re-loads the page feed if it was in Error) — `ReviewsScreen.kt:156`, `ReviewsScreen.kt:161`, `ReviewsViewModel.kt:166`
- [x] Hero (232dp): artwork (`heroUrl ?: coverUrl`), uppercase overline = "Reviews" or "Reviews · `<recompilationName>`", logo 176x72 or 2-line title; top bar title "Reviews" fades in when hero scrolls under — `SubpageUi.kt:68`, `ReviewsScreen.kt:215`, `SubpageUi.kt:190`
- [x] Summary card (unframed) shown if summary.count>0; ⚠︎ summary = details.reviewSummary, or for recompilation reviews the port summary (`recompilationsRepository.details(objectId, slug)` -> averageScore/reviewCount, default avg nil count 0); count = max(summary.count, feed.totalCount) — `ReviewsViewModel.kt:96`, `ReviewsViewModel.kt:100`, `ReviewsViewModel.kt:153`
- [x] ⚠︎ Write gate: `reviewKnown = !signedIn || hasReviewed != null`; `canWrite = reviewKnown && hasReviewed != true && no own review in feed`; `locked = canWrite && signedIn && playtime < 60min`; show RatePrompt if canWrite && !locked; show locked notice if locked — `ReviewsScreen.kt:217`
- [x] Rate prompt star tap: signed in -> open composer + set score; signed out -> snackbar `game_sign_in_to_review` with Sign in action — `ReviewsScreen.kt:113`
- [x] `hasReviewed(gameId, slug)` loaded on sign-in change; refreshed after delete elsewhere and on pull-to-refresh — `ReviewsScreen.kt:100`, `ReviewsViewModel.kt:145`
- [x] Sort tabs: "Most voted" (`game_sort_most_voted`), date tab "Newest"/"Oldest" with down arrow (rotated 180 when Oldest), "Score" (`reviews_sort_score`) arrow (rotated when Lowest score) — `ReviewsScreen.kt:303`
- [x] ⚠︎ Tapping the already-selected date tab flips Newest<->Oldest; tapping selected score tab flips HighestScore<->LowestScore; tapping the tab from another group selects Newest / HighestScore; default MostVoted — `ReviewsScreen.kt:344`
- [x] A11y: selected date/score tabs describe "`<current>`. Tap again for `<other>`" (`reviews_sort_flip`); unselected score tab described "Highest score" (`game_sort_highest`); other labels `game_sort_newest/oldest/lowest` — `ReviewsScreen.kt:316`
- [x] ⚠︎ Changing sort: cancel in-flight page, reset feed (skip 0, Loading), reload; when sort changes and list scrolled past index 2, scroll back to tabs (item index 1) — `ReviewsViewModel.kt:171`, `ReviewsScreen.kt:194`
- [x] Paging: 20 per page (`REVIEW_PAGE_SIZE`), `reviewPage(gameId, sort, skip, recompilationSlug)`; prefetch when last visible index >= total - 4 (`PREFETCH_DISTANCE`); `loadMore` ignored unless status Idle and nextSkip != nil — `ReviewsScreen.kt:68`, `ReviewsScreen.kt:186`, `ReviewsViewModel.kt:179`
- [x] First page states: Loading -> 64dp spinner; Error -> info icon "Couldn't load reviews" (`game_reviews_failed`) / `game_error_message` + "Retry" (`game_retry`) -> `retryPage`; Empty -> message icon `game_no_reviews`/`game_no_reviews_message` — `ReviewsScreen.kt:239`
- [x] Next page footer: Loading -> spinner; Error -> "Couldn't load more reviews" (`reviews_page_failed`) + text button Retry — `ReviewsScreen.kt:273`, `ReviewsScreen.kt:374`
- [x] ⚠︎ Page merge: drop reviews whose ids are in `deletedReviews`, subtract dropped from totalCount and adjust nextSkip; skip 0 replaces list, later pages appended deduped by id; stale responses for a previous sort ignored — `ReviewsViewModel.kt:203`
- [x] ⚠︎ Deleted reviews (from anywhere) removed from the feed live, decrementing totalCount and nextSkip (min 0) — `ReviewsViewModel.kt:119`
- [x] ⚠︎ `reviewUpdates` (votes/reply counts from a thread) overlay feed items by id — `ReviewsViewModel.kt:102`
- [x] Pull to refresh: ignored if already refreshing or page loading; quiet refresh of details + port summary + hasReviewed (if known), feed nextSkip reset to 0 and reloaded; on failure snackbar "Couldn't load reviews" (`game_reviews_failed`) — `ReviewsViewModel.kt:185`, `ReviewsScreen.kt:91`
- [x] Review card: author header tap -> `AppRoute.profile` (UserSummary), card tap -> `AppRoute.reviewThread(gameId:reviewId:recompilationSlug:)`; vote/delete/report via shared actions — `ReviewsScreen.kt:261`
- [x] Composer: same sheet/rules as game page, submit uses `submitReview(gameId, score, text, slug)`; result snackbar `game_review_submitted` / `game_review_submit_failed`; on success: reviewed=true, reload port summary, quiet refresh details, reset feed to page 0 of current sort — `ReviewsViewModel.kt:245`, `ReviewsScreen.kt:86`

### Review thread (ReviewThreadScreen / ReviewThreadViewModel)
- [x] Route `AppRoute.reviewThread(gameId:reviewId:recompilationSlug:)`; fetch `catalogueRepository.review(gameId, reviewId, slug)` + first reply page at init — `ReviewThreadViewModel.kt:102`, `ReviewThreadViewModel.kt:126`
- [x] Standard top bar (not hero): back, title = game title with overline "Review" (`thread_title`); before load / no game title: title "Review" — `ReviewThreadScreen.kt:209`
  ↳ iOS: the game title is the navigation title and "Review" its subtitle; the tab bar is hidden here, as in chat, so the reply bar sits on the keyboard.
- [x] Loading: spinner; NotFound: message icon "Review not found" (`thread_not_found`) / "It may have been deleted." (`thread_not_found_message`); Error: `game_error`/`game_error_message` + Retry (bumps review reload; reloads replies if their status was Error) — `ReviewThreadScreen.kt:227`, `ReviewThreadViewModel.kt:130`
- [x] ⚠︎ Review overlays `reviewUpdates[reviewId]` so votes stay fresh — `ReviewThreadViewModel.kt:104`
- [x] ⚠︎ `canReply = libraryPlaytime(game) >= 60 min || review.isOwn`; playtime from library entry matching `includes(gameId)` — `ReviewThreadViewModel.kt:108`, `ReviewThreadViewModel.kt:121`
- [x] Review block: 48dp avatar (shared-transition), name, date `formatReviewDate` (medium date), score tag "`n`/5", playtime chip (clock + `formatPlaytime`) if >0, translatable body (shared translatable text component), divider; header tap -> `AppRoute.profile` — `ReviewThreadScreen.kt:342`
- [x] ⚠︎ Blocked author review: replaced with BlockedNotice "Review from blocked user" (`game_review_blocked`) + "Show" (reveal saved per review id) — `ReviewThreadScreen.kt:327`
- [x] Vote pills Up/Down with counts; selected = filled + white border; a11y plural `thread_upvotes`/`thread_downvotes` ("Upvote, N votes") and state "Voted"/"Not voted" — `ReviewThreadScreen.kt:594`
- [x] Review vote: signed out -> snackbar "Sign in to vote on reviews" (`thread_sign_in_to_vote`) + Sign in action; signed in -> `voteReview` (`ActionCooldown` per review id: 500 ms and while in flight; failure event "Couldn't save your vote" `thread_vote_failed`); no optimistic update (relies on repository updates) — `ReviewThreadScreen.kt:161`, `ReviewThreadViewModel.kt:179`
- [x] Reply action (text button "Reply", reply icon) only if signedIn && canReply -> focuses reply field — `ReviewThreadScreen.kt:260`, `ReviewThreadScreen.kt:397`
- [x] Own review: trash icon (a11y "Delete your review" `thread_delete_review`) -> confirm AlertDialog "Delete your review?" (`thread_delete_review_title`) / "Your review and every reply to it will be removed. This can't be undone." (`thread_delete_review_text`), buttons "Delete" (error colour, `thread_delete`) / "Cancel" (`thread_cancel`) — `ReviewThreadScreen.kt:405`, `ReviewThreadScreen.kt:772`
- [x] ⚠︎ Delete review success: pop back FIRST, then snackbar "Review deleted" (`thread_review_deleted`) on app-scope; failure snackbar "Couldn't delete your review. Try again." (`thread_review_delete_failed`) — `ReviewThreadScreen.kt:142`
- [x] Others' review (signed in): flag icon (a11y "Report review" `thread_report_review`) -> report sheet (core/ui `ReviewReportSheet`, forReply=false) -> `reportReview(reason, description)` -> snackbar with result message; sheet closes immediately on submit — `ReviewThreadScreen.kt:262`, `ReviewThreadScreen.kt:112`
- [x] Replies header "Replies" (`thread_replies`) + count = max(feed.totalCount, review.replyCount, replies.size) shown if >0 — `ReviewThreadScreen.kt:268`, `ReviewThreadScreen.kt:432`
- [x] Reply row: 32dp avatar (tap -> profile), name (tap -> profile), "You" tag (`thread_you`) if own, relative time (`formatRelativeTime`; "Now" under 1 min), translatable body, vote pills — `ReviewThreadScreen.kt:446`, `ReviewThreadScreen.kt:512`
- [x] ⚠︎ One flying (shared-transition) avatar per person: the review author, then each replier's first reply only — `ReviewThreadScreen.kt:242`
- [x] Blocked reply: row "Reply from blocked user" (`game_reply_blocked`) + "Show" (`game_reply_blocked_show`), reveal saved per reply id — `ReviewThreadScreen.kt:454`
- [x] Reply menu (more icon, a11y "Reply options" `thread_reply_options`) shown if own or (signedIn && !own): "Report reply" (`thread_report_reply`, flag) and/or "Delete reply" (`thread_delete_reply`, trash, error colour) — `ReviewThreadScreen.kt:536`
- [x] Delete reply confirm: "Delete this reply?" (`thread_delete_reply_title`) / "It will be removed for everyone." (`thread_delete_reply_text`), Delete/Cancel; success removes it, totalCount-1, nextSkip-1 (min 0), snackbar "Reply deleted" (`thread_reply_deleted`); failure "Couldn't delete your reply" (`thread_delete_failed`) — `ReviewThreadScreen.kt:796`, `ReviewThreadViewModel.kt:242`
- [x] Report reply -> report sheet forReply=true -> `reportReply(replyId, reason, description)` -> result snackbar — `ReviewThreadScreen.kt:122`
- [x] ⚠︎ Reply vote is OPTIMISTIC: tally toggled instantly, rolled back to original if `voteReply` returns null (+ "Couldn't save your vote"); per-reply `ActionCooldown` (500 ms and while in flight); signed-out -> sign-in snackbar `thread_sign_in_to_vote` — `ReviewThreadViewModel.kt:192`, `ReviewThreadScreen.kt:162`
- [x] Replies footer priority: Loading -> spinner; Error -> "Couldn't load replies" (`thread_replies_failed`) + Retry; nextSkip != nil -> outline "Load more replies" (`thread_load_more`, 40dp); empty -> "No replies yet" (`thread_no_replies`) / "Be the first to answer `<author displayName>`." (`thread_no_replies_message`) — `ReviewThreadScreen.kt:281`
- [x] Paging: 20 per page (`REPLY_PAGE_SIZE`); NO auto-prefetch (button-driven); `loadMore` ignored if Loading or nextSkip nil; note the footer Retry also calls loadMore — `ReviewThreadViewModel.kt:135`, `ReviewThreadScreen.kt:284`
- [x] ⚠︎ Replies sorted oldest first, one copy per id (first copy wins), merged via `(existing+incoming).distinctBy(id).sortedBy(createdAt)` — `ReviewThreadViewModel.kt:270`
- [x] ⚠︎ Pull-to-refresh: guarded; re-fetches page 0 and merges; keeps already-shown replies only if not in shown set or newer than the page's last when more pages remain; nextSkip = max(page.nextSkip, replies.size) only if < totalCount — `ReviewThreadViewModel.kt:141`, `ReviewThreadViewModel.kt:162`, `ReviewThreadViewModel.kt:273`
- [x] Reply bar (docked above keyboard/nav bar, divider on top, nav-bar background): signed out -> "Sign in to reply" (`thread_sign_in_to_reply`) + text button "Sign in" (`thread_sign_in`) -> `account.requestSignIn()`; signed in && !canReply -> clock icon + plural "Play for 1 hour to add a comment on a review for this game" (`thread_reply_requires_playtime`, hours = 60/60 = 1); else composer — `ReviewThreadScreen.kt:653`, `ReviewThreadScreen.kt:676`
  ↳ iOS: the reply bar is the glass composer from the design canvas (no divider or nav-bar fill).
- [x] Composer: text field (placeholder "Write a reply…" `thread_reply_placeholder`, sentence caps, 1-5 lines, disabled while submitting) with trailing clear X (a11y "Cancel" `thread_cancel`) when text non-empty and not submitting, send button 48dp (a11y "Reply" `thread_post_reply`) enabled when text non-blank && !submitting — `ReviewThreadScreen.kt:706`, `ReviewThreadScreen.kt:756`
  ↳ iOS: Send appears only once there's text, as in the design canvas's chat composer, instead of showing disabled.
  ↳ iOS: Send is inside the field with an upward arrow, as in chat. Sending closes the keyboard and it stays closed, as on Android, where the disabled field loses focus.
- [x] ⚠︎ Reply text capped at 1000 chars (`MAX_REPLY_LENGTH`); posts `text.trim()`; success clears draft, appends reply immediately (merge by id), totalCount+1 WITHOUT touching nextSkip, snackbar "Reply posted" (`thread_reply_posted`); failure keeps text, snackbar "Couldn't post your reply" (`thread_reply_failed`) — `ReviewThreadViewModel.kt:207`, `ReviewThreadViewModel.kt:215`
- [x] Snackbars all Short duration; report results use `ReviewReportResult.messageRes` (core/ui strings) — `ReviewThreadScreen.kt:124`

### Possible gaps (no iOS equivalent planned)
- `ArtworkAccent.kt:41` Palette-based accent colouring of the "Add to library" button: nothing in ios/AGENTS.md or AppRoute covers colour extraction (iOS would need own k-means/average colour code plus the same HSL/contrast rules).
- `MediaCarousel.kt:244` Fullscreen media forces `SCREEN_ORIENTATION_FULL_USER` and restores it: AGENTS.md says nothing about orientation unlocking on iOS (app orientation policy needed).
- `TrailerPlayer.kt:42` Media3/ExoPlayer HLS+MP4 trailer playback with inline muted loop and stock controls: no mention of an AVPlayer plan or inline autoplay rules (pref `autoplayTrailers`, `unmetered` network check needs `NWPath.isConstrained/isExpensive`).
- `GameNavigation.kt:42` `replaceWithSurpriseGame` (pop current then push): AppRoute has `game(fromSurprise:)` but no documented "replace top route" navigation action in `@Environment(\.navigate)`.
- `GameNavigation.kt:49` `navigateBackToGame` (pop if previous is same game else push): needs back-stack inspection, not documented for iOS NavigationPath.
- `GameNavigation.kt:87` `ProvideNavTransition` / shared-avatar flying transitions (`UserAvatar shared=`): left out on purpose, see the shared avatar line in core/ui.
- `GameScreen.kt:804` `Build.VERSION.SDK_INT >= S` blur fallback for classics hero: Android-only, iOS always blurs (no gap, just drop the 0.72 branch).
- `PegiRating.kt:187` Opens `https://pegi.info/...` via `LocalUriHandler`: iOS needs openURL/SFSafariViewController, not mentioned in AGENTS.md.
- `GameScreen.kt:1308` `AnnotatedString.fromHtml` for system requirements (also `TranslatableBody` HTML): iOS needs an HTML-to-AttributedString path (a "HTML reader" was recently added in core/ui per git log, so likely covered).
### AchievementsScreen (`AppRoute.achievements(gameId:)`)
Opened from the game page "See all" (`GameNavigation.kt:104`, `HydraApp.kt:323`). No analytics events fire on this screen (none in either file).
- [x] Route arg `gameId`; data = `catalogueRepository.gameDetails(gameId)` as LoadState, re-collected on every retry bump — `AchievementsViewModel.kt:116,132`
- [x] Loading: full-screen `SubpageLoading` + empty-title top bar with back — `AchievementsScreen.kt:174`
- [x] Not found (error with `isNotFound`): search icon, "Game not found" (`game_not_found`), "This game isn't in the catalogue." (`game_not_found_message`), no button — `AchievementsScreen.kt:181`, `AchievementsViewModel.kt:138`
- [x] Other error: info icon, "Couldn't load this game" (`game_error`), "Check your connection and try again." (`game_error_message`), button "Retry" (`game_retry`) -> re-fetch — `AchievementsScreen.kt:188`, `AchievementsViewModel.kt:157`
- [x] Success: hero (`SubpageHero`, game cover/title, overline "Achievements" `game_achievements`) in a scrolling list with collapsing top bar titled "Achievements" + back — `AchievementsScreen.kt:162,255,286`
- [x] No achievements (`progress.total == 0`): trophy icon, "No achievements" (`achievements_none`), "This game doesn't have achievements." (`achievements_none_message`); nothing else below hero — `AchievementsScreen.kt:258`
- [x] Owned game (`inLibrary`): progress summary + filter tabs; unowned: catalogue stats card + "Track your progress" card — `AchievementsScreen.kt:268-276`
- [x] Progress ring with `achievementPercent`; label "N%" (`achievements_percent`) over "complete" (`achievements_complete`); a11y label "N% complete" — `AchievementsScreen.kt:338-348`
- [x] ⚠︎ Percent rule, the same on game cards, this page and the comparison: 0 if none unlocked, 100 only if all unlocked, otherwise rounded and clamped 1...99 (9.6% -> 10%, never 0/100 for partial) — `GameUi.kt` (`achievementPercent`)
- [x] Ring fraction = unlocked/total (0 when total 0) — `AchievementsViewModel.kt:85`
- [x] "X of Y unlocked" plural (`achievements_unlocked_of`, one and other identical), plural count = total — `AchievementsScreen.kt:362`
- [x] Points line only if `maxPoints > 0`: "{points} of {max} points" (`achievements_points_of`), earned number emphasized (semibold, muted); numbers locale-formatted with grouping — `AchievementsScreen.kt:365-371`
- [x] "Latest: {name} · {relative time}" (`achievements_latest`), 22pt rounded-4 icon, name emphasized, one line truncated; `latest` = unlocked with non-null `unlockedAt`, max `unlockedAt`; time via `formatRelativeTime` — `AchievementsScreen.kt:373-396`, `AchievementsViewModel.kt:204`
- [x] ⚠︎ Cloud note under the summary: grey box with the colours of the souvenir visibility notice, info icon, "Syncing achievements from your PC needs Hydra Cloud." (`achievements_cloud_only`). Plain text, never tappable, no button or link (App Store 3.1.3). Shows whatever the unlocked count, if the game is in the library, has achievements and `CloudRepository.confirmedMembership` is false. That is nil when signed out and until the API answers for this session (still loading, started offline, failed load), so none of those show it. Losing the connection later keeps the last confirmed answer. It goes as soon as Cloud is confirmed. Not in search mode. See `AchievementsViewModel.kt` (`showsCloudNote`), `AchievementsScreen.kt`, `CloudNote.kt`
  ↳ iOS: the view model follows the membership for as long as it lives, so coming back to the screen never shows an old answer.
- [x] Progress math: total=count, unlocked=isUnlocked count, hidden=count of `hidden`, points=sum unlocked points (null->0), maxPoints=sum all points — `AchievementsViewModel.kt:196-206`
- [x] Filter tabs All / Unlocked / Locked (`achievements_filter_all|unlocked|locked`) with counts total / unlocked / total-unlocked; only shown when inLibrary — `AchievementsScreen.kt:421-433`
- [x] ⚠︎ Filter is forced to All when game not in library (even if a stored filter exists) — `AchievementsViewModel.kt:141`
- [x] Filter, per-section sorts, revealed ids and query persist in saved state (survive process/config recreation) under keys `filter`, `sort_<Kind>`, `revealed`, `query` — `AchievementsViewModel.kt:119-129,188-192`
  ↳ iOS: kept in the view model, so it survives pushes, tab switches and coming back, and saved with the screen's place in the restored stack (`@RouteSaved("achievements")`: filter, each section's sort, revealed ids, query), so it also comes back when iOS ends the app in the background. The open search (`rememberSaveable`, `AchievementsScreen.kt:164`) comes back with it (`@RouteSaved("searchOpen")`), so a restored query shows in its field. Seen with `-HydraRoute achievements -HydraOpen subpages.fixtures,achievements.locked`, ended in the background and relaunched with `-HydraRestore YES`.
- [x] Catalogue summary (unowned) stat card: "Achievements" (`game_achievements`) = total, "Points" (`achievements_points`) = maxPoints only if > 0, "Hidden" (`achievements_hidden`) = hidden count — `AchievementsScreen.kt:438-443`
- [x] Track card (unowned): trophy tile, "Track your progress" (`achievements_track_title`), "Add it to your library to see what you unlock" (`achievements_track_message`), button "Add" (`achievements_track_add`) with plus icon, 40pt — `AchievementsScreen.kt:447-481`
- [x] "Add" while signed in: `libraryRepository.addToLibrary(game)` then snackbar "Added to your library" (`game_added_snackbar`), action "Undo" (`game_undo`), Short duration; Undo -> `removeFromLibrary(gameId)` — `AchievementsScreen.kt:136-142`, `AchievementsViewModel.kt:178-185`
- [x] ⚠︎ "Add" while signed out: sign-in snackbar "Sign in to add games to your library" (`game_sign_in_to_add`) with Sign in action (`core_ui_sign_in`) that triggers `account.signIn()`; no library write — `AchievementsScreen.kt:143`, `Account.kt:49-60`
- [x] After add, the screen flips to owned layout (progress, tabs, Unlocked/Locked sections) reactively from `inLibrary` — `AchievementsViewModel.kt:141-148`
- [x] Search launcher row (placeholder "Search achievements" `achievements_search`) below summary; tap opens full-screen search mode (`searchOpen`, saved across recreation) — `AchievementsScreen.kt:277-283,164`
  ↳ iOS: a magnifier in the top bar opens search mode (the system search field in the bar), instead of a launcher row under the summary.
- [x] Search mode: top row = back arrow (a11y "Close search" `achievements_close_search`) + search field, filter tabs (owned only) under it, results list; hero/summary hidden — `AchievementsScreen.kt:235-246,308-332`
  ↳ iOS: the system search field's Cancel closes search, in place of the back arrow; the bar's back button leaves the screen.
- [x] ⚠︎ Search field auto-focuses only if it opened with an empty query; keyboard Search action just dismisses focus — `AchievementsScreen.kt:303-305,327`
- [x] ⚠︎ Closing search (arrow or system back via BackHandler) clears the query and exits search mode — `AchievementsScreen.kt:239-242,307`
  ↳ iOS: Cancel clears the query and leaves search mode. There's no system back; a back swipe leaves the screen.
- [x] Search matching: trimmed query folded (NFD, diacritics stripped, lowercase); empty needle matches all; substring of name or description — `AchievementsViewModel.kt:208-220`
- [x] ⚠︎ Concealed (hidden, locked, not revealed, "show hidden descriptions" off) achievements never match a non-empty query (no spoiler via search) — `AchievementsViewModel.kt:142,218`
- [x] Searching with no match in any section: search icon, "No achievements match your search" (`achievements_no_matches`), "Try a different name or description." (`achievements_no_matches_message`) — `AchievementsScreen.kt:209-216`
- [x] While searching, sections with no matches are omitted entirely (no header, no empty state) — `AchievementsScreen.kt:498`
- [x] Sections (owned): "Unlocked" then "Locked" (`achievements_filter_unlocked|locked` as titles); filter Unlocked hides Locked and vice versa; unowned: one "All achievements" (`achievements_all`) section — `AchievementsViewModel.kt:238-243`, `AchievementsScreen.kt:571-578`
- [x] ⚠︎ Empty sections are dropped only when filter == All; with filter Unlocked/Locked an empty section still shows its empty state — `AchievementsViewModel.kt:243`
- [x] Section header: title + count badge (items in section), read as one heading, sort menu button on the right only when section has > 1 item — `AchievementsScreen.kt:582-592`
- [x] Empty Locked section: check-circle, "All unlocked" (`achievements_all_unlocked`), "You've unlocked every achievement in this game." (`achievements_all_unlocked_message`) — `AchievementsScreen.kt:504-509`
- [x] Empty Unlocked section: trophy, "Nothing unlocked yet" (`achievements_none_unlocked`), "Play the game to start unlocking achievements." (`achievements_none_unlocked_message`) — `AchievementsScreen.kt:511-515`
- [x] Sort menu: button shows sort icon + current label, a11y "Sort: {label}" (`achievements_sort_description`); dropdown lists options with check on the selected — `AchievementsScreen.kt:597-641`
- [x] Sort labels: Recent, Game order, Most points, Fewest points, Most common, Most rare (`achievements_sort_recent|game_order|most_points|fewest_points|most_common|most_rare`) — `AchievementsScreen.kt:644-653`
- [x] ⚠︎ Sort options and DEFAULT (first) differ per section: Unlocked = Recent, Most rare, Most common, Most points, Fewest points, Game order; Locked = Fewest points, Most common, Most rare, Most points, Game order; All = Game order, Most common, Most rare, Most points, Fewest points — `AchievementsViewModel.kt:34-67`
- [x] Sort state is stored per section kind; a stored sort not valid for the kind falls back to the kind's first — `AchievementsViewModel.kt:121-127,235`
- [x] ⚠︎ Comparators: all ties break by the game's original order (index in unfiltered list, missing -> last) — `AchievementsViewModel.kt:246-249`
- [x] Recent = `unlockedAt` desc (nil last); MostPoints = points desc (nil last); FewestPoints = points asc (nil last) — `AchievementsViewModel.kt:252-254`
- [x] ⚠︎ MostCommon/MostRare: if ANY achievement in the game has `rarityPercent`, score = 100 - rarity; otherwise score = points. Null scores always last. MostRare reverses order (and the points tiebreak), MostCommon ascending — `AchievementsViewModel.kt:255-264`
- [x] Set grouping: `grouped` only if >= 2 distinct non-nil sets; then each section is split under set headers (set name, or "Base game" `achievements_set_base` when set name nil, or "Other" `achievements_set_other` when no set) with "unlocked / total" (counts across the whole game, not the section); sets ordered nil-last, then `order`, then `id`; empty groups skipped — `AchievementsViewModel.kt:103,222-225`, `AchievementsScreen.kt:520-530,548-561`
- [x] Rows are cards segmented first/middle/last with divider inset 80pt; item keys `<kind>-<id>` so the same achievement in two sections is distinct — `AchievementsScreen.kt:531-542,679`
- [x] Row: 52pt icon (radius 6, strong border), name (15pt), points "N pts" (`achievements_points_unit` "pts"; number bold+muted if unlocked, semibold+body if locked), description (max 3 lines, hidden when null/blank) — `AchievementsScreen.kt:690-725`
- [x] Row meta line: "Unlocked {medium-style locale date}" (`achievements_unlocked_on`) if `unlockedAt`; "·" separator when both; players icon + "{pct} of players" (`game_achievement_rarity`, `formatPercent`) if `rarityPercent`; "Rare" badge (`game_achievement_rare`, warning tone) when `isRare` (rarity < 10.0) — `AchievementsScreen.kt:726-760`, `GameDetails.kt:90`
- [x] `isUnlocked` = `unlockedAt != nil || unlockedWithoutDate` (unlocked with no date shows no date line) — `GameDetails.kt:91`
- [x] Icon states: owned+locked -> `lockedIconUrl ?: iconUrl`, greyscaled only when no `lockedIconUrl`, lock badge (a11y "Locked" `game_achievement_locked`); owned+unlocked -> normal icon + check badge (a11y "Unlocked" `game_achievement_unlocked`); unowned -> plain icon, no badge — `AchievementsScreen.kt:808-840`
- [x] Badge 20pt bottom-trailing offset (4,4), radius 6; not shown when covered — `AchievementsScreen.kt:824-833`
- [x] ⚠︎ Covered (spoiler) = `hidden && !isUnlocked && !showHiddenAchievementDescriptions pref && id not revealed`: blurred (7pt) greyscale icon at 0.55 alpha with eye-off glyph, title "Hidden achievement" (`achievements_hidden_title`), description "Contains spoilers · tap to reveal" (`achievements_hidden_message`), rarity % hidden — `AchievementsScreen.kt:535,693,716,727,791-806`
- [x] Tap on a covered row (a11y action "Reveal" `achievements_reveal`) reveals that id permanently (saved state); uncovered rows are not tappable — `AchievementsScreen.kt:683`, `AchievementsViewModel.kt:173-176`
- [x] Pref `showHiddenAchievementDescriptions` (display preferences) live-updates covering across the list — `AchievementsViewModel.kt:130`, `AchievementsScreen.kt:205`
- [x] Android < 12 shows a plain placeholder instead of blurred icon (no leak) — Android-only; iOS must always blur/hide — `AchievementsScreen.kt:793`
  ↳ iOS: iOS 26 always blurs, so there's no fallback.
- [x] Souvenir: unlocked achievement with `souvenirUrl` shows a 56x36 thumbnail (radius 4, strong border, a11y "Screenshot taken when {name} was unlocked" `achievements_souvenir_alt`); tap (a11y "View souvenir" `achievements_view_souvenir`) opens fullscreen image viewer (not a route; local state, `rememberSaveable`) — `AchievementsScreen.kt:763-772,163-167`
- [x] Section/set headers are a11y headings; each row is one merged a11y element — `AchievementsScreen.kt:558,580,684`

### CompareAchievementsScreen (`AppRoute.compareAchievements(gameId:userId:)`)
Opened from a profile's game list when the viewer can compare, else that tap opens the game (`ProfileScreen.kt:321`, `HydraApp.kt:344`). No analytics events fire here.
- [x] Loads `compareAchievements(gameId, userId)` once per retry bump; any non-cancellation exception -> Error state — `CompareAchievementsViewModel.kt:87-99`
- [x] Game info for hero loaded separately via `gameDetails`; failure just leaves `game == nil` (no error) — `CompareAchievementsViewModel.kt:101`
- [x] Loading: `SubpageLoading` + empty-title top bar with back — `CompareAchievementsScreen.kt:124`
- [x] Error: info icon, "Couldn't load this game" (`game_error`), "Check your connection and try again." (`game_error_message`), button "Retry" (`game_retry`) — `CompareAchievementsScreen.kt:144-149`
- [x] NeedsCloud: cloud icon, "Comparison unavailable" (`compare_needs_cloud`), "Comparing achievements needs Hydra Cloud on their account." (`compare_needs_cloud_message`), outline button "Open game page" (`compare_open_game`) -> `AppRoute.game(gameId:)` — `CompareAchievementsScreen.kt:132-137`
- [x] ProfileHidden and GameHidden share one state: eye-off, "Achievements hidden" (`compare_hidden`), "This player keeps this game or their profile private." (`compare_hidden_message`), outline "Open game page" — `CompareAchievementsScreen.kt:138-143`
- [x] ⚠︎ Mapping: HTTP error body containing `SUBSCRIPTION_REQUIRED` -> NeedsCloud; containing `PROFILE_NOT_VISIBLE` -> ProfileHidden; other HTTP errors -> Error; 2xx body that is not a JSON object -> GameHidden — `NetworkCatalogueRepository.kt:560-573`
- [x] Achievement definitions for names/icons come from the cached game details if present, otherwise a fresh `achievements` fetch (failures -> empty list); "you" name/avatar from the current account — `NetworkCatalogueRepository.kt:574-577`
- [x] Ready: title "Compare achievements" (`compare_title`) in collapsing top bar; hero overline "Achievements · {friend name}" (`compare_overline`) — `CompareAchievementsScreen.kt:121,189`
- [x] Hero is tappable (a11y "Open game page") -> `AppRoute.game(gameId:)`; if `game == nil` shows only the overline text, no tap — `CompareAchievementsScreen.kt:196-207`
- [x] Player cards side by side: "You" card (only when owner exists) + friend card; avatar 32pt, name (1 line), "{unlocked} / {total}" (`compare_progress`), "N%", progress bar — `CompareAchievementsScreen.kt:209-218,326-343`
- [x] ⚠︎ Player percent follows the achievements page's rule (`achievementPercent`) — `CompareAchievementsScreen.kt`
- [x] Top bar button (gamepad icon, a11y "Open game page" `compare_open_game`), only in Ready -> `AppRoute.game(gameId:)`; on Android it sits on the same scrim as Back — `CompareAchievementsScreen.kt`
- [x] Without progress of your own (`owner == nil`): caption "Comparing with your own progress needs your Hydra Cloud." (`compare_own_cloud`) under the player cards — `CompareAchievementsScreen.kt:242-248`
- [x] ⚠︎ Your progress is always shown next to theirs, with no switch: `comparing = owner != nil` — `CompareAchievementsViewModel.kt`
- [x] Points card only if `pointsTotal > 0`: Hydra logo, "Hydra points" (`compare_points`), "{n} available" (`compare_points_available`), per-player cells (You if comparing, friend) with points or "—" (`game_no_value`) when nil, name caption under — `CompareAchievementsScreen.kt:251-253,346-370`
- [x] Search field (no launcher/mode, always inline) placeholder "Search achievements" (`achievements_search`) — `CompareAchievementsScreen.kt:254-261`
- [x] Same fold/substring search and concealed-never-matches rule as AchievementsScreen — `CompareAchievementsViewModel.kt:177,212`
- [x] Filter chips (horizontal scroll): label plus a count badge, its number formatted for the language; selected chip highlighted — `CompareAchievementsScreen.kt:262-275`
  ↳ iOS: a scrolling `HydraTabRow`, the same row as the achievements page's filters, so the pill slides between them.
- [x] ⚠︎ Chip set depends on comparing: comparing -> All, Both, Neither, You, {friend name}; not comparing -> All, {friend name}, Neither only — `CompareAchievementsViewModel.kt:170`
- [x] Chip labels: All "All" (`compare_filter_all`), Both "Both" (`compare_filter_both`), Neither "Neither" (`compare_filter_neither`) when comparing else "Locked" (`compare_filter_locked`), Mine "You" (`compare_you`), Theirs = friend's display name — `CompareAchievementsScreen.kt:436-442`
- [x] ⚠︎ Chip counts are computed over ALL achievements (ignoring search) with the same predicate as the filter — `CompareAchievementsViewModel.kt:186`
- [x] Filter predicates: Both = mine&&theirs unlocked (mine counts only while comparing); Neither = neither; Mine; Theirs; All — `CompareAchievementsViewModel.kt:201-210`
- [x] ⚠︎ If the stored filter isn't available in the current mode it falls back to All — `CompareAchievementsViewModel.kt:140,171`
- [x] Sort menu (3 options): "Most common" (`achievements_sort_most_common`, default), "Most rare" (`achievements_sort_most_rare`), "Recently unlocked" (`compare_sort_recent`); a11y "Sort: {label}"; check on selected — `CompareAchievementsScreen.kt:385-433`, `CompareAchievementsViewModel.kt:33,106`
- [x] Comparators: MostCommon = rarity desc, nil rarity last, then points asc (nil last); MostRare = rarity asc, nil last, then points desc (nil last); Recent = latest of friend's `at` and (if comparing) my `at`, desc, nil last — `CompareAchievementsViewModel.kt:214-225`
- [x] Column headers right of sort menu: "You" (if comparing) and friend name, each 60pt wide, 1 line truncated, centered — `CompareAchievementsScreen.kt:283-284,373-383`
- [x] Empty (after filter+search): search icon, "No achievements match your search" (`achievements_no_matches`), "Try a different name or description." — `CompareAchievementsScreen.kt:287-294`
- [x] Set headers appear only if >= 2 distinct non-nil sets among ALL achievements; ordering nil-last, `order`, `id`; a set with no visible rows gets no header — `CompareAchievementsViewModel.kt:234-249`
- [x] Set header: name ("Base game" when name nil, "Other" when no set); counts "{unlocked} / {total}" friend-only when not comparing, else two 60pt cells (mine first, then friend's) — `CompareAchievementsScreen.kt:445-473`, `CompareAchievementsViewModel.kt:246-248`
- [x] Set counts use all members of the set, not only the filtered rows — `CompareAchievementsViewModel.kt:245-247`
- [x] Rows grouped into card segments by consecutive runs of rows (headers break a run), divider inset 70pt — `CompareAchievementsScreen.kt:296-312,319-323,489`
- [x] Row: 44pt icon (radius 6), name (14pt), description (max 3 lines), meta "{pct} of players" (`game_achievement_rarity`, hidden when concealed) · "{n} pts" (`compare_row_points`) joined by " · " — `CompareAchievementsScreen.kt:499-527`
- [x] Row icon: concealed -> blurred greyscale + eye-off; else icon, greyscale unless unlocked by either player — `CompareAchievementsScreen.kt:499,556-586`
- [x] ⚠︎ Concealed = `hidden && mine?.unlocked != true && !showHidden pref && key !in revealed` (note: only MY unlock un-conceals, not the friend's; revealed keyed by `achievement.key`); tap on concealed row (a11y "Reveal") reveals — `CompareAchievementsViewModel.kt:172-173,155-158`, `CompareAchievementsScreen.kt:493`
- [x] Concealed row text: "Hidden achievement" / "Contains spoilers · tap to reveal" — `CompareAchievementsScreen.kt:502,505`
- [x] Status cells (60pt) per player (mine only when comparing), flush so they line up under the column headers: check-circle (muted) if unlocked else lock (placeholder color), date (short locale style with a two-digit year, shrunk to fit 4pt inside the cell when larger text makes it wider) when `at` present, "HC" tag (`compare_hardcore`) when `hardcoreAt != nil`; a11y "{who}: Unlocked|Locked" (`compare_status_unlocked|locked`) — `CompareAchievementsScreen.kt:536-553`
- [x] Persisted in saved state: filter, sort, query, revealed keys — `CompareAchievementsViewModel.kt:103-121,192-197`
  ↳ iOS: kept in the view model, so it survives pushes, tab switches and coming back, and saved with the screen's place in the restored stack (`@RouteSaved("compare")`: filter, sort, query, revealed keys), so it also comes back when iOS ends the app in the background. A restored Both or Mine filter shows as All when you have no progress of your own to compare.

### Possible gaps (no iOS equivalent planned)
- Android < 12 fallback that omits the blurred icon (`AchievementsScreen.kt:793`, `CompareAchievementsScreen.kt:567`): Android-only; iOS has min iOS 26, always blur.
- Fullscreen souvenir viewer is opened as local state, not a route (`AchievementsScreen.kt:165`): no AppRoute case needed, but iOS must use the ported core/ui `FullscreenImageViewer` equivalent (gallery viewer) as an in-screen cover.
- System back closes search mode via `BackHandler` (`AchievementsScreen.kt:307`): iOS has no system back; needs an explicit close/back button and swipe-back handling (swipe-back would pop the screen rather than close search).
- Open-game from the compare screen (`CompareAchievementsScreen.kt:100`, `GameNavigation.kt:111`) pops/pushes via `onGameClick`: maps to `AppRoute.game(gameId:)`; confirm it pushes (Android passes the same `onGameClick` as elsewhere) rather than popping back to an existing game screen.
## friends (`feature/friends`)
Part A: everything except `chat/` (conversation row/list items, MessagesViewModel, ConversationScreen, OfficialChatScreen are Part B). Files: FriendsScreen.kt (FS), FriendsViewModel.kt (VM), AddFriendSheet.kt (AF), FriendActionsSheet.kt (FA), navigation/FriendsNavigation.kt (FN), navigation/ConversationNavigation.kt (CN). No analytics events, no haptics anywhere in Part A.

### Friends tab (root, FriendsScreen)
- [x] Tab root is hosted by the tab shell, not a nav destination; callbacks: profile, my profile, game, message, official chat — `FriendsNavigation.kt:9`
- [x] Top bar title "Friends" (`friends_title`) — `FriendsScreen.kt:285`
- [x] ⚠︎ Signed out (`LocalAccountAccess.signedIn == false`): no top-bar actions; centered SignInPrompt, icon friends, title "Sign in to add friends" (`friends_sign_in_title`), message "See what your friends are playing and share your friend code." (`friends_sign_in_message`) — `FriendsScreen.kt:315`
- [x] ⚠︎ Signed-out check wins over uiState; Success is ignored when signed out (`takeIf { signedIn }`), so sheets/actions never show — `FriendsScreen.kt:257`
- [x] Loading (`FriendsUiState.Loading`, initial value of the combined flow): centered spinner tinted Muted, no top-bar actions — `FriendsScreen.kt:322`
- [x] Success: pull-to-refresh list; refresh calls `friendsRepository.refresh()`; re-entrant pulls ignored while one is running (compareAndSet) — `FriendsViewModel.kt:134`
- [x] Refresh indicator offset by top padding of the scaffold — `FriendsScreen.kt:329`
- [x] ⚠︎ Live updates: a `friendRequest` socket event reloads both requests and friends, so a request the other person accepts moves them into your friends without a pull to refresh — `NetworkFriendsRepository.kt` (`followSignals`)
- [x] Tab reselect scrolls list to top (`ScrollToTopOnTabReselect`) — `FriendsScreen.kt:248`
- [x] Top bar actions only when Success+signed in: Search toggle, my-avatar button — `FriendsScreen.kt:287`
  ↳ iOS: the title sits in the same row as the actions (a leading principal item, Android's titleLarge). While search is open, the field takes the place of the title and the search button; the avatar stays beside it, as on Android.
- [x] Search icon a11y label toggles "Search friends" (`friends_search_placeholder`) / "Close search" (`friends_close_search`) — `FriendsScreen.kt:290`
  ↳ iOS: two buttons, since the field is in the top row: "Search friends" opens search, and "Close search", at the field's end, closes it.
- [x] My-avatar button (a11y "Your profile", `friends_your_profile_cd`): 48 box, 12 radius, avatar 40 with corner radius 8, shared-element avatar; opens `AppRoute.profile(userId: me.id, displayName: me.displayName, avatarURL: me.avatarUrl, isCloudSubscriber: me.isCloudSubscriber)` — `FriendsScreen.kt:726`
  ↳ iOS: HydraUI's `MyAvatarToolbarItem`, shared by Home, Library, Friends and Rankings (sizes in HydraDesign's `HydraTopBar`); no glass of its own, and the profile zooms out of it.
- [x] Search: top-bar toggle opens an inline search field as first list item ("Search friends" placeholder), auto-focuses + raises keyboard, list scrolls to item 0 when opened — `FriendsScreen.kt:467`
  ↳ iOS: the field is HydraDesign's `HydraSearchField` with `onClose`, in the top bar's row, focused with the keyboard up; it's in the bar, so the list doesn't need to scroll. Not `.searchable` with `.searchToolbarBehavior(.minimize)`: iOS 27.0 to 27.2 open that one again right after its X closes it.
- [x] ⚠︎ Search open state is restored open while a query exists (initial `searchOpen = query.isNotEmpty()`) — `FriendsScreen.kt:261`
- [x] Closing search (icon or system back while open and Success) clears focus, hides keyboard, resets query to "" — `FriendsScreen.kt:270`, `FriendsScreen.kt:277`
- [ ] ⚠︎ Back handler is only active while search is open and state is Success — `FriendsScreen.kt:277`
  ↳ iOS: no system back; the X at the field's end closes search.
- [x] Search filter: trimmed query, case-insensitive substring match on displayName; applied to friends AND requests (VM) and to conversations (Recent) and official chat name "Hydra" — `FriendsViewModel.kt:96`, `FriendsScreen.kt:469`
- [x] `isFiltering` = trimmed query non-empty; hides the Requests/Add-friend bar while filtering — `FriendsScreen.kt:513`
- [x] Query state is held immediately (no debounce) — `FriendsViewModel.kt:82`
- [x] Lists: Requests bar, Recent section, Online section, Offline section, 16dp bottom spacer — `FriendsScreen.kt:487`

#### Requests / Add friend bar
- [x] Rounded (8) 52dp bar, SurfaceLow, 1dp border, split by 1x24 divider; left half "Requests" (`friends_section_requests`) with user-plus icon, right half "+ Add friend" (`friends_add_friend`) — `FriendsScreen.kt:625`
- [x] Requests above Add friend when the two halves don't fit in one row at their full width (large text, long translations, narrow phones), with a 1dp divider between; each stacked row is at least 52dp with 8dp above and below its content. When they fit, the one-row layout is used (`FriendsScreen.kt` `RequestsBar`)
  ↳ iOS: same rule through `ViewThatFits`. The one-row bar's height grows with Dynamic Type.
- [x] ⚠︎ Count badge on Requests = number of RECEIVED requests only (sent not counted), capped via `coerceAtMost(99)`, hidden at 0; a11y label "Requests, N" (or "Requests") — `FriendsScreen.kt:515`, `FriendsScreen.kt:644`, `FriendsScreen.kt:653`
- [x] Requests half opens Requests sheet; Add friend half opens Add friend sheet — `FriendsScreen.kt:348`

#### Sections, ordering, empty states
- [x] ⚠︎ Friends who already have a conversation are removed from Online/Offline (shown only under Recent) — `FriendsScreen.kt:473`
- [x] Recent section (header "Recent", `friends_section_recent`, expandable, default expanded): official Hydra conversation row first (if present and matches search), then conversation rows (rows are Part B); tapping a conversation row = message click `AppRoute.conversation(...)`; tapping official row = `AppRoute.officialChat` — `FriendsScreen.kt:547`
- [x] Long-press a conversation row -> friend actions sheet without "Send message", a11y label "More options for %1$s" (`friends_more_cd`); nothing on someone who is no longer a friend, whose chat has no options either, nor on the official row — `FriendsScreen.kt:607`, `MessagesList.kt:130`
  ↳ iOS: the system context menu with the same items (`FriendActionsMenuItems`) and the row as its preview. VoiceOver has the same items as actions on the row.
- [x] Recent header shown only when there is the official row or any conversation after filtering — `FriendsScreen.kt:476`
- [x] ⚠︎ Row keys: conversation rows `chat-<id>`, friend rows `online-<id>` / `offline-<id>`, so a friend whose first conversation moves them into Recent shows as a conversation row (preview, time, unread; opens the chat), not their old friend row — `FriendsScreen.kt:595`, `FriendsScreen.kt:619`
- [x] ⚠︎ Conversation paging: `RECENT_END_KEY` sentinel item; when it becomes visible AND recent expanded AND firstPageLoaded AND !olderFailed AND rowCount>0, calls `loadMore` (re-fires when rowCount changes) — `FriendsScreen.kt:478`
- [x] Sentinel shows: loadingOlder -> OlderLoading; olderFailed -> OlderFailed(retry = loadMore) (copy "Couldn't load older conversations" `messages_older_failed`, Part B component); firstPageFailed -> OlderFailed with "Couldn't load conversations" (`messages_load_failed`) and retry = loadMore — `FriendsScreen.kt:566`
- [x] Online section: header "Online" (`friends_section_online`), green StatusDot leading, count badge at trailing, expandable, default expanded; hidden when empty — `FriendsScreen.kt:574`
- [x] Offline section: header "Offline" (`friends_section_offline`), Offline-colour StatusDot, count badge, expandable default expanded; hidden when empty — `FriendsScreen.kt:596`
- [x] Section expand/collapse state per section (Recent/Online/Offline) survives rotation (rememberSaveable) — `FriendsScreen.kt:464`
- [x] ⚠︎ Online = presence Online or InGame; Offline = everything else INCLUDING unknown presence (offline-copy list) — `FriendsViewModel.kt:106`, `FriendsViewModel.kt:238`
- [x] ⚠︎ Online sort: friends with unread messages first (ordered by that conversation's lastMessageAt desc), then InGame before Online (stable) — `FriendsViewModel.kt:94`, `FriendsViewModel.kt:108`
- [x] ⚠︎ Offline sort: unread first (by lastMessageAt desc), then displayName lowercased ascending — `FriendsViewModel.kt:112`
- [x] ⚠︎ Unread map = conversations with unreadCount>0 keyed by friend id; `totalFriends` = unfiltered friends count — `FriendsViewModel.kt:92`, `FriendsViewModel.kt:103`
- [x] Empty (filtering, nothing in recent/online/offline, not still loading): EmptyState search icon, "No friends found" (`friends_no_results`), "Try a different name." (`friends_no_results_text`) — `FriendsScreen.kt:524`
- [x] Empty (no filter, no requests of any kind): EmptyState friends icon, "No friends yet" (`friends_empty_title`), "You haven't added any friends yet. Share your friend code to get started." (`friends_empty_text`), button "Add friend" with user-plus icon -> opens Add friend sheet — `FriendsScreen.kt:530`
- [x] ⚠︎ Empty-state is suppressed when requests exist (bar remains) and while `stillLoading`: loadingOlder || (first page not loaded and not failed) || (query non-empty and hasOlder and !olderFailed) — `FriendsScreen.kt:519`
- [x] ⚠︎ Empty-state also suppressed when filtering is false but only requests exist (no friends) — `FriendsScreen.kt:530`

#### Friend row (FriendRow)
- [x] Inset card: 72dp tall, 8dp horizontal / 2dp vertical padding, 8 radius, tap = open profile `AppRoute.profile(userId:displayName:avatarURL:isCloudSubscriber:)` — `FriendsScreen.kt:834`, `FriendsScreen.kt:588`
- [x] Avatar 40 with presence orb, shared-element transition with the profile — `FriendsScreen.kt:849`
- [x] Name (bodyLarge, SemiBold, Muted; offline = Medium + Body colour, 1 line ellipsis) — `FriendsScreen.kt:927`
- [x] Status line only when presence InGame and currentGame != null: 16dp game icon (`iconUrl` else `game.coverUrl`, top-aligned crop, 3dp radius) + game title (bodySmall Medium, Body colour, 1 line) — `FriendsScreen.kt:945`, `FriendsScreen.kt:951`
- [x] Offline/online text labels (`friends_online`, `friends_offline`) are defined but not rendered in Part A
- [x] ⚠︎ Cloud banner: when `friend.bannerUrl != null` render image behind row (crop, still frame decode so animated banners do not animate, cache key `url#still`) with horizontal scrim SurfaceLowest alpha 0.78 -> 0.45 (at 55%) -> 0.40; name white, text shadow (black 0.5, 1dp y, 2dp blur); offline name on banner = Body colour — `FriendsScreen.kt:891`, `FriendsScreen.kt:915`, `FriendsScreen.kt:933`
- [x] Trailing icon buttons (48dp, 20 icons): Message (a11y "Message %1$s", `friends_message_cd`) -> `AppRoute.conversation(friendId:displayName:avatarURL:isCloudSubscriber:)`; More vertical (a11y "More options for %1$s", `friends_more_cd`) -> friend actions sheet — `FriendsScreen.kt:864`, `FriendsScreen.kt:873`
- [x] Action icon tint: on banner white 0.72 (offline) / 0.88; else offline Placeholder, online Secondary — `FriendsScreen.kt:859`

#### Friend actions sheet (FriendActionsSheet, opened by More)
- [x] ⚠︎ Sheet looks up the friend by id from the live list; disappears if friend no longer in the (filtered) list — `FriendsScreen.kt:380`
- [x] Header: avatar 48 w/ presence orb (ring SurfaceLow, orb 14), name (titleMedium, 1 line), game line when InGame — `FriendActionsSheet.kt:70`
- [x] Skip-partially-expanded sheet; every action first animates the sheet hidden, THEN dismisses and runs the action — `FriendActionsSheet.kt:51`, `FriendActionsSheet.kt:55`
  ↳ iOS: the sheet dismisses, then `onDismiss` runs the action.
- [x] "Send message" (`friends_send_message`, message icon; `showSendMessage` default true) -> `AppRoute.conversation(...)` — `FriendActionsSheet.kt:90`
- [x] "View profile" (`friends_view_profile`) -> `AppRoute.profile(...)` — `FriendActionsSheet.kt:97`
- [x] ⚠︎ "Open %1$s" with game title (`friends_open_game`) only when presence InGame and currentGame != null; -> `AppRoute.game(gameId: currentGame.game.id)` — `FriendActionsSheet.kt:102`
- [x] Divider, then destructive items: "Undo friendship" (`friends_undo_friendship`, user-minus), "Block user" (`friends_block_user`, ban) — `FriendActionsSheet.kt:113`
- [x] Undo/Block do not act directly; they set confirmation type + user id (rememberSaveable) after the sheet hides — `FriendsScreen.kt:388`

#### Confirmation dialogs (ConfirmationDialog)
- [ ] Alert with centered 56dp avatar icon, centered title and body, destructive-colour confirm button, muted "Cancel" (`friends_cancel`) — `FriendActionsSheet.kt:149`
  ↳ iOS: a system `.alert` (the Sheets artboard maps this dialog 1:1 to `.alert`), so no avatar; title, body, destructive confirm and Cancel match.
- [x] Undo friendship: title "Undo friendship?" (`friends_undo_friendship_title`); body "This will undo your friendship with %1$s. You can send a new request later." (`friends_undo_friendship_text`); confirm "Undo friendship" — `FriendActionsSheet.kt:138`
- [x] Block: title "Block %1$s?" (`friends_block_title`); body "This will block %1$s. They won't be able to see your profile or send you friend requests." (`friends_block_text`); confirm "Block" (`friends_block`) — `FriendActionsSheet.kt:143`
- [x] Dialog shows only while the target user still exists in the friends list — `FriendsScreen.kt:400`
- [x] Confirm clears dialog state, then calls `undoFriendship(userId)` / `blockUser(userId)`; dismiss clears state — `FriendsScreen.kt:409`

#### Requests sheet
- [x] Bottom sheet title "Requests" (`friends_section_requests`, titleLarge 20sp); only openable when Success — `FriendsScreen.kt:355`, `FriendsScreen.kt:681`
- [x] Empty (no received and no sent): "No pending requests" (`friends_requests_empty`, Secondary) — `FriendsScreen.kt:687`
- [x] List (max 480dp): all RECEIVED rows first, then SENT rows — `FriendsScreen.kt:695`
- [x] ⚠︎ Requests list respects the search filter (VM filters requests) — `FriendsViewModel.kt:98`
- [x] Received row (72dp): avatar 40, name, "Wants to be your friend · %1$s" (`friends_request_received`) with `formatRelativeTime(createdAt)` first letter lowercased; Refuse (X icon button, a11y "Refuse request from %1$s", `friends_refuse_cd`), Accept button "Accept" (`friends_accept`, 40dp) — `FriendsScreen.kt:741`, `FriendsScreen.kt:766`
- [x] Sent row: avatar, name, "Request sent" (`friends_request_sent`), text button "Cancel" (`friends_cancel`) — `FriendsScreen.kt:790`
- [x] Tapping the left part of a row closes the sheet and opens `AppRoute.profile(...)` for that user — `FriendsScreen.kt:359`
- [x] Accept/Refuse/Cancel do NOT close the sheet; row disappears via live list — `FriendsScreen.kt:363`

#### Actions, offline guard, snackbars (FriendsViewModel.act)
- [x] ⚠︎ Every action (accept, refuse, cancel, undo friendship, block) first checks `networkMonitor.isOnline`; if offline emits Offline event WITHOUT trying — `FriendsViewModel.kt:223`
- [x] ⚠︎ Single-flight guard (`actionRunning` compareAndSet): second action while one runs is silently dropped — `FriendsViewModel.kt:227`
- [x] Repo returns Bool; true -> success event, false -> Failed event; flag released in finally — `FriendsViewModel.kt:230`
- [x] Snackbar copy: Accepted "Friend request accepted" (`friends_request_accepted`), Refused "Friend request refused" (`friends_request_refused`), Cancelled "Request cancelled" (`friends_request_cancelled`), Removed "Friend removed" (`friends_friendship_removed`), Blocked "User blocked successfully" (`friends_user_blocked`), Failed "That didn't go through. Try again." (`friends_action_failed`), Offline "You're offline. Try again once you're connected." (`friends_action_offline`) — `FriendsScreen.kt:150`
- [ ] Events are one-shot (buffered channel); shown via the shared snackbar host, each queued — `FriendsViewModel.kt:127`
  ↳ iOS: one-shot through HydraUI `EventQueue` (kept while the tab is covered); the shell's ToastHost shows the newest toast, replacing one on screen, rather than queueing them (ios/App).
- [x] No optimistic updates; lists refresh from the repository flows after the action — `FriendsViewModel.kt:147`
- [x] Sheets/dialog state (add friend, requests, selected friend, confirmation, picker) is saved across rotation — `FriendsScreen.kt:249`

### Add friend sheet (AddFriendSheet)
- [x] Opened from the bar's Add friend half or the empty-state button; requires Success (needs `myFriendCode`) — `FriendsScreen.kt:420`
- [x] Skip-partially-expanded sheet, content padded for keyboard (imePadding) — `AddFriendSheet.kt:77`, `AddFriendSheet.kt:82`
  ↳ iOS: a fitted sheet; the system lifts it above the keyboard.
- [x] Title "Add friend" (`add_friend_title`, heading semantics); helper "Ask your friend for their 8-character friend code." (`add_friend_helper`); label "Friend code" (`add_friend_code_label`) — `AddFriendSheet.kt:85`
- [x] Code field: 48dp, mono (Noto Sans Mono) SemiBold 16sp, letterSpacing 2sp, placeholder "XXXXXXXX", single line, no autocap, autocorrect off, ASCII keyboard, return key = Search, focused border Muted else BorderStrong — `AddFriendSheet.kt:208`
  ↳ iOS: `HydraFont.mono` (SF Mono) stands in for Noto Sans Mono.
- [x] Clipboard (paste) trailing button (a11y "Paste from clipboard", `add_friend_paste_cd`) — `AddFriendSheet.kt:261`
- [x] ⚠︎ Paste: reads first clipboard item as text; if non-blank feeds it through `onFriendCodeChange` (so it is sanitized/truncated/auto-looked-up); blank clipboard does nothing — `FriendsScreen.kt:191`
- [x] ⚠︎ Code sanitising: keep only letters/digits (`isLetterOrDigit`, Unicode letters included), max 8 (`FRIEND_CODE_LENGTH`), case preserved (ids are case-sensitive) — `FriendsViewModel.kt:157`, `FriendsViewModel.kt:71`
- [x] ⚠︎ Changing the code to a different value cancels in-flight lookup and resets state (lookup Idle, requestSent false); unchanged value is ignored — `FriendsViewModel.kt:160`
- [x] ⚠︎ Auto lookup fires as soon as the code reaches 8 chars; return/Search key calls `lookUpFriendCode` (no-op unless exactly 8) — `FriendsViewModel.kt:163`, `FriendsViewModel.kt:168`
- [x] Lookup states: Searching (16dp spinner + "Searching…", `add_friend_searching`), NotFound ("User not found", `add_friend_not_found`, error colour), Self ("That's your own friend code", `add_friend_self`, Secondary), Found card — `AddFriendSheet.kt:282`
- [x] ⚠︎ Lookup order: findByFriendCode -> null = NotFound; same id as `me` = Self; else relation = Friends if in friends list, else Pending if ANY request (sent or received) with that user, else None — `FriendsViewModel.kt:172`
- [x] ⚠︎ Lookup relation read from current repo snapshots (`first()`), not live — `FriendsViewModel.kt:178`
- [x] Found card (tap): avatar 40, displayName (bodyLarge SemiBold), "See profile" (`add_friend_see_profile`), chevron; tap closes sheet, resets add-friend state, opens `AppRoute.profile(...)` for that user — `AddFriendSheet.kt:318`, `FriendsScreen.kt:432`
- [x] Primary button below the card (full width) by state: requestSent -> outline "Friend request sent" with green check; Friends -> outline "Already friends" green check; Pending -> outline "Request pending" clock; None -> filled "Send request" with user-plus — `AddFriendSheet.kt:120`
- [x] Outline states are inert (empty onClick) — `AddFriendSheet.kt:122`
- [x] Send request: only when Found and relation None; offline -> Offline snackbar event ("You're offline…"); single-flight; success -> `requestSent = true` and relation becomes Pending; failure -> Failed snackbar ("That didn't go through. Try again.") — `FriendsViewModel.kt:194`
- [x] ⚠︎ Send request is a separate offline/single-flight path from `act` (shares `actionRunning`) — `FriendsViewModel.kt:201`
- [x] Divider with centered "or share yours" (`add_friend_or_share`) — `AddFriendSheet.kt:152`
- [x] Own code block: label "Your friend code" (`add_friend_your_code`), code in mono SemiBold 18sp, letterSpacing 2sp, Muted — `AddFriendSheet.kt:171`
- [ ] Copy button (a11y "Copy friend code", `add_friend_copy_cd`): copies plain text (label "Hydra friend code") to clipboard then snackbar "Friend code copied" (`add_friend_code_copied`) — `FriendsScreen.kt:198`
  ↳ iOS: copies, then the sheet confirms it (the icon turns to a check for 2 s, success haptic, VoiceOver announcement) instead of a toast: the shell's ToastHost sits under sheets, and iOS has no system copy confirmation like Android 13+.
- [x] Share button (a11y "Share friend code", `add_friend_share_cd`): system share sheet with text "Add me on Hydra! My friend code is %1$s" (`add_friend_share_text`) — `FriendsScreen.kt:204`
- [x] ⚠︎ Share launch guarded by `rememberLaunchGuard` (ignores re-taps until the app returns after leaving, or released) — `FriendsScreen.kt:135`, `LaunchGuard.kt:25`
- [x] ⚠︎ Dismissing the sheet (swipe/scrim/back) resets add-friend state (code, lookup, requestSent) and cancels lookup — `FriendsScreen.kt:424`, `FriendsViewModel.kt:217`

### Navigation (FN / CN)
- [x] Profile (friend row, request rows, found user, action sheet): `AppRoute.profile(userId:displayName:avatarURL:isCloudSubscriber:)` — `FriendsNavigation.kt:10`
- [x] My profile: `AppRoute.profile(...)` with `me` summary — `FriendsNavigation.kt:11`
- [x] Open game from friend's actions: `AppRoute.game(gameId:)` — `FriendsNavigation.kt:12`
- [x] Message: `AppRoute.conversation(friendId:displayName:avatarURL:isCloudSubscriber:)`; `navigateToConversation` uses launchSingleTop (reopening same conversation from its profile pops back to it) — `ConversationNavigation.kt:27`
- [x] Official chat: `AppRoute.officialChat`, launchSingleTop — `ConversationNavigation.kt:25`
- [x] `ConversationRoute(friendId, displayName, avatarUrl, isCloudSubscriber)` matches `AppRoute.conversation` params; `OfficialChatRoute` = `AppRoute.officialChat` — `ConversationNavigation.kt:14`
- [x] `navigateOnce` de-dupes rapid double navigations — `ConversationNavigation.kt:27`
- [x] Both routes wrapped in ProvideNavTransition (shared-element/nav transition for avatars) — `ConversationNavigation.kt:39`

### Possible gaps (no iOS equivalent planned)
- System back handler closing the search field (`BackHandler`): iOS has no hardware back; needs a Cancel / toggle-only equivalent — `FriendsScreen.kt:277`
  ↳ iOS: the X at the field's end.
- The title "Friends" while search is open (`FriendsScreen.kt:285`): the field is in the top bar's row on iOS, so it takes the title's place.
- Clipboard ClipData label "Hydra friend code": UIPasteboard has no label, drop silently — `FriendsScreen.kt:200`
  ↳ iOS: dropped.
- Still-frame banner decode (`BitmapFactoryDecoder`, cache key `#still`, so animated banners do not animate): not mentioned in AGENTS.md; RemoteImage must show the first frame only — `FriendsScreen.kt:893`
  ↳ iOS: `FriendBanner` shows `RemoteImage(url, still: true)`: the first frame, cached in memory as `url#still`, while banners play everywhere else.
- (Equivalents exist in HydraUI: LaunchGuard.swift, TabReselect.swift cover share guard, tab-reselect scroll; verify they are used.) — `FriendsScreen.kt:135`, `FriendsScreen.kt:248`, `FriendsScreen.kt:736`
  ↳ iOS: `scrollToTopOnTabReselect()` and shared avatars are used; the share guard is ShareLink's own modal sheet.
### Conversation (direct chat) — `AppRoute.conversation(friendId:displayName:avatarURL:isCloudSubscriber:)`
Paths: `chat/` = android/feature/friends/src/main/kotlin/.../friends/chat/. Entry: `ConversationNavigation.kt:15,27` (launchSingleTop: reopening same chat from a profile pops back to it).
- [x] Route params build a placeholder `UserSummary(friendId, displayName, avatarUrl, isCloudSubscriber)`; live friend (`friendState?.user`) overrides it once the friends list has them — `ConversationViewModel.kt:53`, `ConversationScreen.kt:174`
- [x] VM init calls `chat.open(friend)`; retry button calls it again — `ConversationViewModel.kt:142-148`
- [x] Top bar 64pt: back (`chat_back` "Back"), tappable avatar+name area (label `chat_view_profile_of` "View %1$s's profile") -> `AppRoute.profile(userId:displayName:avatarURL:isCloudSubscriber:)` — `ConversationScreen.kt:577-603`
  ↳ iOS: the system back button; avatar and name sit in a glass title capsule (design canvas), 44 pt high like the bar's buttons: a taller one is cut at the top while the chat slides in. "View %1$s's profile" is the name button's accessibility hint.
- [x] Avatar 36 with presence orb (10) and shared transition `shared = true`; name titleMedium 1 line ellipsis — `ConversationScreen.kt:603-610`
- [x] Subtitle priority: typing (green dots + `chat_typing_short` "typing…") > in-game line (FriendGameLine, tappable label `chat_open_game` "Open %1$s" -> `AppRoute.game(gameId:)`) > Online/InGame-without-game `chat_online` "Online" (Secondary, medium) > Offline `chat_offline` "Offline" (Placeholder) — `ConversationScreen.kt:611-634`
  ↳ iOS: the friend's status is read before the first frame, so the title opens at its full width.
- [x] ⚠︎ Options (more-vertical, label `chat_friend_options` "Options for %1$s") only shown when `friendState != null` (i.e. still friends) — `ConversationScreen.kt:637`
- [x] Options -> `FriendActionsSheet` (shared with friends list, `showSendMessage = false`, onSendMessage no-op): View profile -> `AppRoute.profile`, Open game -> `AppRoute.game`, Undo friendship / Block -> `ConfirmationDialog` — `ConversationScreen.kt:458-473`
- [x] Opening a profile or a game, from the title or the options sheet, closes the keyboard, and it stays closed when you come back; an open emoji panel stays open — `ConversationScreen.kt:230`
  ↳ iOS: the screen resigns the field before it navigates (`leave(for:)`); otherwise iOS brings the keyboard back over the message field.
- [x] Confirm undo/block: dialog dismiss clears; confirm -> `friends.undoFriendship(id)` / `friends.blockUser(id)`; result true -> pop back (`onBack`); false/exception -> snackbar `friends_action_failed` "That didn't go through. Try again." — `ConversationViewModel.kt:60-75`, `ConversationScreen.kt:204-209`
- [x] ⚠︎ Options sheet only shows if `friendState` non-null; dialog state survives rotation (rememberSaveable) — `ConversationScreen.kt:201-203`
  ↳ iOS: no rotation to survive.
- [x] Visibility: on resume `chat.setVisibleConversation(friendId)`, on pause/dispose null (suppresses unread/push for the open chat and auto-marks read); `onCleared` also nulls it and discards draft image temp files — `ConversationScreen.kt:196-199`, `ConversationViewModel.kt:325-332`
  ↳ iOS: on appear/disappear, plus scene phase: in the background nothing counts as visible. The view model's `isolated deinit` discards the draft images.
- [x] Body states: empty+Load.Error -> `chat_load_failed` "Couldn't load messages." + outline button `chat_retry` "Retry"; empty+not Loaded -> centered spinner (Muted); empty+Loaded -> NoMessages; else list — `ConversationScreen.kt:316-322,790-799`
- [x] NoMessages: 56 icon tile (message icon), title `chat_no_messages` "No messages yet", body `chat_empty_description` "Say hi to %1$s." — `ConversationScreen.kt:760-787`
- [x] Message list is reversed (newest at bottom, `reverseLayout`), padding 12/12/4/12; it runs down to the bottom of the screen behind the floating composer, whose measured height (field, reply strip, images, hint, keyboard or emoji panel) is added to the bottom padding in the same layout pass, so the newest message rests above the field and moves with it frame by frame; loading, empty and error states centre above the composer; spinner row (20pt) appended at the older end while `loadingOlder` — `ConversationScreen.kt:330,395-451,727-742`
  ↳ iOS: a bottom-anchored `ScrollView` stands in for `reverseLayout`. The anchor alone lands on estimated row heights (image rows, a thread already loaded on reopen), so the list also scrolls to its newest row by id until it first settles (a scroll of yours ends that early), and every open lands on the newest message. Each of those scrolls waits for the layout pass to end: scrolling inside it changes the layout again, and SwiftUI could then go round forever with the app frozen. When its height changes (keyboard, emoji panel, composer, reply strip) it keeps its bottom edge where it was, as Android's reversed list does with `adjustResize`: at the newest message it stays on it (by id, so image rows land right), and anywhere above, the message that sat just above the composer stays there. When every message fits on the screen the list doesn't scroll at all, the bottom anchor alone places them: a scroll by id asked for while the keyboard closed under a profile was applied again on the way back and pushed the messages off the screen. Nothing snaps; a finger on the list (interactive dismiss) holds the re-scroll until it lifts. Older pages still load above without moving the rows in view.
- [x] ⚠︎ Paging: when last visible item index >= rowCount-6 and `hasMoreBefore && !loadingOlder` -> `loadOlder()`; page size 50 (repo `PAGE_SIZE`). A page that fails is asked for again only when the list moves, never by itself — `OlderMessages.kt`, `NetworkChatRepository.kt:892`
  ↳ iOS: "six rows from the top" is 600 pt from the top, measured once the bottom anchor settles. After a failed page, your next scroll asks again.
- [x] Row grouping (`chatRows`): Day divider when day changes (and before first); new group when sender changes, day changes, gap > 5 min (`GROUP_GAP_MILLIS`), or message is the "New messages" seq; `last` = group's last message (shows time); `emojiCount` is 0 for replies/image messages/hidden — `ChatRows.kt:36-64`
- [x] Day divider label: "Today" `chat_today` / "Yesterday" `chat_yesterday` / `MMM d` same year / `MMM d, yyyy`; uppercased, bold 12, 0.5 letter-spacing, lines both sides — `ConversationScreen.kt:684-721`
- [x] "New messages" divider `chat_new_messages` "New messages" (Muted, no uppercase, line alpha .4) — `ConversationScreen.kt:697-699`
- [x] ⚠︎ Divider placement: computed ONCE after first `Load.Loaded` (`dividerPlaced`): seq of first message `!fromMe && seq > thread.lastReadSeq`; saved across rotation; while scrolled up and a friend message arrives and divider is null, it is set to the first new seq; cleared when you send (own newest message) — `ConversationScreen.kt:216-224,241-244,259-267`
- [x] ⚠︎ Auto-scroll: when latest friend seq increases (not first load) and list is within index<=1 -> animate to bottom; otherwise remember `unseenFrom` for the jump-button badge — `ConversationScreen.kt:231-246`
  ↳ iOS: "near the bottom" is within 400 pt of the end rather than item index ≤ 1. Logic in the view model (`apply`), tested.
- [x] ⚠︎ Own newest message (sent here or from another device; not the first load) -> clear divider + unseen, animate scroll to bottom — `ConversationScreen.kt:257-267`
- [x] `atBottom` = first visible index 0 and scroll offset < 200px — `ConversationScreen.kt:228`
- [x] ⚠︎ Mark read: whenever atBottom and thread Loaded (re-runs on `latestSeq`/load change) -> clear unseen + `chat.markRead` (repo debounces 500ms `MARK_READ_DELAY_MILLIS`, posts latest seq, skips if already marked; updates `lastReadSeq` and unread count) — `ConversationScreen.kt:248-253`, `NetworkChatRepository.kt:545-556,893`
  ↳ iOS: also only while the screen is on top and the app is active, which `collectAsStateWithLifecycle` gives Android; before this fix it marked read in the background. In the view model (`updateReadState`), tested.
- [x] Jump-to-latest button (48 circle, chevron-down, 12 above the field or reply strip and lined up with the composer's right edge, moving with it) when `!atBottom && messages nonEmpty`, fading and scaling from .6 in 220ms; a11y label `chat_jump_to_latest` "Jump to latest messages" or plural `chat_jump_to_new` "Jump to %d new message(s)"; badge shows count, "99+" over 99 — `ConversationScreen.kt:453-460,744-791`
- [x] `unseen` = count of friend messages with seq >= `unseenFrom` — `ConversationScreen.kt:246`
- [ ] Tap quote -> `jumpTo(replyToSeq)`: scroll to row, flash ring for 1,600ms; no-op if the message isn't loaded — `ConversationScreen.kt:277-286`
  ↳ unverified: tap not driven here.
- [x] Highlight rings: Flash (jumped-to, 2pt, alpha .9), Active (long-press target / reply target / reaction picker target, 1pt alpha .5) — `ConversationScreen.kt:338-343`, `ChatBubbles.kt:553-570`
- [ ] Links: if `linkHost(url)` in trusted hosts open externally (Safari equivalent, errors swallowed) else show LeavingHydraSheet — `ConversationScreen.kt:288-290`
  ↳ unverified: opening Safari not tried; the leaving sheet was seen through `-HydraOpen chat.leaving`.
- [x] Selecting reply (swipe or sheet) focuses the composer — `ConversationScreen.kt:292-294`
- [x] Max bubble width = (width - 24) * 0.78 — `ConversationScreen.kt:315`

### Conversation: message bubbles, quotes, reactions, images
- [x] Mine = Muted fill with Background text, friend = SurfaceLow + 1pt Border; link colors mine #2350C8 / friend #7AA2FF, underlined — `ChatBubbles.kt:218-227,256-258,594-595`
- [x] Bubble corner radii: 12 outer, 4 inner on the sender's side at group interior (`first`/`last`) — `ChatBubbles.kt:543-551`
  ↳ iOS: 18 outer / 6 inner, after the design canvas's chat bubbles (20/6); Android's 12/4 reads as boxy next to Liquid Glass.
- [x] Group spacing: 12pt above first of group, 2pt otherwise; time (`formatTime`, locale short time) under the group's last message, 12pt MetaText #99D0D1D7 — `ChatBubbles.kt:119-122,172-178`
- [x] Text 15/21; emoji-only messages (<=3 emoji: 40/48, else 28/36) drop the bubble; counted via pictograph ranges, ZWJ sequences count once, skin tones/VS16/tags/keycap ignored — `ChatBubbles.kt:275-283`, `ChatText.kt:57-88`
- [x] Links detected with `https?://[^\s<>"]+` (case-insens.); trailing `.,!?;:'"]}*` stripped; trailing `)` stripped only if unbalanced; URLs with length <= 8 ignored — `ChatText.kt:19-48`
- [x] `linkHost`: after `://`, before `/ ? #`, after `@`, lowercased — `ChatText.kt:50-51`
- [x] ⚠︎ Non-Sent messages (pending/failed) render at alpha 0.6; failed text message gets dashed Error border + "Not sent · Retry" line — `ChatBubbles.kt:200,213,223,464-490`
- [x] NotSentLine: alert icon, `chat_send_failed` "Not sent" + " ·", underlined bold `chat_retry` "Retry" (min 44 touch) -> `retry(messageId)` — `ChatBubbles.kt:464-490`, `ConversationViewModel.kt:191-196`
- [x] Retry result RateLimited sets `cooldownUntil` (no shake) — `ConversationViewModel.kt:194`
- [x] Hidden (moderated) message: ban icon + italic `chat_message_removed` "Message removed for breaking chat rules"; no actions, no reactions, no swipe — `ChatBubbles.kt:118,241-253`
- [ ] Long-press bubble (only when delivered = status Sent && seq != null, and not hidden) -> MessageActionsSheet; haptic comes from the long-press — `ChatBubbles.kt:116,150,230-237`
  ↳ iOS: the native context menu (`contextMenu`); the system plays its own haptic.
  ↳ unverified: long-press not driven here.
- [x] A11y description: `chat_message_cd_mine` "You: %1$s" / `chat_message_cd_friend` "%1$s: %2$s"; long-click label `chat_message_actions` "Message actions" — `ChatBubbles.kt:203-208`
  ↳ iOS: VoiceOver reads "sender: text, time"; the actions are accessibility actions (Reply, More reactions, Copy text, Report message).
- [x] Quote block (reply): bg #14121212 (mine) / #0FFFFFFF; header = reply icon + "You" (`chat_you`) or friend name; body 1 line (`quotedText`: removed text / text / plural `chat_images` "Image" | "%1$d images") — `ChatBubbles.kt:293-358`
- [x] ⚠︎ Quote whose original is unavailable (`reply == null`): italic `chat_reply_unavailable` "The original message is no longer available", not tappable; otherwise tappable (label `chat_jump_to_original` "Go to the original message") — `ChatBubbles.kt:301-324`
- [ ] Swipe-to-reply: horizontal drag toward the middle (left for mine, right for friend), threshold 64dp, max 96dp, reply icon fades in with progress, haptic LongPress once on crossing threshold, springs back; replies on release if armed. Enabled only when delivered && canSend && !hidden — `ChatBubbles.kt:125,491-541`
  ↳ iOS: a `UIPanGestureRecognizer` that only begins sideways toward the middle, so the list still scrolls.
  ↳ unverified: swipe not driven here. On a device, check it against iOS 26's swipe-back from anywhere on friend messages (both go right).
- [x] Reactions: one pill each for friend/mine, merged into one pill with "2" when both used the same emoji; pill 28 high, mine = #2D2D2D + Muted .6 border, friend = SurfaceLow + BorderStrong; pending own reaction alpha .6; overlaps bubble edge by 8 (non-emoji-only) — `ChatBubbles.kt:157-168,359-440`
- [ ] Reaction pill tap: if `canSend && delivered` -> react(emoji) (toggle/switch semantic); else shows explanation popup; long-press always shows the popup; popup auto-dismisses after 2,500ms, centered above anchor (below if no room) — `ChatBubbles.kt:416-440,445-461`
  ↳ unverified: pill tap and long-press popup not driven here.
- [x] Pill a11y/popup copy: `chat_reaction_mine` "You reacted with %1$s", `chat_reaction_friend` "%1$s reacted with %2$s", `chat_reaction_both` "You and %1$s reacted with %2$s"; hint (only if canSend): `chat_reaction_remove_yours` "Tap to remove yours" (both), `chat_reaction_remove` "Tap to remove" (mine), `chat_reaction_switch` "Tap to switch to %1$s" (you have another), `chat_reaction_add` "Tap to react too" — `ChatBubbles.kt:387-401`
- [x] ⚠︎ `react()`: one per seq per 500 ms and while in flight (`reacting` `ActionCooldown`); remembers emoji in recents; picking your CURRENT reaction sends null (removes); result RateLimited -> hint `chat_reaction_rate_limited_hint` "You're reacting too fast. Wait a moment and try again."; Failed -> `chat_reaction_failed_hint` "Couldn't save your reaction. Try again." (hint shows 5,000ms) — `ConversationViewModel.kt:272-289,302-309`
- [x] Images grid: 1 image keeps aspect (max 280, min 96w/64h, default 16:9 when unknown, never upscaled); 2: 280w 2 cols 160h; 3: first 156h full-width, other two 104h; 4: 2x2 at 120h; cell gap 2; radius 12 — `ChatImages.kt:70-97,113,152-186`
- [ ] Image cell tap: if status != Sent or url null -> inert; covered spoiler -> reveal (id stored in `revealed`, saved across rotation, per-screen); else open fullscreen viewer; long-press -> actions (when delivered) — `ChatImages.kt:175-181`, `ConversationScreen.kt:193-194,351-352`
  ↳ unverified: taps (spoiler reveal, opening the viewer) not driven; the viewer was seen through `-HydraOpen chat.viewer`.
- [x] Spoiler cover: blur 28 + centered pill `chat_spoiler` uppercased "SPOILER" (12 bold, .5 spacing); no cover when status Blocked (blocked shows blurred instead) — `ChatImages.kt:162,260-290`
- [x] A11y labels: `chat_open_image` "Open image", `chat_open_image_of` "Open image %1$d of %2$d", `chat_show_spoiler_image` "Show spoiler image", `chat_show_spoiler_image_of` "Show spoiler image %1$d of %2$d" — `ChatImages.kt:163-168`
- [x] Busy states: Pending shows determinate bottom bar (3pt, `uploadProgress`), Checking indeterminate; images dimmed .6 while busy/failed — `ChatImages.kt:141-145,188-201`
- [x] Blocked overlay (#99121212): eye-off + `chat_image_not_sent` "Not sent" — `ChatImages.kt:202-211`
- [x] Failed overlay: pill button sync icon + `chat_retry` "Retry" -> `retry(messageId)` — `ChatImages.kt:212-228`
- [x] Removed images placeholder: eye-off, plural `chat_image_removed` "Image removed" / "Images removed", `chat_image_removed_description` "It broke the chat rules."; min height max(first cell, 112) — `ChatImages.kt:115-139,232`
- [x] Status line under own image message until delivered: Pending `chat_sending_progress` "Sending %1$d%%"; Checking plural `chat_checking_images` "Checking image(s)"; Blocked plural `chat_images_blocked` "Not sent. It may break the chat rules." / "Not sent. They may break the chat rules." + Remove; Failed `chat_images_failed` "Couldn't send." (or `chat_images_daily_limit` "You've reached today's image limit. Try again tomorrow." when failure == DailyImageLimit) + Retry + Remove (underlined bold, min 44); errors red with alert icon — `ChatImages.kt:293-338`
- [x] Remove on a failed/blocked image message -> `dismiss(messageId)` (`chat.dismiss`) — `ConversationViewModel.kt:199-201`
- [x] Caption under images keeps its own bubble; replies keep bubble to hold the quote — `ChatBubbles.kt:117-118,141-154`
- [x] Fullscreen viewer (core/ui `FullscreenImageViewer`): close label `chat_close_image` "Close image", description `chat_image_from` "%1$s · %2$s" (sender "You" or friend name, time); null url closes — `ConversationScreen.kt:519-532`

### Conversation: composer
- [x] The composer floats over the messages with no bar and no divider: a gradient from clear to Background dims them towards the bottom edge, the gaps around the field pass touches to the list, the field itself doesn't — `ConversationScreen.kt:162,897-913`
  ↳ iOS: the composer sits in a `safeAreaBar` with its bottom scroll edge effect hidden. Left automatic, iOS 27.0 drew that effect as a dark bar with a hairline as soon as the hint line showed, and 27.3 as a blur. The official chat keeps the automatic effect.
- [x] Rounded bar (radius 24) SurfaceLow; border Error when over limit, BorderStrong when reply/draft/images present, else Border — `ConversationScreen.kt:861-866`
  ↳ iOS: a glass field (design canvas Inputs): the red border shows over the limit; no Border/BorderStrong switch on glass.
- [x] Placeholder `chat_message_placeholder` "Message %1$s"; 15/21; sentence capitalisation; multi-line up to 5 lines; disabled when `!thread.canSend` — `ConversationScreen.kt:916-950`
- [x] ⚠︎ Draft text is held in the VM (survives rotation); typing any non-blank text calls `chat.notifyTyping` (repo throttles to one ping per 3,000ms `TYPING_PING_MILLIS`; skipped if `!canSend`) — `ConversationViewModel.kt:150-153`, `NetworkChatRepository.kt:558-564,894`
- [x] Emoji button (smile / keyboard icon swap; labels `chat_add_emoji` "Add emoji" / `chat_show_keyboard` "Show keyboard"); toggles an in-composer emoji panel in place of the keyboard; disabled when `!canSend` (and closes panel) — `ConversationScreen.kt:868-870,894-915`
  ↳ iOS: Android's Back can't close the panel; the keyboard button or tapping the field does.
- [x] Emoji panel reserves last keyboard height (fallback 300 + nav inset), transitions Open/ToKeyboard/Closed with 600ms start / 1,000ms rise timeouts; Back closes it — `ConversationScreen.kt:154-160,871,1019-1065`
  ↳ iOS: `EmojiPanelState` (closed/open/toKeyboard) as on Android. The height is the keyboard's frame above the home indicator; while the panel is up the screen ignores the keyboard, so the keyboard comes up over it and they swap in one update (before this fix the composer dropped and rose and the list went blank). Checked frame by frame on the simulator.
- [x] Emoji panel: category tab row (7 tabs: Recent, People, Nature, Activity, Travel, Objects, Symbols; icons clock/smile/globe/gamepad/pin/image/heart; active = Muted + 2pt underline), 8-column grid, 26pt glyphs, 44 cells; title row uppercased category label; panel has NO search; picking appends to draft + remembers recent — `ChatSheets.kt:356-418,419-462`, `ConversationViewModel.kt:291-294`
- [x] Recent emoji: session-only, newest first, max 16 (`RECENT_EMOJI`), seeded with `👍 ❤️ 😂 😮 😢 🔥 🎮 💀 😭 🙏 👀 ✨ 🤝 💯 😎 🥲` — `ConversationViewModel.kt:132,296-300,335`, `ChatText.kt:135`
- [x] Emoji catalog (People/Nature/Activity/Travel/Objects/Symbols) with search names: copy the exact lists — `ChatText.kt:96-132`
- [x] Category labels: `chat_emoji_category_recent` "Recent", `_people` "Smileys & people", `_nature` "Animals, nature & food", `_activity` "Activities & games", `_travel` "Travel & places", `_objects` "Objects", `_symbols` "Symbols" — `ChatSheets.kt:509-520`
- [x] Image button (only when `imagesEnabled`): enabled when canSend && !preparingImages && images < 4; spinner ring (30) while preparing; label `chat_add_images` "Add images" — `ConversationScreen.kt:951-967`
- [ ] Picker: system multi-image picker limited to 4 (`IMAGES_PER_MESSAGE`); a launch guard prevents double-launch; result -> `addImages(uris)` — `ConversationScreen.kt:186-190,422`, `ChatImages.kt:447`
  ↳ iOS: `PhotosPicker` (ordered, images, up to 4). A pick it can't copy out (still in iCloud) now shows the unreadable hint instead of vanishing.
  ↳ unverified: the real PhotosPicker was not opened.
- [ ] ⚠︎ Paste/keyboard-inserted images (IME content receiver) accepted only when imagesEnabled && canSend && !preparing && < 4; releases the IME permission when read — `ConversationScreen.kt:858-860,930-942`
  ↳ iOS: not ported. Pasting or keyboard-inserting images would need `PasteButton`/`onPasteCommand` on the field; Android-only for now.
- [x] ⚠︎ `addImages`: ignored while preparing; `chat.prepareImages(uris, existing)` scales/strips metadata; errors map to a hint for 5,000ms: `chat_image_error_too_many` plural "Up to %1$d image(s) per message.", `chat_image_error_unsupported` "Only images can be sent.", `chat_image_error_gif_too_large` "GIFs can be up to 8 MB.", `chat_image_error_too_large` "Too large to send. Images in one message can add up to 16 MB.", `chat_image_error_unreadable` "Couldn't read that image. Try another one." — `ConversationViewModel.kt:204-237`, `ChatImages.kt:438-444`
- [x] Draft images strip (88pt tiles, radius 8, horizontal scroll; label `chat_images_to_send` "Images to send", names `chat_image_number` "Image %1$d"): spoiler toggle (eye-off, `chat_mark_as_spoiler` "Mark %1$s as spoiler", switch semantics, selected = Muted fill) and remove (`chat_remove_image` "Remove %1$s"); spoiler tiles blur 12 + "SPOILER" label at bottom — `ChatImages.kt:341-436`, `ConversationViewModel.kt:219-228`
- [ ] Reply strip above input (52 high): reply icon, heading `chat_replying_to` "Replying to <b>%1$s</b>" (name bold) or `chat_replying_to_self` "Replying to <b>yourself</b>", preview text (or plural images) 1 line; tap = `jumpTo` (label `chat_show_replied_message` "Show the message you're replying to"); close `chat_cancel_reply` "Cancel reply" — `ConversationScreen.kt:1067-1114`
  ↳ unverified: the strip was seen; tapping it (jump) not driven.
- [x] Send button (48 circle) appears (expand+scale .4+fade) when draft non-empty OR images OR cooldown; label `chat_send` "Send message"; Muted fill + dark icon when sendable, else SurfaceLow + Secondary icon; enabled = canSend && (draft not blank || images) — `ConversationScreen.kt:970-984,1129-1158`
- [x] `sendable` = (trimmed length 1..2000 or images && length <= 2000) && !coolingDown && !preparing — `ConversationScreen.kt:427-428`
- [x] ⚠︎ `send()`: trims text; returns if empty&no images, preparing, or `!canSend`; if length > 2,000 (`MESSAGE_MAX_LENGTH`, UTF-16 units, after trim) or now < cooldownUntil -> shake only, draft kept; else clears draft/reply/images immediately then `chat.send(friend,text,reply,images)` — `ConversationViewModel.kt:155-178`
- [x] ⚠︎ Send result: RateLimited -> restore draft if `!result.kept`, set `cooldownUntil`, shake; NotFriends -> restore draft; Sent/Failed -> nothing (Failed shows as "Not sent" bubble). `restore` skips (and discards image files) if user already typed/attached something new — `ConversationViewModel.kt:168-189`
- [x] Shake animation on composer: x offsets 8,-8,6,-6,3,0 each 40ms — `ConversationScreen.kt:835-840`
  ↳ iOS: `keyframeAnimator` with the same offsets, plus an error haptic (`sensoryFeedback(.error)`) Android doesn't have: kept, a refused send should be felt on iPhone.
- [x] Cooldown: now ticks every 100ms; send button shows red ring (30, `COOLDOWN_SPAN` 10,000ms drain) + whole seconds remaining (ceil) in ErrorText — `ConversationScreen.kt:379-387,429-430,562-563,1140-1148`
- [x] Counter shows from 1,800 chars (`MESSAGE_COUNTER_FROM`): `chat_counter` "%1$s / %2$s" with locale grouping ("1,850 / 2,000"); bold ErrorText when over — `ConversationScreen.kt:435-441`, `ChatText.kt:7`
- [ ] Over-limit text beyond char 2,000 (offset by leading whitespace trimmed) is shaded Error@.35 — `ConversationScreen.kt:431,1160-1163`
  ↳ iOS: a `TextField` can't shade part of its text. Over the limit the field gets the red border, the counter turns red and bold, and the hint says how many to remove.
- [x] ⚠︎ Hint line priority (single line under bar, error-tinted flag in parens): `!canSend` `chat_cannot_send_hint` "You can only message friends. Your history with %1$s stays here." (neutral) > cooling down `chat_rate_limited_hint` "You're sending messages too fast. Wait a moment before sending more." (err) > image error (err) > reaction rate-limit (err) > reaction failed (err) > too long plural `chat_message_too_long` "Too long to send. Remove %d character(s)." (err) > typing `chat_typing` "%1$s is typing…" (neutral, animated dots); the hint and the counter each sit on a Background surface, so they keep 4.5:1 over any message — `ConversationScreen.kt:349-358,1012-1037,1047`
  ↳ iOS: the hint line wraps instead of staying on one line, so it isn't cut at large text sizes.
- [x] Typing dots: 3 dots 4pt, 400ms reverse bounce, 150ms stagger, lift 3pt, alpha .4-1; static alphas 1/.7/.4 when animations disabled — `ConversationScreen.kt:653-681`
- [x] Typing indicator source: `chat.typing` set contains friend id; set by websocket `chatTyping` event, auto-clears after 5,000ms (`TYPING_SHOWN_MILLIS`) or when a message from them arrives — `ConversationViewModel.kt:82-84`, `NetworkChatRepository.kt:603,673-682,895`
- [x] Non-friend (`canSend == false`): composer disabled, emoji panel closed, reply/react/swipe hidden; Copy and Report still available (Report only for friend's messages) — `ConversationScreen.kt:868-870`, `ChatSheets.kt:119,160-165`

### Conversation: message actions sheet
- [ ] Opens on long-press of a delivered, non-hidden message; sheet is full-height (skipPartiallyExpanded) — `ChatSheets.kt:104`
  ↳ iOS: a native context menu with the reactions as a `ControlGroup` palette, instead of a sheet.
  ↳ unverified: long-press not driven here.
- [ ] Header: bold sender ("You"/friend name) " · " summary (text or plural images), 1 line — `ChatSheets.kt:102-118`
  ↳ iOS: a context menu has no header; its preview is the message itself.
- [x] If `canSend`: quick reactions row `👍 ❤️ 😂 😮 😢 🔥` (44 circles, label `chat_react_with` "React with %1$s", current reaction highlighted/selected) + "more" button (label `chat_more_reactions` "More reactions") + divider + Reply (`chat_reply` "Reply") — `ChatSheets.kt:119-158`, `ChatText.kt:10`
  ↳ iOS: five quick reactions, without 🔥: a menu's palette fits six items, and with six emoji "More reactions" was hidden until you scrolled the row. 🔥 is in the picker.
- [ ] Quick react: `react(seq, emoji)` (toggle off if same) then closes sheet — `ConversationScreen.kt:481-484`
  ↳ unverified: palette tap not driven here (the view model's react is tested).
- [x] More reactions -> EmojiPickerSheet (title `chat_choose_reaction` "Choose a reaction", close `chat_go_back` "Go back", search box `chat_emoji_search` "Search emoji", clear `chat_emoji_clear_search`, grid height 320, current reaction highlighted); pick reacts + closes — `ConversationScreen.kt:485-488,534-546`, `ChatSheets.kt:326-353,465-507`
- [x] Emoji search: trimmed lowercase substring over name; hides category tabs while searching; title `chat_emoji_search_results` "Search results"; empty -> `chat_emoji_no_results_title` "No emoji found" + `chat_emoji_no_results_description` "Nothing matches “%1$s”. Try a shorter word." — `ChatSheets.kt:372-377,427-445`
- [ ] Reply: sets `replyToSeq`, closes sheet, focuses composer — `ConversationScreen.kt:489-492`
  ↳ unverified: menu tap not driven; the reply strip and focus were seen through `-HydraOpen chat.reply`.
- [ ] Copy text (`chat_copy_text` "Copy text", only if message.text non-empty): copies text to clipboard; snackbar `chat_copied` "Copied" only on Android < 13 (OS shows its own on 13+; iOS: decide, likely a toast/none) — `ConversationScreen.kt:493-500`
  ↳ iOS: decided: a "Copied" toast, since iOS shows nothing.
  ↳ unverified: menu tap and pasteboard not driven here.
- [ ] Report message (`chat_report_message` "Report message") only for friend's messages (also works after unfriend) -> `startReport(seq)` — `ChatSheets.kt:163-165`, `ConversationViewModel.kt:239-242`
  ↳ unverified: menu tap not driven; the report sheet was seen through `-HydraOpen chat.report`.

### Conversation: report sheet
- [x] Title `chat_report_message` "Report message", subtitle `chat_report_reason_label` "Why are you reporting this?" — `ChatSheets.kt:185-195`
- [x] Radio reasons in order: `chat_report_reason_harassment` "Harassment", `_scam` "Scam or phishing", `_sexual_content` "Sexual content", `_hate` "Hate speech", `_self_harm` "Self-harm", `_personal_information` "Personal information", `_other` "Other" (enum order of `ChatReportReason`) — `ChatSheets.kt:197-224,311-321`
- [x] Details field: label `chat_report_details` "Details (optional)", counter `chat_counter` "n / 500", placeholder `chat_report_details_placeholder` "Anything that helps moderators understand", 3-6 lines, hard-capped to 500 chars (also capped again in repo) — `ChatSheets.kt:232-268,308`, `NetworkChatRepository.kt:478,900`
- [x] Editing reason or details calls `clearReportError` (clears Failed but NOT RateLimited) — `ConversationViewModel.kt:266-269`
- [x] Error line (alert icon + red): RateLimited `chat_report_rate_limited` "You've reached the report limit. Try again in a little while." else `chat_report_failed` "Couldn't send the report. Try again." — `ChatSheets.kt:269-283`
- [x] Buttons: outline `chat_cancel` "Cancel" (disabled while sending), filled flag `chat_report_send` "Send report" (enabled only when reason picked && !sending && error != RateLimited) — `ChatSheets.kt:284-304`
  ↳ iOS: Cancel is the toolbar's close button and Send report the flag button (`confirmationAction`), as in the other report sheets.
- [x] ⚠︎ Sheet can't be dismissed (swipe/cancel) while a report is sending; swipe-dismiss disabled while sending; all fields disabled while sending — `ChatSheets.kt:183,206,247,294`, `ConversationViewModel.kt:244-247`
- [x] ⚠︎ `sendReport`: guards double-send; success closes sheet + snackbar `chat_report_sent` "Report sent. Thanks, moderators will review it."; failure keeps sheet open with error — `ConversationViewModel.kt:249-264`, `ConversationScreen.kt:182-184`

### Conversation: leaving-Hydra link sheet
- [x] Shown for links whose host isn't trusted; logo tile + badge (alert triangle; Muted when https, Warning when http) — `ChatSheets.kt:549-570`
- [x] Copy: `chat_leaving_title` "You're leaving Hydra", `chat_leaving_description` "This link opens in your web browser."; card: lock + `chat_leaving_secure_connection` "Secure connection" (SuccessText) or unlock + `chat_leaving_not_secure` "Not secure" (Warning), host (bold 15), full URL (max 3 lines) — `ChatSheets.kt:573-607`
- [x] Warning: https `chat_leaving_warning` "Links from friends can lead anywhere. Only continue if you trust this site."; http `chat_leaving_insecure_warning` "This site doesn't use a secure connection. Anything you enter there can be seen by others on your network." — `ChatSheets.kt:609-614`
- [x] ⚠︎ "Don't ask again" checkbox (`chat_leaving_trust_host` "Don't ask again for <b>%1$s</b>", host bold) shown ONLY for https; http links can't be trusted — `ChatSheets.kt:616-640`
- [ ] Buttons: outline `chat_go_back` "Go back"; primary with external-link icon: https `chat_open_link` "Open link", http `chat_open_anyway` "Open anyway"; open passes `secure && trust` -> `chat.trustLinkHost(host)` (persisted set `trustedLinkHosts`), closes, opens URL externally — `ChatSheets.kt:643-656`, `ConversationScreen.kt:548-559`, `ConversationViewModel.kt:327`
  ↳ unverified: Open link / trust host not tapped, Safari not opened.

### Official chat (Hydra account) — `AppRoute.officialChat`
- [x] Entry from Messages list row (`OfficialConversationRow`); `launchSingleTop` — `ConversationNavigation.kt:25`
- [x] VM: `officialChat.open()` on init and for Retry; `loadOlder`; `markRead` — `OfficialChat.kt:81-100`
- [x] Top bar: back (`chat_back`), 36 Hydra-logo avatar (#1C1C1C circle, white logo), name `chat_official_name` "Hydra" bold + check-circle badge (label `chat_official_account` "Official Hydra account", 14pt) as heading, subtitle `chat_official_subtitle` "Announcements from the Hydra team" — `OfficialChat.kt:226-265,288-322`
  ↳ iOS: in a glass title capsule, as the direct chat.
- [x] Same list as direct chat (reversed, grouping, day dividers, "New messages" line) but: no composer, no reactions/replies/long-press/retry, links open directly (no leaving sheet), images/spoiler reveal + fullscreen viewer (description uses name "Hydra") — `OfficialChat.kt:103-223`
- [x] ⚠︎ Divider seq = first message with `seq > lastReadSeq` (no `!fromMe` filter), computed once at first Loaded — `OfficialChat.kt:118-125`
- [x] ⚠︎ Mark read only when atBottom && screen resumed (`visible`) && Loaded — `OfficialChat.kt:112-131`
- [x] Paging same rule (index >= rowCount-6 && hasMoreBefore && !loadingOlder, a failed page only again when the list moves) — `OlderMessages.kt`
- [x] States: error+empty -> `LoadFailed` (retry = `open`); loading -> spinner; empty -> 56 avatar + `chat_no_messages` "No messages yet" + `chat_official_empty_description` "News and updates from Hydra will show up here." — `OfficialChat.kt:152-157,267-285`
- [x] Footer (below divider): `chat_official_read_only` "Only Hydra can send messages here." centered, bodySmall Secondary — `OfficialChat.kt:197-207`
  ↳ iOS: no divider above it: the list's soft scroll edge already separates it.

### Messages list rows (chat/MessagesList.kt, used by the Messages tab)
- [x] ConversationItem = conversation + friend presence from friends list (null if no longer friends) + typing flag; list is null until first emission so the empty state doesn't flash — `MessagesList.kt:61-79`
- [x] Official conversation row appears when official thread has a last message: shows last text first line, or plural images, or subtitle; time; unread badge — `MessagesList.kt:81-84`, `OfficialChat.kt:325-370`
- [x] Conversation paging via `chat.conversationPaging` / `loadMoreConversations()` (page size 50 `CONVERSATIONS_PAGE_SIZE`) — `MessagesList.kt:86-88`, `NetworkChatRepository.kt:723,743,896`
- [x] Older-loading row (48, spinner 20, a11y `messages_loading_older_cd` "Loading older conversations") and older-failed row (`messages_older_failed` "Couldn't load older conversations" + text button `chat_retry` "Retry") — `MessagesList.kt:91-127`
- [x] Row: avatar 48 (radius 6, presence), name (bold if unread else semibold), preview: typing -> green dots + "typing…"; last message: hidden -> `chat_message_removed`; text empty+images -> plural `chat_images`; else text; own prefixed `messages_you_prefix` "You: %1$s"; no last message -> plural `messages_new` "%d new message(s)" — `MessagesList.kt:130-188`
- [x] Right column: `listTime` (today = time; yesterday = `chat_yesterday`; within 7 days = short weekday; same year `MMM d`; else `MMM d, yyyy`; empty if millis<=0) + count badge capped at `CountBadgeMax` — `MessagesList.kt:190-222`
  ↳ iOS: day and date patterns are the device language's (`DeviceLocale`), like `Locale.getDefault()`; order follows that language, not Kotlin's fixed `MMM d, yyyy`.
- [x] A11y: `messages_unread_cd` "%1$s, %2$d unread" when unread else name — `MessagesList.kt:147`
- [x] Row tap -> `AppRoute.conversation(friendId:displayName:avatarURL:isCloudSubscriber:)` (Messages screen itself is covered by the other friends section; empty/error copy `messages_empty_title`, `messages_load_failed` etc. live there)

### Realtime / repository behaviours the chat UI depends on (core/data, for the Swift port of ChatRepository)
- [x] Thread = `chat.thread(friendId)` StateFlow of `ChatThread` (messages, load state, canSend, lastReadSeq, latestSeq, hasMoreBefore, loadingOlder) — `ConversationViewModel.kt:55`
- [x] Incoming message on open conversation while app foreground -> `markRead`; otherwise unread + `incoming` event (drives notification/sound hook outside chat/) — `NetworkChatRepository.kt:626-638`
- [x] Websocket events handled: message, reaction, hidden/restored (re-fetch one message), rejected (Blocked vs Failed), typing; gap in seq triggers catch-up fetch; on socket open `catchUpAll` — `NetworkChatRepository.kt:603,620-690`
- [x] Pending image send lookup timeout 20,000ms (`PENDING_LOOKUP_MILLIS`); error codes ATTACHMENTS_DAILY_LIMIT / ATTACHMENTS_UNAVAILABLE (turns `imagesEnabled` off) / ATTACHMENT_NOT_FOUND — `NetworkChatRepository.kt:365-374,897`
- [x] No analytics events and no sound/haptic calls anywhere in `chat/` (only the swipe-reply LongPress haptic and the system long-press haptic) — grep of chat dir
  ↳ iOS: no analytics either. Haptics: swipe-to-reply's, the context menu's, and the composer's refused-send error haptic (see the shake line).

### Possible gaps (no iOS equivalent planned)
- Keyboard/IME rich-content paste (GIFs, stickers from keyboard) via `contentReceiver` — `ConversationScreen.kt:930-942`: Android-only; iOS equivalent would be `PasteButton`/`onPasteCommand`, not mentioned in AGENTS.md or AppRoute.
  ↳ iOS: still not ported (see the paste line).
- Hardware/system Back handling for the emoji panel (`BackHandler`) — `ConversationScreen.kt:871`: no iOS analogue; panel must close via the keyboard toggle button or tapping the field.
  ↳ iOS: the keyboard button or tapping the field closes it.
- Android 13+ clipboard confirmation gating (snackbar `chat_copied` only on < 13) — `ConversationScreen.kt:497-499`: iOS needs a decision (copy toast vs none); not in AGENTS.md.
  ↳ iOS: decided: a "Copied" toast.
- Image blur fallback for Android < 12 (veil instead of blur) — `ChatImages.kt:271-274`: irrelevant on iOS 26.
- IME-height-tracked emoji panel (`KeyboardArea`, 600/1,000ms timeouts, saved keyboard height) — `ConversationScreen.kt:1019-1065`: Android inset mechanics; needs a custom iOS keyboard-height approach, no plan stated.
  ↳ iOS: done: keyboard frame from its notifications, Android's three states and 600/1,000 ms waits (`EmojiPanelState`).
- Android photo picker `PickMultipleVisualMedia(4)` + launch guard — `ConversationScreen.kt:186-190`: iOS needs `PhotosPicker`; not mentioned.
  ↳ iOS: done with `PhotosPicker`; the image button's spinner covers the launch guard.
- Messages tab list screen/ViewModel (`MessagesScreen`) is outside `chat/` (belongs to the other friends section); `AppRoute` has no dedicated messages route (it is a tab/segment inside `AppTab.friends`).
## profile (`feature/profile`)

Part A: ProfileScreen, ProfileViewModel, ProfileSortSheet, ProfileFriends*, ProfileNavigation. Sheets/dialogs owned by Part B (EditProfileSheet, ImageCrop, ProfileSheets incl. ProfileMenuSheet/GameActionsSheet, ProfileBadges, ProfileGallery incl. GalleryViewer) are only listed as launch points. No analytics calls exist anywhere in feature/profile (grep clean). Files: PS=ProfileScreen.kt, VM=ProfileViewModel.kt, SS=ProfileSortSheet.kt, FS=ProfileFriendsScreen.kt, FVM=ProfileFriendsViewModel.kt, NAV=navigation/ProfileNavigation.kt.

### Routes and entry (ProfileNavigation)
- [x] `AppRoute.profile(userId:displayName:avatarURL:isCloudSubscriber:souvenirId:)`; userId `"me"` or own id = own profile — `ProfileNavigation.kt:19`
- [x] `displayName` non-nil builds a `preview` UserSummary(userId, name, avatar, cloud) shown while loading — `ProfileViewModel.kt:192`
- [x] `souvenirId` (deep link) opens Gallery tab, Souvenirs filter, and auto-opens that souvenir in the viewer — `ProfileScreen.kt:416`, `ProfileScreen.kt:687`, `ProfileScreen.kt:706`
- [x] `AppRoute.profileFriends(userId:displayName:total:)` opens ProfileFriendsScreen — `ProfileNavigation.kt:31`, `ProfileNavigation.kt:64`
- [x] ⚠︎ Android has no separate blocked-profile state: a blocked/missing user is just NotFound (`isNotFound` from load error) — `ProfileViewModel.kt:218`

### ProfileScreen: states
- [x] Loading with preview: hero + identity laid out from preview (placeholder relation Unknown, no action row) with centered spinner below — `ProfileScreen.kt:1023`, `ProfileScreen.kt:452`
- [x] Loading without preview: full-screen centered spinner (Muted) — `ProfileScreen.kt:455`
- [x] NotFound: icon User, "User not found" (`profile_not_found`), "This profile doesn't exist or is no longer available." (`profile_not_found_message`) — `ProfileScreen.kt:459`
- [x] Error: icon Globe, "Couldn't load this profile" (`profile_error_title`), "Check your connection and try again." (`profile_error_message`), outline button "Retry" (`profile_retry`, sync icon, 40pt) calls retry — `ProfileScreen.kt:466`, `ProfileViewModel.kt:283`
- [x] ⚠︎ Signed out AND relation Self: placeholder SignInPrompt (icon User) "Sign in to see your profile" (`profile_sign_in_title`) / "Your games, playtime, reviews and souvenirs show up here." (`profile_sign_in_message`); no hero, no pull to refresh — `ProfileScreen.kt:483`
- [x] ⚠︎ Signed out viewing someone else: full profile, relation Unknown, hero action row empty (only overflow menu) — `ProfileScreen.kt:1239`
- [x] Private profile (`isPrivate`): hero + identity only, then divider + EmptyState Lock "This profile is private" (`profile_locked`) / "Only friends can see this profile's library and activity." (`profile_locked_message`); no stats/strips/tabs, no tab swipe, no sticky tab bar — `ProfileScreen.kt:918`, `ProfileScreen.kt:1543`, `ProfileScreen.kt:904`, `ProfileScreen.kt:580`
- [x] ⚠︎ Reviews list is filtered live: ids in `deletedReviews` removed, `reviewUpdates` replace matching reviews (votes/replies from thread show here) — `ProfileViewModel.kt:212`
- [x] Success wrapped in pull-to-refresh; indicator padded below top bar — `ProfileScreen.kt:491`
  ↳ iOS: `.refreshable`, wherever the profile was opened from; the pull never moves or closes the page, and the spinner stays until the profile answers. Seen with `-HydraOpen profile.refreshing`
- [x] Pull to refresh: ignored if already refreshing; quiet profile reload; if not private also reloads library (`keepShown`) and screenshots (only if screenshots feature enabled, `keepShown`); refreshing flag clears on first emission or error — `ProfileViewModel.kt:287`, `ProfileViewModel.kt:203`
- [x] Back button always present (Scrim style, 40pt) a11y "Back" (`profile_back`) — `ProfileScreen.kt:533`
  ↳ iOS: the system back button and edge swipe

### Top bar (collapsing)
- [x] Bar background fades in as hero scrolls (fill over HeroHeight 176pt); back/share scrim fades out inversely — `ProfileScreen.kt:518`
  ↳ iOS: a solid `Background` fades in behind the system bar with `HeroBarState.fill` (no soft scroll edge, so nothing blurs through above the pinned tabs); toolbar buttons are system glass, so there's no scrim to fade
- [x] Title (display name) fades in and rises 8pt as the in-list name scrolls under bar; maxLines 1 ellipsis — `ProfileScreen.kt:543`, `ProfileScreen.kt:181`
  ↳ iOS: `HydraFont.titleMedium` in the principal slot, as on the game page, rather than titleLarge
- [x] Banner fades out over `HeroHeight - 96` = 80pt of scroll — `ProfileScreen.kt:176`
- [x] Self: Share icon button in bar (a11y "Share profile" `profile_share`) — `ProfileScreen.kt:557`
  ↳ iOS: a `ShareLink`; hidden while signed out, where the page is only the sign-in prompt and there's no friend code to share
- [x] Other (loaded): "More options" (`profile_more`) icon appears in bar only once collapsed (title alpha > 0.5), fades with title — `ProfileScreen.kt:568`, `ProfileScreen.kt:521`
  ↳ iOS: a toolbar `Menu`, shown once the title is past half; it appears rather than fading with the title
- [x] ⚠︎ Sticky tab row hangs under the bar when list's own tab row has scrolled under it (offset + 24pt < bar height, or first visible index > tabsIndex); hidden for private profiles — `ProfileScreen.kt:424`, `ProfileScreen.kt:580`
  ↳ iOS: the list's own tab row is a pinned `LazyVStack` section header, so it sticks under the bar by itself; "stuck" is the content scrolled past the row's top
- [x] ⚠︎ tabsIndex = 3 + (recentGames non-empty) + (friends strip shown) — `ProfileScreen.kt:422`
  ↳ iOS: the row's position is measured in content coordinates instead of counted in items

### Hero, avatar, identity
- [x] Hero 176pt + avatar overlap 44pt; banner image with top 50% bg gradient, or no banner: avatar-colour tint gradient (alpha 0.28 to 0.08) over SurfaceLowest; bottom gradient melts into page — `ProfileScreen.kt:1060`
- [x] Avatar 88pt rounded 8, 4pt page-coloured border, inner 80pt radius 5 — `ProfileScreen.kt:1161`
- [x] Presence orb (18pt, ring page colour): hidden on Self and on Unknown; offline=false; InGame/Online=true — `ProfileScreen.kt:1138`
- [x] Tap avatar opens full-screen image viewer only if `avatarUrl != null` (a11y action "View profile picture" `profile_view_avatar`); viewer label "Profile picture of %1$s" (`profile_avatar_of`), close "Close" (`profile_close`) — `ProfileScreen.kt:1147`, `ProfileScreen.kt:732`
  ↳ iOS: the avatar is a button (hint "View profile picture") only when there is a picture
- [x] Identity: name titleLarge 1 line; Self + friendCode: tappable "Friend code" + mono code + copy icon, a11y "Copy friend code %1$s"; copies code to clipboard, snackbar "Friend code copied" — `ProfileScreen.kt:1288`, `ProfileScreen.kt:1555`, `ProfileScreen.kt:1584`
- [x] Non-self: current-game activity line (GameActivityLine) when `currentGame` set — `ProfileScreen.kt:1291`
- [x] Bio: shown if not blank, trimmed, bodySmall Secondary, max 3 lines ellipsis — `ProfileScreen.kt:1293`
- [x] Badge strip if badges non-empty; tap opens BadgesSheet (Part B) with `viewingBadge` selection reset on dismiss; only shown if badges non-empty — `ProfileScreen.kt:1302`, `ProfileScreen.kt:754`

### Hero action row by relation (friend status actions)
- [x] Self: outline "Edit profile" (`profile_edit`, pencil) opens EditProfileSheet (own profile only) — `ProfileScreen.kt:1193`, `ProfileScreen.kt:361`
- [x] Friends: teal "Friends" status chip (check icon, bg BrandTeal 14%, text #3FD3B5) + icon button "Send message" (`profile_send_message`) -> `AppRoute.conversation(friendId:displayName:avatarURL:isCloudSubscriber:)` — `ProfileScreen.kt:1201`, `ProfileScreen.kt:1256`
- [x] None: filled "Add friend" (`profile_add_friend`, user-plus) -> sendRequest — `ProfileScreen.kt:1211`
- [x] RequestSent: outline "Cancel request" (`profile_cancel_request`, clock) -> cancelRequest — `ProfileScreen.kt:1217`
- [x] RequestReceived: icon "Ignore request" (`profile_ignore_request`, X) -> refuseRequest, plus "Accept request" (`profile_accept_request`) -> acceptRequest — `ProfileScreen.kt:1225`
- [x] Unknown: no action button — `ProfileScreen.kt:1240`
- [x] Overflow icon (outline, "More options") on every non-Self relation, opens ProfileMenuSheet — `ProfileScreen.kt:1242`
- [x] ProfileMenuSheet (Part B file, launch rules here): Share, Copy friend code, Report (non-self), Undo friendship (only Friends, destructive), Block user (non-self and relation != Unknown, destructive) — `ProfileSheets.kt:64`
  ↳ iOS: a system `Menu` from the hero row and the bar (accepted deviation), same items and rules
- [x] Menu Share: system share sheet text/plain; Self "Add me on Hydra! My friend code is %1$s" (`profile_share_text`); other "%1$s on Hydra. Friend code: %2$s" (name, user id) (`profile_share_other_text`) — `ProfileScreen.kt:1607`
- [x] Menu Copy friend code: copies `user.id`, snackbar "Friend code copied" — `ProfileScreen.kt:599`
- [x] Menu Report: signed in -> ReportSheet(Profile); signed out -> sign-in snackbar "Sign in to report this profile" (`profile_sign_in_to_report`) — `ProfileScreen.kt:603`
- [x] Undo friendship confirm dialog: title "Undo friendship?" (`profile_undo_friendship_title`), text "This will undo your friendship with %1$s" (`profile_undo_friendship_text`), destructive confirm "Undo friendship" (`profile_undo_friendship`), cancel "Cancel" (`profile_cancel`) — `ProfileScreen.kt:629`
  ↳ iOS: `.confirmationDialog` (accepted deviation), same copy
- [x] Block confirm dialog: title "Block %1$s?" (`profile_block_title`), text "This will block %1$s" (`profile_block_text`), destructive confirm "Block user" (`profile_block_user`), cancel "Cancel" — `ProfileScreen.kt:629`
  ↳ iOS: `.confirmationDialog` (accepted deviation), same copy
- [x] Report submit closes sheet then calls reportUser(reason, description) — `ProfileScreen.kt:622`

### Friend actions (ViewModel)
- [x] ⚠︎ `friendAct`: single-flight (compare-and-set `friendActionRunning`); extra taps while running are dropped silently — `ProfileViewModel.kt:665`
- [x] ⚠︎ Offline check inside friendAct emits `Offline` ("You're offline. Try again once you're connected." `profile_offline`) and does nothing — `ProfileViewModel.kt:669`
- [x] Success event else `FriendActionFailed` "That didn't go through. Try again." (`profile_friend_action_failed`) — `ProfileViewModel.kt:673`
- [x] Send: `sendRequest(userId)` -> "Friend request sent" (`profile_friend_request_sent`) — `ProfileViewModel.kt:639`
- [x] Cancel: looks up the Sent request for this user in `friendsRepository.requests.first()`; missing => failure -> "Request cancelled" (`profile_request_cancelled`) — `ProfileViewModel.kt:643`, `ProfileViewModel.kt:680`
- [x] Accept: finds Received request; success -> "Friend request accepted" (`profile_request_accepted`); ⚠︎ if profile is private, quiet-refreshes so locked profile unlocks — `ProfileViewModel.kt:647`
- [x] Refuse: finds Received request -> "Friend request refused" (`profile_request_refused`) — `ProfileViewModel.kt:653`
- [x] Undo friendship -> "Friend removed" (`profile_friendship_removed`) — `ProfileViewModel.kt:657`
- [x] Block -> "User blocked successfully" (`profile_user_blocked`) — `ProfileViewModel.kt:661`
- [x] No local/optimistic relation change: relation updates come from the repository's profile flow — `ProfileViewModel.kt:203`

### Stats card
- [x] Hidden for private; padding 16/24 — `ProfileScreen.kt:922`
- [x] Cells in 2-per-row grid with dividers: Playtime "%,dh" (locale grouping) + "Top X%" if `playtimeTopPercent`; Achievements (`profile_stat_achievements`) only if non-nil; Earned points (`profile_stat_points`) if non-nil, compact format when >= 100,000, else "%,d", with "Top X%"; Karma (`profile_stat_karma`) if non-nil — `ProfileScreen.kt:1312`
- [x] "Top %1$s" (`profile_top_percentile`); percentile: >=1 or 0 -> integer "3%", under 1 -> one decimal "0.5%" (US locale) — `ProfileScreen.kt:1392`
- [x] ⚠︎ Lone cell in last row keeps half width (spacer) when more than one cell — `ProfileScreen.kt:1335`
- [x] Cloud hint row "Hydra Cloud subscribers show their achievements and earned points here." (`profile_stats_cloud_hint`) only when Self and not cloud subscriber — `ProfileScreen.kt:925`, `ProfileScreen.kt:1338`

### Recent activity and friends strips
- [x] "Recent activity" (`profile_recent_activity`) horizontal strip of 96pt covers when `recentGames` non-empty; badge: PlayingBadge if `isPlayingNow` else short PlaytimeBadge; title 1 line; tap -> `AppRoute.game(gameId:)` — `ProfileScreen.kt:929`, `ProfileScreen.kt:1449`
- [x] Friends strip shows when `friends` non-empty OR Self — `ProfileScreen.kt:1015`
- [x] Header "Friends" with count = `stats.friends` if > 0; "View all" action only when friends non-empty — `ProfileScreen.kt:1405`
- [x] View all: Self -> Friends tab (`onFriendsClick`, i.e. switch to the Friends tab root); other -> `AppRoute.profileFriends(userId:displayName:total: stats.friends)` — `ProfileScreen.kt:937`, `ProfileScreen.kt:340`
  ↳ iOS: `\.selectTab(.friends)`, which resets the Friends tab to its root; the profile stays on its own tab's stack (iOS convention)
- [x] Empty: text "You haven't added any friends yet" (`profile_no_friends_yet`); Self also gets "Add" tile — `ProfileScreen.kt:1419`
- [x] Self: leading dashed "Add" tile (`profile_add_friends`, user-plus) -> Friends tab — `ProfileScreen.kt:1437`, `ProfileScreen.kt:944`
  ↳ iOS: same `\.selectTab(.friends)`; VoiceOver reads "Add friend"
- [x] Friend tile 64pt avatar 56 + name 1 line; tap -> `AppRoute.profile(userId:displayName:avatarURL:isCloudSubscriber:)` — `ProfileScreen.kt:1520`

### Tabs
- [x] Tabs Library / Reviews (count if reviews > 0) / Gallery (count = souvenirs.total + screenshots.total if screenshots enabled, shown if > 0); fit-content tab row, 24pt top padding — `ProfileScreen.kt:1624`, `ProfileScreen.kt:1620`
  ↳ iOS: `HydraTabRow(fitContent: true)`, Android's `FittedTabRow`: text tabs with a 2pt underline on the selected one, count badges, a 48pt row scrolling sideways from 8pt in, 8pt apart, and a border-coloured divider. When the labels overflow (the largest text sizes) the row scrolls the selected tab into view, which Android's `FittedTabRow` doesn't. The other `HydraTabRow`s are the segmented control, or capsule tabs when they show counts
- [x] Default tab Library; Gallery when souvenirId given — `ProfileScreen.kt:416`
- [x] ⚠︎ Switching tab while tabs are stuck scrolls so list's tab row lands right under the bar (up to 3 attempts across frames) — `ProfileScreen.kt:431`, `ProfileScreen.kt:436`, `ProfileScreen.kt:186`
  ↳ iOS: `ScrollViewReader.scrollTo` a marker at the row's top, up to 3 tries a frame apart; runs once per switch, not again when a pushed screen comes back
- [x] ⚠︎ Tabs filler item keeps content tall enough that the tab row can reach the bar — `ProfileScreen.kt:1007`, `ProfileScreen.kt:885`
  ↳ iOS: worked out from the scroll content height and the row's content position, so it needs no offscreen measurement
- [x] Horizontal swipe on list switches tab: drag >= 72pt, direction RTL-aware, clamped at ends; disabled for private — `ProfileScreen.kt:990`, `ProfileScreen.kt:188`
  ↳ iOS: from the tab row down, the blank under a short tab included (the hero's strips scroll sideways themselves); a sideways strip inside a tab (the gallery's filters) scrolls rather than switching, as Android's inner rows consume the drag. iOS 26's full-width back swipe waits for it: towards a tab that exists it switches; on the first tab a right swipe has no previous tab, so it pops the screen (Android does nothing there, its back being an edge gesture). The left-edge back swipe always goes first, on every tab. A UIKit pan (`TabSwipe`, a `UIGestureRecognizerRepresentable`) so the two gestures can be ordered
- [x] Tab selection, sheets (`showSort`, `showBadges`, dialogs ids) saved across recreation — `ProfileScreen.kt:411`
  ↳ iOS: no rotation recreation on iOS: `@State` lives as long as the screen. After iOS ends the app the profile comes back with its tab's stack, but on its first tab with no sheet open (this `rememberSaveable` state isn't kept; `@RouteSaved` could hold it).

### Library tab
- [x] Sort header line: sort label, plus " · " + platform label when platform != All; trailing Sort/Filter action, active state when platform filtered (opens ProfileSortSheet) — `ProfileScreen.kt:1662`
- [x] Pinned section (pin icon, "Pinned" `profile_pinned`, count = pinned size) when pinned non-empty, cover grid — `ProfileScreen.kt:1677`
- [x] "Library" section title with a count badge = `state.total ?: stats.games` (if > 0) — `ProfileScreen.kt:1687`
- [x] Grid: 3 columns on phones; wider windows `((width - 32 + 10) / (MinCoverWidth + 10))` min 3; spacing 10pt — `ProfileScreen.kt:892`
- [x] ⚠︎ Cards: Steam/Epic import badges only on Self; achievement totals only when owner is cloud subscriber (else 0); `playingNow` for game == currentGame — `ProfileScreen.kt:1726`
- [x] Card tap: if other user, viewer cloud active, owner cloud subscriber and game has achievements -> `AppRoute.compareAchievements(gameId:userId:)`; else `AppRoute.game(gameId:)` — `ProfileScreen.kt:317`
- [x] Long press (Self only) opens GameActionsSheet (Part B): Pin/Unpin, Favorite/Unfavorite, Game details -> game — `ProfileScreen.kt:1732`, `ProfileScreen.kt:840`
- [x] Loading: one skeleton row of `columns` 2:3 placeholders — `ProfileScreen.kt:1696`, `ProfileScreen.kt:1766`
- [x] Failed: "Couldn't load more" (`profile_load_more_failed`) + "Try again" (`profile_try_again`) -> loadMoreLibrary — `ProfileScreen.kt:1697`, `ProfileScreen.kt:1784`
- [x] Empty: Gamepad icon "Hmmm… nothing here" (`profile_no_recent_title`), message Self "You haven't played any games recently. It's time to change that!" (`profile_library_empty_self`) else "No games to show here." (`profile_library_empty`) — `ProfileScreen.kt:1698`
- [x] Library state: first load triggered when a profile loads and owner changes (`changedUser`); reset page skip 0 — `ProfileViewModel.kt:276`
- [x] ⚠︎ Reset without keepShown clears games and total but KEEPS pinned row until first page answers (no flicker) — `ProfileViewModel.kt:426`
- [x] ⚠︎ Page 0 replaces pinned+games; later pages append deduped by game id; `total` keeps old if page has none — `ProfileViewModel.kt:436`
- [x] ⚠︎ Failure sets `failed` only if not keepShown or games empty (pull-to-refresh failure with existing games stays silent) — `ProfileViewModel.kt:434`
- [x] loadMore ignored while loading or at end; new load cancels previous job; each fetch cancels `libraryJob` — `ProfileViewModel.kt:420`
- [x] Sort change / platform change (no-op if same) resets and reloads — `ProfileViewModel.kt:406`, `ProfileViewModel.kt:412`
- [x] Near-end paging: when last visible index >= total items - 4 (`LOAD_MORE_THRESHOLD`) and cursors changed -> Library: loadMoreLibrary; Gallery: loadMoreGallery; Reviews: none — `ProfileScreen.kt:863`, `ProfileScreen.kt:191`
  ↳ iOS: a sentinel after the tab's rows asks when the lazy stack builds it, a little before it scrolls into view
- [x] ProfileLibrarySort: PlayedRecently "Played recently", Playtime "Playtime", Achievements "Achievements earned"; ProfileLibraryPlatform: All "All", Pc "PC", Classics "Classics" — `ProfileSortSheet.kt:102`, `ProfileSortSheet.kt:109`

### Sort and filter sheet (ProfileSortSheet)
- [x] Sheet title `core_ui_sort_and_filter`, section titles `core_ui_sort_by` — `ProfileSortSheet.kt:38`
- [x] Library tab: "Sort by" chips (Achievements option only if owner is cloud subscriber) and "Platform" chips (`profile_platform`) — `ProfileSortSheet.kt:48`
- [x] Gallery + Souvenirs filter: "Sort by" Most recent / Oldest first / Rarest first (`profile_sort_recent/oldest/rarest`); "Grouping" (`profile_grouping`) chips "No grouping" / "Group by game" (`profile_no_grouping`, `profile_group_by_game`), local state `groupByGame` — `ProfileSortSheet.kt:59`
- [x] Gallery All/Screenshots filter: "Sort by" Recent / Top (`profile_screenshots_recent/top`); "Game" section (`profile_game`) only if screenshot games non-empty: "All games" then "<title> (<count>)" (`profile_screenshots_game_count`), custom games titled "Custom games" (`profile_screenshots_custom_games`) — `ProfileSortSheet.kt:69`, `ProfileSortSheet.kt:96`
- [x] Chips apply immediately (no Apply button); sheet stays open; selected chip highlighted — `ProfileSortSheet.kt:89`
- [x] Sheet wraps its content, title pinned, options scrollable, 24pt horizontal padding — `ProfileSortSheet.kt:39`, `ProfileSortSheet.kt:43`

### Reviews tab
- [x] Empty: Star icon "No reviews yet" (`profile_no_reviews`) / "Reviews will show up here once they are written." (`profile_no_reviews_message`) — `ProfileScreen.kt:1801`
- [x] ReviewCard per review (`ReviewHeader.Game`): header tap -> `AppRoute.game(gameId:)`; card tap -> `AppRoute.reviewThread(gameId:reviewId:)`; vote / delete / report via shared ReviewActions — `ProfileScreen.kt:1812`
- [x] ⚠︎ Delete allowed when `isOwnProfile` OR review `isOwn` — `ProfileScreen.kt:310`
- [x] No paging; count badge = reviews size — `ProfileScreen.kt:1634`
- [x] VM: voteReview / deleteReview / reportReview delegate to CatalogueRepository using review.game.id — `ProfileViewModel.kt:564`

### Gallery tab (list/state logic here, rendering in ProfileGallery Part B)
- [x] Filter All / Souvenirs / Screenshots (`savedFilter`); if screenshots feature disabled forced to Souvenirs, filter chips hidden (`showFilters`) — `ProfileScreen.kt:687`, `ProfileScreen.kt:970`
- [x] ⚠︎ Selecting All resets souvenir sort to Recent, screenshot game to nil, screenshot sort to Recent — `ProfileScreen.kt:696`
- [x] Souvenir deep link: once souvenirs not loading, open if present; else page forward once per `nextSkip` (`linkedPageRequested`); stop if list exhausted/non-empty and not found (`linkedSouvenirOpened`) — `ProfileScreen.kt:706`
- [x] Item tap opens GalleryViewer at index (keyed by item key); viewer dismissed if item vanishes — `ProfileScreen.kt:765`, `ProfileScreen.kt:980`
- [x] Viewer actions: souvenir like (signed in else snackbar "Sign in to like this souvenir" `profile_sign_in_to_like`), screenshot like (same gating), screenshot comments button only if `features.comments` (closes viewer, opens screenshot), details -> screenshot, report (not self, signed in), visibility + delete (self only), game -> `AppRoute.game(gameId:)` — `ProfileScreen.kt:728`, `ProfileScreen.kt:772`
- [x] Screenshot open -> `AppRoute.screenshot(ownerId:screenshotId:browse:)` with browse = current screenshot list refs — `ProfileScreen.kt:355`
- [x] Souvenir visibility dialog (Self): title "Souvenir visibility" (`profile_souvenir_visibility`), radio rows for every ProfileVisibility, "Cancel" button; selecting closes then `setSouvenirVisibility`; auto-dismiss if souvenir gone — `ProfileScreen.kt:1827`, `ProfileScreen.kt:797`
  ↳ iOS: a short sheet with radio rows over the viewer (accepted deviation), same copy and rules; grows with Dynamic Type
- [x] Delete souvenir dialog: "Delete this souvenir?" / "The screenshot is removed from your profile. This can't be undone." (`profile_delete_souvenir_title/text`), destructive "Delete", "Cancel"; closes viewer if it was showing that souvenir — `ProfileScreen.kt:1860`, `ProfileScreen.kt:812`
- [x] Report souvenir: ReportSheet(Souvenir), only if souvenir still present — `ProfileScreen.kt:827`
- [x] Souvenir privacy notice banner (self + cloud + visibility != Public + not acknowledged for that visibility); dismiss "Dismiss privacy notice" persists acknowledgement per user id+visibility — `ProfileViewModel.kt:169`, `ProfileViewModel.kt:178`
- [x] Gallery empty copy / hidden copy / limit copy: see Part B (`profile_gallery_*`, `profile_souvenirs_*`, `profile_screenshots_*`, `profile_souvenir_limit_*`); state flags provided here: `hidden`, `limitReached`, `failed`, `loaded`

### Souvenirs state (VM)
- [x] Reset from profile each time user/privacy/souvenirs list changes (`distinctUntilChangedBy` id, isPrivate, souvenirs+hidden): list, total, nextSkip = size if < total, hidden, limitReached — `ProfileViewModel.kt:255`, `ProfileViewModel.kt:269`
- [x] ⚠︎ Private profile: souvenirs and screenshots never loaded; `screenshotOwner` nil — `ProfileViewModel.kt:267`
- [x] Sort change: shows empty+loading; on failure restores pre-sort fallback (kept across rapid changes via `sortFallback`) and snackbar "Couldn't load souvenirs. Try again." (`profile_souvenirs_load_failed`) — `ProfileViewModel.kt:450`
- [x] loadMore: skip = nextSkip, no-op while loading; append deduped by id; failure just clears loading — `ProfileViewModel.kt:471`
- [x] ⚠︎ Like: offline -> "Offline" snackbar; per-souvenir `ActionCooldown` (500 ms and while in flight); optimistic flip likedByMe and likes +/-1 (min 0); on API false -> rollback + "Could not update the souvenir like" (`profile_like_failed`) — `ProfileViewModel.kt:495`
- [x] ⚠︎ Visibility change: offline -> Offline snackbar; optimistic; success "Souvenir visibility updated"; failure rollback + "Couldn't change that souvenir. Try again." (`profile_souvenir_edit_failed`) — `ProfileViewModel.kt:517`
- [x] Delete: offline -> Offline; success removes item, `limitReached=false`, total-1, nextSkip-1 (min 0), "Souvenir deleted"; failure "Couldn't change that souvenir..." — `ProfileViewModel.kt:534`
- [x] Report souvenir: "Souvenir reported" (`profile_souvenir_reported`) or "Couldn't send the report. Try again." (`profile_report_failed`); offline -> Offline — `ProfileViewModel.kt:610`
- [x] Report user: "Profile reported" (`profile_reported`) or report-failed; uses real owner id (resolves "me") — `ProfileViewModel.kt:605`

### Screenshots state (VM)
- [x] Owner/feature change (distinct) cancels job, resets state, then if owner non-nil and feature enabled loads page 1 and (parallel) the owner's game filter list — `ProfileViewModel.kt:299`
- [x] loadScreenshots(reset): keepShown preserves existing; reset clears list/cursor/loaded; cursor paging; page replaces on reset (total only updated when no game filter), appends deduped by id otherwise — `ProfileViewModel.kt:337`
- [x] Failure sets `failed` (when keepShown and list non-empty it stays silent); retry = reset if never loaded else next page — `ProfileViewModel.kt:348`, `ProfileViewModel.kt:335`
- [x] Sort / game filter change (no-op if same) reload from scratch — `ProfileViewModel.kt:317`, `ProfileViewModel.kt:323`
- [x] loadMore no-op while loading or no cursor — `ProfileViewModel.kt:329`
- [x] ⚠︎ Like: only approved screenshots; per-id `ActionCooldown` (500 ms and while in flight); optimistic then reconcile with server `likedByMe`/`likes`; failure rollback to original + LikeFailed; also published to repository so other screens update — `ProfileViewModel.kt:368`, `ProfileViewModel.kt:385`
- [x] Repository change stream applied: updates/removals adjust total; `GameCleared` for this owner removes game from filter list and subtracts count — `ProfileViewModel.kt:313`, `ProfileViewModel.kt:390`

### Own-profile edits (VM; sheet UI in Part B)
- [x] EditProfileSheet shown only while `editingProfile` and own profile; onPrivacyClick closes sheet and opens Settings (`AppRoute.settingsSection(.privacy)` equivalent: Android `onSettingsClick`) — `ProfileScreen.kt:361`, `ProfileScreen.kt:374`
  ↳ iOS: the link calls `\.selectTab(.settings)`, which resets the Settings tab to its root and shows it
- [x] saveDisplayName / uploadProfileImage(avatar|banner) / removeBanner via single-flight `saveProfile` (offline -> Offline snackbar) — `ProfileViewModel.kt:550`, `ProfileViewModel.kt:575`
- [x] Result -> snackbar: Saved "Profile updated", Failed "Couldn't update your profile. Try again.", NeedsCloud "Banners need an active Hydra Cloud subscription", TooLarge "That image is too large", Unsupported "Use a PNG, JPEG, WebP or GIF image", Unreadable "Couldn't read that image. Try another one." — `ProfileViewModel.kt:585`
- [x] ⚠︎ On Saved, profile quiet-refreshes — `ProfileViewModel.kt:595`
- [x] Pick failure from picker: TooLarge vs everything else -> Unreadable — `ProfileViewModel.kt:571`
- [x] Pin/unpin (Self long-press): offline -> Offline; success "Game added to pinned"/"Game removed from pinned" then library reload (reset); failure "Couldn't save that change. Try again." — `ProfileViewModel.kt:618`
- [x] Favorite toggle: success "Added to favorites"/"Removed from favorites" (direction decided from `favoriteIds`); failure "Couldn't save that change..." — `ProfileViewModel.kt:628`
- [x] Snackbars shown through shared snackbar host, one message per event, events buffered — `ProfileScreen.kt:270`, `ProfileViewModel.kt:244`
  ↳ iOS: an observable event list the screen takes on change; nothing is lost while a pushed screen covers it

### ProfileFriendsScreen (`AppRoute.profileFriends`)
- [x] Top bar title "Friends" (`profile_friends`), subtitle "%1$s · %2$d" (owner name, total) — `ProfileFriendsScreen.kt:92`
- [x] Search field placeholder plural "Search %1$d friend"/"friends" by total (`profile_search_friends`) — `ProfileFriendsScreen.kt:110`
  ↳ iOS: `.searchable` in the navigation bar drawer (accepted deviation)
- [x] Client-side filter: trimmed query, case-insensitive contains on displayName; empty query shows all — `ProfileFriendsViewModel.kt:39`
- [x] ⚠︎ List scrolls to top when result set changes while already at top — `ProfileFriendsScreen.kt:86`
  ↳ iOS: a SwiftUI `List` resting at the top stays there when its rows change, so nothing extra is needed
- [x] Row (72pt): optional friend banner with left-to-right scrim, avatar 40, name SemiBold (white over banner), current game icon+title; tap -> `AppRoute.profile(...)` — `ProfileFriendsScreen.kt:155`
- [x] Add (user-plus, a11y "Add %1$s as a friend" `profile_add_friend_named`) shown only if signed in AND id not in unaddable set — `ProfileFriendsScreen.kt:89`, `ProfileFriendsScreen.kt:200`
- [x] ⚠︎ Unaddable = self id + my friends + my pending requests (both directions) + ids with send in flight/succeeded; null until lists refreshed (no add buttons until then); a failed send is removed from the set — `ProfileFriendsViewModel.kt:60`, `ProfileFriendsViewModel.kt:112`
  ↳ iOS: nil until me, friends and requests have each answered, like the Kotlin `combine`
- [x] Send: ignored if unaddable; snackbar "Friend request sent" or "That didn't go through. Try again." — `ProfileFriendsViewModel.kt:112`, `ProfileFriendsScreen.kt:77`
- [x] Loading: whole list fetched eagerly in 50-size pages in a loop (not on scroll), appended deduped by user id, total updated per page, spinner at bottom while loading — `ProfileFriendsViewModel.kt:92`, `ProfileFriendsViewModel.kt:124`, `ProfileFriendsScreen.kt:126`
- [x] Failure: outline "Retry" button; retry resumes from `friends.size`, ignored while a job is active — `ProfileFriendsViewModel.kt:89`, `ProfileFriendsScreen.kt:131`
- [x] Empty: Friends icon, title "No friends to show" (`profile_friends_empty`) or "No friends match your search" (`profile_friends_no_match`) when query not blank; empty message — `ProfileFriendsScreen.kt:142`

### Possible gaps (no iOS equivalent planned)
- Share profile via Android chooser (`Intent.ACTION_SEND`, `ProfileScreen.kt:1612`): iOS needs `ShareLink`/UIActivityViewController; not mentioned in AGENTS.md but standard, verify implemented.
- Clipboard copy of friend code (`ClipboardManager`, `ProfileScreen.kt:1594`): iOS pasteboard; toast host exists, verify copy is wired.
- `onSettingsClick` from EditProfileSheet privacy link (`ProfileScreen.kt:374`, `ProfileNavigation.kt:46`): AppRoute has `settingsSection(.privacy)`; sheet must dismiss then push it (no standalone case).
- Friends tab root switch from "View all"/"Add" on own profile (`onFriendsClick`, `ProfileScreen.kt:937`, `ProfileScreen.kt:944`): AppRoute has no case; needs tab selection (`AppTab.friends`), not a push.
- Shared-element avatar transition (`sharedAvatar`, `ProfileScreen.kt:1174`, `ProvideNavTransition` `ProfileNavigation.kt:49`): left out on purpose, see the shared avatar line in core/ui.
- Edge-to-edge navigation-bar insets / `tabSwipe` custom gesture (`ProfileScreen.kt:990`): resolved: the tab swipe and iOS's back swipes are ordered (see the tab swipe line above).
### Edit profile sheet (own profile only)
Invoked from ProfileScreen.kt:361-377 only when `editingProfile && relation == Self`; props: displayName, hasBanner (`backgroundUrl != null`), isCloudSubscriber, saving (`profileSaving`), avatarUrl, bannerUrl.
- [x] Bottom sheet titled "Edit profile" (`profile_edit`, 20sp titleLarge); small 20dp spinner at the trailing edge while `saving` — `EditProfileSheet.kt:151-157`
- [x] Field label "Display name" (`profile_display_name`); single-line, words-capitalised, Done IME, 48dp tall, 8dp corners, border `Border` (turns `ErrorText` when invalid) — `EditProfileSheet.kt:159-163,266-295`
- [x] ⚠︎ Name state seeded from current displayName, input hard-capped at 50 chars (`take(50)` on every change, so paste truncates) — `EditProfileSheet.kt:68,111,162`
  ↳ iOS: capped at 50 UTF-16 code units (Kotlin `length`), never splitting an emoji
- [x] Live counter "N/50" on the right under the field (raw length, not trimmed) — `EditProfileSheet.kt:165,258-264`
  ↳ iOS: counts UTF-16 code units, as Kotlin `length`
- [x] ⚠︎ Validity uses the trimmed text: 3...50 chars. Error shows only when field is non-empty and invalid: "Use 3 to 50 characters" (`profile_display_name_length`, red `ErrorText`); error also sets accessibility error state — `EditProfileSheet.kt:142-145,166-171,276-279`
  ↳ iOS: UTF-16 length, as Kotlin and the data layer
- [x] ⚠︎ When no error, the hint line reads "Who can see your profile is set in" + tappable bold "Settings" (`profile_privacy_hint`, `profile_privacy_hint_link`) — `EditProfileSheet.kt:172-173,297-308`
- [x] Tapping "Settings" closes the sheet then calls `onSettingsClick`; the app pops to the tab root and selects the Settings TAB (not a section push) — `ProfileScreen.kt:372-375`, `HydraApp.kt:346-348`
  ↳ iOS: `\.selectTab(.settings)` resets the Settings stack and selects it; a profile pushed on another tab stays there
- [x] "Save" (`profile_save_details`) full-width button; enabled only if name valid AND trimmed != current displayName AND not saving; sends the TRIMMED name — `EditProfileSheet.kt:176-181,144`
- [x] Save -> `saveDisplayName` -> `updateProfileDetails(displayName, bio = null)`; sheet stays open (no auto-dismiss) — `ProfileViewModel.kt:553`, `ProfileScreen.kt:366`
- [x] Row "Change profile picture" (`profile_change_avatar`, user icon); trailing = spinner while its picker is pending, else 36dp current-avatar thumb (4dp corners, 1dp border) if `avatarUrl != null` — `EditProfileSheet.kt:183-202,315-323`
  ↳ iOS: the generated avatar shows when there is no picture, as Android passes `avatarImageUrl`
- [x] Row "Change banner" (`profile_change_banner`, image icon); trailing = spinner while picker pending, else for NON-subscribers the text "Hydra Cloud" (`profile_banner_cloud_only`, secondary), else 64x36 banner thumb if `bannerUrl != null` — `EditProfileSheet.kt:203-225`
- [x] ⚠︎ Banner row is tappable for non-subscribers too (no client gate); the server answers `NeedsCloud` -> toast "Banners need an active Hydra Cloud subscription" (`profile_banner_needs_cloud`) — `ProfileViewModel.kt:589`, `ProfileScreen.kt:296`
- [x] "Remove banner" (`profile_remove_banner`, trash icon, destructive) shown only if `hasBanner`; calls `removeBanner` immediately, no confirmation — `EditProfileSheet.kt:226-233`, `ProfileViewModel.kt:562`
- [x] ⚠︎ All three image/remove rows ignore taps while `saving` — `EditProfileSheet.kt:187,207,230`
- [x] ⚠︎ Launch guard: only one picker launch at a time (`launches.launch(key)`), pending key drives the spinner; released when the picker returns (even cancelled), when the app returns from background, or after a 2000 ms timeout if the app never left — `EditProfileSheet.kt:116-119,188-191`, `LaunchGuard.kt:21-33,79`
  ↳ iOS: one picker at a time (`picking`), spinning until the pick is read or the picker is cancelled; the background/2 s releases are Android-only
- [x] Picker is image-only (system photo picker). `target` (Avatar/Banner) is remembered across rotation — `EditProfileSheet.kt:112,190`
  ↳ iOS: `.photosPicker(matching: .images, preferredItemEncoding: .current)`
- [x] ⚠︎ Picked image pipeline: mime read from resolver; read at most `limit` bytes where limit = 10 MiB avatar / 20 MiB banner for GIF, or 40 MiB (`CROP_SOURCE_BYTES`) for anything else — `EditProfileSheet.kt:69,123-132`
  ↳ iOS: mime from the item's first content type; reading stops if the sheet closes
- [x] ⚠︎ Failure mapping: null stream or null mime -> `Unreadable`; read longer than limit -> `TooLarge`; GIF -> uploaded as-is, NO crop; otherwise decode for crop, decode failure -> `Unreadable` — `EditProfileSheet.kt:133-139`
- [x] ⚠︎ `readAtMost` reads until size > limit (so over-limit is detectable with limit+1 bytes) — `EditProfileSheet.kt:76-85`
  ↳ iOS: `loadTransferable(Data)` reads the whole file, then the same `> limit` check gives `TooLarge`
- [x] After crop, the cropped bytes are re-checked against the byte limit (10 MiB avatar / 20 MiB banner): over -> `TooLarge`, else `onPickImage(target, bytes, mime)` — `EditProfileSheet.kt:241-248`
- [x] Crop Apply failure -> `Unreadable`; dismiss just clears the pending crop — `EditProfileSheet.kt:249-253`
- [x] `onPickFailed` -> toast: TooLarge "That image is too large" (`profile_image_too_large`), anything else "Couldn't read that image. Try another one." (`profile_image_unreadable`) — `ProfileViewModel.kt:571-573`, `ProfileScreen.kt:297,299`
- [x] Upload result toasts: Saved "Profile updated" (`profile_saved`), Failed "Couldn't update your profile. Try again." (`profile_save_failed`), NeedsCloud (above), TooLarge, Unsupported "Use a PNG, JPEG, WebP or GIF image" (`profile_image_unsupported`), Unreadable — `ProfileViewModel.kt:585-593`, `ProfileScreen.kt:294-299`
- [x] ⚠︎ Save guard: ignored if a save is already in flight (checked twice, before and inside `act`); `saving` reset in `finally`; on `Saved` the profile refreshes quietly (`refreshQuietly`) — `ProfileViewModel.kt:575-596`
- [x] Applies to: display name save, avatar upload (`uploadProfileImage`), banner upload (`uploadBanner`), remove banner — `ProfileViewModel.kt:553-561`
- [x] No analytics events in this sheet or in ImageCrop (none fired in any of the five files)

### Image crop dialog (avatar / banner)
- [x] Full-screen dialog (not a sheet), background `Background`, respects status/nav bars and draws under display cutout — `ImageCrop.kt:147-155`
  ↳ iOS: `.fullScreenCover`
- [x] Title "Adjust profile picture" (`profile_crop_avatar`) or "Adjust banner" (`profile_crop_banner`), then hint "Drag the image to reposition it, then pinch to resize it." (`profile_crop_hint`) — `ImageCrop.kt:156-167`, `EditProfileSheet.kt:240`
- [x] Output specs: avatar 512x512 (aspect 1:1), banner 1600x400 (aspect 4:1) — `ImageCrop.kt:67-73`
- [x] Frame = largest rect of the spec aspect that fits the stage with a 24dp margin on all sides, centred; 8dp rounded; area outside dimmed black 60%; 1dp white 80% outline — `ImageCrop.kt:207-213,243-245`
- [x] ⚠︎ Initial scale = "cover" (`max(frameW/imgW, frameH/imgH)`), image centred — `ImageCrop.kt:214-218`
- [x] ⚠︎ Gestures: one-finger pan + two-finger pinch zoom about the pinch centroid; scale clamped to [minScale, minScale*5]; offset clamped so the image always covers the frame (no empty edges) — `ImageCrop.kt:79,219-234`
  ↳ iOS: a `UIGestureRecognizerRepresentable` steps centroid pan and spread zoom over every finger, like `detectTransformGestures`; plus a VoiceOver zoom action
- [x] No rotate (rotation component of the gesture is ignored) — `ImageCrop.kt:228`
- [x] Buttons: "Cancel" (outline, `profile_crop_cancel`) dismisses; "Apply" (primary, `profile_crop_apply`) — `ImageCrop.kt:173-198`
- [x] ⚠︎ Apply disabled until a crop area exists and while applying; applying is never reset (dialog closes on success/failure) — `ImageCrop.kt:182-195`
- [x] ⚠︎ Crop: source rect is the visible frame in bitmap pixels, rounded and clamped inside the bitmap, then scaled to the spec size with filtering — `ImageCrop.kt:122-128,223`
- [x] ⚠︎ Output format: PNG (`image/png`) if the scaled bitmap has alpha, else JPEG quality 90 (`image/jpeg`) — `ImageCrop.kt:80,129-132`
  ↳ iOS: rendered in sRGB at 8 bits a channel (`preferredRange = .standard`)
- [x] ⚠︎ Decode for crop: downsampled so the longest side <= 2048 px (power-of-two sample size); EXIF orientation honoured (all 8 orientations); decode runs off the main thread; failure -> null -> `Unreadable` — `ImageCrop.kt:78,82-120`
  ↳ iOS: ImageIO's thumbnail decode fits the long side to exactly 2048 (not a power-of-two step) with the EXIF transform applied; output sizes are the spec's either way
- [x] Back/outside dismiss closes the dialog without uploading — `ImageCrop.kt:147`
  ↳ iOS: a full-screen cover has no back or outside tap; Cancel does it

### Profile menu sheet (overflow, any profile)
Invoked ProfileScreen.kt:592-617 with `showMenu && profile != null`.
- [ ] Header: 48dp avatar (presence dot shown unless self), display name (1 line), then current game line if playing, else "Friends" (`profile_friends`) when relation is Friends — `ProfileSheets.kt:79-95`
  ↳ iOS: the overflow is a system `Menu` (accepted deviation), which has no room for a header row: the avatar, name and current-game line aren't shown
- [x] "Share profile" (`profile_share`): closes sheet, then `share(profile)` — `ProfileSheets.kt:98`, `ProfileScreen.kt:596-599`
  ↳ iOS: a `ShareLink` in the menu
- [x] "Copy friend code" (`profile_copy_friend_code_action`) with the friend code (user id) in mono semibold at the trailing edge: closes sheet, `copyFriendCode(id)` — `ProfileSheets.kt:99-112`, `ProfileScreen.kt:600-603`
- [x] Share text strings exist: self "Add me on Hydra! My friend code is %1$s" (`profile_share_text`), others "%1$s on Hydra. Friend code: %2$s" (`profile_share_other_text`); a11y "Copy friend code %1$s" (`profile_copy_friend_code`) — strings.xml
- [x] ⚠︎ If NOT self: divider, then "Report profile" (`profile_report`, flag icon) — `ProfileSheets.kt:113-115`
- [x] ⚠︎ "Undo friendship" (`profile_undo_friendship`, destructive) only when relation == Friends -> opens confirm dialog `ProfileDialog.UndoFriendship` — `ProfileSheets.kt:116-123`, `ProfileScreen.kt:608-611`
- [x] ⚠︎ "Block user" (`profile_block_user`, destructive) only when relation != Unknown (i.e. hidden for non-friends fetched remotely) -> `ProfileDialog.Block` — `ProfileSheets.kt:124-131`, `ProfileScreen.kt:612-615`
- [x] ⚠︎ Report tapped while signed out: sheet closes and shows the sign-in snackbar (`signInToReport`) instead of the report form — `ProfileScreen.kt:604-607`

### Report sheet (profile or souvenir)
Profile: ProfileScreen.kt:619-627. Souvenir: ProfileScreen.kt:827-838.
- [x] Title: profile "Report this profile" (`profile_report_title`) / souvenir "Report souvenir" (`profile_report_souvenir_title`) — `ProfileSheets.kt:162`
- [x] Subtitle: "Why are you reporting this profile?" (`profile_report_reason_label`) / "Why are you reporting this souvenir?" (`profile_report_souvenir_reason_label`) — `ProfileSheets.kt:165-166`
- [x] ⚠︎ Radio list of the 5 reasons in enum order, default selected = Hate speech: "Hate speech", "Sexual content", "Violence", "Spam", "Other" (`profile_report_reason_*`); rows min 48dp, whole row selectable — `ProfileSheets.kt:150,172-186,210-217`, `User.kt:157`
- [x] Multi-line description field (min 3, max 6 lines, sentence caps), placeholder "Additional information" (profile, required) or "Additional information (optional)" (souvenir) — `ProfileSheets.kt:189-192,231-232`
- [x] ⚠︎ Description hard-capped at 255 chars (`take(255)`); counter "N/255" (`profile_report_counter`) right-aligned — `ProfileSheets.kt:57,190,194`
- [x] ⚠︎ "Report" button (`profile_report_send`, flag icon) enabled when `!descriptionRequired || description.isNotBlank()`: profile needs non-blank text, souvenir does not — `ProfileSheets.kt:152-153,200-205`
- [x] ⚠︎ Description is submitted untrimmed as typed; reason + description state survive rotation (`rememberSaveable`) — `ProfileSheets.kt:150-151,201`
- [x] Submit closes the sheet first, then `onReportUser` / `onReportSouvenir`; result toasts "Profile reported" (`profile_reported`), "Souvenir reported" (`profile_souvenir_reported`), failure "Couldn't send the report. Try again." (`profile_report_failed`) — `ProfileScreen.kt:622-625`, `ProfileViewModel.kt:605-610`
- [x] Souvenir report sheet only shows if the souvenir is still in the loaded list — `ProfileScreen.kt:827-829`

### Game actions sheet (long-press a library game on OWN profile)
Invoked ProfileScreen.kt:840-863; opened via `onGameLongClick` (ProfileScreen.kt:964).
- [x] Header: 48dp cover (4dp corners), title (max 2 lines), long-form playtime (`libraryPlaytime(minutes, short=false)`) — `ProfileSheets.kt:266-275`
- [x] "Pin to profile" / "Unpin from profile" (`profile_pin` / `profile_unpin`) by `game.isPinned` — `ProfileSheets.kt:278-282`
- [x] "Add to favorites" / "Remove from favorites" (`profile_favorite` / `profile_unfavorite`), heart outline/filled by `isFavorite` (id in `favoriteIds`); toasts "Added to favorites" / "Removed from favorites" (`profile_favorite_added/removed`) — `ProfileSheets.kt:283-287`
- [x] "Game details" (`profile_game_details`) -> `AppRoute.game(gameId:)` — `ProfileSheets.kt:288`, `ProfileScreen.kt:855-858`
- [x] Every action closes the sheet first; sheet only shown if the game is found in pinned+games list — `ProfileScreen.kt:840-863`

### Badges (strip + sheet)
- [x] Strip under the name shown only if `badges` non-empty: up to 6 badge images at 32dp, 6dp spacing, then "+N" (labelLarge) if more than 6, then a chevron; the whole row (44dp tall, 8dp-rounded ripple, nudged -6dp left) is one button -> opens sheet — `ProfileBadges.kt:87,100-137`, `ProfileScreen.kt:1302`
- [x] A11y label for the strip: "Badges, N. View all" (`profile_badges_view_all`), role button — `ProfileBadges.kt:101,106-110`
- [x] Sheet opens only if the profile has badges; dismiss clears the selected badge too — `ProfileScreen.kt:754-765`
- [x] List view: heading "Badges" (20sp) + count pill (`CountBadge`, Indicator bg) ; divider; scrolling list keyed by badge name — `ProfileBadges.kt:216-225`
- [x] Row: 48dp tile (Background fill, 1dp Divider border, 8dp corners) holding 36dp art; title (1 line, titleSmall); on the right "Unlocked MMM yyyy" (`profile_badge_unlocked_month`, secondary) only if `unlockedAt > 0`; description (bodySmall secondary) only if not blank; chevron — `ProfileBadges.kt:238-278`
- [x] ⚠︎ Row date uses the locale's best pattern for "MMMyyyy" (month-year) in the system time zone — `ProfileBadges.kt:207-209,228,364`
- [ ] ⚠︎ Tap a row -> detail replaces the list inside the SAME sheet (not a push): shared-axis X slide (enter from the end / back from the start, mirrored in RTL), fade in 250ms after 100ms delay, fade out 100ms, 350 ms emphasized easing `(0.2,0,0,1)`, sheet height animates with it, badge art flies between row and detail (shared element) — `ProfileBadges.kt:92-93,140-196`
  ↳ iOS: the sheet holds a `NavigationStack`: the detail is pushed inside the same sheet with the normal push (accepted deviation), not Compose's shared-axis slide, and without the art flying: the zoom transition hid the whole sheet while it ran, and its back swipe dragged the sheet away. The sheet fits the page that's open, as on Android: it shrinks while a badge slides in, and grows back once the list has arrived, because growing during the way back cuts the list off
- [x] ⚠︎ List scroll position is retained when returning from a detail — `ProfileBadges.kt:149-150`
- [x] ⚠︎ System back (gesture/button) while a detail is shown returns to the list instead of closing the sheet — `ProfileBadges.kt:151`
  ↳ iOS: the sheet's back button ("All badges") and edge swipe
- [ ] Detail: back arrow (a11y "All badges", `profile_badges_back`) top-left; 176dp soft white radial glow (`#F0F1F7` at ~10% alpha) with 128dp art; centred title (titleLarge); centred description (bodyMedium, Body colour) if not blank; "Unlocked on <long date>" (`profile_badge_unlocked_on`, locale LONG date) in a bordered 6dp-corner chip, only if `unlockedAt > 0` — `ProfileBadges.kt:282-345`
  ↳ iOS: the detail scrolls only when it's taller than the sheet, as with large text; otherwise it stays put
  ↳ iOS: all of it except the 176 pt radial glow, left out on purpose as decoration
- [x] ⚠︎ Badge art loaded at ORIGINAL size, aspect-fit, no placeholder tile (transparent self-framed art) — `ProfileBadges.kt:351-362`
- [x] Selected badge is tracked by NAME in ProfileScreen state (`viewingBadge`); if the name no longer exists, falls back to list — `ProfileBadges.kt:149`, `ProfileScreen.kt:758`
  ↳ iOS: the sheet's navigation path holds the name; a name that no longer exists shows nothing to push

### Gallery tab (souvenirs + screenshots grid)
Hosted by `galleryTab` (ProfileScreen.kt:968-981); viewer/delete/report of items is ProfileScreen's (GalleryViewer, ProfileScreen.kt:766+).
- [x] Filter chips row (horizontally scrollable): "All" (`profile_gallery_all`), "Souvenirs" (`profile_tab_souvenirs`) with count chip = `souvenirs.total` when > 0, "Screenshots" (`profile_tab_screenshots`) with count = `screenshots.total` when > 0 — `ProfileGallery.kt:141-157`
- [x] ⚠︎ Chips shown only when `showFilters` = `screenshotFeatures.enabled` (feature flag); when off, only souvenirs are shown and no chip row — `ProfileGallery.kt:118,127,133`, `ProfileScreen.kt:970`
- [x] Sort/filter action button at the end of the row only when `canSort` = filter != All AND not hidden; shows active state only for Screenshots with a game filter set; opens the sort sheet (`showSort`) — `ProfileGallery.kt:126,162-164`, `ProfileScreen.kt:976`
- [x] Filter row min height 60dp, top padding 12dp; 12dp spacer above grid — `ProfileGallery.kt:130,180`
- [x] Grid: 3 columns, 3dp gap, square tiles, built as chunked rows (last row padded with spacers) — `ProfileGallery.kt:63-64,309-322`
- [x] Souvenir tile: thumbnail = `souvenir.screenshotUrl`; trophy badge top-left (22dp pill, `OverlayPill`, 1dp `BorderStrong`, 12dp icon); platinum -> 2dp `PlatinumBorder` frame + `Platinum` icon tint; else rare -> `RareBorder`/`Rare`; else plain `Muted` icon — `ProfileGallery.kt:344-362`
- [x] Screenshot tile: thumbnail = `thumbnailUrl ?: imageUrl`; visibility badge top-right (`ScreenshotVisibilityBadge`) — `ProfileGallery.kt:363`, `GalleryItem.kt:111-114`
- [x] ⚠︎ Spoiler cover: screenshot `isSpoiler` -> image covered/blurred (radius 12, dim 0.45) — `ProfileGallery.kt:326-342`
- [x] Tile a11y label = souvenir achievement name, or screenshot game title; role Button; tap -> opens viewer for that index (`viewingKey = item.key`) — `ProfileGallery.kt:330-335`, `ProfileScreen.kt:979`
- [x] Item keys: `souvenir-<id>`, `screenshot-<id>`; tile row keys `gallery-<firstKey>` — `GalleryItem.kt:101,106`, `ProfileGallery.kt:311`
- [x] ⚠︎ "Souvenirs" filter + `groupByGame` true: items grouped (stable by first appearance) by game id with a header per group: 20dp game icon (`gameIconUrl` or cover), game title (1 line, heading), count badge at the end; indices into the flat list preserved for the viewer — `ProfileGallery.kt:91,181,278-307`
- [x] Grouping applies only on the Souvenirs filter (All/Screenshots never grouped); `grouped` header row keys `gallery-group-<gameId>` — `ProfileGallery.kt:181`
- [x] ⚠︎ "All" merges souvenirs + screenshots sorted by `capturedAt` descending, ties by key ascending — `ProfileGallery.kt:78-80`
- [x] ⚠︎ "All" merge cutoff (keeps the timeline consistent while sources page independently): for each source that still has more pages (or is still loading and empty -> `Long.MAX_VALUE`), take its oldest loaded `capturedAt`; cutoff = the MAX of those; drop items older than the cutoff. No source with more -> nothing dropped — `ProfileGallery.kt:68-81`
- [x] ⚠︎ "All" only includes souvenirs when souvenir sort == Recent (other sorts excluded from All); "more souvenirs" = sort Recent AND (`nextSkip != null` OR loading with empty list); "more screenshots" = `nextCursor != null` OR loading with empty list — `ProfileGallery.kt:94-100`
- [x] ⚠︎ "Screenshots" filter lists `screenshots.screenshots` directly (respects game filter/sort held in state) — `ProfileGallery.kt:93`
- [x] ⚠︎ `showsScreenshots` = filter != Souvenirs AND `showFilters`: with the flag off, All shows souvenirs only — `ProfileGallery.kt:117-118`
- [x] Footer item (one slot): spinner (24dp) when loading (souvenirs for All/Souvenirs, screenshots for All/Screenshots); else screenshot load failure state; else empty state — `ProfileGallery.kt:182-205`
- [x] Load-failed state (screenshots): wifi-off icon, "Could not load screenshots" (`profile_screenshots_failed`), "Check your connection and try again." (`profile_error_message`), outline "Retry" button (`profile_retry`, sync icon, 40dp) -> `retryScreenshots` — `ProfileGallery.kt:189-202`
- [x] ⚠︎ Souvenir load failure is a toast, not an inline state: "Couldn't load souvenirs. Try again." (`profile_souvenirs_load_failed`) — strings.xml
- [x] ⚠︎ Empty only when `items.isEmpty() && !more` (nothing left to page) — `ProfileGallery.kt:203`
- [x] Paging: library/souvenir/screenshot pages load as the list nears its end (`loadMoreGallery` driven from ProfileScreen) — `ProfileScreen.kt:692,865`
- [x] Empty copy, Souvenirs filter (hidden entirely when souvenir sort != Recent): self "You don't have any souvenirs yet" / "Play games and unlock achievements..." (`profile_no_souvenirs`, `_message`); other user whose relation is Unknown (remote/non-friend) "No souvenirs to show" / "Souvenirs are only visible to friends or when shared publicly." (`profile_no_public_souvenirs`, `_message`); else "This user doesn't have any souvenirs yet" / "Their souvenirs will appear here after they unlock achievements." (`profile_no_user_souvenirs`, `_message`); icon trophy — `ProfileGallery.kt:236-253`
- [x] Empty copy, Screenshots filter (only after `screenshots.loaded`): with a game filter "No screenshots for this game" / "Pick another game or show all games." (`profile_screenshots_none_for_game`, `_message`); else "No screenshots yet" (`profile_screenshots_empty`) with self "Take screenshots while playing in Hydra on your PC. You can review each one before it's published." (`_empty_self`) / other "This user hasn't shared any screenshots yet." (`_empty_other`); icon image — `ProfileGallery.kt:254-265`
- [x] Empty copy, All (only after `screenshots.loaded`): "Nothing in the gallery yet" (`profile_gallery_empty`) + self "Your souvenirs and screenshots will show up here." / other "Their souvenirs and screenshots will show up here." (`_self` / `_other`); icon image — `ProfileGallery.kt:266-273`
- [x] ⚠︎ Hidden state (not self): souvenirs hidden for friends-only -> title "Only friends can see these souvenirs" (`profile_souvenirs_friends_only`), else "These souvenirs are private" (`profile_souvenirs_private`), message "The owner chose who can see their souvenirs." (`profile_souvenirs_hidden_message`); screenshots: "Only friends can see these screenshots" / "These screenshots are private", message "The owner chose who can see their screenshots." (`profile_screenshots_*`); lock icon; replaces grid and footer entirely (early return) — `ProfileGallery.kt:120-125,168-179,229-233`
- [x] ⚠︎ Which hidden state shows per filter: Souvenirs -> souvenir hidden; Screenshots -> screenshot hidden; All -> souvenir hidden, only if screenshots aren't shown or are also hidden (otherwise grid shows the screenshots alone). Message key follows the filter (Screenshots -> screenshots message, else souvenirs message). Souvenir hidden never applies to self — `ProfileGallery.kt:120-125,173-175`
- [x] ⚠︎ When hidden the sort button and chips follow `showFilters`/`canSort` (canSort false when hidden); chips remain tappable — `ProfileGallery.kt:126-127`
- [x] Self-only souvenir notices (when the filter shows souvenirs): "Souvenir limit reached" / "You have 1,000 souvenirs. Delete one to save new achievement moments." (alert icon, no dismiss) when `limitReached`; privacy notice when `visibilityNotice` set — friends icon "Friends only" / "Only you and your friends can see your souvenirs." or lock icon "Private" / "Only you can see your souvenirs." (`profile_souvenirs_visibility_*`); notice has a close X (a11y "Dismiss privacy notice", `profile_souvenirs_notice_dismiss`) -> `onDismissSouvenirNotice` — `ProfileGallery.kt:119,208-227,367-397`
- [x] Notice card: 8dp corners, `SurfaceLow` fill, 1dp `Border`, 18dp icon, titleSmall + secondary bodySmall; dismiss button 40dp, offset up 10dp — `ProfileGallery.kt:368-395`
- [x] Notices appear above the filter row — `ProfileGallery.kt:119-127`
- [x] Souvenir sort option strings: screenshots sort "Recent" / "Top" (`profile_screenshots_recent/top`), game filter "All games" / "Custom games" / "%1$s (%2$d)" — used by sort sheet, owned by ProfileSortSheet.kt

### Possible gaps (no iOS equivalent planned)
- Android photo picker `PickVisualMedia` (`EditProfileSheet.kt:117`) and the launch guard that guards double-launches/foreground return (`LaunchGuard.kt:21-79`): iOS needs `PhotosPicker`/PHPicker; the guard is Android-process-death specific, a simple "picker presented" flag is enough (no 2 s timeout needed). No AppRoute needed.
- Settings link in the edit sheet pops to the tab root and switches to the Settings TAB (`HydraApp.kt:346-348`); AppRoute only has `settingsSection(SettingsSection)` and no "select tab" route, so iOS needs an environment action (e.g. select `AppTab.settings`) from ProfileScreen — confirm the app target exposes one.
- Display-cutout dialog helper (`ImageCrop.kt:148`) and `BackHandler` inside BadgesSheet (`ProfileBadges.kt:151`): Android-only; iOS equivalents are full-screen cover + sheet navigation swipe-back, nothing to port beyond making the detail pop to the list on back.
- Android `ImageDecoder` / EXIF rotation and Bitmap-based PNG/JPEG encode (`ImageCrop.kt:82-133`): iOS must reproduce the 2048 px downsample, orientation fix, alpha->PNG else JPEG q0.9 behaviour with ImageIO/UIGraphics, no AppRoute concern.
## library (`feature/library`)
Analytics: none fired anywhere in feature/library or feature/home (grep for analytics/track found nothing).

### Library tab (root; `LibraryTab`, hosted by tab shell, not a route)
- [x] Top bar title "Library" (`library_title`); subtitle "<N games> · <sort label>" via plural `library_game_count` ("%d game"/"%d games") + `library_count_and_sort` ("%1$s · %2$s"); subtitle only when signed in and loaded — `LibraryScreen.kt:421`
  ↳ iOS: the large `.navigationTitle` + `.navigationSubtitle` under the actions row. In the row itself, the two-line title leaves the system bar too little room and it drops the avatar. While search is open, the subtitle is a line under the field; the title is hidden, see Possible gaps.
- [x] Signed out: no actions, centered SignInPrompt (Library icon) "Sign in to see your library" / "Your games, favorites and collections from Hydra show up here." (`library_sign_in_title`, `library_sign_in_message`) — `LibraryScreen.kt:452`
- [x] Loading (`isLoading`): centered 28dp spinner, nothing else — `LibraryScreen.kt:463`
- [x] Top bar actions when ready: Search icon (a11y "Search library", `library_search_placeholder`; hidden while search is open), Sort & filter action (dot when `sheetFiltersActive`), then my avatar (a11y "Your profile", `library_your_profile`) only when signed in and `me` loaded — `LibraryScreen.kt:432`
- [x] Avatar tap opens `AppRoute.profile(userId: me.id, displayName:, avatarURL:, isCloudSubscriber:)` — `LibraryScreen.kt:447`
- [ ] Category tabs (3): All, PC, Classics (`library_category_all/pc/classics`); icons Layers/Monitor/Gamepad, Classics icon has 5-stop gradient (F8C802, FC5812, FB0026, C80078, 7300A4); selected = SemiBold + underline indicator; 48dp tall — `LibraryScreen.kt:743`
  ↳ iOS: HydraTabRow draws the three short labels as the system segmented control, without icons. The design canvas shows text-only tabs, so the rainbow Classics gamepad and the underline indicator are dropped. Accepted.
- [x] ⚠︎ Strings `library_category_steam/epic` are used as SOURCE filter chips in the sheet, NOT as tabs — `LibrarySheets.kt:533`
- [ ] Tabs fixed-width on phones, scrollable (natural widths, 16dp edge padding) when width >= WideLayoutMinWidth (iPad) — `LibraryScreen.kt:508`
  ↳ iOS: The segmented control fits three labels at every width, so there is no scrolling variant for iPad.
- [x] Switching category scrolls grid to top (only when category actually changed) — `LibraryScreen.kt:497`
- [x] Category change rules: selecting PC clears the consoles filter (`!showsConsoles`); selecting Classics clears the sources filter (`!showsSources`) — `LibraryViewModel.kt:192`
- [x] ⚠︎ `showsConsoles` = category != PC; `showsSources` = category != Classics; consoles section also requires `availableConsoles` non-empty — `LibraryFilters.kt:21`, `LibraryViewModel.kt:59`
- [x] Pull to refresh runs `sync()`; refresh indicator tied to `isSyncing` — `LibraryScreen.kt:510`
- [x] Sync: ignored if already syncing; offline -> toast "You're offline. Try again once you're connected." (`library_offline`) and no request; else toast "Library synced" (`library_synced`) / "Failed to sync library" (`library_sync_failed`) — `LibraryViewModel.kt:246`
- [x] ⚠︎ Library sync: launch, coming back online and pull to refresh read the whole library through `updatedSince`, 1,000 games a page. 5 s after a saved edit only the games changed since the last sync are read and merged into the saved copy. Collection edits read the whole library again, because the API doesn't count them as a change to the game. If the merged list doesn't have the API's `total`, everything is read again. If only the classics request fails, the PC games are saved and the classics on screen stay. A failed sync is tried up to 3 times, 5, 10 and 15 s apart — `NetworkLibraryRepository.kt:477`, `NetworkLibraryRepository.kt:498`, `NetworkLibraryRepository.kt:524`
- [x] Each card exposes an a11y custom action "Sync library" (`library_sync`) since VoiceOver can't pull-to-refresh — `LibraryScreen.kt:489`
- [x] Tab reselect scrolls grid to top (`ScrollToTopOnTabReselect`) — `LibraryScreen.kt:496`
- [x] Grid padding 16/12/16/24; gap 10dp compact, 12dp otherwise — `LibraryScreen.kt:486`
- [x] Columns by width: Compact 14/12/9/7/5/3, Grid 12/8/6/5/4/2, tiers at >=3000/2600/2000/1300/900 else last; Large = 2 cols if width >= 900 else 1; phones: 3 compact, 2 grid, 1 large — `LibraryFilters.kt:130`
- [x] Large card height 188 (300 when width >= 900) — `LibraryScreen.kt:487`
- [x] Compact + Grid use `LibraryGameCard`; Large uses `LibraryGameLargeCard`; items animate placement only (no fade) — `LibraryScreen.kt:527`
- [x] Card tap -> `AppRoute.game(gameId:)`; long-press -> Game actions sheet — `LibraryScreen.kt:532`
  ↳ iOS: the system context menu with the card as its preview; a tap on the lifted card closes the menu.
- [x] Games keyed by game id; the repository leaves out games in `pendingRemovals` (optimistic remove), so every screen does — `NetworkLibraryRepository.kt:173`, `NetworkLibraryRepository.kt:472`
- [ ] Android back closes search if open — `LibraryScreen.kt:418` (iOS: no back handler; search dismiss via close button/cancel)
  ↳ iOS: iOS has no hardware back. The X beside the search field closes the search.

### Library search
- [x] Opens from top-bar Search button; stays open while query non-empty (also restored after process death); `showSearch = ready && (searchOpen || query not empty)` — `LibraryScreen.kt:413`
  ↳ iOS: `HydraSearchField` with `onClose`, as in Friends: the field takes the place of the title and the search button, and Sort & filter and the avatar stay beside it. The query comes back from `@SceneStorage("library.filters")` and search shows open with it, without the keyboard.
- [x] Search field placeholder "Search library"; max length 255 (`take(255)`); close X (a11y "Close search", `library_close_search`) clears query + unfocuses + closes — `LibraryScreen.kt:650`
  ↳ iOS: one X, as on Android: "Close search" at the field's end takes the place of its clear button in both tabs.
- [x] ⚠︎ Auto-focus keyboard only if opened with empty query (not when restored with a query) — `LibraryScreen.kt:637`
- [x] Fuzzy match: fold NFD diacritics + lowercase; query chars must appear in title IN ORDER ("hk" finds "Hollow Knight"); blank query = no filter — `LibraryFilters.kt:89`
- [x] Dropdown shows only while field focused AND (recents or suggestions non-empty) — `LibraryScreen.kt:673`
  ↳ iOS: a plain list over the grid instead of a dropdown card, the look the system's search suggestions had.
- [x] Recents: up to 3, filtered by case-insensitive `contains(trimmedQuery)` (all when query empty); header "Recent searches" + "Clear" (`library_recent_searches`, `library_clear`) clears all history — `searchSuggestions` in `LibraryFilters.kt`
- [x] Recent row tap = submit that text (sets query, saves to history, unfocus); row X (a11y "Remove from history") forgets that one — `LibraryScreen.kt:687`
- [x] Suggestions: only when trimmed query >= 2 chars; up to 3 library games fuzzy-matching, sorted by CURRENT sort; section "Suggestions" (`library_suggestions`); row = 26dp cover + title (1 line) — `searchSuggestions` in `LibraryFilters.kt`
- [x] ⚠︎ Suggestion tap: saves current query to history, unfocuses, then opens `AppRoute.game(gameId:)` (does not set the query) — `LibraryScreen.kt:713`
- [x] Keyboard search/submit: sets query, saves to history, clears focus — `LibraryScreen.kt:642`
- [x] Search history is persisted (LibrarySearchHistoryRepository add/remove/clear) — `LibraryViewModel.kt:180`
- [x] Query is also live-filtered into the grid on every keystroke — `LibraryViewModel.kt:175`

### Library filtering / sorting rules (data layer of the screen)
- [x] Pipeline order: category -> consoles -> sources -> collection -> query -> sort -> favoritesFirst partition — `LibraryFilters.kt:47`
- [x] Category: All = all, PC = !isClassic, Classics = isClassic — `LibraryFilters.kt:60`
- [x] ⚠︎ Consoles filter only narrows CLASSICS (PC games stay in All); empty set = no filter — `LibraryFilters.kt:72`
- [x] ⚠︎ Sources filter (Steam/Epic): empty = all; classics always pass; else needs `hasSteamImport`/`hasEpicImport`; ignored when category doesn't show sources — `LibraryFilters.kt:66`
- [x] Collection: All / Favorites (`isFavorite`) / Custom (id in `collectionIds`) — `LibraryFilters.kt:75`
- [x] Console list = distinct platforms of classics, collator-sorted (case-insensitive, SECONDARY strength) — `LibraryFilters.kt:82`
- [x] ⚠︎ Saved consoles are intersected with currently available consoles (stale ones dropped) — `LibraryViewModel.kt:144`
- [x] Sorts (ties fall back to A-Z by title): TitleAsc; TitleDesc; RecentlyPlayed (never-played last, newest first); MostPlayed (playtime desc); Achievements (no-achievements last, then progress desc, then unlocked desc); Custom (collection position asc, missing = last) — `LibraryFilters.kt:111`
- [x] ⚠︎ Sort Custom only valid when a custom collection selected; otherwise coerced to TitleAsc — `LibraryViewModel.kt:142`
- [x] ⚠︎ Favorites-first (default true) partitions favorites to top; disabled when sort == Custom — `LibraryViewModel.kt:153`, `LibraryFilters.kt:57`
- [x] ⚠︎ Collection selection falls back to All if that collection no longer exists — `LibraryViewModel.kt:435`
- [x] Persistence: query/category/consoles/sources/sort/collection/view held in saved state (survive recreation); sort (non-Custom), view mode and favoritesFirst also persisted in DisplayPreferences; initial sort/view come from prefs — `LibraryViewModel.kt:100`
  ↳ iOS: Sort (except Custom), view mode and favorites-first persist in UserDefaults and seed the screen, as on Android. The saved-state half is done: query, category, consoles, sources, collection, sort and view mode are kept in `@SceneStorage("library.filters")` and restored once before the first load.
- [x] `onSortSelect` stores to prefs only if sort != Custom; `onViewModeSelect` always stores — `LibraryViewModel.kt:202`
  ↳ iOS: the chip changes at once; the games are sorted off the main thread and land after the chip's 250 ms animation, so a large library doesn't hold it up.
- [x] `hasActiveFilters` = query non-blank, category != All, consoles, sources or collection != All (NOT sort/view) — `LibraryViewModel.kt:55`
- [x] `sheetFiltersActive` (dot on Sort & filter button) = collection != All, consoles or sources non-empty — `LibraryViewModel.kt:66`
- [x] ⚠︎ Hidden 18+ games: the plural note under the games, also when nothing else is in the library, with the API's `hiddenAdultGames`; the last number is kept with the saved library; counts and hours leave hidden games out — `LibraryScreen.kt`, `NetworkLibraryRepository.kt`

### Library empty states
- [x] No games at all: Library icon, "Your library is empty" / "Add games from the catalogue to get started" — `LibraryScreen.kt:559`
- [x] Favorites filter and none favorited: Heart, "No favorite games" / "Mark games as favorites to keep them handy here." — `LibraryScreen.kt:561`
- [x] Custom collection with no members: Folder, "This collection is empty" / "Long-press any game, open Collection, and add it here." — `LibraryScreen.kt:563`
- [x] Otherwise: Search icon, "No results found" / "Try a different search or adjust your filters."; outline button "Clear filters" shown only if `hasActiveFilters` — `LibraryScreen.kt:565`
- [x] Clear filters resets query, category=All, consoles, sources, collection=All (sort/view/favoritesFirst untouched) — `LibraryViewModel.kt:238`

### Game actions sheet (long-press a card)
  ↳ iOS: system menus instead of the bottom sheet, which stays Android's: `.contextMenu` on a Library card and `Menu` behind "Game options" on the game page. Both show `GameMenuItems`: the same six items in the same order, with "Remove from library" destructive in its own section. An open menu keeps its content (`HeldWhileMenuIsOpen`): what changes meanwhile shows once it closes, so it never changes size under the finger. Pin and Hide do nothing when the game already got there meanwhile. VoiceOver has the same items as actions on the card.
- [x] Header row (tap opens game, a11y "Open game page for %1$s"): 44dp cover, title (2 lines), meta line, chevron -> dismiss sheet then `AppRoute.game(gameId:)` — `LibrarySheets.kt:123`
  ↳ iOS: the title and the meta line are the menu's section header, without the cover, and don't open the game: a tap on the Library card does.
- [x] Meta: "Not played yet" if 0 min and never played; else "%1$s played" (+ " · Last played %1$s" via `formatRelativeTime(inSentence = true)`: relative words lowercased under a week, dates kept as formatted) — `LibrarySheets.kt:267`
- [x] ⚠︎ If game in BOTH Steam and Epic: "IN YOUR STORES" overline + two tiles (Steam, Epic) showing each store's playtime — `LibrarySheets.kt:146`
  ↳ iOS: a line in the same header, "Steam 50h · Epic 10h", without the overline: a system menu has no tiles.
- [x] Row "Collection" (Folder) with trailing summary of memberships ("Favorites, <names>" joined by ", ", max 160dp, 1 line) + chevron -> Game collection sheet — `LibrarySheets.kt:151`
  ↳ iOS: the summary is the item's subtitle.
- [x] Row "Pin game"/"Unpin game" -> `togglePin`; toast "Game added to pinned"/"Game removed from pinned"/"Failed to update pin" — `LibrarySheets.kt:172`, `LibraryViewModel.kt:285`
- [x] Row "Hide from others"/"Show to others" (EyeOff/Eye) -> `toggleHiddenFromOthers`; toast "Hidden from other people"/"Visible to other people again"/"Couldn't change that. Try again." — `LibrarySheets.kt:177`, `LibraryViewModel.kt:395`
- [x] Row "Move to Hidden games" (Lock) -> `moveToHiddenGames`; toast "Moved to Hidden games"/failure "Couldn't change that. Try again." — `LibrarySheets.kt:184`, `LibraryViewModel.kt:404`
- [x] Row "Properties" (Pencil, chevron) -> the Properties page — `LibrarySheets.kt:198`, `GameMenu.kt:127`
- [x] Destructive row "Remove from library" (Trash) -> Remove confirm dialog — `LibrarySheets.kt:203`
- [x] ⚠︎ Every action first animates the sheet away, THEN runs the follow-up (dismiss(then)); guarded against double-dismiss — `LibrarySheets.kt:89`
  ↳ iOS: the system closes the menu; its actions run at once.
- [x] If the game disappears while a sheet is open the sheet closes itself — `LibraryScreen.kt:210`

### Game collection sheet
- [x] Title "Collection", subtitle = game title; scrollable list — `LibrarySheets.kt:287`
- [x] First row "Favorites" (heart / filled heart in Favorite color) with checkbox -> `toggleFavorite`; toast "Game added to favorites"/"Game removed from favorites"/"Failed to update favorites" — `LibrarySheets.kt:289`, `LibraryViewModel.kt:263`
- [x] One checkbox row per collection (folder / filled folder) -> `toggleCollection`; toast "Collection updated"/"Failed to update collection" — `LibrarySheets.kt:296`, `LibraryViewModel.kt:272`
- [x] ⚠︎ Toggling keeps the sheet OPEN (no dismiss) — `LibrarySheets.kt:274`
- [x] "Create collection" (Plus) dismisses then opens Create dialog with `addGameId` = this game — `LibrarySheets.kt:308`
- [x] Full-width "Done" button dismisses — `LibrarySheets.kt:313`

### Sort & filter sheet
- [x] Title = core `core_ui_sort_and_filter`; "Reset" text button only if `canReset` (sort != TitleAsc, favoritesFirst off, or sheetFiltersActive) — `LibrarySheets.kt:356`
- [x] Reset: sort=TitleAsc (also saved), favoritesFirst=true, collection=All, consoles/sources cleared; view mode kept; category + query kept — `LibraryViewModel.kt:229`
- [x] Section "Sort by" (`core_ui_sort_by`): chips Title (A-Z), Recently Played, Most played, Achievements, Title (Z-A), Custom (Custom chip only when a custom collection is selected); single select; applied immediately — `LibrarySheets.kt:372`
- [x] Footer switch "Favorites first" (shown unless sort == Custom) — `LibrarySheets.kt:374`, `LibrarySheets.kt:504`
- [x] When custom collection selected, extra chip "Reorder games" (grip icon, button role) -> dismiss, then Reorder sheet — `LibrarySheets.kt:388`
- [x] Section "View mode": segmented control Compact / Grid / Large (icons Square/Grid/Rows), saved to prefs — `LibrarySheets.kt:399`, `LibrarySheets.kt:622`
- [x] Section "Collections" with "New" text button (a11y "New collection", Plus) -> dismiss then Create dialog (no addGameId) — `LibrarySheets.kt:404`
- [x] Collection chips: "All games", "Favorites" (heart icon filled when on), each custom collection (folder icon, filled when selected); single select, applied immediately — `LibrarySheets.kt:416`
- [x] ⚠︎ Long-press a collection chip (a11y action "Options for %1$s") dismisses sheet then opens Collection options sheet — `LibrarySheets.kt:436`
- [x] Last chip "Hidden games" (Lock, button) dismisses then navigates `AppRoute.hiddenGames` — `LibrarySheets.kt:440`
- [x] Section "Libraries" (only when category != Classics): chips "All Libraries" (Layers, checkbox) + Steam, Epic multi-select; selecting none == all — `LibrarySheets.kt:449`
- [x] Section "Consoles" (only when classics exist and category != PC): "All Consoles" + each console (label via `classicsBadgeLabel(console)` ?: console, spoken = full name), multi-select; unticking last = all — `LibrarySheets.kt:471`
- [x] Footer button "Show N game(s)" (plural `library_show_games`, N = filtered count, live) dismisses — `LibrarySheets.kt:494`

### Collection options sheet (long-press collection chip)
- [x] Header: 48dp folder tile, name (2 lines), "%d game(s)" (`library_collection_games`; count of ALL library games in it) — `LibrarySheets.kt:557`
- [x] "Rename collection" -> Rename dialog — `LibrarySheets.kt:583`
- [x] "Reorder games" only if gameCount > 1 -> Reorder sheet — `LibrarySheets.kt:588`
- [x] "Reset custom order" only if any game has a position for this collection -> Reset order confirm — `LibrarySheets.kt:595`
- [x] Destructive "Delete collection" -> Delete confirm — `LibrarySheets.kt:602`
- [x] Sheet closes itself if collection vanishes — `LibraryScreen.kt:262`

### Collection reorder sheet
- [x] Title "Reorder games"; hint "Drag the handles to set the order of %1$s." (collection name) — `CollectionOrderSheet.kt:71`
- [x] Members listed in current custom order (Custom comparator: position, missing last, then title); each row 36x48 cover, title (2 lines), grip handle (a11y "Move %1$s") — `LibraryScreen.kt:282`, `CollectionOrderSheet.kt:105`
- [x] Drag a handle: row follows finger (elevated, SurfaceHigh), swaps with the row whose bounds contain its center, offset compensated — `CollectionOrderSheet.kt:125`
- [x] A11y custom actions per row "Move up"/"Move down" — `CollectionOrderSheet.kt:91`
- [ ] List max height 480dp; buttons "Cancel" (outline) and "Save order" (enabled only if order differs from initial) — `CollectionOrderSheet.kt:84`, `CollectionOrderSheet.kt:171`
  ↳ iOS: The system List with edit-mode reordering fills a large sheet instead of wrapping to its rows' height. Cancel, Save order and when Save is enabled match.
- [x] Save: closes sheet, `saveCollectionOrder`; ⚠︎ if the selected filter is this collection, ALSO selects sort Custom; toast "Order saved" / "Couldn't save the new order" — `LibraryViewModel.kt:345`
- [x] Reset custom order (after confirm): sends empty order; toast "Custom order reset" / "Couldn't save the new order" — `LibraryViewModel.kt:352`

### Create / rename collection dialog
- [x] Create: title "Create collection", description "Create a new collection to organize your games", confirm "Create" (busy "Creating…"); Rename: title/confirm "Rename collection", description "Choose a new name for this collection.", busy "Renaming…" — `LibraryScreen.kt:301`, `LibraryScreen.kt:311`
- [x] Field label "Collection name", placeholder "Enter collection name", sentence-case keyboard, Done submits; auto-focus; rename pre-fills name with caret at end — `LibraryDialogs.kt:74`
- [x] Max 60 chars (hard truncation); counter "n/60" bottom-right (`library_counter`); typing clears the error — `LibraryDialogs.kt:113`, `LibraryFilters.kt:142`
- [x] Confirm disabled when text empty or busy; ⚠︎ whitespace-only passes enable but submit shows error — `LibraryDialogs.kt:104`
- [x] Submit validation order: trimmed empty -> "Collection name is required"; rename with unchanged name -> just dismiss; name equals another collection (case-insensitive, rename excludes itself) -> "Collection name already in use" (inline red, field border red); else submit — `LibraryDialogs.kt:85`
- [x] ⚠︎ Server `NameInUse` result also shows the inline "already in use" and keeps the dialog open; any other result dismisses — `LibraryDialogs.kt:93`
- [x] Create outcomes (toast): Saved "Collection created" (and if `addGameId`, the game is added to the new collection via `setCollections`); LimitReached "Collection limit reached"; Failed "Failed to create collection"; NameInUse no toast — `LibraryViewModel.kt:298`
- [x] Rename outcomes: Saved "Collection renamed"; NameInUse silent; else "Failed to rename collection" — `LibraryViewModel.kt:322`
- [x] ⚠︎ Offline create/rename: result Failed passed back (dialog closes) AND toast "You're offline…" — `LibraryViewModel.kt:300`, `LibraryViewModel.kt:324`

### Confirm dialogs
- [ ] Delete collection: Trash icon, "Delete collection?", "Are you sure you want to delete “%1$s”? Games will stay in your library and will only be removed from this collection.", red "Delete collection"; toast "Collection deleted"/"Failed to delete collection" — `LibraryScreen.kt:322`, `LibraryViewModel.kt:339`
  ↳ iOS: Shown as a system alert, which cannot carry an icon. Title, message, destructive button and toasts match. Accepted.
- [ ] Reset custom order: Sync icon, "Reset custom order?", "Your games will go back to alphabetical order. This can't be undone.", red "Reset" — `LibraryScreen.kt:335`
  ↳ iOS: Shown as a system alert, which cannot carry an icon. Title, message and red Reset match. Accepted.
- [ ] Remove game: Trash icon, "Are you sure?", "This will remove %1$s from your library", red "Remove" -> `removeWithUndo` — `LibraryScreen.kt:346`
  ↳ iOS: Shown as a system alert, which cannot carry an icon. Title, message, red Remove and removeWithUndo match. Accepted.
- [ ] All dialogs: Cancel (outline) + confirm (Danger style unless non-destructive), dismiss on outside tap — `LibraryDialogs.kt:335`
  ↳ iOS: Yes/no dialogs are system alerts: Cancel role and destructive role, no outside-tap dismiss. The form dialogs (create, rename, playtime, achievements) are sheets with outline Cancel and Danger/Primary confirm, and they swipe away.
- [x] ⚠︎ Dialogs stack over any sheet or the Properties page; one at a time — `LibraryScreen.kt:113`

### Remove with undo (optimistic)
- [x] On confirm: closes Properties page, hides game immediately (`beginRemove`), shows snackbar "Game removed from library" with action "Undo", Short duration — `GameMenu.kt:77`
- [x] Undo restores the game locally; otherwise `commitRemove` is called when snackbar times out (even if the screen leaves) — `GameMenu.kt:89`
- [x] ⚠︎ Adding the game back while its removal can still be undone undoes it; once the removal is being sent, the add waits for it — `NetworkLibraryRepository.kt:117`
- [x] ⚠︎ `commitRemove`: offline -> NOT removed, toast "You're offline…"; API fail -> toast "Failed to remove from library"; the game comes back in both cases — `LibraryViewModel.kt:378`, `NetworkLibraryRepository.kt:190`

### Edit plumbing (all toggles)
- [x] ⚠︎ `launchEdit`: offline -> no request, toast "You're offline. Try again once you're connected."; success/failure toast per action — `LibraryViewModel.kt:411`
- [x] ⚠︎ Same (game, action) edit ignored while one is running (favorite/pin/hide/move-to-hidden/per-collection); edits per game serialized with a mutex — `LibraryViewModel.kt:412`, `LibraryViewModel.kt:427`
- [x] ⚠︎ `toggleCollection` computes next set from the LATEST game state inside the lock — `LibraryViewModel.kt:279`
- [x] Toasts delivered via a buffered channel to the snackbar host — `LibraryScreen.kt:144`

### Game Properties page (full-screen overlay inside Library tab; no AppRoute case)
- [x] Opened from Properties; covers tab; own back arrow (a11y "Back", `library_back`) and Android back; header "Properties" + game title (1 line); max content width 720 — `GameProperties.kt:98`, `GameProperties.kt:103`
- [x] Auto-closes if game no longer in library — `LibraryScreen.kt:192`
- [x] Section "Artwork": kind chips Cover / Library Hero / Logo / Icon (horizontal scroll), default Cover — `GameProperties.kt:132`, `GameProperties.kt:184`
- [x] Preview card: Cover 98x147 side-by-side, a classic's default cover whole over its blurred backdrop; Hero full width 1920:620; Logo 16:9 fit; Icon 72dp radius 16; spinner overlay while `busy`; shows custom artwork else default — `GameProperties.kt:198`, `GameProperties.kt:325`
- [x] Details: kind name + badge "Custom" (teal) / "Default"; resolution hint ("Recommended resolution: 600x900px", hero 1920x620px, logo 640x360px, icon 256x256px) — `GameProperties.kt:295`
- [x] "Browse" (Image icon): opens system image picker (images only), enabled only if canSave && !busy && no launch in flight — `GameProperties.kt:208`
- [x] "Use default": enabled only if custom artwork exists and can save/not busy -> `resetArtwork`; toast "Artwork reset to default" — `GameProperties.kt:324`
- [x] Picked image: read bytes + mime type; unreadable/IO/Security error -> toast "Failed to update assets"; else upload, toast "Artwork updated"/"Failed to update assets" — `GameProperties.kt:164`
- [x] ⚠︎ Custom artwork is Hydra Cloud only: `canSaveArtwork = me.isCloudSubscriber`; otherwise Browse/Use default/grid disabled and the same grey Cloud note, "Saving custom artwork to your account needs Hydra Cloud." — `GamePropertiesViewModel.kt:46`, `GameProperties.kt:226`
- [x] ⚠︎ One artwork save at a time (`busy`); extra taps ignored — `GamePropertiesViewModel.kt:77`
- [x] SteamGridDB: overline "SteamGridDB", refresh icon (a11y "Refresh") reloads that kind; "See all"/"Show less" toggle only when loaded count > columns (Cover 3, Hero 2, Logo 2, Icon 4 columns; shows `columns` items until expanded; showAll resets on kind change) — `GameProperties.kt:243`, `GameProperties.kt:353`
- [x] States: loading spinner; failed "Failed to load SteamGridDB assets" (error color); loaded empty "No SteamGridDB assets found for this game."; loaded grid with thumbnails shown as stills, an animated option's video thumbnail swapped for its first frame (a11y "Artwork option N", selected state, check badge, 2dp light border when option.url == custom artwork) — `GameProperties.kt:261`
- [x] ⚠︎ `load` skipped if that kind already Loaded or Loading unless refresh; loads on each kind switch — `GamePropertiesViewModel.kt:50`
- [x] Tap an option -> `setArtwork`; toast "Artwork updated"/"Failed to update assets" — `GamePropertiesViewModel.kt:60`
- [x] Section "Danger zone" + "Actions that delete or change this game's data."; four rows: — `GameProperties.kt:426`
- [x] Row "Playtime": "You played for %1$s. Adjust it if it's wrong." + "Change" (warning tone) -> Update playtime dialog — `GameProperties.kt:431`
- [x] Row "Reset playtime": "Sets Hydra's recorded playtime back to zero." + "Reset" -> Reset playtime dialog — `GameProperties.kt:439`
- [x] Row "Achievements": "Removes the achievements unlocked in this game." + "Reset" -> Reset achievements dialog — `GameProperties.kt:445`
- [x] Row "Library": "Removes the game from your library." + "Remove" -> Remove dialog — `GameProperties.kt:451`
- [x] ⚠︎ Reads the game from the live library state: an artwork pick or reset and a playtime update or reset show on the page, and in the dialogs opened over it, without reopening it — `GameMenu.kt:96`, `GameProperties.kt:188`, `GameProperties.kt:436`

### Update playtime dialog
- [x] Title/confirm "Update playtime"; "Manually update the playtime for %1$s"; prefilled hours/minutes of HYDRA share (`hydraPlaytimeMinutes` = total - steam - epic, min 0), empty when 0 — `LibraryDialogs.kt:228`
- [x] Hours field: digits only, max 5 chars, clamped to 10000; Minutes: digits only, max 2 chars, clamped to 59; number keyboard — `LibraryDialogs.kt:253`, `LibraryDialogs.kt:484`
- [x] Confirm enabled when either field non-empty; total = h*60+m (blank = 0) -> `updatePlaytime`; toast "Playtime updated successfully"/"Failed to update playtime" — `LibraryDialogs.kt:240`, `LibraryViewModel.kt:358`
- [x] If store-imported playtime > 0: note "This changes Hydra playtime only. Steam and Epic keep the time they report." + breakdown card (Hydra = new total live, Steam/Epic rows only if > 0, divider, bold Total) with format "%1$dh %2$02dm" — `LibraryDialogs.kt:263`, `LibraryDialogs.kt:280`
- [x] Always: warning note (amber) "Your hours will be marked as manually updated. You can only remove this tag by resetting the game's playtime." — `LibraryDialogs.kt:271`

### Reset playtime dialog
- [x] History icon; title/confirm "Reset playtime"; "Are you sure you want to reset the playtime for %1$s? This will set your playtime to zero and remove the manually updated tag. This action cannot be undone."; toast "Playtime reset successfully"/"Failed to reset playtime" — `LibraryDialogs.kt:206`, `LibraryViewModel.kt:364`
- [x] If imported playtime > 0: note "This resets Hydra playtime only (%1$s). Steam and Epic keep the time they report." (value "%1$d hours %2$d minutes") + breakdown with Hydra = 0 — `LibraryDialogs.kt:215`

### Reset achievements dialog
- [x] Trophy icon; title "Are you sure?"; confirm "Reset achievements"; toast "Achievements successfully reset"/"Failed to reset achievements" — `LibraryDialogs.kt:176`, `LibraryViewModel.kt:370`
- [x] ⚠︎ Message: if any member id starts with `steam:` or Epic shop prefix -> "Only Hydra achievements for %1$s will be reset. Their associated souvenirs will also be permanently deleted."; else "Resetting all achievements for %1$s will also permanently delete all associated souvenirs." — `LibraryDialogs.kt:171`
- [x] Steam note box "Steam achievements are managed by Steam and cannot be deleted in Hydra. They will not be affected by this reset."; Epic note analogous — `LibraryDialogs.kt:200`
- [x] ⚠︎ If `usesRetroAchievements`: note "Reset the achievements on RetroAchievements first, otherwise they will sync back to Hydra.", link "Open RetroAchievements Website" (external, https://retroachievements.org/settings#resettable-game-select), checkbox "I have already reset the achievements for this game on RetroAchievements"; confirm DISABLED until checked — `LibraryDialogs.kt:185`, `LibraryDialogs.kt:486`

### Hidden games (`AppRoute.hiddenGames`)
- [x] Top bar title "Hidden games" with back arrow (a11y "Back") + divider — `HiddenGamesScreen.kt:136`
- [x] Loads once on init via `hiddenGames()`, sorted by lowercase title; Loading: centered spinner — `HiddenGamesScreen.kt:84`, `HiddenGamesScreen.kt:152`
- [x] Error (any non-cancel exception): Info icon, "Couldn't load hidden games" / "Check your connection and try again." + outline "Retry" (Sync icon) reloads — `HiddenGamesScreen.kt:155`
- [x] Empty: Lock icon, "No hidden games" / "Games you move to Hidden games leave your library and show up here." — `HiddenGamesScreen.kt:169`
- [x] Row: 44dp cover (radius 6), title (2 lines), outline "Unhide" button (36dp); row tap -> `AppRoute.game(gameId:)` — `HiddenGamesScreen.kt:193`
- [x] ⚠︎ Unhide: per-game `restoring` set disables that button while in flight and ignores re-taps; on success the row is removed and toast "%1$s is back in your library"; failure toast "Couldn't change that. Try again." and row stays — `HiddenGamesScreen.kt:97`, `HiddenGamesScreen.kt:129`
- [x] Back handled by nav (`onBack`) — `LibraryNavigation.kt:29`

### Possible gaps (no iOS equivalent planned)
- The title "Library" while search is open (`LibraryScreen.kt:275`): iOS hides a field in the top bar's row while a large title is expanded, so the bar is a small one and the field takes the title's place. The count and sort stay, under the field.
- No subtitle while the library loads (`LibraryScreen.kt:276`): iOS keeps a blank line there, because a subtitle that arrives with the grid leaves the large title scrolled under the bar.
- Hardware back handler closing search (`LibraryScreen.kt:418`) and Properties (`GameProperties.kt:98`): Android-only; iOS equivalents are the close button / back button, no AppRoute needed.
- Game Properties is an overlay, not a route (`GameMenu.kt:98`): no `AppRoute` case; iOS pushes it over the Library or the game page.
- `addToLibrary` answers Added, Restored or Failed (`NetworkLibraryRepository.kt:114`): iOS only knows whether it worked. Android looks the game up first and brings a hidden one back with its data, leaves Undo out of the toast when the game was restored, and says so when it failed.
- System photo picker for artwork upload (`GameProperties.kt:164`): no mention in AGENTS.md; needs PhotosPicker (mime type + bytes).
- Opening RetroAchievements URL (`LibraryDialogs.kt:191`): external link; no AppRoute (use openURL).
- TalkBack-only a11y custom actions (sync on cards `LibraryScreen.kt:489`, reorder move up/down `CollectionOrderSheet.kt:91`): need VoiceOver accessibilityAction equivalents.
- Saved-state restoration of filters/search across process death (`LibraryViewModel.kt:100`): iOS needs scene storage or equivalent; not mentioned in AGENTS.md.
  ↳ iOS: done with `@SceneStorage("library.filters")`.
- Shared-element avatar (`shared = true`, `LibraryScreen.kt:605`): Android shared transitions; iOS matched-geometry not specified.

---

## home (`feature/home`)
Analytics: none fired. Header strings: `home_title` "Hydra".

### Home tab (root; `HomeTab`, hosted by tab shell, not a route)
- [x] Layout order (LazyColumn, bottom padding 24): Featured hero / placeholder / spacer, "Recently played" row, "Friends playing now" row, "Catalogue" header + category chips + catalogue list + "End of Home" — `HomeScreen.kt:175`
- [x] Top bar floats over content: Hydra logo (34x30, a11y "Hydra", Muted tint) left; right: Search icon button (a11y "Search games"), Bell (only when `me != null` AND signed in), my avatar (when `me != null`, 48dp hit, 40dp avatar, a11y "Your profile") — `HomeScreen.kt:340`
  ↳ iOS: `HydraTopBarLogo` (same name and `HydraCreature` drawing as Android's), shared with Rankings, and the shared `MyAvatarToolbarItem` (40 pt avatar, radius 8, 48 pt target), as on every tab
- [x] ⚠︎ Top bar is transparent over hero art and fills (Background + 1dp Border line) with scroll until hero is under it; with no hero the bar is solid from the start. Icon buttons are glass-scrim over art, plain when solid (iOS: `.scrollEdgeEffectStyle(.soft, for: .top)` per AGENTS) — `HomeScreen.kt:162`, `HomeScreen.kt:165`
  ↳ iOS: per AGENTS, the bar never fills: `.scrollEdgeEffectStyle(.soft, for: .top)` over the hero, and system glass toolbar buttons
- [x] Search tap -> `AppRoute.search` (shared-element search header) — `HomeScreen.kt:356`
  ↳ iOS: a normal push, without the shared search header (see the shared avatar line in core/ui)
- [x] Bell tap -> `AppRoute.notifications`; a11y "Notifications" or plural "Notifications, %1$d unread" when badge > 0; count badge overlay (top 6, end 6) shows min(badge, 99) — `HomeScreen.kt:367`
  ↳ iOS: the count comes from the shell's `notificationsBadge` (refreshed on foreground); the system `ToolbarItem` badge draws min(count, 99)
- [x] Avatar tap -> `AppRoute.profile(userId: me.id, displayName:, avatarURL:, isCloudSubscriber:)` — `HomeScreen.kt:391`
  ↳ iOS: a normal push, without the shared avatar (see the shared avatar line in core/ui)
- [x] Tab reselect scrolls to top (`ScrollToTopOnTabReselect`) — `HomeScreen.kt:160`
  ↳ iOS: `scrollToTopOnTabReselect`, seen with `-HydraOpen home.reselect`; a real tap on the Home tab goes through the shell

### Featured hero
- [x] Data: `/catalogue/featured` (`featured()`); `featuredLoading` true until it answers; on error or null the hero is hidden — `HomeViewModel.kt:66`
  ↳ iOS: SwiftUI restarts Home's task on every return, so the answer is kept and featured is asked again only on Retry (Android's view model asks once)
- [x] Loading: 480dp placeholder gradient (SurfaceLow -> Background); error/empty: just a spacer of status bar + 64dp so content starts under the bar — `FeaturedHero.kt:266`, `HomeScreen.kt:189`
- [x] Hero 480dp full-bleed; whole area tappable (button role, click label "View game", `home_view_game`) -> `AppRoute.game(gameId: featured.id)` — `FeaturedHero.kt:115`
- [x] Artwork = `heroUrl ?: coverUrl`; ⚠︎ tries 2x variant first (`.../library_hero.jpg` -> `library_hero_2x.jpg`), falls back to API URL on error; aspect from loaded image, fallback 1920:620 — `FeaturedHero.kt:262`, `FeaturedHero.kt:203`
- [x] Overlay gradient stops: 0 B8151515, 0.24 clear, 0.4 clear, 0.58 B3151515, 0.8 F0151515, 1.0 Background — `FeaturedHero.kt:131`
- [x] Logo image (264x92, fit, bottom-start, a11y = title, heading) if `logoUrl`, else title text in headlineMedium — `FeaturedHero.kt:154`
- [ ] Caption: `description` if non-blank, else "developer · first genre"; 15sp / 23 line height, color E2E3E9, max 3 lines, 18dp above — `FeaturedHero.kt:175`
  ↳ iOS: same text, 3 lines, 18 pt above, but `HydraFont.bodyLarge` (Dynamic Type) and `HydraColors.body` (D0D1D7, the design canvas's caption colour; there's no E2E3E9 token)
- [x] Padding 20 start/end, 16 bottom — `FeaturedHero.kt:146`
- [x] Scroll: artwork parallax at 0.45x scroll and fades out so it is gone when bar turns solid; caption fades from 160dp over 260dp of scroll — `FeaturedHero.kt:73`, `FeaturedHero.kt:147`
- [ ] ⚠︎ Camera move: 120,000 ms per leg, cubic-bezier(0.42,0,0.58,1), there-and-back loop; focus held at the artwork's middle (0.5), scale 1.08 -> 1.16, Y-rotation -2.5 -> +2.5 deg, rise 12dp; scale also forced up so art always covers width + tilt margin — `FeaturedHero.kt:62`, `FeaturedHero.kt:219`
  ↳ unverified: the swing direction wasn't compared on screen; constants match the Kotlin.
  ↳ iOS: the swing's direction (-2.5 -> +2.5 deg) wasn't compared on screen
- [ ] ⚠︎ Motion pauses when "remove animations" is on or app not RESUMED (iOS: respect `accessibilityReduceMotion`, pause in background) — `FeaturedHero.kt:106`
  ↳ unverified: checked from the code only.
  ↳ iOS: pauses with Reduce Motion, off screen and outside `.active`; the motion manager stops with it
- [ ] Device tilt: artwork shifts against tilt (X 14dp, Y 10dp), logo with it (X 5dp, Y 4dp), logo also drifts +-4dp along camera progress; tilt = game rotation vector, full strength at 0.35 rad from a resting angle that follows the phone at 0.02/sample, output smoothing 0.15; zero when disabled/no sensor — `FeaturedHero.kt:77`, `DeviceTilt.kt:16`
  ↳ unverified: the roll sign fix is unit-tested; the tilt itself needs a device.
  ↳ iOS: Core Motion roll already matches Android's getOrientation roll; only pitch flips (it was mirrored sideways before). Not felt on a device

### Recently played row
- [x] Source: library games with `lastPlayedAt != null`, newest first, max 8; section hidden if empty — `HomeViewModel.kt:75`, `HomeViewModel.kt:116`
- [x] Header "Recently played" with text button "See library" + chevron -> switch to Library tab (`selectTab(.library)`) — `HomeScreen.kt:196`
- [x] Card: cover (112dp wide, radius 8) with short PlaytimeBadge top-start, title (1 line, semibold bodySmall); tap -> `AppRoute.game(gameId:)`; 12dp spacing, 16dp side padding — `HomeScreen.kt:463`
- [ ] On tablets (>= WideLayoutMinWidth) item width computed from available width (min cover width) and header shows ‹ › paging buttons for the row — `HomeScreen.kt:172`, `HomeScreen.kt:455`
  ↳ unverified: checked from the code; not seen on an iPad.
  ↳ iOS: from the code; not seen on an iPad

### Friends playing now row
- [x] Source: friends with presence InGame and `currentGame != null`; section hidden if empty — `HomeViewModel.kt:81`
- [x] Header "Friends playing now" with "See all" -> switch to Friends tab (`selectTab(.friends)`) — `HomeScreen.kt:224`
- [x] Card 220dp x 64dp (HydraCard): 40dp avatar with presence ring, display name (1 line), `GameActivityLine` (icon 16dp); tap -> `AppRoute.profile(userId: friend.user.id, displayName:, avatarURL:, isCloudSubscriber:)`; 8dp spacing; tablet min width 260 with ‹ › paging — `HomeScreen.kt:486`, `HomeScreen.kt:451`
  ↳ iOS: 64 pt at the default size; with large text it grows instead of clipping

### Catalogue section
- [ ] Header "Catalogue"; chips (horizontal): "Hot now" (Flame icon), "Top of the week", "Games to beat" (`home_category_*`); default Hot now; tap switches category (single select) — `HomeScreen.kt:247`, `HomeViewModel.kt:61`
  ↳ iOS: a `HydraSegmented` control (the design canvas's segmented control) with the same three choices; "Hot now" has no flame icon
- [x] Fetches `catalogue(category, take = 12)`; ⚠︎ re-fetch on category change cancels previous (flatMapLatest) and state resets to Loading; result tagged with its category so chips match data — `HomeViewModel.kt:68`
  ↳ iOS: a category change shows Loading as on Android; coming back to Home asks again for the same category (only a live list follows the library) but keeps the cards on show, and a failed refresh keeps them
- [x] Loading: 12 placeholder cards (150dp, SurfaceLow, border, two grey bars 160x16 and 110x10) — `HomeScreen.kt:266`, `HomeScreen.kt:603`
- [x] Error (catalogue only; rest of Home stays): Info icon, "Couldn't load the catalogue" / "Check your connection and try again." + outline "Retry" (Sync icon, 40dp) — `HomeScreen.kt:269`
- [x] ⚠︎ Retry bumps a counter that re-runs BOTH featured and catalogue requests — `HomeViewModel.kt:63`, `HomeViewModel.kt:107`
- [x] Empty: Search icon, "Nothing here yet" / "Check back soon for more games."; no "End of Home" — `HomeScreen.kt:285`
- [x] Non-empty: cards then centered footer "End of Home" (bodySmall, Placeholder color, top 16) — `HomeScreen.kt:294`, `HomeScreen.kt:303`
- [x] No paging: single page of 12 — `HomeViewModel.kt:32`
- [ ] Card (150dp, radius 8, 1dp border, 16 side padding, 12 top): `heroUrl ?: coverUrl` image, vertical scrim (0.18 clear, 0.58 99000000, 1.0 D1000000); bottom-left title (titleMedium bold, 1 line), subtitle "genre1 · genre2 · year" (first 2 genres + release year; hidden if empty), stats row — `HomeScreen.kt:528`, `HomeScreen.kt:413`
  ↳ iOS: 12 pt corners (`HydraRadius.card`), and the card grows past 150 pt when large text needs it, room kept for the + button; image, scrim, title, subtitle and stats as Android
- [x] Card stats: "Active players" (Friends icon, grouped integer) and "Rating" (filled star in Warning color, "%.1f", shown only if rating > 0); "…" while unknown/not loaded; a11y "<label> <value>"; stats fetched per row via `cardStats(gameId)` (key = game id) — `HomeScreen.kt:417`, `HomeScreen.kt:526`
- [x] Card tap -> `AppRoute.game(gameId:)` — `HomeScreen.kt:298`
- [ ] "+" add button top-right (40dp circle, fill 99 0D0D0D, strong border, a11y "Add %1$s to library") shown only if `!entry.inLibrary` — `HomeScreen.kt:538`, `HomeScreen.kt:574`
  ↳ iOS: a 44 pt glass circle (design canvas) with the same label, shown only when not in the library
- [x] Add flow: signed out -> sign-in snackbar "Sign in to add games to your library" (`rememberSignInSnackbar`, i.e. `account.requestSignIn()` path); signed in -> `addToLibrary(game)` then toast "Added %1$s to your library" or "Couldn't add %1$s to your library. Try again." — `HomeScreen.kt:131`
- [x] ⚠︎ No local optimistic update; button hides when repository's `inLibrary` flips (AGENTS mentions add-to-library morph animation) — `HomeScreen.kt:538`

### Possible gaps (no iOS equivalent planned)
- Gyroscope device-tilt parallax on the hero (`DeviceTilt.kt:32`, `FeaturedHero.kt:108`): AGENTS.md mentions "hero parallax" but not CoreMotion tilt specifically; confirm iOS ports it (CMMotionManager) or drops it.
- Home top-bar fill-on-scroll (`HomeScreen.kt:164`): AGENTS.md says replace with `.scrollEdgeEffectStyle(.soft)`, i.e. intentionally different; reviewers should not expect a fill.
- Shared-element search header and avatar transitions (`HomeScreen.kt:360`, `HomeScreen.kt:408`): Android-only shared transition; iOS equivalent not specified.
- Tablet ‹ › row paging buttons (`HomeScreen.kt:455`, `RowPageButtons`) and wide-layout width math (`HomeScreen.kt:172`): not covered in AGENTS.md for iPad.
- "Add to library" has no AppRoute need, but sign-in snackbar (`HomeScreen.kt:132`) maps to `account.requestSignIn()` + toast; confirm copy "Sign in to add games to your library" is preserved.
## leaderboards (`feature/leaderboards`)

No analytics events are fired anywhere in this module (grep for analytics/posthog: none).

### Rankings tab (`LeaderboardsScreen`, tab `AppTab.ranking`)
- [x] Top bar (56dp): Hydra logo left (34x30, muted, no a11y label); right: Search icon (a11y `leaderboards_search` "Search") -> `AppRoute.search`; shares the search-header shared-element transition (`sharesSearchHeader = true`) — `LeaderboardsScreen.kt:109`, `BoardUi.kt:141`
  ↳ iOS: `HydraTopBarLogo` sits in the toolbar, above the large "Rankings" title; Search is a toolbar button (→ `AppRoute.search`) that opens with a normal push, without Android's `sharesSearchHeader`.
- [x] Bell icon only when signed in (a11y `leaderboards_notifications` "Notifications"; with badge>0 a11y plural `leaderboards_notifications_unread` "Notifications, %d unread") -> `AppRoute.notifications`; CountBadge shows min(count, 99) — `BoardUi.kt:169-186`
- [x] Count badge at large text: `CountBadge` text grows with the font scale up to 1.3× (11 to 14.3) and then stops; the pill is at least 18 tall and wide and wraps its text, so the number is never clipped and the badge grows by at most a few points, leaving the bell visible. Pixel-identical at the default size (`Chips.kt` `CountBadge`, `AdaptiveLayout.kt` `LARGE_TEXT_SCALE`)
  ↳ iOS: `CountBadge` scales 11pt with `caption2` and caps it at 11 × `AdaptiveLayout.largeTextScale`. The bell is `HydraTopBarButton` (same name as Android's), with the badge's top-trailing corner 6pt right of and 6pt above the 24pt icon box, as on Android, and the same a11y label. The glyph keeps one size at any text size, like Android's 24dp icon, and a long press at the accessibility sizes shows the large content viewer, as system bar items do. The badge has to sit above the glass, because the toolbar's shared glass renders anything inside it with a lightening blend, so the bell is its own glass circle instead of sharing a pill with search. Same on Home.
- [x] My avatar after the bell, signed in and `me` loaded, on the Rankings root only (a11y `leaderboards_your_profile` "Your profile") -> your profile — `BoardUi.kt:166`, `LeaderboardsScreen.kt:120`
  ↳ iOS: the shared `MyAvatarToolbarItem`, as on Home, Library and Friends.
- [x] Header: title `leaderboards_title` "Rankings" (bold headlineMedium, heading trait), with `leaderboards_resets_in` "Resets in %1$s" under it (labelMedium, `Body`, left aligned, not clickable); Rankings has no period switch — `LeaderboardsScreen.kt` `RankingsHeader`
  ↳ iOS: the title is the large `.navigationTitle("Rankings")` (header trait from the system) and "Resets in …" is its `.navigationSubtitle` (accepted deviation).
- [x] ⚠︎ Countdown format: days>0 -> `leaderboards_countdown_days` "%1$d d %2$d h"; else hours>0 -> `leaderboards_duration_hours_minutes` "%1$,d h %2$d min"; else `leaderboards_duration_minutes` "%1$d min"; negative clamps to 0 — `LeaderboardsScreen.kt:262-273`
- [x] ⚠︎ Week clock: ticks every 30s (`COUNTDOWN_TICK_MILLIS`); when now >= week end it calls retry (reload) with backoff 30s, doubling up to x16 capped 300s; backoff state resets when weekEnd changes — `BoardUi.kt:57-60,203-234`
- [x] ⚠︎ WeekRange: taken from the first board having weekStart+weekEnd; fallback = previous-or-same Monday 00:00 UTC + 7 days — `BoardLogic.kt:123-132`
- [x] Scope tab row (Friends / Global: `leaderboards_scope_friends` "Friends", `leaderboards_scope_global` "Global") only when signed in; signed out shows a divider only — `LeaderboardsScreen.kt:129-140`
- [x] ⚠︎ Rankings always loads and shows the week: a period saved by an earlier version is ignored. Only the scope is saved (`setScope` → `DisplayPreferences.leaderboardScope`); it comes from prefs when signed in, else forced Global — `LeaderboardsViewModel.kt`
- [x] ⚠︎ setScope is ignored when signed out — `LeaderboardsViewModel.kt:110`
- [x] ⚠︎ Session change (sign in/out) resets scope to saved scope (signed in) or Global, clears `me`, and fetches viewer (`repository.viewer()`) when signed in — `LeaderboardsViewModel.kt:69-76`
- [x] ⚠︎ Reload key = (features.enabled, signedIn, filters) distinct + manual retry counter; collectLatest cancels in-flight loads; each reload sets boards+games to Loading — `LeaderboardsViewModel.kt:77-101`
- [x] ⚠︎ Snapshots: the last good load (boards ready, and games ready when signed in) of each (signedIn, filters) pair shows again at once when switching back; under 5 minutes old it isn't reloaded, older it refreshes behind it and stays if the refresh fails; a retry skips snapshots — `LeaderboardsViewModel.kt`
- [x] Feature disabled (`features.enabled == false`) -> boards and games = Unavailable — `LeaderboardsViewModel.kt:83-86`
- [x] Load result mapping: success Ready, `LeaderboardUnavailableException` -> Unavailable, any other exception -> Failed, cancellation rethrown — `LeaderboardsViewModel.kt:130-138`
- [x] Loading: section title `leaderboards_overall` "Overall" + 4 skeleton rows (92dp, RowSurface) — `LeaderboardsScreen.kt:149-152`
- [x] Failed: empty state (trophy icon) `leaderboards_error_title` "Couldn't load this ranking" / `leaderboards_error_message` "Check your connection and try again." / button `leaderboards_retry` "Try again" -> reload — `BoardUi.kt:251-265`
- [x] Unavailable: empty state `leaderboards_unavailable_title` "Rankings aren't available" / `leaderboards_unavailable_message` "They're not turned on for your account right now." (no button) — `BoardUi.kt:252-257`
- [x] Overall section (Ready): rows for bundle.metrics that have a board (playtime, games, achievements, streak known ids; unknown ids use server label and no art) — `LeaderboardsScreen.kt:287`
- [x] Metric row: pixel icon 44dp (nearest-neighbour, `FilterQuality.None`) + diagonal dither background art per metric (angle -43deg, 2px/dp, 148dp length, left -7dp, rise 98dp, pivot 37.5/74dp) — `LeaderboardsScreen.kt:80-91,524-551`
- [x] Metric row title = `leaderboards_metric_playtime` "Playtime" / `_games` "Games played" / `_achievements` "Achievements" / `_streak` "Streak" / else server label; value text next to it = standing amount (achievements: `leaderboards_achievements_unlocked` "%1$s unlocked") — `BoardUi.kt:66-72`, `LeaderboardsScreen.kt:480-486`
- [x] Row right side: rank text (`#N` via locale integer format) or "–" when unranked, or `leaderboards_top_percent` "Top %1$d%%"; medal gradient text for ranks 1-3 (gold/silver/bronze shine stops); chevron-right — `LeaderboardsScreen.kt:431-444`, `BoardUi.kt:82,114-138`
- [x] ⚠︎ Top-percent shown only when scope=Global, standing is tied(gap==0 with rival), rank>3, total known and >= rank, and ceil(rank*100/total) <= 50 — `BoardLogic.kt:110-113`
- [x] Row tap -> `AppRoute.leaderboard(period:, scope:, metricId:)` (gameId nil) with the week and the currently selected scope as api values — `LeaderboardsNavigation.kt:31`
- [x] ⚠︎ Race line per row: rival avatars (rival + me, 16dp) and text: tied `leaderboards_race_tied` "Tied with %1$s"; leading `leaderboards_race_ahead` "Ahead of %1$s by %2$s"; behind `leaderboards_race_behind` "%1$s behind %2$s"; alone (total==1) `leaderboards_race_alone` "You're the only one here" — `LeaderboardsScreen.kt:448-468`
- [x] ⚠︎ Rival = player at rank-1, else rank+1 from {entries + me + viewer neighbors}; gap = abs of amounts; `leading` = rival is below me — `BoardLogic.kt:103-108`
- [x] ⚠︎ Gap units: achievements -> plural `leaderboards_achievements_count` "%1$s achievement(s)"; games -> plural `leaderboards_games_count`; duration -> hours/min; streak days -> plural `leaderboards_days` — `BoardUi.kt:88-101`
- [x] ⚠︎ "Closest race" row (smallest gap/amount ratio for metrics; smallest gap for games), excluding tied rows in Global scope, gets bold race text; row gets RowHighlight background only if closest AND tied — `LeaderboardsScreen.kt:289,301`, `BoardLogic.kt:115-121`
- [x] Unranked/signed-out text when no standing: signed in or no leader -> `unrankedText` ("Play a game to join this ranking" `leaderboards_unranked`; achievements "Unlock one to join this ranking" `leaderboards_unranked_achievements`; empty board "Nobody is here yet" `leaderboards_nobody_here` / "Nobody has one yet" `leaderboards_nobody_yet`); signed out with leader -> leader avatar + `leaderboards_race_leads` "%1$s leads" — `LeaderboardsScreen.kt:318-325,488-497`
- [x] Signed in and boards Ready: divider + section title `leaderboards_playtime_by_game` "Playtime by game"; Loading 2 skeleton rows (86dp); Failed/Unavailable -> same BoardFailure with retry — `LeaderboardsScreen.kt:337-346`
- [x] Games empty: `leaderboards_games_empty` "Play a game from your library for at least 5 minutes to join its ranking." — `LeaderboardsScreen.kt:347-355`
- [x] Game row: cover 44dp (coverUrl else heroUrl), title (max 2 lines), duration value, race line, rank/top%; tap -> `AppRoute.leaderboard(period:, scope:, metricId: "playtime", gameId:, title:, coverURL:)` (blank cover -> nil) — `LeaderboardsScreen.kt:359-374`, `LeaderboardsNavigation.kt:34-41`
- [x] "Your stats" row (signed in + boards Ready): divider, card `leaderboards_stats_title` "Your stats" / `leaderboards_stats_subtitle` "Streaks among friends and your activity" -> `AppRoute.leaderboardStats` — `LeaderboardsScreen.kt:155-160,499-522`
- [x] Signed out: footer text `leaderboards_signed_out_hint` "Sign in to see your position, your games and your friends' ranking." — `LeaderboardsScreen.kt:161-170`
- [x] List scrolls to top on re-tapping the Rankings tab (`ScrollToTopOnTabReselect`) — `LeaderboardsScreen.kt:106`
- [x] Duration text: <1h "N min", exact hours "N h", else "N h M min"; durations are minutes = round(seconds/60) with min 1 when value>0 — `BoardUi.kt:103-112`, `BoardLogic.kt:33-37`

### Board detail (`BoardScreen`, `AppRoute.leaderboard`)
- [x] Route params: period, scope (api strings; unknown -> Week/Global), metricId (default playtime), gameId?, title, coverUrl? — `LeaderboardsNavigation.kt:18-26`, `BoardViewModel.kt:55-57,189-199`
- [x] Top bar: back (a11y `leaderboards_back` "Back"), search -> `AppRoute.search`, bell+badge (signed in) -> `AppRoute.notifications` (no shared search header here) — `BoardScreen.kt:132-137`
- [x] ⚠︎ Signed-out forces scope to Global; period/scope changes here are NOT persisted (only changeable via empty-state buttons) — `BoardViewModel.kt:81-90,116-118`
  ↳ iOS: after process death a board comes back with its route's period and scope, as Android's does (`BoardViewModel` keeps changes in a `MutableStateFlow`, not `SavedStateHandle`); a guest's restored board is forced to Global as above.
- [x] ⚠︎ Reload on (enabled, signedIn, filters)/retry: extraRows reset to 0; global board -> `globalBoards(period, scope)`; game board -> `gameBoards(gameId, period, scope, 100)` (FULL_BOARD_SIZE=100) — `BoardViewModel.kt:93-110`, `Repositories.kt:473`
- [x] Week-period clock (30s tick / retry on rollover) runs when period==Week — `BoardScreen.kt:127-129`
- [ ] Hero: game -> blurred cover backdrop (scale 1.12, saturation 1.15, alpha 0.9, blur 14dp, align y -0.4; vertical shading stops 0.25/0.45/0.8, top fade 120dp; dot grid 16dp spacing r=1.1dp alpha 0.08) else plain dot grid alpha 0.055 + elliptical glow — `BoardScreen.kt:85-105,276-332`
  ↳ iOS: the cover backdrop matches (scale, saturation, alpha, blur, shading, 120 pt top fade). The dot grid (both heroes) and the plain hero's elliptical glow are dropped on purpose: decorative texture the product owner asked to keep out.
- [x] Hero text: title = game title or metric name; subtitle = span ("This week"/"All time"/"This week among friends" `leaderboards_week_friends`/"All time among friends" `leaderboards_all_friends`); for a game it is "<metricName> <span lowercased first char>" — `BoardScreen.kt:214-267`
- [x] Game hero is tappable (a11y click label `leaderboards_open_game` "Open game page") -> opens game via `navigateBackToGame` (pops if previous entry is the same game, else `AppRoute.game(gameId:)`) — `BoardScreen.kt:229-239`, `GameNavigation.kt:49-56`
- [x] Game hero shows 56dp cover with drop shadow — `BoardScreen.kt:243-253`
- [x] Hero timeline slot: Loading -> 202dp placeholder; no board/empty entries -> nothing; me ranked -> `BoardTimeline`; signed in but unranked -> `unrankedText(... oneGame = game != null)` ("Play this game to join its ranking" `leaderboards_unranked_game` for game boards) — `BoardScreen.kt:143-161`
- [x] Loading: 5 skeleton rows (56dp) — `BoardScreen.kt:163`
- [x] Failed/Unavailable -> same BoardFailure (retry) — `BoardScreen.kt:164`
- [x] Ready but metric/board missing -> `leaderboards_games_none_title` "No ranking for this game" / `leaderboards_games_none_message` "This game doesn't have a ranking yet." — `BoardScreen.kt:166-171`
- [x] ⚠︎ If requested metricId not in bundle, falls back to the first metric — `BoardScreen.kt:123`
- [x] ⚠︎ Empty board = entries empty OR (scope Friends and no entries other than me) — `BoardScreen.kt:172`
- [x] Empty variants (icon trophy): friends+game: "No friends in this ranking" `leaderboards_empty_game_friends_title` / "When a friend plays this game, they show up here so you can compare your ranks." + button `leaderboards_see_global` "See global ranking" -> setScope(Global) — `BoardScreen.kt:481-486`
- [x] friends (no game): "None of your friends are here yet" `leaderboards_empty_friends_title` / "Friends show up once they play through Hydra." + `leaderboards_find_friends` "Find friends" -> pop to tabs and select Friends tab (`AppTab.friends`) — `BoardScreen.kt:487-492`, `HydraApp.kt:304-306`
  ↳ iOS: `selectTab(.friends)` without popping the board (per-tab stacks; accepted).
- [x] Week: "No one played this week yet" `leaderboards_empty_week_title` / "Rankings fill up as people play through Hydra." + `leaderboards_see_all_time` "See all time" -> setPeriod(AllTime) — `BoardScreen.kt:493-498`
- [x] All-time game: "No one on this ranking yet" `leaderboards_empty_all_title` / "Nobody has scored on this ranking so far. Open the game page and play to be the first." + `leaderboards_open_game` -> game — `BoardScreen.kt:499-504`
- [x] All-time metric: same title / "Nobody has scored on this metric so far. Open your library and start playing to be the first." + `leaderboards_go_to_library` "Go to library" -> pop to tabs and select Library (`AppTab.library`) — `BoardScreen.kt:505-510`, `HydraApp.kt:307-309`
  ↳ iOS: `selectTab(.library)` without popping the board (per-tab stacks; accepted).
- [x] Ranking list: heading `leaderboards_ranking` "Ranking"; `players` = entries + me (from viewer standing) + viewer neighbors, distinct by user id, sorted by rank — `BoardScreen.kt:345-353`, `BoardLogic.kt:39-46`
- [x] ⚠︎ Visible rows: first N (10 if unranked; 5 if my rank <=3; 3 otherwise) + extra, PLUS always rows within rank +-1 of mine; "Load more" (`leaderboards_load_more`, outline, 40dp) adds 10 (BOARD_STEP) each tap, shown while shown < players — `BoardLogic.kt:18-23,52-59`, `BoardScreen.kt:368-379`
- [x] ⚠︎ Rank gap marker (RankGapMarker) between rows when rank jumps by more than 1 — `BoardScreen.kt:357`
- [x] Player row: rank pill overlapping top-left (medal gradient for 1-3, `#N`), 32dp avatar, display name (1 line; 2 when large text), YouChip for viewer, 3dp share bar (value/best, clamped 0..1; viewer bar alpha .85 vs .45), value right-aligned (min 56dp; stacked under bar on large text); viewer row highlighted — `BoardScreen.kt:383-467`
- [x] Player row tap -> `AppRoute.profile(userId:, displayName:, avatarURL:)`; a11y state = rank text — `BoardScreen.kt:188,412-413`
- [x] ⚠︎ Long-press a row (not mine) opens report sheet only if `features.reports && signedIn && me != null` — `BoardScreen.kt:189-190,364`
  ↳ iOS: the long-press is the row's context menu with one item, "Report for cheating" (VoiceOver reaches it through the actions rotor); rows that can't be reported have no menu.
- [x] Metric value text: duration / plural days (streak, `leaderboards_days`) / plural games / plain integer — `BoardUi.kt:84-93`
- [x] Board Reload on ranked user: me must come from `repository.viewer()`; without `me` the viewer is not highlighted/timeline absent — `BoardScreen.kt:125-126`

### Board timeline (hero of Board detail)
- [x] Horizontal scrolling row: [edge "N people ahead"] -- up to 3 players ahead -- ME -- up to 3 behind -- [edge "N people behind"]; ahead = ranks mine-3..mine (excluding me), behind = mine+1..mine+3 — `BoardLogic.kt:61-86`, `BoardTimeline.kt:104-166`
- [x] Edge node counts: aheadCount = firstAhead.rank-1; behindCount = max(total - lastBehind.rank, 0) (total = global total, or entries.size for friends); shown only if >0; label `leaderboards_people_ahead` "people ahead" / `leaderboards_people_behind` "people behind"; up to 3 faces (19dp, alpha .55/.75/.55, overlapped -9dp) or friends icon if none; dashed outline 60dp box — `BoardTimeline.kt:224-262`, `BoardLogic.kt:48,83-84`
- [x] Gap chips between nodes: `abs(amount(player)-amount(me))` as metric amount, or `leaderboards_tied` "Tied" when 0; nearest neighbors emphasized (ahead red #FF6B81, behind green #4ADE80, 16% alpha bg vs 8%), shifted +-9dp — `BoardTimeline.kt:75-85,226-246`
- [x] Connector lines: quiet solid, dashed toward edges, tinted 50% near ahead/behind — `BoardTimeline.kt:80-85,264-290`
- [x] ⚠︎ Initial scroll offset centres ME; side padding >= 24dp; scroll position saved across config change; edge fade 28dp on both sides — `BoardTimeline.kt:104-125`
- [x] Node sizes: player 96dp, link 64dp, edge 104dp, avatar area 104dp; widths scale with font scale (14sp/14dp) — `BoardTimeline.kt:62-72,104-110`
- [ ] Player node: 60dp avatar (viewer: 84dp avatar in 3dp muted ring + glow + "You" chip), name (15sp, 1 line), value, rank text (medal gradient for 1-3); tap -> `AppRoute.profile(...)` (includes me) — `BoardTimeline.kt:170-250`
  ↳ iOS: everything but the viewer's soft muted glow (two 6 % / 14 % halos); dropped with the hero glow, same reason.

### Report cheater sheet (Board detail, long-press)
- [x] Bottom sheet title `leaderboards_report_title` "Report for cheating"; card with avatar 40dp, name, and `leaderboards_report_context` "%1$s · %2$s · #%3$d · %4$s" (metric, period label, rank, value) — `ReportSheet.kt:69-88`
- [x] Message `leaderboards_report_message` "%1$s will be reported for cheating on this ranking (#%2$d, %3$s). A moderator will review it." — `ReportSheet.kt:89-93`
- [x] Details field: label `leaderboards_report_details` "Details (optional)", placeholder `leaderboards_report_placeholder` "What looks wrong about this record?", sentence capitalization, 3-6 lines, hard cap 255 chars (`take(255)`), counter "n/255", text saved across rotation — `ReportSheet.kt:46,58,94-125`
- [x] Buttons: `leaderboards_report_cancel` "Cancel" (outline) -> dismiss; `leaderboards_report_submit` "Report" (flag icon) -> `report(entry, context(metricId, period, scope, gameId), details)` then closes the sheet immediately — `ReportSheet.kt:126-139`, `BoardScreen.kt:198-210`
  ↳ iOS: Cancel and Report (flag) sit in the sheet's toolbar (cancellation / confirmation placements), the iOS form-sheet layout.
- [x] ⚠︎ Result snackbar via global snackbar host: Sent `leaderboards_report_sent` "Report sent. Thanks for keeping rankings fair."; RateLimited `leaderboards_report_rate_limited` "You've sent too many reports. Try again later."; Failed `leaderboards_report_failed` "Couldn't send the report." (buffered channel; outcome delivered even if sheet closed) — `ReportSheet.kt:144-161`, `BoardViewModel.kt:71-72,124-128`

### Your stats (`LeaderboardStatsScreen`, `AppRoute.leaderboardStats`)
- [x] Top app bar title `leaderboards_stats_title` "Your stats" with back (`leaderboards_back`) — `LeaderboardStats.kt:88`
- [x] Loads on init and on retry: viewer, playActivity, friendStreaks in parallel; retry cancels the previous job and resets states (keeps `me`) — `LeaderboardStatsViewModel.kt:34-52`
- [x] Streaks card: title `leaderboards_streaks_title` "Streaks among friends"; Loading 3 skeletons (72dp); Failed/Unavailable -> BoardFailure (retry reloads both cards) — `LeaderboardStats.kt:94-103`
- [x] ⚠︎ Streaks list excludes me (`user.id != me.id`) — `LeaderboardStats.kt:100`
- [x] Streaks empty: `leaderboards_streaks_empty` "No friend is on a streak right now. A day counts after 15 minutes of play." + outline button `leaderboards_find_friends` "Find friends" (full width) -> pop to tabs, select Friends (`AppTab.friends`) — `LeaderboardStats.kt:132-141`
  ↳ iOS: `selectTab(.friends)` without popping (per-tab stacks; accepted).
- [x] Streak rows 72dp: banner background with horizontal black gradient, avatar 40dp with presence (online/offline, ring #121212), name, `leaderboards_online` "Online"/`leaderboards_offline` "Offline", plural days (`leaderboards_days` "%d day(s)"); tap -> `AppRoute.profile(...)` — `LeaderboardStats.kt:159-190`
- [x] ⚠︎ Paging: 5 shown (STREAKS_PAGE), "Show more" (`leaderboards_show_more`, outline, full width) adds 5; count saved across rotation — `LeaderboardStats.kt:67,143-155`
- [x] Activity card: Loading 180dp skeleton; failure -> BoardFailure; header `leaderboards_activity_title` "Activity" + "Current N day(s)" (`leaderboards_activity_current`, plural `leaderboards_days_word`) + "Best N days" (`leaderboards_activity_best`) — `LeaderboardStats.kt:104-111,193-199,239-246`
- [x] ⚠︎ Heatmap: columns = floor((width - 30dp label - 6dp)/(12+6dp)) clamped 1..53; weeks end at the current UTC week (Monday start), cells 12dp gap 6dp; future days not drawn; everything uses UTC "today" — `LeaderboardStats.kt:200-231,68,74-76`
- [x] Heat levels by seconds: 0 -> level0, <1h -> 1, <3h -> 2, else 3 (colors 0x0FFFFFFF, 0x4722C7EE, 0x9E6A8CFF, 0xFFC98DFF) — `LeaderboardStats.kt:77,357-362`
- [x] Month labels at the first column of each month, dropping labels closer than 3 columns to the next; day labels only for Mon, Wed, Fri (index 0,2,4) — `LeaderboardStats.kt:248-296`
- [x] Tap a cell selects that day (1dp muted border); default selected = today — `LeaderboardStats.kt:202,224-225`
- [x] Legend: total text (`leaderboards_activity_total` "%1$s in %2$s": minutes under 1h else whole hours, plus plural days played in the visible range) or `leaderboards_activity_empty` "No activity in this period"; "Less" `leaderboards_activity_less` + 4 swatches + "More" `leaderboards_activity_more` — `LeaderboardStats.kt:298-325`
- [x] Selected-day readout: date label "Today" `leaderboards_activity_today` / "Yesterday" `leaderboards_activity_yesterday` / `EEE, d MMM`; played text "Didn't play" `leaderboards_activity_no_play` or minutes (min 1)/hours/h+min; plus games list joined ", "; parts joined " · " — `LeaderboardStats.kt:327-354`

### Possible gaps (no iOS equivalent planned)
none found

---

## notifications (`feature/notifications`)

No analytics events fired in this module. Page size `NOTIFICATION_PAGE_SIZE = 20` (`Repositories.kt:536`).

### Notifications screen (`NotificationsScreen`, `AppRoute.notifications`)
- [x] Top app bar title `notifications_title` "Notifications" + back (a11y `notifications_back` "Back") — `NotificationsScreen.kt:117-129`
  ↳ iOS: inline navigation title; Back is the system back button (VoiceOver "Back").
- [x] ⚠︎ "Mark all as read" action (check-circle, a11y `notifications_mark_all_read`) visible only if any loaded item is unread OR `unreadCount > 0` — `NotificationsScreen.kt:131-141`
- [x] "More options" (`notifications_more`) menu visible only when list non-empty; single item `notifications_clear_all` "Clear all" (trash icon, error colour) -> confirm dialog — `NotificationsScreen.kt:142-165`
  ↳ iOS: a toolbar `Menu` (label "More options"); Clear all is a destructive item, so it draws red.
- [x] Clear confirmation dialog: title `notifications_clear_title` "Clear all notifications?" / text `notifications_clear_text` "Every notification will be removed. This can't be undone." / confirm `notifications_clear_all` "Clear all" (error colour) / dismiss `notifications_cancel` "Cancel"; dialog state survives rotation — `NotificationsScreen.kt:87,244-263`
  ↳ iOS: a system `.alert` with Cancel and a destructive Clear all; `@State` survives rotation. `-HydraOpen notifications.clear` opens it.
- [x] Tab row: `notifications_tab_all` "All" | `notifications_tab_unread` "Unread" with count badge when unreadCount > 0; selecting calls setUnreadOnly — `NotificationsScreen.kt:168-175`
- [x] ⚠︎ setUnreadOnly: no-op if unchanged; otherwise clears list, nextSkip=0, reloads (spinner) — `NotificationsViewModel.kt:88-92`
- [x] Loading (list empty + loading): centred spinner — `NotificationsScreen.kt:178-180`
- [x] Failed (list empty + failed): info icon, `notifications_error_title` "Couldn't load notifications" / `notifications_error_message` "Check your connection and try again." / outline button `notifications_retry` "Retry" (sync icon) -> reload — `NotificationsScreen.kt:181-194`
- [x] Empty: bell icon, `notifications_empty_title` "You're all caught up" + message `notifications_empty_message` "Friend requests, badges, review replies and likes show up here." (All tab) or `notifications_empty_unread` "No notifications match this filter." (Unread tab) — `NotificationsScreen.kt:195-199`
- [x] Pull to refresh on the list; ignored if already refreshing or loading; refreshing flag clears when the reload job completes — `NotificationsScreen.kt:200-203`, `NotificationsViewModel.kt:116-121`
- [x] ⚠︎ Reload keeps existing list on failure: if page fails and list non-empty -> keep list, snackbar `notifications_refresh_failed` "Couldn't refresh notifications" (event RefreshFailed); if list empty -> failed state — `NotificationsViewModel.kt:94-113`
- [x] After each successful reload/refreshTop: `notificationsRepository.refreshCount()` (updates unread badge); reload also calls `friendsRepository.refreshRequests()` — `NotificationsViewModel.kt:97,112,128,143`
- [x] ⚠︎ Live updates: on `notificationsRepository.changes` (push/websocket) -> `refreshTop`: if loaded <= 20 items do a full reload; else fetch page 0, prepend only new ids, update existing items in place, keep nextSkip + fresh.size, and ignore if unreadOnly changed meanwhile — `NotificationsViewModel.kt:85,123-145`
  ↳ iOS: also runs `refreshTop` when the screen comes back from being covered, because `changes` (and the unread and friend streams) are followed only while it's on screen. A page still loading when it is covered is dropped, and the screen loads it again on return (accepted).
- [x] ⚠︎ Live updates: a `friendRequest` socket event also refreshes the unread count and fires `notificationsRepository.changes`, because the server deletes the notification of a cancelled request without sending a `notification` event — `NetworkChatRepository.kt` (`handle`)
- [x] Infinite paging: footer shown while `nextSkip != null`; spinner footer triggers `loadMore()` (LaunchedEffect keyed on list size); skip guard: no-op if loading, list empty or nextSkip null; results appended with distinct-by-id — `NotificationsScreen.kt:215-237`, `NotificationsViewModel.kt:147-167`
- [x] Load-more failure: footer replaced by text `notifications_load_more_failed` "Couldn't load more notifications" + text button `notifications_retry` "Retry" -> loadMore — `NotificationsScreen.kt:217-229`
- [x] Row layout: 40dp picture, text (max 3 lines; read: normal weight + body colour, unread: semi-bold + muted colour), relative time (`formatRelativeTime`, shown only if createdAt > 0), trailing dismiss X (a11y `notifications_dismiss` "Dismiss") — `NotificationsScreen.kt:268-328`
  ↳ iOS: the trailing X is a trailing swipe action (a full swipe dismisses at once, with no confirmation, as the X did) plus a context-menu "Dismiss". VoiceOver lists both as actions (accepted deviation). The row text is one VoiceOver button, and Accept and Refuse stay separate buttons. The icon tile stays at 20 pt in 40 pt under Dynamic Type, like Android's dp.
- [x] Unread row: SurfaceLow background + 3dp brand-teal left edge bar; read row plain background — `NotificationsScreen.kt:281-282,331`
- [x] Picture: friend-request kinds -> user avatar; else `pictureUrl` image (8dp radius) if present; else tile with per-kind icon (UserPlus, Trophy, ThumbsUp, Message, Heart, Hydra logo (cloud gift), AlertTriangle (RA sync failed/credentials invalid), CheckCircle (RA restored), Bell (other)) — `NotificationsScreen.kt:333-371`
- [x] Row tap: `open(notification)` (mark read) then navigate to target; navigation fails silently (returns false) when no target data — `NotificationsScreen.kt:102-114`, `NotificationTargets.kt:32-67`
- [x] ⚠︎ Optimistic mark read: item flips to read immediately; on repo failure it reverts (and skip is restored); on success in Unread tab the item is removed, total-1, and if the list becomes empty while nextSkip != null -> reload; in Unread tab nextSkip shifts -1 immediately (rolled back +1 on failure only if still unreadOnly) — `NotificationsViewModel.kt:169-195`
- [x] Tapping an already-read notification does not call markRead — `NotificationsViewModel.kt:170`
- [x] ⚠︎ Mark all read: optimistic (all items read); on success in Unread tab removes the previously unread items and sets nextSkip=null; snackbar `notifications_all_read` "All notifications marked as read"; on failure revert only those ids and snackbar `notifications_action_failed` "Couldn't do that. Try again." — `NotificationsViewModel.kt:197-211`
- [x] ⚠︎ Delete (X): optimistic remove, total-1, nextSkip-1 (>=0); no confirmation; on failure re-insert at the original index (if not already present), total+1, nextSkip+1, snackbar `notifications_action_failed`; repo call passes `wasUnread` so the unread count adjusts — `NotificationsViewModel.kt:213-239`
  ↳ iOS: started by swipe or the context menu (see Row layout).
- [x] ⚠︎ Clear all: cancels in-flight page job, optimistic empty list, nextSkip=null; success -> snackbar `notifications_cleared` "Notifications cleared"; failure -> reload + snackbar `notifications_action_failed` — `NotificationsViewModel.kt:241-252`
- [x] Snackbars shown through the global snackbar host (`LocalSnackbarHostState`) — `NotificationsScreen.kt:85-99`

### Friend-request notifications (inline actions)
- [x] Status by `requestStatus`: answeredRequests[id] (true -> Accepted, false -> Refused) takes precedence; else sender id in pending received requests -> Pending (Accept/Refuse buttons); else sender in friends -> Accepted; else Answered — `NotificationsViewModel.kt:40-48`
- [x] Pending: buttons `notifications_accept` "Accept" (filled, 34dp) and `notifications_refuse` "Refuse" (outline, 34dp) — `NotificationsScreen.kt:300-312`
  ↳ iOS: `.hydraButton(.primary/.outline, size: .small)`; the buttons stack when they don't fit side by side (Dynamic Type).
- [x] Status labels: `notifications_request_accepted` "Friend request accepted", `notifications_request_refused` "Friend request refused", `notifications_request_answered` "Friend request already answered" — `NotificationsScreen.kt:313-315`
- [x] ⚠︎ answerRequest: ignored if id already in answeredRequests; optimistic status; success -> `open(notification)` (marks read) + snackbar `notifications_request_accepted`/`notifications_request_refused` (same copy as status labels); failure -> removes optimistic status, snackbar `notifications_action_failed` — `NotificationsViewModel.kt:254-268`
- [x] Pending/friend sets combine live from `friendsRepository.requests` (direction Received) and `friends`; unread count from `notificationsRepository.unreadCount` — `NotificationsViewModel.kt:62-73`

### Notification text and navigation targets (`NotificationTargets.kt`)
- [x] FriendRequestReceived `notifications_friend_request_received` "%1$s sent you a friend request" -> `AppRoute.profile(userId:...)` (sender) — `NotificationTargets.kt:10,48`
- [x] FriendRequestAccepted `notifications_friend_request_accepted` "%1$s accepted your friend request" -> `AppRoute.profile` (user) — `NotificationTargets.kt:11,49`
- [x] BadgeReceived `notifications_badge_received` "You earned a new badge: %1$s" -> my profile (`AppRoute.profile(userId: "self")`; Android passes `ProfileRepository.SELF`) — `NotificationTargets.kt:12,53`, `HydraApp.kt:178`
  ↳ iOS: `AppRoute.profile(userId: ProfileRepositoryConstants.selfId)`, which is "me", the same as Android's `ProfileRepository.SELF`.
- [x] ReviewUpvoted plural `notifications_review_upvoted` ("Your review of %2$s got an upvote" / "...got %1$d upvotes") -> `AppRoute.reviewThread(gameId:, reviewId:)` — `NotificationTargets.kt:13,50`
- [x] ReviewReplied `notifications_review_replied` "%1$s replied to your review of %2$s" -> `AppRoute.reviewThread` — `NotificationTargets.kt:14,51`
- [x] ReplyUpvoted plural `notifications_reply_upvoted` ("Your reply on %2$s got an upvote" / "...got %1$d upvotes") -> `AppRoute.reviewThread` — `NotificationTargets.kt:15,52`
- [x] SouvenirLiked plural `notifications_souvenir_liked` ("Someone liked your souvenir of %2$s" / "%1$d people liked your souvenir of %2$s"; name = achievementName ?: gameTitle) -> `AppRoute.profile(userId: owner, souvenirId: souvenir)`; if owner or souvenir missing -> my profile — `NotificationTargets.kt:16-21,54-58`, `HydraApp.kt:179`
- [x] ScreenshotLiked plural `notifications_screenshot_liked` ("Someone liked your screenshot" / "%1$d people liked your screenshot") -> `AppRoute.screenshot(ownerId:, screenshotId:, browse: [])`; no target -> nothing happens — `NotificationTargets.kt:22,60`
- [x] ScreenshotCommented `notifications_screenshot_commented` "%1$s commented on your screenshot" -> `AppRoute.screenshot` (empty browse list) — `NotificationTargets.kt:23,61`
- [x] ScreenshotCommentUpvoted plural `notifications_screenshot_comment_upvoted` ("Your comment got an upvote" / "...%1$d upvotes") -> `AppRoute.screenshot` — `NotificationTargets.kt:24,62`
- [x] CloudGiftReceived plural `notifications_cloud_gift` ("%1$s gifted you %2$d month of Hydra Cloud" / "...months...") -> `AppRoute.cloudGift(giftId:)`; no giftId -> nothing — `NotificationTargets.kt:25,63`
- [x] RetroAchievementsSyncFailed `notifications_ra_sync_failed` "Couldn't sync RetroAchievements for %1$s" -> `AppRoute.game(gameId:)`; no gameId -> nothing — `NotificationTargets.kt:26,59`
- [x] RetroAchievementsCredentialsInvalid `notifications_ra_credentials_invalid` "Your RetroAchievements login stopped working. Reconnect it on desktop." (no target; still marks read) — `NotificationTargets.kt:27`
- [x] RetroAchievementsCredentialsRestored `notifications_ra_credentials_restored` "Your RetroAchievements connection works again" (no target) — `NotificationTargets.kt:28`
- [x] Other `notifications_other` "You have a new notification" (no target) — `NotificationTargets.kt:29`
- [x] ⚠︎ `openNotificationTarget` returns Boolean (handled or not) used by push-tap handling: if a push tap isn't handled it falls back to `AppRoute.notifications` — `NotificationTargets.kt:32-67`, `PushEffects.kt:60`
  ↳ iOS: `notificationRoute(for:)` returns `AppRoute?`. Push taps (`PushTarget.route(for:)`) fall back to `.notifications` on nil, and `everyKindRoutesAsAndroid` checks every kind.

### Possible gaps (no iOS equivalent planned)
- Push notification tap routing (`PushNavigationEffect` opens target via `openNotificationTarget`, falls back to the notifications list) — `PushEffects.kt:60`. ios/AGENTS.md only says "Push goes through APNs directly"; no route/tap-handling spec; verify iOS wires push taps to the same targets.
- Unread bell badge count in top bars of Rankings/Board (`notificationsBadge`) is an app-level value, not in this module — `LeaderboardsScreen.kt:100`, `HydraApp.kt:258,279,312`; verify AppModel supplies it.
- `AppRoute.leaderboard` has `coverURL` but `title`/`coverURL` blank-to-nil normalisation (`coverUrl?.ifBlank { null }`) is only in Android's nav helper — `LeaderboardsNavigation.kt:41`; iOS callers must replicate.
- Android-only: dynamic font-scale layouts (`isLargeText` > 1.3 stacking, pill overflow compensation) — `BoardUi.kt:125`, `BoardScreen.kt:391-392`; iOS would need Dynamic Type equivalents, none specified in AGENTS.md.
- Android-only: blur backdrop gated to API >= 31 (`Build.VERSION_CODES.S`), no blur below — `BoardScreen.kt:278`; irrelevant on iOS 26 (always available).
- Shared-element search header transition (`sharedSearchHeader`) on the Rankings tab — `BoardUi.kt:164`; left out on purpose, see the shared avatar line in core/ui.
## screenshots (`feature/screenshots`)

Files: `GameScreenshotsScreen.kt`, `GameScreenshotsViewModel.kt`, `ScreenshotScreen.kt`, `ScreenshotViewModel.kt`, `ScreenshotSheets.kt`, `ScreenshotExport.kt`, `navigation/ScreenshotsNavigation.kt`. No analytics events, no haptics in this module.

### Routes and navigation
- [x] `AppRoute.gameScreenshots(gameId:title:mine:)` = `GameScreenshotsRoute`; `AppRoute.screenshot(ownerId:screenshotId:browse:)` = `ScreenshotRoute` — `ScreenshotsNavigation.kt:22-26`
- [x] ⚠︎ `browse` is a list of `"ownerId/screenshotId"` keys, trimmed to a window of ±50 around the opened item; if the opened item is not in the list, browse becomes empty (no prev/next) — `ScreenshotsNavigation.kt:28-42`
- [x] ⚠︎ Prev/next REPLACES the current screenshot entry (pop current inclusive, push new) so Back always returns to the list, not the previous screenshot — `ScreenshotsNavigation.kt:31-34`, `HydraApp.kt:370`
  ↳ iOS: paging happens inside one `ScreenshotScreen` (one route), so Back returns to the list as `popUpTo` does.
- [x] ⚠︎ Browse step transition: horizontal slide 400 ms, cubic-bezier(0.2,0,0,1), direction from index change (next slides in from the right, prev from the left); non-browse pushes use the normal transition — `ScreenshotsNavigation.kt:44-55,74-80`
- [x] Screenshot detail: owner row tap opens `AppRoute.profile(userId:...)` (owner UserSummary), commenter avatar/name opens `AppRoute.profile` of comment author — `ScreenshotScreen.kt:516,392,682`
- [x] Screenshot detail: game row tap opens `AppRoute.game(gameId:)` (plain push `navigateToGame`, not back-to-game) only when `game.gameId != null`; otherwise row is not clickable — `ScreenshotScreen.kt:524-528`, `HydraApp.kt:368`
- [x] Game screenshots list: card tap opens `AppRoute.screenshot(...)` with the browse list = currently shown items in display order (after spoiler filter / day grouping) — `GameScreenshotsScreen.kt:229-237`

### Game screenshots list (`GameScreenshotsRoute`)
- [x] Top bar title "Screenshots" (`screenshots_title`), subtitle = game title from route, back arrow (a11y "Back" `screenshots_back`) — `GameScreenshotsScreen.kt:133-147`
- [x] Two tabs: "My Screenshots" (`screenshots_tab_mine`), "Community Screenshots" (`screenshots_tab_community`); default tab Community unless route `mine=true` — `GameScreenshotsScreen.kt:148-155`, `GameScreenshotsViewModel.kt:58-63`
- [x] ⚠︎ Initial load only for the starting tab; the other tab loads lazily on first select if `!loaded && !loading` — `GameScreenshotsViewModel.kt:92-106`
- [x] Pull to refresh on active tab; ignored if already refreshing or feed loading; keeps current items visible while reloading — `GameScreenshotsViewModel.kt:132-139`, `GameScreenshotsScreen.kt:156-160`
- [x] Infinite scroll: load more when last visible index >= totalItems - 3, not while hidden/loading/failed, only if `nextCursor != null` — `GameScreenshotsScreen.kt:121-130`, `GameScreenshotsViewModel.kt:116-122`
- [x] Community toolbar (hidden when community is hidden): chips "Recent" (clock/history icon) and "Top" (filled star) (`screenshots_sort_recent/top`), plus "Hide spoilers" checkbox (`screenshots_hide_spoilers`) — `GameScreenshotsScreen.kt:167-202`
- [x] ⚠︎ Changing sort refetches from the start (reset); selecting the already-selected sort is a no-op — `GameScreenshotsViewModel.kt:108-112`
- [x] ⚠︎ "Hide spoilers" defaults ON, applies only to Community tab, filters client-side (`isSpoiler`); Mine tab always shows spoilers — `GameScreenshotsViewModel.kt:43`, `GameScreenshotsScreen.kt:116-120`
- [x] All loaded items are spoilers + filter on: footer text "Every screenshot loaded so far is marked as a spoiler" (`screenshots_all_spoilers`) — `GameScreenshotsScreen.kt:283-287`
- [x] ⚠︎ Community hidden state when user pref `hideCommunityScreenshots` is on and not overridden: empty state (eye-off) "Community screenshots are hidden" / "You have disabled community screenshots in settings." (`screenshots_community_hidden[_message]`) with outline button "Proceed anyway" (`screenshots_community_show_anyway`); override is per-screen-instance (saveable), no toolbar, no paging while hidden — `GameScreenshotsScreen.kt:112-114,211-226`
- [x] Mine tab signed out: sign-in prompt (image icon) "Sign in to see your screenshots" / "Screenshots you publish from Hydra on your PC show up here." (`screenshots_mine_sign_in[_message]`) — `GameScreenshotsScreen.kt:203-210`
- [x] ⚠︎ Mine tab groups by capture day (sorted by `capturedAt` desc, device time zone) with headings "Today" / "Yesterday" (`screenshots_day_today/yesterday`) else full weekday+month+day (adds year when not current year), first letter capitalised; Community is a flat list — `GameScreenshotsScreen.kt:228-233,297-323`
- [x] Card: `ScreenshotCard` with comment count shown only if `features.comments`; author shown only on Community tab; like button — `GameScreenshotsScreen.kt:235-241`
- [x] Like from list: signed out -> sign-in snackbar "Sign in to like screenshots" (`screenshots_sign_in_to_like`); signed in -> optimistic toggle — `GameScreenshotsScreen.kt:240`
- [x] ⚠︎ Like rules: ignored when screenshot not approved (`isApproved`) or that id was liked less than 500 ms ago or its like is still in flight (`ActionCooldown`); likes floor at 0; on success server `likedByMe`/`likes` win (keep local likes when server omits); on failure roll back to pre-tap values and snackbar "Could not update your like" (`screenshots_like_failed`) — `GameScreenshotsViewModel.kt:141-156`, `GameScreenshotsScreen.kt:86-88`
- [x] Every like/edit is published to the shared repository (`repository.publish`) and incoming `repository.changes` are applied to both feeds (so edits/deletes/likes made on detail reflect in the list) — `GameScreenshotsViewModel.kt:94-96,182-192`
- [x] Footer states per feed: loading spinner (24 dp); failed -> empty state (wifi-off) "Could not load screenshots" / "Check your connection and try again." + "Try again" (`screenshots_list_failed`, `screenshots_load_failed_message`, `screenshots_retry`); loaded+empty -> (image) Mine: "No screenshots for this game yet" / "Take screenshots while playing in Hydra on your PC and publish them to see them here."; Community: "No community screenshots yet" / "No one has shared screenshots of this game yet." — `GameScreenshotsScreen.kt:257-290`
- [x] ⚠︎ Retry: reset only if never successfully loaded, otherwise just fetch next page and keep items shown — `GameScreenshotsViewModel.kt:124-130`
- [x] ⚠︎ Failed page does not clear existing items (`loaded` stays true unless it was a reset); duplicates across pages are removed by id — `GameScreenshotsViewModel.kt:202-214`
- [x] ⚠︎ Reset load cancels the in-flight job of that tab; each tab has its own job/cursor — `GameScreenshotsViewModel.kt:162-180`
- [x] Mine tab "Delete all published screenshots" danger button (trash icon, full width) shown only if `features.enabled && loaded && non-empty && !loading`; disabled while a delete runs (`deletingMine`) — `GameScreenshotsScreen.kt:244-256`
- [x] Delete-all confirm dialog: title "Delete published screenshots?", text "Your published screenshots of this game, with their likes and comments, will be deleted. This can't be undone.", confirm "Delete" (red), cancel "Cancel" (`screenshots_delete_all_title/text/confirm`, `screenshots_cancel`) — `GameScreenshotsScreen.kt:99-111`
- [x] ⚠︎ Delete-all result snackbars: Deleted -> plural "Deleted %d screenshot(s)" (`screenshots_deleted_count`) and Mine feed reloads from scratch; RateLimited -> "You've deleted screenshots too often, so nothing was deleted. Try again in a few minutes."; Failed -> "Your published screenshots weren't removed, so nothing was deleted. Try again." — `GameScreenshotsViewModel.kt:74-83`, `GameScreenshotsScreen.kt:89-98`
- [x] Screen shows feature flag gate: `features.enabled` (server feature) hides delete-all; `features.comments` gates comment UI everywhere — `GameScreenshotsScreen.kt:244`, `ScreenshotViewModel.kt:129`

### Screenshot detail (`ScreenshotRoute`)
- [x] Top bar: back arrow ("Back"); title = game title of the screenshot once loaded, empty while Loading, else "Screenshots" — `ScreenshotScreen.kt:167-183`
- [x] ⚠︎ Opens instantly from the repository cache if present (state Ready), then refreshes quietly in the background; a quiet refresh that errors keeps the cached content; a quiet result is dropped if state changed meanwhile (but still publishes current) — `ScreenshotViewModel.kt:117-182`
- [x] Loading: skeleton (16:9 media block + 4 text/pill blocks) still showing prev/next buttons and swipe — `ScreenshotScreen.kt:426-443`
- [x] Unavailable (not found): lock icon "This screenshot is no longer available" / "It may have been deleted, or its owner made it private." — `ScreenshotScreen.kt:194-198`
- [x] Withheld (`ContentWithheldException`, sensitive): eye-off "This screenshot isn't available on mobile" / "It's marked as sensitive. You can see it in Hydra on your PC." — `ScreenshotScreen.kt:199-203`, `ScreenshotViewModel.kt:163`
- [x] Error: wifi-off "Could not load the screenshot" / "Check your connection and try again." + outline "Try again" (sync icon) reloads with Loading state — `ScreenshotScreen.kt:204-217`
- [x] Media: large screenshot image; tap opens fullscreen zoom viewer (close label "Close") only if `imageUrl != null`; a11y description = description — `ScreenshotScreen.kt:365-374,415-423`
- [x] ⚠︎ Spoiler screenshots are covered until tapped (`rememberScreenshotReveal`, per-open state) — `ScreenshotScreen.kt:356`, `ScreenshotUi.kt:53`
- [x] Prev/next: scrim circle chevron buttons (36 dp, a11y "Previous"/"Next") overlaid left/right of media, shown only when a neighbor exists in `browse`; both open the neighbor via replace — `ScreenshotScreen.kt:190-191,446-494`
- [x] ⚠︎ Horizontal swipe on media: accumulated drag > 64 dp right = previous, < -64 dp left = next (evaluated on drag end) — `ScreenshotScreen.kt:453-468`
  ↳ iOS: a UIKit pan (`BrowseSwipe`) that begins only sideways and towards a screenshot that exists, so a right swipe on the first one is left to the back swipe; once it begins it cancels the image's tap, so a swipe never opens the full-screen viewer. The page then slides in with Android's 400 ms curve, as the arrows do
- [x] Details block: description (semibold, if any); owner-only warning "Only you can see this description" (`screenshots_description_hidden`) when `descriptionHiddenFromOthers` — `ScreenshotScreen.kt:508-513`
- [x] Owner avatar (20 dp) + display name, "·", game icon (18 dp) + game title (ellipsis, 1 line) — `ScreenshotScreen.kt:514-541`
- [x] "Taken on %s" with medium date + short time (`screenshots_taken_on`); owner also sees a visibility tag: Everyone (globe) / Friends only (friends icon) / Only me (lock) — `ScreenshotScreen.kt:542-549,562-579`
- [x] Like pill: heart / filled heart + count, selected styling when liked, disabled if screenshot not approved — `ScreenshotScreen.kt:550-558`
- [x] Spacing: details column 10pt apart with 16/8 padding; owner and game rows lay out at their content height (20pt) with a 44pt hit area; like and vote pills 36pt inside Android's 48pt touch box; comments 8pt apart, row padding 8/8/8 and bottom 14 less the box inset, body 8pt under the banner, votes 12pt under the body less the inset; comment menu 40pt — `ScreenshotScreen.kt:391,499,576-577,672,728,765`
- [x] Like: signed out -> snackbar "Sign in to like screenshots"; else optimistic toggle with same rules as list (`ActionCooldown` per screenshot id, floor 0, rollback + "Could not update your like") — `ScreenshotScreen.kt:380`, `ScreenshotViewModel.kt:184-200`
- [x] Overflow menu (more-vertical, a11y "More options") hidden if it would be empty; items: Share (share icon) and "Save to device" (only when `canSaveToGallery`, API 29+) if `imageUrl != null && (owner || approved)`; owner: "Screenshot settings" + red "Delete screenshot"; non-owner: "Report screenshot" only when signed in and approved — `ScreenshotScreen.kt:285-332`
  ↳ iOS: "Save to device" shows when the app can add to Photos (`NSPhotoLibraryAddUsageDescription` present), the API 29 gate's counterpart.
- [x] ⚠︎ Export guard: one export at a time (`exporting`); download via HTTP with 15 s connect / 30 s read timeouts, 2xx only, aborts above 32 MiB; sniffs PNG/WEBP/else JPEG for extension/mime — `ScreenshotScreen.kt:141-164`, `ScreenshotExport.kt:22-53`
  ↳ iOS: one 30 s request timeout; the guard covers Save, and ShareLink's own sheet covers Share.
- [ ] Share: downloads image then opens system share sheet titled "Share" (`screenshots_share`), file named `screenshot-<id>.<ext>`, shared-cache files older than 24 h are purged on each share — `ScreenshotExport.kt:55-71`
  ↳ iOS: `ShareLink` with a `FileRepresentation`: the sheet opens at once and the image downloads when a destination is picked, so a failed download shows in the share sheet, not as a toast. Name `screenshot-<id>.<ext>` and the 24 h purge match.
- [ ] Save to device: writes `hydra-<id>.<ext>` into Pictures/Hydra (pending flag, deleted on failure); success snackbar "Saved to Pictures/Hydra" (`screenshots_saved_to_device`); any failure snackbar "Couldn't get the image. Try again." (`screenshots_export_failed`) — `ScreenshotExport.kt:73-92`, `ScreenshotScreen.kt:147-163`
  ↳ iOS: adds the image to Photos (add-only access asked on the first save, before downloading): "Saved to Photos"; access refused or restricted: "Allow Hydra to add photos in Settings to save screenshots."; any other failure: "Couldn't get the image. Try again."
- [x] Delete flow: confirm "Delete screenshot?" / "This screenshot, its likes and its comments will be removed. This can't be undone." / confirm "Delete screenshot" (red) / Cancel; success -> pop back AND snackbar "Screenshot deleted" shown on the app-level scope (survives the pop); failure -> "Could not delete the screenshot" — `ScreenshotScreen.kt:128-130,245-254`, `ScreenshotViewModel.kt:228-232`
- [x] Snackbars for events: "Screenshot reported", "You already reported this", "You have sent too many reports. Please try again later.", "Could not send the report"; "Changes saved", "This title isn't allowed", "Only you can see this description" (after save when description got hidden), "Another change is still being checked, try again in a moment", "Could not save your changes" — `ScreenshotScreen.kt:913-937`
- [x] ⚠︎ Save-result precedence: titleHidden ("This title isn't allowed") > descriptionHidden > "Changes saved"; on success the saved screenshot replaces local state but keeps local `likedByMe` and `owner` — `ScreenshotViewModel.kt:208-226`

### Screenshot settings sheet (owner)
- [x] Bottom sheet "Screenshot settings"; fields prefilled from the screenshot, saveable across rotation — `ScreenshotSheets.kt:53-81`
- [x] "Game title" field only for custom games (`game.isCustom`), placeholder "Custom Game", single line, newlines -> space, max 100 chars, counter "n/100" — `ScreenshotSheets.kt:82-98`
- [x] "Description" field, placeholder "Add description", single line, newlines -> space, max 200, counter "n/200" — `ScreenshotSheets.kt:99-113`
- [x] "Visibility" radio rows: Everyone / Friends only / Only me (default Everyone when null) — `ScreenshotSheets.kt:114-123`
- [x] "Mark as spoiler" switch with hint "Blurred until someone taps it" — `ScreenshotSheets.kt:124-129`
- [x] "Allow comments" switch only when `features.comments` — `ScreenshotSheets.kt:130-137`
- [x] ⚠︎ Save sends a diff: each field is non-nil only if changed (description trimmed, title trimmed and only for custom games, comments only when feature on); Save button disabled when nothing changed; Cancel dismisses — `ScreenshotSheets.kt:64-71,138-151`

### Report sheet (screenshot and comment)
- [x] Sheet title "Report screenshot" / "Report comment"; subtitle "Why are you reporting this screenshot?" / "Why are you reporting this comment?" — `ScreenshotSheets.kt:179-187`
- [x] Radio reasons: Hate speech, Not a game screenshot, Personal information, Sexual content, Spam, Violence, Other; the comment report omits "Not a game screenshot"; first reason preselected — `ScreenshotSheets.kt:163-168,282-290`
- [x] Optional multiline "Details (optional)" field (3-6 lines), max 255, counter "n/255"; "Report" button (flag icon) submits reason+description and closes — `ScreenshotSheets.kt:193-210`
- [x] Comment report success snackbar "Comment reported"; other outcomes reuse screenshot report messages — `ScreenshotViewModel.kt:360-365`

### Comments (only when `features.comments`)
- [x] Header: divider, message icon, "Comments" or plural "%d comment(s)" when total > 0; "Recent"/"Top" sort chips only when total > 1 — `ScreenshotScreen.kt:612-634`
- [x] ⚠︎ Changing sort refetches from page 1 (cleared list); same sort is a no-op — `ScreenshotViewModel.kt:234-238,248-251`
- [x] Comments reload on screenshot load / when feature flag flips on; flag flip off cancels the load — `ScreenshotViewModel.kt:141-150,178-180`
- [x] Footer: loading spinner; failed -> "Could not load comments" + "Try again"; loaded+empty -> "No comments yet"; `nextCursor != null` -> outline "Load more comments" button (manual, not auto) — `ScreenshotScreen.kt:636-654`
- [x] ⚠︎ Pages append deduped by id; `total` taken from each page — `ScreenshotViewModel.kt:260-271`
- [x] Comment row: author banner background (scrim) behind avatar/name header; author name + "Author" badge when commenter is the screenshot owner; relative time, or "%s · edited" when `editedAt != null`; HTML body rendered; vote pills — `ScreenshotScreen.kt:657-746`
- [x] Hidden comment (own, moderated) shows warning "Only you can see this comment" — `ScreenshotScreen.kt:714-721`
- [x] Vote pills: thumbs-up / thumbs-down with counts, filled when mine; signed out -> snackbar "Sign in to vote on comments"; optimistic toggle, one vote per comment id per 500 ms and while in flight (`ActionCooldown`), on success server tally replaces, on failure rollback + "Could not register your vote" — `ScreenshotScreen.kt:393`, `ScreenshotViewModel.kt:344-358`
- [x] Comment menu (more-vertical, "Comment options", 40 dp): Edit (own), Report (signed in and not own), red Delete (`canDelete`); no menu if none apply — `ScreenshotScreen.kt:749-791`
- [x] Delete comment confirm: "Delete comment?" / "This comment will be removed for everyone." / "Delete comment" (red) / Cancel; success removes from list, decrements totals (not for hidden comments), clears draft if it was being edited, snackbar "Comment deleted"; failure "Could not delete the comment" — `ScreenshotScreen.kt:271-280`, `ScreenshotViewModel.kt:331-342`
- [x] Comment bar (bottom, above IME): signed out -> "Sign in to join the conversation." + "Sign in" button (account sign-in action) — `ScreenshotScreen.kt:822-830`
- [x] ⚠︎ Comment bar notices, in priority: not approved "Comments are unavailable right now."; `!commentsEnabled` "Comments are turned off for this screenshot."; `!canComment` "The owner has limited who can comment on this screenshot." (replaces input) — `ScreenshotScreen.kt:814-836`
- [x] Input: placeholder "Write a comment", sentence caps, up to 5 lines, hard cap 500 chars (input truncated), counter "n/500" once non-empty, disabled while submitting; send button (a11y "Comment" or "Save comment" when editing) enabled only if non-blank, trimmed length <= 500, not submitting — `ScreenshotScreen.kt:850-892`, `ScreenshotViewModel.kt:59-65,99,276`
- [x] Edit mode: banner "Editing your comment" + "Cancel"; draft prefilled from comment HTML converted to plain text (`<br>`/`</p><p>` -> newline, tags stripped, entities decoded); cancel clears draft — `ScreenshotScreen.kt:838-849`, `ScreenshotViewModel.kt:278-281,388-400`
- [x] ⚠︎ Submit encodes text as one `<p>` per line with `& < >` escaped — `ScreenshotViewModel.kt:383-386`
- [x] ⚠︎ Post success: new comment inserted at TOP, draft cleared; totals and screenshot comment count +1 unless the new comment is hidden; edit success: comment replaced, totals shift by (hidden change); snackbar: hidden -> "Only you can see this comment", edit -> "Comment updated", new -> "Comment posted" — `ScreenshotViewModel.kt:296-318`
- [x] Post failures keep draft and re-enable input: RateLimited "You're commenting too fast. Please wait a moment.", NotAllowed "You can't comment on this screenshot", Failed "Could not post the comment" — `ScreenshotViewModel.kt:319-329`

### Possible gaps (no iOS equivalent planned)
- Android saves to `Pictures/Hydra` via MediaStore (API 29+ gate `canSaveToGallery`) and shares via FileProvider chooser; iOS needs `PHPhotoLibrary` add-only permission + `ShareLink`/share sheet and copy "Saved to Pictures/Hydra" must change (not covered in AGENTS.md or AppRoute) — `ScreenshotExport.kt:18,55-92`
  ↳ iOS: done; see the Share and Save to device lines.
- "Replace" navigation for prev/next (`popUpTo<ScreenshotRoute> inclusive`) has no AppRoute case; it is stack behaviour (replace last element of the path) that `AppRoute.screenshot` alone cannot express — `ScreenshotsNavigation.kt:31-34`
  ↳ iOS: paging inside `ScreenshotScreen` instead of a stack replace; Back returns to the list.
- Spoiler cover and reveal live in core/ui (`rememberScreenshotReveal`, fullscreen `FullscreenImageViewer`), cross-check the core/ui section — `ScreenshotScreen.kt:356,415`

## recompilations (`feature/recompilations`)

Files: `RecompilationScreen.kt`, `RecompilationViewModel.kt`, `MarkdownImages.kt`, `navigation/RecompilationNavigation.kt`. No analytics, no haptics. Tested level label and medal come from core/ui (`RecompilationUi.kt:61`).

### Navigation
- [x] `AppRoute.recompilation(objectId:slug:)` = `RecompilationRoute` — `RecompilationNavigation.kt:11-14`
- [x] Reviews card opens `AppRoute.reviews(gameId: "<CLASSICS_SHOP>:<objectId>", recompilationSlug: slug, recompilationName: name)` — `RecompilationScreen.kt:176`, `GameNavigation.kt:65-66`
- [x] About "Game" row opens `AppRoute.game(gameId: "launchbox:<objectId>")` using back-to-game navigation (pops to an existing Game entry if present) — `RecompilationScreen.kt:583-585,685`, `HydraApp.kt:292`
  ↳ iOS: `stack.back(to:orPush:)` pops to the game page when that's the screen below, else pushes it (was a plain push).
- [x] GitHub buttons open the repository URL externally (system URL handler) — `RecompilationScreen.kt:422-428,595-598`
  ↳ iOS: `openURL`, which opens Safari or the GitHub app.

### Recompilation screen
- [x] Single LazyColumn: hero first, then state-dependent content (no top bar; hero has a back arrow, a11y "Back") — `RecompilationScreen.kt:132-137,243-251`
  ↳ iOS: one `ScrollView` + `LazyVStack`. The back arrow is the system back button on a transparent navigation bar, with swipe-back; VoiceOver says "Back".
- [x] Hero: blurred hero banner at 0.7 alpha with vertical scrim, 72 dp rounded icon, project name, "by %s" (`recomp_by`), PC note "A PC version of this game. Install and play it from Hydra on your PC." (`recomp_pc_note`) — shown once details are loaded — `RecompilationScreen.kt:235-296`
  ↳ iOS: `BannerBackground` at 0.7 with the same three-stop scrim. It now runs up under the bars to the top of the screen, as Android's edge-to-edge hero (it used to stop at the bar).
- [x] ⚠︎ Playtime line in hero only if the classics library entry exists (`libraryGames.includes("<classics>:<objectId>")`): playtime <= 0 -> "You haven't played %s yet" (game title); else "Played for %s" (formatted playtime); clock icon — `RecompilationScreen.kt:271-283`, `RecompilationViewModel.kt:64-66`
- [x] Loading details: three 120 dp skeleton cards — `RecompilationScreen.kt:154-158`
- [x] NotFound: monitor icon "Project not found" / "This PC version isn't available right now." (no retry) — `RecompilationScreen.kt:139-145`
- [x] Failed: "Couldn't load this project" / "Check your connection and try again." + "Try again" (reloads all three requests) — `RecompilationScreen.kt:146-153`
- [x] ⚠︎ Load fires three parallel requests (details, README in device locale language tag, releases); each updates independently; README and notes markdown are parsed off-main — `RecompilationViewModel.kt:79-96,116-118`
  ↳ iOS: a task group for the parts still loading; parsing is `@concurrent`. Leaving drops the requests still running, and coming back fetches only those, so nothing is fetched twice and nothing blanks.
- [x] ⚠︎ Error mapping per request: `NotFoundException` -> NotFound, any other -> Failed; cancellation propagates — `RecompilationViewModel.kt:120-128`
- [x] Tabs: "Overview" and "Releases" (count badge = release count, only when > 0 and loaded); tab state not persisted across recreation — `RecompilationScreen.kt:160-169`, `RecompilationViewModel.kt:40,113`

### Overview tab
- [x] "Tested on Hydra" card: tested medal (28 dp) + level label + plural "%1$d of %2$d features work" (working count of total) — `RecompilationScreen.kt:327-342`
- [x] Feature rows (divider above when any): Launches from Hydra / Tracks playtime / Cloud saves / Controller; status circle: Works = filled check, Testing = clock + trailing "Testing", Unsupported = close; works text is brighter — `RecompilationScreen.kt:343-391`
- [x] Reviews card (tappable, chevron): star icon, average rating formatted "%.1f" or "No rating yet", plural "%d review(s)" — `RecompilationScreen.kt:298-319`
- [x] README section: title "README", subtitle "From %s" (repository name, only if not blank), outline "GitHub" button when repository URL exists; while loading a 160 dp skeleton; no markdown -> "README unavailable." — `RecompilationScreen.kt:398-469`
- [x] ⚠︎ README collapse: preview = first 8 non-invisible markdown blocks, also clipped to 260 dp with a 64 dp fade-out gradient; "Show full README" button only when content is taller than 260 dp or has more than 8 blocks; HTML blocks, EOL, whitespace nodes ignored — `RecompilationScreen.kt:97-101,471-526`
  ↳ iOS: `MarkdownDocument.previewBlocks` counts top-level blocks after HTML blocks are dropped.
- [x] ⚠︎ README expanded: the header gets a chevron-up "Show less" button. Once it has scrolled off and while the README is behind the top bar, one bar takes over: Back, "README" with "From %s" under it, "GitHub" when a repository URL exists, and the same chevron in the same outlined box; it goes away past the end of the README. Collapsing brings the README header back into view if it scrolled off — `RecompilationScreen.kt` (`ReadmeTopBar`, `insideReadmeText`, `collapseReadme`)
  ↳ iOS: it's the page's own navigation bar, with the hard scroll edge while it shows the README so the text doesn't show through the title. Show less once the README's start is above the screen collapses without animation and scrolls to that start in the same update; animated, it landed under the back button. The scroll goes to a saved offset, not to the header's id: far down a long README the header is unloaded, and scrolling to its id did nothing and left the screen empty.
- [x] ⚠︎ Expanded choice only counts while a README document exists (reset if README reloads empty); stored saveable — `RecompilationScreen.kt:116-117`
- [x] Markdown rendering: headings h1-h6, paragraphs, bullets, ordered lists, quotes (secondary colour), code blocks, inline code, tables, dividers; links styled but INERT (taps do nothing); raw HTML blocks dropped; images loaded at screen width with remembered sizes (LRU 256) to avoid layout jumps; failed image takes 1x1 size — `RecompilationScreen.kt:528-574`, `MarkdownImages.kt:25-69`
  ↳ iOS: parsed with Foundation's `AttributedString(markdown:)` (`MarkdownParser`). Links are plain text (inert). HTML blocks are dropped with CommonMark's rules: comments, `<?…?>`, `<!…>`, CDATA and script/pre/style/textarea end at their closing marker, and block-level tags may cut into a paragraph (before, a one-line comment swallowed the next paragraph, and a `<div>` right after text leaked its contents). Images take the column width at most, are cached by `RemoteImageLoader`, and a failed one takes no room. Animated GIFs and WebPs play, as Coil's `coil-gif` does on Android (first frame under Reduce Motion). Deviation: a `#gh-light-mode-only` picture is skipped, since Hydra is always dark. GitHub alerts (`> [!NOTE]`) show as plain quotes, as on Android.
- [x] "About the project" card rows: Game (gamepad, tappable) — game title; Version (only if `versionName`): "<version> · <medium date>" when release date known; Systems (only non-empty): "Windows"/"Linux"/"macOS" (unknown strings shown raw) joined ", "; License; Requires (rom requirement); divider + "GitHub repository" row (external-link, value = repo name) when URL exists; values right-aligned max 3 lines — `RecompilationScreen.kt:577-637`
  ↳ iOS: at accessibility text sizes, a row's value goes under its label instead of beside it.
- [x] Own-copy note below card, only if rom requirement present: "You need your own legally obtained copy of the original game. Hydra doesn't provide game files." — `RecompilationScreen.kt:601-603`

### Releases tab
- [x] Loading: single 120 dp skeleton; Failed/NotFound: download icon "Couldn't load this project" / "Check your connection and try again." + "Try again" (reloads releases only) — `RecompilationScreen.kt:198-209`, `RecompilationViewModel.kt:98-104`
- [x] Empty: download icon "No releases yet" / "This project hasn't published a release." — `RecompilationScreen.kt:210-217`
- [x] Release card: title (semibold) + "Latest" pill when `isLatest`, medium-format publish date, notes markdown; no notes -> "No release notes." — `RecompilationScreen.kt:640-683`
  ↳ iOS: the card fills the width with or without notes (it used to hug a card with no notes), and the Latest pill never truncates.
- [x] ⚠︎ Notes collapse at 140 dp (same 8-block rule, fade to card colour) with "Show more" / "Show less"; expanded state per card (saveable); collapsing scrolls the card top into view (accounting for status-bar inset) — `RecompilationScreen.kt:98,222,668-679`
  ↳ iOS: same collapse-and-scroll as the README header. Expanded state is per card (`@State`).

### Possible gaps (no iOS equivalent planned)
- Markdown renderer (multiplatform-markdown) with inert links and async image sizing has no counterpart listed in AGENTS.md; iOS needs its own markdown view that drops HTML blocks and ignores link taps — `RecompilationScreen.kt:528-574`, `MarkdownImages.kt`

## cloud (`feature/cloud`)

Files: `CloudScreens.kt`, `CloudViewModels.kt`, `CloudGiftPrompt.kt`, `navigation/CloudNavigation.kt`. No analytics, no haptics. Constants from `core/data`: `BACKUPS_PER_GAME = 4`, `BACKUP_LABEL_MAX = 255`, `BACKUP_SHOPS = {steam, launchbox}` (`Repositories.kt:448-450`).

### Navigation
- [x] `AppRoute.cloudSaves`, `AppRoute.gameCloud(gameId:title:recompilationSlug:)`, `AppRoute.cloudGift(giftId:)` — `CloudNavigation.kt:14-21`
- [x] Cloud saves game card opens `AppRoute.gameCloud(gameId: game.gameId, title: game.title, recompilationSlug: game.recompilationSlug)` — `CloudScreens.kt:245`
- [x] Gift screen buyer tap opens `AppRoute.profile(userId:...)` (buyer UserSummary) — `CloudNavigation.kt:47`, `CloudScreens.kt:993`

### Cloud saves list (`CloudSavesScreen`)
- [x] Top bar "Cloud saves" (`cloud_saves_title`), back arrow ("Back") — `CloudScreens.kt:214`
- [x] ⚠︎ Not active (`repository.cloudActive` false, live flow): empty state (cloud icon) "Hydra Cloud isn't active" / "Cloud saves are part of Hydra Cloud."; load happens only when active, and re-runs when the flag turns true — `CloudScreens.kt:216,181-188`, `CloudViewModels.kt:75-80`
- [x] Loading: four 92 dp skeleton cards — `CloudScreens.kt:218-220`
- [x] Failed: cloud icon "Couldn't load your cloud saves" / "Check your connection and try again." + "Try again" — `CloudScreens.kt:221,190-198`
- [x] Pull to refresh (ignored if already refreshing/active job); a failed pull keeps shown data and snackbars "Couldn't load your cloud saves" — `CloudViewModels.kt:94-109`, `CloudScreens.kt:210-212`
- [x] ⚠︎ Quiet refresh rules: a quiet refresh only shows Loading if nothing Ready yet; a failed quiet refresh keeps previously shown Ready data (`orKept`) — `CloudViewModels.kt:51-52,101-108`
- [x] ⚠︎ Auto quiet refresh whenever `repository.changes` emits while active — `CloudViewModels.kt:81-83`
- [x] Summary card: Hydra logo + "Hydra Cloud" + subscription line (Renews on %s if renewing; Active until %s if active; Expired on %s otherwise; medium date; nothing if no subscription info); divider; two stats: games count + plural "game with saves"/"games with saves", total size (snapshot + backups of all games, short file size) + "in the cloud" — `CloudScreens.kt:255-300,170-179`
- [x] PC note row (monitor icon): "Syncing and restoring saves happen in Hydra on your PC." — `CloudScreens.kt:152-166`
- [x] Section "Your games" with count pill = games count; empty -> cloud icon "No cloud saves yet" / "Saves you sync from Hydra on your PC show up here." — `CloudScreens.kt:234-243`
- [x] Game card (tappable, chevron): 48 dp icon (gamepad fallback), title (1 line), gradient "Backups" tag when the game has legacy backups, detail line joined by " • ": snapshot -> "N file(s)" • size • date-time; else backups -> "%1$d of %2$d backups" • size; hostname line with monitor icon when snapshot has one — `CloudScreens.kt:303-365`
- [ ] Sizes use the system's short file-size format (`Formatter.formatShortFileSize`) — `CloudScreens.kt:83`
  ↳ iOS: `CloudFormat.bytes` formats the number in the device language with translated unit names ("4,2 MB", "4,2 МБ"), so a unit can differ slightly from what Android's system prints
- [x] ⚠︎ Saves of hidden 18+ games: the plural note under the list, also when the list is empty; their size stays in the summary, the number of games leaves them out — `CloudScreens.kt`, `NetworkCloudRepository.kt`
- [x] List keys unique by gameId + recompilationSlug (same game can appear twice) — `CloudScreens.kt:244`

### Game cloud (`GameCloudScreen`)
- [x] Top bar title = game title, subtitle "Hydra Cloud", back arrow — `CloudScreens.kt:391`
- [x] Not active: same "Hydra Cloud isn't active" empty state, no content — `CloudScreens.kt:392-395`
- [x] Pull to refresh over the whole page; on failure of any section while refreshing shows snackbar "Couldn't load your cloud saves" — `CloudViewModels.kt:182-213`, `CloudScreens.kt:396-399`
- [x] ⚠︎ Sections shown by game kind: legacy backups only when no `recompilationSlug` and shop prefix in {steam, launchbox}; emulator saves only when no `recompilationSlug` and shop is classics; both otherwise empty — `CloudViewModels.kt:148-150`
- [x] ⚠︎ Snapshot, backups and emulator saves load in parallel; non-quiet refresh resets each to Loading; failed quiet loads keep old Ready data; the games list (for the summary) is reloaded separately and only replaced by a successful result or if nothing Ready yet — `CloudViewModels.kt:189-225`
- [x] ⚠︎ Auto reload of games summary when `repository.changes` emits (not the sections) — `CloudViewModels.kt:172-174`
- [x] Summary card at top only once games list is Ready — `CloudScreens.kt:406-408`
- [x] "Cloud saves" section title + status pill once snapshot Ready: "Synchronized" (green) if a snapshot exists else "Not created" (grey) — `CloudScreens.kt:409-416,592-606`
- [x] Snapshot Loading 120 dp skeleton; Failed -> "Couldn't load your cloud saves" + retry (full refresh) — `CloudScreens.kt:418-420`
- [x] No snapshot: card with cloud-off tile, "No cloud copy of %s yet" + "No saves have been uploaded to the cloud for this game." + PC note inside card — `CloudScreens.kt:621-645`
- [x] Snapshot card: "Active snapshot", clock line date-time (updatedAt), folder line "N file(s) · size", outline "View files" (folder icon), danger "Delete cloud copy" (trash, disabled while busy), PC note — `CloudScreens.kt:647-681`
- [x] Delete snapshot confirm: "Delete the cloud copy?" / "This removes this game's saves from Hydra Cloud. Saves on your PC aren't touched." / "Delete" (red) / "Cancel"; success snapshot becomes empty + snackbar "Cloud copy deleted"; failure "Couldn't delete the cloud copy" — `CloudScreens.kt:473-484`, `CloudViewModels.kt:227-234`
- [x] Files sheet "Files in the cloud": loading spinner (160 dp), failed -> "Couldn't load the files" + retry, ready -> summary "N file(s) · total size", grouped by (variant, rawPath) with header "<Default | Steam ••••1234 | Profile ••••1234> · <rawPath>", files sorted case-insensitively by relative path, each with "size · date-time" (date omitted if nil); list max height 520 dp — `CloudScreens.kt:485-487,715-771`, `CloudViewModels.kt:270-284`
- [x] Legacy backups section (shown unless loaded-and-empty): title "Legacy backups" + count pill "n / 4" once Ready; description "Backups made before the new cloud save system. They'll only be kept for a few months."; loading 112 dp skeleton; failed -> retry — `CloudScreens.kt:430-450`
- [x] Backup card: pin icon (a11y "Pinned") if pinned; title = label or "Backup from %s" (medium date), max 2 lines; size; hostname line; clock line date-time; options button (more-vertical, "Backup options", disabled while busy) — `CloudScreens.kt:773-803`
- [ ] Backup options sheet: Pin ("Pin so automatic backups don't overwrite it") / Unpin; Rename; Delete (red, hidden for pinned backups) — `CloudScreens.kt:535-567`
  ↳ iOS: a `Menu` on the options button, not a bottom sheet (the iOS form for a short list of actions); same items, order, icons, red Delete, and Delete hidden for pinned backups.
- [x] ⚠︎ Pin result: Done -> list updated and re-sorted (pinned first, then createdAt desc) + "Backup pinned"/"Backup unpinned"; PinLimitReached -> "Leave at least one free slot for automatic backups"; Failed/PinnedCannotBeDeleted -> "Something went wrong. Try again." — `CloudViewModels.kt:245-257`
- [ ] Rename sheet: title "Rename backup", message "Give the backup a more descriptive name.", single-line field placeholder "Backup name", max 255 chars (input truncated), prefilled with current label; "Save changes" enabled only if non-blank and trimmed differs from initial; "Cancel"; success list label updated to trimmed + "Backup renamed"; failure "Something went wrong. Try again." — `CloudScreens.kt:568-577,805-858`, `CloudViewModels.kt:236-243`
  ↳ iOS: an alert with a text field, not a bottom sheet; title, message, placeholder, 255 cap, prefill, the Save rule and the results match.
- [x] Delete backup confirm: "Delete this backup?" / "It will be removed from Hydra Cloud for good." / "Delete" / "Cancel"; success removes + "Backup deleted"; PinnedCannotBeDeleted -> "Unpin the backup before deleting it"; other -> generic failure — `CloudScreens.kt:578-589`, `CloudViewModels.kt:259-268`
- [x] Emulator saves section (shown unless loaded-and-empty): title "Emulator saves" + count pill, description "Memory card saves backed up from the emulators Hydra runs on your PC."; loading 96 dp skeleton; failed -> retry — `CloudScreens.kt:451-468`
- [x] Emulator save card: name (max 2 lines) + size, file name line only if different from name, hostname, modified date-time; options button "Save options" disabled while busy — `CloudScreens.kt:683-713`
- [ ] Emulator options sheet: "Rename cloud save", red "Delete"; rename sheet title "Rename cloud save" / "Give this save a label so it's easy to recognise." prefilled with label or file name; success updates name+label to trimmed (max 255) + "Cloud save renamed"; delete confirm "Delete this cloud save?" / "%s will be permanently removed from Hydra Cloud. This cannot be undone." + success "Cloud save deleted"; failures "Something went wrong. Try again." — `CloudScreens.kt:488-534`, `CloudViewModels.kt:286-303`
  ↳ iOS: a `Menu` and a rename alert, as for backups; copy, prefill, confirmation and results match.
- [x] ⚠︎ Only one mutation at a time: `busy` guard ignores new actions until the current finishes; all result messages go through snackbars — `CloudViewModels.kt:315-323`
- [x] ⚠︎ Sheets/dialogs track the selected item by id and close automatically if the item disappears from the list — `CloudScreens.kt:384-388,488-589`

### Cloud gift screen (`CloudGiftScreen`, push route)
- [x] Top bar "Hydra Cloud", back arrow — `CloudScreens.kt:912`
- [x] Loading: placeholder blocks (96 dp tile, title, 96 dp card, button); Failed: "Couldn't load this gift" / "Check your connection and try again." + "Try again" — `CloudScreens.kt:914-915,940-952`
- [x] Gift content (vertically centred, scrollable): cloud logo tile (96 dp, subscribed look), plural title "You received %d month(s) of Hydra Cloud" (bold, centred), optional message card with HTML message converted to plain text, trimmed, wrapped in curly quotes, buyer avatar + name button -> profile — `CloudScreens.kt:954-997`
- [x] Pending: filled "Accept gift" (disabled while accepting) and outline "Decide later" (= back); not pending: text "This gift has already been handled." — `CloudScreens.kt:998-1020`
- [x] ⚠︎ Accept success: pop back AND snackbar "Hydra Cloud is active. Enjoy!" on the app-level scope; failure snackbar "Couldn't accept the gift. Try again." and stays — `CloudScreens.kt:903-907`, `CloudViewModels.kt:370-378`
- [x] ⚠︎ While this screen is open its gift id is registered in `OpenCloudGifts` so the global gift prompt does not also pop up for it; removed on dismiss — `CloudViewModels.kt:333-360`

### Global gift prompt (`CloudGiftPrompt`, overlay in app root)
- [ ] Modal dialog (full width minus 24/48 dp padding, rounded 8, surface-high with border) showing the same gift column; "Accept gift" / "Decide later"; buyer tap dismisses prompt then opens `AppRoute.profile(userId:...)`; outside tap/back dismisses (= "Decide later") — `CloudGiftPrompt.kt:47-93`, `HydraApp.kt:392`
  ↳ iOS: a sheet sized to the gift (full height and scrolling at large text), not a centred dialog; swiping it down is "Decide later". Content, buttons and the buyer tap match.
- [x] ⚠︎ Check triggers: on every screen start (`LifecycleStartEffect`), on sign-in, and on every notifications-repository change; ignored if signed out or a gift is already showing; overlapping checks coalesce into one rerun — `CloudGiftPrompt.kt:53-56,117-158`
- [x] ⚠︎ Check logic: first page of notifications (skip 0), take `CloudGiftReceived` ids, distinct, drop already-dismissed; fetch each gift and show the first still `pendingAcceptance`; gifts found already handled are added to dismissed; network errors are silently ignored — `CloudGiftPrompt.kt:138-158`
- [x] ⚠︎ Dismissed ids are remembered in memory for the session (cleared on sign-out); accepted gifts also dismissed; sign-out hides prompt and cancels check — `CloudGiftPrompt.kt:104,119-127,160-178`
- [ ] Accept: single-flight; success -> prompt closes, snackbar "Hydra Cloud is active. Enjoy!"; failure -> prompt stays, snackbar "Couldn't accept the gift. Try again." — `CloudGiftPrompt.kt:57-65,165-178`
  ↳ iOS: a failed accept is said inside the prompt (a red line under the buttons, announced to VoiceOver) rather than in a toast, which the app draws under sheets. Single flight, close on success and the success toast match.

### Possible gaps (no iOS equivalent planned)
- Global gift prompt is an app-root overlay driven by notifications changes and lifecycle start, not an `AppRoute`; AGENTS.md/AppRoute only list `cloudGift(giftId:)`, so the prompt (and `OpenCloudGifts` suppression) needs an App-target owner — `CloudGiftPrompt.kt:47`, `HydraApp.kt:392`
  ↳ iOS: `TabShell` attaches `.cloudGiftPrompt(dependencies:)`; it rechecks when the app returns from the background (Android's Activity ON_START).
- Cloud gift message HTML via `Html.fromHtml` -> plain text (iOS needs an HTML-to-text equivalent) — `CloudScreens.kt:975-984`
  ↳ iOS: `AttributedString.fromHtml`, trimmed, in curly quotes.
## search (`feature/search`)
Files: SearchViewModel.kt (VM), SearchScreen.kt (S), FilterSheet.kt (F), SortAndYearSheets.kt (SY), SearchNavigation.kt (N). Route: `AppRoute.search`. Search analytics: none fired in this module.

### Search screen (route, bar, state machine)
- [ ] Route `SearchRoute` = `AppRoute.search`; entered from Home/Library/Friends top bars (search icon); enter is a 300 ms fade, pop-exit 300 ms fade (not a slide) — `SearchNavigation.kt:15,19-22,29-32`
  ↳ iOS: Android's shared search header (`SearchScreen.kt:438`) is left out on purpose: Search opens with the normal push (see the shared avatar line in core/ui), so pulling down in it can't close it. A NavigationStack push has no 300 ms cross-fade.
- [x] Back arrow (a11y "Back" `search_back`) calls onBack (pop) — `SearchScreen.kt:451-459`
- [x] Search field auto-focuses (keyboard up) when screen appears — `SearchScreen.kt:426,428`
  ↳ iOS: focuses once the page has finished sliding in (`InteractivePopObserver.onArrive`), and shows the trending games then too: raising the keyboard during the push stopped the slide for about 200 ms. Focuses again when a game opened from Search is closed, as Android's `LaunchedEffect` runs again. The field is `HydraSearchField` in the navigation bar's principal item, in one row with the system back button, not `.searchable`. It leaves with its screen, so going back by the button, the edge swipe or from a game leaves no keyboard over the screen below, as on Android (`SearchScreen.kt:431-433`), and a cancelled back swipe keeps the query, the results and the keyboard as they were (iOS drops the keyboard when the swipe starts, so `InteractivePopObserver` brings it back if it was up). SwiftUI's `FocusState` does nothing inside a toolbar item, so the field's focus goes through UIKit's first responder (`toolbarFocus`).
- [x] Placeholder "Search the catalogue" (`search_placeholder`), also the field's a11y label; single line; IME action = Search — `SearchScreen.kt:460,467,470,478`
- [x] Return/Search key: runs onSubmit (marks submitted + saves query to history) and hides keyboard — `SearchScreen.kt:471-474`, `SearchViewModel.kt:227-230`
- [x] Clear (X, a11y "Clear search" `search_clear`) shown only when query non-empty; sets query "" (and submitted=false) — `SearchScreen.kt:492-502`, `SearchViewModel.kt:219`
  ↳ iOS: the X is inside the field and also focuses it. While typing the keyboard stays up, as on Android. After a submit the keyboard comes back, where Android's stays down: on purpose, because that's what the clear button of an iOS search field does (`UISearchBar`'s, and `HydraSearchField`'s everywhere else it's used)
- [x] Typing sets query and resets submitted=false (so suggest mode returns) — `SearchViewModel.kt:184-187`
- [x] ⚠︎ Query, submitted flag and mode survive process death (SavedStateHandle); filters per mode do NOT (in-memory) — `SearchViewModel.kt:105-108,108`
  ↳ iOS: the screen comes back with its tab's restored stack, and its query, submitted flag and mode with it (`@RouteSaved("search")`, `SearchSavedState`). The restored search runs at once for its query, with no empty search first. Per-mode filters stay in memory, as on Android.
- [x] ⚠︎ Debounce 300 ms on query, query trimmed, `distinctUntilChanged`; mode/filter/retry changes search immediately — `SearchViewModel.kt:123-130,299`
- [x] ⚠︎ Min query length 2 (trimmed): 1 char -> no API call, shows "Type at least 2 characters to search" (`search_min_characters` plural, one: "Type at least %d character to search") — `SearchViewModel.kt:134,158,295`, `SearchScreen.kt:318-329`
- [x] ⚠︎ While debounce is pending or key (query/mode/filters) differs from the answered key, state is Loading (no stale results) — `SearchViewModel.kt:159-161`
- [x] Derived flags: hasQuery = non-blank; suggesting = hasQuery && !submitted; browsing = no query && filters.isEmpty — `SearchViewModel.kt:73-77`
- [x] ⚠︎ `filters.isEmpty` is false if sort != Popularity (sort counts as a filter for isEmpty, not for count) — `Game.kt:200-202`
- [x] ⚠︎ Recompilation filter is forced off when recompilationsEnabled is false — `SearchViewModel.kt:109-113`
- [x] Scroll list has bottom content padding 24dp and keyboard (ime) padding; trailing nav-bar spacer — `SearchScreen.kt:220-224,413`

### Suggest mode (typing, not submitted)
- [x] Layout order: filter chips (only if any filter active), recent rows matching query, then title suggestions — `SearchScreen.kt:242-266`
- [x] ⚠︎ Matching recents: history entries containing lowercase trimmed query and != query, max 3 (`MATCHING_RECENTS`) — `SearchViewModel.kt:151-152,300`
- [x] Title suggestions from loaded results: lowercase titles containing query, != query, not in recents, distinct; count = 3 - recents.size (min 0) — `SearchScreen.kt:254-255,876-884,885`
- [x] Suggestion row: search icon, title with first case-insensitive match in bold, ↖ fill button (a11y "Search for %1$s" `search_fill`) puts title into field without submitting; tapping row hides keyboard and submits it (fills query, onSubmit, saves history) — `SearchScreen.kt:256-266,828-856,890-899`
- [x] Results (Success, non-empty, suggesting): "Games" header (`search_games`), top 2 results as compact rows (`TOP_MATCH_COUNT`), then "See all %1$s results" (`search_see_all_results` plural: one "See %1$s result") with chevron; total formatted with locale integer format; tap hides keyboard and submits — `SearchScreen.kt:359-384,886,858-873`
- [x] Empty Success in suggest mode shows the "No results found" empty state (see below), no games header — `SearchScreen.kt:351-358`

### Submitted / has-query results mode
- [x] Order when hasQuery && submitted: matching recents rows, divider (if any recents), filter chips, then results — `SearchScreen.kt:267-276`
- [x] Results header: "%1$s result(s) in the catalogue" (`search_results_count` plural, one: "%1$s result in the catalogue"; count locale-formatted) left, Sort text button with sort icon showing the current sort label right — `SearchScreen.kt:386-392,640-658`
- [x] Result rows (full): cover 56dp, title up to 2 lines with query match bold, subtitle, add/check button 44dp — `SearchScreen.kt:393-401,707-760`
- [x] Row subtitle = `releaseYear · kind` joined with " · "; kind = platform (classicsBadgeLabel(platform) ?: platform raw) else first genre; hidden if empty — `SearchScreen.kt:734-735`
- [x] "Recomp" tag (`search_recomp_badge`) shown only when game.hasRecompilation AND recompilationsEnabled — `SearchScreen.kt:745`
- [x] Tapping a row: saves the query to history (onResultOpened, non-blank only), then `AppRoute.game(gameId:, fromSurprise: false)` — `SearchScreen.kt:141-144`, `SearchViewModel.kt:232,257-260`
- [x] ⚠︎ Row's Check button (inLibrary) tap behaves like a row tap (opens game, not a remove); a11y "%1$s is in your library" (`search_in_library`) — `SearchScreen.kt:747-754`
- [x] Plus button (a11y "Add %1$s to library" `search_add_to_library`): see Add to library — `SearchScreen.kt:756-763`

### Add to library (from a result row)
- [x] ⚠︎ Signed out: no add; shows sign-in snackbar prompt "Sign in to add games to your library" (`search_sign_in_to_add`) via rememberSignInSnackbar (core/ui; presumably action to onboarding/sign-in) — `SearchScreen.kt:146`
- [x] Signed in: saves query to history, calls libraryRepository.addToLibrary(game); snackbar "Added %1$s to your library" (`search_added_to_library`) on success, "Couldn't add %1$s to your library. Try again." (`search_add_to_library_failed`) on failure, %1$s = game title — `SearchScreen.kt:147-151`, `SearchViewModel.kt:252-255`
- [x] ⚠︎ inLibrary comes live from library repository (`memberIds` of all library games), so the row flips to Check once added — `SearchViewModel.kt:121,135,308`

### Idle / browse state (no query, no filters)
- [x] Order: filter chips, Surprise me card (browsing only), Recent searches header+rows (if any), Browse by genre (browsing && Modern mode only), then Trending — `SearchScreen.kt:277-301,303-315`
- [x] ⚠︎ If filters are active with no query ("filters alone browse"): history hidden (recentSearches empty), no surprise card, no genre shortcuts, results shown as normal results list — `SearchViewModel.kt:153-155`, `SearchScreen.kt:279,299`
- [x] Recent searches header "Recent searches" (`search_recent`, overline) + text button "Clear all" (`search_clear_all`) clears whole history — `SearchScreen.kt:283-294`, `SearchViewModel.kt:246-248`
- [x] Recent row: history icon, text (1 line ellipsis), ↖ fill button (a11y "Search for %1$s") and X button (a11y "Remove %1$s from history" `search_remove_from_history`) — `SearchScreen.kt:507-543`
- [x] ⚠︎ Tapping a recent row OR ↖ both = onPick: fills query + submits (saves/bumps in history); ↖ does NOT merely fill — `SearchScreen.kt:512,528`, `SearchViewModel.kt:222-225`
- [x] X removes that single entry from history — `SearchViewModel.kt:242-244`
- [x] Surprise me card: shuffle icon, "Surprise me" (`search_surprise_me`), "Open a random game from the catalogue" (`search_surprise_me_hint`), chevron; spinner replaces chevron while busy — `SearchScreen.kt:767-797`
- [x] ⚠︎ Surprise tap ignored while already busy; on success opens `AppRoute.game(gameId:, fromSurprise: true)`; on null shows snackbar "Couldn't pick a game. Try again." (`search_surprise_failed`) — `SearchScreen.kt:118-125`, `SearchViewModel.kt:250`
- [x] ⚠︎ Every suggestion is opened behind the scenes first and a hidden 18+ game is skipped, up to 5 tries, then the "Couldn't pick a game" snackbar — `NetworkCatalogueRepository.kt`
- [x] Genre shortcuts: header "Browse by genre" (`search_browse_by_genre`) + chips Action, Adventure, RPG, Indie, Strategy, Simulation (labels `search_genre_*`; filter values "Action","Adventure","RPG","Indie","Strategy","Simulation"); tapping toggles that value in the Genres filter (so it becomes active and results show) — `SearchScreen.kt:615-637`, `SearchScreen.kt:140`
- [x] Trending (browsing && results Success): header "Trending in the catalogue" (`search_trending`), first 3 results (`TRENDING_COUNT`) as 64dp rows: 32dp cover, title, first 2 genres joined " · "; tap = same as result tap (history no-op, `AppRoute.game`) — `SearchScreen.kt:303-315,799-826,887`
- [x] Browsing results area is NOT the paged list; trending shows only the first 3 — `SearchScreen.kt:303-304`

### Results states (non-browsing)
- [x] Loading: centered 24dp spinner — `SearchScreen.kt:330-334`
- [x] Error: empty state icon info, "Search is unavailable" (`search_error_title`), "Check your connection and try again." (`search_error_message`), outline button "Retry" (`search_retry`) with sync icon -> re-runs the same search (retry counter) — `SearchScreen.kt:335-350`, `SearchViewModel.kt:116,234-236`
- [x] Empty: search icon, "No results found" (`search_no_results_title`), "Try another name or remove a filter." (`search_no_results_message`) — `SearchScreen.kt:351-358`
- [x] Page size/API: first page skip 0; `take` coerced to MIN_PAGE_SIZE in repo (query trimmed into `title`); Classics sends shops=[classics shop], platforms; Modern sends tags (ints) — `NetworkCatalogueRepository.kt:247-270`
- [x] ⚠︎ Paging: results `distinctBy id`; hasMore = page non-empty && loaded < total; next page skip = games.size; duplicates across pages dropped — `SearchViewModel.kt:273-285`
- [x] Load-more footer shows when hasMore: spinner; fires load-more automatically each time footer enters/`loaded` count changes (LaunchedEffect(loaded)) — `SearchScreen.kt:402-410,688`
- [x] ⚠︎ Load-more failure: footer becomes "Couldn't load more results" (`search_load_more_failed`) + text button "Retry" (`search_retry`) that re-requests next page; no auto retry (until tap) — `SearchScreen.kt:672-686`, `SearchViewModel.kt:286-290`
- [x] ⚠︎ loadMore requests are coalesced (extraBufferCapacity 1, tryEmit) and ignored when !hasMore — `SearchViewModel.kt:119,238-240,278`

### Mode + filter chips row
- [ ] Horizontal scroll row: mode segmented ("Modern games" `search_mode_modern` monitor icon / "Classics" `search_mode_classics` gamepad icon; segment height 30dp, unequal widths) — `SearchScreen.kt:562-572,695-705`
  ↳ iOS: HydraSegmented is the system segmented control. It shows the label only, because a segment cannot draw an icon and text together, and iOS sizes the segments itself. Shared design-system limit: see Requests.
- [x] "Recomps" chip (`search_filter_recomps`, monitor icon, selected when onlyRecompilations) only when recompilationsEnabled && mode == Classics; toggles — `SearchScreen.kt:236,573-582`, `SearchViewModel.kt:212`
- [x] One chip per filter of the mode (`CatalogueFilter.of(mode)`; Tags/Platforms exist only in one mode each): label = name, or "Name · N" (`search_filter_picked`) when N picked; selected when N>0; chevron-down; tap opens FilterSheet — `SearchScreen.kt:583-592`
- [x] Filter names: Platforms, Genres, Tags, Developers, Publishers (`search_filter_*`) — `SearchScreen.kt:660-667`
- [x] Release year chip: "Release year" (`search_filter_release_year`) or "1990–2020" (`search_release_year_range` "%1$d–%2$d" en dash); selected when set; opens year sheet — `SearchScreen.kt:593-602`
- [x] "Clear filters" chip (`search_filters_clear`, X icon) shown when !filters.isEmpty; resets ALL filters of the current mode incl. sort/year/recomps — `SearchScreen.kt:603-611`, `SearchViewModel.kt:206`
- [x] ⚠︎ Each mode keeps its own filters (map by mode); switching mode keeps the other mode's picks and closes an open filter sheet whose filter doesn't exist in new mode — `SearchViewModel.kt:108,214-217`, `SearchScreen.kt:156`
- [x] Mode change only sets mode (persisted in saved state) — `SearchViewModel.kt:189-191`
- [x] Chip row shows in every mode of the list (idle, has-query-submitted); in suggest mode only when a filter is active — `SearchScreen.kt:243,276,278`

### Filter sheet (`FilterSheet`, per filter)
- [x] Modal bottom sheet, skip-partial (full), title = filter name; text button "Clear (N)" (`search_filter_clear`) appears when N>0 picked, clears that filter — `FilterSheet.kt:87,102-109`
- [x] Options load when the sheet opens (`openFilter` -> repo `filterOptions(mode, filter)`); VM resets to Loading when closed; Retry bumps counter — `SearchViewModel.kt:170-182,194-200`, `SearchScreen.kt:105`
- [x] Loading: centered spinner; Error: info empty state "Couldn't load this list" (`search_filter_error`), "Check your connection and try again." (`search_error_message`), "Retry" button — `FilterSheet.kt:112-130`
- [ ] Rows: checkbox + label (max 2 lines), min 48dp; tap toggles immediately (picks apply live, results behind sheet follow) — `FilterSheet.kt:204-243`
  ↳ iOS: A trailing checkmark circle replaces the leading checkbox, following the iOS list-selection convention. Tap, live apply, 2-line labels and 48 pt rows match. Accepted.
- [x] ⚠︎ Lists with >= 13 options (`SEARCHABLE_FROM`) get a search field placeholder "Search" (`search_filter_search`) filtering labels case-insensitively; sheet takes full height when list loading or >= 13 so it doesn't jump — `FilterSheet.kt:55,93-94,191-198`
- [x] "No matches" (`search_filter_no_matches`) when search yields nothing — `FilterSheet.kt:199-202`
- [x] ⚠︎ Picks present at open time are pinned to the top (order frozen); picks made while open stay in place; with an active search query ordering is original — `FilterSheet.kt:181-190`
- [x] ⚠︎ Platforms (Classics): options grouped into segmented groups "Sony" (name starts with "sony "), "Nintendo" (contains "nintendo"), "Other" (`search_platform_group_*`), sorted by enum order; segment labels show "Name · picked-count"; initial group = first with a pick else first; shown only when >1 group; each group's list is searchable if >= 13 — `FilterSheet.kt:57-70,132-158`
- [x] "Done" button (`search_filter_done`) closes the sheet (animated hide then dismiss) — `FilterSheet.kt:162-168`

### Sort sheet
- [x] Opened from the results header sort button; modal sheet titled "Sort" (`search_sort`); radio list of 7: Popularity, Newest, Oldest, "Title, A to Z", "Title, Z to A", Highest rated, Lowest rated (`search_sort_*`); selected row tinted + check icon; min row 52dp — `SortAndYearSheets.kt:48-88,181-190`
- [x] Selecting applies immediately and dismisses (animated); API mapping popularity/releaseDate/alphabetical/hydraScore + asc/desc — `SortAndYearSheets.kt:67-70`, `Game.kt:221-229`, `NetworkCatalogueRepository.kt:262-263`
- [x] Sort is reachable only from the results header (not on idle/suggest screens) — `SearchScreen.kt:386-392`

### Release year sheet
- [x] Title "Release year", range slider 1970 (`MIN_RELEASE_YEAR`) to current year, one step per year, ticks invisible; start/end year numbers above — `SortAndYearSheets.kt:92-154`, `Game.kt:217`
- [x] ⚠︎ Applies on drag end (not live) and on Done; if range covers full min..max it applies `null` (no filter) — `SortAndYearSheets.kt:106-108,143,155-160`
- [x] "Clear (1)" text button (`search_filter_clear` with 1) only when a range is set: resets slider and clears immediately — `SortAndYearSheets.kt:123-131`
- [x] "Done" applies then dismisses (animated) — `SortAndYearSheets.kt:155-164`
- [x] Request: `releaseYear {gte, lte}` — `NetworkCatalogueRepository.kt:264`

### Misc
- [x] ⚠︎ History is only written for non-blank queries on submit/pick/result-open/add (not on typing); `onResultOpened` and `addToLibrary` both call rememberQuery — `SearchViewModel.kt:227-232,252-260`
- [x] Keyboard hides when picking a recent/suggestion/see-all — `SearchScreen.kt:248,261,380`
- [x] Highlight: first case-insensitive occurrence of trimmed `resultsQuery` bolded in titles (rows) and suggestion text — `SearchScreen.kt:890-899`
- [x] Haptics: none; analytics: none — (module-wide)

### Possible gaps (no iOS equivalent planned)
- none found. (Notes: `AppRoute.search` exists. Surprise opens `AppRoute.game(gameId:fromSurprise: true)` which exists. `sharedSearchHeader()` shared-element morph from the top-bar search field — `SearchScreen.kt:438` — is left out on purpose, see the shared avatar line in core/ui; and the 300 ms cross-fade nav transition `SearchNavigation.kt:19-22`; and `rememberSignInSnackbar` — `SearchScreen.kt:110` — is core/ui, check its iOS counterpart.)

## settings (`feature/settings`)
Files: SettingsScreen.kt (S), SettingsSectionScreen.kt (SS), SettingsViewModel.kt (VM), AccountUpdateSheet.kt (AU), BlockedUsersScreen.kt (BS), BlockedUsersViewModel.kt (BVM), SettingsNavigation.kt (N). Analytics events: none fired by this module (only the "Usage data" opt-out toggle).

### Settings tab root (`AppTab.settings`)
- [x] Hosted by the tab shell (not a route); top app bar title "Settings" (`settings_title`); scrolls to top when the tab is reselected — `SettingsNavigation.kt:17-25`, `SettingsScreen.kt:96,104`
- [x] Loading: centered spinner until me/settings/session/display/screenshots flows all emit (combine of 5) — `SettingsViewModel.kt:54-69`, `SettingsScreen.kt:98-100`
- [x] Signed-in only: Account card (banner image + left-to-right scrim gradient SurfaceLow .0/.45@0.85/1@0.35 if the user has a background; avatar 48dp with shared-avatar transition; display name 1 line; subtitle "@username" (`settings_username_handle`) or "View profile" (`settings_view_profile`) when username null; chevron) -> `AppRoute.profile(userId: me.id, displayName:, avatarURL:, isCloudSubscriber:)` — `SettingsScreen.kt:110-120,190-217`
- [x] ⚠︎ Account card subtitle color: Body color when banner exists, Secondary otherwise — `SettingsScreen.kt:211`
- [x] Signed-in only: "Hydra Cloud" card (logo, title, status line) -> `AppRoute.cloudSaves` — `SettingsScreen.kt:121-127,225-259`
- [x] ⚠︎ Cloud subtitle rules: cloud == null "Not subscribed" (`settings_cloud_not_subscribed`); renewing "Renews on %1$s" (`settings_cloud_renews_on`); active (not renewing) "Active until %1$s" (`settings_cloud_active_until`); else "Expired on %1$s" (`settings_cloud_expired_on`); date = medium localized date of `expiresAt` — `SettingsScreen.kt:247-254`
- [x] Sections card: rows Account, Privacy (signed in only; `needsAccount`), Content, Hydra Classics, App (always) each with icon and chevron, dividers between -> `AppRoute.settingsSection(.account/.privacy/.content/.classics/.app)` — `SettingsScreen.kt:129-141`, `SettingsSectionScreen.kt:47-53`
- [x] Section titles: Account, Privacy, Content, Hydra Classics (`settings_section_classics`), App; icons user, lock, eye, gamepad, info — `SettingsSectionScreen.kt:48-52`
- [x] Spacing: sections card top padding 24dp when signed in, 8dp when signed out — `SettingsScreen.kt:131`
- [x] "Sign out" outline button (error-text color, log-out icon, 48dp) ALWAYS shown, even when signed out — `SettingsScreen.kt:142-161`
- [x] Sign-out confirm alert: title "Are you sure?" (`settings_sign_out_title`), text "Your library is linked with your current account. When signing out, your library will not be visible anymore, and no progress will be saved. Continue with sign out?" (`settings_sign_out_text`); buttons "Sign out" (error color, destructive) / "Cancel" (`settings_cancel`); dialog state survives rotation — `SettingsScreen.kt:167-187`
- [x] Confirm calls `sessionRepository.signOut()` (ends session locally + server) and the app returns to onboarding automatically — `SettingsViewModel.kt:147-150`, `Repositories.kt:610`

### Section screen (shared chrome)
- [x] Route `SettingsSectionRoute(section)` = `AppRoute.settingsSection(SettingsSection)`; top bar with back arrow (a11y "Back" `settings_back`) and the section title; content is a single card of rows (padding 16, top 8) — `SettingsNavigation.kt:27-41`, `SettingsSectionScreen.kt:105-143`
- [x] ⚠︎ If the section needs an account (Account/Privacy) and the user is signed out (e.g. signs out while on it) the screen pops itself — `SettingsSectionScreen.kt:125-128`
- [x] Snackbars via the app host: after a save "Settings saved" (`settings_saved`) or "Couldn't save that. Try again." (`settings_save_failed`) — `SettingsSectionScreen.kt:76-80`
- [x] Row visuals: icon 20dp, title, optional subtitle (secondary), optional trailing text, chevron (hidden for static rows; ↗ external-link icon for web links); min height 64 with subtitle else 56 — `SettingsScreen.kt:261-288`
- [ ] Switch row: whole row toggleable, subtitle always, HydraSwitch; min height 64 — `SettingsScreen.kt:290-314`
  ↳ iOS: only the switch toggles, as in iOS Settings; VoiceOver reads and toggles the row as one switch. Subtitle and layout match.
- [ ] Choice dialog: alert with radio list (selected = current), tap selects AND closes; only "Cancel" button — `SettingsScreen.kt:323-360`
  ↳ iOS: a `Menu` with an inline `Picker` (a check on the current choice); picking closes it, tapping outside cancels, so there is no Cancel button. Not checked: whether picking the current option saves again, as a radio tap does on Android.

### Account section (signed in)
- [x] "Update email": subtitle = current email or "You have not set an email yet" (`settings_no_email`); mail icon; opens account page webview (Email) — `SettingsSectionScreen.kt:151-157`
- [x] "Update password" (key icon, no subtitle) opens account page (Password) — `SettingsSectionScreen.kt:159-163`
- [x] "Delete account" subtitle "Permanently erase your account" (`settings_delete_account_subtitle`), trash icon; opens account page (Delete) — `SettingsSectionScreen.kt:165-170`
- [x] ⚠︎ openAccountPage: asks `sessionRepository.accountUpdateUrl(page, language)` (device language code, "en" if empty); null result -> snackbar "Couldn't open this page. Sign in again and retry." (`settings_account_page_failed`), no sheet — `SettingsViewModel.kt:83-88`, `SettingsSectionScreen.kt:84-86`

### Account update web sheet (`AccountUpdateSheet`)
- [ ] Full-screen dialog (draws under display cutout) with top bar: close X (a11y "Cancel" `settings_cancel`) + title "Update email" / "Update password" / "Delete account"; web view fills the rest; system back navigates web history first, then closes — `AccountUpdateSheet.kt:58-87`, `SettingsSectionScreen.kt:88-103`
  ↳ iOS: `ASWebAuthenticationSession` (`SignInPresenter`), the system browser sheet with its own Cancel and the page host as its title; it has no in-page back.
- [ ] JS + DOM storage enabled; web view dark background — `AccountUpdateSheet.kt:93-95`
  ↳ iOS: the system browser runs JS and storage; its colours follow the system appearance and can't be set by the app.
- [x] ⚠︎ URL routing: navigation to the account-updated callback URL (`isAccountUpdatedCallback` = starts with ACCOUNT_UPDATED) is swallowed; if main frame, triggers done — `AccountUpdateSheet.kt:99-102`, `SessionManager.kt:83`
- [ ] ⚠︎ Non-http(s) schemes ignored; subframe loads allowed; main-frame https to a sign-in host (`isSignInHost`, host or subdomain) stays in the web view; any other main-frame URL opens externally in the browser — `AccountUpdateSheet.kt:103-107`, `SessionManager.kt:85-86`
  ↳ iOS: the session only hands back the `hydralauncher` callback; every other link stays in its browser, which can't pass a URL on to Safari.
- [x] ⚠︎ Done handler: closes sheet, `refreshAccount()` (refetch settings/email), then snackbar "Account data updated successfully" (`settings_account_updated`) for Email/Password; NOT for Delete (no snackbar) — `SettingsViewModel.kt:94-101`
- [x] Close without completing: just dismiss, no refresh — `SettingsViewModel.kt:90-92`
- [x] On release the web view clears cache/history and is destroyed — `AccountUpdateSheet.kt:114-119`

### Privacy section (signed in)
- [x] "Profile visibility": globe icon, trailing text = current label; opens radio dialog with Public / Friends only / Private (labels are hardcoded model strings) -> `setProfileVisibility`; select closes dialog — `SettingsSectionScreen.kt:177-182,226-235`, `User.kt:165-169`
- [x] "Souvenirs visibility" (trophy icon): trailing text = label or nothing if null; same options; dialog current may be null -> `setSouvenirsVisibility` — `SettingsSectionScreen.kt:184-189,236-245`
- [x] "Screenshots visibility" (image icon): row ONLY shown if settings.screenshotsVisibility != null; same options; dialog default Public — `SettingsSectionScreen.kt:190-198,246-255`
- [x] "Screenshot comments": row ONLY shown if screenshotCommentsPolicy != null; trailing = Everyone / Friends only / Nobody (`settings_comments_*`); radio dialog default Everyone -> `setScreenshotCommentsPolicy` — `SettingsSectionScreen.kt:199-207,256-265`, `SettingsScreen.kt:316-321`
- [x] "Accept Hydra Cloud gifts" switch (gift icon), subtitle "Let other users gift you a Hydra Cloud subscription" -> `setAllowCloudGifts` — `SettingsSectionScreen.kt:209-215`
- [x] ⚠︎ Gifts toggle is guarded against double taps (ignored while a save is in flight); other four are fire-and-forget `save {}` (each can overlap) — `SettingsViewModel.kt:115-127,143-145`
- [x] Each privacy save emits one result -> snackbar "Settings saved" / "Couldn't save that. Try again."; no optimistic local update (UI updates when the settings flow re-emits) — `SettingsViewModel.kt:71,107-125`, `SettingsSectionScreen.kt:76-80`
- [x] "Blocked users" (ban icon, chevron) -> `AppRoute.blockedUsers` — `SettingsSectionScreen.kt:217-221`, `SettingsNavigation.kt:43-46`

### Content section
- [x] "Show hidden achievements before unlocking them" switch (trophy icon) + subtitle "Shows their names and descriptions without tapping each one" -> DisplayPreferences.showHiddenAchievementDescriptions — `SettingsSectionScreen.kt:274-280`
- [x] "Autoplay trailers" row (play icon), subtitle = current label (Off / On Wi-Fi only / Always, `settings_autoplay_trailers_*`); opens radio dialog -> `setAutoplayTrailers` — `SettingsSectionScreen.kt:282-287,307-319,57-64`
- [x] ⚠︎ "18+ games" row (eye-off icon), not tappable, "Hidden. ..." or "Shown. ..." from the account (`settings_adult_games*`); a guest sees Hidden; the account is read again when Settings opens — `SettingsSectionScreen.kt`, `SettingsViewModel.kt`
- [x] ⚠︎ "Hide community screenshots on game pages" switch (image icon, subtitle "Only your own screenshots show up on game pages") ONLY when `screenshotsRepository.features.enabled` — `SettingsSectionScreen.kt:296-305`, `SettingsViewModel.kt:66`
- [x] The "18+ games" row comes from the account; the other prefs here are local-only (DisplayPreferencesRepository), no snackbar, no network — `SettingsViewModel.kt:129-141`

### Hydra Classics section
- [x] "Hide the Hydra Classics bookmark" switch (palette icon), subtitle "The striped ribbon in the corner of classics game pages" — `SettingsSectionScreen.kt:325-331`
- [x] "Show classics pages with Logo + Hero" switch (image icon), subtitle "Use the regular game page artwork instead of the cover layout" — `SettingsSectionScreen.kt:333-339`

### App section
- [x] "About Hydra" static row (info icon, no chevron, not tappable): subtitle "Version %1$s" with settings.appVersion — `SettingsSectionScreen.kt:345-351`
- [x] "Usage data" switch (trending-up icon), subtitle "Send usage statistics to help improve Hydra" -> `setUsageAnalytics` (PostHog opt in/out) — `SettingsSectionScreen.kt:353-359`
- [x] "App icon" header, then a card of ten icons in rows of four, in this order: Default, Hydra, Graphite, Bone, Christmas, Cloud, Cloud teal, Cloud Desktop, Neo, Recap 2026 (`SettingsSectionScreen.kt:375-382`, `AppIconPicker.kt:71`, `AppIconPicker.kt:154-193`, `DisplayPreferences.kt:22-33`)
- [x] Access: Cloud, Cloud teal and Cloud Desktop need an active Cloud membership (`settings.cloud?.active`), Neo the `TESTER_NEO` badge, Recap 2026 the `HYDRA_2026_RECAP` badge, the rest are open to everyone, guests included (`DisplayPreferences.kt:35-39`, `SettingsSectionScreen.kt:378`)
- [x] Badge names come from your own profile (`GET users/{id}`, offline copy as fallback), reloaded when sign-in or connectivity changes; a failed load keeps the last names; signed out they're empty (`SettingsViewModel.kt:78-83`, `NetworkProfileRepository.kt:91-96`)
- [x] Cell: 54 pt round icon, label below (labelMedium, SemiBold + muted when selected, Medium + secondary otherwise, disabled colour when locked, one line, ellipsis); the selected one gets a 2.5 pt muted ring 3 pt out that springs in from 85% (damping 0.45, stiffness medium-low) (`AppIconPicker.kt:197-290`)
- [x] Locked icons are desaturated and darkened (300 ms) with a 24 pt badge top-right: lock glyph on the Cloud gradient for Cloud icons, award glyph on the Neo (muted, #7D8190, body) or Recap (#F97316 to #A855F7) gradient (`AppIconPicker.kt:86-111`, `AppIconPicker.kt:293-313`)
  ↳ iOS: darkening is opacity over the card instead of a colour matrix (same look on `surfaceLow`); the award glyph is SF Symbols `rosette`
- [x] Tap an open icon: hop (620 ms) and save the choice; tap a locked one: shake (450 ms), re-check badges for badge icons only, and a snackbar with the reason: "Available to Cloud members", "For players with the Neo tester badge", "For players with the Recap 2026 badge"; a new snackbar replaces the old one; no motion with animations off (`AppIconPicker.kt:138-152`, `AppIconPicker.kt:167-187`, `SettingsViewModel.kt:157-161`)
- [x] Accessibility: "%1$s, selected" for the current icon, "%1$s, locked, %2$s" for a locked one, the name otherwise (`AppIconPicker.kt:220-224`)
- [x] Choice saved on the device (`app_icon`, unknown values read as Default) (`PreferencesDisplayRepository.kt:54`, `PreferencesDisplayRepository.kt:76`)
- [x] Falls back to Default when you sign out or lose access: on session restore and every change of sign-in or of the confirmed membership, a Cloud icon falls back once the membership is confirmed inactive, a badge icon once your badges load without its badge; unconfirmed status keeps the icon (`HydraAppViewModel.kt:64-73`, `DisplayPreferences.kt:41-48`, `AccountRepository.kt:53`, `AccountRepository.kt:71`)
- [ ] Note under the grid, "Your home screen updates a moment after you leave Hydra." (`SettingsSectionScreen.kt:383-388`)
  ↳ iOS: left out. It describes Android's timing, and iOS switches the icon at once, so the sentence would be wrong there
- [ ] Icon art: each icon is the Android adaptive icon's layers (`mipmap-anydpi/ic_launcher_*.xml`, `mipmap-xxxhdpi`) cropped to the 72 dp viewport (`AndroidManifest.xml:28-137`)
  ↳ iOS: an alternate app icon set per icon (`AppIcon-<Name>`, the designer's 1024 px renders of the Android layers, cropped the same way), and the picker tiles are 288 px copies of the same art in SettingsFeature's asset catalog instead of the launcher's own icon. The background dot grid still differs, see Possible gaps
- [x] Applying the icon (`HydraActivity.kt:62-66`, `LauncherIcon.kt`)
  ↳ iOS: `setAlternateIconName` as soon as the saved choice changes while Hydra is active (or when it next becomes active), and iOS shows its own "You have changed the icon" alert, which apps can't suppress. Android switches the launcher alias when you leave the app instead, because Android closes an app whose entry is disabled. A change picked while another is still running waits for it, then applies only if it's still the latest one. If iOS refuses the change, the saved choice goes back to the icon actually shown
- [x] "Language" row (languages icon, external-link icon) after "Usage data": trailing text is the language the app is shown in, named in itself ("Português (Brasil)"), "English" when the device's language isn't one Hydra ships; opens Hydra's own language page in the system settings (`Settings.ACTION_APP_LOCALE_SETTINGS`) — `SettingsSectionScreen.kt:362-373`, `AppLanguage.kt:14-32`
- [x] ⚠︎ Android hides the row below API 33: the per-app language and its settings page only exist from Android 13, and the row doesn't fall back to the phone-wide language settings — `AppLanguage.kt:14-17`
  ↳ iOS: always shown (minimum iOS 26); opens Hydra's page in the Settings app through `UIApplication.openSettingsURLString`
- [x] "Privacy policy" (lock icon, external-link icon) opens `LegalLinks.privacyPolicy()` in the browser; errors swallowed — `SettingsSectionScreen.kt:390-395`
- [x] "Terms of use" (clipboard icon, external-link) opens `LegalLinks.termsOfUse()` — `SettingsSectionScreen.kt:397-402`
- [x] ⚠︎ Legal URL = `https://legal.hydralauncher.gg/{privacy-policy|terms-of-use}.html`; device language "pt" uses `/pt-BR/` prefix — `LegalLinks.kt:6-17`
- [x] Trademark footer text (small, secondary): "Hydra isn't affiliated with Valve, Epic Games or any game publisher. Game names, artwork and trademarks belong to their owners." — `SettingsSectionScreen.kt:404-409`

### Blocked users screen (`AppRoute.blockedUsers`)
- [x] Top bar title "Blocked users" (`settings_blocked_users`) with back (a11y "Back"), then divider — `BlockedUsersScreen.kt:67-81`
- [x] Loads on init (`blockedUsers()`); Loading spinner; load again on Retry — `BlockedUsersViewModel.kt:41-56`, `BlockedUsersScreen.kt:83-85`
- [x] Error: info empty state "Couldn't load blocked users" (`blocked_error_title`), "Check your connection and try again." (`blocked_error_message`), outline "Retry" (`settings_retry`) button — `BlockedUsersScreen.kt:86-99`
- [x] Empty: ban icon, "No blocked users" (`blocked_empty_title`), "People you block show up here, and you can unblock them at any time." (`blocked_empty_message`) — `BlockedUsersScreen.kt:100-105`
- [x] Row: avatar 40, display name (1 line), "Blocked on %1$s" (`blocked_since`, medium date) only when blockedAt > 0; row tap -> `AppRoute.profile(userId:, displayName:, avatarURL:, isCloudSubscriber:)` from the BlockedUser's UserSummary — `BlockedUsersScreen.kt:124-143`, `SettingsNavigation.kt:48-56`
- [x] "Unblock" outline button (`blocked_unblock`, 36dp), disabled while that user's unblock is in flight — `BlockedUsersScreen.kt:144-150`
- [x] ⚠︎ Unblock guard: ignored if already unblocking that id; on success user removed from list (`filterNot` on latest state, safe vs. concurrent updates); on failure list unchanged and unblocking flag cleared — `BlockedUsersViewModel.kt:58-74`
- [x] Snackbar: "%1$s is unblocked" (`blocked_unblocked`, displayName) / "Couldn't unblock. Try again." (`blocked_unblock_failed`) — `BlockedUsersScreen.kt:56-65`, `BlockedUsersViewModel.kt:72`
- [x] No pull-to-refresh, no paging — (module-wide)

### Possible gaps (no iOS equivalent planned)
- `AppRoute.settingsSection`, `.blockedUsers`, `.cloudSaves`, `.profile` all exist: none missing.
- Account update web sheet (`AccountUpdateSheet.kt:58-120`): Android system-back-in-webview (`BackHandler`) -> iOS has no back button; needs an explicit web back/swipe or just close. Cache/history wipe on release (`:114-119`) -> use a non-persistent WKWebsiteDataStore.
- Sign-in hosts and `ACCOUNT_UPDATED` callback matching live in `SessionManager.kt:83-88`; iOS WKWebView needs `decidePolicyFor` equivalent for `hydralauncher://update-account` — no AGENTS.md mention (verify it is ported).
- Locale-based legal URL (`LegalLinks.kt:10-17`).
  ↳ iOS: kept; `LegalLinks` uses `/pt-BR/` for a Portuguese device.
- Account banner scrim (`SettingsScreen.kt:219-223`) and `sharedAvatar` shared-element transition (`:203`) are Android-specific; the avatar transition is left out on purpose, see the shared avatar line in core/ui.
- `ScrollToTopOnTabReselect` (`SettingsScreen.kt:104`): iOS tab-reselect behaviour only implicitly covered.
  ↳ iOS: the root is a `List`, which ignores `scrollToTopOnTabReselect()`'s `ScrollPosition`; it scrolls to its first row through a `ScrollViewReader` instead. HydraUI's `scrollToTopOnTabReselect(firstRow:)` does the same for any `List`, and replaces that reader when Settings adopts it.
- App icon dot grid: the iOS app icons (`ios/App/Assets.xcassets/AppIcon*.appiconset`) draw the background dot grid denser than Android's launcher layers, about 89 px apart at 1024 px against about 114 px, and Hydra and Cloud Desktop have a faint grid that Android's backgrounds don't. Everything else in the art matches. Closes with a re-export that uses Android's spacing and no grid on those two, then the icon art line goes back to `[x]`.

## onboarding (`feature/onboarding`)
Files: OnboardingScreen.kt (OS), OnboardingStage.kt (ST), LibraryWall.kt (LW), SplashTunnel.kt (TU), Companion.kt (CO), HydraMark.kt (HM), OnboardingMotion.kt (OM), OnboardingViewModel.kt (VM), SignInSheet.kt (SI). The "Hydra Companion" design: a splash (stripes tunnel, then the mascot), then three steps on one shared stage. Not an AppRoute: shown by `HydraApp` when `launchState == Onboarding` (no session / not completed); analytics and the finishing haptic live in the app shell.

### Launch gating / data
- [x] Entered via `LaunchState.Onboarding` -> `OnboardingRoute()` (full-screen; not a route case) — `HydraApp.kt:129`
  ↳ iOS: RootView shows `OnboardingScreen` while there's no session or onboarding isn't complete (`-HydraOnboarded NO` on fakes)
- [x] ⚠︎ ViewModel init: Hot Now catalogue `take = 24` (first emission only, failures -> empty), drop genre "Utilities" (case-insensitive), then blank covers, distinct by id, take 19; in parallel the Classics search page (blank query, skip 0), same cover filter, take 10, waited for at most 1,000 ms after the hot list, else empty — `OnboardingViewModel.kt:45-68,91-93`
  ↳ iOS: fetched in `start()` (the screen's task), not init, per AGENTS; a classics request past the grace is cancelled so it can't hold `start()` up
- [x] Sign-in URL = `sessionRepository.signInUrl(deviceLanguage)` computed at VM creation — `OnboardingViewModel.kt:43`
- [x] Nothing waits for covers: the splash starts at once and covers fade in on the wall as they load (500 ms) — `LibraryWall.kt:136-145`

### Splash
- [x] Clock: one ms clock from 0, capped at 50 ms per frame, paused while the sign-in sheet is open; `END = 3,300`, tunnel starts 500, fades in 800 ms, fades out over 800 ms after `END`, removed at `GONE = 4,100`; step 1 starts at `END` — `OnboardingMotion.kt:11-60`, `OnboardingScreen.kt:156-161,183-186`
  ↳ iOS: `StageClock`, a `CADisplayLink` that runs from the screen's task
- [x] ⚠︎ Animations off: no splash, opens on step 1 with the clock at `GONE` and nothing moving — `OnboardingScreen.kt:155-157`, `OnboardingMotion.kt:48-51`
  ↳ iOS: Reduce Motion does the same, and step changes don't animate
- [x] Tunnel: full-screen shader of 48 bending stripes with travelling light pulses, revealed over 1.2 s, drained from 1.3 s with an ease-out that ends at `END` while the layer keeps rendering through its fade (619483a, 911cf7c); centred at 396/844 of the height; dark vignette (170 dp) and a 25% veil over it — `SplashTunnel.kt:38-78,156-174,199-201,267-353`
  ↳ iOS: the same fragment shader in Metal on an `MTKView`, compiled at runtime from source so the build needs no Metal toolchain
- [x] ⚠︎ Tunnel resolution: at most 2 buffer pixels per dp; after 4 frames slower than 28 ms in a row it halves, down to 0.5 — `SplashTunnel.kt:143,176-185,195-198`
  ↳ iOS: per point, the same thresholds (`PixelRatio`)
- [x] Companion on the splash: the mark (85×78 viewport, two tilted eyes) fades and grows in (100 ms, 900 ms), glances left and right (900 ms + 2,200 ms), double-blinks (1,500 ms + 1,600 ms) — `Companion.kt:43-50,74-100`, `HydraMark.kt:13-64`
- [x] "Hydra Companion" word mark (30 sp bold, "Companion" light placeholder), 70 dp under the mark, rises 14 dp and unblurs from 1,900 ms over 1,000 ms, fades out 500 ms on step 1 — `Companion.kt:119-145`
  ↳ iOS: the blur is a SwiftUI blur at half Android's radius, which looks the same

### Stage and steps
- [x] Three steps (Library, Friends, Account), one stage; swipe changes step (56 dp or a 400 dp/s fling, horizontal only, flipped for RTL); disabled during the splash and while signing in — `OnboardingScreen.kt:162-165,235-253`
  ↳ iOS: a drag gesture on the whole screen with the same thresholds
- [x] System back on steps 2-3 goes back a step — `OnboardingScreen.kt:165`
  ↳ iOS: iOS has no system back; the bar's Back and a swipe do it
- [x] ⚠︎ Stage frame: stage of 390×432 dp (372 used) between the bar (status bar + 44 dp) and the copy top (+10 dp), scaled to fit, at most 1.5×; below 0.4× there's no room and the wall and stage aren't drawn at all (7890228) — `OnboardingStage.kt:88-103,111`, `LibraryWall.kt:131`
  ↳ iOS: `StageFrame`; on an iPhone SE the stage shows at the default text size and goes away at the accessibility sizes
- [x] Stage art: dotted plate and a soft top light on every step, faded in at the top (88 dp) and bottom (from 312 dp); two slowly turning squares from step 2 (30%, 800 ms) — `OnboardingStage.kt:117-189`
- [x] Library wall (step 1): an endless 8×8 grid of covers (92×138, 10 gap, three 2×2 large covers) turned -24°, leaned back 22° with 1,100 perspective, scrolling one grid every 42 s; fades in 900 ms on step 1, zooms 0.82 -> 1 -> 1.25 over 1,300 ms; shaded under the bar and into the copy — `LibraryWall.kt:59-119,121-186,188-260`
  ↳ iOS: Core Animation layers with the same projection (scroll and zoom run in the render server); covers drawn once into rounded tiles; checked by overlaying Android's projection on both apps' screenshots
- [x] Wall covers: hot games interleaved with classics; large covers are the first game, the first classic (else the third game), the second game; classics are drawn on a blurred, dimmed backdrop with the art fitted at 70%×76% with a shadow — `LibraryWall.kt:74-119,262-343`
  ↳ iOS: the backdrop skips the 1.1 saturation boost
- [x] Friends (step 2): three rings (92, 148 dashed, 212 dp) turning at 44, 68 and 96 s, nine pixel-art avatars (online dots, cover or trophy badges), "You" in the middle; cards for Mariana (first game or "Playing now"), kaique ("New achievement") and Luma ("<second game> · 3h 40m" or "3h 40m"); a card fades out while it would overlap "You" or the inner ring; the orbit restarts each time the step reappears; fades 700 ms, zooms 0.7 -> 1 -> 1.3 over 1,100 ms — `OnboardingStage.kt:193-475`
- [x] Account (step 3): "Where your games come from" over Steam, Epic Games and Your PC chips, dashed lines flowing into a pulsing Hydra pill and down to "This phone / Waiting for sign in" with a spinner; fades in 600 ms and rises 16 dp over 900 ms, both after 150 ms — `OnboardingStage.kt:493-660`
- [x] Companion docks top centre (barTop + 22, 0.3×, soft glow) as step 1 starts and watches each step (gaze 1.3, 1.6, 1.5); every step change makes it hop (700 ms) and squint; it blinks every 4.8 s — `Companion.kt:38-116`

### Controls (fixed slots)
- [x] Bar (48 dp under the status bar): Back (chevron, "Back") on steps 2-3, "Skip" to step 3 on steps 1-2, fades in 600 ms — `OnboardingScreen.kt:468-492`
  ↳ iOS: Back is the plain icon button, Skip the text button; the bar stops growing at the largest non-accessibility text size, with the large content viewer
- [x] Copy: eyebrow, two-line title (28 sp bold, second line light placeholder), body; all three stacked so the block is as tall as the longest and the button never moves; the shown one fades (500 ms) and slides 12 dp (700 ms); each scrolls on its own when the text is too big — `OnboardingScreen.kt:323-394`
- [x] Step indicator: three 3 dp bars (22 dp for the current, filled up to it), at the current copy's top right, "Step %1$d of %2$d" — `OnboardingScreen.kt:396-414`
  ↳ iOS: not tappable, as on Android now
- [x] Button: "Continue" on steps 1-2, "Sign in" on step 3, 52 dp, fades in on step 1; Sign in only acts once the step's note has faded in — `OnboardingScreen.kt:271-321`
- [x] Footnote under the button, always taking its space: "Opens %1$s in a secure window" with a lock, or red "Couldn't finish signing in. Try again." (announced), plus "Terms of use · Privacy policy" opening `LegalLinks`; shown on step 3 only — `OnboardingScreen.kt:416-466`
  ↳ iOS: "Returning to Hydra…" with a spinner also shows in this slot (see the sign-in sheet); the links keep the footnote's size but get a bigger touch area

### Sign-in sheet (hosted web sign-in, also sign-up)
- [ ] Opening: `signInOpen = true`, `signInFailed = false`; scrim fades in 300 ms (out 260); sheet slides up 420 ms EasePop (out 260 ms EaseIn) — `OnboardingViewModel.kt:72`, `OnboardingScreen.kt:211-231`
  ↳ iOS: the flags match; the scrim and slide are the system `ASWebAuthenticationSession` sheet's own
- [ ] Sheet: rounded top 16dp, 8dp below status bar; header bar 56dp: close X (a11y "Close sign-in" `onboarding_close_sign_in`), title "Sign in to Hydra", sub-line = lock icon (a11y "Secure connection" `onboarding_secure_connection`) + current page host (1 line ellipsis) — `SignInSheet.kt:89-130`
  ↳ iOS: the system sheet draws its own bar (Cancel, the page's host); no Hydra header
- [x] While `returning`: sub-line replaced by spinner + "Returning to Hydra…" (`onboarding_returning`, CloudText color) — `SignInSheet.kt:118-122`
  ↳ iOS: the system sheet closes as it hands back, so the spinner and "Returning to Hydra…" show in the note row under Sign in, and stay until the app has left onboarding
- [ ] 2dp BrandTeal progress bar under header, visible only while 1..99% loaded (fades) — `SignInSheet.kt:131-134,172-175`
  ↳ iOS: the system sheet shows its own loading
- [x] ⚠︎ Web view starts from a clean slate: all cookies and web storage deleted each time it is created; JS + DOM storage on; clears cache/history when released (tokens may pass via `oauth_payload` URL) — `SignInSheet.kt:139-142,148-149,180-186`
  ↳ iOS: an ephemeral `ASWebAuthenticationSession` (`prefersEphemeralWebBrowserSession`)
- [ ] ⚠︎ Back: web back if possible else close sheet — `SignInSheet.kt:84-87`
  ↳ iOS: no system back; the system sheet has its own controls
- [ ] ⚠︎ Auth callback (`hydralauncher://auth?...`, `isAuthCallback`) is intercepted, never loaded; only accepted if main-frame AND the current page host equals the sign-in host (case-insensitive) — `SignInSheet.kt:153-158`
  ↳ iOS: the sheet catches the `hydralauncher` scheme itself and the result goes through `isAuthCallback`; the sheet doesn't say which page navigated, so the main-frame and host check can't be made
- [ ] ⚠︎ Other schemes (hydralauncher://update-account, intent://) ignored; subframes allowed; main-frame https to a sign-in host (`isSignInHost`) stays in the view; any other main-frame link opens in the external browser — `SignInSheet.kt:159-165`
  ↳ iOS: the system sheet is a full browser: other hosts load in it, and any other `hydralauncher:` URL ends it as a failed sign-in
- [ ] Host label updates on each page start — `SignInSheet.kt:167-169`
  ↳ iOS: the system sheet shows the page's host itself
- [x] ⚠︎ App deliberately registers no `hydralauncher://` intent filter so tokens can't be stolen by other apps — `SignInSheet.kt:56-63`
  ↳ iOS: no `CFBundleURLTypes`: the auth session catches the scheme itself
- [x] Close X: `signInOpen=false, returning=false` — `OnboardingViewModel.kt:74`
  ↳ iOS: Cancel in the system sheet
- [x] ⚠︎ onAuthCallback: ignored if already `returning`; sets returning; `completeSignIn(url)` parses tokens; success -> `onboardingRepository.complete()` (app leaves onboarding to Home by itself), sheet closed; failure (payload unreadable) -> sheet closed, `signInFailed = true` (shows red note on step 3) — `OnboardingViewModel.kt:76-89`
  ↳ iOS: after a sign-in the page stays locked on "Returning to Hydra…" until the app has left onboarding, and Sign in can't open again, so `onFinished` runs once
- [x] No explicit "skip onboarding without account" path: only completing sign-in calls `complete()` — `OnboardingViewModel.kt:92`
- [x] Back handler for steps is disabled while sign-in is open (sheet's own handler wins) — `OnboardingScreen.kt:162-165`
  ↳ iOS: the system sheet is modal, so nothing behind it can be used

### Possible gaps (no iOS equivalent planned)
- Android system-back handling (`OnboardingScreen.kt:165`, `SignInSheet.kt:84-87`): iOS has no back; the bar's Back and a swipe change steps, and the system sign-in sheet has its own controls.
- The web view's main-frame and host check on the auth callback (`SignInSheet.kt:153-158`): `ASWebAuthenticationSession` doesn't say which page navigated.

## Cross-cutting gaps (highest value)

Android behaviour with no iOS plan evident in `ios/AGENTS.md` / `AppRoute.swift`:

- [ ] Tablets: Android's wide layouts run on tablets.
  ↳ iOS: iPhone only for the first App Store release (`TARGETED_DEVICE_FAMILY = 1`), by product decision: the iPad layout hasn't been checked, and Apple doesn't let a released app drop iPad. An iPad can still install the iPhone app. The wide layouts and the iPad orientations stay in the code; to bring iPad back, set the family to `"1,2"`, check the wide-layout lines here and add iPad screenshots in App Store Connect.
- [x] ⚠︎ Chat message sound (`ChatMessageSound.kt:12`, `HydraAppViewModel.kt:57`): no AVAudio use found in `ios/`.
  ↳ iOS: `App/Sound/ChatMessageSound.swift` preloads the same `chat_message.wav` at volume 0.35, one stream (a new message restarts it), under the ambient session (mixes with other audio, silenced by the ring/silent switch, as `USAGE_NOTIFICATION_COMMUNICATION_INSTANT`). `TabShell` plays it for every `chat.incomingMessages()` value, a no-replay `SharedSignal` like Kotlin's `MutableSharedFlow`. Full-screen trailers switch the session to playback and back (`TrailerAudioSession.enterPlayback`/`leavePlayback`).
- [x] ⚠︎ Replace-top-route navigation: Surprise game (`GameNavigation.kt:42`), screenshot prev/next (`ScreenshotsNavigation.kt:31-34`), `navigateBackToGame` (`GameNavigation.kt:49`) need pop/replace actions; `AppRoute` only pushes.
  ↳ iOS: closed in the shell: `@Environment(\.stack)` has `replaceTop(_:)` and `backOrPush(to:orPush:)`, both through the settle gate (`TabNavigation`). The game and screenshots features still have to call them.
- [x] ⚠︎ "Select tab" actions from deep inside screens (profile Edit sheet "Settings" link `HydraApp.kt:346-348`; own-friends strip View all/Add `ProfileScreen.kt:937,944`): `\.selectTab` exists, but no route case covers it.
  ↳ iOS: closed: `\.selectTab` drops the chosen tab's pushed screens before selecting it, so its section shows from any depth; the tab left keeps its stack (iOS tab conventions). No route case is needed.
- [x] Push tap routing and stale-push replay guard (`PushEffects.kt:60`, `PushIntents.kt:9`, `MainActivity.kt:45`); notification channels (`PushNotifier.kt:28`); push registration retry backoff 5 s to 5 min (`PushRegistrar.kt:35,49`).
  ↳ iOS: tap routing (on top of the shown stack, chats single-top, recipient checked), replay (iOS delivers each tap once) and the 5 s ×2 to 5 min backoff match. There are no channels: the server's `thread-id` groups pushes and `apns-collapse-id` replaces all but chat messages (`PUSH_BACKEND.md`).
- [x] Cloud gift prompt is an app-root overlay, not a route (`CloudGiftPrompt.kt:47`, `HydraApp.kt:392`); onboarding gate is `LaunchState.Onboarding` (`HydraApp.kt:129`).
  ↳ iOS: `.cloudGiftPrompt` sits over the tabs; `AppShellModel.launch` gates onboarding.
- [ ] Save-to-photos and share for screenshots (`ScreenshotExport.kt:18,55-92`, copy "Saved to Pictures/Hydra" must change); share profile (`ProfileScreen.kt:1612`); photo pickers (profile, chat, artwork); chat paste of GIFs/stickers (`ConversationScreen.kt:930-942`).
  ↳ iOS: screenshots done: Save to device asks for Photos add-only access on the tap (`NSPhotoLibraryAddUsageDescription`), then downloads (32 MB cap) and adds the image with `PHAssetCreationRequest`; copy "Saved to Photos", and a refusal says "Allow Hydra to add photos in Settings to save screenshots." (iOS only: MediaStore needs no permission). Share is a `ShareLink` sending `screenshot-<id>.<png|webp|jpg>` from a temp folder swept after a day. Checked end to end with `-HydraOpen screenshot.save` (prompt, saved, refused).
  ↳ iOS: share profile done: `ShareLink` with "Add me on Hydra! My friend code is %1$s" or "%1$s on Hydra. Friend code: %2$s". Pickers: profile done (`PhotosPicker`, then the crop); artwork done (`PhotosPicker`; the upload is typed by its own bytes, PNG, JPEG, WebP and GIF as they are, anything else redrawn as JPEG).
  ↳ iOS: the chat picker and the chat paste of GIFs and stickers belong to the chat review.
- [x] Image crop pipeline: 2048 px downsample, EXIF fix, PNG if alpha else JPEG q0.9 (`ImageCrop.kt:82-133`).
  ↳ iOS: `Profile/ImageCrop.swift`: ImageIO decodes upright (`kCGImageSourceCreateThumbnailWithTransform`) at most 2048 px on the long side, never scaled up; the crop renders at the spec's size (avatar 512², banner 1600×400) at 8 bits a channel in sRGB, then PNG when the picture has an alpha channel, else JPEG at 0.9. GIFs skip the crop and go up as they are, under the target's byte limit. Deviation: Android halves by powers of two until the long side fits (a 3000 px photo decodes at 1500 px); iOS scales to exactly 2048, so the crop has more pixels to work with and the output size is the same.
- [ ] Artwork-derived accent for Add-to-library button (`ArtworkAccent.kt:41`); trailer player + `autoplayTrailers` unmetered rule (`TrailerPlayer.kt:42`); fullscreen media orientation unlock (`MediaCarousel.kt:244`); home hero gyroscope tilt (`DeviceTilt.kt:32`).
  ↳ iOS: the game parts are done. Accent: `ArtworkPalette` walks AndroidX Palette step for step over the hero (256 px, then about 112² px), vibrant → dark vibrant → dominant, and `ArtworkAccent.normalise` keeps Android's HSL rules and contrast ink: white or `#151515` text, whichever passes 4.5, set on the label by hand because the button's own luminance rule disagrees on mid tones. Trailers: `AVPlayer`, autoplay for Always, or Wi-Fi only while unmetered; inline muted and looping; full screen switches the audio session to playback. Fullscreen media unlocks rotation through `OrientationLock` and locks back on close.
  ↳ iOS: the home hero tilt is ported (`Home/DeviceTilt.swift`, `TiltFilter`, same constants as `DeviceTilt.kt`); checking it belongs to the home review.
- [x] HTML rendering (system requirements `GameScreen.kt:1308`, gift message `CloudScreens.kt:975-984`) and Markdown renderer for recompilations (`RecompilationScreen.kt:528-574`).
  ↳ iOS: one HTML path, `AttributedString.fromHtml` (`HydraUI/Support/HTMLText.swift`, compact mode like `Html.fromHtml`), used by the system requirements, the gift message (plain text in curly quotes, trimmed, as Android's `.toString().trim()`), review text and screenshot comments. The recompilation README and release notes render through `MarkdownParser` and `MarkdownView` (headings, lists, quotes, code, tables, dividers; inert links; HTML blocks dropped; images at most the column width). Seen with `-HydraRoute cloudGift` and `-HydraRoute recompilation`.
- [x] WebView sign-in: `hydralauncher://auth` / `update-account` callback interception, host check, cache wipe (`SignInSheet.kt:139-158`, `SessionManager.kt:83-88`, `AccountUpdateSheet.kt:114-119`).
  ↳ iOS: an ephemeral `ASWebAuthenticationSession` catches every `hydralauncher:` URL and starts with no cookies or storage (`SignInPresenter`). It can't tell which page sent the callback, so Android's "only from the auth page" check can't be made.
- [x] Chat keyboard-height emoji panel (`ConversationScreen.kt:1019-1065`); `BackHandler` closers (search, emoji panel, badges sheet, onboarding) need explicit controls.
  ↳ iOS: search and badges done. The library (`LibraryScreen.kt:418`) and friends (`FriendsScreen.kt:277`) searches have an X at the field's end that clears and closes them; the achievements search (`AchievementsScreen.kt:307`) and game Properties (`GameProperties.kt:98`) are pushed pages with the back button and edge swipe. The badges sheet (`ProfileBadges.kt:151`) is a `NavigationStack` inside the sheet, so the detail goes back with its "All badges" button or the edge swipe. The account update page (`AccountUpdateSheet.kt:60`) is the system web sheet with its own Cancel. The shell's back-to-Home (`HydraTabsShell.kt:43`) has no iOS counterpart: iOS has no system back on a tab root.
  ↳ iOS: the chat emoji panel is done (keyboard-height, hand-off, closed by the keyboard button), and onboarding's system back (`OnboardingScreen.kt:165`) is the bar's Back and a swipe.
- [x] Image prefetch rules: unmetered only, 3 s settle, 70% cache share (`ImagePrefetcher.kt:40`); portrait lock (`AndroidManifest.xml:24`); animated banners shown as still frame (`FriendsScreen.kt:893`).
  ↳ iOS: prefetch done, started at launch (`HydraApp`): `ImagePrefetchURLs` builds your avatar and banner (only with a friend code), every cover, then heroes and logos, and an empty list while offline or metered; `RemoteImagePrefetcher` waits 3 s for a list to settle, re-checks unmetered before each URL, skips what's on disk and stops past 70% of the disk cache. Timing matches Kotlin's `debounce` + `collectLatest`: `run` keeps a settle task, restarted by every new list, and a download task, replaced only when a list has settled, so a list arriving mid-download doesn't stop it; the replaced download winds down before the next starts, and a list still settling when the updates end goes at once, as `debounce` emits its last value. Still-frame friend banners done: the friend row asks `RemoteImage(url, still: true)`, cached in memory as `url#still` like Android (the bytes on disk are shared).
  ↳ iOS: iPhone is portrait only (full-screen media unlocks rotation, as Android).
  ↳ iOS: animation done. Android animates everywhere else (coil-gif in `core/designsystem` adds Coil 3's animated decoder through ServiceLoader; `FriendsScreen.kt:896` is the only `BitmapFactoryDecoder`), so badges ("PNG, WebP or animated GIF", `User.kt:104`), profile banners, avatars and chat GIFs move. `RemoteImage` shows the first frame as soon as it loads, then plays GIF, WebP and HEIF sequences with more than one frame (`CGImageSourceGetCount > 1`; APNG stays still, as on Android) through `AnimatedImageView`, a `UIImageView` running a discrete keyframe animation, so every frame keeps its own delay; delays of 0.02 s or less play at 0.1 s, as in browsers. It loops forever, as Coil does. Layout, placeholder and failure are the still's. Memory: frames decode at the view's pixel size (rounded up to 64 px, never above the source), shrink further when all of them would pass half of the 96 MB animated memory budget (its own LRU, next to the stills'), and a view drops its frames when it leaves the screen. Reduce Motion shows the first frame (an iOS addition: Coil ignores "Remove animations"). Seen playing in the simulator with the catalog's generated GIF (`PreviewAnimation`).
- [x] VoiceOver equivalents of TalkBack custom actions (`LibraryScreen.kt:489`, `CollectionOrderSheet.kt:91`); Dynamic Type equivalent of the large-text layout (`BoardUi.kt:125`); filter/search state restoration after process death (`LibraryViewModel.kt:100`).
  ↳ iOS: VoiceOver done. These are the only two `CustomAccessibilityAction` sites in the Kotlin: every library card offers "Sync library" (VoiceOver can't pull to refresh either), and every reorder row offers "Move up" and "Move down". Long presses are named actions through `combinedClickable(onLongClickLabel:)`. Dynamic Type done: `isLargeText()` (fontScale > 1.3) has two callers. Board rows stack the amount under the name from `.xxxLarge` (about 1.35×) and move down by what the rank pill grows (`@ScaledMetric`). The period switch is a toolbar `Menu`, so there's no header row to stack (the leaderboards section's accepted deviation).
  ↳ iOS: library restoration done. The query, category, consoles, sources, sort, collection and view mode go to `@SceneStorage("library.filters")` on every change. They come back before the first load when iOS ends the app in the background, and are dropped when the person closes it from the app switcher, as Android drops saved state when the task is swiped away (`-HydraOpen library.restored`). A restored query shows like a submitted one: the grid is filtered and the field stays folded into the search button.
  ↳ iOS: back-stack restoration done. Each tab's pushed screens are saved in `@SceneStorage("hydra.navigation")` (`SavedNavigation`: versioned JSON of `AppRoute`'s own stable encoding, written on every push and pop and as the app leaves the screen, empty when nothing is pushed), and `RootView` restores them before the tabs' first frame (`TabNavigation(paths:)`). It restores only when the launch goes straight to the tabs (onboarding, so a first run, a sign-out or a guest asking to sign in, drops the save) and only for the session that saved it: the save's owner, the signed-in user's id or the guest, must match who's signed in now, confirmed within a second, else nothing comes back. A guest's stacks stop before the first account-only screen (`AppRoute.needsAccount`); a route this build can't read is dropped with every screen pushed after it, and another format version drops the whole save. `-HydraRoute` wins, and fake runs restore only with `-HydraRestore YES`.
  ↳ iOS: pushed screens' `SavedStateHandle` state comes back with them through `@RouteSaved("key")` (HydraUI `RouteStateStore`, saved with the paths, one set of values per screen even for the same route pushed twice, forgotten when the screen is popped or replaced). Wired where Android keeps more than the route: Search (query, submitted, mode), achievements (filter, sorts, revealed, query, plus the open search) and compare (filter, sort, query, revealed). Boards, reviews and screenshots keep only their route in `SavedStateHandle`, so restoring the route restores them as on Android. Not kept: other screens' `rememberSaveable` state (the profile's tab and sheets, open dialogs, sheet drafts), which starts fresh.
  ↳ iOS: checked on the simulator with a real relaunch: launch, send the app to the background (`simctl launch … com.apple.Preferences`), wait, `simctl terminate`, wait a second, `simctl launch`. The order matters: a run killed in the foreground never writes its scene state, and a run launched straight after such a kill didn't either, so the next launch gets an older save. Search (submitted query) and achievements (Locked filter) came back; a relaunch signed out, with `-HydraRoute`, or as a fake run without `-HydraRestore` started fresh. Not checked: an app-switcher swipe, which should drop the save (as for `library.filters`).
