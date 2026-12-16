package com.roavvy.prod

import android.Manifest
import android.app.Activity
import android.app.Application
import android.content.ContentUris
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.database.Cursor
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.provider.MediaStore
import android.provider.Settings
import androidx.exifinterface.media.ExifInterface
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Date
import java.util.Locale
import java.util.TimeZone
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicBoolean

/**
 * Android counterpart of the PhotoScan section of ios/Runner/AppDelegate.swift.
 *
 * Channels
 *  - MethodChannel `roavvy/photo_scan`
 *      requestPermission                → Int (iOS PHAuthorizationStatus raw value)
 *      openSettings                     → null (opens this app's system settings page)
 *      refreshMemoryPulseNotifications  → null (no-op, as on iOS)
 *  - EventChannel `roavvy/photo_scan/events` (args: {limit: Int, sinceDate: String?})
 *      {type: "started", estimatedTotal: Int}
 *      {type: "batch", photos: [{lat, lng, assetId, capturedAt?}]}   (50 per batch)
 *      {type: "done", inspected: Int, withLocation: Int}  then end-of-stream
 *      error PERMISSION_DENIED when photo access is not granted.
 *
 * ASSET IDENTIFIER CHOICE
 *  `assetId` is the full MediaStore content URI string of the image, e.g.
 *  `content://media/external/images/media/1234`. It is self-describing (carries the
 *  volume + collection), resolvable by any plugin with `Uri.parse(assetId)` and
 *  `ContentResolver`, and is the Android analogue of PHAsset.localIdentifier (opaque,
 *  on-device only, never sent to a server — ADR-060). Use [PhotoScanPlugin.resolveAssetUri]
 *  in other plugins: it also accepts a bare numeric `_ID` for robustness.
 *
 * Permission status mapping (Dart PhotoPermissionStatus raw values)
 *  0 notDetermined – never asked
 *  2 denied        – asked before, nothing granted (Android re-prompt is suppressed to
 *                    match iOS one-shot semantics; Dart then sends the user to Settings)
 *  3 authorized    – READ_MEDIA_IMAGES (33+) / READ_EXTERNAL_STORAGE (<=32)
 *  4 limited       – only READ_MEDIA_VISUAL_USER_SELECTED (34+ partial access)
 *  (1 restricted is never returned on Android.)
 *
 * GPS: on Android 10+ MediaStore redacts EXIF location unless ACCESS_MEDIA_LOCATION is
 * granted and the original is opened via MediaStore.setRequireOriginal(uri).
 */
object PhotoScanPlugin {

    private const val METHOD_CHANNEL = "roavvy/photo_scan"
    private const val EVENT_CHANNEL = "roavvy/photo_scan/events"
    private const val BATCH_SIZE = 50
    private const val DEFAULT_LIMIT = 2000
    private const val PERMISSION_REQUEST_CODE = 0x5C4A
    private const val PREFS = "roavvy_photo_scan"
    private const val PREF_REQUESTED = "permission_requested"
    private const val PREF_MEDIA_LOCATION_REQUESTED = "media_location_requested"

    // iOS PHAuthorizationStatus raw values.
    private const val STATUS_NOT_DETERMINED = 0
    private const val STATUS_DENIED = 2
    private const val STATUS_AUTHORIZED = 3
    private const val STATUS_LIMITED = 4

    private val mainHandler = Handler(Looper.getMainLooper())
    private val scanExecutor: ExecutorService = Executors.newSingleThreadExecutor { r ->
        Thread(r, "roavvy-photo-scan").apply { priority = Thread.NORM_PRIORITY - 1 }
    }

    private var activity: Activity? = null
    private var appContext: Context? = null

    /** Cancellation token of the scan currently streaming (one per onListen). */
    private var currentScanCancelled: AtomicBoolean? = null

    /** Pending requestPermission results (concurrent calls share one system dialog). */
    private val pendingPermissionResults = mutableListOf<MethodChannel.Result>()
    private var lifecycleCallbacks: Application.ActivityLifecycleCallbacks? = null

