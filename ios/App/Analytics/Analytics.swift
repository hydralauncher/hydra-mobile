import Foundation
import Darwin
import UIKit
import os
import PostHog
import HydraData
import HydraModel
import HydraUI

/// Usage analytics on PostHog. Android's `Analytics`: a handful of events (`app_start`,
/// `sign_in`, `sign_out`, `push_open`, `ui_summary`, `update_installed`) and screen views, from a
/// share of installs the remote settings file picks, capped per day, never with device details.
/// Off in Debug builds and whenever the token or settings URL is missing (staging builds), and
/// whenever the person turns usage analytics off in Settings.
final class Analytics {
    /// Android's `BuildConfig.POSTHOG_TOKEN` / `ANALYTICS_CONFIG_URL`, from the Info.plist keys the
    /// build settings `HYDRA_POSTHOG_TOKEN` / `HYDRA_ANALYTICS_CONFIG_URL` fill in.
    struct Settings {
        var token: String
        var configURL: String

        static func from(_ bundle: Bundle) -> Settings {
            Settings(
                token: (bundle.object(forInfoDictionaryKey: "HydraPostHogToken") as? String) ?? "",
                configURL: (bundle.object(forInfoDictionaryKey: "HydraAnalyticsConfigURL") as? String) ?? ""
            )
        }
    }

    private static let host = "https://posthog.hydralauncher.gg"
    private static let keyBucket = "hydra_analytics.bucket"
    private static let keyIdentifiedAs = "hydra_analytics.identified_as"
    private static let keyLastVersion = "hydra_analytics.last_version"
    /// PostHog's on-disk queue folder, inside `Application Support/<bundle id>/<token>/`.
    private static let queueFolder = "posthog.queueFolder.uuid"
    private static let signedOut = ""
    private static let maxStartMillis: Int64 = 60_000
    private static let settingsTimeout: TimeInterval = 15
    private static let backgroundGrace: Duration = .seconds(2)
    /// How long the summary sent on leaving the app may keep it running to reach the network.
    private static let flushGrace: Duration = .seconds(5)

    private static let logger = Logger(subsystem: "gg.hydralauncher.mobile", category: "Analytics")

    private let settings: Settings
    private let available: Bool
    private let displayPreferences: any DisplayPreferencesRepository
    private let session: any SessionRepository
    private let profile: any ProfileRepository
    private let appForeground: AppForeground
    private let store: any KeyValueStore
    private let dailyLimit: DailyEventLimit
    private let bundle: Bundle
    private let clock = ContinuousClock()
    private let launchedAt: ContinuousClock.Instant

    private var sampling: Sampling?
    /// `whenOn` actions waiting for the first sampling decision.
    private var waiting: [(Sampling) -> Void] = []
    private let summary = UiSummary()
    private var startReported = false
    private var waitingForScreen: [() -> Void] = []
    private var configured = false
    private var user: String?
    private var observation: Task<Void, Never>?

    init(
        dependencies: HydraDependencies,
        appForeground: AppForeground,
        store: any KeyValueStore = UserDefaultsKeyValueStore(),
        bundle: Bundle = .main
    ) {
        let settings = Settings.from(bundle)
        self.settings = settings
        #if DEBUG
        available = false
        #else
        available = !settings.token.isEmpty && !settings.configURL.isEmpty
        #endif
        displayPreferences = dependencies.displayPreferences
        session = dependencies.session
        profile = dependencies.profile
        self.appForeground = appForeground
        self.store = store
        self.bundle = bundle
        dailyLimit = DailyEventLimit(store: store)
        launchedAt = clock.now
        if !available { sampling = .off }
    }

    func start() {
        guard available, observation == nil else { return }
        observation = Task {
            await withDiscardingTaskGroup { group in
                group.addTask { await self.followUsageSetting() }
                group.addTask { await self.followUser() }
                group.addTask { await self.followForeground() }
            }
        }
    }

