import SwiftUI
import HydraData
import HydraDesign
import HydraModel
import HydraUI

// Android's AchievementsScreen.kt (AchievementsContent and its parts).

struct AchievementsContent: View {
    let model: AchievementsViewModel
    let onAddToLibrary: @MainActor () -> Void

    @State private var bar = HeroBarState()
    @State private var position = ScrollPosition()
    @State private var souvenir: String?
    @State private var searchOpen = false
    /// Whether the search was open, kept when iOS ends the app (Android's `rememberSaveable`), so a
    /// restored query shows in its field.
    @RouteSaved("searchOpen") private var savedSearchOpen: Bool?
    /// The system search field is active (focused, with its ✕).
    @State private var searchActive = false

    var body: some View {
        let state = model.uiState
        Group {
            switch state {
            case .loading:
                SubpageLoading()
                    .subpageNavigation(title: String(localized: "Achievements", bundle: #bundle), bar: nil)
            case .adultContentHidden:
                AdultContentHiddenState()
                    .subpageNavigation(title: String(localized: "Achievements", bundle: #bundle), bar: nil)
            case .notFound, .error:
                SubpageGameError(notFound: state == .notFound, onRetry: model.retry)
                    .subpageNavigation(title: String(localized: "Achievements", bundle: #bundle), bar: nil)
            case let .success(page):
                loaded(page)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(HydraColors.background)
        .fullscreenImageViewer(
            images: souvenir.map { [FullscreenImage(url: $0, accessibilityLabel: String(localized: "View souvenir", bundle: #bundle))] } ?? [],
            selection: $souvenir
        )
        .onAppear { if savedSearchOpen == true { searchOpen = true } }
        .onChange(of: searchOpen) { _, open in savedSearchOpen = open ? true : nil }
    }

    @ViewBuilder
    private func loaded(_ page: AchievementsPage) -> some View {
        Group {
            if searchOpen {
                searchResults(page)
            } else {
                SubpageScroll(bar: $bar, position: $position) {
                    SubpageHero(game: page.game, overline: String(localized: "Achievements", bundle: #bundle), bar: bar)
                } content: {
                    overview(page)
                }
                .subpageNavigation(title: String(localized: "Achievements", bundle: #bundle), bar: bar)
                .toolbar {
                    if page.progress.total > 0 {
                        ToolbarItem(placement: .topBarTrailing) {
                            Button(String(localized: "Search achievements", bundle: #bundle), systemImage: "magnifyingglass") { searchOpen = true }
                        }
                    }
                }
            }
        }
        #if DEBUG
        .task { openDebugState(page) }
        #endif
    }
    @ViewBuilder
    private func overview(_ page: AchievementsPage) -> some View {
        if page.progress.total == 0 {
            EmptyState(icon: .trophy, title: String(localized: "No achievements", bundle: #bundle), message: String(localized: "This game doesn't have achievements.", bundle: #bundle))
        } else {
            if page.inLibrary {
                ProgressSummary(progress: page.progress)
                if page.showCloudNote {
                    CloudNote(String(localized: "Syncing achievements from your PC needs Hydra Cloud.", bundle: #bundle))
                        .padding(.horizontal, 16)
                        .padding(.top, 16)
                }
                FilterTabs(filter: page.filter, progress: page.progress, onFilterChange: model.setFilter)
                    .padding(.top, 16)
            } else {
                CatalogueSummary(progress: page.progress)
                TrackProgressCard(onAddToLibrary: onAddToLibrary)
            }
            results(page)
        }
    }

    /// Android's `AchievementSearch`: the field in the bar, then the tabs and the results, without
    /// the hero. Closing it (the field's ✕) clears the query.
    private func searchResults(_ page: AchievementsPage) -> some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                if page.inLibrary {
                    FilterTabs(filter: page.filter, progress: page.progress, onFilterChange: model.setFilter)
                }
                results(page)
            }
            .padding(.bottom, 24)
        }
        .scrollDismissesKeyboard(.immediately)
        .scrollEdgeEffectStyle(.soft, for: .top)
        .navigationTitle(String(localized: "Achievements", bundle: #bundle))
        .navigationBarTitleDisplayMode(.inline)
        .searchable(
            text: Binding(get: { model.query }, set: { model.setQuery($0) }),
            isPresented: $searchActive,
            placement: .navigationBarDrawer(displayMode: .always),
            prompt: String(localized: "Search achievements", bundle: #bundle)
        )
        .onChange(of: searchActive) { _, active in
            guard !active else { return }
            searchOpen = false
            model.setQuery("")
        }
        // Focus the field once it's in the bar; it only opens empty, as on Android.
        .task { searchActive = true }
    }

    @ViewBuilder
    private func results(_ page: AchievementsPage) -> some View {
        let searching = !page.query.allSatisfy(\.isWhitespace)
        if searching && page.sections.allSatisfy(\.achievements.isEmpty) {
            EmptyState(icon: .search, title: String(localized: "No achievements match your search", bundle: #bundle), message: String(localized: "Try a different name or description.", bundle: #bundle))
        } else {
            ForEach(page.sections, id: \.kind) { section in
                if !(searching && section.achievements.isEmpty) {
                    SectionTitleRow(section: section) { model.setSort(section.kind, $0) }
                    if section.achievements.isEmpty {
                        SectionEmpty(kind: section.kind)
                    } else {
                        ForEach(groups(section, sets: page.grouped ? page.sets : nil), id: \.id) { group in
                            if let header = group.header { SetHeader(group: header) }
                            ForEach(Array(group.items.enumerated()), id: \.element.id) { index, achievement in
                                AchievementRow(
                                    achievement: achievement,
                                    owned: page.inLibrary,
                                    covered: page.covered(achievement),
                                    isFirst: index == 0,
                                    isLast: index == group.items.count - 1,
                                    onReveal: { model.reveal(achievement.id) },
                                    onSouvenir: { souvenir = $0 }
                                )
                            }
                        }
                    }
                }
            }
        }
    }

    #if DEBUG
    /// achievements.search · achievements.unlocked · achievements.locked · achievements.souvenir · achievements.scrolled
    private func openDebugState(_ page: AchievementsPage) {
        if debugOpens("achievements.search") { searchOpen = true }
        if debugOpens("achievements.unlocked") { model.setFilter(.unlocked) }
        if debugOpens("achievements.locked") { model.setFilter(.locked) }
        if debugOpens("achievements.souvenir") {
            souvenir = page.sections.flatMap(\.achievements).first { $0.isUnlocked && $0.souvenirUrl != nil }?.souvenirUrl
        }
        if debugOpens("achievements.scrolled") { position.scrollTo(y: 420) }
    }
    #endif
}

/// One set's rows within a section; `header` nil when the game has no sets to group by.
private struct SectionGroup {
    var id: String
    var header: AchievementSetGroup?
    var items: [Achievement]
}

private func groups(_ section: AchievementSection, sets: [AchievementSetGroup]?) -> [SectionGroup] {
    guard let sets else { return [SectionGroup(id: "\(section.kind)", header: nil, items: section.achievements)] }
    return sets.compactMap { group in
        let items = section.achievements.filter { $0.set?.id == group.set?.id }
        guard !items.isEmpty else { return nil }
        return SectionGroup(id: "\(section.kind)-\(group.set.map { String($0.id) } ?? "none")", header: group, items: items)
    }
}

// MARK: - Summary

private struct ProgressSummary: View {
    let progress: AchievementProgress

    var body: some View {
        let percent = achievementPercent(unlocked: progress.unlocked, total: progress.total)
        let percentLabel = String(localized: "\(percent)%", bundle: #bundle)
        let completeLabel = String(localized: "complete", bundle: #bundle)
        HStack(spacing: 18) {
            ProgressRing(progress: progress.fraction) {
                VStack(spacing: 0) {
                    Text(percentLabel)
                        .font(HydraFont.titleLarge.weight(.bold))
                        .foregroundStyle(HydraColors.muted)
                    Text(completeLabel)
                        .font(HydraFont.labelSmall.weight(.regular))
                        .foregroundStyle(HydraColors.secondary)
                }
                .minimumScaleFactor(0.7)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(percentLabel + " " + completeLabel)
            VStack(alignment: .leading, spacing: 4) {
                Text("\(progress.unlocked) of \(progress.total) unlocked", bundle: #bundle)
                    .font(HydraFont.titleMedium)
                    .foregroundStyle(HydraColors.muted)
                if progress.maxPoints > 0 {
                    let points = Text(progress.points.formatted(.number)).foregroundStyle(HydraColors.muted).fontWeight(.semibold)
                    Text("\(points) of \(progress.maxPoints.formatted(.number)) points", bundle: #bundle)
                        .font(HydraFont.bodySmall)
                        .foregroundStyle(HydraColors.secondary)
                }
                if let latest = progress.latest {
                    HStack(spacing: 8) {
                        RemoteImage(latest.iconUrl) { HydraColors.surfaceLow } failure: { HydraColors.surfaceLow }
                            .frame(width: 22, height: 22)
                            .clipShape(.hydraRounded(HydraRadius.extraSmall))
                        let name = Text(latest.name).foregroundStyle(HydraColors.body).fontWeight(.semibold)
                        Text("Latest: \(name) · \(formatRelativeTime(latest.unlockedAt ?? 0))", bundle: #bundle)
                            .font(HydraFont.labelMedium.weight(.regular))
                            .foregroundStyle(HydraColors.secondary)
                            .lineLimit(1)
                    }
                    .padding(.top, 6)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 16)
        .padding(.top, 12)
    }
}

private struct FilterTabs: View {
    let filter: AchievementFilter
    let progress: AchievementProgress
    let onFilterChange: @MainActor (AchievementFilter) -> Void

    var body: some View {
        HydraTabRow(
            tabs: [
                HydraTab(String(localized: "All", bundle: #bundle), count: progress.total),
                HydraTab(String(localized: "achievements_filter_unlocked", defaultValue: "Unlocked", bundle: #bundle), count: progress.unlocked),
                HydraTab(String(localized: "achievements_filter_locked", defaultValue: "Locked", bundle: #bundle), count: progress.total - progress.unlocked),
            ],
            selectedIndex: AchievementFilter.allCases.firstIndex(of: filter) ?? 0
        ) { index in
            onFilterChange(AchievementFilter.allCases[index])
        }
    }
}

/// The game isn't in the library: what there is to unlock.
private struct CatalogueSummary: View {
    let progress: AchievementProgress

    var body: some View {
        var items = [StatItem(label: String(localized: "Achievements", bundle: #bundle), value: progress.total.formatted(.number))]
        if progress.maxPoints > 0 { items.append(StatItem(label: String(localized: "Points", bundle: #bundle), value: progress.maxPoints.formatted(.number))) }
        items.append(StatItem(label: String(localized: "Hidden", bundle: #bundle), value: progress.hidden.formatted(.number)))
        return StatsCard(items)
            .padding(.horizontal, 16)
            .padding(.top, 12)
    }
}

private struct TrackProgressCard: View {
    let onAddToLibrary: @MainActor () -> Void

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: HydraRadius.card, style: .continuous)
        HStack(spacing: 12) {
            HydraIconImage(.trophy)
                .font(.system(size: 18))
                .foregroundStyle(HydraColors.body)
                .frame(width: 36, height: 36)
                .background(HydraColors.muted.opacity(0.08), in: .hydraRounded(HydraRadius.medium))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 0) {
                Text("Track your progress", bundle: #bundle)
                    .font(HydraFont.titleSmall)
                    .foregroundStyle(HydraColors.muted)
                Text("Add it to your library to see what you unlock", bundle: #bundle)
                    .font(HydraFont.labelMedium.weight(.regular))
                    .foregroundStyle(HydraColors.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            Button(String(localized: "Add", bundle: #bundle), systemImage: "plus", action: onAddToLibrary)
                .hydraButton(.primary, size: .regular)
        }
        .padding(.leading, 12)
        .padding(.trailing, 10)
        .padding(.vertical, 10)
        .overlay(shape.strokeBorder(HydraColors.border, lineWidth: 1))
        .padding(.horizontal, 16)
        .padding(.top, 8)
    }
}

// MARK: - Sections

private struct SectionTitleRow: View {
    let section: AchievementSection
    let onSortChange: @MainActor (AchievementSort) -> Void

    var body: some View {
        SectionHeader(sectionTitle(section.kind), count: "\(section.achievements.count)") {
            if section.achievements.count > 1 {
                SubpageSortMenu(selected: section.sort, options: section.kind.sorts, label: sortLabel, onSelect: onSortChange)
            }
        }
        .padding(.top, 16)
        .padding(.bottom, 4)
    }
}

private func sectionTitle(_ kind: AchievementSectionKind) -> String {
    switch kind {
    case .unlocked: String(localized: "achievements_filter_unlocked", defaultValue: "Unlocked", bundle: #bundle)
    case .locked: String(localized: "achievements_filter_locked", defaultValue: "Locked", bundle: #bundle)
    case .all: String(localized: "All achievements", bundle: #bundle)
    }
}

func sortLabel(_ sort: AchievementSort) -> String {
    switch sort {
    case .recent: String(localized: "Recent", bundle: #bundle)
    case .gameOrder: String(localized: "Game order", bundle: #bundle)
    case .mostPoints: String(localized: "Most points", bundle: #bundle)
    case .fewestPoints: String(localized: "Fewest points", bundle: #bundle)
    case .mostCommon: String(localized: "Most common", bundle: #bundle)
    case .mostRare: String(localized: "Most rare", bundle: #bundle)
    }
}

private struct SectionEmpty: View {
    let kind: AchievementSectionKind

    var body: some View {
        if kind == .locked {
            EmptyState(icon: .checkCircle, title: String(localized: "All unlocked", bundle: #bundle), message: String(localized: "You've unlocked every achievement in this game.", bundle: #bundle))
        } else {
            EmptyState(icon: .trophy, title: String(localized: "Nothing unlocked yet", bundle: #bundle), message: String(localized: "Play the game to start unlocking achievements.", bundle: #bundle))
        }
    }
}

/// An achievement set's name and how much of it is unlocked: one count, or yours and theirs in
/// `countWidth` columns while comparing.
struct SetHeader: View {
    let name: String
    let counts: [String]
    var countWidth: CGFloat?

    init(group: AchievementSetGroup) {
        name = setName(group.set)
        counts = ["\(group.unlocked) / \(group.total)"]
    }

    init(name: String, counts: [String], countWidth: CGFloat? = nil) {
        self.name = name
        self.counts = counts
        self.countWidth = countWidth
    }

    var body: some View {
        HStack(spacing: 0) {
            Text(name)
                .font(HydraFont.labelLarge)
                .foregroundStyle(HydraColors.muted)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityAddTraits(.isHeader)
            ForEach(Array(counts.enumerated()), id: \.offset) { _, count in
                Text(count)
                    .font(HydraFont.labelMedium)
                    .foregroundStyle(HydraColors.secondary)
                    .lineLimit(1)
                    .frame(width: countWidth)
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 12)
        .padding(.bottom, 6)
    }
}

/// "Base game" for an unnamed set, "Other" for achievements outside every set.
func setName(_ set: AchievementSet?) -> String {
    guard let set else { return String(localized: "Other", bundle: #bundle) }
    return set.name ?? String(localized: "Base game", bundle: #bundle)
}

// MARK: - Rows

/// One row of a section card. `covered` hides a spoiler behind a blurred icon until tapped;
/// `owned` greys out and badges the ones still locked.
private struct AchievementRow: View {
    let achievement: Achievement
    let owned: Bool
    let covered: Bool
    let isFirst: Bool
    let isLast: Bool
    let onReveal: @MainActor () -> Void
    let onSouvenir: @MainActor (String) -> Void

    var body: some View {
        VStack(spacing: 0) {
            if !isFirst { HydraDivider().padding(.leading, 80) }
            HStack(spacing: 14) {
                if covered {
                    Button(action: onReveal) { summary }
                        .buttonStyle(.plain)
                        .accessibilityHint(String(localized: "Reveal", bundle: #bundle))
                } else {
                    summary
                }
                if achievement.isUnlocked, let url = achievement.souvenirUrl {
                    Button { onSouvenir(url) } label: {
                        RemoteImage(url, accessibilityLabel: String(localized: "Screenshot taken when \(achievement.name) was unlocked", bundle: #bundle)) {
                            HydraColors.surfaceLowest
                        } failure: {
                            HydraColors.surfaceLowest
                        }
                        .frame(width: 56, height: 36)
                        .clipShape(.hydraRounded(HydraRadius.extraSmall))
                        .overlay(RoundedRectangle(cornerRadius: HydraRadius.extraSmall, style: .continuous).strokeBorder(HydraColors.borderStrong, lineWidth: 1))
                        .frame(minHeight: 44)
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint(String(localized: "View souvenir", bundle: #bundle))
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
        }
        .cardSegment(isFirst: isFirst, isLast: isLast)
        .padding(.horizontal, 16)
    }

    private var summary: some View {
        HStack(spacing: 14) {
            AchievementIcon(achievement: achievement, covered: covered, locked: owned && !achievement.isUnlocked, unlocked: owned && achievement.isUnlocked)
            VStack(alignment: .leading, spacing: 1) {
                HStack(alignment: .top, spacing: 8) {
                    Text(covered ? String(localized: "Hidden achievement", bundle: #bundle) : achievement.name)
                        .font(HydraFont.titleSmall)
                        .foregroundStyle(HydraColors.muted)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    if let points = achievement.points {
                        PointsLabel(points: points, unlocked: achievement.isUnlocked)
                    }
                }
                let description = covered ? String(localized: "Contains spoilers · tap to reveal", bundle: #bundle) : achievement.description
                if let description, !description.allSatisfy(\.isWhitespace) {
                    Text(description)
                        .font(HydraFont.bodySmall)
                        .foregroundStyle(HydraColors.secondary)
                        .lineLimit(3)
                }
                meta.padding(.top, 3)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var meta: some View {
        let unlockedAt = achievement.unlockedAt
        let percent = covered ? nil : achievement.rarityPercent
        if unlockedAt != nil || percent != nil {
            FlowLayout(spacing: 6, lineSpacing: 2) {
                if let unlockedAt {
                    MetaText(String(localized: "Unlocked \(formatReviewDate(unlockedAt))", bundle: #bundle))
                }
                if unlockedAt != nil, percent != nil {
                    MetaText("·").accessibilityHidden(true)
                }
                if let percent {
                    HStack(spacing: 4) {
                        HydraIconImage(.players)
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(HydraColors.secondary)
                            .accessibilityHidden(true)
                        MetaText(String(localized: "\(formatPercent(percent)) of players", bundle: #bundle))
                    }
                    if achievement.isRare {
                        StatusBadge(String(localized: "Rare", bundle: #bundle), tone: HydraColors.warning)
                    }
                }
            }
        }
    }
}

private struct MetaText: View {
    let text: String

    init(_ text: String) {
        self.text = text
    }

    var body: some View {
        Text(text)
            .font(HydraFont.labelMedium.weight(.regular))
            .foregroundStyle(HydraColors.secondary)
    }
}

/// "1,540 pts": the number white once unlocked, the unit small and grey.
private struct PointsLabel: View {
    let points: Int
    let unlocked: Bool

    var body: some View {
        let number = Text(points.formatted(.number))
            .fontWeight(unlocked ? .bold : .semibold)
            .foregroundStyle(unlocked ? HydraColors.muted : HydraColors.body)
        let unit = Text("pts", bundle: #bundle).font(.caption2.weight(.regular)).foregroundStyle(HydraColors.secondary)
        Text("\(number) \(unit)")
            .font(HydraFont.titleSmall)
            .lineLimit(1)
            .fixedSize()
    }
}

struct AchievementIcon: View {
    let achievement: Achievement
    let covered: Bool
    let locked: Bool
    var unlocked = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: HydraRadius.small, style: .continuous)
        ZStack {
            HydraColors.surfaceLowest
            if covered {
                image(achievement.iconUrl)
                    .grayscale(1)
                    .blur(radius: 7)
                    .opacity(0.55)
                HydraIconImage(.eyeOff)
                    .font(.system(size: 20, weight: .medium))
                    .foregroundStyle(HydraColors.body)
            } else if locked {
                image(achievement.lockedIconUrl ?? achievement.iconUrl)
                    .grayscale(achievement.lockedIconUrl == nil ? 1 : 0)
            } else {
                image(achievement.iconUrl)
            }
        }
        .frame(width: 52, height: 52)
        .clipShape(shape)
        .overlay(shape.strokeBorder(HydraColors.borderStrong, lineWidth: 1))
        .overlay(alignment: .bottomTrailing) {
            if (locked || unlocked) && !covered {
                HydraIconImage(locked ? .lock : .check)
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(locked ? HydraColors.secondary : HydraColors.muted)
                    .frame(width: 20, height: 20)
                    .background(HydraColors.surfaceLow, in: shape)
                    .overlay(shape.strokeBorder(HydraColors.borderStrong, lineWidth: 1))
                    .offset(x: 4, y: 4)
                    .accessibilityLabel(locked ? String(localized: "Locked", bundle: #bundle) : String(localized: "Unlocked", bundle: #bundle))
            }
        }
    }

    private func image(_ url: String) -> some View {
        RemoteImage(url) { Color.clear } failure: { Color.clear }
    }
}

// MARK: - Previews

#if DEBUG
#Preview("Achievements · owned") {
    NavigationStack {
        AchievementsContent(model: SubpagePreviews.achievementsModel(inLibrary: true), onAddToLibrary: {})
    }
    .preferredColorScheme(.dark)
}

#Preview("Achievements · not in library") {
    NavigationStack {
        AchievementsContent(model: SubpagePreviews.achievementsModel(inLibrary: false), onAddToLibrary: {})
    }
    .preferredColorScheme(.dark)
}

#Preview("Achievements · loading") {
    NavigationStack {
        AchievementsContent(model: SubpagePreviews.achievementsModel(loading: true), onAddToLibrary: {})
    }
    .preferredColorScheme(.dark)
}
#endif
