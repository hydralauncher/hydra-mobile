import SwiftUI
import HydraData
import HydraDesign
import HydraModel
import HydraUI

private let cardShape = RoundedRectangle(cornerRadius: 4, style: .continuous)
private let cellShape = RoundedRectangle(cornerRadius: 2, style: .continuous)
private let streaksPage = 5
private let maxWeeks = 53
private let lowPlaySeconds: Int64 = 3_600
private let highPlaySeconds: Int64 = 3 * 3_600
private let minMonthLabelGap = 3
private let cellSize: CGFloat = 12
private let cellGap: CGFloat = 6
private let dayLabelWidth: CGFloat = 30
private let weekdaySymbols: [String] = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.locale = DeviceLocale.current
    return calendar.shortWeekdaySymbols
}()
private let cardSurface = Color(hex: 0x121212)
private let heatLevels = [
    Color(hex: 0xFFFFFF, opacity: 15.0 / 255), Color(hex: 0x22C7EE, opacity: 71.0 / 255),
    Color(hex: 0x6A8CFF, opacity: 158.0 / 255), Color(hex: 0xC98DFF),
]

/// Streaks among friends and the viewer's play activity. Entry point the app target routes to.
/// Keep this initializer's signature: `ios/App` calls it.
public struct LeaderboardStatsScreen: View {
    @State private var model: LeaderboardStatsViewModel

    public init(dependencies: HydraDependencies) {
        var repository = dependencies.leaderboards
        #if DEBUG
        repository = DebugLeaderboardState.wrap(repository)
        #endif
        _model = State(initialValue: LeaderboardStatsViewModel(repository: repository))
    }

    public var body: some View {
        StatsContent(model: model)
            .task(id: model.reloads) { await model.load() }
    }
}

struct StatsContent: View {
    let model: LeaderboardStatsViewModel
    @Environment(\.navigate) private var navigate
    @Environment(\.selectTab) private var selectTab

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                StatsCard {
                    Text("Streaks among friends", bundle: #bundle).font(HydraFont.titleSmall.weight(.bold)).foregroundStyle(HydraColors.muted)
                    switch model.streaks {
                    case .loading:
                        ForEach(0..<3, id: \.self) { _ in cardShape.fill(HydraColors.surfaceLow).frame(height: 72) }
                    case .failed, .unavailable, .adultContentHidden:
                        BoardFailure(load: model.streaks, onRetry: model.retry)
                    case let .ready(streaks):
                        FriendStreaks(friends: streaks.filter { $0.user.id != model.me?.id }, onProfile: openProfile, onFindFriends: { selectTab(.friends) })
                    }
                }
                StatsCard {
                    switch model.activity {
                    case .loading:
                        cardShape.fill(HydraColors.surfaceLow).frame(height: 180)
                    case .failed, .unavailable, .adultContentHidden:
                        BoardFailure(load: model.activity, onRetry: model.retry)
                    case let .ready(activity):
                        ActivityHeatmap(activity: activity)
                    }
                }
            }
            .padding(16)
        }
        .background(HydraColors.background)
        .navigationTitle(String(localized: "Your stats", bundle: #bundle))
        .navigationBarTitleDisplayMode(.inline)
    }

    private func openProfile(_ user: LeaderboardUser) {
        let summary = user.toSummary()
        navigate(.profile(userId: summary.id, displayName: summary.displayName, avatarURL: summary.avatarUrl.flatMap(URL.init(string:)), isCloudSubscriber: summary.isCloudSubscriber))
    }
}

private struct StatsCard<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 16) { content }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(cardSurface)
            .clipShape(cardShape)
            .overlay(cardShape.strokeBorder(HydraColors.border, lineWidth: 1))
    }
}

private struct FriendStreaks: View {
    let friends: [FriendStreak]
    let onProfile: (LeaderboardUser) -> Void
    let onFindFriends: () -> Void
    @State private var shown = streaksPage

