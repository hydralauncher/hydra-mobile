import UIKit

/// Which orientations the app allows right now: portrait, except while a screen unlocks more (the
/// full-screen trailer and media, Android's unlocked `MediaCarousel` fullscreen). The app
/// delegate's `application(_:supportedInterfaceOrientationsFor:)` returns `supported(for:)`.
///
/// ```swift
/// .onAppear { OrientationLock.allow(.allButUpsideDown) }
/// .onDisappear { OrientationLock.reset() }
/// ```
@MainActor
public enum OrientationLock {
    /// What the app allows outside unlocked screens.
    public static let standard: UIInterfaceOrientationMask = .portrait

    /// What's allowed now.
    public private(set) static var mask: UIInterfaceOrientationMask = standard

    /// Allows `mask` until `reset()`, rotating out of an orientation it no longer allows.
    public static func allow(_ mask: UIInterfaceOrientationMask) {
        guard mask != self.mask else { return }
        self.mask = mask
        apply(mask)
    }

    /// Back to portrait, rotating there if the device is held sideways.
    public static func reset() {
        allow(standard)
    }

    /// The delegate's answer. iPad always turns: iPadOS 26 windows resize freely, and the iPad
    /// keeps every orientation in Info.plist.
    public static func supported(for idiom: UIUserInterfaceIdiom) -> UIInterfaceOrientationMask {
        idiom == .pad ? .all : mask
    }

    /// Asks the active scenes to re-read the supported orientations.
    private static let apply: @MainActor (UIInterfaceOrientationMask) -> Void = { mask in
        for case let scene as UIWindowScene in UIApplication.shared.connectedScenes {
            scene.keyWindow?.rootViewController?.setNeedsUpdateOfSupportedInterfaceOrientations()
            guard scene.traitCollection.userInterfaceIdiom != .pad else { continue }
            scene.requestGeometryUpdate(.iOS(interfaceOrientations: mask)) { _ in }
        }
    }
}
