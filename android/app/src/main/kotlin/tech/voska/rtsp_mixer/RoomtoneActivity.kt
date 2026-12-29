package tech.voska.rtsp_mixer

import android.content.Intent
import android.os.Bundle
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine

/**
 * The app's only activity. Launchers start it through one of two aliases in the
 * manifest, one per look; [LookSwitch] decides which of them is enabled.
 */
class RoomtoneActivity : AudioServiceActivity() {
    /** The app itself opened a browser or a settings page: the person comes back. */
    private var openedElsewhere = false
    private var google: GoogleAccess? = null

    /** A page of somebody else comes up and leads back here. */
    internal fun goElsewhere() {
        openedElsewhere = true
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        LookSwitch.attach(this, flutterEngine.dartExecutor.binaryMessenger)
        CutOut.attach(this, flutterEngine.dartExecutor.binaryMessenger)
        MediaVolume.attach(this, flutterEngine.dartExecutor.binaryMessenger)
        google = GoogleAccess.attach(this, flutterEngine.dartExecutor.binaryMessenger)
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (google?.onActivityResult(requestCode, resultCode, data) != true) {
            super.onActivityResult(requestCode, resultCode, data)
        }
    }

    override fun onDestroy() {
        google?.detach()
        super.onDestroy()
    }

    // Every startActivity call ends up here.
    override fun startActivityForResult(intent: Intent, requestCode: Int, options: Bundle?) {
        openedElsewhere = true
        super.startActivityForResult(intent, requestCode, options)
    }

    override fun onResume() {
        super.onResume()
        openedElsewhere = false
    }

    override fun onStop() {
        super.onStop()
        if (!isChangingConfigurations && !openedElsewhere) LookSwitch.applyIcon(this)
    }
}
