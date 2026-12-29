package gg.hydralauncher.mobile.core.data.util

import gg.hydralauncher.mobile.core.data.repository.AdultContentHiddenException
import java.net.HttpURLConnection.HTTP_NOT_FOUND
import retrofit2.HttpException

internal const val ADULT_CONTENT_HIDDEN = "game/adult-content-hidden"

val Throwable.isAdultContentHidden: Boolean
    get() = this is AdultContentHiddenException || (this is HttpException && code() == HTTP_NOT_FOUND && saysAdultContentHidden)

private val HttpException.saysAdultContentHidden: Boolean
    get() = runCatching { response()?.errorBody()?.source()?.peek()?.readUtf8() }.getOrNull().orEmpty().contains(ADULT_CONTENT_HIDDEN)
