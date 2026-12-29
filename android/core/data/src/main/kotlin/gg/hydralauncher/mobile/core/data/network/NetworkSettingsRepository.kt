package gg.hydralauncher.mobile.core.data.network

import android.content.Context
import androidx.core.content.pm.PackageInfoCompat
import dagger.hilt.android.qualifiers.ApplicationContext
import gg.hydralauncher.mobile.core.data.repository.SettingsRepository
import gg.hydralauncher.mobile.core.model.BlockedUser
import gg.hydralauncher.mobile.core.model.CommentsPolicy
import gg.hydralauncher.mobile.core.model.ProfileVisibility
import gg.hydralauncher.mobile.core.model.UserSettings
import gg.hydralauncher.mobile.core.model.UserSummary
import gg.hydralauncher.mobile.core.network.HydraApi
import gg.hydralauncher.mobile.core.network.model.MeDto
import gg.hydralauncher.mobile.core.network.model.UpdateProfileRequestDto
import javax.inject.Inject
import javax.inject.Singleton
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.combine

/** Profile visibility and Hydra Cloud from your account. */
@Singleton
internal class NetworkSettingsRepository @Inject constructor(
    @ApplicationContext private val context: Context,
    private val api: HydraApi,
    private val account: AccountRepository,
    featureFlags: FeatureFlags,
) : SettingsRepository {

    private val packageInfo by lazy {
        runCatching { context.packageManager.getPackageInfo(context.packageName, 0) }.getOrNull()
    }

    private val appBuild: Int
        get() = packageInfo?.let { PackageInfoCompat.getLongVersionCode(it).toInt() } ?: UNKNOWN_APP_BUILD

    override val settings: Flow<UserSettings> = combine(account.me, featureFlags.enabled) { me, enabled ->
        val screenshots = FeatureFlags.SCREENSHOTS in enabled
        UserSettings(
            profileVisibility = visibilityOf(me?.profileVisibility),
            appVersion = packageInfo?.versionName.orEmpty(),
            appBuild = appBuild,
            cloud = me?.cloudSubscription(),
            souvenirsVisibility = me?.souvenirsVisibility?.let(::visibilityOf),
            screenshotsVisibility = me?.screenshotsVisibility?.takeIf { screenshots }?.let(::visibilityOf),
            screenshotCommentsPolicy = me?.screenshotCommentsPolicy
                ?.takeIf { screenshots && FeatureFlags.SCREENSHOT_COMMENTS in enabled }
                ?.let(::commentsPolicyOf),
            allowCloudGifts = me?.allowCloudGifts ?: true,
            username = me?.username?.takeIf { it.isNotBlank() },
            email = me?.email?.takeIf { it.isNotBlank() },
        )
    }

    override val showsAdultGames: StateFlow<Boolean?> = account.showsAdultGames

    override suspend fun refreshAccount() {
        account.refresh()
    }

    override suspend fun setProfileVisibility(visibility: ProfileVisibility): Boolean {
        val previous = account.me.value?.profileVisibility ?: return false
        return save(UpdateProfileRequestDto(profileVisibility = visibility.apiValue)) { me, saved ->
            me.copy(profileVisibility = if (saved) visibility.apiValue else previous)
        }
    }

    override suspend fun setSouvenirsVisibility(visibility: ProfileVisibility): Boolean =
        account.me.value?.souvenirsVisibility.let { previous ->
            save(UpdateProfileRequestDto(souvenirsVisibility = visibility.apiValue)) { me, saved ->
                me.copy(souvenirsVisibility = if (saved) visibility.apiValue else previous)
            }
        }

    override suspend fun setScreenshotsVisibility(visibility: ProfileVisibility): Boolean =
        account.me.value?.screenshotsVisibility.let { previous ->
            save(UpdateProfileRequestDto(screenshotsVisibility = visibility.apiValue)) { me, saved ->
                me.copy(screenshotsVisibility = if (saved) visibility.apiValue else previous)
            }
        }

    override suspend fun setScreenshotCommentsPolicy(policy: CommentsPolicy): Boolean =
        account.me.value?.screenshotCommentsPolicy.let { previous ->
            save(UpdateProfileRequestDto(screenshotCommentsPolicy = policy.apiValue)) { me, saved ->
                me.copy(screenshotCommentsPolicy = if (saved) policy.apiValue else previous)
            }
        }

    override suspend fun setAllowCloudGifts(allow: Boolean): Boolean =
        account.me.value?.allowCloudGifts.let { previous ->
            save(UpdateProfileRequestDto(allowCloudGifts = allow)) { me, saved ->
                me.copy(allowCloudGifts = if (saved) allow else previous)
            }
        }

    override suspend fun blockedUsers(): List<BlockedUser> {
        val blocked = mutableListOf<BlockedUser>()
        do {
            val page = api.blocks(take = BLOCKS_PAGE_SIZE, skip = blocked.size)
            blocked += page.blocks.map {
                BlockedUser(
                    user = UserSummary(it.id, it.displayName, it.profileImageUrl, isCloudSubscriber = false),
                    blockedAt = it.createdAt?.let(::parseInstant) ?: 0L,
                )
            }
        } while (page.blocks.isNotEmpty() && blocked.size < page.totalBlocks)
        return blocked.sortedByDescending { it.blockedAt }
    }

    override suspend fun unblock(userId: String): Boolean = attempt { api.unblockUser(userId) } != null

    private suspend fun save(request: UpdateProfileRequestDto, apply: (me: MeDto, saved: Boolean) -> MeDto): Boolean {
        if (account.me.value == null) return false
        account.update { apply(it, true) }
        val saved = attempt { api.updateProfile(request) } != null
        if (!saved) account.update { apply(it, false) }
        return saved
    }

    private companion object {
        const val BLOCKS_PAGE_SIZE = 100
        const val UNKNOWN_APP_BUILD = 0
    }
}
