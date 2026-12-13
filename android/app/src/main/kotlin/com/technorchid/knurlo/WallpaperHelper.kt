package com.technorchid.knurlo

import android.app.AlarmManager
import android.app.PendingIntent
import android.app.WallpaperManager
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.net.Uri
import android.os.Build
import android.os.SystemClock
import android.provider.DocumentsContract
import android.util.Base64
import org.json.JSONArray
import org.json.JSONObject
import java.io.ByteArrayOutputStream
import java.util.Calendar
import kotlin.random.Random

/**
 * Native Android Auto-Wallpaper engine supporting:
 * 1. Gallery multi-image shuffle / sequential rotation
 * 2. Entire Folder SAF scanning (auto-discovers all images inside selected folder & subfolders)
 * 3. Day-wise wallpaper assignment (Monday through Sunday)
 * 4. Home Screen, Lock Screen, or Both targets
 */
object WallpaperHelper {
    const val KEY_WP_ENABLED = "wp_enabled"
    const val KEY_WP_MODE = "wp_mode" // "shuffle", "day_wise"
    const val KEY_WP_SOURCE = "wp_source" // "gallery", "folder"
    const val KEY_WP_TARGET = "wp_target" // "both", "home", "lock"
    const val KEY_WP_INTERVAL_MINS = "wp_interval_mins"
    const val KEY_WP_SHUFFLE_RANDOM = "wp_shuffle_random"
    const val KEY_WP_LAST_INDEX = "wp_last_index"
    const val KEY_WP_GALLERY_URIS = "wp_gallery_uris"
    const val KEY_WP_FOLDER_URI = "wp_folder_uri"
    const val KEY_WP_FOLDER_NAME = "wp_folder_name"
    const val KEY_WP_DAY_URIS = "wp_day_uris"
    const val KEY_WP_LAST_APPLIED_URI = "wp_last_applied_uri"
    const val KEY_WP_LAST_APPLIED_MS = "wp_last_applied_ms"

    private const val ALARM_REQUEST_CODE = 7701

    fun getGalleryUris(context: Context): List<String> {
        val raw = AppShieldConfig.prefs(context).getString(KEY_WP_GALLERY_URIS, null) ?: return emptyList()
        return try {
            val arr = JSONArray(raw)
            (0 until arr.length()).mapNotNull { arr.optString(it).takeIf { s -> s.isNotEmpty() } }
        } catch (_: Exception) {
            emptyList()
        }
    }

    fun saveGalleryUris(context: Context, uris: List<String>) {
        val arr = JSONArray()
        uris.distinct().forEach { arr.put(it) }
        AppShieldConfig.prefs(context).edit().putString(KEY_WP_GALLERY_URIS, arr.toString()).apply()
    }

    fun getDayUris(context: Context): MutableMap<String, String> {
        val raw = AppShieldConfig.prefs(context).getString(KEY_WP_DAY_URIS, null) ?: return mutableMapOf()
        return try {
            val obj = JSONObject(raw)
            val map = mutableMapOf<String, String>()
            for (key in obj.keys()) {
                val v = obj.optString(key, "")
                if (v.isNotEmpty()) map[key] = v
            }
            map
        } catch (_: Exception) {
            mutableMapOf()
        }
    }

    fun saveDayUris(context: Context, map: Map<String, String>) {
        val obj = JSONObject()
        for ((k, v) in map) {
            if (v.isNotEmpty()) obj.put(k, v)
        }
        AppShieldConfig.prefs(context).edit().putString(KEY_WP_DAY_URIS, obj.toString()).apply()
    }

    /**
     * Scans all image documents inside a Storage Access Framework folder tree URI.
     */
    fun scanFolderImages(context: Context, treeUriStr: String): List<String> {
        if (treeUriStr.isBlank()) return emptyList()
        val treeUri = try {
            Uri.parse(treeUriStr)
        } catch (_: Exception) {
            return emptyList()
        }

        val rootDocId = try {
            DocumentsContract.getTreeDocumentId(treeUri)
        } catch (_: Exception) {
            return emptyList()
        }

        val results = mutableListOf<String>()
        val queue = ArrayDeque<Pair<String, Int>>()
        queue.add(Pair(rootDocId, 0))
        val maxDepth = 3
        val maxImages = 500

        while (queue.isNotEmpty() && results.size < maxImages) {
            val (docId, depth) = queue.removeFirst()
            val childrenUri = DocumentsContract.buildChildDocumentsUriUsingTree(treeUri, docId)
            val projection = arrayOf(
                DocumentsContract.Document.COLUMN_DOCUMENT_ID,
                DocumentsContract.Document.COLUMN_MIME_TYPE,
                DocumentsContract.Document.COLUMN_DISPLAY_NAME
            )

            try {
                context.contentResolver.query(childrenUri, projection, null, null, null)?.use { cursor ->
                    val idIdx = cursor.getColumnIndex(DocumentsContract.Document.COLUMN_DOCUMENT_ID)
                    val mimeIdx = cursor.getColumnIndex(DocumentsContract.Document.COLUMN_MIME_TYPE)
                    val nameIdx = cursor.getColumnIndex(DocumentsContract.Document.COLUMN_DISPLAY_NAME)

                    while (cursor.moveToNext() && results.size < maxImages) {
                        val childId = if (idIdx >= 0) cursor.getString(idIdx) else continue
                        val mime = if (mimeIdx >= 0) cursor.getString(mimeIdx) ?: "" else ""
                        val name = if (nameIdx >= 0) cursor.getString(nameIdx) ?: "" else ""

                        if (mime == DocumentsContract.Document.MIME_TYPE_DIR) {
                            if (depth < maxDepth) {
                                queue.add(Pair(childId, depth + 1))
                            }
                        } else if (isImageDocument(mime, name)) {
                            val docUri = DocumentsContract.buildDocumentUriUsingTree(treeUri, childId)
                            results.add(docUri.toString())
                        }
                    }
                }
            } catch (_: Exception) {
            }
        }
        return results
    }

