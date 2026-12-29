package gg.hydralauncher.mobile.ui

import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.ExperimentalSharedTransitionApi
import androidx.compose.animation.SharedTransitionLayout
import androidx.compose.animation.core.animateDpAsState
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.asPaddingValues
import androidx.compose.foundation.layout.consumeWindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Snackbar
import androidx.compose.material3.SnackbarHost
import androidx.compose.material3.SnackbarHostState
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.unit.dp
import androidx.hilt.lifecycle.viewmodel.compose.hiltViewModel
import androidx.lifecycle.compose.LifecycleStartEffect
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.navigation.NavDestination.Companion.hasRoute
import androidx.navigation.compose.NavHost
import androidx.navigation.compose.composable
import androidx.navigation.compose.currentBackStackEntryAsState
import androidx.navigation.compose.rememberNavController
import gg.hydralauncher.mobile.analytics.screenNameOf
import gg.hydralauncher.mobile.core.data.repository.ProfileRepository
import gg.hydralauncher.mobile.core.designsystem.component.rememberHydraHaptics
import gg.hydralauncher.mobile.core.designsystem.theme.HydraColors
import gg.hydralauncher.mobile.core.designsystem.theme.HydraTheme
import gg.hydralauncher.mobile.core.ui.AccountAccess
import gg.hydralauncher.mobile.core.ui.LocalAccountAccess
import gg.hydralauncher.mobile.core.ui.LocalAppCoroutineScope
import gg.hydralauncher.mobile.core.ui.LocalDisplayPreferences
import gg.hydralauncher.mobile.core.ui.LocalSharedTransitionScope
import gg.hydralauncher.mobile.core.ui.LocalSnackbarHostState
import gg.hydralauncher.mobile.core.ui.ProvideNavTransition
import gg.hydralauncher.mobile.core.ui.navigateOnce
import gg.hydralauncher.mobile.core.ui.popOnce
import gg.hydralauncher.mobile.core.ui.popToOnce
import gg.hydralauncher.mobile.feature.cloud.CloudGiftPrompt
import gg.hydralauncher.mobile.feature.cloud.navigation.cloudScreens
import gg.hydralauncher.mobile.feature.cloud.navigation.navigateToCloudGift
import gg.hydralauncher.mobile.feature.cloud.navigation.navigateToCloudSaves
import gg.hydralauncher.mobile.feature.friends.navigation.ConversationRoute
import gg.hydralauncher.mobile.feature.friends.navigation.FriendsTab
import gg.hydralauncher.mobile.feature.friends.navigation.OfficialChatRoute
import gg.hydralauncher.mobile.feature.friends.navigation.conversationScreen
import gg.hydralauncher.mobile.feature.friends.navigation.navigateToConversation
import gg.hydralauncher.mobile.feature.friends.navigation.navigateToOfficialChat
import gg.hydralauncher.mobile.feature.game.navigation.ReviewThreadRoute
import gg.hydralauncher.mobile.feature.game.navigation.gameScreen
import gg.hydralauncher.mobile.feature.game.navigation.navigateBackToGame
import gg.hydralauncher.mobile.feature.game.navigation.navigateToAchievements
import gg.hydralauncher.mobile.feature.game.navigation.navigateToCompareAchievements
import gg.hydralauncher.mobile.feature.game.navigation.navigateToGame
import gg.hydralauncher.mobile.feature.game.navigation.navigateToRecompilationReviews
import gg.hydralauncher.mobile.feature.game.navigation.navigateToReviewThread
import gg.hydralauncher.mobile.feature.game.navigation.navigateToReviews
import gg.hydralauncher.mobile.feature.game.navigation.navigateToSurpriseGame
import gg.hydralauncher.mobile.feature.game.navigation.replaceWithSurpriseGame
import gg.hydralauncher.mobile.feature.home.navigation.HomeTab
import gg.hydralauncher.mobile.feature.leaderboards.navigation.LeaderboardsTab
import gg.hydralauncher.mobile.feature.leaderboards.navigation.leaderboardScreens
import gg.hydralauncher.mobile.feature.leaderboards.navigation.navigateToGameLeaderboard
import gg.hydralauncher.mobile.feature.leaderboards.navigation.navigateToLeaderboard
import gg.hydralauncher.mobile.feature.leaderboards.navigation.navigateToLeaderboardStats
import gg.hydralauncher.mobile.feature.library.LibraryGameMenu
import gg.hydralauncher.mobile.feature.library.navigation.LibraryTab
import gg.hydralauncher.mobile.feature.library.navigation.hiddenGamesScreen
import gg.hydralauncher.mobile.feature.library.navigation.navigateToHiddenGames
import gg.hydralauncher.mobile.feature.notifications.navigation.navigateToNotifications
import gg.hydralauncher.mobile.feature.notifications.navigation.notificationsScreen
import gg.hydralauncher.mobile.feature.onboarding.OnboardingRoute
import gg.hydralauncher.mobile.feature.profile.navigation.ProfileRoute
import gg.hydralauncher.mobile.feature.profile.navigation.navigateToProfile
import gg.hydralauncher.mobile.feature.profile.navigation.navigateToProfileFriends
import gg.hydralauncher.mobile.feature.profile.navigation.profileScreen
import gg.hydralauncher.mobile.feature.recompilations.navigation.navigateToRecompilation
import gg.hydralauncher.mobile.feature.recompilations.navigation.recompilationScreen
import gg.hydralauncher.mobile.feature.screenshots.navigation.ScreenshotRoute
import gg.hydralauncher.mobile.feature.screenshots.navigation.navigateToGameScreenshots
import gg.hydralauncher.mobile.feature.screenshots.navigation.navigateToScreenshot
import gg.hydralauncher.mobile.feature.screenshots.navigation.replaceScreenshot
import gg.hydralauncher.mobile.feature.screenshots.navigation.screenshotsScreens
import gg.hydralauncher.mobile.feature.search.navigation.SearchFadeIn
import gg.hydralauncher.mobile.feature.search.navigation.SearchFadeOut
import gg.hydralauncher.mobile.feature.search.navigation.SearchRoute
import gg.hydralauncher.mobile.feature.search.navigation.navigateToSearch
import gg.hydralauncher.mobile.feature.search.navigation.searchScreen
import gg.hydralauncher.mobile.feature.settings.navigation.SettingsTab
import gg.hydralauncher.mobile.feature.settings.navigation.blockedUsersScreen
import gg.hydralauncher.mobile.feature.settings.navigation.navigateToBlockedUsers
import gg.hydralauncher.mobile.feature.settings.navigation.navigateToSettingsSection
import gg.hydralauncher.mobile.feature.settings.navigation.settingsSectionScreen

