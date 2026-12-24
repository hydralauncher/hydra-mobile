import SwiftUI
import HydraDesign
import HydraModel
import HydraUI

/// The user's name on a friend or request row.
struct FriendName: View {
    let name: String
    var muted = false
    var onBanner = false

    var body: some View {
        Text(name)
            .font(HydraFont.bodyLarge.weight(muted ? .medium : .semibold))
            .foregroundStyle(color)
            .lineLimit(1)
            .bannerTextShadow(onBanner)
    }

    private var color: Color {
        switch (onBanner, muted) {
        case (true, true): HydraColors.body
        case (true, false): .white
        case (false, true): HydraColors.body
        case (false, false): HydraColors.muted
        }
    }
}

/// What a friend is playing; nothing when they aren't in a game.
struct FriendStatus: View {
    let friend: Friend
    var onBanner = false

    var body: some View {
        if friend.presence == .inGame, let currentGame = friend.currentGame {
            FriendGameLine(currentGame: currentGame, onBanner: onBanner)
        }
    }
}

struct FriendGameLine: View {
    let currentGame: CurrentGame
    var onBanner = false

    var body: some View {
        HStack(spacing: 6) {
            RemoteImage(currentGame.iconUrl ?? currentGame.game.coverUrl, alignment: .top)
                .frame(width: 16, height: 16)
                .clipShape(.rect(cornerRadius: 3))
                .accessibilityHidden(true)
            Text(currentGame.game.title)
                .font(HydraFont.bodySmall.weight(.medium))
                .foregroundStyle(HydraColors.body)
                .lineLimit(1)
                .bannerTextShadow(onBanner)
        }
    }
}

extension View {
    /// The shadow that keeps text readable over a banner.
    func bannerTextShadow(_ onBanner: Bool) -> some View {
        shadow(color: onBanner ? .black.opacity(0.5) : .clear, radius: onBanner ? 1 : 0, y: onBanner ? 1 : 0)
    }
}

struct SectionCount: View {
    let count: Int

    var body: some View {
        CountBadge(count, fill: HydraColors.indicator, ink: HydraColors.body)
    }
}

/// A friend: avatar, name and game, with Message and More. Every row is an inset card so banner and
/// plain rows line up; plain cards stay transparent.
struct FriendRow: View {
    let friend: Friend
    let onClick: () -> Void
    let onMoreClick: () -> Void
    let onMessageClick: () -> Void
    /// Android's 72 dp, grown with Dynamic Type so the name and game line never clip.
    @ScaledMetric(relativeTo: .body) private var height: CGFloat = 72

    var body: some View {
        let offline = friend.presence == .offline
        let onBanner = friend.bannerUrl != nil
        HStack(spacing: 0) {
            Button(action: onClick) {
                HStack(spacing: 16) {
                    UserAvatar(user: friend.user, size: 40, presence: friend.presence)
                    VStack(alignment: .leading, spacing: 2) {
                        FriendName(name: friend.user.displayName, muted: offline, onBanner: onBanner)
                        FriendStatus(friend: friend, onBanner: onBanner)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.leading, 8)
                .frame(maxHeight: .infinity)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
            Button(action: onMessageClick) {
                Label(String(localized: "friends_message_cd", defaultValue: "Message \(friend.user.displayName)", bundle: #bundle), hydraIcon: .message)
            }
            .labelStyle(.iconOnly)
            .hydraIconButton(.plain, tint: actionTint(offline: offline, onBanner: onBanner))
            Button(action: onMoreClick) {
                Label(String(localized: "More options for \(friend.user.displayName)", bundle: #bundle), hydraIcon: .moreVertical)
            }
            .labelStyle(.iconOnly)
            .hydraIconButton(.plain, tint: actionTint(offline: offline, onBanner: onBanner))
        }
        .frame(height: height)
        .background {
            if let banner = friend.bannerUrl { FriendBanner(url: banner) }
        }
        .clipShape(.rect(cornerRadius: HydraRadius.medium))
        .padding(.horizontal, 8)
        .padding(.vertical, 2)
    }

    private func actionTint(offline: Bool, onBanner: Bool) -> Color {
        if onBanner { return .white.opacity(offline ? 0.72 : 0.88) }
        return offline ? HydraColors.placeholder : HydraColors.secondary
    }
}

/// Hydra Cloud profile banner behind a friend row, as on desktop. The scrim is darkest behind the text.
private struct FriendBanner: View {
    let url: String

    var body: some View {
        // A still frame, as Android's friend row forces (`FriendsScreen.kt:893`): banners play
        // everywhere else.
        RemoteImage(url, still: true, fadeIn: false)
            .overlay {
                LinearGradient(
                    stops: [
                        .init(color: HydraColors.surfaceLowest.opacity(0.78), location: 0),
                        .init(color: HydraColors.surfaceLowest.opacity(0.45), location: 0.55),
                        .init(color: HydraColors.surfaceLowest.opacity(0.4), location: 1),
                    ],
                    startPoint: .leading,
                    endPoint: .trailing
                )
            }
            .accessibilityHidden(true)
    }
}

struct ReceivedRequestRow: View {
    let request: FriendRequest
    let onProfileClick: () -> Void
    let onAccept: () -> Void
    let onRefuse: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Button(action: onProfileClick) {
                HStack(spacing: 16) {
                    UserAvatar(user: request.user, size: 40)
                    VStack(alignment: .leading, spacing: 0) {
                        FriendName(name: request.user.displayName)
                        Text("Wants to be your friend · \(formatRelativeTime(request.createdAt, inSentence: true))", bundle: #bundle)
                            .font(HydraFont.bodySmall)
                            .foregroundStyle(HydraColors.secondary)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
            Button(action: onRefuse) {
                Label(String(localized: "Refuse request from \(request.user.displayName)", bundle: #bundle), hydraIcon: .close)
            }
            .labelStyle(.iconOnly)
            .hydraIconButton(.glass, size: .regular)
            Button(String(localized: "Accept", bundle: #bundle), action: onAccept)
                .hydraButton(.primary, size: .regular)
        }
        .padding(.horizontal, 16)
        .frame(minHeight: 72)
    }
}

struct SentRequestRow: View {
    let request: FriendRequest
    let onProfileClick: () -> Void
    let onCancel: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Button(action: onProfileClick) {
                HStack(spacing: 16) {
                    UserAvatar(user: request.user, size: 40)
                    VStack(alignment: .leading, spacing: 0) {
                        FriendName(name: request.user.displayName)
                        Text("Request sent", bundle: #bundle)
                            .font(HydraFont.bodySmall)
                            .foregroundStyle(HydraColors.secondary)
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
            Button(String(localized: "Cancel", bundle: #bundle), action: onCancel)
                .hydraButton(.text)
        }
        .padding(.leading, 16)
        .padding(.trailing, 8)
        .frame(minHeight: 72)
    }
}
