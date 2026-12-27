import SwiftUI
import HydraData
import HydraDesign
import HydraModel
import HydraUI

// Android's CompareAchievementsScreen.kt (CompareAchievementsContent and its parts).

private let statusCellWidth: CGFloat = 60
private let dateInset: CGFloat = 4
private let smallestDateScale: CGFloat = 0.3
private let compareIconSize: CGFloat = 44

struct CompareAchievementsContent: View {
    let model: CompareAchievementsViewModel
    let onOpenGame: @MainActor () -> Void

    @State private var bar = HeroBarState()
    @State private var position = ScrollPosition()

    var body: some View {
        let state = model.uiState
        Group {
            switch state {
            case .loading:
                SubpageLoading()
            case .error:
                SubpageGameError(notFound: false, onRetry: model.retry)
            case .needsCloud:
                unavailable(icon: .cloud, title: String(localized: "Comparison unavailable", bundle: #bundle), message: String(localized: "Comparing achievements needs Hydra Cloud on their account.", bundle: #bundle))
            case .profileHidden, .gameHidden:
                unavailable(icon: .eyeOff, title: String(localized: "Achievements hidden", bundle: #bundle), message: String(localized: "This player keeps this game or their profile private.", bundle: #bundle))
            case let .ready(ready):
                list(ready)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(HydraColors.background)
        .subpageNavigation(title: String(localized: "Compare achievements", bundle: #bundle), bar: state.isReady ? bar : nil)
        #if DEBUG
        .task(id: state.isReady) {
            if state.isReady, debugOpens("compare.comparing") { model.setComparing(true) }
        }
        #endif
    }

    private func unavailable(icon: HydraIcon, title: String, message: String) -> some View {
        EmptyState(icon: icon, title: title, message: message) {
            Button(String(localized: "Open game page", bundle: #bundle), action: onOpenGame)
                .hydraButton(.outline)
        }
    }

    private func list(_ state: CompareReady) -> some View {
        let comparison = state.comparison
        let owner = state.showsMine ? comparison.owner : nil
        let overline = String(localized: "Achievements · \(comparison.target.name)", bundle: #bundle)
        return SubpageScroll(bar: $bar, position: $position, heroUnderBar: state.game != nil) {
            if let game = state.game {
                Button(action: onOpenGame) {
                    SubpageHero(game: game, overline: overline, bar: bar)
                }
                .buttonStyle(.plain)
                .accessibilityHint(String(localized: "Open game page", bundle: #bundle))
            } else {
                Text(overline)
                    .font(HydraFont.titleMedium)
                    .foregroundStyle(HydraColors.muted)
                    .padding(.horizontal, 16)
                    .padding(.top, 16)
            }
        } content: {
            HStack(spacing: 8) {
                if let owner {
                    PlayerCard(player: owner, name: String(localized: "You", bundle: #bundle))
                }
                PlayerCard(player: comparison.target, name: comparison.target.name)
            }
            .padding(.horizontal, 16)
            .padding(.top, 16)

            CompareActions(state: state, onComparingChange: model.setComparing, onOpenGame: onOpenGame)

            if comparison.pointsTotal > 0 {
                PointsCard(total: comparison.pointsTotal, owner: owner, target: comparison.target)
            }

            HydraSearchField(text: Binding(get: { model.query }, set: { model.setQuery($0) }), prompt: String(localized: "Search achievements", bundle: #bundle))
                .padding(.horizontal, 16)
                .padding(.top, 16)

            FilterChips(state: state, onFilterChange: model.setFilter)

            HStack(spacing: 0) {
                SubpageSortMenu(selected: state.sort, options: CompareSort.allCases, label: compareSortLabel, onSelect: model.setSort)
                Spacer(minLength: 8)
                if owner != nil { StatusHeader(name: String(localized: "You", bundle: #bundle)) }
                StatusHeader(name: comparison.target.name)
            }
            .padding(.leading, 8)
            .padding(.trailing, 20)
            .padding(.top, 4)

            if state.entries.isEmpty {
                EmptyState(icon: .search, title: String(localized: "No achievements match your search", bundle: #bundle), message: String(localized: "Try a different name or description.", bundle: #bundle))
            }
            let runs = runsOfRows(state.entries)
            ForEach(Array(state.entries.enumerated()), id: \.element.id) { index, entry in
                switch entry {
                case let .setHeader(set, unlocked, total, mine):
                    let counts = mine.map { ["\($0) / \(total)", "\(unlocked) / \(total)"] } ?? ["\(unlocked) / \(total)"]
                    SetHeader(name: setName(set), counts: counts, countWidth: mine == nil ? nil : statusCellWidth)
                        .padding(.top, 4)
                case let .row(achievement, concealed):
                    CompareRow(
                        achievement: achievement,
                        concealed: concealed,
                        showMine: owner != nil,
                        targetName: comparison.target.name,
                        isFirst: runs.first[index],
                        isLast: runs.last[index],
                        onReveal: { model.reveal(achievement.key) }
                    )
                }
            }
        }
        .scrollDismissesKeyboard(.immediately)
    }
}

private extension CompareUiState {
    var isReady: Bool {
        if case .ready = self { true } else { false }
    }
}

/// Whether each entry starts or ends a run of rows, so a card's corners round only at its ends.
private func runsOfRows(_ entries: [CompareEntry]) -> (first: [Bool], last: [Bool]) {
    func isRow(_ index: Int) -> Bool {
        guard entries.indices.contains(index), case .row = entries[index] else { return false }
        return true
    }
    let first = entries.indices.map { isRow($0) && !isRow($0 - 1) }
    let last = entries.indices.map { isRow($0) && !isRow($0 + 1) }
    return (first, last)
}

func compareSortLabel(_ sort: CompareSort) -> String {
    switch sort {
    case .mostCommon: String(localized: "Most common", bundle: #bundle)
    case .mostRare: String(localized: "Most rare", bundle: #bundle)
    case .recent: String(localized: "Recently unlocked", bundle: #bundle)
    }
}

private func filterLabel(_ filter: CompareFilter, friend: String, comparing: Bool) -> String {
    switch filter {
    case .all: String(localized: "All", bundle: #bundle)
    case .both: String(localized: "Both", bundle: #bundle)
    case .neither: comparing ? String(localized: "Neither", bundle: #bundle) : String(localized: "compare_filter_locked", defaultValue: "Locked", bundle: #bundle)
    case .mine: String(localized: "You", bundle: #bundle)
    case .theirs: friend
    }
}

/// Java's `DateFormat.SHORT` in the device's locale with a two-digit year ("12/13/25" in the US,
/// "13/12/25" in Brazil), as Android's status columns show it.
func compareShortDate(_ millis: Int64, locale: Locale = DeviceLocale.current, timeZone: TimeZone = .current) -> String {
    let formatter = DateFormatter()
    formatter.locale = locale
    formatter.timeZone = timeZone
    formatter.dateStyle = .short
    formatter.timeStyle = .none
    formatter.dateFormat = formatter.dateFormat.replacing(/y+/, with: "yy")
    return formatter.string(from: Date(epochMillis: millis))
}

// MARK: - Header

private struct PlayerCard: View {
    let player: ComparedPlayer
    let name: String

    var body: some View {
        let progress = player.total == 0 ? 0 : Double(player.unlocked) / Double(player.total)
        HydraCard(padding: 12) {
            VStack(spacing: 10) {
                HStack(spacing: 10) {
                    UserAvatar(user: UserSummary(id: "", displayName: player.name, avatarUrl: player.avatarUrl, isCloudSubscriber: false), size: 32)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(name)
                            .font(HydraFont.titleSmall)
                            .foregroundStyle(HydraColors.muted)
                            .lineLimit(1)
                        Text("\(player.unlocked.formatted(.number)) / \(player.total.formatted(.number))")
                            .font(HydraFont.bodySmall)
                            .foregroundStyle(HydraColors.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Text(verbatim: "\(Int(progress * 100))%")
                        .font(HydraFont.titleSmall)
                        .foregroundStyle(HydraColors.muted)
                }
                HydraProgressBar(progress)
            }
            .accessibilityElement(children: .combine)
        }
        .frame(maxWidth: .infinity)
    }
}

private struct CompareActions: View {
    let state: CompareReady
    let onComparingChange: @MainActor (Bool) -> Void
    let onOpenGame: @MainActor () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                if state.canCompare {
                    Button { onComparingChange(!state.comparing) } label: {
                        Label(state.comparing ? String(localized: "Stop comparing", bundle: #bundle) : String(localized: "Compare with me", bundle: #bundle), hydraIcon: state.comparing ? .close : .players)
                            .frame(maxWidth: .infinity)
                    }
                    .hydraButton(.outline, size: .regular)
                }
                Button(action: onOpenGame) {
                    Label(String(localized: "Game page", bundle: #bundle), hydraIcon: .gamepad)
                        .frame(maxWidth: state.canCompare ? nil : .infinity)
                }
                .hydraButton(.outline, size: .regular)
            }
            if !state.canCompare {
                Text("Comparing with your own progress needs your Hydra Cloud.", bundle: #bundle)
                    .font(HydraFont.bodySmall)
                    .foregroundStyle(HydraColors.secondary)
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 12)
    }
}

private struct PointsCard: View {
    let total: Int
    let owner: ComparedPlayer?
    let target: ComparedPlayer

    var body: some View {
        HydraCard(padding: EdgeInsets(top: 12, leading: 14, bottom: 12, trailing: 14)) {
            HStack(spacing: 8) {
                HydraIconImage(.hydraLogo)
                    .frame(width: 16, height: 16)
                    .foregroundStyle(HydraColors.muted)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 0) {
                    Text("Hydra points", bundle: #bundle)
                        .font(HydraFont.titleSmall)
                        .foregroundStyle(HydraColors.muted)
                    Text("\(total.formatted(.number)) available", bundle: #bundle)
                        .font(HydraFont.bodySmall)
                        .foregroundStyle(HydraColors.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if let owner { PointsCell(name: String(localized: "You", bundle: #bundle), points: owner.points) }
                PointsCell(name: target.name, points: target.points)
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 12)
    }
}

private struct PointsCell: View {
    let name: String
    let points: Int?

    var body: some View {
        VStack(spacing: 0) {
            Text(points.map { $0.formatted(.number) } ?? "—")
                .font(HydraFont.titleSmall)
                .foregroundStyle(HydraColors.muted)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Text(name)
                .font(HydraFont.labelSmall)
                .foregroundStyle(HydraColors.secondary)
                .lineLimit(1)
        }
        .frame(width: statusCellWidth)
        .accessibilityElement(children: .combine)
    }
}

private struct FilterChips: View {
    let state: CompareReady
    let onFilterChange: @MainActor (CompareFilter) -> Void

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(state.filters, id: \.filter) { option in
                    let label = filterLabel(option.filter, friend: state.comparison.target.name, comparing: state.comparing)
                    HydraChip("\(label) \(option.count.formatted(.number))", isSelected: option.filter == state.filter) {
                        onFilterChange(option.filter)
                    }
                }
            }
            .padding(.horizontal, 16)
        }
        .scrollIndicators(.hidden)
        .padding(.top, 12)
    }
}

private struct StatusHeader: View {
    let name: String

    var body: some View {
        Text(name)
            .font(HydraFont.labelMedium)
            .foregroundStyle(HydraColors.secondary)
            .lineLimit(1)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 2)
            .frame(width: statusCellWidth)
    }
}

// MARK: - Rows

private struct CompareRow: View {
    let achievement: ComparedAchievement
    let concealed: Bool
    let showMine: Bool
    let targetName: String
    let isFirst: Bool
    let isLast: Bool
    let onReveal: @MainActor () -> Void

    var body: some View {
        VStack(spacing: 0) {
            if !isFirst { HydraDivider().padding(.leading, 70) }
            Group {
                if concealed {
                    Button(action: onReveal) { content }
                        .buttonStyle(.plain)
                        .accessibilityHint(String(localized: "Reveal", bundle: #bundle))
                } else {
                    content
                }
            }
        }
        .cardSegment(isFirst: isFirst, isLast: isLast)
        .padding(.horizontal, 16)
    }

    private var content: some View {
        HStack(spacing: 12) {
            CompareIcon(achievement: achievement, concealed: concealed, unlocked: achievement.theirs.unlocked || achievement.mine?.unlocked == true)
            VStack(alignment: .leading, spacing: 1) {
                Text(concealed ? String(localized: "Hidden achievement", bundle: #bundle) : achievement.name)
                    .font(HydraFont.titleSmall)
                    .foregroundStyle(HydraColors.muted)
                let description = concealed ? String(localized: "Contains spoilers · tap to reveal", bundle: #bundle) : achievement.description
                if let description, !description.allSatisfy(\.isWhitespace) {
                    Text(description)
                        .font(HydraFont.bodySmall)
                        .foregroundStyle(HydraColors.secondary)
                        .lineLimit(3)
                }
                let meta = [
                    concealed ? nil : achievement.rarityPercent.map { String(localized: "\(formatPercent($0)) of players", bundle: #bundle) },
                    achievement.points.map { String(localized: "compare_row_points", defaultValue: "\($0.formatted(.number)) pts", bundle: #bundle) },
                ].compactMap { $0 }.joined(separator: " · ")
                if !meta.isEmpty {
                    Text(meta)
                        .font(HydraFont.labelMedium.weight(.regular))
                        .foregroundStyle(HydraColors.secondary)
                        .padding(.top, 2)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            // Flush, so each column sits under its name in the sort row (Android's spacing drifts).
            HStack(spacing: 0) {
                if showMine { StatusCell(unlock: achievement.mine, who: String(localized: "You", bundle: #bundle)) }
                StatusCell(unlock: achievement.theirs, who: targetName)
            }
        }
        .padding(.leading, 12)
        .padding(.trailing, 4)
        .padding(.vertical, 12)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}

private struct StatusCell: View {
    let unlock: ComparedUnlock?
    let who: String

    var body: some View {
        let unlocked = unlock?.unlocked == true
        VStack(spacing: 2) {
            HydraIconImage(unlocked ? .checkCircle : .lock)
                .font(.system(size: 18, weight: .medium))
                .foregroundStyle(unlocked ? HydraColors.muted : HydraColors.placeholder)
            if let at = unlock?.at {
                Text(compareShortDate(at))
                    .font(HydraFont.labelSmall.weight(.regular))
                    .foregroundStyle(HydraColors.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(smallestDateScale)
                    .padding(.horizontal, dateInset)
            }
            if unlock?.hardcoreAt != nil {
                HydraTag(String(localized: "HC", bundle: #bundle))
            }
        }
        .frame(width: statusCellWidth)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(who + ": " + (unlocked ? String(localized: "Unlocked", bundle: #bundle) : String(localized: "Locked", bundle: #bundle)))
    }
}

private struct CompareIcon: View {
    let achievement: ComparedAchievement
    let concealed: Bool
    let unlocked: Bool

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: HydraRadius.small, style: .continuous)
        ZStack {
            HydraColors.surfaceLow
            if concealed {
                image
                    .grayscale(1)
                    .blur(radius: 7)
                    .opacity(0.55)
                HydraIconImage(.eyeOff)
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(HydraColors.body)
            } else {
                image.grayscale(unlocked ? 0 : 1)
            }
        }
        .frame(width: compareIconSize, height: compareIconSize)
        .clipShape(shape)
        .overlay(shape.strokeBorder(HydraColors.borderStrong, lineWidth: 1))
        .accessibilityHidden(true)
    }

    private var image: some View {
        RemoteImage(achievement.iconUrl) { Color.clear } failure: { Color.clear }
    }
}

// MARK: - Previews

#if DEBUG
#Preview("Compare · ready") {
    NavigationStack {
        CompareAchievementsContent(model: SubpagePreviews.compareModel(), onOpenGame: {})
    }
    .preferredColorScheme(.dark)
}

#Preview("Compare · comparing") {
    NavigationStack {
        CompareAchievementsContent(model: SubpagePreviews.compareModel(comparing: true), onOpenGame: {})
    }
    .preferredColorScheme(.dark)
}

#Preview("Compare · needs cloud") {
    NavigationStack {
        CompareAchievementsContent(model: SubpagePreviews.compareModel(result: .needsCloud), onOpenGame: {})
    }
    .preferredColorScheme(.dark)
}
#endif
