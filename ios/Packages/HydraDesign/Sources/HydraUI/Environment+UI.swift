import SwiftUI
import HydraModel

// App-wide values the shared composites read, Android's composition locals in core/ui. The app
// shell provides them (see the TabShell requests in the core/ui port report); previews get
// the defaults below.

extension EnvironmentValues {
    /// Android's `LocalDisplayPreferences`: how this device shows things (mature-content alert,
    /// community screenshots, trailer autoplay, hidden achievement descriptions). Defaults to
    /// `DisplayPreferences()`, as on Android.
    @Entry public var displayPreferences = DisplayPreferences()

    /// The Hydra API base the generated avatars come from (`<api>/avatars?seed=<id>`), Android's
    /// `BuildConfig.HYDRA_API_URL`. Android's core/ui defaults to production; the app shell
    /// passes `dependencies.environment.apiURL`.
    @Entry public var hydraAPIURL: URL = HydraUIDefaults.productionAPIURL

    /// Android's `LocalTabReselects`: changes each time the person taps the tab they're already on
    /// while its root screen shows. Observe it with `onTabReselect(perform:)` or
    /// `scrollToTopOnTabReselect()`; don't compare the count yourself.
    @Entry public var tabReselect = TabReselect()
}

/// Constants the environment defaults use.
public enum HydraUIDefaults {
    /// Android core/ui's default `HYDRA_API_URL` (production unless built with `-Phydra.env=staging`).
    public static let productionAPIURL = URL(string: "https://hydra-api-us-east-1.losbroxas.org/")!
}
