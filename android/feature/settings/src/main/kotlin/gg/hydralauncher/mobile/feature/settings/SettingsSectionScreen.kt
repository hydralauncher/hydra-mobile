package gg.hydralauncher.mobile.feature.settings

import androidx.annotation.Keep
import androidx.annotation.StringRes
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalResources
import androidx.compose.ui.platform.LocalUriHandler
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import androidx.hilt.lifecycle.viewmodel.compose.hiltViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import gg.hydralauncher.mobile.core.designsystem.component.HydraCard
import gg.hydralauncher.mobile.core.designsystem.component.HydraDivider
import gg.hydralauncher.mobile.core.designsystem.component.HydraTopAppBar
import gg.hydralauncher.mobile.core.designsystem.component.SectionHeader
import gg.hydralauncher.mobile.core.designsystem.component.HydraTopBarButton
import gg.hydralauncher.mobile.core.designsystem.icon.HydraIcons
import gg.hydralauncher.mobile.core.designsystem.theme.HydraColors
import gg.hydralauncher.mobile.core.model.AccountPage
import gg.hydralauncher.mobile.core.model.CommentsPolicy
import gg.hydralauncher.mobile.core.model.ProfileVisibility
import gg.hydralauncher.mobile.core.model.TrailerAutoplay
import gg.hydralauncher.mobile.core.ui.LegalLinks
import gg.hydralauncher.mobile.core.ui.LocalSnackbarHostState
import gg.hydralauncher.mobile.core.ui.label

@Keep
enum class SettingsSection(@StringRes val titleRes: Int, val icon: ImageVector, val needsAccount: Boolean) {
    Account(R.string.settings_section_account, HydraIcons.User, needsAccount = true),
    Privacy(R.string.settings_section_privacy, HydraIcons.Lock, needsAccount = true),
    Content(R.string.settings_section_content, HydraIcons.Eye, needsAccount = false),
    Classics(R.string.settings_section_classics, HydraIcons.Gamepad, needsAccount = false),
    App(R.string.settings_section_app, HydraIcons.Info, needsAccount = false),
}

private enum class PrivacyDialog { Profile, Souvenirs, Screenshots, Comments }

private val TrailerAutoplay.label: String
    @Composable get() = stringResource(
        when (this) {
            TrailerAutoplay.Off -> R.string.settings_autoplay_trailers_off
            TrailerAutoplay.WifiOnly -> R.string.settings_autoplay_trailers_wifi
            TrailerAutoplay.Always -> R.string.settings_autoplay_trailers_always
        },
    )

