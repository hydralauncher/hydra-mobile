package gg.hydralauncher.mobile.feature.friends

import android.content.ClipData
import android.content.Intent
import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyListState
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Shadow
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.platform.ClipEntry
import androidx.compose.ui.platform.LocalClipboard
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.platform.LocalSoftwareKeyboardController
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.hilt.lifecycle.viewmodel.compose.hiltViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import coil3.compose.AsyncImage
import coil3.decode.BitmapFactoryDecoder
import coil3.request.ImageRequest
import gg.hydralauncher.mobile.core.data.repository.OfficialChatRepository
import gg.hydralauncher.mobile.core.designsystem.component.CountBadge
import gg.hydralauncher.mobile.core.designsystem.component.CountBadgeMax
import gg.hydralauncher.mobile.core.designsystem.component.EmptyState
import gg.hydralauncher.mobile.core.designsystem.component.ExpandableSectionHeader
import gg.hydralauncher.mobile.core.designsystem.component.HydraBottomSheet
import gg.hydralauncher.mobile.core.designsystem.component.HydraButton
import gg.hydralauncher.mobile.core.designsystem.component.HydraIconButton
import gg.hydralauncher.mobile.core.designsystem.component.HydraIconButtonStyle
import gg.hydralauncher.mobile.core.designsystem.component.HydraPullToRefreshBox
import gg.hydralauncher.mobile.core.designsystem.component.HydraSearchField
import gg.hydralauncher.mobile.core.designsystem.component.HydraTextButton
import gg.hydralauncher.mobile.core.designsystem.component.HydraTopAppBar
import gg.hydralauncher.mobile.core.designsystem.component.HydraTopBarButton
import gg.hydralauncher.mobile.core.designsystem.component.NetworkImage
import gg.hydralauncher.mobile.core.designsystem.component.StatusDot
import gg.hydralauncher.mobile.core.designsystem.component.rememberHydraHaptics
import gg.hydralauncher.mobile.core.designsystem.icon.HydraIcons
import gg.hydralauncher.mobile.core.designsystem.theme.HydraColors
import gg.hydralauncher.mobile.core.model.ConversationPaging
import gg.hydralauncher.mobile.core.model.CurrentGame
import gg.hydralauncher.mobile.core.model.Friend
import gg.hydralauncher.mobile.core.model.FriendRequest
import gg.hydralauncher.mobile.core.model.Presence
import gg.hydralauncher.mobile.core.model.UserSummary
import gg.hydralauncher.mobile.core.ui.LocalAccountAccess
import gg.hydralauncher.mobile.core.ui.LocalSnackbarHostState
import gg.hydralauncher.mobile.core.ui.MyAvatarButton
import gg.hydralauncher.mobile.core.ui.ScrollToTopOnTabReselect
import gg.hydralauncher.mobile.core.ui.SignInPrompt
import gg.hydralauncher.mobile.core.ui.UserAvatar
import gg.hydralauncher.mobile.core.ui.formatRelativeTime
import gg.hydralauncher.mobile.core.ui.rememberLaunchGuard
import gg.hydralauncher.mobile.feature.friends.chat.ConversationItem
import gg.hydralauncher.mobile.feature.friends.chat.ConversationRow
import gg.hydralauncher.mobile.feature.friends.chat.MessagesViewModel
import gg.hydralauncher.mobile.feature.friends.chat.OfficialConversation
import gg.hydralauncher.mobile.feature.friends.chat.OfficialConversationRow
import gg.hydralauncher.mobile.feature.friends.chat.OlderFailed
import gg.hydralauncher.mobile.feature.friends.chat.OlderLoading
import gg.hydralauncher.mobile.feature.friends.chat.listTime
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.drop
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.launch