    fun register(messenger: BinaryMessenger, activity: Activity) {
        this.activity = activity
        this.appContext = activity.applicationContext

        MethodChannel(messenger, METHOD_CHANNEL).setMethodCallHandler { call, result ->
            handleMethodCall(call, result)
        }
        EventChannel(messenger, EVENT_CHANNEL).setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
                val args = arguments as? Map<*, *>
                val limit = (args?.get("limit") as? Number)?.toInt() ?: DEFAULT_LIMIT
                val sinceMillis = (args?.get("sinceDate") as? String)?.let { parseIso8601Millis(it) }
                startScan(limit, sinceMillis, events)
            }

            override fun onCancel(arguments: Any?) {
                currentScanCancelled?.set(true)
                currentScanCancelled = null
            }
        })
    }

    /**
     * Resolves an `assetId` produced by this plugin back to a MediaStore content URI.
     * Accepts the content URI string (canonical) or a bare numeric `_ID`.
     */
    fun resolveAssetUri(assetId: String): Uri? {
        if (assetId.startsWith("content://")) return Uri.parse(assetId)
        val id = assetId.toLongOrNull() ?: return null
        return ContentUris.withAppendedId(imagesCollection(), id)
    }

    /**
     * Optional: MainActivity may forward `onRequestPermissionsResult` here for an
     * immediate answer. Without forwarding, the result is still delivered when the
     * activity resumes after the system permission UI closes.
     */
    fun onRequestPermissionsResult(requestCode: Int): Boolean {
        if (requestCode != PERMISSION_REQUEST_CODE) return false
        resolvePendingPermission()
        return true
    }

    // ── Method channel ──────────────────────────────────────────────────────────

    private fun handleMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "requestPermission" -> requestPermission(result)
            "openSettings" -> openSettings(result)
            // iOS: invoked natively → Dart by BGAppRefreshTask; a Dart → native call is a no-op.
            "refreshMemoryPulseNotifications" -> result.success(null)
            else -> result.notImplemented()
        }
    }

    private fun openSettings(result: MethodChannel.Result) {
        val ctx = activity ?: appContext
        if (ctx == null) {
            result.success(null)
            return
        }
        try {
            val intent = Intent(
                Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                Uri.fromParts("package", ctx.packageName, null),
            )
            if (ctx !is Activity) intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            ctx.startActivity(intent)
        } catch (_: Exception) {
            // Mirror iOS: openSettings never fails from Dart's point of view.
        }
        result.success(null)
    }

    // ── Permission ──────────────────────────────────────────────────────────────

    private fun readPermissions(): List<String> = when {
        Build.VERSION.SDK_INT >= 34 -> listOf(
            Manifest.permission.READ_MEDIA_IMAGES,
            Manifest.permission.READ_MEDIA_VISUAL_USER_SELECTED,
        )
        Build.VERSION.SDK_INT >= 33 -> listOf(Manifest.permission.READ_MEDIA_IMAGES)
        else -> listOf(Manifest.permission.READ_EXTERNAL_STORAGE)
    }

    private fun permissionsToRequest(): Array<String> {
        val list = readPermissions().toMutableList()
        if (Build.VERSION.SDK_INT >= 29) list += Manifest.permission.ACCESS_MEDIA_LOCATION
        return list.toTypedArray()
    }

    private fun isGranted(ctx: Context, permission: String): Boolean =
        Build.VERSION.SDK_INT < 23 ||
            ctx.checkSelfPermission(permission) == PackageManager.PERMISSION_GRANTED

    /** Current status without prompting. */
    private fun currentStatus(ctx: Context): Int {
        val full = if (Build.VERSION.SDK_INT >= 33) {
            isGranted(ctx, Manifest.permission.READ_MEDIA_IMAGES)
        } else {
            isGranted(ctx, Manifest.permission.READ_EXTERNAL_STORAGE)
        }
        if (full) return STATUS_AUTHORIZED
        if (Build.VERSION.SDK_INT >= 34 &&
            isGranted(ctx, Manifest.permission.READ_MEDIA_VISUAL_USER_SELECTED)
        ) {
            return STATUS_LIMITED
        }
        val asked = ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            .getBoolean(PREF_REQUESTED, false)
        return if (asked) STATUS_DENIED else STATUS_NOT_DETERMINED
    }

    private fun canScan(ctx: Context): Boolean {
        val s = currentStatus(ctx)
        return s == STATUS_AUTHORIZED || s == STATUS_LIMITED
    }

    private fun hasMediaLocation(ctx: Context): Boolean =
        Build.VERSION.SDK_INT < 29 || isGranted(ctx, Manifest.permission.ACCESS_MEDIA_LOCATION)

    /**
     * iOS semantics: the system prompt is shown at most once; afterwards the current
     * status is returned silently (Dart calls this on screen load to "check" access).
     */
    private fun requestPermission(result: MethodChannel.Result) {
        val act = activity
        val ctx = act ?: appContext
        if (ctx == null) {
            result.success(STATUS_NOT_DETERMINED)
            return
        }
        val prefs = ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val status = currentStatus(ctx)
        // Photos granted but ACCESS_MEDIA_LOCATION missing (e.g. granted via Settings):
        // ask for it once so GPS isn't redacted; never nag again.
        val needsMediaLocation = (status == STATUS_AUTHORIZED || status == STATUS_LIMITED) &&
            !hasMediaLocation(ctx) &&
            !prefs.getBoolean(PREF_MEDIA_LOCATION_REQUESTED, false)
        if (act == null || Build.VERSION.SDK_INT < 23 ||
            (status != STATUS_NOT_DETERMINED && !needsMediaLocation)
        ) {
            result.success(status)
            return
        }

        pendingPermissionResults += result
        if (pendingPermissionResults.size > 1) return // a request is already in flight

        prefs.edit()
            .putBoolean(PREF_REQUESTED, true)
            .putBoolean(PREF_MEDIA_LOCATION_REQUESTED, true)
            .apply()

        // Detect the end of the system permission UI without needing MainActivity to
        // forward onRequestPermissionsResult: the dialog pauses our activity, and the
        // next resume means it has closed.
        var sawPause = false
        val callbacks = object : Application.ActivityLifecycleCallbacks {
            override fun onActivityPaused(a: Activity) {
                if (a === act) sawPause = true
            }

            override fun onActivityResumed(a: Activity) {
                if (a === act && sawPause) resolvePendingPermission()
            }

            override fun onActivityCreated(a: Activity, b: Bundle?) {}
            override fun onActivityStarted(a: Activity) {}
            override fun onActivityStopped(a: Activity) {}
            override fun onActivitySaveInstanceState(a: Activity, b: Bundle) {}
            override fun onActivityDestroyed(a: Activity) {
                if (a === act) resolvePendingPermission()
            }
        }
        lifecycleCallbacks = callbacks
        act.application.registerActivityLifecycleCallbacks(callbacks)

        if (Build.VERSION.SDK_INT >= 23) {
            act.requestPermissions(permissionsToRequest(), PERMISSION_REQUEST_CODE)
        }

        // Fallback: if no UI appeared (e.g. blocked by policy), answer anyway.
        mainHandler.postDelayed({
            if (!sawPause && lifecycleCallbacks === callbacks) resolvePendingPermission()
        }, 1500)
    }

    private fun resolvePendingPermission() {
        val act = activity
        lifecycleCallbacks?.let { act?.application?.unregisterActivityLifecycleCallbacks(it) }
        lifecycleCallbacks = null
        if (pendingPermissionResults.isEmpty()) return
        val ctx = act ?: appContext
        val status = if (ctx != null) currentStatus(ctx) else STATUS_NOT_DETERMINED
        val results = pendingPermissionResults.toList()
        pendingPermissionResults.clear()
        results.forEach { it.success(status) }
    }

    // ── Scan ────────────────────────────────────────────────────────────────────

    private fun imagesCollection(): Uri =
        if (Build.VERSION.SDK_INT >= 29) {
            MediaStore.Images.Media.getContentUri(MediaStore.VOLUME_EXTERNAL)
        } else {
            MediaStore.Images.Media.EXTERNAL_CONTENT_URI
        }

    private fun startScan(limit: Int, sinceMillis: Long?, sink: EventChannel.EventSink) {
        val ctx = appContext
        if (ctx == null || !canScan(ctx)) {
            val status = ctx?.let { currentStatus(it) } ?: STATUS_NOT_DETERMINED
            mainHandler.post {
                sink.error(
                    "PERMISSION_DENIED",
                    "Photo library access not granted (status $status)",
                    null,
                )
            }
            return
        }

        // Fresh token per scan so a late-finishing previous scan can't be revived.
        currentScanCancelled?.set(true)
        val cancelled = AtomicBoolean(false)
        currentScanCancelled = cancelled
        val useOriginal = hasMediaLocation(ctx)

        scanExecutor.execute {
            try {
                runScan(ctx, limit, sinceMillis, useOriginal, cancelled, sink)
            } catch (e: Exception) {
                if (!cancelled.get()) {
                    mainHandler.post { sink.error("SCAN_FAILED", e.message ?: e.toString(), null) }
                }
            }
        }
    }

    private fun runScan(
        ctx: Context,
        limit: Int,
        sinceMillis: Long?,
        useOriginal: Boolean,
        cancelled: AtomicBoolean,
        sink: EventChannel.EventSink,
    ) {
        val resolver = ctx.contentResolver
        val collection = imagesCollection()
        val projection = arrayOf(
            MediaStore.Images.Media._ID,
            MediaStore.Images.Media.DATE_TAKEN,
        )
        var selection: String? = null
        var selectionArgs: Array<String>? = null
        if (sinceMillis != null) {
            // creationDate > sinceDate (iOS). DATE_TAKEN is ms; DATE_ADDED is seconds.
            selection = "(${MediaStore.Images.Media.DATE_TAKEN} > ? OR " +
                "(${MediaStore.Images.Media.DATE_TAKEN} IS NULL AND " +
                "${MediaStore.Images.Media.DATE_ADDED} > ?))"
            selectionArgs = arrayOf(sinceMillis.toString(), (sinceMillis / 1000).toString())
        }
        val sortOrder = "${MediaStore.Images.Media.DATE_TAKEN} ASC"

        val cursor: Cursor = resolver.query(collection, projection, selection, selectionArgs, sortOrder)
            ?: throw IllegalStateException("MediaStore query returned null")

        cursor.use { c ->
            // Equivalent of PHFetchOptions.fetchLimit.
            val inspected = minOf(c.count, maxOf(limit, 0))
            mainHandler.post {
                sink.success(mapOf("type" to "started", "estimatedTotal" to inspected))
            }

            val idCol = c.getColumnIndexOrThrow(MediaStore.Images.Media._ID)
            val takenCol = c.getColumnIndexOrThrow(MediaStore.Images.Media.DATE_TAKEN)
            val isoFormatter = SimpleDateFormat("yyyy-MM-dd'T'HH:mm:ss'Z'", Locale.US).apply {
                timeZone = TimeZone.getTimeZone("UTC")
            }

            var withLocation = 0
            var batch = ArrayList<Map<String, Any>>(BATCH_SIZE)
            var index = 0
            while (index < inspected && c.moveToNext()) {
                index++
                if (cancelled.get()) return

                val id = c.getLong(idCol)
                val dateTaken = if (c.isNull(takenCol)) 0L else c.getLong(takenCol)
                val uri = ContentUris.withAppendedId(collection, id)
                val meta = readExif(ctx, uri, useOriginal) ?: continue
                val latLng = meta.latLng ?: continue
                // (0,0) is what redacted / blank GPS tags decode to — treat as no location.
                if (latLng[0] == 0.0 && latLng[1] == 0.0) continue
                if (latLng[0].isNaN() || latLng[1].isNaN()) continue
                withLocation++

                val record = HashMap<String, Any>(4)
                record["lat"] = latLng[0]
                record["lng"] = latLng[1]
                // Numeric MediaStore _ID: the id photo_manager (AssetEntity.fromId)
                // uses on Android, so Dart code shared with iOS can resolve it.
                record["assetId"] = id.toString()
                val capturedMillis = meta.exifMillisWithOffset
                    ?: dateTaken.takeIf { it > 0 }
                    ?: meta.exifMillisLocal
                if (capturedMillis != null) {
                    record["capturedAt"] = isoFormatter.format(Date(capturedMillis))
                }
                batch.add(record)

                if (batch.size >= BATCH_SIZE) {
                    val toSend = batch
                    batch = ArrayList(BATCH_SIZE)
                    mainHandler.post { sink.success(mapOf("type" to "batch", "photos" to toSend)) }
                }
            }

            if (cancelled.get()) return

            val remaining = batch
            val finalWithLocation = withLocation
            mainHandler.post {
                if (remaining.isNotEmpty()) {
                    sink.success(mapOf("type" to "batch", "photos" to remaining))
                }
                sink.success(
                    mapOf(
                        "type" to "done",
                        "inspected" to inspected,
                        "withLocation" to finalWithLocation,
                    ),
                )
                sink.endOfStream()
            }
        }
    }

    private class ExifMeta(
        val latLng: DoubleArray?,
        val exifMillisWithOffset: Long?,
        val exifMillisLocal: Long?,
    )

    private fun readExif(ctx: Context, uri: Uri, useOriginal: Boolean): ExifMeta? {
        val source = if (useOriginal && Build.VERSION.SDK_INT >= 29) {
            MediaStore.setRequireOriginal(uri)
        } else {
            uri
        }
        return try {
            ctx.contentResolver.openInputStream(source)?.use { stream ->
                val exif = ExifInterface(stream)
                val dt = exif.getAttribute(ExifInterface.TAG_DATETIME_ORIGINAL)
                    ?: exif.getAttribute(ExifInterface.TAG_DATETIME)
                val offset = exif.getAttribute(ExifInterface.TAG_OFFSET_TIME_ORIGINAL)
                    ?: exif.getAttribute(ExifInterface.TAG_OFFSET_TIME)
                ExifMeta(
                    latLng = exif.latLong,
                    exifMillisWithOffset = if (offset != null) parseExifDate(dt, offset) else null,
                    exifMillisLocal = parseExifDate(dt, null),
                )
            }
        } catch (_: Exception) {
            // Unreadable / unsupported file, or SecurityException for a revoked grant.
            null
        }
    }

    /** Parses EXIF "yyyy:MM:dd HH:mm:ss" with an optional "+HH:MM" offset. */
    private fun parseExifDate(value: String?, offset: String?): Long? {
        if (value == null) return null
        val m = Regex("""^\s*(\d{4}):(\d{2}):(\d{2})[ T](\d{2}):(\d{2}):(\d{2})""").find(value)
            ?: return null
        val (y, mo, d, h, mi, s) = m.destructured
        if (y.toInt() <= 1900 || mo.toInt() == 0) return null
        val tz = if (offset != null) {
            val o = Regex("""^\s*([+-])(\d{2}):?(\d{2})""").find(offset) ?: return null
            TimeZone.getTimeZone("GMT${o.groupValues[1]}${o.groupValues[2]}:${o.groupValues[3]}")
        } else {
            TimeZone.getDefault()
        }
        val cal = Calendar.getInstance(tz).apply {
            clear()
            set(y.toInt(), mo.toInt() - 1, d.toInt(), h.toInt(), mi.toInt(), s.toInt())
        }
        return cal.timeInMillis
    }

    /**
     * Parses Dart's `DateTime.toUtc().toIso8601String()` (e.g.
     * "2026-04-24T10:30:00.123456Z"). Avoids java.time so it works on any minSdk.
     */
    internal fun parseIso8601Millis(raw: String): Long? {
        val m = Regex(
            """^(\d{4})-(\d{2})-(\d{2})[T ](\d{2}):(\d{2}):(\d{2})(?:\.(\d+))?(Z|[+-]\d{2}:?\d{2})?$""",
        ).find(raw.trim()) ?: return null
        val g = m.groupValues
        val zone = g[8]
        val tz = when {
            zone.isEmpty() || zone == "Z" -> TimeZone.getTimeZone("UTC")
            else -> TimeZone.getTimeZone("GMT" + zone.substring(0, 3) + ":" + zone.takeLast(2))
        }
        val cal = Calendar.getInstance(tz).apply {
            clear()
            set(g[1].toInt(), g[2].toInt() - 1, g[3].toInt(), g[4].toInt(), g[5].toInt(), g[6].toInt())
        }
        val millisFraction = g[7].takeIf { it.isNotEmpty() }?.padEnd(3, '0')?.take(3)?.toInt() ?: 0
        return cal.timeInMillis + millisFraction
    }
}
