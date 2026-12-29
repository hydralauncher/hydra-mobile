import SwiftUI
import HydraDesign

public struct AdultContentHiddenState: View {
    @Environment(\.dismiss) private var dismiss

    public init() {}

    public var body: some View {
        EmptyState(
            icon: .eyeOff,
            title: String(localized: "This game isn't available in the app", bundle: #bundle),
            message: String(localized: "18+ games are hidden. You can change this in your account settings on app.hydralauncher.gg.", bundle: #bundle)
        ) {
            Button(String(localized: "Back", bundle: #bundle)) { dismiss() }.hydraButton(.outline, size: .regular)
        }
    }
}

public struct HiddenAdultGamesNote: View {
    private let count: Int

    public init(count: Int) {
        self.count = count
    }

    public var body: some View {
        Text("\(count) games aren't available in the app", bundle: #bundle)
            .font(HydraFont.bodySmall)
            .foregroundStyle(HydraColors.secondary)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
    }
}

#Preview("18+ game hidden") {
    AdultContentHiddenState()
        .hydraUIPreview()
}
