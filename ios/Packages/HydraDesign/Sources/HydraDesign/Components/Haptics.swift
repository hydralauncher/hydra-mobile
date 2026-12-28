import Foundation
import SwiftUI

/// Hydra's haptics (Android's `HydraHaptics`), named by what happened, so every screen feels the
/// same for the same thing. They mark outcomes, not touches: a tap that only opens something
/// stays silent.
///
/// A call only queues a cue. `hydraHapticsHost()`, once on the app's root view, plays it with
/// `sensoryFeedback`, so everything follows the System Haptics setting and there is no switch of
/// our own. Light feedback shares one throttle, so rapid taps don't buzz like a machine gun.
@MainActor @Observable
public final class HydraHaptics {
    static let shared = HydraHaptics()

    /// The latest cue. The host plays each new one.
    private(set) var cue = Cue(id: 0, feedback: nil)
    @ObservationIgnored private var quietUntil: TimeInterval = 0
    @ObservationIgnored private var celebration: Task<Void, Never>?

    private init() {}

    /// A press that acts: a main button, a tab, a segment.
    public static func tap() { shared.play(.impact(weight: .medium)) }

    /// A value stepped under the finger, like the stars of a review score.
    public static func tick() { shared.play(.selection) }

    /// The user's own tap switched something: a favorite, a vote, a like, a reaction. Off is lighter.
    public static func toggle(on: Bool) { shared.play(on ? .impact(weight: .medium) : .impact(weight: .light, intensity: 0.7)) }

    /// A drag passed the point where letting go acts, as in swipe-to-reply.
    public static func threshold() { shared.play(.impact(weight: .medium)) }

    /// Something the user sent went through. Like every outcome, it always plays, and it cuts off
    /// a tap just before it: a main button's tap is often followed at once by its result.
    public static func success() { shared.play(.success, outcome: true) }

    /// Something the user sent was turned down.
    public static func error() { shared.play(.error, outcome: true) }

    /// A rare milestone, such as a new friend: two taps that wind up into a firm one.
    public static func celebrate() { shared.playCelebration() }

    public static func vote(wasOn: Bool) {
        if !wasOn { toggle(on: true) }
    }

    private func play(_ feedback: SensoryFeedback, outcome: Bool = false) {
        let now = ProcessInfo.processInfo.systemUptime
        if outcome {
            hold(until: now + Self.outcomeSeconds)
        } else {
            guard now >= quietUntil else { return }
            quietUntil = now + Self.minGapSeconds
        }
        push(feedback)
    }

    private func playCelebration() {
        hold(until: ProcessInfo.processInfo.systemUptime + Self.celebrationSeconds)
        celebration?.cancel()
        push(.impact(weight: .light, intensity: 0.8))
        // Each beat is its own cue: the host only sees the last change of one frame.
        celebration = Task {
            try? await Task.sleep(for: .milliseconds(80))
            guard !Task.isCancelled else { return }
            self.push(.impact(weight: .medium))
            try? await Task.sleep(for: .milliseconds(140))
            guard !Task.isCancelled else { return }
            self.push(.impact(weight: .heavy))
        }
    }

    private func hold(until time: TimeInterval) {
        quietUntil = max(quietUntil, time)
    }

    private func push(_ feedback: SensoryFeedback) {
        cue = Cue(id: cue.id &+ 1, feedback: feedback)
    }

    /// One haptic to play. Only `id` counts for equality, so the same feedback twice plays twice.
    struct Cue: Equatable {
        let id: Int
        let feedback: SensoryFeedback?

        static func == (lhs: Cue, rhs: Cue) -> Bool { lhs.id == rhs.id }
    }

    private static let minGapSeconds: TimeInterval = 0.06
    /// About how long an outcome plays, so a tap doesn't land on top of it.
    private static let outcomeSeconds: TimeInterval = 0.18
    /// About how long the celebration plays.
    private static let celebrationSeconds: TimeInterval = 0.45
}

/// Plays `HydraHaptics`' cues from wherever it sits in the app.
private struct HapticsHost: View {
    var body: some View {
        Color.clear
            .sensoryFeedback(trigger: HydraHaptics.shared.cue) { _, cue in cue.feedback }
    }
}

extension View {
    /// Plays `HydraHaptics`. Put it once on the app's root view, under every sheet.
    public func hydraHapticsHost() -> some View {
        background {
            HapticsHost()
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }
}
