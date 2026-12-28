package tech.voska.rtsp_mixer

import android.content.Context
import android.graphics.Bitmap
import android.os.Handler
import android.os.Looper
import com.google.android.gms.common.moduleinstall.InstallStatusListener
import com.google.android.gms.common.moduleinstall.ModuleInstall
import com.google.android.gms.common.moduleinstall.ModuleInstallRequest
import com.google.android.gms.common.moduleinstall.ModuleInstallStatusUpdate.InstallState
import com.google.mlkit.vision.common.InputImage
import com.google.mlkit.vision.segmentation.subject.SubjectSegmentation
import com.google.mlkit.vision.segmentation.subject.SubjectSegmenter
import com.google.mlkit.vision.segmentation.subject.SubjectSegmenterOptions
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.nio.ByteBuffer
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors

/**
 * Finds what is in front in a picture, on the phone itself. The model comes
 * from Google Play services the first time; a phone without them gets an error
 * and the app does without.
 */
class CutOut private constructor(private val context: Context) {
    private val main = Handler(Looper.getMainLooper())
    private val worker: ExecutorService = Executors.newSingleThreadExecutor()

    private fun find(rgba: ByteArray, width: Int, height: Int, result: MethodChannel.Result) {
        var segmenter: SubjectSegmenter? = null
        var answered = false
        // Once, and on the main thread, whoever comes first.
        fun answer(mask: ByteArray?, error: Exception?) = main.post {
            if (!answered) {
                answered = true
                segmenter?.close()
                if (mask != null) result.success(mask)
                else result.error("cutout", error?.message ?: "nothing found", null)
            }
        }
        try {
            val bitmap = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
            bitmap.copyPixelsFromBuffer(ByteBuffer.wrap(rgba))
            val client = SubjectSegmentation.getClient(
                SubjectSegmenterOptions.Builder().enableForegroundConfidenceMask().build(),
            )
            segmenter = client
            fun segment() {
                client.process(InputImage.fromBitmap(bitmap, 0))
                    .addOnSuccessListener(worker) { found ->
                        val sure = found.foregroundConfidenceMask
                        if (sure == null || sure.remaining() < width * height) {
                            answer(null, null)
                        } else {
                            answer(
                                ByteArray(width * height) {
                                    (sure.get().coerceIn(0f, 1f) * 255).toInt().toByte()
                                },
                                null,
                            )
                        }
                    }
                    .addOnFailureListener(worker) { answer(null, it) }
            }

            val modules = ModuleInstall.getClient(context)
            val listener = object : InstallStatusListener {
                override fun onInstallStatusUpdated(
                    update: com.google.android.gms.common.moduleinstall.ModuleInstallStatusUpdate,
                ) {
                    when (update.installState) {
                        InstallState.STATE_COMPLETED -> segment()
                        InstallState.STATE_FAILED, InstallState.STATE_CANCELED ->
                            answer(null, Exception("the model could not be loaded"))
                        else -> return
                    }
                    modules.unregisterListener(this)
                }
            }
            modules.installModules(
                ModuleInstallRequest.newBuilder().addApi(client).setListener(listener).build(),
            )
                .addOnSuccessListener { if (it.areModulesAlreadyInstalled()) segment() }
                .addOnFailureListener { answer(null, it) }
        } catch (e: Exception) {
            answer(null, e)
        }
    }

    companion object {
        fun attach(context: Context, messenger: BinaryMessenger) {
            val cutOut = CutOut(context.applicationContext)
            MethodChannel(messenger, "tech.voska.rtsp_mixer/cutout")
                .setMethodCallHandler { call, result ->
                    val rgba = call.argument<ByteArray>("rgba")
                    val width = call.argument<Int>("width") ?: 0
                    val height = call.argument<Int>("height") ?: 0
                    when {
                        call.method != "mask" -> result.notImplemented()
                        rgba == null || width < 1 || height < 1 ||
                            rgba.size != width * height * 4 ->
                            result.error("cutout", "not a picture", null)
                        else -> cutOut.find(rgba, width, height, result)
                    }
                }
        }
    }
}