    /// The app showed its first screen (onboarding or the tabs).
    func started() {
        if startReported { return }
        startReported = true
        whenOnScreen {
            let startMillis = self.startMillis()
            self.capture("app_start", properties: (0...Self.maxStartMillis).contains(startMillis) ? ["start_ms": startMillis] : [:])
            self.whenOn { self.reportUpdate() }
        }
    }

    func screen(_ name: String) {
        let name = AnalyticsRules.validScreenName(name)
        whenOnScreen {
            self.summary.show(name, now: self.now())
            self.whenOn(detail: true) { PostHogSDK.shared.screen(name) }
        }
    }

    func whenOnScreen(_ report: @escaping () -> Void) {
        if appForeground.isForeground, waitingForScreen.isEmpty { return report() }
        waitingForScreen.append(report)
        guard waitingForScreen.count == 1 else { return }
        Task {
            for await foreground in appForeground.foreground where foreground { break }
            let reports = waitingForScreen
            waitingForScreen = []
            reports.forEach { $0() }
        }
    }

    func pushOpened(kind: String) {
        capture("push_open", properties: ["kind": kind])
    }

    // MARK: Following the app

    private func followUsageSetting() async {
        var last: Bool?
        for await preferences in displayPreferences.preferences {
            let enabled = preferences.usageAnalytics
            if enabled == last { continue }
            last = enabled
            await setEnabled(enabled)
        }
    }

    private func setEnabled(_ enabled: Bool) async {
        summary.restart(now: now())
        if !enabled {
            setSampling(.off)
            if configured {
                PostHogSDK.shared.optOut()
                PostHogSDK.shared.reset()
                store.removeValue(forKey: Self.keyIdentifiedAs)
            }
            deleteQueuedEvents()
            return
        }
        let next = await fetchSampling()
        if next.usage {
            if !configured { configure() }
            PostHogSDK.shared.optIn()
            identify()
        }
        setSampling(next)
    }

    private struct UserInputs {
        var restored: Bool?
        var signedIn: Bool?
        var me: UserProfile??
    }

    private var userInputs = UserInputs()
    private var reportedUser: String?

    /// Android's `followUser`: `combine(restored, signedIn, me)` to the public id, or "" signed out.
    private func followUser() async {
        await withDiscardingTaskGroup { group in
            group.addTask { await self.followRestored() }
            group.addTask { await self.followSignedIn() }
            group.addTask { await self.followMe() }
        }
    }

    private func followRestored() async {
        for await restored in session.restored {
            userInputs.restored = restored
            userChanged()
        }
    }

    private func followSignedIn() async {
        for await signedIn in session.signedIn {
            userInputs.signedIn = signedIn
            userChanged()
        }
    }

    private func followMe() async {
        for await me in profile.me() {
            userInputs.me = .some(me)
            userChanged()
        }
    }

    private func userChanged() {
        guard let restored = userInputs.restored, let signedIn = userInputs.signedIn, let me = userInputs.me else { return }
        let current: String?
        if !restored {
            current = nil
        } else if !signedIn {
            current = Self.signedOut
        } else if let id = me?.user.id, !ProfileRepositoryConstants.placeholderIds.contains(id) {
            current = AnalyticsRules.publicID(id)
        } else {
            current = nil
        }
        guard let current, current != reportedUser else { return }
        let before = reportedUser
        reportedUser = current
        if before != nil, current == Self.signedOut {
            sendSummary()
            capture("sign_out")
        }
        user = current
        whenOn { self.identify() }
        if before == Self.signedOut { capture("sign_in") }
    }

