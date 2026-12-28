import SwiftUI
import HydraData
import HydraDesign
import HydraModel
import HydraUI

/// The Friends tab's root. Port of Android's `FriendsScreen` (feature/friends). Keep this
/// initializer's signature: `ios/App` calls it.
///
/// Debug `-HydraOpen friends.<state>` (see `FriendsDebug`): `requests`, `accept` (accepts the first
/// request: a toast, or the offline one with `-HydraOffline YES`), `addFriend`,
/// `addFriend.keyboard`, `lookup` (a friend's code), `lookup.pending`, `lookup.missing`,
/// `lookup.new` (Send request), `lookup.sent`, `actions`, `undo`, `block`, `banners`
/// (cloud banners on friend rows), `olderLoading`, `olderFailed`, `firstPageFailed` (the end of Recent).
public struct FriendsScreen: View {
    @State private var model: FriendsViewModel
    @State private var recent: FriendsRecentModel

    public init(dependencies: HydraDependencies) {
        var friends = dependencies.friends
        #if DEBUG
        friends = FriendsDebug.friends(replacing: friends)
        #endif
        _model = State(initialValue: FriendsViewModel(
            friends: friends,
            profile: dependencies.profile,
            networkMonitor: dependencies.networkMonitor,
            chat: dependencies.chat
        ))
        _recent = State(initialValue: FriendsRecentModel(
            chat: dependencies.chat,
            friends: friends,
            officialChat: dependencies.officialChat
        ))
    }

    public var body: some View {
        FriendsContent(model: model, recent: recent)
            .task { await model.start() }
            .task { await recent.start() }
    }
}

#Preview("Friends") {
    NavigationStack { FriendsScreen(dependencies: .fake()) }
        .preferredColorScheme(.dark)
}

#Preview("Signed out") {
    NavigationStack { FriendsScreen(dependencies: .fake(signedIn: false)) }
        .environment(\.account, .signedOut)
        .preferredColorScheme(.dark)
}
