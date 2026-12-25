package gg.hydralauncher.mobile.analytics

import android.content.Context
import com.google.firebase.FirebaseApp
import com.google.firebase.crashlytics.FirebaseCrashlytics
import dagger.hilt.android.qualifiers.ApplicationContext
import javax.inject.Inject
import javax.inject.Singleton

@Singleton
class CrashReports @Inject constructor(@ApplicationContext private val context: Context) {
    private val firebaseConfigured: Boolean get() = FirebaseApp.getApps(context).isNotEmpty()

    fun screen(name: String) {
        if (!firebaseConfigured) return
        FirebaseCrashlytics.getInstance().setCustomKey(SCREEN_KEY, name)
    }

    private companion object {
        const val SCREEN_KEY = "screen"
    }
}
