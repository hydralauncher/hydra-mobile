import SwiftUI
import HydraDesign
import HydraModel
import HydraUI

// MARK: - About

struct AboutSection: View {
    static let collapsedLines = 5
    private static let fade: CGFloat = 24

    let description: String?
    let genres: [String]
    /// Expands the description once (`-HydraOpen game.about`).
    var openExpanded = false
    @State private var expanded = false
    @State private var fullHeight: CGFloat = 0
    @State private var collapsedHeight: CGFloat = 0

    private var overflowing: Bool { fullHeight > collapsedHeight + 1 }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionHeader(String(localized: "About", bundle: #bundle))
            VStack(alignment: .leading, spacing: 0) {
                if !genres.isEmpty {
                    FlowLayout(spacing: 8, lineSpacing: 6) {
                        ForEach(genres, id: \.self) { HydraTag($0) }
                    }
                }
                if let description {
                    let fades = overflowing && !expanded
                    // Clipped to five lines rather than truncated, so the fade, not an ellipsis,
                    // says there's more (Android's `TextOverflow.Clip`).
                    text(description)
                        .fixedSize(horizontal: false, vertical: true)
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { fullHeight = $0 }
                        .frame(height: expanded || collapsedHeight == 0 ? nil : min(collapsedHeight, fullHeight), alignment: .top)
                        .clipped()
                        .background(alignment: .top) {
                            text(description)
                                .lineLimit(Self.collapsedLines)
                                .fixedSize(horizontal: false, vertical: true)
                                .hidden()
                                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { collapsedHeight = $0 }
                        }
                        .mask {
                            VStack(spacing: 0) {
                                Color.black
                                if fades {
                                    LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom)
                                        .frame(height: Self.fade)
                                }
                            }
                        }
                        .padding(.top, genres.isEmpty ? 0 : 10)
                    if overflowing || expanded {
                        Button {
                            expanded.toggle()
                        } label: {
                            Label(expanded ? String(localized: "Show less", bundle: #bundle) : String(localized: "Read more", bundle: #bundle), hydraIcon: expanded ? .chevronUp : .chevronDown)
                                .labelStyle(.trailingIcon)
                        }
                        .hydraButton(.text(color: HydraColors.muted), size: .regular)
                        .padding(.top, 4)
                    }
                }
            }
            .padding(.horizontal, 16)
        }
        .padding(.top, GameLayout.sectionGap)
        .onChange(of: openExpanded, initial: true) { _, open in if open { expanded = true } }
    }

    private func text(_ description: String) -> some View {
        Text(description)
            .font(HydraFont.body)
            .lineSpacing(4)
            .foregroundStyle(HydraColors.body)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Achievements

struct AchievementsSection: View {
    let achievements: [Achievement]
    let total: Int
    let inLibrary: Bool
    let showCloudNote: Bool
    let onSeeAll: @MainActor () -> Void
    @Environment(\.displayPreferences) private var display
    @Environment(\.account) private var account

    var body: some View {
        let unlocked = achievements.count(where: \.isUnlocked)
        let preview = achievementsPreview(achievements, inLibrary: inLibrary, showHidden: display.showHiddenAchievementDescriptions)
        VStack(alignment: .leading, spacing: 0) {
            SectionHeader(String(localized: "Achievements", bundle: #bundle), detail: String(localized: "\(total) achievements", bundle: #bundle))
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 10) {
                    HydraProgressBar(inLibrary && total > 0 ? Double(unlocked) / Double(total) : 0, trackColor: Color.white.opacity(0x14 / 255.0))
                    Text(progressLabel(unlocked: unlocked))
                        .font(.caption)
                        .foregroundStyle(HydraColors.secondary)
                        .lineLimit(1)
                }
                if showCloudNote {
                    CloudNote(String(localized: "Syncing achievements from your PC needs Hydra Cloud.", bundle: #bundle))
                }
                if !preview.isEmpty {
                    HydraCard {
                        VStack(spacing: 0) {
                            ForEach(Array(preview.enumerated()), id: \.element.id) { index, achievement in
                                if index > 0 { HydraDivider() }
                                AchievementRow(
                                    achievement: achievement,
                                    locked: inLibrary && !achievement.isUnlocked,
                                    unlocked: inLibrary && achievement.isUnlocked
                                )
                            }
                        }
                    }
                }
                Button(action: onSeeAll) { Text("See all achievements", bundle: #bundle).frame(maxWidth: .infinity) }
                    .hydraButton(.outline)
            }
            .padding(.horizontal, 16)
        }
        .padding(.top, GameLayout.sectionGap)
    }

    private func progressLabel(unlocked: Int) -> String {
        if inLibrary { return String(localized: "\(unlocked) of \(total) unlocked", bundle: #bundle) }
        return account.signedIn ? String(localized: "Add to library to track progress", bundle: #bundle) : String(localized: "Sign in to track progress", bundle: #bundle)
    }
}

/// The rows the page previews: no spoilers unless hidden descriptions are on, latest unlocks
/// first when you own the game.
func achievementsPreview(_ achievements: [Achievement], inLibrary: Bool, showHidden: Bool) -> [Achievement] {
    let visible = achievements.filter { !($0.hidden && !$0.isUnlocked && !showHidden) }
    guard inLibrary else { return Array(visible.prefix(GameLayout.previewAchievements)) }
    // Kotlin's stable `sortedByDescending`: equal times keep the game's order.
    let ordered = visible.enumerated().sorted { lhs, rhs in
        let left = lhs.element.unlockedAt ?? .min, right = rhs.element.unlockedAt ?? .min
        return left != right ? left > right : lhs.offset < rhs.offset
    }
    return ordered.prefix(GameLayout.previewAchievements).map(\.element)
}

private struct AchievementRow: View {
    let achievement: Achievement
    let locked: Bool
    let unlocked: Bool

    var body: some View {
        HStack(spacing: 14) {
            RemoteImage(achievement.iconUrl, placeholderColor: HydraColors.surfaceLow)
                .frame(width: 44, height: 44)
                .saturation(locked ? 0.2 : 1)
                .opacity(locked ? 0.6 : 1)
                .clipShape(.hydraRounded(HydraRadius.extraSmall))
                .overlay(alignment: .bottomTrailing) {
                    if locked || unlocked {
                        Image(systemName: locked ? "lock.fill" : "checkmark")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(locked ? HydraColors.secondary : HydraColors.muted)
                            .frame(width: 18, height: 18)
                            .background(HydraColors.background, in: .hydraRounded(HydraRadius.extraSmall))
                            .offset(x: 4, y: 4)
                            .accessibilityLabel(locked ? String(localized: "Locked", bundle: #bundle) : String(localized: "Unlocked", bundle: #bundle))
                    }
                }
            VStack(alignment: .leading, spacing: 2) {
                Text(achievement.name)
                    .font(HydraFont.titleSmall)
                    .foregroundStyle(HydraColors.muted)
                    .lineLimit(1)
                if let secondary = achievement.rarityPercent.map({ String(localized: "\(formatPercent($0)) of players", bundle: #bundle) }) ?? achievement.description,
                   !secondary.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Text(secondary)
                        .font(.caption)
                        .foregroundStyle(HydraColors.secondary)
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if achievement.isRare {
                StatusBadge(String(localized: "Rare", bundle: #bundle), tone: HydraColors.warning)
            } else if achievement.rarityPercent == nil, let points = achievement.points {
                StatusBadge(String(localized: "\(points) pts", bundle: #bundle), tone: HydraColors.muted, textColor: HydraColors.body)
            }
        }
        .padding(.horizontal, 14)
        .frame(height: 64)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Details

struct DetailsSection: View {
    let game: Game
    let regions: [GameRegion]
    let onRatingClick: @MainActor () -> Void

    var body: some View {
        let rows = detailRows(game: game, regions: regions)
        if !rows.isEmpty || game.pegi != nil {
            VStack(alignment: .leading, spacing: 0) {
                SectionHeader(String(localized: "Details", bundle: #bundle))
                HydraCard {
                    VStack(spacing: 0) {
                        ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
                            if index > 0 { HydraDivider() }
                            HStack(alignment: .firstTextBaseline, spacing: 16) {
                                Text(row.label)
                                    .foregroundStyle(HydraColors.secondary)
                                Spacer(minLength: 0)
                                Text(row.value)
                                    .foregroundStyle(HydraColors.muted)
                                    .lineLimit(2)
                                    .multilineTextAlignment(.trailing)
                            }
                            .font(HydraFont.bodySmall)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 12)
                            .accessibilityElement(children: .combine)
                        }
                        if let pegi = game.pegi {
                            if !rows.isEmpty { HydraDivider() }
                            AgeRatingRow(rating: pegi, onClick: onRatingClick)
                        }
                    }
                }
                .padding(.horizontal, 16)
            }
            .padding(.top, GameLayout.sectionGap)
        }
    }
}

/// The Details card's rows, blank ones left out. Platform is set for classics only.
func detailRows(game: Game, regions: [GameRegion]) -> [(label: String, value: String)] {
    let regionNames = regions.map(regionLabel).joined(separator: ", ")
    let rows: [(String, String?)] = [
        (String(localized: "Platform", bundle: #bundle), game.platform),
        (String(localized: "Regions", bundle: #bundle), regionNames.isEmpty ? nil : regionNames),
        (String(localized: "Developer", bundle: #bundle), game.developer),
        (String(localized: "Publisher", bundle: #bundle), game.publisher),
        (String(localized: "Release date", bundle: #bundle), game.releaseDate),
    ]
    return rows.compactMap { label, value in
        guard let value, !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        return (label, value)
    }
}

func regionLabel(_ region: GameRegion) -> String {
    switch region {
    case .usa: String(localized: "USA", bundle: #bundle)
    case .europe: String(localized: "Europe", bundle: #bundle)
    case .japan: String(localized: "Japan", bundle: #bundle)
    case .korea: String(localized: "Korea", bundle: #bundle)
    case .asia: String(localized: "Asia", bundle: #bundle)
    }
}

// MARK: - System requirements

enum RequirementLevel: Hashable {
    case minimum, recommended

    var label: String { self == .minimum ? String(localized: "Minimum", bundle: #bundle) : String(localized: "Recommended", bundle: #bundle) }
}

struct RequirementsSection: View {
    let requirements: SystemRequirements
    /// Expands the section once (`-HydraOpen game.requirements`).
    var openExpanded = false
    @State private var level: RequirementLevel
    @State private var expanded = false
    private let levels: [RequirementLevel]

    init(requirements: SystemRequirements, openExpanded: Bool = false) {
        self.requirements = requirements
        self.openExpanded = openExpanded
        levels = [
            requirements.minimumHtml != nil ? RequirementLevel.minimum : nil,
            requirements.recommendedHtml != nil ? RequirementLevel.recommended : nil,
        ].compactMap { $0 }
        _level = State(initialValue: levels.first ?? .minimum)
    }

    var body: some View {
        let html = (level == .minimum ? requirements.minimumHtml : requirements.recommendedHtml) ?? ""
        VStack(alignment: .leading, spacing: 0) {
            Button {
                expanded.toggle()
            } label: {
                SectionHeader(String(localized: "System requirements", bundle: #bundle)) {
                    Image(systemName: expanded ? "chevron.up" : "chevron.down")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(HydraColors.secondary)
                        .padding(.trailing, 8)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityHint(expanded ? String(localized: "Show less", bundle: #bundle) : String(localized: "Show system requirements", bundle: #bundle))
            .accessibilityAddTraits(.isHeader)
            if expanded {
                VStack(alignment: .leading, spacing: 8) {
                    if levels.count > 1 {
                        HydraSegmented(levels, selection: $level) { $0.label }
                    }
                    HydraCard(padding: 14) {
                        Text(AttributedString.fromHtml(html).trimmingWhitespace())
                            .font(HydraFont.bodySmall)
                            .foregroundStyle(HydraColors.body)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                // Clear of the header's press highlight.
                .padding(.horizontal, 16)
                .padding(.top, 8)
            }
        }
        .padding(.top, GameLayout.sectionGap)
        .onChange(of: openExpanded, initial: true) { _, open in if open { expanded = true } }
    }
}

// MARK: - Similar games

/// A row of 2:3 covers, like the desktop's "Similar games".
struct SimilarGamesSection: View {
    let games: [Game]
    let onGameClick: @MainActor (String) -> Void
    @State private var pager = RowPagerState()
    @State private var rowWidth: CGFloat = 0

    var body: some View {
        let wide = rowWidth >= AdaptiveLayout.wideLayoutMinWidth
        let coverWidth = AdaptiveLayout.rowItemWidth(
            rowWidth: rowWidth, compactWidth: GameLayout.similarCoverWidth, minWidth: AdaptiveLayout.minCoverWidth, edgePadding: 16, spacing: 12
        )
        VStack(alignment: .leading, spacing: 0) {
            SectionHeader(String(localized: "Similar games", bundle: #bundle)) {
                if wide { RowPageButtons(state: pager) }
            }
            ScrollView(.horizontal) {
                LazyHStack(alignment: .top, spacing: 12) {
                    ForEach(games, id: \.id) { game in
                        Button {
                            onGameClick(game.id)
                        } label: {
                            VStack(alignment: .leading, spacing: 8) {
                                GameCover(url: game.coverUrl, width: coverWidth, classic: game.isClassic)
                                Text(game.title)
                                    .font(HydraFont.bodySmall.weight(.semibold))
                                    .foregroundStyle(HydraColors.muted)
                                    .lineLimit(1)
                            }
                            .frame(width: coverWidth, alignment: .leading)
                            .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(game.title)
                    }
                }
                .scrollTargetLayout()
            }
            .scrollIndicators(.hidden)
            .contentMargins(.horizontal, 16, for: .scrollContent)
            .rowPager(pager)
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { rowWidth = $0 }
        .padding(.top, GameLayout.sectionGap)
    }
}

// MARK: - Loading

/// Shimmer-free skeleton that mirrors the page while details load.
struct GameLoading: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Rectangle().fill(HydraColors.surfaceLow).frame(height: GameLayout.heroHeight)
            VStack(alignment: .leading, spacing: 12) {
                block(width: 220, height: 28, radius: HydraRadius.small)
                block(width: 160, height: 18, radius: HydraRadius.extraSmall)
                block(height: 48)
                block().aspectRatio(16 / 9, contentMode: .fit)
                block(height: 72)
            }
            .padding(16)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .accessibilityElement()
        .accessibilityLabel(String(localized: "Loading", bundle: #bundle))
    }

    private func block(width: CGFloat? = nil, height: CGFloat? = nil, radius: CGFloat = HydraRadius.medium) -> some View {
        RoundedRectangle(cornerRadius: radius, style: .continuous)
            .fill(HydraColors.surfaceLow)
            .frame(width: width, height: height)
            .frame(maxWidth: width == nil ? .infinity : nil, alignment: .leading)
    }
}
