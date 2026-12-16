package com.roavvy.prod

import android.app.Activity
import android.content.ContentResolver
import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Matrix
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.MediaStore
import android.util.Log
import androidx.exifinterface.media.ExifInterface
import com.google.android.gms.tasks.Tasks
import com.google.mlkit.vision.common.InputImage
import com.google.mlkit.vision.face.FaceDetection
import com.google.mlkit.vision.face.FaceDetector
import com.google.mlkit.vision.face.FaceDetectorOptions
import com.google.mlkit.vision.label.ImageLabeler
import com.google.mlkit.vision.label.ImageLabeling
import com.google.mlkit.vision.label.defaults.ImageLabelerOptions
import com.google.mlkit.vision.objects.ObjectDetection
import com.google.mlkit.vision.objects.ObjectDetector
import com.google.mlkit.vision.objects.defaults.ObjectDetectorOptions
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.TimeZone
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sqrt

/**
 * `roavvy/hero_analysis` — Android port of ios/Runner/HeroImageAnalyzer.swift
 * and its channel handler in AppDelegate.swift (M89, ADR-134).
 *
 * Methods (identical contract to iOS):
 *   analyseHeroCandidates({tripId: String, assetIds: [String]}) -> [Map]
 *   checkAssetsExist({assetIds: [String]}) -> [String]
 *
 * Apple Vision is replaced by on-device Google ML Kit (bundled models, no
 * network):
 *   VNClassifyImageRequest              -> ML Kit Image Labeling + LabelNormalizer
 *   VNDetectFaceRectanglesRequest       -> ML Kit Face Detection (fast mode)
 *   VNGenerateAttentionBasedSaliency... -> ML Kit Object Detection boxes (proxy)
 *   CIAreaAverage colour richness       -> mean pixel colour, HSB saturation
 *
 * All work runs on a background executor; results are posted on the main thread.
 */
object HeroAnalysisPlugin {

    private const val TAG = "HeroAnalysisPlugin"
    private const val CHANNEL = "roavvy/hero_analysis"
    private const val TARGET_SHORT_EDGE = 800
    private const val ML_TIMEOUT_SECONDS = 20L

    private val executor: ExecutorService = Executors.newSingleThreadExecutor { r ->
        Thread(r, "roavvy-hero-analysis").apply { priority = Thread.MIN_PRIORITY }
    }
    private val mainHandler = Handler(Looper.getMainLooper())

    // ML Kit clients are created lazily on first use and reused.
    private val labeler: ImageLabeler by lazy {
        ImageLabeling.getClient(
            // Matches LabelNormalizer's 0.35 threshold (the Swift default).
            ImageLabelerOptions.Builder().setConfidenceThreshold(0.35f).build()
        )
    }
    private val faceDetector: FaceDetector by lazy {
        FaceDetection.getClient(
            FaceDetectorOptions.Builder()
                .setPerformanceMode(FaceDetectorOptions.PERFORMANCE_MODE_FAST)
                .build()
        )
    }
    private val objectDetector: ObjectDetector by lazy {
        ObjectDetection.getClient(
            ObjectDetectorOptions.Builder()
                .setDetectorMode(ObjectDetectorOptions.SINGLE_IMAGE_MODE)
                .enableMultipleObjects()
                .build()
        )
    }