@Composable
internal fun FriendsScreen(
    onProfileClick: (UserSummary) -> Unit,
    onMyProfileClick: (me: UserSummary) -> Unit,
    onGameClick: (gameId: String) -> Unit,
    onMessageClick: (UserSummary) -> Unit,
    onOfficialChatClick: () -> Unit,
    openRequests: Boolean = false,
    onRequestsOpened: () -> Unit = {},
    viewModel: FriendsViewModel = hiltViewModel(),
    messagesViewModel: MessagesViewModel = hiltViewModel(),
) {
    val uiState by viewModel.uiState.collectAsStateWithLifecycle()
    val conversations by messagesViewModel.conversations.collectAsStateWithLifecycle()
    val officialConversation by messagesViewModel.official.collectAsStateWithLifecycle()
    val conversationPaging by messagesViewModel.paging.collectAsStateWithLifecycle()
    val addFriendState by viewModel.addFriendState.collectAsStateWithLifecycle()
    val refreshing by viewModel.refreshing.collectAsStateWithLifecycle()
    val snackbar = LocalSnackbarHostState.current
    val scope = rememberCoroutineScope()
    val context = LocalContext.current
    val shareLaunches = rememberLaunchGuard()
    val clipboard = LocalClipboard.current

    val acceptedMessage = stringResource(R.string.friends_request_accepted)
    val refusedMessage = stringResource(R.string.friends_request_refused)
    val cancelledMessage = stringResource(R.string.friends_request_cancelled)
    val removedMessage = stringResource(R.string.friends_friendship_removed)
    val blockedMessage = stringResource(R.string.friends_user_blocked)
    val offlineMessage = stringResource(R.string.friends_action_offline)
    val copiedMessage = stringResource(R.string.add_friend_code_copied)
    val shareTemplate = stringResource(R.string.add_friend_share_text)
    fun notify(message: String) {
        scope.launch { snackbar.showSnackbar(message) }
    }
    val failedMessage = stringResource(R.string.friends_action_failed)
    val haptics = rememberHydraHaptics()
    LaunchedEffect(viewModel) {
        viewModel.events.collect { event ->
            when (event) {
                FriendsEvent.Accepted -> haptics.celebrate()
                FriendsEvent.Failed, FriendsEvent.Offline -> haptics.error()
                else -> Unit
            }
            notify(
                when (event) {
                    FriendsEvent.Accepted -> acceptedMessage
                    FriendsEvent.Refused -> refusedMessage
                    FriendsEvent.Cancelled -> cancelledMessage
                    FriendsEvent.Removed -> removedMessage
                    FriendsEvent.Blocked -> blockedMessage
                    FriendsEvent.Failed -> failedMessage
                    FriendsEvent.Offline -> offlineMessage
                },
            )
        }
    }
    // A full code that matches nobody answers no, like a wrong answer; a sent request answers yes.
    // Only changes count, so coming back to a sheet that already shows a result stays quiet.
    LaunchedEffect(viewModel) {
        viewModel.addFriendState.map { it.lookup is FriendLookup.NotFound }.distinctUntilChanged().drop(1)
            .collect { notFound -> if (notFound) haptics.error() }
    }
    LaunchedEffect(viewModel) {
        viewModel.addFriendState.map { it.requestSent }.distinctUntilChanged().drop(1)
            .collect { sent -> if (sent) haptics.success() }
    }

    FriendsContent(
        uiState = uiState,
        query = viewModel.query,
        addFriendState = addFriendState,
        isRefreshing = refreshing,
        onRefresh = viewModel::pullToRefresh,
        onQueryChange = viewModel::onQueryChange,
        onMyProfileClick = onMyProfileClick,
        onProfileClick = onProfileClick,
        onGameClick = onGameClick,
        conversations = conversations,
        officialConversation = officialConversation,
        conversationPaging = conversationPaging,
        onMessageClick = onMessageClick,
        onOfficialChatClick = onOfficialChatClick,
        onMoreConversations = messagesViewModel::loadMore,
        openRequests = openRequests,
        onRequestsOpened = onRequestsOpened,
        onAccept = viewModel::acceptRequest,
        onRefuse = viewModel::refuseRequest,
        onCancelRequest = viewModel::cancelRequest,
        onUndoFriendship = viewModel::undoFriendship,
        onBlock = viewModel::blockUser,
        onFriendCodeChange = viewModel::onFriendCodeChange,
        onLookUpFriendCode = viewModel::lookUpFriendCode,
        onSendFriendRequest = viewModel::sendFriendRequest,
        onAddFriendDismissed = viewModel::resetAddFriend,
        onPasteFriendCode = {
            scope.launch {
                val text = clipboard.getClipEntry()?.clipData?.takeIf { it.itemCount > 0 }
                    ?.getItemAt(0)?.coerceToText(context)?.toString()
                if (!text.isNullOrBlank()) viewModel.onFriendCodeChange(text)
            }
        },
        onCopyFriendCode = { code ->
            haptics.success()
            scope.launch {
                clipboard.setClipEntry(ClipEntry(ClipData.newPlainText("Hydra friend code", code)))
                snackbar.showSnackbar(copiedMessage)
            }
        },
        onShareFriendCode = { code ->
            shareLaunches.launch {
                val send = Intent(Intent.ACTION_SEND).apply {
                    type = "text/plain"
                    putExtra(Intent.EXTRA_TEXT, shareTemplate.format(code))
                }
                context.startActivity(Intent.createChooser(send, null))
            }
        },
    )
}

