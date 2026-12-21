package com.example.cadence_ai

import android.Manifest
import android.app.Activity
import android.content.ContentUris
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.media.MediaMetadataRetriever
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.MediaStore
import android.provider.OpenableColumns
import android.util.Size
import androidx.core.content.ContextCompat
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileOutputStream
import java.security.MessageDigest
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors

/**
 * Native Android Storage Access Framework (SAF) picker and off-UI-thread
 * audio metadata extractor for Cadence AI Local Music Import & Playback.
 *
 * Uses `ACTION_OPEN_DOCUMENT` with `takePersistableUriPermission` so selected
 * audio files are referenced directly via persistable `content://` URIs
 * without copying large audio binaries or requesting broad storage access.
 */
class LocalMusicChannelHandler(private val activity: Activity) :
    MethodChannel.MethodCallHandler {

    companion object {
        const val CHANNEL_NAME = "com.cadence_ai/local_music"
        const val SCAN_PROGRESS_CHANNEL_NAME = "com.cadence_ai/local_music_scan_progress"
        const val REQUEST_CODE_PICK_AUDIO = 4208
        private const val ARTWORK_DIR_NAME = "local_music_art"
        private const val PROGRESS_EMIT_BATCH_SIZE = 25
        private const val MAX_ARTWORK_DIMENSION = 512
        private const val MAX_EMBEDDED_ART_BYTES = 8 * 1024 * 1024 // 8 MiB safety cap
        private const val JPEG_QUALITY = 85
    }

    private val backgroundExecutor: ExecutorService = Executors.newSingleThreadExecutor()
    private val mainHandler = Handler(Looper.getMainLooper())
    private var pendingPickResult: MethodChannel.Result? = null
    @Volatile
    private var scanProgressSink: EventChannel.EventSink? = null

    val scanProgressStreamHandler: EventChannel.StreamHandler =
        object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                scanProgressSink = events
            }

            override fun onCancel(arguments: Any?) {
                scanProgressSink = null
            }
        }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "scanDeviceAudio" -> handleScanDeviceAudio(result)
            "pickAudioFiles" -> handlePickAudioFiles(result)
            "extractMetadataBatch" -> {
                val uris = call.argument<List<String>>("uris") ?: emptyList()
                handleExtractMetadataBatch(uris, result)
            }
            "extractArtworkBatch" -> {
                val items = call.argument<List<Map<String, Any?>>>("items") ?: emptyList()
                handleExtractArtworkBatch(items, result)
            }
            "checkUrisAccessible" -> {
                val uris = call.argument<List<String>>("uris") ?: emptyList()
                handleCheckUrisAccessible(uris, result)
            }
            "releaseUriPermission" -> {
                val uriString = call.argument<String>("uri")
                val artworkPath = call.argument<String>("artworkPath")
                handleReleaseUriPermission(uriString, artworkPath, result)
            }
            "getStorageDirectory" -> {
                result.success(activity.filesDir.absolutePath)
            }
            else -> result.notImplemented()
        }
    }

    private fun hasAudioReadPermission(): Boolean {
        val permission = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            Manifest.permission.READ_MEDIA_AUDIO
        } else {
            Manifest.permission.READ_EXTERNAL_STORAGE
        }
        return ContextCompat.checkSelfPermission(activity, permission) ==
            PackageManager.PERMISSION_GRANTED
    }

    private fun emitScanProgress(
        totalDiscovered: Int,
        processedCount: Int,
        failedCount: Int,
        isComplete: Boolean
    ) {
        val sink = scanProgressSink ?: return
        val payload = mapOf(
            "totalDiscovered" to totalDiscovered,
            "processedCount" to processedCount,
            "failedCount" to failedCount,
            "isComplete" to isComplete
        )
        mainHandler.post {
            try {
                sink.success(payload)
            } catch (_: Exception) {
                // Ignore if listener detached mid-scan.
            }
        }
    }

    /**
     * Queries the complete Android MediaStore external audio collection on a
     * background thread without folder restrictions, IS_MUSIC filters, or
     * arbitrary row limits.
     */
    private fun handleScanDeviceAudio(result: MethodChannel.Result) {
        if (!hasAudioReadPermission()) {
            result.error(
                "PERMISSION_DENIED",
                "Audio permission is required to scan your device music library.",
                null
            )
            return
        }

        backgroundExecutor.execute {
            try {
                val collection = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                    MediaStore.Audio.Media.getContentUri(MediaStore.VOLUME_EXTERNAL)
                } else {
                    MediaStore.Audio.Media.EXTERNAL_CONTENT_URI
                }

                val projection = mutableListOf(
                    MediaStore.Audio.Media._ID,
                    MediaStore.Audio.Media.DISPLAY_NAME,
                    MediaStore.Audio.Media.TITLE,
                    MediaStore.Audio.Media.ARTIST,
                    MediaStore.Audio.Media.ALBUM,
                    MediaStore.Audio.Media.ALBUM_ID,
                    MediaStore.Audio.Media.DURATION,
                    MediaStore.Audio.Media.SIZE,
                    MediaStore.Audio.Media.MIME_TYPE,
                    MediaStore.Audio.Media.TRACK,
                    MediaStore.Audio.Media.DATE_ADDED
                )
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                    projection.add(MediaStore.Audio.Media.RELATIVE_PATH)
                }

                val selection = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                    "${MediaStore.MediaColumns.IS_PENDING} = 0 AND ${MediaStore.MediaColumns.IS_TRASHED} = 0"
                } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                    "${MediaStore.MediaColumns.IS_PENDING} = 0"
                } else {
                    null
                }

                val sortOrder = "${MediaStore.Audio.Media.DATE_ADDED} DESC, ${MediaStore.Audio.Media._ID} DESC"

                val cursor = try {
                    activity.contentResolver.query(
                        collection,
                        projection.toTypedArray(),
                        selection,
                        null,
                        sortOrder
                    )
                } catch (_: Exception) {
                    // Fallback for OEM MediaStore builds that reject IS_PENDING/IS_TRASHED filters.
                    activity.contentResolver.query(
                        MediaStore.Audio.Media.EXTERNAL_CONTENT_URI,
                        projection.toTypedArray(),
                        null,
                        null,
                        sortOrder
                    )
                }

                if (cursor == null) {
                    emitScanProgress(0, 0, 0, true)
                    mainHandler.post {
                        result.success(
                            mapOf(
                                "totalDiscovered" to 0,
                                "failedCount" to 0,
                                "tracks" to emptyList<Map<String, Any?>>()
                            )
                        )
                    }
                    return@execute
                }

                val tracks = ArrayList<Map<String, Any?>>(cursor.count.coerceAtLeast(0))
                val albumArtSessionCache = HashMap<Long, String?>()
                var totalDiscovered = 0
                var processedCount = 0
                var failedCount = 0

                cursor.use { c ->
                    totalDiscovered = c.count.coerceAtLeast(0)
                    emitScanProgress(totalDiscovered, 0, 0, false)

                    val idCol = c.getColumnIndex(MediaStore.Audio.Media._ID)
                    val displayNameCol = c.getColumnIndex(MediaStore.Audio.Media.DISPLAY_NAME)
                    val titleCol = c.getColumnIndex(MediaStore.Audio.Media.TITLE)
                    val artistCol = c.getColumnIndex(MediaStore.Audio.Media.ARTIST)
                    val albumCol = c.getColumnIndex(MediaStore.Audio.Media.ALBUM)
                    val albumIdCol = c.getColumnIndex(MediaStore.Audio.Media.ALBUM_ID)
                    val durationCol = c.getColumnIndex(MediaStore.Audio.Media.DURATION)
                    val sizeCol = c.getColumnIndex(MediaStore.Audio.Media.SIZE)
                    val mimeCol = c.getColumnIndex(MediaStore.Audio.Media.MIME_TYPE)
                    val trackCol = c.getColumnIndex(MediaStore.Audio.Media.TRACK)
                    val dateAddedCol = c.getColumnIndex(MediaStore.Audio.Media.DATE_ADDED)
                    val relPathCol = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                        c.getColumnIndex(MediaStore.Audio.Media.RELATIVE_PATH)
                    } else {
                        -1
                    }

                    while (c.moveToNext()) {
                        processedCount++
                        try {
                            if (idCol < 0 || c.isNull(idCol)) {
                                failedCount++
                                continue
                            }
                            val mediaId = c.getLong(idCol)
                            val contentUri = ContentUris.withAppendedId(
                                MediaStore.Audio.Media.EXTERNAL_CONTENT_URI,
                                mediaId
                            ).toString()

                            val displayName = if (displayNameCol >= 0 && !c.isNull(displayNameCol)) {
                                c.getString(displayNameCol)?.trim()
                            } else {
                                null
                            }
                            val rawTitle = if (titleCol >= 0 && !c.isNull(titleCol)) {
                                c.getString(titleCol)?.trim()
                            } else {
                                null
                            }
                            val rawArtist = if (artistCol >= 0 && !c.isNull(artistCol)) {
                                normalizeMediaStoreTag(c.getString(artistCol))
                            } else {
                                null
                            }
                            val rawAlbum = if (albumCol >= 0 && !c.isNull(albumCol)) {
                                normalizeMediaStoreTag(c.getString(albumCol))
                            } else {
                                null
                            }
                            val albumId = if (albumIdCol >= 0 && !c.isNull(albumIdCol)) {
                                c.getLong(albumIdCol)
                            } else {
                                -1L
                            }
                            val durationMs = if (durationCol >= 0 && !c.isNull(durationCol)) {
                                c.getLong(durationCol).coerceAtLeast(0L)
                            } else {
                                0L
                            }
                            val sizeBytes = if (sizeCol >= 0 && !c.isNull(sizeCol)) {
                                c.getLong(sizeCol).coerceAtLeast(0L)
                            } else {
                                0L
                            }
                            val mimeType = if (mimeCol >= 0 && !c.isNull(mimeCol)) {
                                c.getString(mimeCol)?.trim()
                            } else {
                                null
                            }
                            val rawTrack = if (trackCol >= 0 && !c.isNull(trackCol)) {
                                val t = c.getInt(trackCol)
                                if (t > 0) (t % 1000).takeIf { it > 0 } else null
                            } else {
                                null
                            }
                            val dateAddedSec = if (dateAddedCol >= 0 && !c.isNull(dateAddedCol)) {
                                c.getLong(dateAddedCol).coerceAtLeast(0L)
                            } else {
                                0L
                            }
                            val relativePath = if (relPathCol >= 0 && !c.isNull(relPathCol)) {
                                c.getString(relPathCol)?.trim()
                            } else {
                                null
                            }

                            val safeFileName = displayName?.takeIf { it.isNotEmpty() }
                                ?: rawTitle?.takeIf { it.isNotEmpty() }
                                ?: "audio_$mediaId"

                            val artworkPath = resolveTrackArtwork(
                                uriString = contentUri,
                                albumId = albumId,
                                albumArtSessionCache = albumArtSessionCache
                            )

                            tracks.add(
                                mapOf(
                                    "mediaStoreId" to mediaId,
                                    "uri" to contentUri,
                                    "fileName" to safeFileName,
                                    "title" to normalizeMediaStoreTag(rawTitle),
                                    "artist" to rawArtist,
                                    "album" to rawAlbum,
                                    "albumId" to if (albumId > 0L) albumId else null,
                                    "durationMs" to durationMs,
                                    "sizeBytes" to sizeBytes,
                                    "mimeType" to mimeType,
                                    "trackNumber" to rawTrack,
                                    "dateAddedSeconds" to dateAddedSec,
                                    "relativePath" to relativePath,
                                    "artworkPath" to artworkPath
                                )
                            )
                        } catch (_: Exception) {
                            failedCount++
                        }

                        if (processedCount % PROGRESS_EMIT_BATCH_SIZE == 0 ||
                            processedCount == totalDiscovered
                        ) {
                            emitScanProgress(totalDiscovered, processedCount, failedCount, false)
                        }
                    }
                }

                emitScanProgress(totalDiscovered, processedCount, failedCount, true)
                mainHandler.post {
                    result.success(
                        mapOf(
                            "totalDiscovered" to totalDiscovered,
                            "failedCount" to failedCount,
                            "tracks" to tracks
                        )
                    )
                }
            } catch (e: SecurityException) {
                emitScanProgress(0, 0, 0, true)
                mainHandler.post {
                    result.error(
                        "PERMISSION_DENIED",
                        "Audio permission was denied or revoked during scanning.",
                        null
                    )
                }
            } catch (e: Exception) {
                emitScanProgress(0, 0, 0, true)
                mainHandler.post {
                    result.error(
                        "SCAN_FAILED",
                        "Unable to scan device audio library: ${e.message}",
                        null
                    )
                }
            }
        }
    }

    private fun normalizeMediaStoreTag(raw: String?): String? {
        val trimmed = raw?.trim() ?: return null
        if (trimmed.isEmpty() || trimmed.equals("<unknown>", ignoreCase = true)) {
            return null
        }
        return trimmed
    }

    private fun handlePickAudioFiles(result: MethodChannel.Result) {
        if (pendingPickResult != null) {
            result.error(
                "PICKER_ACTIVE",
                "Another audio file picker session is already open.",
                null
            )
            return
        }

        try {
            val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                addCategory(Intent.CATEGORY_OPENABLE)
                type = "audio/*"
                putExtra(
                    Intent.EXTRA_MIME_TYPES,
                    arrayOf(
                        "audio/mpeg",
                        "audio/mp4",
                        "audio/x-m4a",
                        "audio/aac",
                        "audio/wav",
                        "audio/x-wav",
                        "audio/flac",
                        "audio/x-flac",
                        "audio/ogg",
                        "audio/opus",
                        "application/ogg",
                        "audio/*"
                    )
                )
                putExtra(Intent.EXTRA_ALLOW_MULTIPLE, true)
                addFlags(
                    Intent.FLAG_GRANT_READ_URI_PERMISSION or
                        Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION
                )
            }

            pendingPickResult = result
            activity.startActivityForResult(intent, REQUEST_CODE_PICK_AUDIO)
        } catch (e: Exception) {
            pendingPickResult = null
            result.error(
                "PICKER_UNAVAILABLE",
                "Unable to open the Android file picker: ${e.message}",
                null
            )
        }
    }

    fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        if (requestCode != REQUEST_CODE_PICK_AUDIO) {
            return false
        }

        val callback = pendingPickResult
        pendingPickResult = null
        if (callback == null) {
            return true
        }

        if (resultCode != Activity.RESULT_OK || data == null) {
            callback.success(
                mapOf(
                    "cancelled" to true,
                    "files" to emptyList<Map<String, Any?>>()
                )
            )
            return true
        }

        val selectedUris = LinkedHashSet<Uri>()
        val clipData = data.clipData
        if (clipData != null && clipData.itemCount > 0) {
            for (i in 0 until clipData.itemCount) {
                val itemUri = clipData.getItemAt(i)?.uri
                if (itemUri != null) {
                    selectedUris.add(itemUri)
                }
            }
        } else {
            val singleUri = data.data
            if (singleUri != null) {
                selectedUris.add(singleUri)
            }
        }

        val takeFlags = data.flags and Intent.FLAG_GRANT_READ_URI_PERMISSION
        val effectiveFlags = if (takeFlags != 0) {
            takeFlags
        } else {
            Intent.FLAG_GRANT_READ_URI_PERMISSION
        }

        backgroundExecutor.execute {
            val pickedFiles = mutableListOf<Map<String, Any?>>()
            for (uri in selectedUris) {
                var persistableGranted = false
                try {
                    activity.contentResolver.takePersistableUriPermission(uri, effectiveFlags)
                    persistableGranted = true
                } catch (_: SecurityException) {
                    // Some third-party document providers do not support persistable flags.
                    persistableGranted = false
                } catch (_: Exception) {
                    persistableGranted = false
                }

                val info = queryOpenableInfo(uri)
                pickedFiles.add(
                    mapOf(
                        "uri" to uri.toString(),
                        "fileName" to info.displayName,
                        "mimeType" to info.mimeType,
                        "sizeBytes" to info.sizeBytes,
                        "hasPersistablePermission" to persistableGranted
                    )
                )
            }

            mainHandler.post {
                callback.success(
                    mapOf(
                        "cancelled" to false,
                        "files" to pickedFiles
                    )
                )
            }
        }

        return true
    }

    private fun handleExtractMetadataBatch(
        uris: List<String>,
        result: MethodChannel.Result
    ) {
        if (uris.isEmpty()) {
            result.success(emptyList<Map<String, Any?>>())
            return
        }

        backgroundExecutor.execute {
            val extracted = mutableListOf<Map<String, Any?>>()
            for (uriString in uris) {
                extracted.add(extractSingleMetadata(uriString))
            }
            mainHandler.post {
                result.success(extracted)
            }
        }
    }

    private fun extractSingleMetadata(uriString: String): Map<String, Any?> {
        val uri = Uri.parse(uriString)
        val openable = queryOpenableInfo(uri)
        val retriever = MediaMetadataRetriever()

        var title: String? = null
        var artist: String? = null
        var album: String? = null
        var durationMs = 0L
        var trackNumber: Int? = null
        var mimeType = openable.mimeType
        var artworkPath: String? = null
        var readable = true

        try {
            if (uri.scheme == "file" && uri.path != null) {
                retriever.setDataSource(uri.path)
            } else if (uri.scheme.isNullOrEmpty()) {
                retriever.setDataSource(uriString)
            } else {
                retriever.setDataSource(activity, uri)
            }

            title = retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_TITLE)
                ?.trim()
                ?.takeIf { it.isNotEmpty() }
            artist = (retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_ARTIST)
                ?: retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_ALBUMARTIST))
                ?.trim()
                ?.takeIf { it.isNotEmpty() }
            album = retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_ALBUM)
                ?.trim()
                ?.takeIf { it.isNotEmpty() }

            val rawDuration = retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_DURATION)
            durationMs = rawDuration?.toLongOrNull()?.coerceAtLeast(0L) ?: 0L

            val rawTrackNo = retriever.extractMetadata(
                MediaMetadataRetriever.METADATA_KEY_CD_TRACK_NUMBER
            )
            trackNumber = parseTrackNumber(rawTrackNo)

            val retrievedMime = retriever.extractMetadata(
                MediaMetadataRetriever.METADATA_KEY_MIMETYPE
            )?.trim()
            if (!retrievedMime.isNullOrEmpty()) {
                mimeType = retrievedMime
            }

            val artBytes = try {
                retriever.embeddedPicture
            } catch (_: Exception) {
                null
            }
            if (artBytes != null && artBytes.isNotEmpty()) {
                artworkPath = persistArtworkThumbnail(uriString, artBytes)
            }
        } catch (_: SecurityException) {
            readable = false
        } catch (_: Exception) {
            // Keep partial OpenableColumns info; verify readability separately.
            readable = isUriReadable(uriString)
        } finally {
            try {
                retriever.release()
            } catch (_: Exception) {
                // Ignore retriever release errors.
            }
        }

        return mapOf(
            "uri" to uriString,
            "fileName" to openable.displayName,
            "mimeType" to mimeType,
            "sizeBytes" to openable.sizeBytes,
            "title" to title,
            "artist" to artist,
            "album" to album,
            "durationMs" to durationMs,
            "trackNumber" to trackNumber,
            "artworkPath" to artworkPath,
            "isAccessible" to readable
        )
    }

    private fun handleCheckUrisAccessible(
        uris: List<String>,
        result: MethodChannel.Result
    ) {
        if (uris.isEmpty()) {
            result.success(emptyMap<String, Boolean>())
            return
        }

        backgroundExecutor.execute {
            val status = HashMap<String, Boolean>(uris.size)
            for (uriString in uris) {
                status[uriString] = isUriReadable(uriString)
            }
            mainHandler.post {
                result.success(status)
            }
        }
    }

    private fun handleReleaseUriPermission(
        uriString: String?,
        artworkPath: String?,
        result: MethodChannel.Result
    ) {
        backgroundExecutor.execute {
            if (!uriString.isNullOrBlank()) {
                try {
                    val uri = Uri.parse(uriString)
                    if (uri.scheme == "content") {
                        activity.contentResolver.releasePersistableUriPermission(
                            uri,
                            Intent.FLAG_GRANT_READ_URI_PERMISSION
                        )
                    }
                } catch (_: Exception) {
                    // Permission may not have been persisted or was already revoked.
                }
            }

            // Only delete track-specific cached artwork thumbnails stored inside
            // app-private filesDir; preserve shared album_<id>.jpg artwork for
            // sibling tracks on the same album. Never delete the user's audio file.
            if (!artworkPath.isNullOrBlank()) {
                try {
                    val artDir = File(activity.filesDir, ARTWORK_DIR_NAME).canonicalPath
                    val candidate = File(artworkPath).canonicalFile
                    if (candidate.path.startsWith(artDir) &&
                        !candidate.name.startsWith("album_") &&
                        candidate.exists()
                    ) {
                        candidate.delete()
                    }
                } catch (_: Exception) {
                    // Best-effort thumbnail cleanup.
                }
            }

            mainHandler.post {
                result.success(true)
            }
        }
    }

    private fun isUriReadable(uriString: String): Boolean {
        if (uriString.isBlank()) return false
        return try {
            val uri = Uri.parse(uriString)
            when (uri.scheme) {
                "content" -> {
                    activity.contentResolver.openAssetFileDescriptor(uri, "r")?.use { true }
                        ?: false
                }
                "file" -> {
                    val path = uri.path ?: return false
                    val file = File(path)
                    file.exists() && file.canRead()
                }
                null, "" -> {
                    val file = File(uriString)
                    file.exists() && file.canRead()
                }
                else -> false
            }
        } catch (_: Exception) {
            false
        }
    }

    private data class OpenableInfo(
        val displayName: String,
        val mimeType: String?,
        val sizeBytes: Long
    )

    private fun queryOpenableInfo(uri: Uri): OpenableInfo {
        var displayName: String? = null
        var sizeBytes = 0L
        val mimeType = try {
            activity.contentResolver.getType(uri)
        } catch (_: Exception) {
            null
        }

        if (uri.scheme == "content") {
            try {
                activity.contentResolver.query(
                    uri,
                    arrayOf(OpenableColumns.DISPLAY_NAME, OpenableColumns.SIZE),
                    null,
                    null,
                    null
                )?.use { cursor ->
                    if (cursor.moveToFirst()) {
                        val nameIdx = cursor.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                        if (nameIdx >= 0) {
                            displayName = cursor.getString(nameIdx)
                        }
                        val sizeIdx = cursor.getColumnIndex(OpenableColumns.SIZE)
                        if (sizeIdx >= 0 && !cursor.isNull(sizeIdx)) {
                            sizeBytes = cursor.getLong(sizeIdx).coerceAtLeast(0L)
                        }
                    }
                }
            } catch (_: Exception) {
                // Fall back to URI segment parsing below.
            }
        } else if (uri.scheme == "file" || uri.scheme.isNullOrEmpty()) {
            val path = uri.path ?: uri.toString()
            val file = File(path)
            displayName = file.name
            if (file.exists()) {
                sizeBytes = file.length().coerceAtLeast(0L)
            }
        }

        val fallbackName = uri.lastPathSegment
            ?.substringAfterLast('/')
            ?.substringAfterLast(':')
            ?.trim()
            ?.takeIf { it.isNotEmpty() }
            ?: "Unknown Audio"

        return OpenableInfo(
            displayName = displayName?.trim()?.takeIf { it.isNotEmpty() } ?: fallbackName,
            mimeType = mimeType,
            sizeBytes = sizeBytes
        )
    }

    private fun parseTrackNumber(raw: String?): Int? {
        if (raw.isNullOrBlank()) return null
        val leading = raw.trim().substringBefore('/').trim()
        val parsed = leading.toIntOrNull()
        return if (parsed != null && parsed > 0) parsed else null
    }

    /**
     * Lazily extracts and caches artwork for a batch of existing local tracks
     * off the UI thread, reusing album-level cache files whenever possible.
     */
    private fun handleExtractArtworkBatch(
        items: List<Map<String, Any?>>,
        result: MethodChannel.Result
    ) {
        if (items.isEmpty()) {
            result.success(emptyMap<String, String?>())
            return
        }

        backgroundExecutor.execute {
            val albumArtSessionCache = HashMap<Long, String?>()
            val resolved = HashMap<String, String?>(items.size)
            for (item in items) {
                val uriString = (item["uri"] as? String)?.trim() ?: continue
                if (uriString.isEmpty()) continue
                val albumId = (item["albumId"] as? Number)?.toLong() ?: -1L
                resolved[uriString] = resolveTrackArtwork(
                    uriString = uriString,
                    albumId = albumId,
                    albumArtSessionCache = albumArtSessionCache
                )
            }
            mainHandler.post {
                result.success(resolved)
            }
        }
    }

    /**
     * Resolves and caches artwork for a local track in `filesDir/local_music_art/`:
     * 1. Album-level disk & in-memory cache (`album_<albumId>.jpg`)
     * 2. Android MediaStore thumbnail (API 29+ `loadThumbnail` / legacy `albumart`)
     * 3. Embedded audio artwork (`MediaMetadataRetriever.embeddedPicture`)
     * 4. Track-specific disk cache (`track_<sha256_12>.jpg`) when `albumId <= 0`
     */
    private fun resolveTrackArtwork(
        uriString: String,
        albumId: Long,
        albumArtSessionCache: MutableMap<Long, String?>
    ): String? {
        val dir = ensureArtworkDir() ?: return null

        // 1. Album-level cache & extraction
        if (albumId > 0L) {
            if (albumArtSessionCache.containsKey(albumId)) {
                return albumArtSessionCache[albumId]
            }
            val albumFile = File(dir, "album_$albumId.jpg")
            if (isValidCachedImageFile(albumFile)) {
                val path = albumFile.absolutePath
                albumArtSessionCache[albumId] = path
                return path
            }

            // Try official Android MediaStore thumbnail first, then embedded picture.
            val extractedPath = extractMediaStoreArtwork(uriString, albumId, albumFile)
                ?: extractEmbeddedArtwork(uriString, albumFile)
            albumArtSessionCache[albumId] = extractedPath
            if (extractedPath != null) {
                return extractedPath
            }
        }

        // 2. Track-specific fallback cache & embedded artwork extraction
        val trackFile = File(dir, "track_${shortHash(uriString)}.jpg")
        if (isValidCachedImageFile(trackFile)) {
            return trackFile.absolutePath
        }
        return extractEmbeddedArtwork(uriString, trackFile)
    }

    private fun extractMediaStoreArtwork(
        uriString: String,
        albumId: Long,
        targetFile: File
    ): String? {
        return try {
            val bitmap: Bitmap? = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                try {
                    activity.contentResolver.loadThumbnail(
                        Uri.parse(uriString),
                        Size(MAX_ARTWORK_DIMENSION, MAX_ARTWORK_DIMENSION),
                        null
                    )
                } catch (_: Exception) {
                    null
                }
            } else if (albumId > 0L) {
                val albumArtUri = ContentUris.withAppendedId(
                    Uri.parse("content://media/external/audio/albumart"),
                    albumId
                )
                activity.contentResolver.openInputStream(albumArtUri)?.use { stream ->
                    decodeDownscaledBitmap(stream.readBytes())
                }
            } else {
                null
            }

            if (bitmap == null) return null
            try {
                writeBitmapAtomically(bitmap, targetFile)
            } finally {
                bitmap.recycle()
            }
        } catch (_: Exception) {
            null
        }
    }

    private fun extractEmbeddedArtwork(uriString: String, targetFile: File): String? {
        val retriever = MediaMetadataRetriever()
        return try {
            val uri = Uri.parse(uriString)
            if (uri.scheme == "content") {
                retriever.setDataSource(activity, uri)
            } else {
                val path = uri.path ?: uriString
                retriever.setDataSource(path)
            }
            val rawBytes = retriever.embeddedPicture
            if (rawBytes == null || rawBytes.isEmpty() || rawBytes.size > MAX_EMBEDDED_ART_BYTES) {
                return null
            }
            val bitmap = decodeDownscaledBitmap(rawBytes) ?: return null
            try {
                writeBitmapAtomically(bitmap, targetFile)
            } finally {
                bitmap.recycle()
            }
        } catch (_: Exception) {
            null
        } finally {
            try {
                retriever.release()
            } catch (_: Exception) {
                // Ignore native retriever release errors.
            }
        }
    }

    private fun decodeDownscaledBitmap(bytes: ByteArray): Bitmap? {
        if (bytes.isEmpty() || bytes.size > MAX_EMBEDDED_ART_BYTES) return null
        return try {
            val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
            BitmapFactory.decodeByteArray(bytes, 0, bytes.size, bounds)
            if (bounds.outWidth <= 0 || bounds.outHeight <= 0) {
                return null // Corrupted or unsupported image data
            }

            var sampleSize = 1
            while ((bounds.outWidth / sampleSize) > MAX_ARTWORK_DIMENSION * 2 ||
                (bounds.outHeight / sampleSize) > MAX_ARTWORK_DIMENSION * 2
            ) {
                sampleSize *= 2
            }

            val decodeOpts = BitmapFactory.Options().apply {
                inSampleSize = sampleSize
                inPreferredConfig = Bitmap.Config.RGB_565
            }
            val decoded = BitmapFactory.decodeByteArray(bytes, 0, bytes.size, decodeOpts)
                ?: return null

            if (decoded.width > MAX_ARTWORK_DIMENSION || decoded.height > MAX_ARTWORK_DIMENSION) {
                val scale = MAX_ARTWORK_DIMENSION.toFloat() /
                    maxOf(decoded.width, decoded.height).toFloat()
                val targetW = (decoded.width * scale).toInt().coerceAtLeast(1)
                val targetH = (decoded.height * scale).toInt().coerceAtLeast(1)
                val scaled = Bitmap.createScaledBitmap(decoded, targetW, targetH, true)
                if (scaled !== decoded) {
                    decoded.recycle()
                }
                scaled
            } else {
                decoded
            }
        } catch (_: Exception) {
            null
        }
    }

    private fun writeBitmapAtomically(bitmap: Bitmap, targetFile: File): String? {
        val tempFile = File(targetFile.parentFile, "${targetFile.name}.tmp")
        return try {
            FileOutputStream(tempFile).use { out ->
                val ok = bitmap.compress(Bitmap.CompressFormat.JPEG, JPEG_QUALITY, out)
                out.flush()
                if (!ok) {
                    tempFile.delete()
                    return null
                }
            }
            if (targetFile.exists()) {
                targetFile.delete()
            }
            if (tempFile.renameTo(targetFile) && targetFile.length() > 0L) {
                targetFile.absolutePath
            } else {
                tempFile.delete()
                null
            }
        } catch (_: Exception) {
            tempFile.delete()
            null
        }
    }

    private fun isValidCachedImageFile(file: File): Boolean {
        if (!file.exists() || file.length() <= 0L) return false
        return try {
            val opts = BitmapFactory.Options().apply { inJustDecodeBounds = true }
            BitmapFactory.decodeFile(file.absolutePath, opts)
            if (opts.outWidth > 0 && opts.outHeight > 0) {
                true
            } else {
                // Remove corrupted cache file so it can be re-extracted cleanly.
                file.delete()
                false
            }
        } catch (_: Exception) {
            false
        }
    }

    private fun ensureArtworkDir(): File? {
        return try {
            val dir = File(activity.filesDir, ARTWORK_DIR_NAME)
            if (!dir.exists()) {
                dir.mkdirs()
            }
            dir
        } catch (_: Exception) {
            null
        }
    }

    private fun shortHash(input: String): String {
        return MessageDigest.getInstance("SHA-256")
            .digest(input.toByteArray(Charsets.UTF_8))
            .take(12)
            .joinToString("") { "%02x".format(it) }
    }

    private fun persistArtworkThumbnail(uriString: String, bytes: ByteArray): String? {
        val dir = ensureArtworkDir() ?: return null
        val targetFile = File(dir, "track_${shortHash(uriString)}.jpg")
        if (isValidCachedImageFile(targetFile)) {
            return targetFile.absolutePath
        }
        val bitmap = decodeDownscaledBitmap(bytes) ?: return null
        return try {
            writeBitmapAtomically(bitmap, targetFile)
        } finally {
            bitmap.recycle()
        }
    }

    fun dispose() {
        backgroundExecutor.shutdown()
    }
}
