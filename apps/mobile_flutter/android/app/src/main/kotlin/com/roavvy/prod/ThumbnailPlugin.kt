package com.roavvy.prod

import android.app.Activity
import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Matrix
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.util.LruCache
import android.util.Size
import androidx.exifinterface.media.ExifInterface
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors

/**
 * Android counterpart of ios/Runner/ThumbnailPlugin.swift.
 *
 * Channel: `roavvy/thumbnail`
 * Method:  `getThumbnail({assetId: String, size: Int}) → ByteArray? (JPEG)`
 *
 *  - `assetId` is the MediaStore content URI string produced by [PhotoScanPlugin]
 *    (a bare numeric `_ID` is also accepted, see [PhotoScanPlugin.resolveAssetUri]).
 *  - size > 0: aspect-fill semantics like PHImageContentMode.aspectFill — the image is
 *    scaled (never up) so its SHORT side is `size` px; aspect ratio preserved, no crop.
 *    JPEG quality 82, or 92 when size >= 1000 (iOS "high quality").
 *  - size == 0: "full resolution" JPEG at quality 92 (longest side capped at
 *    [FULL_RES_MAX_SIDE] to avoid OOM on 48–200 MP sensors).
 *  - Missing / unreadable / permission-denied assets return null (not an error).
 *  - Missing args → FlutterError INVALID_ARGS. Results cached per session (LRU).
 *  - Photo bytes never leave the device (ADR-002, ADR-135).
 */
object ThumbnailPlugin {

    private const val CHANNEL = "roavvy/thumbnail"
    private const val FULL_RES_MAX_SIDE = 6000
    private const val HIGH_QUALITY_SIZE = 1000

    private val mainHandler = Handler(Looper.getMainLooper())
    private val executor: ExecutorService = Executors.newFixedThreadPool(4) { r ->
        Thread(r, "roavvy-thumbnail").apply { priority = Thread.NORM_PRIORITY - 1 }
    }

    /** Byte-size bounded cache keyed "<assetId>@<size>" (iOS NSCache equivalent). */
    private val cache = object : LruCache<String, ByteArray>(32 * 1024 * 1024) {
        override fun sizeOf(key: String, value: ByteArray): Int = value.size
    }

    private var appContext: Context? = null

    fun register(messenger: BinaryMessenger, activity: Activity) {
        appContext = activity.applicationContext
        MethodChannel(messenger, CHANNEL).setMethodCallHandler { call, result ->
            if (call.method != "getThumbnail") {
                result.notImplemented()
                return@setMethodCallHandler
            }
            val assetId = call.argument<String>("assetId")
            val size = call.argument<Number>("size")?.toInt()
            if (assetId == null || size == null) {
                result.error("INVALID_ARGS", "assetId and size required", null)
                return@setMethodCallHandler
            }
            fetchThumbnail(assetId, size, result)
        }
    }

    private fun fetchThumbnail(assetId: String, size: Int, result: MethodChannel.Result) {
        val cacheKey = "$assetId@$size"
        cache.get(cacheKey)?.let {
            result.success(it)
            return
        }
        val ctx = appContext
        val uri = PhotoScanPlugin.resolveAssetUri(assetId)
        if (ctx == null || uri == null) {
            result.success(null)
            return
        }
        executor.execute {
            val bytes = try {
                load(ctx, uri, size)
            } catch (_: Throwable) {
                // SecurityException (no permission), FileNotFound (deleted), OOM, decode errors.
                null
            }
            if (bytes != null) cache.put(cacheKey, bytes)
            mainHandler.post { result.success(bytes) }
        }
    }

    private fun load(ctx: Context, uri: Uri, size: Int): ByteArray? {
        val isFullRes = size <= 0
        val isHighQuality = isFullRes || size >= HIGH_QUALITY_SIZE
        val quality = if (isHighQuality) 92 else 82

        var bitmap: Bitmap? = null
        // Fast path: MediaProvider's thumbnail cache (already orientation-corrected).
        if (!isFullRes && Build.VERSION.SDK_INT >= 29) {
            bitmap = try {
                ctx.contentResolver.loadThumbnail(uri, Size(size, size), null)
            } catch (_: Exception) {
                null
            }
        }
        if (bitmap == null) {
            bitmap = decodeSampled(ctx, uri, if (isFullRes) 0 else size) ?: return null
        }

        val scaled = if (isFullRes) {
            scaleToFit(bitmap, FULL_RES_MAX_SIDE)
        } else {
            scaleShortSideTo(bitmap, size)
        }
        if (scaled !== bitmap) bitmap.recycle()

        return ByteArrayOutputStream().use { out ->
            if (!scaled.compress(Bitmap.CompressFormat.JPEG, quality, out)) return null
            scaled.recycle()
            out.toByteArray()
        }
    }