@Composable
internal fun FriendsContent(
    uiState: FriendsUiState,
    query: String,
    addFriendState: AddFriendUiState,
    isRefreshing: Boolean,
    onRefresh: () -> Unit,
    onQueryChange: (String) -> Unit,
    onMyProfileClick: (me: UserSummary) -> Unit,
    onProfileClick: (UserSummary) -> Unit,
    onGameClick: (gameId: String) -> Unit,
    conversations: List<ConversationItem>?,
    conversationPaging: ConversationPaging,
    onMessageClick: (UserSummary) -> Unit,
    officialConversation: OfficialConversation? = null,
    onOfficialChatClick: () -> Unit = {},
    onMoreConversations: () -> Unit,
    openRequests: Boolean = false,
    onRequestsOpened: () -> Unit = {},
    onAccept: (requestId: String) -> Unit,
    onRefuse: (requestId: String) -> Unit,
    onCancelRequest: (requestId: String) -> Unit,
    onUndoFriendship: (userId: String) -> Unit,
    onBlock: (userId: String) -> Unit,
    onFriendCodeChange: (String) -> Unit,
    onLookUpFriendCode: () -> Unit,
    onSendFriendRequest: () -> Unit,
    onAddFriendDismissed: () -> Unit,
    onPasteFriendCode: () -> Unit,
    onCopyFriendCode: (String) -> Unit,
    onShareFriendCode: (String) -> Unit,
    modifier: Modifier = Modifier,
) {
    val listState = rememberLazyListState()
    ScrollToTopOnTabReselect(listState)
    var showAddFriend by rememberSaveable { mutableStateOf(false) }
    var showRequests by rememberSaveable { mutableStateOf(false) }
    LaunchedEffect(openRequests) {
        if (openRequests) {
            showRequests = true
            onRequestsOpened()
        }
    }
    var selectedFriendId by rememberSaveable { mutableStateOf<String?>(null) }
    var selectedFromRecent by rememberSaveable { mutableStateOf(false) }
    var confirmationType by rememberSaveable { mutableStateOf<ConfirmationType?>(null) }
    var confirmationUserId by rememberSaveable { mutableStateOf<String?>(null) }
    var pickingFriend by rememberSaveable { mutableStateOf(false) }

    val signedIn = LocalAccountAccess.current.signedIn
    val success = (uiState as? FriendsUiState.Success)?.takeIf { signedIn }
    val allFriends = success?.let { it.online + it.offline }.orEmpty()

    // Search opens from the top bar; restored open after rotation while it holds a query.
    var searchOpen by rememberSaveable { mutableStateOf(query.isNotEmpty()) }
    // Set when the user opens search, so the field takes focus (and the keyboard) once shown.
    var focusSearch by remember { mutableStateOf(false) }
    val focusManager = LocalFocusManager.current
    val keyboardController = LocalSoftwareKeyboardController.current
    val openSearch = {
        searchOpen = true
        focusSearch = true
    }
    val closeSearch = {
        focusManager.clearFocus()
        keyboardController?.hide()
        searchOpen = false
        focusSearch = false
        onQueryChange("")
    }
    BackHandler(enabled = searchOpen && success != null, onBack = closeSearch)

    Scaffold(
        modifier = modifier,
        containerColor = HydraColors.Background,
        contentWindowInsets = WindowInsets(0.dp),
        topBar = {
            HydraTopAppBar(
                title = stringResource(R.string.friends_title),
                actions = {
                    if (success != null) {
                        HydraTopBarButton(
                            icon = HydraIcons.Search,
                            contentDescription = stringResource(
                                if (searchOpen) R.string.friends_close_search else R.string.friends_search_placeholder,
                            ),
                            onClick = { if (searchOpen) closeSearch() else openSearch() },
                            tint = HydraColors.Body,
                        )
                        HydraTopBarButton(
                            icon = HydraIcons.Pencil,
                            contentDescription = stringResource(R.string.messages_new_conversation),
                            onClick = { pickingFriend = true },
                            enabled = allFriends.isNotEmpty(),
                            tint = HydraColors.Body,
                        )
                        MyAvatarButton(
                            user = success.me,
                            contentDescription = stringResource(R.string.friends_your_profile_cd),
                            onClick = { onMyProfileClick(success.me) },
                        )
                    }
                },
            )
        },
    ) { padding ->
        when {
            // Friends, requests and friend codes all need a Hydra account.
            !signedIn -> Box(Modifier.fillMaxSize().padding(padding), contentAlignment = Alignment.Center) {
                SignInPrompt(
                    icon = HydraIcons.Friends,
                    title = stringResource(R.string.friends_sign_in_title),
                    message = stringResource(R.string.friends_sign_in_message),
                )
            }
            uiState == FriendsUiState.Loading -> Box(Modifier.fillMaxSize().padding(padding), contentAlignment = Alignment.Center) {
                CircularProgressIndicator(color = HydraColors.Muted)
            }
            uiState is FriendsUiState.Success -> HydraPullToRefreshBox(
                isRefreshing = isRefreshing,
                onRefresh = onRefresh,
                modifier = Modifier.fillMaxSize(),
                indicatorModifier = Modifier.padding(top = padding.calculateTopPadding()),
            ) {
                FriendsList(
                    state = uiState,
                    query = query,
                    showSearch = searchOpen,
                    focusSearch = focusSearch,
                    onSearchFocused = { focusSearch = false },
                    listState = listState,
                    contentPadding = padding,
                    conversations = conversations.orEmpty(),
                    official = officialConversation,
                    paging = conversationPaging,
                    onQueryChange = onQueryChange,
                    onProfileClick = onProfileClick,
                    onMoreClick = {
                        selectedFriendId = it
                        selectedFromRecent = false
                    },
                    onConversationLongClick = {
                        selectedFriendId = it
                        selectedFromRecent = true
                    },
                    onMessageClick = onMessageClick,
                    onOfficialClick = onOfficialChatClick,
                    onLoadMoreConversations = onMoreConversations,
                    onRequestsClick = { showRequests = true },
                    onAddFriendClick = { showAddFriend = true },
                )
            }
        }
    }

    if (showRequests && success != null) {
        RequestsSheet(
            state = success,
            onDismiss = { showRequests = false },
            onProfileClick = { user ->
                showRequests = false
                onProfileClick(user)
            },
            onAccept = onAccept,
            onRefuse = onRefuse,
            onCancel = onCancelRequest,
        )
    }

    if (pickingFriend) {
        FriendPickerSheet(
            friends = allFriends,
            onPick = { friend ->
                pickingFriend = false
                onMessageClick(friend.user)
            },
            onDismiss = { pickingFriend = false },
        )
    }

    val selectedFriend = allFriends.firstOrNull { it.user.id == selectedFriendId }
    if (selectedFriend != null) {
        FriendActionsSheet(
            friend = selectedFriend,
            onDismiss = { selectedFriendId = null },
            onViewProfile = { onProfileClick(selectedFriend.user) },
            onSendMessage = { onMessageClick(selectedFriend.user) },
            onOpenGame = { gameId -> onGameClick(gameId) },
            onUndoFriendship = {
                confirmationType = ConfirmationType.UndoFriendship
                confirmationUserId = selectedFriend.user.id
            },
            onBlock = {
                confirmationType = ConfirmationType.Block
                confirmationUserId = selectedFriend.user.id
            },
            showSendMessage = !selectedFromRecent,
        )
    }

    val type = confirmationType
    val confirmationUser = allFriends.firstOrNull { it.user.id == confirmationUserId }?.user
    if (type != null && confirmationUser != null) {
        ConfirmationDialog(
            type = type,
            user = confirmationUser,
            onDismiss = {
                confirmationType = null
                confirmationUserId = null
            },
            onConfirm = {
                confirmationType = null
                confirmationUserId = null
                when (type) {
                    ConfirmationType.UndoFriendship -> onUndoFriendship(confirmationUser.id)
                    ConfirmationType.Block -> onBlock(confirmationUser.id)
                }
            },
        )
    }

    if (showAddFriend && success != null) {
        AddFriendSheet(
            state = addFriendState,
            myFriendCode = success.myFriendCode,
            onDismiss = {
                showAddFriend = false
                onAddFriendDismissed()
            },
            onCodeChange = onFriendCodeChange,
            onLookUp = onLookUpFriendCode,
            onPaste = onPasteFriendCode,
            onSendRequest = onSendFriendRequest,
            onSeeProfile = { user ->
                showAddFriend = false
                onAddFriendDismissed()
                onProfileClick(user)
            },
            onCopyCode = { onCopyFriendCode(success.myFriendCode) },
            onShareCode = { onShareFriendCode(success.myFriendCode) },
        )
    }
}

