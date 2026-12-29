package tech.voska.rtsp_mixer

import android.app.Activity
import android.content.ComponentName
import android.content.Context
import android.content.SharedPreferences
import android.content.pm.PackageManager
import android.content.res.Resources
import android.os.Build
import android.os.PowerManager
import android.util.Log
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.lang.ref.WeakReference

/**
 * Makes the launcher icon and the splash follow the look the person picked.
 *
 * Belongs to the process, not to the activity: the Flutter engine and a session
 * outlive the activity, and what Dart says in between must not get lost.
 *
 * Nothing here may throw. A wrong icon is a blemish, a crash ends the audio.
 */
internal object LookSwitch : MethodChannel.MethodCallHandler {
    private const val TAG = "LookSwitch"
    private const val CHANNEL = "tech.voska.rtsp_mixer/look"
    private const val PREFS = "look_switch"
    private const val KEY_PLAIN = "plain"

    // Alias names from the manifest. Not derived from the application id.
    private const val PLAYFUL_ALIAS = "tech.voska.rtsp_mixer.MainActivity"
    private const val PLAIN_ALIAS = "tech.voska.rtsp_mixer.PlainLauncher"

    private var activity = WeakReference<Activity>(null)
    private var prefs: SharedPreferences? = null

    /** Listening or microphone mode. True until Dart has said otherwise. */
    private var busy = true

    /** The splash this process has told the system, null for none yet. */
    private var splashIsPlain: Boolean? = null

    fun attach(activity: Activity, messenger: BinaryMessenger) {
        try {
            this.activity = WeakReference(activity)
            prefs = activity.applicationContext.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            MethodChannel(messenger, CHANNEL).setMethodCallHandler(this)
            applySplash()
        } catch (e: Exception) {
            Log.w(TAG, "attach failed", e)
        }
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        if (call.method != "update") {
            result.notImplemented()
            return
        }
        try {
            busy = call.argument<Boolean>("busy") ?: true
            // Without matching, the app wears the default: Playful.
            val plain = call.argument<Boolean>("match") == true &&
                call.argument<String>("look") == "plain"
            prefs?.edit()?.putBoolean(KEY_PLAIN, plain)?.apply()
            applySplash()
            result.success(null)
        } catch (e: Exception) {
            Log.w(TAG, "update failed", e)
            result.error("look", e.message, null)
        }
    }

    /**
     * Switches the launcher icon if it differs from the wish.
     *
     * Call it only when the app has gone to the background: disabling the alias
     * the app was started from can close its task. For the same reason it does
     * nothing while busy, or when only the screen went off.
     */
    fun applyIcon(context: Context) {
        try {
            val power = context.getSystemService(Context.POWER_SERVICE) as PowerManager
            if (busy || !power.isInteractive) return
            val plain = wantsPlain()
            val wanted = ComponentName(context, if (plain) PLAIN_ALIAS else PLAYFUL_ALIAS)
            val other = ComponentName(context, if (plain) PLAYFUL_ALIAS else PLAIN_ALIAS)
            val pm = context.packageManager
            // On before off: with no launcher enabled the app could not be opened,
            // and notifications would have nothing to open.
            if (!isEnabled(pm, wanted)) {
                setState(pm, wanted, PackageManager.COMPONENT_ENABLED_STATE_ENABLED)
            }
            if (isEnabled(pm, other)) {
                setState(pm, other, PackageManager.COMPONENT_ENABLED_STATE_DISABLED)
                Log.i(TAG, "launcher icon is now ${if (plain) "plain" else "playful"}")
            }
        } catch (e: Exception) {
            Log.w(TAG, "switching the launcher icon failed", e)
        }
    }

    /**
     * Tells the system which splash to show next time. Android 12+ only; the
     * system remembers it. Older versions always show the Playful splash.
     */
    private fun applySplash() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) return
        val activity = activity.get() ?: return
        val plain = wantsPlain()
        if (splashIsPlain == plain) return
        // ID_NULL is the theme from the manifest, the Playful one.
        activity.splashScreen.setSplashScreenTheme(
            if (plain) R.style.PlainLaunchTheme else Resources.ID_NULL,
        )
        splashIsPlain = plain
    }

    private fun wantsPlain(): Boolean = prefs?.getBoolean(KEY_PLAIN, false) ?: false

    private fun isEnabled(pm: PackageManager, alias: ComponentName): Boolean =
        when (pm.getComponentEnabledSetting(alias)) {
            PackageManager.COMPONENT_ENABLED_STATE_ENABLED -> true
            // As the manifest says.
            PackageManager.COMPONENT_ENABLED_STATE_DEFAULT -> alias.className == PLAYFUL_ALIAS
            else -> false
        }

    private fun setState(pm: PackageManager, alias: ComponentName, state: Int) =
        pm.setComponentEnabledSetting(alias, state, PackageManager.DONT_KILL_APP)
}
