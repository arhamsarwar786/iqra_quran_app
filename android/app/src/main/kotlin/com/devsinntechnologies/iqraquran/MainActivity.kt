package com.devsinntechnologies.iqraquran

import android.content.Intent
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

// Shares its FlutterEngine with the recitation media service, so playback
// controls from the notification and lock screen reach the running app.
class MainActivity: AudioServiceActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, VerseVideoEncoder.CHANNEL)
        channel.setMethodCallHandler(VerseVideoEncoder(channel))
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, QiblaSensors.CHANNEL)
            .setMethodCallHandler(QiblaSensors(applicationContext))
        FloatingRecitationBubble.attach(
            this,
            MethodChannel(flutterEngine.dartExecutor.binaryMessenger, FloatingRecitationBubble.CHANNEL),
        )
        // Phone ⇄ watch sync (wear/SYNC.md).
        intent?.getStringExtra(WearSync.EXTRA_OPEN_AYAH)?.let { WearSync.pendingAyah = it }
        WearSync.attach(applicationContext, flutterEngine)
    }

    // A verse sent from the watch while the app was already open.
    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        val ayah = intent.getStringExtra(WearSync.EXTRA_OPEN_AYAH) ?: return
        if (WearSync.active != null) {
            WearSync.appVisible = true
            WearSync.openAyah(applicationContext, ayah)
        } else {
            WearSync.pendingAyah = ayah
        }
    }

    // The floating logo shows over other apps only while this app is not
    // on screen; inside the app, Flutter draws its own.
    override fun onStart() {
        super.onStart()
        FloatingRecitationBubble.setAppVisible(true)
        WearSync.appVisible = true
    }

    override fun onStop() {
        super.onStop()
        if (!isChangingConfigurations) {
            FloatingRecitationBubble.setAppVisible(false)
            WearSync.appVisible = false
        }
    }
}
