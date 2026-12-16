package com.roavvy.prod

import android.content.ContentUris
import android.net.Uri
import android.provider.MediaStore

/**
 * Resolves the asset identifiers the Dart side passes around (the Android
 * counterpart of PHAsset.localIdentifier) to MediaStore content URIs.
 *
 * PhotoScanPlugin returns identifiers as content URI strings, e.g.
 * "content://media/external/images/media/123". A bare number is treated as
 * the `_ID` under [MediaStore.Images.Media.EXTERNAL_CONTENT_URI].
 *
 * Anything else (e.g. an iOS localIdentifier restored from a backup) is parsed
 * as-is; queries against it simply find nothing, so callers treat it as a
 * missing asset.
 */
object AssetUris {
    fun resolve(id: String): Uri {
        val trimmed = id.trim()
        if (trimmed.startsWith("content://")) return Uri.parse(trimmed)
        trimmed.toLongOrNull()?.let {
            return ContentUris.withAppendedId(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, it)
        }
        return Uri.parse(trimmed)
    }
}