    private fun isImageDocument(mime: String, name: String): Boolean {
        if (mime.startsWith("image/")) return true
        val lower = name.lowercase()
        return lower.endsWith(".jpg") || lower.endsWith(".jpeg") ||
            lower.endsWith(".png") || lower.endsWith(".webp") || lower.endsWith(".heic")
    }

    fun applyNextWallpaper(context: Context): Boolean {
        val prefs = AppShieldConfig.prefs(context)
        val mode = prefs.getString(KEY_WP_MODE, "shuffle") ?: "shuffle"
        val target = prefs.getString(KEY_WP_TARGET, "both") ?: "both"

        val selectedUriStr: String? = if (mode == "day_wise") {
            val cal = Calendar.getInstance()
            val calDay = cal.get(Calendar.DAY_OF_WEEK)
            val isoDay = if (calDay == Calendar.SUNDAY) 7 else calDay - 1
            getDayUris(context)[isoDay.toString()]
        } else {
            val source = prefs.getString(KEY_WP_SOURCE, "gallery") ?: "gallery"
            val candidates = if (source == "folder") {
                val folderUri = prefs.getString(KEY_WP_FOLDER_URI, "") ?: ""
                scanFolderImages(context, folderUri)
            } else {
                getGalleryUris(context)
            }
            if (candidates.isEmpty()) {
                null
            } else {
                val randomOrder = prefs.getBoolean(KEY_WP_SHUFFLE_RANDOM, true)
                val lastUri = prefs.getString(KEY_WP_LAST_APPLIED_URI, "") ?: ""
                if (randomOrder) {
                    val pool = if (candidates.size > 1) candidates.filter { it != lastUri } else candidates
                    pool[Random.nextInt(pool.size)]
                } else {
                    val lastIdx = prefs.getInt(KEY_WP_LAST_INDEX, -1)
                    val nextIdx = (lastIdx + 1) % candidates.size
                    prefs.edit().putInt(KEY_WP_LAST_INDEX, nextIdx).apply()
                    candidates[nextIdx]
                }
            }
        }

        if (selectedUriStr.isNullOrBlank()) {
            ReliabilityEngine.recordWallpaperRun(context, false, "No images configured in selected source")
            return false
        }
        val ok = applyWallpaperUri(context, selectedUriStr, target)
        if (ok) {
            prefs.edit()
                .putString(KEY_WP_LAST_APPLIED_URI, selectedUriStr)
                .putLong(KEY_WP_LAST_APPLIED_MS, System.currentTimeMillis())
                .apply()
            ReliabilityEngine.recordWallpaperRun(context, true)
        } else {
            ReliabilityEngine.recordWallpaperRun(context, false, "Unable to decode image or permission revoked")
        }
        return ok
    }

