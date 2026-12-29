import SwiftUI
import HydraDesign
import HydraModel
import HydraUI

/// A placeholder block shown while a section loads.
struct CloudSkeleton: View {
    var height: CGFloat

    var body: some View {
        RoundedRectangle(cornerRadius: HydraRadius.card, style: .continuous)
            .fill(HydraColors.surfaceLow)
            .frame(height: height)
            .frame(maxWidth: .infinity)
            .accessibilityHidden(true)
    }
}

struct CloudSectionTitle: View {
    let title: String
    var count: String?

    var body: some View {
        HStack(spacing: 8) {
            Text(title)
                .font(HydraFont.titleMedium)
                .foregroundStyle(HydraColors.muted)
                .accessibilityAddTraits(.isHeader)
            if let count {
                Text(count)
                    .font(HydraFont.labelMedium)
                    .foregroundStyle(HydraColors.body)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 2)
                    .background(HydraColors.border, in: .capsule)
            }
        }
        .frame(minHeight: 48)
    }
}

struct CloudMetaLine: View {
    let icon: HydraIcon
    let text: String

    var body: some View {
        HStack(spacing: 6) {
            HydraIconImage(icon, size: 14, relativeTo: .footnote).foregroundStyle(HydraColors.secondary).accessibilityHidden(true)
            Text(text)
                .font(HydraFont.bodySmall)
                .foregroundStyle(HydraColors.secondary)
                .lineLimit(1)
        }
    }
}

/// "Syncing and restoring saves happen in Hydra on your PC."
struct CloudPcNote: View {
    var body: some View {
        HStack(spacing: 12) {
            HydraIconImage(.monitor, size: 18).foregroundStyle(HydraColors.secondary).accessibilityHidden(true)
            Text("Syncing and restoring saves happen in Hydra on your PC.", bundle: #bundle)
                .font(HydraFont.bodySmall)
                .foregroundStyle(HydraColors.body)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(Color.white.opacity(0.04), in: .hydraRounded(HydraRadius.card))
    }
}

struct CloudNotActive: View {
    var body: some View {
        EmptyState(icon: .cloud, title: String(localized: "Hydra Cloud isn't active", bundle: #bundle), message: String(localized: "Cloud saves are part of Hydra Cloud.", bundle: #bundle))
    }
}

struct CloudLoadFailed: View {
    var title: String?
    let onRetry: () -> Void

    var body: some View {
        EmptyState(icon: .cloud, title: title ?? String(localized: "Couldn't load your cloud saves", bundle: #bundle), message: String(localized: "Check your connection and try again.", bundle: #bundle)) {
            Button(String(localized: "Try again", bundle: #bundle), action: onRetry).hydraButton(.outline, size: .regular)
        }
    }
}

/// The hero of the overview and of each game's page: subscription, games and size in the cloud.
struct CloudSummary: View {
    let saves: CloudGames
    let subscription: CloudSubscription?
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        // The two stats sit side by side; at the accessibility sizes they stack, so a size like
        // "12.3 MB" doesn't break across lines.
        let stacked = typeSize.isAccessibilitySize
        VStack(spacing: 0) {
            HStack(spacing: 14) {
                HydraIconImage(.hydraLogo, size: 22).foregroundStyle(HydraColors.body).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 1) {
                    Text("Hydra Cloud", bundle: #bundle).font(HydraFont.bodyLarge).fontWeight(.semibold).foregroundStyle(HydraColors.muted)
                    if let line = CloudFormat.subscriptionLine(subscription) {
                        Text(line).font(HydraFont.bodySmall).foregroundStyle(HydraColors.secondary)
                    }
                }
                Spacer(minLength: 0)
            }
            .accessibilityElement(children: .combine)
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .frame(minHeight: 66)
            HydraDivider(color: HydraColors.border).padding(.horizontal, 14)
            let layout = stacked ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12)) : AnyLayout(HStackLayout(alignment: .top, spacing: 0))
            layout {
                CloudSummaryStat(value: "\(saves.games.count)", label: CloudFormat.gamesWithSaves(saves.games.count))
                    .padding(.leading, 14)
                if !stacked { HydraVerticalDivider(color: HydraColors.border) }
                CloudSummaryStat(value: CloudFormat.bytes(CloudFormat.totalSize(saves.games) + saves.hiddenAdultBytes), label: String(localized: "in the cloud", bundle: #bundle))
                    .padding(.leading, stacked ? 14 : 16)
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, 12)
            .padding(.bottom, 14)
        }
        .background(HydraColors.surfaceLow, in: .hydraRounded(HydraRadius.card))
        .overlay(RoundedRectangle(cornerRadius: HydraRadius.card, style: .continuous).strokeBorder(HydraColors.border))
    }
}

private struct CloudSummaryStat: View {
    let value: String
    let label: String

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(value).font(HydraFont.titleLarge).foregroundStyle(HydraColors.muted).lineLimit(1).minimumScaleFactor(0.7)
            Text(label).font(HydraFont.bodySmall).foregroundStyle(HydraColors.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

#Preview("Summary") {
    VStack(spacing: 8) {
        CloudSummary(saves: CloudGames(games: []), subscription: CloudSubscription(expiresAt: 1_800_000_000_000, active: true, renewing: true))
        CloudPcNote()
        CloudLoadFailed {}
    }
    .padding()
    .background(HydraColors.background)
    .preferredColorScheme(.dark)
}