    /// Android's `followForeground`: leaving the app sends the summary after a short grace, which
    /// coming back within it cancels (`collectLatest`). iOS suspends a backgrounded app within
    /// seconds, so the wait runs inside a background task.
    private func followForeground() async {
        var pending: Task<Void, Never>?
        for await foreground in appForeground.foreground {
            pending?.cancel()
            pending = nil
            let now = now()
            if foreground {
                summary.resume(now: now)
            } else {
                summary.pause(now: now)
                pending = Task { await self.sendSummaryAfterGrace() }
            }
        }
        pending?.cancel()
    }

    private func sendSummaryAfterGrace() async {
        let backgroundTask = BackgroundTask(name: "Analytics summary")
        defer { backgroundTask.end() }
        do {
            try await Task.sleep(for: Self.backgroundGrace)
        } catch {
            return
        }
        sendSummary()
        try? await Task.sleep(for: Self.flushGrace)
    }

    // MARK: PostHog

    private func configure() {
        let common: [String: String] = [
            "app": "mobile",
            "environment": "production",
            "platform": "ios",
            "locale": AnalyticsRules.language(DeviceLocale.current.language.languageCode?.identifier ?? ""),
            "app_version": appVersion(),
        ]
        let config = PostHogConfig(projectToken: settings.token, host: Self.host)
        config.captureApplicationLifecycleEvents = false
        config.captureScreenViews = false
        // No autocapture of any kind (screens, push subscriptions and opens, taps): Android turns
        // each off; on iOS they all hang on swizzling.
        config.enableSwizzling = false
        config.capturePushNotificationSubscriptions = false
        config.capturePushNotificationOpened = false
        config.captureElementInteractions = false
        config.captureSwiftUIElementInteractions = false
        config.rageClickConfig.enabled = false
        config.preloadFeatureFlags = false
        config.sendFeatureFlagEvent = false
        // Android also turns surveys and session replay off. Here session replay and error
        // autocapture are off by default, and surveys aren't built: Xcode builds the package
        // without its `Surveys` trait, so `config.surveys` doesn't exist. If it ever does, set it false.
        config.personProfiles = .identifiedOnly
        let dailyLimit = dailyLimit
        config.setBeforeSend { event in
            let allowed = event.event == AnalyticsEvent.identify || dailyLimit.take(detail: event.event == AnalyticsEvent.screen)
            guard allowed else { return nil }
            var properties = event.properties
            for key in AnalyticsEvent.deviceDetails { properties.removeValue(forKey: key) }
            properties.merge(common) { _, new in new }
            event.properties = properties
            return event
        }
        PostHogSDK.shared.setup(config)
        configured = true
    }

