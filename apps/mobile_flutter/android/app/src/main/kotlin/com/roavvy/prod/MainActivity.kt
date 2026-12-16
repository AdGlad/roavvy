package com.roavvy.prod

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

// Android counterparts of the iOS platform channels in ios/Runner/*.swift.
// Each plugin lives in its own file and owns its channel names.
class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        PhotoScanPlugin.register(messenger, this)      // roavvy/photo_scan (+ /events)
        ThumbnailPlugin.register(messenger, this)      // roavvy/thumbnail
        HeroAnalysisPlugin.register(messenger, this)   // roavvy/hero_analysis
        LandmarkImagePlugin.register(messenger, this)  // roavvy/landmark_image
        AiTitlePlugin.register(messenger, this)        // roavvy/ai_title
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        PhotoScanPlugin.onRequestPermissionsResult(requestCode)
    }
}