    fun applyWallpaperUri(context: Context, uriStr: String, target: String): Boolean {
        val uri = try {
            Uri.parse(uriStr)
        } catch (_: Exception) {
            return false
        }

        val dm = context.resources.displayMetrics
        val maxW = dm.widthPixels.coerceIn(720, 2160)
        val maxH = dm.heightPixels.coerceIn(1280, 3840)

        val bitmap = decodeSampledBitmap(context, uri, maxW, maxH) ?: return false
        return try {
            val wm = WallpaperManager.getInstance(context)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                val flags = when (target) {
                    "home" -> WallpaperManager.FLAG_SYSTEM
                    "lock" -> WallpaperManager.FLAG_LOCK
                    else -> WallpaperManager.FLAG_SYSTEM or WallpaperManager.FLAG_LOCK
                }
                wm.setBitmap(bitmap, null, true, flags)
            } else {
                wm.setBitmap(bitmap)
            }
            true
        } catch (_: Throwable) {
            false
        } finally {
            bitmap.recycle()
        }
    }

    private fun decodeSampledBitmap(
        context: Context,
        uri: Uri,
        reqWidth: Int,
        reqHeight: Int
    ): Bitmap? {
        return try {
            val opts = BitmapFactory.Options().apply { inJustDecodeBounds = true }
            context.contentResolver.openInputStream(uri)?.use { stream ->
                BitmapFactory.decodeStream(stream, null, opts)
            }
            var sampleSize = 1
            if (opts.outHeight > reqHeight || opts.outWidth > reqWidth) {
                val halfH = opts.outHeight / 2
                val halfW = opts.outWidth / 2
                while ((halfH / sampleSize) >= reqHeight && (halfW / sampleSize) >= reqWidth) {
                    sampleSize *= 2
                }
            }
            val decodeOpts = BitmapFactory.Options().apply {
                inSampleSize = sampleSize
                inPreferredConfig = Bitmap.Config.ARGB_8888
            }
            context.contentResolver.openInputStream(uri)?.use { stream ->
                BitmapFactory.decodeStream(stream, null, decodeOpts)
            }
        } catch (_: Throwable) {
            null
        }
    }

    fun getThumbnailBase64(context: Context, uriStr: String): String {
        val uri = try {
            Uri.parse(uriStr)
        } catch (_: Exception) {
            return ""
        }
        val bmp = decodeSampledBitmap(context, uri, 180, 180) ?: return ""
        return try {
            val out = ByteArrayOutputStream()
            bmp.compress(Bitmap.CompressFormat.JPEG, 72, out)
            Base64.encodeToString(out.toByteArray(), Base64.NO_WRAP)
        } catch (_: Throwable) {
            ""
        } finally {
            bmp.recycle()
        }
    }

    fun scheduleAlarm(context: Context) {
        val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val intent = Intent(context, WallpaperChangeReceiver::class.java)
        val pending = PendingIntent.getBroadcast(
            context,
            ALARM_REQUEST_CODE,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        alarmManager.cancel(pending)

        val prefs = AppShieldConfig.prefs(context)
        if (!prefs.getBoolean(KEY_WP_ENABLED, false)) {
            prefs.edit().putLong(ReliabilityEngine.KEY_WP_NEXT_SCHEDULED_MS, 0L).apply()
            return
        }

        val mode = prefs.getString(KEY_WP_MODE, "shuffle") ?: "shuffle"
        if (mode == "day_wise") {
            val cal = Calendar.getInstance().apply {
                add(Calendar.DAY_OF_YEAR, 1)
                set(Calendar.HOUR_OF_DAY, 0)
                set(Calendar.MINUTE, 5)
                set(Calendar.SECOND, 0)
            }
            alarmManager.setInexactRepeating(
                AlarmManager.RTC_WAKEUP,
                cal.timeInMillis,
                AlarmManager.INTERVAL_DAY,
                pending
            )
            prefs.edit().putLong(ReliabilityEngine.KEY_WP_NEXT_SCHEDULED_MS, cal.timeInMillis).apply()
        } else {
            val intervalMins = prefs.getInt(KEY_WP_INTERVAL_MINS, 60).coerceAtLeast(15)
            val intervalMs = intervalMins * 60_000L
            alarmManager.setInexactRepeating(
                AlarmManager.ELAPSED_REALTIME_WAKEUP,
                SystemClock.elapsedRealtime() + intervalMs,
                intervalMs,
                pending
            )
            prefs.edit().putLong(
                ReliabilityEngine.KEY_WP_NEXT_SCHEDULED_MS,
                System.currentTimeMillis() + intervalMs
            ).apply()
        }
    }

    fun updateNextScheduledTimestamp(context: Context) {
        val prefs = AppShieldConfig.prefs(context)
        if (!prefs.getBoolean(KEY_WP_ENABLED, false)) {
            prefs.edit().putLong(ReliabilityEngine.KEY_WP_NEXT_SCHEDULED_MS, 0L).apply()
            return
        }
        val mode = prefs.getString(KEY_WP_MODE, "shuffle") ?: "shuffle"
        val nextMs = if (mode == "day_wise") {
            Calendar.getInstance().apply {
                add(Calendar.DAY_OF_YEAR, 1)
                set(Calendar.HOUR_OF_DAY, 0)
                set(Calendar.MINUTE, 5)
                set(Calendar.SECOND, 0)
            }.timeInMillis
        } else {
            val intervalMins = prefs.getInt(KEY_WP_INTERVAL_MINS, 60).coerceAtLeast(15)
            System.currentTimeMillis() + intervalMins * 60_000L
        }
        prefs.edit().putLong(ReliabilityEngine.KEY_WP_NEXT_SCHEDULED_MS, nextMs).apply()
    }
}
