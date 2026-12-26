import CoreGraphics
import CoreMotion
import Observation

/// How far the phone is tilted from the way it's being held, as x (roll) and y (pitch) in −1…1.
/// Uses device motion without the magnetometer (Android's game rotation vector), so it needs no
/// touch; the resting angle slowly follows the phone, so only movement shows. Stays at zero while
/// stopped or on devices without the sensor (the simulator).
@MainActor @Observable
public final class DeviceTilt {
    public private(set) var offset: CGPoint = .zero

    /// Made on the first start: SwiftUI builds a `DeviceTilt` each time it re-creates the view's
    /// struct and keeps only the first, so `init` stays free.
    @ObservationIgnored private var manager: CMMotionManager?
    @ObservationIgnored private var filter = TiltFilter()
    @ObservationIgnored private var running = false

    /// Android's `SENSOR_DELAY_GAME`.
    private static let updateInterval = 1.0 / 50

    public init() {}

    public func start() {
        guard !running else { return }
        let manager = manager ?? CMMotionManager()
        self.manager = manager
        guard manager.isDeviceMotionAvailable else { return }
        running = true
        filter = TiltFilter()
        manager.deviceMotionUpdateInterval = Self.updateInterval
        manager.startDeviceMotionUpdates(using: .xArbitraryZVertical, to: .main) { [weak self] motion, _ in
            guard let attitude = motion?.attitude else { return }
            let angles = TiltFilter.androidAngles(pitch: attitude.pitch, roll: attitude.roll)
            MainActor.assumeIsolated { self?.receive(pitch: angles.pitch, roll: angles.roll) }
        }
    }

    public func stop() {
        guard running else { return }
        manager?.stopDeviceMotionUpdates()
        running = false
        offset = .zero
    }

    private func receive(pitch: Double, roll: Double) {
        guard running else { return }
        offset = filter.update(pitch: pitch, roll: roll)
    }
}

/// The smoothing behind `DeviceTilt`.
public struct TiltFilter: Equatable {
    /// Tilt that reaches full strength (±1) at this many radians away from the resting angle.
    public static let maxTiltRadians = 0.35
    /// How fast the resting angle follows the phone, so a new grip settles back to neutral.
    public static let restFollow = 0.02
    /// Smoothing of the output; lower is calmer.
    public static let smoothing = 0.15

    /// Core Motion's attitude as Android's `SensorManager.getOrientation` reads it. Core Motion
    /// follows the right-hand rule: pitch grows as the top edge lifts (+π/2 held upright), roll as
    /// the right edge dips. Android's pitch, `asin(-R[7])`, grows as the top edge dips, so it
    /// flips; its roll, `atan2(-R[6], R[8])`, grows as the right edge dips, so it doesn't.
    public static func androidAngles(pitch: Double, roll: Double) -> (pitch: Double, roll: Double) {
        (-pitch, roll)
    }

    private var restPitch: Double?
    private var restRoll: Double?
    public private(set) var x = 0.0
    public private(set) var y = 0.0

    public init() {}

    public mutating func update(pitch: Double, roll: Double) -> CGPoint {
        var restPitch = restPitch ?? pitch
        var restRoll = restRoll ?? roll
        restPitch += (pitch - restPitch) * Self.restFollow
        restRoll += (roll - restRoll) * Self.restFollow
        self.restPitch = restPitch
        self.restRoll = restRoll
        let targetX = Self.clamp((roll - restRoll) / Self.maxTiltRadians)
        let targetY = Self.clamp((pitch - restPitch) / Self.maxTiltRadians)
        x += (targetX - x) * Self.smoothing
        y += (targetY - y) * Self.smoothing
        return CGPoint(x: x, y: y)
    }

    private static func clamp(_ value: Double) -> Double { min(max(value, -1), 1) }
}