    /**
     * Decodes [uri] with a power-of-two sample so the short side stays >= [minShortSide]
     * (or the long side <= [FULL_RES_MAX_SIDE] when [minShortSide] == 0), then
     * applies the EXIF orientation.
     */
    private fun decodeSampled(ctx: Context, uri: Uri, minShortSide: Int): Bitmap? {
        val resolver = ctx.contentResolver
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        resolver.openInputStream(uri)?.use { BitmapFactory.decodeStream(it, null, bounds) }
            ?: return null
        val w = bounds.outWidth
        val h = bounds.outHeight
        if (w <= 0 || h <= 0) return null

        var sample = 1
        if (minShortSide > 0) {
            while (minOf(w, h) / (sample * 2) >= minShortSide) sample *= 2
        } else {
            while (maxOf(w, h) / sample > FULL_RES_MAX_SIDE) sample *= 2
        }

        val opts = BitmapFactory.Options().apply {
            inSampleSize = sample
            inPreferredConfig = Bitmap.Config.ARGB_8888
        }
        val decoded = resolver.openInputStream(uri)?.use {
            BitmapFactory.decodeStream(it, null, opts)
        } ?: return null

        val orientation = try {
            resolver.openInputStream(uri)?.use {
                ExifInterface(it).getAttributeInt(
                    ExifInterface.TAG_ORIENTATION,
                    ExifInterface.ORIENTATION_NORMAL,
                )
            } ?: ExifInterface.ORIENTATION_NORMAL
        } catch (_: Exception) {
            ExifInterface.ORIENTATION_NORMAL
        }
        return applyOrientation(decoded, orientation)
    }

    private fun applyOrientation(src: Bitmap, orientation: Int): Bitmap {
        val m = Matrix()
        when (orientation) {
            ExifInterface.ORIENTATION_FLIP_HORIZONTAL -> m.setScale(-1f, 1f)
            ExifInterface.ORIENTATION_ROTATE_180 -> m.setRotate(180f)
            ExifInterface.ORIENTATION_FLIP_VERTICAL -> m.setScale(1f, -1f)
            ExifInterface.ORIENTATION_TRANSPOSE -> { m.setRotate(90f); m.postScale(-1f, 1f) }
            ExifInterface.ORIENTATION_ROTATE_90 -> m.setRotate(90f)
            ExifInterface.ORIENTATION_TRANSVERSE -> { m.setRotate(-90f); m.postScale(-1f, 1f) }
            ExifInterface.ORIENTATION_ROTATE_270 -> m.setRotate(-90f)
            else -> return src
        }
        val out = Bitmap.createBitmap(src, 0, 0, src.width, src.height, m, true)
        if (out !== src) src.recycle()
        return out
    }

    /** Downscale (never up) so the short side equals [target] — aspect-fill sizing. */
    private fun scaleShortSideTo(src: Bitmap, target: Int): Bitmap {
        val short = minOf(src.width, src.height)
        if (short <= target) return src
        val scale = target.toFloat() / short
        return Bitmap.createScaledBitmap(
            src,
            maxOf(1, Math.round(src.width * scale)),
            maxOf(1, Math.round(src.height * scale)),
            true,
        )
    }

    /** Downscale (never up) so the long side is at most [maxSide]. */
    private fun scaleToFit(src: Bitmap, maxSide: Int): Bitmap {
        val long = maxOf(src.width, src.height)
        if (long <= maxSide) return src
        val scale = maxSide.toFloat() / long
        return Bitmap.createScaledBitmap(
            src,
            maxOf(1, Math.round(src.width * scale)),
            maxOf(1, Math.round(src.height * scale)),
            true,
        )
    }
}