    private func fetchSampling() async -> Sampling {
        guard let url = URL(string: settings.configURL) else { return .off }
        let request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: Self.settingsTimeout)
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            if let status = (response as? HTTPURLResponse)?.statusCode, status >= 400 { return .off }
            return AnalyticsRules.sampling(settingsText: String(decoding: data, as: UTF8.self), bucket: bucket())
        } catch {
            Self.logger.info("Analytics settings didn't load: \(error.localizedDescription, privacy: .public)")
            return .off
        }
    }

    private func bucket() -> Int {
        if let stored = store.int64(forKey: Self.keyBucket), (0..<Int64(AnalyticsRules.buckets)).contains(stored) {
            return Int(stored)
        }
        let bucket = Int.random(in: 0..<AnalyticsRules.buckets)
        store.set(Int64(bucket), forKey: Self.keyBucket)
        return bucket
    }

    private func identify() {
        guard let current = user else { return }
        let known = store.string(forKey: Self.keyIdentifiedAs) ?? Self.signedOut
        if current == known { return }
        if known != Self.signedOut { PostHogSDK.shared.reset() }
        if current != Self.signedOut { PostHogSDK.shared.identify(current) }
        store.set(current, forKey: Self.keyIdentifiedAs)
    }

    private func sendSummary() {
        guard let counts = summary.take() else { return }
        capture("ui_summary", properties: counts)
        whenOn { PostHogSDK.shared.flush() }
    }

    private func reportUpdate() {
        let version = appVersion()
        let last = store.string(forKey: Self.keyLastVersion)
        if last == version { return }
        store.set(version, forKey: Self.keyLastVersion)
        if let last { PostHogSDK.shared.capture("update_installed", properties: ["from": last, "to": version]) }
    }

    private func capture(_ event: String, properties: [String: Any] = [:]) {
        let at = Date()
        whenOn { PostHogSDK.shared.capture(event, properties: properties, timestamp: at) }
    }

    /// Runs `action` once sampling is decided, if this install sends usage (and detail) events.
    private func whenOn(detail: Bool = false, _ action: @escaping () -> Void) {
        let run: (Sampling) -> Void = { sampling in
            if sampling.usage, sampling.detail || !detail { action() }
        }
        if let sampling { run(sampling) } else { waiting.append(run) }
    }

    private func setSampling(_ next: Sampling) {
        sampling = next
        let ready = waiting
        waiting = []
        for run in ready { run(next) }
    }

    /// Android deletes PostHog's disk queue when analytics is switched off, so nothing queued is sent.
    private func deleteQueuedEvents() {
        let files = FileManager.default
        guard let support = files.urls(for: .applicationSupportDirectory, in: .userDomainMask).first,
              let bundleID = bundle.bundleIdentifier else { return }
        let queue = support
            .appending(path: bundleID, directoryHint: .isDirectory)
            .appending(path: settings.token, directoryHint: .isDirectory)
            .appending(path: Self.queueFolder, directoryHint: .isDirectory)
        for file in (try? files.contentsOfDirectory(at: queue, includingPropertiesForKeys: nil)) ?? [] {
            try? files.removeItem(at: file)
        }
    }

    // MARK: Device

    private func appVersion() -> String {
        AnalyticsRules.version(bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String)
    }

    private func now() -> Int64 {
        Self.millis(launchedAt.duration(to: clock.now))
    }

    /// Android's `elapsedRealtime() - Process.getStartElapsedRealtime()`: from the process's start,
    /// or from the app's first code when iOS launched the process ahead of time (prewarming).
    private func startMillis() -> Int64 {
        let sinceLaunch = Self.millis(launchedAt.duration(to: clock.now))
        if ProcessInfo.processInfo.environment["ActivePrewarm"] == "1" { return sinceLaunch }
        var info = kinfo_proc()
        var size = MemoryLayout<kinfo_proc>.stride
        var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, getpid()]
        guard sysctl(&mib, u_int(mib.count), &info, &size, nil, 0) == 0 else { return sinceLaunch }
        let started = info.kp_proc.p_un.__p_starttime
        let startedAt = Double(started.tv_sec) + Double(started.tv_usec) / 1_000_000
        return Int64(((Date().timeIntervalSince1970 - startedAt) * 1_000).rounded())
    }

    private static func millis(_ duration: Duration) -> Int64 {
        let (seconds, attoseconds) = duration.components
        return seconds * 1_000 + attoseconds / 1_000_000_000_000_000
    }
}

/// Keeps a backgrounded app running until `end()` or until iOS runs out of patience.
private final class BackgroundTask {
    private var identifier = UIBackgroundTaskIdentifier.invalid

    init(name: String) {
        identifier = UIApplication.shared.beginBackgroundTask(withName: name) { [weak self] in self?.end() }
    }

    func end() {
        guard identifier != .invalid else { return }
        UIApplication.shared.endBackgroundTask(identifier)
        identifier = .invalid
    }
}

/// PostHog's own event names and the device details Android strips from every event.
nonisolated enum AnalyticsEvent {
    static let screen = "$screen"
    static let identify = "$identify"
    static let deviceDetails = [
        "$device_name",
        "$locale",
        "$network_bluetooth",
        "$network_carrier",
        "$network_cellular",
        "$network_wifi",
        "$raw_user_agent",
        "$timezone",
        "$user_agent",
    ]
}
