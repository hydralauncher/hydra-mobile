import SwiftUI
import HydraDesign
import HydraModel
import HydraUI

enum ConfirmationType: Equatable, Sendable { case undoFriendship, block }

/// What the person is asked to confirm, and for whom.
struct FriendConfirmation: Equatable, Sendable {
    var type: ConfirmationType
    var user: UserSummary

    var title: String {
        switch type {
        case .undoFriendship: String(localized: "Undo friendship?", bundle: #bundle)
        case .block: String(localized: "Block \(user.displayName)?", bundle: #bundle)
        }
    }

    var message: String {
        switch type {
        case .undoFriendship:
            String(localized: "This will undo your friendship with \(user.displayName). You can send a new request later.", bundle: #bundle)
        case .block:
            String(localized: "This will block \(user.displayName). They won't be able to see your profile or send you friend requests.", bundle: #bundle)
        }
    }

    var confirmLabel: String {
        switch type {
        case .undoFriendship: String(localized: "Undo friendship", bundle: #bundle)
        case .block: String(localized: "Block", bundle: #bundle)
        }
    }

    /// The dialog as it should show now: only while that person is still in `friends`, and named
    /// as the list has them (Android looks the user up again on every frame).
    func live(in friends: [Friend]) -> FriendConfirmation? {
        friends.first { $0.user.id == user.id }.map { FriendConfirmation(type: type, user: $0.user) }
    }
}

/// The actions available for a friend (⋮ on a row). The presenter dismisses the sheet before it
/// runs whichever action it hands over, so a push or an alert doesn't compete with the dismissal.
struct FriendActionsSheet: View {
    let friend: Friend
    let onViewProfile: () -> Void
    let onSendMessage: () -> Void
    let onOpenGame: (_ gameId: String) -> Void
    let onUndoFriendship: () -> Void
    let onBlock: () -> Void
    var showSendMessage = true

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 16) {
                UserAvatar(user: friend.user, size: 48, presence: friend.presence, ringColor: HydraColors.surfaceLow, orbSize: 14)
                VStack(alignment: .leading, spacing: 4) {
                    Text(friend.user.displayName)
                        .font(HydraFont.titleMedium)
                        .foregroundStyle(HydraColors.muted)
                        .lineLimit(1)
                    FriendStatus(friend: friend)
                }
                Spacer(minLength: 0)
            }
            .accessibilityElement(children: .combine)
            .padding(.horizontal, 24)
            .padding(.bottom, 16)
            HydraDivider().padding(.horizontal, 16)
            VStack(spacing: 0) {
                if showSendMessage {
                    SheetActionItem(String(localized: "Send message", bundle: #bundle), systemImage: symbol(.message), action: onSendMessage)
                }
                SheetActionItem(String(localized: "View profile", bundle: #bundle), systemImage: symbol(.user), action: onViewProfile)
                if friend.presence == .inGame, let currentGame = friend.currentGame {
                    SheetActionItem(String(localized: "Open \(currentGame.game.title)", bundle: #bundle), systemImage: symbol(.externalLink)) {
                        onOpenGame(currentGame.game.id)
                    }
                }
                HydraDivider().padding(.horizontal, 16).padding(.vertical, 8)
                SheetActionItem(String(localized: "Undo friendship", bundle: #bundle), systemImage: symbol(.userMinus), destructive: true, action: onUndoFriendship)
                SheetActionItem(String(localized: "Block user", bundle: #bundle), systemImage: symbol(.ban), destructive: true, action: onBlock)
            }
            .padding(.top, 8)
        }
        .padding(.bottom, 16)
        .fittedSheet()
    }

    private func symbol(_ icon: HydraIcon) -> String { icon.systemName ?? "circle" }
}

struct FriendActionsMenuItems: View {
    let friend: Friend
    let onViewProfile: () -> Void
    let onOpenGame: (_ gameId: String) -> Void
    let onConfirm: (FriendConfirmation) -> Void

    var body: some View {
        Button(action: onViewProfile) {
            Label(String(localized: "View profile", bundle: #bundle), hydraIcon: .user)
        }
        if friend.presence == .inGame, let currentGame = friend.currentGame {
            Button { onOpenGame(currentGame.game.id) } label: {
                Label(String(localized: "Open \(currentGame.game.title)", bundle: #bundle), hydraIcon: .externalLink)
            }
        }
        Section {
            Button(role: .destructive) { onConfirm(FriendConfirmation(type: .undoFriendship, user: friend.user)) } label: {
                Label(String(localized: "Undo friendship", bundle: #bundle), hydraIcon: .userMinus)
            }
            Button(role: .destructive) { onConfirm(FriendConfirmation(type: .block, user: friend.user)) } label: {
                Label(String(localized: "Block user", bundle: #bundle), hydraIcon: .ban)
            }
        }
    }
}
