package tech.voska.rtsp_mixer

import android.content.Context
import android.net.wifi.WifiManager
import android.util.Log
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/**
 * How well this phone hears its WiFi, for the log of a session: a gap in the
 * sound with a weak signal, or as the phone moves to another access point, is
 * another matter than one with a strong signal.
 *
 * Neither the name of the network nor its address is read: that would need the
 * permission for the location. Nothing here may throw.
 */
internal object WifiSignal {
    private const val TAG = "WifiSignal"
    private const val CHANNEL = "tech.voska.rtsp_mixer/wifi"

    @Suppress("DEPRECATION") // Its successor only reports changes.
    private fun read(context: Context): Map<String, Int>? = try {
        val wifi = context.getSystemService(Context.WIFI_SERVICE) as? WifiManager
        val info = wifi?.connectionInfo
        if (info == null || info.networkId == -1 && info.linkSpeed <= 0) {
            null
        } else {
            mapOf(
                "rssi" to info.rssi,
                "frequency" to info.frequency,
                "speed" to info.linkSpeed,
            )
        }
    } catch (e: Exception) {
        Log.w(TAG, "read failed", e)
        null
    }

    fun attach(context: Context, messenger: BinaryMessenger) {
        try {
            val app = context.applicationContext
            MethodChannel(messenger, CHANNEL).setMethodCallHandler { call, result ->
                if (call.method == "read") result.success(read(app))
                else result.notImplemented()
            }
        } catch (e: Exception) {
            Log.w(TAG, "attach failed", e)
        }
    }
}