@Composable
private fun FriendsList(
    state: FriendsUiState.Success,
    query: String,
    showSearch: Boolean,
    focusSearch: Boolean,
    onSearchFocused: () -> Unit,
    listState: LazyListState,
    contentPadding: PaddingValues,
    conversations: List<ConversationItem>,
    official: OfficialConversation?,
    paging: ConversationPaging,
    onQueryChange: (String) -> Unit,
    onProfileClick: (UserSummary) -> Unit,
    onMoreClick: (userId: String) -> Unit,
    onConversationLongClick: (userId: String) -> Unit,
    onMessageClick: (UserSummary) -> Unit,
    onOfficialClick: () -> Unit,
    onLoadMoreConversations: () -> Unit,
    onRequestsClick: () -> Unit,
    onAddFriendClick: () -> Unit,
) {
    var recentExpanded by rememberSaveable { mutableStateOf(true) }
    var onlineExpanded by rememberSaveable { mutableStateOf(true) }
    var offlineExpanded by rememberSaveable { mutableStateOf(true) }
    LaunchedEffect(showSearch) { if (showSearch && focusSearch) listState.scrollToItem(0) }

    val needle = query.trim()
    val recent = if (needle.isEmpty()) conversations else conversations.filter { it.conversation.friend.displayName.contains(needle, ignoreCase = true) }
    val officialName = stringResource(R.string.chat_official_name)
    val shownOfficial = official?.takeIf { needle.isEmpty() || officialName.contains(needle, ignoreCase = true) }
    val chatting = remember(conversations) { conversations.mapTo(HashSet()) { it.conversation.friend.id } }
    val online = state.online.filterNot { it.user.id in chatting }
    val offline = state.offline.filterNot { it.user.id in chatting }
    val hasRecent = recent.isNotEmpty() || shownOfficial != null

    val rowCount by rememberUpdatedState(conversations.size)
    val autoLoad by rememberUpdatedState(recentExpanded && paging.firstPageLoaded && !paging.olderFailed)
    LaunchedEffect(listState) {
        snapshotFlow {
            val atRecentEnd = listState.layoutInfo.visibleItemsInfo.any { it.key == RECENT_END_KEY }
            if (autoLoad && rowCount > 0 && atRecentEnd) rowCount else -1
        }.collect { count -> if (count >= 0) onLoadMoreConversations() }
    }

    LazyColumn(
        state = listState,
        contentPadding = contentPadding,
        modifier = Modifier.fillMaxSize(),
    ) {
        if (showSearch) {
            item(key = "search") {
                val focusRequester = remember { FocusRequester() }
                // Opened from the top bar: straight to the keyboard.
                LaunchedEffect(focusSearch) {
                    if (focusSearch) {
                        focusRequester.requestFocus()
                        onSearchFocused()
                    }
                }
                HydraSearchField(
                    value = query,
                    onValueChange = onQueryChange,
                    placeholder = stringResource(R.string.friends_search_placeholder),
                    modifier = Modifier
                        .padding(start = 16.dp, end = 16.dp, top = 16.dp, bottom = 8.dp)
                        .focusRequester(focusRequester),
                )
            }
        }

        if (!state.isFiltering) {
            item(key = "requests") {
                RequestsBar(pending = state.received.size, onRequestsClick = onRequestsClick, onAddFriendClick = onAddFriendClick)
            }
        }

        val stillLoading = paging.loadingOlder ||
            (!paging.firstPageLoaded && !paging.firstPageFailed) ||
            (needle.isNotEmpty() && paging.hasOlder && !paging.olderFailed)
        if (!hasRecent && online.isEmpty() && offline.isEmpty() && !stillLoading) {
            item(key = "empty") {
                if (state.isFiltering) {
                    EmptyState(
                        icon = HydraIcons.Search,
                        title = stringResource(R.string.friends_no_results),
                        message = stringResource(R.string.friends_no_results_text),
                    )
                } else if (!state.hasRequests) {
                    EmptyState(
                        icon = HydraIcons.Friends,
                        title = stringResource(R.string.friends_empty_title),
                        message = stringResource(R.string.friends_empty_text),
                        action = {
                            HydraButton(
                                text = stringResource(R.string.friends_add_friend),
                                onClick = onAddFriendClick,
                                leadingIcon = HydraIcons.UserPlus,
                            )
                        },
                    )
                }
            }
        }

        if (hasRecent) {
            item(key = "recent-header") {
                ExpandableSectionHeader(
                    title = stringResource(R.string.friends_section_recent),
                    expanded = recentExpanded,
                    onToggle = { recentExpanded = !recentExpanded },
                )
            }
            if (recentExpanded) {
                if (shownOfficial != null) {
                    item(key = OfficialChatRepository.SENDER_ID) {
                        OfficialConversationRow(shownOfficial, listTime(shownOfficial.last.createdAt), onClick = onOfficialClick)
                    }
                }
                items(recent, key = { "chat-${it.conversation.friend.id}" }) { item ->
                    val friend = item.conversation.friend
                    ConversationRow(
                        item = item,
                        onClick = { onMessageClick(friend) },
                        onLongClick = if (item.presence != null) ({ onConversationLongClick(friend.id) }) else null,
                    )
                }
            }
        }
        item(key = RECENT_END_KEY) {
            when {
                paging.loadingOlder -> OlderLoading()
                paging.olderFailed -> OlderFailed(onRetry = onLoadMoreConversations)
                paging.firstPageFailed -> OlderFailed(onRetry = onLoadMoreConversations, message = stringResource(R.string.messages_load_failed))
            }
        }

        if (online.isNotEmpty()) {
            item(key = "online-header") {
                ExpandableSectionHeader(
                    title = stringResource(R.string.friends_section_online),
                    expanded = onlineExpanded,
                    onToggle = { onlineExpanded = !onlineExpanded },
                    leading = { StatusDot(HydraColors.Success) },
                    badge = { SectionCount(online.size) },
                )
            }
            if (onlineExpanded) {
                items(online, key = { "online-${it.user.id}" }) { friend ->
                    FriendRow(
                        friend = friend,
                        onClick = { onProfileClick(friend.user) },
                        onMoreClick = { onMoreClick(friend.user.id) },
                        onMessageClick = { onMessageClick(friend.user) },
                    )
                }
            }
        }

        if (offline.isNotEmpty()) {
            item(key = "offline-header") {
                ExpandableSectionHeader(
                    title = stringResource(R.string.friends_section_offline),
                    expanded = offlineExpanded,
                    onToggle = { offlineExpanded = !offlineExpanded },
                    leading = { StatusDot(HydraColors.Offline) },
                    badge = { SectionCount(offline.size) },
                )
            }
            if (offlineExpanded) {
                items(offline, key = { "offline-${it.user.id}" }) { friend ->
                    FriendRow(
                        friend = friend,
                        onClick = { onProfileClick(friend.user) },
                        onMoreClick = { onMoreClick(friend.user.id) },
                        onMessageClick = { onMessageClick(friend.user) },
                    )
                }
            }
        }

        item(key = "bottom") { Spacer(Modifier.height(16.dp)) }
    }
}