@Composable
fun HydraApp(viewModel: HydraAppViewModel = hiltViewModel()) {
    HydraTheme {
        val launchState by viewModel.launchState.collectAsStateWithLifecycle()
        val haptics = rememberHydraHaptics()
        var previousState by remember { mutableStateOf(launchState) }
        LaunchedEffect(launchState) {
            // Onboarding only gives way to the app once sign-in completes: welcome them in.
            if (previousState == LaunchState.Onboarding && launchState == LaunchState.Main) haptics.celebrate()
            previousState = launchState
        }
        AnimatedContent(
            targetState = launchState,
            transitionSpec = { fadeIn(tween(400)) togetherWith fadeOut(tween(300)) },
            label = "launch",
        ) { state ->
            when (state) {
                // The system splash covers this frame.
                LaunchState.Loading -> Box(Modifier.fillMaxSize().background(HydraColors.SurfaceLowest))
                LaunchState.Onboarding -> OnboardingRoute()
                LaunchState.Main -> HydraMainContent(viewModel)
            }
        }
    }
}

@OptIn(ExperimentalSharedTransitionApi::class)
@Composable
private fun HydraMainContent(viewModel: HydraAppViewModel) {
    val navController = rememberNavController()
    val snackbarHostState = remember { SnackbarHostState() }
    val appScope = rememberCoroutineScope()
    val friendsBadge by viewModel.friendsBadge.collectAsStateWithLifecycle()
    val notificationsBadge by viewModel.notificationsBadge.collectAsStateWithLifecycle()
    val signedIn by viewModel.signedIn.collectAsStateWithLifecycle()
    val displayPreferences by viewModel.displayPreferences.collectAsStateWithLifecycle()
    val destinations by viewModel.destinations.collectAsStateWithLifecycle()
    val destinationsKnown by viewModel.destinationsKnown.collectAsStateWithLifecycle()
    val offline by viewModel.offline.collectAsStateWithLifecycle()
    val account = remember(signedIn) { AccountAccess(signedIn, viewModel::signIn) }
    val backStackEntry by navController.currentBackStackEntryAsState()
    // No entry before the first frame; the start destination is the tab shell.
    val onTabs = backStackEntry?.destination?.hasRoute(TabsRoute::class) ?: true
    // The tab bar is opaque, and these screens dock a composer or a notice over the system bar.
    val showNavigationBarScrim = backStackEntry?.destination?.let { destination ->
        !onTabs &&
            !destination.hasRoute(ConversationRoute::class) &&
            !destination.hasRoute(OfficialChatRoute::class) &&
            !destination.hasRoute(ReviewThreadRoute::class) &&
            !destination.hasRoute(ScreenshotRoute::class)
    } ?: false

    // The tab shell's selection. Detail screens sit above the shell, so they never change it.
    var currentTab by rememberSaveable { mutableStateOf(TopLevelDestination.Home) }
    LaunchedEffect(destinations, destinationsKnown) {
        if (destinationsKnown && currentTab !in destinations) currentTab = TopLevelDestination.Home
    }

    val showsAdultGames by viewModel.showsAdultGames.collectAsStateWithLifecycle()
    var stackShowsAdultGames by rememberSaveable { mutableStateOf(showsAdultGames) }
    LaunchedEffect(showsAdultGames) {
        if (showsAdultGames == stackShowsAdultGames) return@LaunchedEffect
        stackShowsAdultGames = showsAdultGames
        currentTab = TopLevelDestination.Home
        navController.navigate(TabsRoute) { popUpTo(navController.graph.id) { inclusive = true } }
    }

    val screenName = if (onTabs) currentTab.name.lowercase() else screenNameOf(backStackEntry?.destination?.route)
    val shownEntry = backStackEntry?.id
    LaunchedEffect(shownEntry, screenName) { if (shownEntry != null) viewModel.showScreen(screenName) }

    // Snackbars rest on the bottom bar on tabs, and on the system navigation bar on detail screens.
    var barHeightPx by remember { mutableIntStateOf(0) }
    val barHeight = with(LocalDensity.current) { barHeightPx.toDp() }
    val navigationBarHeight = WindowInsets.navigationBars.asPaddingValues().calculateBottomPadding()
    val bottomInset by animateDpAsState(if (onTabs) barHeight else navigationBarHeight, label = "bottomInset")
    // Snackbars stack on the offline banner while it shows.
    var bannerHeightPx by remember { mutableIntStateOf(0) }
    val bannerHeight = with(LocalDensity.current) { bannerHeightPx.toDp() }

    LifecycleStartEffect(viewModel) {
        viewModel.setForeground(true)
        onStopOrDispose { viewModel.setForeground(false) }
    }

    val openMyProfile = { navController.navigateOnce(ProfileRoute(ProfileRepository.SELF)) }
    val openSouvenir = { ownerId: String, souvenirId: String -> navController.navigateOnce(ProfileRoute(ownerId, souvenirId = souvenirId)) }
    var openFriendRequests by remember { mutableStateOf(false) }
    PushNavigationEffect(viewModel, navController, openMyProfile, openSouvenir) {
        navController.popToOnce<TabsRoute>(inclusive = false)
        currentTab = TopLevelDestination.Friends
        openFriendRequests = true
    }
    NotificationPermissionEffect(viewModel)

    Scaffold(
        containerColor = HydraColors.Background,
        contentWindowInsets = WindowInsets(0.dp),
        snackbarHost = {
            SnackbarHost(snackbarHostState, Modifier.padding(bottom = bottomInset + bannerHeight)) { data ->
                // Hydra black card, 4px radius, hairline border, white text and action.
                // The snackbarData overload pads outside its modifier, which would push the border to the screen edge.
                Snackbar(
                    modifier = Modifier
                        .padding(12.dp)
                        .border(1.dp, HydraColors.BorderStrong, ToastShape),
                    action = data.visuals.actionLabel?.let { label ->
                        {
                            TextButton(
                                onClick = data::performAction,
                                colors = ButtonDefaults.textButtonColors(contentColor = HydraColors.Muted),
                            ) { Text(label) }
                        }
                    },
                    shape = ToastShape,
                    containerColor = HydraColors.Background,
                    contentColor = HydraColors.Muted,
                ) { Text(data.visuals.message) }
            }
        },
    ) { padding ->
        // Avatars fly between destinations inside this layout.
        SharedTransitionLayout {
            CompositionLocalProvider(
                LocalSnackbarHostState provides snackbarHostState,
                LocalAppCoroutineScope provides appScope,
                LocalAccountAccess provides account,
                LocalDisplayPreferences provides displayPreferences,
                LocalSharedTransitionScope provides this,
            ) {
                Box(
                    modifier = Modifier
                        .fillMaxSize()
                        .padding(padding)
                        .consumeWindowInsets(padding),
                ) {
                    NavHost(
                        navController = navController,
                        startDestination = TabsRoute,
                        enterTransition = NavMotion.enter,
                        exitTransition = NavMotion.exit,
                        popEnterTransition = NavMotion.popEnter,
                        popExitTransition = NavMotion.popExit,
                        predictivePopEnterTransition = NavMotion.predictivePopEnter,
                        predictivePopExitTransition = NavMotion.predictivePopExit,
                    ) {
                        composable<TabsRoute>(
                            exitTransition = {
                                if (targetState.destination.hasRoute(SearchRoute::class)) SearchFadeOut else NavMotion.exit(this)
                            },
                            popEnterTransition = {
                                if (initialState.destination.hasRoute(SearchRoute::class)) SearchFadeIn else NavMotion.popEnter(this)
                            },
                        ) {
                            val openedShowingAdultGames by rememberSaveable { mutableStateOf(showsAdultGames) }
                            if (openedShowingAdultGames != showsAdultGames) return@composable
                            ProvideNavTransition {
                                HydraTabsShell(
                                    destinations = destinations,
                                    currentTab = currentTab,
                                    friendsBadge = friendsBadge,
                                    onSelectTab = { currentTab = it },
                                    onBarHeightChange = { barHeightPx = it },
                                ) { tab ->
                                    when (tab) {
                                        TopLevelDestination.Home -> HomeTab(
                                            onSearchClick = navController::navigateToSearch,
                                            onGameClick = navController::navigateToGame,
                                            onProfileClick = navController::navigateToProfile,
                                            onMyProfileClick = navController::navigateToProfile,
                                            onSeeLibraryClick = { currentTab = TopLevelDestination.Library },
                                            onSeeFriendsClick = { currentTab = TopLevelDestination.Friends },
                                            notificationsBadge = notificationsBadge,
                                            onNotificationsClick = navController::navigateToNotifications,
                                        )
                                        TopLevelDestination.Library -> LibraryTab(
                                            onGameClick = navController::navigateToGame,
                                            onMyProfileClick = navController::navigateToProfile,
                                            onHiddenGamesClick = navController::navigateToHiddenGames,
                                        )
                                        TopLevelDestination.Friends -> FriendsTab(
                                            onProfileClick = navController::navigateToProfile,
                                            onMyProfileClick = navController::navigateToProfile,
                                            onGameClick = navController::navigateToGame,
                                            onMessageClick = navController::navigateToConversation,
                                            onOfficialChatClick = navController::navigateToOfficialChat,
                                            openRequests = openFriendRequests,
                                            onRequestsOpened = { openFriendRequests = false },
                                        )
                                        TopLevelDestination.Ranking -> LeaderboardsTab(
                                            onBoardClick = navController::navigateToLeaderboard,
                                            onGameBoardClick = navController::navigateToGameLeaderboard,
                                            onStatsClick = navController::navigateToLeaderboardStats,
                                            onSearchClick = navController::navigateToSearch,
                                            onNotificationsClick = navController::navigateToNotifications,
                                            onMyProfileClick = navController::navigateToProfile,
                                            notificationsBadge = notificationsBadge,
                                        )
                                        TopLevelDestination.Settings -> SettingsTab(
                                            onMyProfileClick = navController::navigateToProfile,
                                            onSectionClick = navController::navigateToSettingsSection,
                                            onCloudSavesClick = navController::navigateToCloudSaves,
                                        )
                                    }
                                }
                            }
                        }
                        recompilationScreen(
                            onBack = navController::popOnce,
                            onGameClick = navController::navigateBackToGame,
                            onReviewsClick = navController::navigateToRecompilationReviews,
                        )
                        cloudScreens(
                            onBack = navController::popOnce,
                            onProfileClick = navController::navigateToProfile,
                        )
                        leaderboardScreens(
                            onBack = navController::popOnce,
                            onProfileClick = navController::navigateToProfile,
                            onGameClick = navController::navigateBackToGame,
                            onFindFriends = {
                                if (navController.popToOnce<TabsRoute>(inclusive = false)) currentTab = TopLevelDestination.Friends
                            },
                            onLibraryClick = {
                                if (navController.popToOnce<TabsRoute>(inclusive = false)) currentTab = TopLevelDestination.Library
                            },
                            onSearchClick = navController::navigateToSearch,
                            onNotificationsClick = navController::navigateToNotifications,
                            notificationsBadge = { notificationsBadge },
                        )
                        searchScreen(
                            onBack = navController::popOnce,
                            onGameClick = navController::navigateToGame,
                            onSurpriseGameClick = navController::navigateToSurpriseGame,
                        )
                        gameScreen(
                            onBack = navController::popOnce,
                            onProfileClick = navController::navigateToProfile,
                            onGameClick = navController::navigateToGame,
                            onAchievementsClick = navController::navigateToAchievements,
                            onReviewsClick = navController::navigateToReviews,
                            onReviewClick = navController::navigateToReviewThread,
                            onScreenshotClick = navController::navigateToScreenshot,
                            onScreenshotsClick = navController::navigateToGameScreenshots,
                            onRankingClick = navController::navigateToGameLeaderboard,
                            onRecompilationClick = navController::navigateToRecompilation,
                            gameMenu = { gameId, open, onOpened -> LibraryGameMenu(gameId, open, onOpened) },
                            onNextSuggestion = navController::replaceWithSurpriseGame,
                        )
                        profileScreen(
                            onBack = navController::popOnce,
                            onGameClick = navController::navigateToGame,
                            onFriendsClick = {
                                // Drop the detail screens and land on the Friends section.
                                if (navController.popToOnce<TabsRoute>(inclusive = false)) currentTab = TopLevelDestination.Friends
                            },
                            onProfileClick = navController::navigateToProfile,
                            onReviewClick = navController::navigateToReviewThread,
                            onMessageClick = navController::navigateToConversation,
                            onScreenshotClick = navController::navigateToScreenshot,
                            onCompareClick = navController::navigateToCompareAchievements,
                            onViewFriends = navController::navigateToProfileFriends,
                            onSettingsClick = {
                                if (navController.popToOnce<TabsRoute>(inclusive = false)) currentTab = TopLevelDestination.Settings
                            },
                        )
                        conversationScreen(
                            onBack = navController::popOnce,
                            onProfileClick = navController::navigateToProfile,
                            onGameClick = navController::navigateToGame,
                            clearChatNotifications = viewModel::clearChatNotifications,
                        )
                        notificationsScreen(
                            onBack = navController::popOnce,
                            onProfileClick = navController::navigateToProfile,
                            onMyProfileClick = openMyProfile,
                            onGameClick = navController::navigateToGame,
                            onReviewClick = navController::navigateToReviewThread,
                            onScreenshotClick = navController::navigateToScreenshot,
                            onCloudGiftClick = navController::navigateToCloudGift,
                            onSouvenirClick = openSouvenir,
                        )
                        screenshotsScreens(
                            onBack = navController::popOnce,
                            onProfileClick = navController::navigateToProfile,
                            onGameClick = navController::navigateToGame,
                            onScreenshotClick = navController::navigateToScreenshot,
                            onBrowse = navController::replaceScreenshot,
                        )
                        hiddenGamesScreen(
                            onBack = navController::popOnce,
                            onGameClick = navController::navigateToGame,
                        )
                        settingsSectionScreen(
                            onBack = navController::popOnce,
                            onBlockedUsersClick = navController::navigateToBlockedUsers,
                        )
                        blockedUsersScreen(
                            onBack = navController::popOnce,
                            onProfileClick = navController::navigateToProfile,
                        )
                    }
                    NavigationBarScrim(
                        visible = showNavigationBarScrim,
                        modifier = Modifier.align(Alignment.BottomCenter),
                    )
                    OfflineBanner(
                        visible = offline,
                        modifier = Modifier
                            .align(Alignment.BottomCenter)
                            .padding(bottom = bottomInset)
                            .onSizeChanged { bannerHeightPx = it.height },
                    )
                    CloudGiftPrompt(onProfileClick = navController::navigateToProfile)
                }
            }
        }
    }
}

private val ToastShape = RoundedCornerShape(4.dp)
