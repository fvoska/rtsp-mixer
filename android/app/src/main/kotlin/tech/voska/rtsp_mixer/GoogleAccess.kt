package tech.voska.rtsp_mixer

import android.accounts.Account
import android.app.Activity
import android.content.Intent
import android.os.Build
import android.util.Log
import com.google.android.gms.auth.api.identity.AuthorizationRequest
import com.google.android.gms.auth.api.identity.AuthorizationResult
import com.google.android.gms.auth.api.identity.ClearTokenRequest
import com.google.android.gms.auth.api.identity.Identity
import com.google.android.gms.common.ConnectionResult
import com.google.android.gms.common.GoogleApiAvailability
import com.google.android.gms.common.api.ApiException
import com.google.android.gms.common.api.CommonStatusCodes
import com.google.android.gms.common.api.Scope
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.lang.ref.WeakReference

/**
 * Lets the app into its own hidden folder in the person's Google Drive, for
 * the backup of settings. The error codes are the names of `AccessTrouble` in
 * google_access.dart.
 *
 * Nothing here may throw: a missing backup is a pity, a crash ends the audio.
 */
internal class GoogleAccess(activity: RoomtoneActivity) : MethodChannel.MethodCallHandler {
    private val context = activity.applicationContext

    /** The engine, and this with it, can outlive the activity. */
    private val screen = WeakReference(activity)

    /** Waits for the person. */
    private var asking: MethodChannel.Result? = null

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        try {
            when (call.method) {
                "authorize" -> authorize(
                    call.argument<String>("scope")!!,
                    call.argument<Boolean>("ask") == true,
                    call.argument<String>("account"),
                    result,
                )
                "drop" -> Identity.getAuthorizationClient(context)
                    .clearToken(
                        ClearTokenRequest.builder()
                            .setToken(call.argument<String>("token")!!).build(),
                    )
                    .addOnCompleteListener { result.success(null) }
                "cancel" -> {
                    detach()
                    result.success(null)
                }
                "deviceName" -> result.success(deviceName())
                else -> result.notImplemented()
            }
        } catch (e: Exception) {
            result.error("failed", e.message, null)
        }
    }

    private fun authorize(
        scope: String,
        ask: Boolean,
        account: String?,
        result: MethodChannel.Result,
    ) {
        val google = GoogleApiAvailability.getInstance().isGooglePlayServicesAvailable(context)
        if (google != ConnectionResult.SUCCESS) {
            result.error("noGoogle", "Play services: $google", null)
            return
        }
        val request = AuthorizationRequest.builder().setRequestedScopes(listOf(Scope(scope)))
        if (ask) request.setPrompt(AuthorizationRequest.Prompt.SELECT_ACCOUNT)
        if (account != null) request.setAccount(Account(account, "com.google"))
        Identity.getAuthorizationClient(context).authorize(request.build())
            .addOnSuccessListener { found ->
                val sheet = found.pendingIntent
                when {
                    !found.hasResolution() || sheet == null -> answer(result, found, scope)
                    !ask -> result.error("signInNeeded", null, null)
                    else -> try {
                        val activity = screen.get() ?: throw IllegalStateException("no activity")
                        // Only the latest question counts.
                        asking?.error("cancelled", null, null)
                        asking = result
                        activity.goElsewhere()
                        activity.startIntentSenderForResult(
                            sheet.intentSender, REQUEST, null, 0, 0, 0, null,
                        )
                    } catch (e: Exception) {
                        asking = null
                        result.error("failed", e.message, null)
                    }
                }
            }
            .addOnFailureListener { fail(result, it) }
    }

    /** True when it was meant for this. */
    fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        if (requestCode != REQUEST) return false
        val result = asking ?: return true
        asking = null
        try {
            if (resultCode != Activity.RESULT_OK || data == null) {
                result.error("cancelled", null, null)
            } else {
                answer(
                    result,
                    Identity.getAuthorizationClient(context).getAuthorizationResultFromIntent(data),
                    null,
                )
            }
        } catch (e: Exception) {
            fail(result, e)
        }
        return true
    }

    /** The activity goes away, or the person waited long enough. */
    fun detach() {
        asking?.error("cancelled", null, null)
        asking = null
    }

    private fun answer(result: MethodChannel.Result, found: AuthorizationResult, scope: String?) {
        val token = found.accessToken
        when {
            token == null -> result.error("notAllowed", null, null)
            scope != null && !found.grantedScopes.contains(scope) ->
                result.error("notAllowed", null, null)
            else -> result.success(token)
        }
    }

    private fun fail(result: MethodChannel.Result, e: Exception) {
        Log.w("GoogleAccess", "no access", e)
        val code = when ((e as? ApiException)?.statusCode) {
            CommonStatusCodes.CANCELED -> "cancelled"
            CommonStatusCodes.NETWORK_ERROR -> "offline"
            CommonStatusCodes.SIGN_IN_REQUIRED, CommonStatusCodes.INVALID_ACCOUNT -> "signInNeeded"
            else -> "failed"
        }
        result.error(code, e.message, null)
    }

    private fun deviceName(): String {
        val maker = Build.MANUFACTURER.replaceFirstChar { it.uppercase() }
        return if (Build.MODEL.startsWith(maker, ignoreCase = true)) Build.MODEL
        else "$maker ${Build.MODEL}"
    }

    companion object {
        /** Unlike any the plugins use. */
        private const val REQUEST = 47120

        fun attach(activity: RoomtoneActivity, messenger: BinaryMessenger): GoogleAccess =
            GoogleAccess(activity).also {
                MethodChannel(messenger, "tech.voska.rtsp_mixer/google").setMethodCallHandler(it)
            }
    }
}