@Composable
internal fun SettingsSectionScreen(
    section: SettingsSection,
    onBack: () -> Unit,
    onBlockedUsersClick: () -> Unit,
    viewModel: SettingsViewModel = hiltViewModel(),
) {
    val uiState by viewModel.uiState.collectAsStateWithLifecycle()
    val snackbar = LocalSnackbarHostState.current
    val resources = LocalResources.current
    LaunchedEffect(viewModel) {
        viewModel.saved.collect { saved ->
            snackbar.showSnackbar(resources.getString(if (saved) R.string.settings_saved else R.string.settings_save_failed))
        }
    }
    LaunchedEffect(viewModel) {
        viewModel.accountUpdated.collect { snackbar.showSnackbar(resources.getString(R.string.settings_account_updated)) }
    }
    LaunchedEffect(viewModel) {
        viewModel.accountPageFailed.collect { snackbar.showSnackbar(resources.getString(R.string.settings_account_page_failed)) }
    }
    val accountUpdate by viewModel.accountUpdate.collectAsStateWithLifecycle()
    accountUpdate?.let { update ->
        AccountUpdateSheet(
            url = update.url,
            title = stringResource(
                when (update.page) {
                    AccountPage.Email -> R.string.settings_update_email
                    AccountPage.Password -> R.string.settings_update_password
                    AccountPage.Delete -> R.string.settings_delete_account
                },
            ),
            isAuthHost = viewModel::isAuthHost,
            isDone = viewModel::isAccountUpdatedCallback,
            onDone = viewModel::onAccountPageDone,
            onClose = viewModel::closeAccountPage,
        )
    }

    Column(Modifier.fillMaxSize().background(HydraColors.Background)) {
        HydraTopAppBar(
            title = stringResource(section.titleRes),
            navigationIcon = {
                HydraTopBarButton(
                    icon = HydraIcons.ArrowBack,
                    contentDescription = stringResource(R.string.settings_back),
                    onClick = onBack,
                )
            },
        )
        when (val state = uiState) {
            SettingsUiState.Loading -> Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                CircularProgressIndicator(color = HydraColors.Muted)
            }
            is SettingsUiState.Success -> {
                if (section.needsAccount && !state.signedIn) {
                    LaunchedEffect(Unit) { onBack() }
                    return@Column
                }
                LazyColumn(
                    modifier = Modifier.fillMaxSize().navigationBarsPadding(),
                    contentPadding = PaddingValues(start = 16.dp, end = 16.dp, top = 8.dp, bottom = 24.dp),
                ) {
                    item {
                        when (section) {
                            SettingsSection.Account -> HydraCard(Modifier.fillMaxWidth()) { AccountRows(state, viewModel::openAccountPage) }
                            SettingsSection.Privacy -> HydraCard(Modifier.fillMaxWidth()) { PrivacyRows(state, viewModel, onBlockedUsersClick) }
                            SettingsSection.Content -> HydraCard(Modifier.fillMaxWidth()) { ContentRows(state, viewModel) }
                            SettingsSection.Classics -> HydraCard(Modifier.fillMaxWidth()) { ClassicsRows(state, viewModel) }
                            SettingsSection.App -> AppSection(state, viewModel)
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun AccountRows(state: SettingsUiState.Success, onAccountPage: (AccountPage) -> Unit) {
    SettingsRow(
        icon = HydraIcons.Mail,
        title = stringResource(R.string.settings_update_email),
        subtitle = state.settings.email ?: stringResource(R.string.settings_no_email),
        onClick = { onAccountPage(AccountPage.Email) },
    )
    HydraDivider()
    SettingsRow(
        icon = HydraIcons.Key,
        title = stringResource(R.string.settings_update_password),
        onClick = { onAccountPage(AccountPage.Password) },
    )
    HydraDivider()
    SettingsRow(
        icon = HydraIcons.Trash,
        title = stringResource(R.string.settings_delete_account),
        subtitle = stringResource(R.string.settings_delete_account_subtitle),
        onClick = { onAccountPage(AccountPage.Delete) },
        destructive = true,
    )
}

@Composable
private fun PrivacyRows(state: SettingsUiState.Success, viewModel: SettingsViewModel, onBlockedUsersClick: () -> Unit) {
    val settings = state.settings
    var openDialog by rememberSaveable { mutableStateOf<PrivacyDialog?>(null) }
    SettingsRow(
        icon = HydraIcons.Globe,
        title = stringResource(R.string.settings_profile_visibility),
        trailingText = settings.profileVisibility.label(),
        onClick = { openDialog = PrivacyDialog.Profile },
    )
    HydraDivider()
    SettingsRow(
        icon = HydraIcons.Trophy,
        title = stringResource(R.string.settings_souvenirs_visibility),
        trailingText = settings.souvenirsVisibility?.label(),
        onClick = { openDialog = PrivacyDialog.Souvenirs },
    )
    settings.screenshotsVisibility?.let { visibility ->
        HydraDivider()
        SettingsRow(
            icon = HydraIcons.Image,
            title = stringResource(R.string.settings_screenshots_visibility),
            trailingText = visibility.label(),
            onClick = { openDialog = PrivacyDialog.Screenshots },
        )
    }
    settings.screenshotCommentsPolicy?.let { policy ->
        HydraDivider()
        SettingsRow(
            icon = HydraIcons.Message,
            title = stringResource(R.string.settings_screenshot_comments),
            trailingText = stringResource(policy.labelRes),
            onClick = { openDialog = PrivacyDialog.Comments },
        )
    }
    HydraDivider()
    SettingsSwitchRow(
        icon = HydraIcons.Gift,
        title = stringResource(R.string.settings_allow_cloud_gifts),
        subtitle = stringResource(R.string.settings_allow_cloud_gifts_subtitle),
        checked = settings.allowCloudGifts,
        onCheckedChange = viewModel::setAllowCloudGifts,
    )
    HydraDivider()
    SettingsRow(
        icon = HydraIcons.Ban,
        title = stringResource(R.string.settings_blocked_users),
        onClick = onBlockedUsersClick,
    )

    val dismiss = { openDialog = null }
    val visibilityOptions = ProfileVisibility.entries.map { it to it.label() }
    when (openDialog) {
        PrivacyDialog.Profile -> ChoiceDialog(
            title = stringResource(R.string.settings_profile_visibility),
            options = visibilityOptions,
            current = settings.profileVisibility,
            onSelect = {
                viewModel.setProfileVisibility(it)
                dismiss()
            },
            onDismiss = dismiss,
        )
        PrivacyDialog.Souvenirs -> ChoiceDialog(
            title = stringResource(R.string.settings_souvenirs_visibility),
            options = visibilityOptions,
            current = settings.souvenirsVisibility,
            onSelect = {
                viewModel.setSouvenirsVisibility(it)
                dismiss()
            },
            onDismiss = dismiss,
        )
        PrivacyDialog.Screenshots -> ChoiceDialog(
            title = stringResource(R.string.settings_screenshots_visibility),
            options = visibilityOptions,
            current = settings.screenshotsVisibility ?: ProfileVisibility.Public,
            onSelect = {
                viewModel.setScreenshotsVisibility(it)
                dismiss()
            },
            onDismiss = dismiss,
        )
        PrivacyDialog.Comments -> ChoiceDialog(
            title = stringResource(R.string.settings_screenshot_comments),
            options = CommentsPolicy.entries.map { it to stringResource(it.labelRes) },
            current = settings.screenshotCommentsPolicy ?: CommentsPolicy.Everyone,
            onSelect = {
                viewModel.setScreenshotCommentsPolicy(it)
                dismiss()
            },
            onDismiss = dismiss,
        )
        null -> Unit
    }
}

@Composable
private fun ContentRows(state: SettingsUiState.Success, viewModel: SettingsViewModel) {
    val display = state.display
    val showsAdultGames by viewModel.showsAdultGames.collectAsStateWithLifecycle()
    var autoplayDialogOpen by rememberSaveable { mutableStateOf(false) }
    SettingsSwitchRow(
        icon = HydraIcons.Trophy,
        title = stringResource(R.string.settings_hidden_achievements),
        subtitle = stringResource(R.string.settings_hidden_achievements_subtitle),
        checked = display.showHiddenAchievementDescriptions,
        onCheckedChange = viewModel::setShowHiddenAchievementDescriptions,
    )
    HydraDivider()
    SettingsRow(
        icon = HydraIcons.Play,
        title = stringResource(R.string.settings_autoplay_trailers),
        subtitle = display.autoplayTrailers.label,
        onClick = { autoplayDialogOpen = true },
    )
    HydraDivider()
    SettingsRow(
        icon = HydraIcons.EyeOff,
        title = stringResource(R.string.settings_adult_games),
        subtitle = stringResource(if (showsAdultGames == true) R.string.settings_adult_games_shown else R.string.settings_adult_games_hidden),
        onClick = null,
        showChevron = false,
    )
    if (state.screenshotsEnabled) {
        HydraDivider()
        SettingsSwitchRow(
            icon = HydraIcons.Image,
            title = stringResource(R.string.settings_hide_community_screenshots),
            subtitle = stringResource(R.string.settings_hide_community_screenshots_subtitle),
            checked = display.hideCommunityScreenshots,
            onCheckedChange = viewModel::setHideCommunityScreenshots,
        )
    }

    if (autoplayDialogOpen) {
        val close = { autoplayDialogOpen = false }
        ChoiceDialog(
            title = stringResource(R.string.settings_autoplay_trailers),
            options = TrailerAutoplay.entries.map { it to it.label },
            current = display.autoplayTrailers,
            onSelect = {
                viewModel.setAutoplayTrailers(it)
                close()
            },
            onDismiss = close,
        )
    }
}

@Composable
private fun ClassicsRows(state: SettingsUiState.Success, viewModel: SettingsViewModel) {
    val display = state.display
    SettingsSwitchRow(
        icon = HydraIcons.Palette,
        title = stringResource(R.string.settings_hide_classics_bookmark),
        subtitle = stringResource(R.string.settings_hide_classics_bookmark_subtitle),
        checked = display.hideClassicsBookmark,
        onCheckedChange = viewModel::setHideClassicsBookmark,
    )
    HydraDivider()
    SettingsSwitchRow(
        icon = HydraIcons.Image,
        title = stringResource(R.string.settings_classics_hero_layout),
        subtitle = stringResource(R.string.settings_classics_hero_layout_subtitle),
        checked = display.classicsUseHeroLayout,
        onCheckedChange = viewModel::setClassicsUseHeroLayout,
    )
}

@Composable
private fun AppSection(state: SettingsUiState.Success, viewModel: SettingsViewModel) {
    val uriHandler = LocalUriHandler.current
    val badges by viewModel.badgeNames.collectAsStateWithLifecycle()
    Column {
        HydraCard(Modifier.fillMaxWidth()) {
            SettingsRow(
                icon = HydraIcons.Info,
                title = stringResource(R.string.settings_about),
                subtitle = stringResource(R.string.settings_version, state.settings.appVersion.replaceFirst('-', '\n')),
                trailingText = stringResource(R.string.settings_build, state.settings.appBuild),
                showChevron = false,
                onClick = null,
            )
            HydraDivider()
            SettingsSwitchRow(
                icon = HydraIcons.TrendingUp,
                title = stringResource(R.string.settings_usage_analytics),
                subtitle = stringResource(R.string.settings_usage_analytics_subtitle),
                checked = state.display.usageAnalytics,
                onCheckedChange = viewModel::setUsageAnalytics,
            )
            if (showsLanguageRow()) {
                val context = LocalContext.current
                val locales = LocalConfiguration.current.locales
                HydraDivider()
                SettingsRow(
                    icon = HydraIcons.Languages,
                    title = stringResource(R.string.settings_language),
                    trailingText = appLanguageName((0 until locales.size()).map(locales::get)),
                    trailingIcon = HydraIcons.ExternalLink,
                    onClick = { openAppLanguageSettings(context) },
                )
            }
        }
        SectionHeader(stringResource(R.string.settings_app_icon), Modifier.padding(top = 8.dp))
        AppIconGrid(
            current = state.display.appIcon,
            cloudMember = state.settings.cloud?.active == true,
            badges = badges,
            onPick = viewModel::setAppIcon,
            onLockedTap = viewModel::recheckAccess,
        )
        Text(
            stringResource(R.string.settings_app_icon_note),
            style = MaterialTheme.typography.bodySmall,
            color = HydraColors.Secondary,
            modifier = Modifier.padding(start = 16.dp, end = 16.dp, top = 12.dp, bottom = 20.dp),
        )
        HydraCard(Modifier.fillMaxWidth()) {
            SettingsRow(
                icon = HydraIcons.Lock,
                title = stringResource(R.string.settings_privacy_policy),
                trailingIcon = HydraIcons.ExternalLink,
                onClick = { runCatching { uriHandler.openUri(LegalLinks.privacyPolicy()) } },
            )
            HydraDivider()
            SettingsRow(
                icon = HydraIcons.Clipboard,
                title = stringResource(R.string.settings_terms_of_use),
                trailingIcon = HydraIcons.ExternalLink,
                onClick = { runCatching { uriHandler.openUri(LegalLinks.termsOfUse()) } },
            )
            HydraDivider()
            Text(
                stringResource(R.string.settings_trademark_notice),
                style = MaterialTheme.typography.bodySmall,
                color = HydraColors.Secondary,
                modifier = Modifier.padding(horizontal = 16.dp, vertical = 12.dp),
            )
        }
    }
}