    fun register(messenger: BinaryMessenger, activity: Activity) {
        val context = activity.applicationContext
        val channel = MethodChannel(messenger, CHANNEL)
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "analyseHeroCandidates" -> {
                    val tripId = call.argument<String>("tripId")
                    val assetIds = call.argument<List<Any?>>("assetIds")?.filterIsInstance<String>()
                    if (tripId == null || assetIds == null) {
                        result.error(
                            "INVALID_ARGS",
                            "analyseHeroCandidates requires tripId and assetIds",
                            null,
                        )
                        return@setMethodCallHandler
                    }
                    executor.execute {
                        val results = try {
                            analyse(context, assetIds, tripId)
                        } catch (t: Throwable) {
                            Log.w(TAG, "analyse failed", t)
                            emptyList()
                        }
                        mainHandler.post { result.success(results) }
                    }
                }

                "checkAssetsExist" -> {
                    val assetIds = call.argument<List<Any?>>("assetIds")?.filterIsInstance<String>()
                    if (assetIds == null) {
                        result.success(emptyList<String>())
                        return@setMethodCallHandler
                    }
                    executor.execute {
                        val existing = try {
                            assetIds.filter { exists(context.contentResolver, it) }
                        } catch (t: Throwable) {
                            Log.w(TAG, "checkAssetsExist failed", t)
                            emptyList()
                        }
                        mainHandler.post { result.success(existing) }
                    }
                }

                else -> result.notImplemented()
            }
        }
    }

    // ── Existence ────────────────────────────────────────────────────────────

    private fun exists(resolver: ContentResolver, assetId: String): Boolean = try {
        resolver.query(
            AssetUris.resolve(assetId),
            arrayOf(MediaStore.Images.Media._ID),
            null, null, null,
        )?.use { it.moveToFirst() } ?: false
    } catch (_: Exception) {
        false
    }

    // ── Analysis ─────────────────────────────────────────────────────────────

    /**
     * Analyses each asset and returns one result map per successfully analysed
     * asset. Unavailable / unreadable assets are omitted (never throws).
     *
     * iOS partitions local vs iCloud-only assets; MediaStore only exposes
     * on-device files, so every asset is "local" here and no network is used.
     */
    private fun analyse(context: Context, assetIds: List<String>, tripId: String): List<Map<String, Any>> =
        assetIds.mapNotNull { id ->
            try {
                analyseAsset(context, id, tripId)
            } catch (t: Throwable) {
                Log.w(TAG, "asset analysis failed", t)
                null
            }
        }

    private class AssetMeta(
        val pixelWidth: Int,
        val pixelHeight: Int,
        val orientation: Int,
        val capturedAtMillis: Long?,
    )

    private fun analyseAsset(context: Context, assetId: String, tripId: String): Map<String, Any>? {
        val resolver = context.contentResolver
        val uri = AssetUris.resolve(assetId)
        val meta = queryMeta(resolver, uri) ?: return null
        val bitmap = decodeForAnalysis(resolver, uri, meta.orientation) ?: return null

        try {
            val analysisResolution = min(bitmap.width, bitmap.height)
            // Bitmap is already upright, so rotation = 0.
            val input = InputImage.fromBitmap(bitmap, 0)

            var labelDict: Map<String, Any> = emptyMap()
            var faceCount = 0
            var saliency = 0.5
            var mlOk = true
            try {
                val labels = Tasks.await(labeler.process(input), ML_TIMEOUT_SECONDS, TimeUnit.SECONDS)
                labelDict = LabelNormalizer.normalise(
                    labels.map { LabelNormalizer.Observation(it.text, it.confidence) }
                )
                faceCount = Tasks.await(faceDetector.process(input), ML_TIMEOUT_SECONDS, TimeUnit.SECONDS).size
                val objects = Tasks.await(objectDetector.process(input), ML_TIMEOUT_SECONDS, TimeUnit.SECONDS)
                saliency = saliencyCenterScore(
                    objects.map { it.boundingBox },
                    bitmap.width,
                    bitmap.height,
                )
            } catch (e: Exception) {
                Log.w(TAG, "ML Kit failed; returning metadata-only result", e)
                mlOk = false
            }

            // Mirrors the Swift Vision-failure branch: metadata-only result.
            return buildResult(
                assetId = assetId,
                tripId = tripId,
                meta = meta,
                hasGps = hasGps(resolver, uri),
                labelDict = if (mlOk) labelDict else emptyMap(),
                qualityScore = if (mlOk) qualityScore(meta) else 0.0,
                saliencyCenterScore = if (mlOk) saliency else 0.5,
                faceCount = if (mlOk) faceCount else 0,
                colorRichnessScore = if (mlOk) colorRichness(bitmap) else 0.5,
                analysisResolution = analysisResolution,
            )
        } finally {
            bitmap.recycle()
        }
    }

    private fun queryMeta(resolver: ContentResolver, uri: Uri): AssetMeta? {
        val projection = arrayOf(
            MediaStore.Images.ImageColumns.WIDTH,
            MediaStore.Images.ImageColumns.HEIGHT,
            MediaStore.Images.ImageColumns.ORIENTATION,
            MediaStore.Images.ImageColumns.DATE_TAKEN,
            MediaStore.Images.ImageColumns.DATE_MODIFIED,
            MediaStore.Images.ImageColumns.DATE_ADDED,
        )
        return try {
            resolver.query(uri, projection, null, null, null)?.use { c ->
                if (!c.moveToFirst()) return null
                fun long(col: String): Long? {
                    val i = c.getColumnIndex(col)
                    return if (i >= 0 && !c.isNull(i)) c.getLong(i) else null
                }
                var w = long(MediaStore.Images.ImageColumns.WIDTH)?.toInt() ?: 0
                var h = long(MediaStore.Images.ImageColumns.HEIGHT)?.toInt() ?: 0
                val orientation = long(MediaStore.Images.ImageColumns.ORIENTATION)?.toInt() ?: 0
                if (w <= 0 || h <= 0) {
                    val (bw, bh) = decodeBounds(resolver, uri) ?: (0 to 0)
                    w = bw; h = bh
                }
                // PHAsset.pixelWidth/Height are display-oriented.
                if (orientation == 90 || orientation == 270) { val t = w; w = h; h = t }

                val taken = long(MediaStore.Images.ImageColumns.DATE_TAKEN)?.takeIf { it > 0 }
                val modified = long(MediaStore.Images.ImageColumns.DATE_MODIFIED)?.takeIf { it > 0 }?.times(1000)
                val added = long(MediaStore.Images.ImageColumns.DATE_ADDED)?.takeIf { it > 0 }?.times(1000)
                AssetMeta(w, h, orientation, taken ?: modified ?: added)
            }
        } catch (e: Exception) {
            null // SecurityException (no permission), deleted asset, etc.
        }
    }

    private fun decodeBounds(resolver: ContentResolver, uri: Uri): Pair<Int, Int>? = try {
        val opts = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        resolver.openInputStream(uri)?.use { BitmapFactory.decodeStream(it, null, opts) }
        if (opts.outWidth > 0 && opts.outHeight > 0) opts.outWidth to opts.outHeight else null
    } catch (_: Exception) {
        null
    }

    /**
     * Decodes an upright bitmap whose shorter edge is ~800 px (the iOS
     * 800×800 aspectFill request), using inSampleSize to bound memory.
     */
    private fun decodeForAnalysis(resolver: ContentResolver, uri: Uri, orientation: Int): Bitmap? {
        val (srcW, srcH) = decodeBounds(resolver, uri) ?: return null
        var sample = 1
        while (min(srcW, srcH) / (sample * 2) >= TARGET_SHORT_EDGE) sample *= 2

        val decoded = try {
            resolver.openInputStream(uri)?.use {
                BitmapFactory.decodeStream(
                    it, null,
                    BitmapFactory.Options().apply {
                        inSampleSize = sample
                        inPreferredConfig = Bitmap.Config.ARGB_8888
                    },
                )
            }
        } catch (_: Exception) {
            null
        } ?: return null

        val shorter = min(decoded.width, decoded.height)
        val scale = if (shorter > TARGET_SHORT_EDGE) TARGET_SHORT_EDGE.toFloat() / shorter else 1f
        if (scale == 1f && orientation == 0) return decoded

        val matrix = Matrix().apply {
            if (scale != 1f) postScale(scale, scale)
            if (orientation != 0) postRotate(orientation.toFloat())
        }
        val transformed = Bitmap.createBitmap(decoded, 0, 0, decoded.width, decoded.height, matrix, true)
        if (transformed !== decoded) decoded.recycle()
        return transformed
    }

    /**
     * True when the photo carries GPS EXIF. From Android 10 location EXIF is
     * redacted unless ACCESS_MEDIA_LOCATION is granted, so read the original
     * when allowed and fall back to the (possibly redacted) stream.
     */
    private fun hasGps(resolver: ContentResolver, uri: Uri): Boolean {
        val candidates = buildList {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                try { add(MediaStore.setRequireOriginal(uri)) } catch (_: Exception) {}
            }
            add(uri)
        }
        for (u in candidates) {
            try {
                resolver.openInputStream(u)?.use { stream ->
                    val latLong = ExifInterface(stream).latLong
                    return latLong != null && !(latLong[0] == 0.0 && latLong[1] == 0.0)
                }
            } catch (_: Exception) {
                // SecurityException / UnsupportedOperationException without
                // ACCESS_MEDIA_LOCATION — try the next candidate.
            }
        }
        return false
    }

    // ── Scores (same formulas as Swift) ─────────────────────────────────────

    private fun qualityScore(meta: AssetMeta): Double {
        val shorter = min(meta.pixelWidth, meta.pixelHeight)
        return when {
            shorter >= 2000 -> 1.0
            shorter >= 1080 -> 0.65
            else -> 0.3
        }
    }

    /**
     * 0..1, how centred the salient region is (1 = centred, 0 = corner).
     * ML Kit has no attention-saliency model, so detected object boxes stand in
     * for Vision's salient objects, weighted by box area instead of confidence.
     * Returns 0.5 (neutral) when nothing is detected — same as iOS.
     */
    private fun saliencyCenterScore(boxes: List<android.graphics.Rect>, width: Int, height: Int): Double {
        if (boxes.isEmpty() || width <= 0 || height <= 0) return 0.5
        var wx = 0.0
        var wy = 0.0
        var total = 0.0
        for (b in boxes) {
            val weight = (b.width().toDouble() * b.height()).coerceAtLeast(0.0)
            // Android image coordinates are top-left origin, so no Y flip needed.
            wx += (b.exactCenterX() / width) * weight
            wy += (b.exactCenterY() / height) * weight
            total += weight
        }
        if (total <= 0.0) return 0.5
        val dx = wx / total - 0.5
        val dy = wy / total - 0.5
        val dist = sqrt(dx * dx + dy * dy)
        return max(0.0, 1.0 - dist * 1.414)
    }

    /** HSB saturation of the image's average colour (CIAreaAverage equivalent). */
    private fun colorRichness(bitmap: Bitmap): Double {
        val w = bitmap.width
        val h = bitmap.height
        if (w <= 0 || h <= 0) return 0.5
        val row = IntArray(w)
        var r = 0L
        var g = 0L
        var b = 0L
        var n = 0L
        for (y in 0 until h) {
            bitmap.getPixels(row, 0, w, 0, y, w, 1)
            for (p in row) {
                r += (p shr 16) and 0xFF
                g += (p shr 8) and 0xFF
                b += p and 0xFF
            }
            n += w
        }
        if (n == 0L) return 0.5
        val rf = r.toDouble() / n / 255.0
        val gf = g.toDouble() / n / 255.0
        val bf = b.toDouble() / n / 255.0
        val maxC = max(rf, max(gf, bf))
        val minC = min(rf, min(gf, bf))
        return if (maxC > 0) (maxC - minC) / maxC else 0.0
    }

    // ── Result ───────────────────────────────────────────────────────────────

    private fun iso8601(millis: Long): String =
        SimpleDateFormat("yyyy-MM-dd'T'HH:mm:ss'Z'", Locale.US)
            .apply { timeZone = TimeZone.getTimeZone("UTC") }
            .format(Date(millis))

    private fun buildResult(
        assetId: String,
        tripId: String,
        meta: AssetMeta,
        hasGps: Boolean,
        labelDict: Map<String, Any>,
        qualityScore: Double,
        saliencyCenterScore: Double,
        faceCount: Int,
        colorRichnessScore: Double,
        analysisResolution: Int,
    ): Map<String, Any> {
        val result = linkedMapOf<String, Any>(
            // Echo the id exactly as Dart sent it (iOS returns localIdentifier,
            // which equals the input).
            "assetId" to assetId,
            "tripId" to tripId,
            // iOS sends "" when creationDate is nil (which Dart cannot parse);
            // MediaStore always has DATE_ADDED, so this is effectively never empty.
            "capturedAt" to (meta.capturedAtMillis?.let(::iso8601) ?: ""),
            "pixelWidth" to meta.pixelWidth,
            "pixelHeight" to meta.pixelHeight,
            "hasGps" to hasGps,
            "qualityScore" to qualityScore,
            "labels" to labelDict,
            "saliencyCenterScore" to saliencyCenterScore,
            "faceCount" to faceCount,
            "colorRichnessScore" to colorRichnessScore,
            "analysisResolution" to analysisResolution,
        )
        // Flatten label fields into top level, as Swift does.
        result.putAll(labelDict)
        return result
    }
}
