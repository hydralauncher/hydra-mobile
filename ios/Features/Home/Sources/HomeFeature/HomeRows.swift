import SwiftUI
import HydraData
import HydraDesign
import HydraModel
import HydraUI

// The cards and rows of Home (Android's HomeScreen.kt, below `HomeContent`).

/// Row item widths on phones; tablets size them from the width so a page of them fills the row.
enum HomeRowMetrics {
    static let recentCardWidth: CGFloat = 112
    static let recentSpacing: CGFloat = 12
    static let friendCardWidth: CGFloat = 220
    /// Narrowest friend card on tablets: 4 across in landscape, 2 in portrait.
    static let minFriendCardWidth: CGFloat = 260
    static let friendSpacing: CGFloat = 8
    static let edgePadding: CGFloat = 16
    static let catalogueCardHeight: CGFloat = 150
}

/// A section header's trailing text button, plus ‹ › paging for its row when `pager` is set.
struct SectionActions<TextButton: View>: View {
    let pager: RowPagerState?
    @ViewBuilder let textButton: TextButton

    var body: some View {
        HStack(spacing: 0) {
            textButton
            if let pager {
                RowPageButtons(state: pager).padding(.leading, 4)
            }
        }
    }
}

/// A cover from "Recently played": playtime on the cover, the title under it.
struct RecentGameCard: View {
    let entry: LibraryGame
    let width: CGFloat
    let onClick: () -> Void