    var body: some View {
        if friends.isEmpty {
            Text("No friend is on a streak right now. A day counts after 15 minutes of play.", bundle: #bundle)
                .font(HydraFont.bodySmall)
                .foregroundStyle(HydraColors.body)
            // Full width, as Android's `Modifier.fillMaxWidth()` buttons: the label fills, not the frame.
            Button(action: onFindFriends) { Text("Find friends", bundle: #bundle).frame(maxWidth: .infinity) }
                .hydraButton(.outline, size: .regular)
        } else {
            VStack(spacing: 8) {
                ForEach(friends.prefix(shown), id: \.user.id) { friend in
                    FriendStreakRow(friend: friend) { onProfile(friend.user) }
                }
            }
            if friends.count > shown {
                Button { shown += streaksPage } label: { Text("Show more", bundle: #bundle).frame(maxWidth: .infinity) }
                    .hydraButton(.outline, size: .regular)
            }
        }
    }
}

private struct FriendStreakRow: View {
    let friend: FriendStreak
    let onClick: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    private var streak: some View {
        Text(daysText(friend.days)).font(HydraFont.body.weight(.bold)).foregroundStyle(HydraColors.muted)
    }

    var body: some View {
        Button(action: onClick) {
            HStack(spacing: 8) {
                UserAvatar(user: friend.user.toSummary(), size: 40, presence: friend.online ? .online : .offline, ringColor: cardSurface)
                VStack(alignment: .leading, spacing: 0) {
                    Text(friend.user.displayName).font(HydraFont.bodySmall).foregroundStyle(HydraColors.muted)
                        .lineLimit(typeSize.isAccessibilitySize ? 2 : 1)
                    Text(friend.online ? String(localized: "Online", bundle: #bundle) : String(localized: "Offline", bundle: #bundle)).font(HydraFont.labelSmall.weight(.regular)).foregroundStyle(HydraColors.body.opacity(0.7))
                    // At accessibility sizes the streak goes under the name: beside it, it left the
                    // name a few letters and split "Online" in two.
                    if typeSize.isAccessibilitySize { streak }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                // Measured before the name, as Android's unweighted Row child: the streak never wraps.
                if !typeSize.isAccessibilitySize { streak.layoutPriority(1) }
            }
            .padding(.horizontal, 16).padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: 72)
            .background {
                BannerBackground(
                    friend.user.bannerUrl,
                    scrim: LinearGradient(colors: [.black.opacity(0.75), .black.opacity(0.3)], startPoint: .leading, endPoint: .trailing)
                )
            }
            .clipShape(cardShape)
            .contentShape(cardShape)
        }
        .buttonStyle(RowPressStyle())
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Heatmap

private let utc: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "UTC")!
    calendar.firstWeekday = 2
    return calendar
}()

extension LocalDate {
    /// Midnight UTC of this calendar day.
    var utcDate: Date {
        utc.date(from: DateComponents(year: year, month: month, day: day)) ?? Date(timeIntervalSince1970: 0)
    }

    init(utc date: Date) {
        let parts = utc.dateComponents([.year, .month, .day], from: date)
        self.init(year: parts.year ?? 1970, month: parts.month ?? 1, day: parts.day ?? 1)
    }
}

/// How much was played on a day, as the heatmap's shade: none, under an hour, under three, more.
func heatLevel(_ seconds: Int64) -> Int {
    if seconds <= 0 { return 0 }
    if seconds < lowPlaySeconds { return 1 }
    if seconds < highPlaySeconds { return 2 }
    return 3
}

/// The columns of week starts that get a month label: each month's first column, unless the next
/// label would sit closer than three columns.
func monthLabelColumns(_ weeks: [LocalDate]) -> Set<Int> {
    let starts = weeks.indices.filter { $0 == 0 || weeks[$0 - 1].month != weeks[$0].month }
    return Set(starts.enumerated().compactMap { position, index in
        let next = position + 1 < starts.count ? starts[position + 1] : nil
        return next == nil || next! - index >= minMonthLabelGap ? index : nil
    })
}

private struct ActivityHeatmap: View {
    let activity: PlayActivity
    @State private var selected = LocalDate(utc: Date())
    @State private var columns = 1

    var body: some View {
        let today = LocalDate(utc: Date())
        let byDate = Dictionary(activity.days.map { ($0.date, $0) }, uniquingKeysWith: { first, _ in first })
        VStack(alignment: .leading, spacing: 16) {
            // Title and streaks share a line while they fit; with large type the streaks drop
            // under the title instead of being squeezed a letter per line.
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .center) {
                    activityTitle.frame(maxWidth: .infinity, alignment: .leading)
                    streakStats
                }
                VStack(alignment: .leading, spacing: 8) {
                    activityTitle
                    ViewThatFits(in: .horizontal) {
                        streakStats
                        VStack(alignment: .leading, spacing: 4) {
                            StreakStat(label: String(localized: "Current", bundle: #bundle), days: activity.currentStreak)
                            StreakStat(label: String(localized: "Best", bundle: #bundle), days: activity.bestStreak)
                        }
                    }
                }
            }
            VStack(alignment: .leading, spacing: 4) {
                grid(columns: columns, today: today, byDate: byDate)
                legend(shownDays: activity.days.filter { $0.date.utcDate >= firstMonday(columns: columns, today: today) })
                SelectedDay(date: selected, today: today, day: byDate[selected])
            }
            .onGeometryChange(for: Int.self) { proxy in
                min(max(Int((proxy.size.width - dayLabelWidth - cellGap) / (cellSize + cellGap)), 1), maxWeeks)
            } action: { columns = $0 }
        }
    }

    private var activityTitle: some View {
        Text("Activity", bundle: #bundle).font(HydraFont.titleSmall.weight(.bold)).foregroundStyle(HydraColors.muted)
    }

    private var streakStats: some View {
        HStack(spacing: 12) {
            StreakStat(label: String(localized: "Current", bundle: #bundle), days: activity.currentStreak)
            StreakStat(label: String(localized: "Best", bundle: #bundle), days: activity.bestStreak)
        }
        .fixedSize()
    }

    private func firstMonday(columns: Int, today: LocalDate) -> Date {
        let monday = utc.dateInterval(of: .weekOfYear, for: today.utcDate)?.start ?? today.utcDate
        return utc.date(byAdding: .weekOfYear, value: -(columns - 1), to: monday) ?? monday
    }

    @ViewBuilder private func grid(columns: Int, today: LocalDate, byDate: [LocalDate: PlayDay]) -> some View {
        let first = firstMonday(columns: columns, today: today)
        let weeks = (0..<columns).compactMap { utc.date(byAdding: .weekOfYear, value: $0, to: first) }
        let mondays = weeks.map { LocalDate(utc: $0) }
        let labelled = monthLabelColumns(mondays)
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: cellGap) {
                // An invisible label sizes the row's height to the month names at any text size.
                Text(verbatim: "M").font(HydraFont.labelSmall.weight(.regular)).hidden().frame(width: dayLabelWidth, alignment: .leading)
                ForEach(mondays.indices, id: \.self) { index in
                    Color.clear.frame(width: cellSize)
                        .overlay(alignment: .leading) {
                            if labelled.contains(index) {
                                Text(monthName(weeks[index]))
                                    .font(HydraFont.labelSmall.weight(.regular))
                                    .foregroundStyle(HydraColors.body)
                                    .fixedSize()
                            }
                        }
                }
            }
            HStack(alignment: .top, spacing: cellGap) {
                VStack(alignment: .leading, spacing: cellGap) {
                    ForEach(0..<7, id: \.self) { index in
                        Text(index % 2 == 0 && index < 6 ? weekdaySymbols[(index + 1) % 7] : "")
                            .font(HydraFont.labelSmall.weight(.regular))
                            .foregroundStyle(HydraColors.body)
                            .lineLimit(1).fixedSize()
                            .frame(width: dayLabelWidth, height: cellSize, alignment: .leading)
                    }
                }
                ForEach(weeks.indices, id: \.self) { column in
                    VStack(spacing: cellGap) {
                        ForEach(0..<7, id: \.self) { offset in
                            let date = LocalDate(utc: utc.date(byAdding: .day, value: offset, to: weeks[column]) ?? weeks[column])
                            if date > today {
                                Color.clear.frame(width: cellSize, height: cellSize)
                            } else {
                                Button { selected = date } label: {
                                    cellShape.fill(heatLevels[heatLevel(byDate[date]?.seconds ?? 0)])
                                        .overlay { if date == selected { cellShape.strokeBorder(HydraColors.muted, lineWidth: 1) } }
                                        .frame(width: cellSize, height: cellSize)
                                }
                                .buttonStyle(.plain)
                                // The day as the readout under the grid says it, not an ISO date.
                                .accessibilityLabel(selectedDayText(date: date, today: today, day: byDate[date]))
                                .accessibilityAddTraits(date == selected ? .isSelected : [])
                            }
                        }
                    }
                }
            }
        }
    }

    private func monthName(_ date: Date) -> String {
        date.formatted(Date.FormatStyle(timeZone: utc.timeZone).month(.abbreviated).locale(DeviceLocale.current))
    }

    @ViewBuilder private func legend(shownDays: [PlayDay]) -> some View {
        let played = shownDays.filter { $0.seconds > 0 }
        let seconds = played.reduce(Int64(0)) { $0 + $1.seconds }
        HStack(spacing: 4) {
            Text(summary(played: played.count, seconds: seconds))
                .font(HydraFont.labelSmall.weight(.regular))
                .foregroundStyle(HydraColors.body)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text("Less", bundle: #bundle).font(HydraFont.labelSmall.weight(.regular)).foregroundStyle(HydraColors.body)
            ForEach(heatLevels.indices, id: \.self) { cellShape.fill(heatLevels[$0]).frame(width: cellSize, height: cellSize) }
            Text("More", bundle: #bundle).font(HydraFont.labelSmall.weight(.regular)).foregroundStyle(HydraColors.body)
        }
    }

    private func summary(played: Int, seconds: Int64) -> String {
        if played == 0 { return String(localized: "No activity in this period", bundle: #bundle) }
        let amount = seconds < lowPlaySeconds ? String(localized: "\(seconds / 60) min", bundle: #bundle) : String(localized: "\(seconds / 3_600) h", bundle: #bundle)
        return String(localized: "\(amount) in \(daysText(played))", bundle: #bundle)
    }
}

private struct StreakStat: View {
    let label: String
    let days: Int

    var body: some View {
        HStack(alignment: .lastTextBaseline, spacing: 4) {
            Text(label).font(HydraFont.labelSmall.weight(.regular)).foregroundStyle(HydraColors.body)
            Text(String(days)).font(HydraFont.body.weight(.bold)).foregroundStyle(HydraColors.muted)
            Text(String(localized: "leaderboards_days_word", defaultValue: "\(days) days", bundle: #bundle)).font(HydraFont.labelSmall.weight(.regular)).foregroundStyle(HydraColors.body)
        }
        .accessibilityElement(children: .combine)
    }
}

/// What happened on the day picked in the heatmap: the date, how long, and which games.
private struct SelectedDay: View {
    let date: LocalDate
    let today: LocalDate
    let day: PlayDay?

    var body: some View {
        Text(selectedDayText(date: date, today: today, day: day))
            .font(HydraFont.labelSmall.weight(.regular))
            .foregroundStyle(HydraColors.muted)
            .padding(8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(hex: 0xFFFFFF, opacity: 10.0 / 255), in: .rect(cornerRadius: 6))
            .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(HydraColors.border, lineWidth: 1))
    }
}

/// The heatmap's readout. Dates other than today and yesterday use the language's best pattern for
/// Android's `EEEMMMd` skeleton: "Wed, Dec 17" in English, "ср, 17 дек." in Russian.
func selectedDayText(date: LocalDate, today: LocalDate, day: PlayDay?, locale: Locale = DeviceLocale.current) -> String {
    let dayMonth = DateFormatter()
    dayMonth.locale = locale
    dayMonth.timeZone = utc.timeZone
    dayMonth.calendar = utc
    dayMonth.setLocalizedDateFormatFromTemplate("EEEMMMd")
    let yesterday = utc.date(byAdding: .day, value: -1, to: today.utcDate).map { LocalDate(utc: $0) }
    let label = date == today ? String(localized: "Today", bundle: #bundle)
        : date == yesterday ? String(localized: "Yesterday", bundle: #bundle) : dayMonth.string(from: date.utcDate)
    let seconds = day?.seconds ?? 0
    let hours = Int(seconds / 3_600)
    let minutes = Int((seconds % 3_600) / 60)
    let played = seconds <= 0 ? String(localized: "Didn't play", bundle: #bundle)
        : hours == 0 ? String(localized: "\(max(minutes, 1)) min", bundle: #bundle)
        : minutes == 0 ? String(localized: "\(hours) h", bundle: #bundle)
        : String(localized: "\(hours)\u{00A0}h \(minutes)\u{00A0}min", bundle: #bundle)
    let games = day.map(\.games).flatMap { $0.isEmpty ? nil : $0.joined(separator: ", ") }
    return [label, played, games].compactMap { $0 }.joined(separator: " · ")
}

// MARK: - Previews

#Preview("Stats") {
    let dependencies = HydraDependencies.fake()
    let model = LeaderboardStatsViewModel(repository: dependencies.leaderboards)
    NavigationStack { StatsContent(model: model).task(id: model.reloads) { await model.load() } }.preferredColorScheme(.dark)
}

#Preview("Unavailable") {
    let repository = FakeLeaderboardsRepository(features: LeaderboardFeatures(known: true, enabled: false, extended: false, reports: false))
    let model = LeaderboardStatsViewModel(repository: repository)
    NavigationStack { StatsContent(model: model).task(id: model.reloads) { await model.load() } }.preferredColorScheme(.dark)
}
