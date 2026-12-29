import SwiftUI
import HydraDesign
import HydraData

extension View {
    /// Android's `Modifier.matureCover`: blurs this content `radius` and dims it `dim` while
    /// `active`. Clip the view first so the blur keeps its edges.
    public func matureCover(_ active: Bool, radius: CGFloat, dim: Double) -> some View {
        modifier(MatureCover(active: active, radius: radius, dim: dim))
    }
}

private struct MatureCover: ViewModifier {
    let active: Bool
    let radius: CGFloat
    let dim: Double

    func body(content: Content) -> some View {
        content
            .blur(radius: active ? radius : 0, opaque: true)
            .overlay { if active { Color.black.opacity(dim).allowsHitTesting(false) } }
    }
}

#Preview("Mature cover") {
    RemoteImage(FakeData.hades.heroUrl, placeholderColor: HydraColors.surfaceHigh)
        .frame(height: 200)
        .clipShape(.rect(cornerRadius: HydraRadius.card))
        .matureCover(true, radius: 20, dim: 0.3)
        .hydraUIPreview()
}
