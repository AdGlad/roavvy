package com.roavvy.prod

import android.app.Activity
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/**
 * `roavvy/ai_title` — Android counterpart of ios/Runner/AiTitlePlugin.swift
 * (ADR-124, ADR-125).
 *
 * iOS uses Apple's on-device Foundation Models (iOS 26+). There is no
 * equivalent bundled with this app on Android and network calls are not
 * allowed, so `generateTitle` always answers exactly as iOS does when
 * `SystemLanguageModel.default.availability != .available`:
 *
 *   FlutterError(code: "AI_UNAVAILABLE", ...)
 *
 * IosOnDeviceTitleGenerator catches the PlatformException and uses its
 * rule-based fallback. Arguments (countryCodes, countryNames, regionNames)
 * are accepted but unused.
 */
object AiTitlePlugin {

    private const val CHANNEL = "roavvy/ai_title"

    @Suppress("UNUSED_PARAMETER")
    fun register(messenger: BinaryMessenger, activity: Activity) {
        MethodChannel(messenger, CHANNEL).setMethodCallHandler { call, result ->
            if (call.method != "generateTitle") {
                result.notImplemented()
                return@setMethodCallHandler
            }
            if (call.arguments !is Map<*, *>) {
                result.error("INVALID_ARGS", "Missing arguments", null)
                return@setMethodCallHandler
            }
            result.error(
                "AI_UNAVAILABLE",
                "On-device model not available: unsupported on Android",
                null,
            )
        }
    }
}
