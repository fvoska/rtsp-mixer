package tech.voska.rtsp_mixer

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.media.AudioDeviceCallback
import android.media.AudioDeviceInfo
import android.media.AudioManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.util.Log
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

/**
 * Tells Dart how far up the media volume of the phone is, from 0 to 1: the
 * rooms can be at 100 % and nobody hears them. Never changes it.
 *
 * Nothing here may throw: a missing warning is a pity, a crash ends the audio.
 */
internal class MediaVolume private constructor(private val context: Context) :
    EventChannel.StreamHandler {
    private val audio = context.getSystemService(Context.AUDIO_SERVICE) as? AudioManager
    private var events: EventChannel.EventSink? = null

    private val changed = object : BroadcastReceiver() {
        override fun onReceive(context: Context?, intent: Intent?) = send()
    }

    // Every output has a volume of its own.
    private val moved = object : AudioDeviceCallback() {
        override fun onAudioDevicesAdded(added: Array<out AudioDeviceInfo>?) = send()
        override fun onAudioDevicesRemoved(removed: Array<out AudioDeviceInfo>?) = send()
    }

    private fun send() {
        try {
            events?.success(read())
        } catch (e: Exception) {
            Log.w(TAG, "send failed", e)
        }
    }

    /** Null where there is none, as on a television with a fixed volume. */
    private fun read(): Double? = try {
        val manager = audio
        if (manager == null || manager.isVolumeFixed) {
            null
        } else if (manager.isStreamMute(STREAM)) {
            0.0
        } else {
            val least =
                if (Build.VERSION.SDK_INT >= 28) manager.getStreamMinVolume(STREAM) else 0
            val most = manager.getStreamMaxVolume(STREAM)
            if (most <= least) null
            else (manager.getStreamVolume(STREAM) - least).toDouble() / (most - least)
        }
    } catch (e: Exception) {
        Log.w(TAG, "read failed", e)
        null
    }

    override fun onListen(arguments: Any?, sink: EventChannel.EventSink?) {
        events = sink
        try {
            val filter = IntentFilter().apply {
                addAction("android.media.VOLUME_CHANGED_ACTION")
                addAction("android.media.STREAM_MUTE_CHANGED_ACTION")
            }
            // Only the system sends these.
            if (Build.VERSION.SDK_INT >= 33) {
                context.registerReceiver(changed, filter, Context.RECEIVER_NOT_EXPORTED)
            } else {
                context.registerReceiver(changed, filter)
            }
            audio?.registerAudioDeviceCallback(moved, Handler(Looper.getMainLooper()))
        } catch (e: Exception) {
            Log.w(TAG, "cannot follow the volume", e)
        }
        send()
    }

    override fun onCancel(arguments: Any?) {
        events = null
        try {
            audio?.unregisterAudioDeviceCallback(moved)
            context.unregisterReceiver(changed)
        } catch (e: Exception) {
            Log.w(TAG, "cannot stop following the volume", e)
        }
    }

    companion object {
        private const val TAG = "MediaVolume"
        private const val STREAM = AudioManager.STREAM_MUSIC
        private const val CHANNEL = "tech.voska.rtsp_mixer/volume"

        fun attach(context: Context, messenger: BinaryMessenger) {
            try {
                val volume = MediaVolume(context.applicationContext)
                EventChannel(messenger, "$CHANNEL/changes").setStreamHandler(volume)
                MethodChannel(messenger, CHANNEL).setMethodCallHandler { call, result ->
                    when (call.method) {
                        "read" -> result.success(volume.read())
                        // The slider of the phone itself; the person moves it.
                        "show" -> {
                            try {
                                volume.audio?.adjustStreamVolume(
                                    STREAM,
                                    AudioManager.ADJUST_SAME,
                                    AudioManager.FLAG_SHOW_UI,
                                )
                            } catch (e: Exception) {
                                Log.w(TAG, "show failed", e)
                            }
                            result.success(null)
                        }
                        else -> result.notImplemented()
                    }
                }
            } catch (e: Exception) {
                Log.w(TAG, "attach failed", e)
            }
        }
    }
}