private const val RECENT_END_KEY = "recent-end"

@Composable
private fun RequestsBar(pending: Int, onRequestsClick: () -> Unit, onAddFriendClick: () -> Unit) {
    val shape = RoundedCornerShape(8.dp)
    Layout(
        content = {
            RequestsButton(pending, onRequestsClick)
            Box(Modifier.background(HydraColors.Border))
            AddFriendButton(onAddFriendClick)
        },
        modifier = Modifier
            .padding(horizontal = 16.dp, vertical = 4.dp)
            .fillMaxWidth()
            .clip(shape)
            .background(HydraColors.SurfaceLow)
            .border(1.dp, HydraColors.Border, shape),
    ) { (requests, divider, addFriend), constraints ->
        val width = constraints.maxWidth
        val line = 1.dp.roundToPx()
        val minHeight = 52.dp.roundToPx()
        val addFriendWidth = addFriend.maxIntrinsicWidth(Constraints.Infinity)
        val requestsWidth = width - line - addFriendWidth
        if (requests.maxIntrinsicWidth(Constraints.Infinity) <= requestsWidth) {
            val height = maxOf(minHeight, requests.minIntrinsicHeight(requestsWidth), addFriend.minIntrinsicHeight(addFriendWidth))
            val dividerHeight = 24.dp.roundToPx()
            val start = requests.measure(Constraints.fixed(requestsWidth, height))
            val middle = divider.measure(Constraints.fixed(line, dividerHeight))
            val end = addFriend.measure(Constraints.fixed(addFriendWidth, height))
            layout(width, height) {
                start.placeRelative(0, 0)
                middle.placeRelative(requestsWidth, (height - dividerHeight) / 2)
                end.placeRelative(requestsWidth + line, 0)
            }
        } else {
            val row = Constraints(minWidth = width, maxWidth = width, minHeight = minHeight)
            val top = requests.measure(row)
            val middle = divider.measure(Constraints.fixed(width, line))
            val bottom = addFriend.measure(row)
            layout(width, top.height + line + bottom.height) {
                top.placeRelative(0, 0)
                middle.placeRelative(0, top.height)
                bottom.placeRelative(0, top.height + line)
            }
        }
    }
}

