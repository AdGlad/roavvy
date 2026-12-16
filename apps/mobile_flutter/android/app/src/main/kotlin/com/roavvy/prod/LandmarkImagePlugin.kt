package com.roavvy.prod

import android.app.Activity
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/**
 * `roavvy/landmark_image` — Android counterpart of
 * ios/Runner/LandmarkImagePlugin.swift (M116).
 *
 * iOS presents Apple Intelligence Image Playground (iOS 18.1+), which has no
 * Android equivalent that runs on-device without network. This plugin
 * therefore reports exactly what iOS reports on a device where Image
 * Playground is unavailable:
 *
 *   isAvailable()                                  -> false
 *   generateLandmarkIcon({countryName, ...})       -> FlutterError UNAVAILABLE
 *   generateLandmarkCollage({descriptions: [...]}) -> FlutterError UNAVAILABLE
 *
 * Argument validation (INVALID_ARGS) matches iOS. LandmarkImageService maps
 * any PlatformException to null, so cards fall back to the procedural
 * landmark painter.
 */
object LandmarkImagePlugin {

    private const val CHANNEL = "roavvy/landmark_image"
    private const val UNAVAILABLE_MESSAGE =
        "Image Playground is not available on this device or OS version"

    @Suppress("UNUSED_PARAMETER")
    fun register(messenger: BinaryMessenger, activity: Activity) {
        MethodChannel(messenger, CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "isAvailable" -> result.success(false)

                "generateLandmarkIcon" -> {
                    if (call.argument<String>("countryName") == null) {
                        result.error("INVALID_ARGS", "generateLandmarkIcon requires countryName", null)
                    } else {
                        result.error("UNAVAILABLE", UNAVAILABLE_MESSAGE, null)
                    }
                }

                "generateLandmarkCollage" -> {
                    val descriptions = call.argument<List<Any?>>("descriptions")
                        ?.filterIsInstance<String>()
                    if (descriptions.isNullOrEmpty()) {
                        result.error(
                            "INVALID_ARGS",
                            "generateLandmarkCollage requires non-empty descriptions array",
                            null,
                        )
                    } else {
                        result.error("UNAVAILABLE", UNAVAILABLE_MESSAGE, null)
                    }
                }

                else -> result.notImplemented()
            }
        }
    }
}
