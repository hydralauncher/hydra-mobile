import SwiftUI
import HydraData
import HydraDesign
import HydraModel
import HydraUI

/// What the hero's action row can do about this person.
struct ProfileHeroActions {
    let onEditProfile: @MainActor () -> Void
    let onMessage: @MainActor (UserSummary) -> Void
    let onSendRequest: @MainActor () -> Void
    let onCancelRequest: @MainActor () -> Void
    let onAcceptRequest: @MainActor () -> Void
    let onRefuseRequest: @MainActor () -> Void
}

/// The profile's one overflow menu (LBX-1099): share and copy the friend code for anyone; report,
/// undo friendship and block for other users, as the relation allows. Android's sheet, as the
/// `Menu` its button opens.
struct ProfileMenu: View {
    let profile: UserProfile
    let shareText: String
    let onCopyFriendCode: @MainActor () -> Void
    let onReport: @MainActor () -> Void
    let onUndoFriendship: @MainActor () -> Void
    let onBlock: @MainActor () -> Void

    var body: some View {
        ShareLink(item: shareText) { menuLabel(String(localized: "Share profile", bundle: #bundle), .share) }
        Button(action: onCopyFriendCode) {
            Label {
                Text("Copy friend code", bundle: #bundle)
                Text(profile.user.id)
            } icon: {
                menuImage(.copy)
            }
        }
        if profile.relation != .myself {
            Divider()
            Button(action: onReport) { menuLabel(String(localized: "Report profile", bundle: #bundle), .flag) }
            if profile.relation == .friends {
                Button(role: .destructive, action: onUndoFriendship) { menuLabel(String(localized: "Undo friendship", bundle: #bundle), .userMinus) }
            }
            if profile.relation != .unknown {
                Button(role: .destructive, action: onBlock) { menuLabel(String(localized: "Block user", bundle: #bundle), .ban) }
            }
        }
    }
}

/// A menu row's label: menus draw SF Symbols only.
func menuLabel(_ title: String, _ icon: HydraIcon) -> some View {
    Label { Text(title) } icon: { menuImage(icon) }
}

private func menuImage(_ icon: HydraIcon) -> Image {
    Image(systemName: icon.systemName ?? "circle")
}

// MARK: - Hero

/// Banner (or the avatar colour's tint), the framed avatar overlapping it, and the action row.
/// The banner runs up under the bar, fades out as the page scrolls over it, and zooms to fill the
/// space when the page is pulled down.
struct ProfileHero: View {
    let profile: UserProfile
    let bar: HeroBarState
    /// The status bar and top bar over the banner.
    let barHeight: CGFloat
    /// Nil while loading: the action row stays empty.
    let menu: ProfileMenu?
    let actions: ProfileHeroActions?
    let onAvatarClick: @MainActor () -> Void
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    init(profile: UserProfile, bar: HeroBarState, barHeight: CGFloat, menu: ProfileMenu?, actions: ProfileHeroActions?, onAvatarClick: @escaping @MainActor () -> Void) {
        self.profile = profile
        self.bar = bar
        self.barHeight = barHeight
        self.menu = menu
        self.actions = actions
        self.onAvatarClick = onAvatarClick
    }

    var body: some View {
        // At accessibility text sizes the buttons don't fit beside the avatar; they wrap under it.
        let stacked = dynamicTypeSize.isAccessibilitySize
        VStack(alignment: .leading, spacing: 0) {
            VStack(spacing: 0) {
                Color.clear
                    .frame(height: ProfileLayout.bannerBelowBar)
                    .background(alignment: .bottom) {
                        banner.frame(height: ProfileLayout.bannerBelowBar + barHeight)
                    }
                    .heroRefreshSpinner(pull: bar.pull)
                Color.clear.frame(height: ProfileLayout.avatarOverlap)
            }
            .frame(maxWidth: .infinity)
            .overlay(alignment: .bottomLeading) {
                HStack(alignment: .bottom, spacing: 8) {
                    ProfileAvatar(profile: profile, onClick: onAvatarClick)
                    Spacer(minLength: 0)
                    if !stacked, let actions, let menu {
                        HeroActionRow(profile: profile, actions: actions, menu: menu)
                            .padding(.bottom, 4)
                    }
                }
                .padding(.horizontal, 16)
            }
            if stacked, let actions, let menu {
                HeroActionRow(profile: profile, actions: actions, menu: menu, wraps: true)
                    .padding(.horizontal, 16)
                    .padding(.top, 12)
            }
        }
    }

    private var banner: some View {
        ZStack {
            Group {
                if let url = profile.backgroundUrl {
                    RemoteImage(url, alignment: .center)
                        .overlay {
                            LinearGradient(
                                stops: [.init(color: HydraColors.background.opacity(0.5), location: 0), .init(color: .clear, location: 0.4)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        }
                } else {
                    // No banner: the desktop's tint from the avatar colour instead of a flat surface.
                    let tint = avatarColor(profile.user)
                    HydraColors.surfaceLowest.overlay {
                        LinearGradient(colors: [tint.opacity(0.28), tint.opacity(0.08)], startPoint: .topLeading, endPoint: .bottomTrailing)
                    }
                }
            }
            .heroStretch(pull: bar.pull)
            .heroScrollFade(scrolled: bar.scrolled, fadeDistance: ProfileLayout.bannerFadeDistance)
            // Rides with the page, so the banner always melts into it.
            LinearGradient(
                stops: [
                    .init(color: .clear, location: 0.4),
                    .init(color: HydraColors.background.opacity(0.2), location: 0.7),
                    .init(color: HydraColors.background, location: 1),
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        }
        .accessibilityHidden(true)
    }
}

/// 88 pt square avatar with a 4 pt border in the page colour, overlapping the hero. Tapping it
/// opens the picture.
private struct ProfileAvatar: View {
    let profile: UserProfile
    let onClick: @MainActor () -> Void
    @Environment(\.hydraAPIURL) private var apiURL

    var body: some View {
        let presence: Bool? = switch profile.relation == .myself ? nil : profile.presence {
        case nil, .unknown: nil
        case .offline: false
        case .inGame, .online: true
        }
        Group {
            // Only a picture of their own opens; a generated avatar is just their initial.
            if profile.user.avatarUrl != nil {
                Button(action: onClick) { picture }
                    .buttonStyle(.plain)
            } else {
                picture
            }
        }
        .withPresence(presence, orbSize: 18, ringColor: HydraColors.background)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(profile.user.displayName)
        .accessibilityHint(profile.user.avatarUrl != nil ? Text("View profile picture", bundle: #bundle) : Text(verbatim: ""))
    }

    private var picture: some View {
        Avatar(
            name: profile.user.displayName,
            background: avatarColor(profile.user),
            size: 80,
            imageURL: profile.user.avatarImageUrl(apiURL: apiURL),
            cornerRadius: 5
        )
        .padding(4)
        .background(HydraColors.background, in: .rect(cornerRadius: HydraRadius.medium))
    }
}

/// What you can do about this person, then the one overflow menu. "Friends" is a status, not a
/// second way into the same menu (LBX-1099).
private struct HeroActionRow: View {
    let profile: UserProfile
    let actions: ProfileHeroActions
    let menu: ProfileMenu
    var wraps = false

    var body: some View {
        let layout = wraps ? AnyLayout(FlowLayout(spacing: 8)) : AnyLayout(HStackLayout(spacing: 8))
        layout {
            switch profile.relation {
            case .myself:
                Button(action: actions.onEditProfile) { Label(String(localized: "Edit profile", bundle: #bundle), hydraIcon: .pencil) }
                    .hydraButton(.outline, size: .regular)
            case .friends:
                FriendsStatus()
                Button { actions.onMessage(profile.user) } label: { Label(String(localized: "Send message", bundle: #bundle), hydraIcon: .message) }
                    .labelStyle(.iconOnly)
                    .hydraIconButton()
            case .unrelated:
                Button(action: actions.onSendRequest) { Label(String(localized: "Add friend", bundle: #bundle), hydraIcon: .userPlus) }
                    .hydraButton(.primary, size: .regular)
            case .requestSent:
                Button(action: actions.onCancelRequest) { Label(String(localized: "Cancel request", bundle: #bundle), hydraIcon: .clock) }
                    .hydraButton(.outline, size: .regular)
            case .requestReceived:
                Button(action: actions.onRefuseRequest) { Label(String(localized: "Ignore request", bundle: #bundle), hydraIcon: .close) }
                    .labelStyle(.iconOnly)
                    .hydraIconButton()
                Button(String(localized: "Accept request", bundle: #bundle), action: actions.onAcceptRequest)
                    .hydraButton(.primary, size: .regular)
            case .unknown:
                // Signed out there's no account to befriend them from; the menu still shares and reports.
                EmptyView()
            }
            if profile.relation != .myself {
                Menu { menu } label: { Label(String(localized: "More options", bundle: #bundle), hydraIcon: .moreVertical) }
                    .labelStyle(.iconOnly)
                    .hydraIconButton()
            }
        }
    }
}

/// Teal "Friends" label with a check: says where you stand; the menu next to it holds the actions.
private struct FriendsStatus: View {
    var body: some View {
        HStack(spacing: 6) {
            HydraIconImage(.check, size: 16).font(.footnote.weight(.semibold))
            Text("Friends", bundle: #bundle).font(HydraFont.labelLarge)
        }
        .foregroundStyle(HydraColors.brandTealText)
        .padding(.horizontal, 12)
        .frame(minHeight: 40)
        .background(HydraColors.brandTeal.opacity(0.14), in: .rect(cornerRadius: HydraRadius.small))
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Identity

/// Name, then your friend code (or what they're playing), the bio and the badges.
struct ProfileIdentity: View {
    let profile: UserProfile
    let onBadgesClick: @MainActor () -> Void

    var body: some View {
        let isSelf = profile.relation == .myself
        VStack(alignment: .leading, spacing: 8) {
            Text(profile.user.displayName)
                .font(HydraFont.titleLarge)
                .foregroundStyle(HydraColors.muted)
                .lineLimit(1)
                .accessibilityAddTraits(.isHeader)
            if isSelf, let code = profile.friendCode {
                FriendCodeLine(code: code)
            } else if !isSelf, let game = profile.currentGame {
                GameActivityLine(currentGame: game)
            }
            let bio = profile.bio.trimmingCharacters(in: .whitespacesAndNewlines)
            if !bio.isEmpty {
                Text(bio)
                    .font(HydraFont.bodySmall)
                    .foregroundStyle(HydraColors.secondary)
                    .lineLimit(3)
            }
            if !profile.badges.isEmpty {
                BadgeStrip(badges: profile.badges, onClick: onBadgesClick)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16)
        .padding(.top, 16)
    }
}

/// "Friend code", the code, and a copy glyph; tapping copies it.
private struct FriendCodeLine: View {
    let code: String
    @Environment(\.toast) private var toast

    var body: some View {
        Button {
            UIPasteboard.general.string = code
            HydraHaptics.success()
            toast(Toast(String(localized: "Friend code copied", bundle: #bundle), style: .success))
        } label: {
            HStack(spacing: 6) {
                Text("Friend code", bundle: #bundle)
                    .font(HydraFont.labelMedium.weight(.regular))
                    .foregroundStyle(HydraColors.secondary)
                Text(code)
                    .font(.system(.caption, design: .monospaced).weight(.medium))
                    .tracking(0.5)
                    .foregroundStyle(HydraColors.body)
                HydraIconImage(.copy, size: 13)
                    .font(.caption2)
                    .foregroundStyle(HydraColors.secondary)
            }
            .frame(minHeight: 20)
            // A 44 pt tall target without pushing the lines around it apart.
            .padding(.vertical, 12)
            .contentShape(.rect)
            .padding(.vertical, -12)
        }
        .buttonStyle(.plain)
        .offset(y: -4)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(String(localized: "Copy friend code \(code)", bundle: #bundle))
        .accessibilityAddTraits(.isButton)
    }
}

// MARK: - Stats

/// The desktop's stats box on a card, two to a row: playtime and its rank, achievements, Hydra
/// points and their rank, and karma. Achievements and points only show for Cloud subscribers;
/// your own profile says so when they're missing.
struct ProfileStatsCard: View {
    let stats: ProfileStats
    let showCloudHint: Bool
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let cells = statCells
        // Two to a row like Android; one at accessibility sizes, where half a card can't hold a label.
        let perRow = dynamicTypeSize.isAccessibilitySize ? 1 : 2
        HydraCard {
            VStack(spacing: 0) {
                ForEach(Array(cells.chunked(perRow).enumerated()), id: \.offset) { index, row in
                    if index > 0 { HydraDivider() }
                    HStack(spacing: 0) {
                        ForEach(Array(row.enumerated()), id: \.offset) { position, cell in
                            if position > 0 { HydraVerticalDivider() }
                            StatCellView(cell: cell)
                        }
                        if row.count < perRow && cells.count > 1 {
                            Color.clear.frame(maxWidth: .infinity)
                        }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                }
                if showCloudHint {
                    HydraDivider()
                    HStack(spacing: 8) {
                        HydraIconImage(.hydraLogo, size: 15)
                        Text("Hydra Cloud subscribers show their achievements and earned points here.", bundle: #bundle)
                            .font(HydraFont.bodySmall)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .foregroundStyle(HydraColors.cloudText)
                    .padding(12)
                    .background(HydraColors.cloudTint)
                }
            }
        }
    }

    private var statCells: [StatCell] {
        var cells = [StatCell(icon: .clock, label: String(localized: "Playtime", bundle: #bundle), value: String(localized: "\(stats.playtimeHours)h", bundle: #bundle), topPercent: stats.playtimeTopPercent)]
        if let achievements = stats.achievementsUnlocked {
            cells.append(StatCell(icon: .trophy, label: String(localized: "Achievements", bundle: #bundle), value: groupedNumber(achievements), topPercent: nil))
        }
        if let points = stats.points {
            let value = points >= 100_000 ? formatCompact(points) : groupedNumber(points)
            cells.append(StatCell(icon: .hydraLogo, label: String(localized: "Earned points", bundle: #bundle), value: value, topPercent: stats.pointsTopPercent))
        }
        if let karma = stats.karma {
            cells.append(StatCell(icon: .star, label: String(localized: "Karma", bundle: #bundle), value: groupedNumber(karma), topPercent: nil))
        }
        return cells
    }
}

private struct StatCell {
    let icon: HydraIcon
    let label: String
    let value: String
    let topPercent: Double?
}

private struct StatCellView: View {
    let cell: StatCell
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                HydraIconImage(cell.icon, size: 14).font(.caption)
                Text(cell.label)
                    .font(HydraFont.labelMedium.weight(.regular))
                    // One line like Android; at accessibility sizes a half-width cell needs two.
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? 2 : 1)
            }
            .foregroundStyle(HydraColors.secondary)
            HStack(alignment: .lastTextBaseline, spacing: 8) {
                Text(cell.value)
                    .font(HydraFont.titleMedium)
                    .foregroundStyle(HydraColors.muted)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if let top = cell.topPercent {
                    Text("Top \(formatPercentile(top))", bundle: #bundle)
                        .font(HydraFont.labelMedium)
                        .foregroundStyle(HydraColors.secondary)
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

/// "3%", or "0.5%" under one percent.
func formatPercentile(_ value: Double, locale: Locale = DeviceLocale.current) -> String {
    if value >= 1 || value == 0 { return "\(Int(value))%" }
    return String(format: "%.1f%%", locale: locale, value)
}

/// 12345 → "12,345", in the person's locale (Android's `%,d`).
func groupedNumber<Value: BinaryInteger>(_ value: Value) -> String {
    Int64(value).formatted(.number.grouping(.automatic).locale(DeviceLocale.current))
}

extension Array {
    /// Runs of `size` elements: Kotlin's `chunked`.
    func chunked(_ size: Int) -> [[Element]] {
        stride(from: 0, to: count, by: size).map { Array(self[$0..<Swift.min($0 + size, count)]) }
    }
}

// MARK: - Strips

/// A row of recently played games under the stats.
struct RecentGamesStrip: View {
    let games: [RecentGame]
    let onGameClick: @MainActor (String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionHeader(String(localized: "Recent activity", bundle: #bundle))
            ScrollView(.horizontal) {
                LazyHStack(alignment: .top, spacing: 12) {
                    ForEach(games, id: \.game.id) { recent in
                        RecentGameTile(recent: recent) { onGameClick(recent.game.id) }
                    }
                }
                .padding(.horizontal, 16)
            }
            .scrollIndicators(.hidden)
        }
        .padding(.top, 24)
    }
}

private struct RecentGameTile: View {
    let recent: RecentGame
    let onClick: @MainActor () -> Void

    var body: some View {
        Button(action: onClick) {
            VStack(alignment: .leading, spacing: 8) {
                GameCover(url: recent.game.coverUrl, cornerRadius: HydraRadius.extraSmall, classic: recent.hasClassicCover)
                    .overlay(alignment: .topLeading) {
                        Group {
                            if recent.isPlayingNow {
                                PlayingBadge()
                            } else {
                                PlaytimeBadge(minutes: recent.playtimeMinutes, short: true)
                            }
                        }
                        .padding(6)
                    }
                Text(recent.game.title)
                    .font(HydraFont.labelMedium)
                    .foregroundStyle(HydraColors.muted)
                    .lineLimit(1)
            }
            .frame(width: 96)
            .padding(.vertical, 4)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
    }
}

/// A row of friends under the stats; "View all" opens everyone (or the Friends tab, on your own).
struct FriendsStrip: View {
    let profile: UserProfile
    let onFriendClick: @MainActor (UserSummary) -> Void
    let onViewAll: @MainActor () -> Void
    let onAdd: @MainActor () -> Void

    var body: some View {
        let isSelf = profile.relation == .myself
        VStack(alignment: .leading, spacing: 0) {
            SectionHeader(String(localized: "Friends", bundle: #bundle), count: profile.stats.friends > 0 ? String(profile.stats.friends) : nil) {
                if !profile.friends.isEmpty {
                    Button(action: onViewAll) {
                        Label(String(localized: "View all", bundle: #bundle), systemImage: "chevron.right").labelStyle(.trailingIcon)
                    }
                    .hydraButton(.text)
                }
            }
            if profile.friends.isEmpty {
                HStack(spacing: 12) {
                    if isSelf { AddFriendTile(onClick: onAdd) }
                    Text("You haven't added any friends yet", bundle: #bundle)
                        .font(HydraFont.bodySmall)
                        .foregroundStyle(HydraColors.secondary)
                }
                .padding(.horizontal, 16)
            } else {
                ScrollView(.horizontal) {
                    LazyHStack(alignment: .top, spacing: 12) {
                        if isSelf { AddFriendTile(onClick: onAdd) }
                        ForEach(profile.friends, id: \.user.id) { friend in
                            FriendTile(friend: friend) { onFriendClick(friend.user) }
                        }
                    }
                    .padding(.horizontal, 16)
                }
                .scrollIndicators(.hidden)
            }
        }
        .padding(.top, 24)
    }
}

/// Sits first in your own friends row, shaped like a friend, so the header only carries "View all".
private struct AddFriendTile: View {
    let onClick: @MainActor () -> Void

    var body: some View {
        Button(action: onClick) {
            VStack(spacing: 6) {
                RoundedRectangle(cornerRadius: HydraRadius.extraSmall, style: .continuous)
                    .strokeBorder(HydraColors.borderStrong, style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
                    .frame(width: 56, height: 56)
                    .overlay { HydraIconImage(.userPlus, size: 20).foregroundStyle(HydraColors.body) }
                Text("Add", bundle: #bundle)
                    .font(HydraFont.labelMedium.weight(.regular))
                    .foregroundStyle(HydraColors.body)
                    .lineLimit(1)
            }
            .frame(width: 64)
            .padding(.vertical, 4)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(String(localized: "Add friend", bundle: #bundle))
    }
}

private struct FriendTile: View {
    let friend: Friend
    let onClick: @MainActor () -> Void

    var body: some View {
        Button(action: onClick) {
            VStack(spacing: 6) {
                UserAvatar(user: friend.user, size: 56)
                Text(friend.user.displayName)
                    .font(HydraFont.labelMedium.weight(.regular))
                    .foregroundStyle(HydraColors.body)
                    .lineLimit(1)
                    .multilineTextAlignment(.center)
            }
            .frame(width: 64)
            .padding(.vertical, 4)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
    }
}

/// A private profile: only friends see more.
struct LockedProfile: View {
    var body: some View {
        VStack(spacing: 0) {
            HydraDivider(color: HydraColors.border)
            EmptyState(icon: .lock, title: String(localized: "This profile is private", bundle: #bundle), message: String(localized: "Only friends can see this profile's library and activity.", bundle: #bundle))
        }
        .padding(.top, 16)
    }
}

/// The user as the previous screen showed them, laid out like the loaded page, so their avatar
/// lands where it will stay; the rest loads under it.
struct ProfileLoadingView: View {
    let user: UserSummary
    let barHeight: CGFloat

    var body: some View {
        let placeholder = UserProfile(
            user: user, backgroundUrl: nil, friendCode: nil, presence: .unknown, currentGame: nil,
            stats: ProfileStats(games: 0, playtimeHours: 0, friends: 0), relation: .unknown,
            recentGames: [], reviews: [], souvenirs: []
        )
        VStack(spacing: 0) {
            ProfileHero(profile: placeholder, bar: HeroBarState(), barHeight: barHeight, menu: nil, actions: nil) {}
            ProfileIdentity(profile: placeholder) {}
            ProgressView()
                .tint(HydraColors.muted)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(maxHeight: .infinity, alignment: .top)
    }
}

/// Library, Reviews and Gallery, with their counts.
struct ProfileTabs: View {
    let selected: ProfileTab
    let reviewCount: Int
    let galleryCount: Int
    let onSelect: @MainActor (ProfileTab) -> Void

    var body: some View {
        HydraTabRow(
            tabs: [
                HydraTab(String(localized: "Library", bundle: #bundle)),
                HydraTab(String(localized: "Reviews", bundle: #bundle), count: reviewCount > 0 ? reviewCount : nil),
                HydraTab(String(localized: "Gallery", bundle: #bundle), count: galleryCount > 0 ? galleryCount : nil),
            ],
            selectedIndex: selected.rawValue,
            fitContent: true,
            onSelect: { index in if let tab = ProfileTab(rawValue: index) { onSelect(tab) } }
        )
        .accessibilityIdentifier("profile.tabs")
        .frame(maxWidth: .infinity)
        .background(HydraColors.background)
    }
}

#Preview("Header") {
    ScrollView {
        VStack(spacing: 0) {
            ProfileHero(profile: FakeData.profile(for: FakeData.ana), bar: HeroBarState(), barHeight: 0, menu: nil, actions: nil) {}
            ProfileIdentity(profile: FakeData.profile(for: FakeData.ana)) {}
            ProfileStatsCard(
                stats: ProfileStats(games: 12, playtimeHours: 1_234, friends: 3, playtimeTopPercent: 3, achievementsUnlocked: 412, points: 123_456, pointsTopPercent: 0.5, karma: 42),
                showCloudHint: false
            )
            .padding(16)
            ProfileStatsCard(stats: ProfileStats(games: 12, playtimeHours: 150, friends: 3), showCloudHint: true)
                .padding(16)
        }
    }
    .background(HydraColors.background)
    .preferredColorScheme(.dark)
}