@Composable
private fun RequestsButton(pending: Int, onClick: () -> Unit) {
    val requestsLabel = stringResource(R.string.friends_section_requests)
    Row(
        modifier = Modifier
            .clickable(role = Role.Button, onClick = onClick)
            .clearAndSetSemantics {
                contentDescription = if (pending > 0) "$requestsLabel, $pending" else requestsLabel
            }
            .padding(start = 14.dp, end = 8.dp, top = 8.dp, bottom = 8.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        Icon(HydraIcons.UserPlus, contentDescription = null, tint = HydraColors.Body, modifier = Modifier.size(20.dp))
        Text(requestsLabel, style = MaterialTheme.typography.titleSmall, color = HydraColors.Muted)
        if (pending > 0) {
            CountBadge(count = pending.coerceAtMost(CountBadgeMax), container = HydraColors.Muted, content = HydraColors.Background)
        }
    }
}

@Composable
private fun AddFriendButton(onClick: () -> Unit) {
    Row(
        modifier = Modifier
            .clickable(role = Role.Button, onClick = onClick)
            .padding(start = 14.dp, end = 18.dp, top = 8.dp, bottom = 8.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        Icon(HydraIcons.Plus, contentDescription = null, tint = HydraColors.Body, modifier = Modifier.size(16.dp))
        Text(stringResource(R.string.friends_add_friend), style = MaterialTheme.typography.titleSmall, color = HydraColors.Body)
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun RequestsSheet(
    state: FriendsUiState.Success,
    onDismiss: () -> Unit,
    onProfileClick: (UserSummary) -> Unit,
    onAccept: (requestId: String) -> Unit,
    onRefuse: (requestId: String) -> Unit,
    onCancel: (requestId: String) -> Unit,
) {
    HydraBottomSheet(onDismissRequest = onDismiss) {
        Text(
            stringResource(R.string.friends_section_requests),
            style = MaterialTheme.typography.titleLarge.copy(fontSize = 20.sp),
            modifier = Modifier.padding(start = 24.dp, end = 24.dp, bottom = 8.dp),
        )
        if (!state.hasRequests) {
            Text(
                stringResource(R.string.friends_requests_empty),
                style = MaterialTheme.typography.bodyMedium,
                color = HydraColors.Secondary,
                modifier = Modifier.padding(start = 24.dp, end = 24.dp, top = 8.dp, bottom = 32.dp),
            )
        }
        LazyColumn(Modifier.fillMaxWidth().heightIn(max = 480.dp), contentPadding = PaddingValues(bottom = 16.dp)) {
            items(state.received, key = { "received-${it.id}" }) { request ->
                ReceivedRequestRow(
                    request = request,
                    onProfileClick = { onProfileClick(request.user) },
                    onAccept = { onAccept(request.id) },
                    onRefuse = { onRefuse(request.id) },
                )
            }
            items(state.sent, key = { "sent-${it.id}" }) { request ->
                SentRequestRow(
                    request = request,
                    onProfileClick = { onProfileClick(request.user) },
                    onCancel = { onCancel(request.id) },
                )
            }
        }
    }
}

@Composable
internal fun SectionCount(count: Int) {
    CountBadge(count = count, container = HydraColors.Indicator, content = HydraColors.Body)
}

@Composable
private fun ReceivedRequestRow(
    request: FriendRequest,
    onProfileClick: () -> Unit,
    onAccept: () -> Unit,
    onRefuse: () -> Unit,
) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .height(72.dp)
            .padding(horizontal = 16.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        Row(
            modifier = Modifier
                .weight(1f)
                .clickable(role = Role.Button, onClick = onProfileClick),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(16.dp),
        ) {
            UserAvatar(user = request.user, size = 40.dp)
            Column(Modifier.weight(1f)) {
                FriendName(request.user.displayName)
                Text(
                    text = stringResource(R.string.friends_request_received, formatRelativeTime(request.createdAt, inSentence = true)),
                    style = MaterialTheme.typography.bodySmall,
                    color = HydraColors.Secondary,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
            }
        }
        HydraIconButton(
            icon = HydraIcons.Close,
            contentDescription = stringResource(R.string.friends_refuse_cd, request.user.displayName),
            onClick = onRefuse,
            size = 40.dp,
            iconSize = 18.dp,
        )
        HydraButton(
            text = stringResource(R.string.friends_accept),
            onClick = onAccept,
            height = 40.dp,
        )
    }
}

@Composable
private fun SentRequestRow(
    request: FriendRequest,
    onProfileClick: () -> Unit,
    onCancel: () -> Unit,
) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .height(72.dp)
            .padding(start = 16.dp, end = 8.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        Row(
            modifier = Modifier
                .weight(1f)
                .clickable(role = Role.Button, onClick = onProfileClick),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(16.dp),
        ) {
            UserAvatar(user = request.user, size = 40.dp)
            Column(Modifier.weight(1f)) {
                FriendName(request.user.displayName)
                Text(
                    text = stringResource(R.string.friends_request_sent),
                    style = MaterialTheme.typography.bodySmall,
                    color = HydraColors.Secondary,
                )
            }
        }
        HydraTextButton(text = stringResource(R.string.friends_cancel), onClick = onCancel)
    }
}

@Composable
private fun FriendRow(
    friend: Friend,
    onClick: () -> Unit,
    onMoreClick: () -> Unit,
    onMessageClick: () -> Unit,
) {
    val offline = friend.presence == Presence.Offline
    val onBanner = friend.bannerUrl != null
    // Every row is an inset card so banner and plain rows line up; plain cards stay transparent.
    Box(
        modifier = Modifier
            .fillMaxWidth()
            .padding(horizontal = 8.dp, vertical = 2.dp)
            .height(72.dp)
            .clip(RoundedCornerShape(8.dp))
            .clickable(role = Role.Button, onClick = onClick),
    ) {
        friend.bannerUrl?.let { FriendBanner(it) }
        Row(
            modifier = Modifier
                .fillMaxSize()
                .padding(start = 8.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            UserAvatar(user = friend.user, size = 40.dp, presence = friend.presence, shared = true)
            Column(
                modifier = Modifier
                    .weight(1f)
                    .padding(start = 16.dp, end = 8.dp),
                verticalArrangement = Arrangement.spacedBy(2.dp),
            ) {
                FriendName(friend.user.displayName, muted = offline, onBanner = onBanner)
                FriendStatus(friend, onBanner = onBanner)
            }
            val actionTint = when {
                onBanner -> Color.White.copy(alpha = if (offline) 0.72f else 0.88f)
                offline -> HydraColors.Placeholder
                else -> HydraColors.Secondary
            }
            HydraIconButton(
                icon = HydraIcons.Message,
                contentDescription = stringResource(R.string.friends_message_cd, friend.user.displayName),
                onClick = onMessageClick,
                style = HydraIconButtonStyle.Plain,
                size = 48.dp,
                iconSize = 20.dp,
                tint = actionTint,
            )
            HydraIconButton(
                icon = HydraIcons.MoreVertical,
                contentDescription = stringResource(R.string.friends_more_cd, friend.user.displayName),
                onClick = onMoreClick,
                style = HydraIconButtonStyle.Plain,
                size = 48.dp,
                iconSize = 20.dp,
                tint = actionTint,
            )
        }
    }
}

/**
 * Hydra Cloud profile banner behind a friend row, as on desktop. The scrim is
 * darkest behind the text.
 */
@Composable
private fun BoxScope.FriendBanner(url: String) {
    val context = LocalContext.current
    val still = remember(url, context) {
        ImageRequest.Builder(context)
            .data(url)
            .decoderFactory(BitmapFactoryDecoder.Factory())
            .memoryCacheKey("$url#still")
            .build()
    }
    AsyncImage(
        model = still,
        contentDescription = null,
        contentScale = ContentScale.Crop,
        modifier = Modifier.matchParentSize(),
    )
    Box(
        Modifier
            .matchParentSize()
            .background(BannerScrim),
    )
}

private val GameIconRadius = 3.dp

private val BannerScrim = Brush.horizontalGradient(
    0f to HydraColors.SurfaceLowest.copy(alpha = 0.78f),
    0.55f to HydraColors.SurfaceLowest.copy(alpha = 0.45f),
    1f to HydraColors.SurfaceLowest.copy(alpha = 0.4f),
)

@Composable
private fun bannerTextShadow(): Shadow = with(LocalDensity.current) {
    Shadow(color = Color.Black.copy(alpha = 0.5f), offset = Offset(0f, 1.dp.toPx()), blurRadius = 2.dp.toPx())
}

@Composable
internal fun FriendName(name: String, muted: Boolean = false, onBanner: Boolean = false) {
    val style = MaterialTheme.typography.bodyLarge
    Text(
        text = name,
        style = if (onBanner) style.copy(shadow = bannerTextShadow()) else style,
        fontWeight = if (muted) FontWeight.Medium else FontWeight.SemiBold,
        color = when {
            onBanner && muted -> HydraColors.Body
            onBanner -> Color.White
            muted -> HydraColors.Body
            else -> HydraColors.Muted
        },
        maxLines = 1,
        overflow = TextOverflow.Ellipsis,
    )
}

@Composable
internal fun FriendStatus(friend: Friend, onBanner: Boolean = false) {
    val currentGame = friend.currentGame?.takeIf { friend.presence == Presence.InGame } ?: return
    FriendGameLine(currentGame, onBanner = onBanner)
}

@Composable
internal fun FriendGameLine(currentGame: CurrentGame, modifier: Modifier = Modifier, onBanner: Boolean = false) {
    val style = MaterialTheme.typography.bodySmall.let { if (onBanner) it.copy(shadow = bannerTextShadow()) else it }
    Row(
        modifier = modifier,
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        NetworkImage(
            url = currentGame.iconUrl ?: currentGame.game.coverUrl,
            contentDescription = null,
            alignment = Alignment.TopCenter,
            modifier = Modifier.size(16.dp).clip(RoundedCornerShape(GameIconRadius)),
        )
        Text(
            text = currentGame.game.title,
            style = style,
            fontWeight = FontWeight.Medium,
            color = HydraColors.Body,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
        )
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun FriendPickerSheet(friends: List<Friend>, onPick: (Friend) -> Unit, onDismiss: () -> Unit) {
    HydraBottomSheet(onDismissRequest = onDismiss) {
        Text(
            stringResource(R.string.messages_new_conversation),
            style = MaterialTheme.typography.titleLarge.copy(fontSize = 20.sp),
            modifier = Modifier.padding(start = 24.dp, end = 24.dp, bottom = 8.dp),
        )
        LazyColumn(Modifier.fillMaxWidth().heightIn(max = 480.dp), contentPadding = PaddingValues(bottom = 16.dp)) {
            items(friends, key = { it.user.id }) { friend ->
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .heightIn(min = 64.dp)
                        .clickable(role = Role.Button) { onPick(friend) }
                        .padding(horizontal = 24.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(16.dp),
                ) {
                    UserAvatar(user = friend.user, size = 40.dp, presence = friend.presence)
                    Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                        FriendName(friend.user.displayName)
                        FriendStatus(friend)
                    }
                    Icon(HydraIcons.Message, contentDescription = null, tint = HydraColors.Secondary, modifier = Modifier.size(20.dp))
                }
            }
        }
    }
}