    var body: some View {
        Button(action: onClick) {
            VStack(alignment: .leading, spacing: 8) {
                GameCover(url: entry.game.coverUrl, width: width, cornerRadius: HydraRadius.medium, classic: entry.hasClassicCover)
                    .overlay(alignment: .topLeading) {
                        PlaytimeBadge(entry: entry, short: true).padding(6)
                    }
                Text(entry.game.title)
                    .font(HydraFont.bodySmall.weight(.semibold))
                    .foregroundStyle(HydraColors.muted)
                    .lineLimit(1)
            }
            .frame(width: width, alignment: .leading)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}

/// A friend in a game: avatar with presence, name, and what they're playing.
struct FriendPlayingCard: View {
    let friend: Friend
    let width: CGFloat
    let onClick: () -> Void

    var body: some View {
        // 64 pt like Android's; with large text it grows, keeping 8 pt above and below.
        HydraCard(padding: EdgeInsets(top: 8, leading: 12, bottom: 8, trailing: 12), action: onClick) {
            HStack(spacing: 12) {
                UserAvatar(user: friend.user, size: 40, presence: friend.presence, ringColor: HydraColors.surfaceLow)
                VStack(alignment: .leading, spacing: 2) {
                    Text(friend.user.displayName)
                        .font(HydraFont.titleSmall)
                        .foregroundStyle(HydraColors.muted)
                        .lineLimit(1)
                    if let currentGame = friend.currentGame {
                        GameActivityLine(currentGame: currentGame, iconSize: 16)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(minHeight: 48)
        }
        .frame(width: width)
    }
}

/// A catalogue game: its artwork under a scrim, title, genres and year, players and rating, and
/// an add button while it isn't in your library.
struct CatalogueRow: View {
    let entry: CatalogueEntry
    let loadStats: @MainActor (String) async throws -> GameStats?
    let onClick: () -> Void
    let onAdd: () -> Void

    @State private var stats: GameStats?
    /// Room above the title for the add button (its 44 pt circle and 8 pt margins), which grows
    /// with Dynamic Type like the button does.
    @ScaledMetric(relativeTo: .body) private var addButtonClearance: CGFloat = 60

    var body: some View {
        let game = entry.game
        HydraCard(action: onClick) {
            // 150 pt like Android's, taller only when large text needs it: the details set the
            // height past that, so they never clip.
            details(game)
                .padding(.top, entry.inLibrary ? 12 : addButtonClearance)
                .frame(maxWidth: .infinity, minHeight: HomeRowMetrics.catalogueCardHeight, alignment: .bottomLeading)
                .background {
                    RemoteImage(game.heroUrl ?? game.coverUrl)
                        .overlay { LinearGradient(stops: Self.scrim, startPoint: .top, endPoint: .bottom) }
                }
                .clipped()
        }
        .overlay(alignment: .topTrailing) {
            if !entry.inLibrary {
                Button(String(localized: "Add \(game.title) to library", bundle: #bundle), systemImage: "plus", action: onAdd)
                    .labelStyle(.iconOnly)
                    .hydraIconButton(size: .regular)
                    .padding(8)
                    .transition(.opacity)
            }
        }
        .hydraAnimation(value: entry.inLibrary)
        .task(id: game.id) {
            if let loaded = try? await loadStats(game.id) { stats = loaded }
        }
    }

    private func details(_ game: Game) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(game.title)
                .font(HydraFont.titleMedium.weight(.bold))
                .foregroundStyle(HydraColors.muted)
                .lineLimit(1)
            let subtitle = catalogueSubtitle(game)
            if !subtitle.isEmpty {
                Text(subtitle)
                    .font(HydraFont.labelMedium.weight(.regular))
                    .foregroundStyle(HydraColors.body)
                    .lineLimit(1)
            }
            CardStats(stats: stats)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 14)
        .padding(.bottom, 12)
    }

    private static let scrim: [Gradient.Stop] = [
        .init(color: .clear, location: 0.18),
        .init(color: HydraColors.scrim, location: 0.58),
        .init(color: Color.black.opacity(0.82), location: 1),
    ]
}

/// Players and rating under a catalogue title; "…" until they load.
struct CardStats: View {
    let stats: GameStats?

    var body: some View {
        let values = cardStatValues(stats)
        HStack(spacing: 14) {
            CardStat(systemImage: "person.2", value: values.players, label: String(localized: "Active players", bundle: #bundle))
            CardStat(systemImage: "star.fill", value: values.rating, label: String(localized: "Rating", bundle: #bundle), iconTint: HydraColors.warning)
        }
        .padding(.top, 3)
    }
}

private struct CardStat: View {
    let systemImage: String
    let value: String
    let label: String
    var iconTint: Color = HydraColors.body

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: systemImage)
                .font(HydraFont.labelSmall)
                .foregroundStyle(iconTint)
            Text(value)
                .font(HydraFont.labelMedium)
                .foregroundStyle(HydraColors.body)
                .monospacedDigit()
                .lineLimit(1)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label + " " + value)
    }
}

/// A catalogue row while the category loads.
struct CatalogueRowPlaceholder: View {
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: HydraRadius.card, style: .continuous)
        let block = RoundedRectangle(cornerRadius: HydraRadius.extraSmall, style: .continuous)
        shape.fill(HydraColors.surfaceLow)
            .overlay(shape.strokeBorder(HydraColors.border, lineWidth: 1))
            .frame(height: HomeRowMetrics.catalogueCardHeight)
            .overlay(alignment: .bottomLeading) {
                VStack(alignment: .leading, spacing: 8) {
                    block.fill(HydraColors.surfaceHighest).frame(width: 160, height: 16)
                    block.fill(HydraColors.surfaceHighest).frame(width: 110, height: 10)
                }
                .padding(.leading, 14)
                .padding(.bottom, 14)
            }
            .accessibilityHidden(true)
    }
}

/// Catalogue lists only carry genres (and sometimes a year): "Action · Adventure · 2025".
func catalogueSubtitle(_ game: Game) -> String {
    (Array(game.genres.prefix(2)) + [game.releaseYear.map(String.init)].compactMap { $0 }).joined(separator: " · ")
}

/// What a catalogue card's stats read: grouped players and a one-decimal rating, "…" while unknown
/// (no stats yet, or no rating above zero).
func cardStatValues(_ stats: GameStats?, locale: Locale = DeviceLocale.current) -> (players: String, rating: String) {
    let unknown = "…"
    let players = stats.map { $0.activePlayers.formatted(.number.locale(locale)) } ?? unknown
    let rating = stats?.rating.flatMap { $0 > 0 ? formatRating($0, locale: locale) : nil } ?? unknown
    return (players, rating)
}

/// The bell's VoiceOver label.
func notificationsLabel(unread: Int) -> String {
    unread > 0 ? String(localized: "Notifications, \(unread) unread", bundle: #bundle) : String(localized: "Notifications", bundle: #bundle)
}
