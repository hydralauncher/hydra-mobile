import FirebaseCore
import FirebaseCrashlytics
import Foundation

final class CrashReports {
    private static let screenKey = "screen"

    private let crashlytics: Crashlytics?

    init(bundle: Bundle = .main) {
        let enabled = bundle.object(forInfoDictionaryKey: "FirebaseCrashlyticsCollectionEnabled") as? NSString
        guard enabled?.boolValue == true, bundle.url(forResource: "GoogleService-Info", withExtension: "plist") != nil else {
            crashlytics = nil
            return
        }
        FirebaseApp.configure()
        crashlytics = Crashlytics.crashlytics()
    }

    func screen(_ name: String) {
        crashlytics?.setCustomValue(name, forKey: Self.screenKey)
    }
}
