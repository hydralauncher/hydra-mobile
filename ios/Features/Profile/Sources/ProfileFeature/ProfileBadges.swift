import SwiftUI
import HydraData
import HydraDesign
import HydraModel
import HydraUI

/// Badges shown on the profile before the rest collapse into "+N".
private let stripMax = 6

private let heightThatFitsABadge: CGFloat = 440

/// The profile's first badges under the name. The whole row is one button that opens the full
/// list, since single 32 pt icons are too small to tell apart as targets.
struct BadgeStrip: View {
    let badges: [Badge]
    let onClick: @MainActor () -> Void

    var body: some View {
        Button(action: onClick) {
            HStack(spacing: 6) {
                ForEach(badges.prefix(stripMax), id: \.name) { badge in
                    BadgeImage(url: badge.imageUrl).frame(width: 32, height: 32)
                }
                let more = badges.count - stripMax
                if more > 0 {
                    Text(verbatim: "+\(more)")
                        .font(HydraFont.labelLarge)
                        .foregroundStyle(HydraColors.body)
                        .padding(.leading, 4)
                }
                HydraIconImage(.chevronRight, size: 16)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(HydraColors.secondary)
            }
            .padding(.leading, 6)
            .padding(.trailing, 8)
            .frame(height: 44)
            .contentShape(.rect(cornerRadius: HydraRadius.medium))
        }
        .buttonStyle(.plain)
        // Pulls the first icon in line with the name.
        .offset(x: -6)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(String(localized: "Badges, \(badges.count). View all", bundle: #bundle))
        .accessibilityAddTraits(.isButton)
    }
}

/// All of a profile's badges. Tapping one pushes its detail;
/// back (the button or the edge swipe) reverses it.
struct BadgesSheet: View {
    let badges: [Badge]
    @State private var path: [String] = []

    var body: some View {
        NavigationStack(path: $path) {
            BadgeList(badges: badges)
                .navigationDestination(for: String.self) { name in
                    if let badge = badges.first(where: { $0.name == name }) {
                        BadgeDetail(badge: badge)
                    }
                }
        }
        #if DEBUG
        .task {
            guard ProfileDebug.openState == "badgeDetail", let first = badges.first else { return }
            let timeToMeasureTheList = Duration.milliseconds(600)
            try? await Task.sleep(for: timeToMeasureTheList)
            path = [first.name]
        }
        #endif
    }
}

private struct BadgeList: View {
    let badges: [Badge]

    var body: some View {
        LazyVStack(spacing: 0) {
            ForEach(badges, id: \.name) { badge in
                NavigationLink(value: badge.name) {
                    BadgeRow(badge: badge)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.top, 8)
        .padding(.bottom, 16)
        .fittedSheet(minHeight: heightThatFitsABadge) {
            HStack(spacing: 8) {
                Text("Badges", bundle: #bundle)
                    .font(HydraFont.sheetTitle)
                    .foregroundStyle(HydraColors.muted)
                    .accessibilityAddTraits(.isHeader)
                CountBadge(badges.count, fill: HydraColors.indicator, ink: HydraColors.body)
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 12)
            HydraDivider(color: HydraColors.border).padding(.horizontal, 16)
        }
        // The detail's back button reads "All badges"; the list draws its own title.
        .navigationTitle(String(localized: "All badges", bundle: #bundle))
        .toolbar { ToolbarItem(placement: .principal) { Color.clear } }
        .toolbarBackgroundVisibility(.hidden, for: .navigationBar)
        .navigationBarTitleDisplayMode(.inline)
        .ignoresSafeArea(.container, edges: .top)
    }
}

private struct BadgeRow: View {
    let badge: Badge

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: HydraRadius.medium, style: .continuous)
        HStack(spacing: 16) {
            BadgeImage(url: badge.imageUrl)
                .frame(width: 36, height: 36)
                .frame(width: 48, height: 48)
                .background(HydraColors.background, in: shape)
                .overlay(shape.strokeBorder(HydraColors.divider, lineWidth: 1))
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 8) {
                    Text(badge.title)
                        .font(HydraFont.titleSmall)
                        .foregroundStyle(HydraColors.muted)
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    if badge.unlockedAt > 0 {
                        Text("Unlocked \(Date(epochMillis: badge.unlockedAt).formatted(.dateTime.month(.abbreviated).year().locale(DeviceLocale.current)))", bundle: #bundle)
                            .font(HydraFont.labelMedium.weight(.regular))
                            .foregroundStyle(HydraColors.secondary)
                    }
                }
                if !badge.description.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Text(badge.description)
                        .font(HydraFont.bodySmall)
                        .foregroundStyle(HydraColors.secondary)
                        .multilineTextAlignment(.leading)
                }
            }
            HydraIconImage(.chevronRight, size: 16)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(HydraColors.secondary)
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 12)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}

private struct BadgeDetail: View {
    let badge: Badge

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                BadgeImage(url: badge.imageUrl)
                    .frame(width: 128, height: 128)
                    .frame(width: 176, height: 176)
                Text(badge.title)
                    .font(HydraFont.titleLarge)
                    .foregroundStyle(HydraColors.muted)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 32)
                    .padding(.top, 16)
                if !badge.description.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Text(badge.description)
                        .font(HydraFont.body)
                        .foregroundStyle(HydraColors.body)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 40)
                        .padding(.top, 8)
                }
                if badge.unlockedAt > 0 {
                    let shape = RoundedRectangle(cornerRadius: HydraRadius.small, style: .continuous)
                    Text("Unlocked on \(Date(epochMillis: badge.unlockedAt).formatted(Date.FormatStyle(date: .long, time: .omitted, locale: DeviceLocale.current)))", bundle: #bundle)
                        .font(HydraFont.labelMedium.weight(.regular))
                        .foregroundStyle(HydraColors.secondary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(HydraColors.background, in: shape)
                        .overlay(shape.strokeBorder(HydraColors.border, lineWidth: 1))
                        .padding(.top, 20)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.bottom, 32)
        }
        .scrollBounceBehavior(.basedOnSize)
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Badge art is transparent and self-framed, so it's fitted without a placeholder tile.
private struct BadgeImage: View {
    let url: String

    var body: some View {
        RemoteImage(url, contentMode: .fit, placeholderColor: .clear)
    }
}

#Preview("Badges") {
    @Previewable @State var shown = true
    let badges = [
        Badge(name: "early", title: "Early supporter", description: "Joined during the beta.", imageUrl: FakeData.hades.coverUrl, unlockedAt: FakeData.now - 300 * FakeData.day),
        Badge(name: "cloud", title: "Cloud subscriber", description: "", imageUrl: FakeData.celeste.coverUrl, unlockedAt: 0),
    ]
    VStack {
        BadgeStrip(badges: badges) { shown = true }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(HydraColors.background)
    .sheet(isPresented: $shown) { BadgesSheet(badges: badges) }
    .preferredColorScheme(.dark)
}
