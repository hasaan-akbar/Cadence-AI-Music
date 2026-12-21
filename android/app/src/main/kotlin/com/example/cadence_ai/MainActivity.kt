package com.example.cadence_ai

import android.Manifest
import android.app.NotificationManager
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

class MainActivity : AudioServiceActivity() {
    companion object {
        private const val CHANNEL_NAME = "com.cadence_ai/permissions"
        private const val PREFS_NAME = "cadence_ai_permissions_prefs"
        private const val REQUEST_CODE_PERMISSION = 4107
        private const val MEDIA_NOTIFICATION_CHANNEL_ID =
            "com.cadenceai.music.channel.audio"
    }

    private var pendingPermissionResult: MethodChannel.Result? = null
    private var pendingPermissionKey: String? = null
    private var pendingAndroidPermission: String? = null
    private var localMusicHandler: LocalMusicChannelHandler? = null
    private var secureStorageHandler: SecureStorageChannelHandler? = null
    private var visualizerHandler: AudioVisualizerChannelHandler? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            CHANNEL_NAME
        ).setMethodCallHandler { call, result ->
            handlePermissionMethod(call, result)
        }

        val musicHandler = LocalMusicChannelHandler(this)
        localMusicHandler = musicHandler
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            LocalMusicChannelHandler.CHANNEL_NAME
        ).setMethodCallHandler(musicHandler)
        EventChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            LocalMusicChannelHandler.SCAN_PROGRESS_CHANNEL_NAME
        ).setStreamHandler(musicHandler.scanProgressStreamHandler)

        val storageHandler = SecureStorageChannelHandler(this)
        secureStorageHandler = storageHandler
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            SecureStorageChannelHandler.CHANNEL_NAME
        ).setMethodCallHandler(storageHandler)

        val audioVisualizer = AudioVisualizerChannelHandler(this)
        visualizerHandler = audioVisualizer
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            AudioVisualizerChannelHandler.METHOD_CHANNEL_NAME
        ).setMethodCallHandler(audioVisualizer)
        EventChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            AudioVisualizerChannelHandler.EVENT_CHANNEL_NAME
        ).setStreamHandler(audioVisualizer.streamHandler)
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (localMusicHandler?.onActivityResult(requestCode, resultCode, data) == true) {
            return
        }
        super.onActivityResult(requestCode, resultCode, data)
    }

    override fun onDestroy() {
        visualizerHandler?.dispose()
        visualizerHandler = null
        localMusicHandler?.dispose()
        localMusicHandler = null
        secureStorageHandler = null
        super.onDestroy()
    }

    private fun handlePermissionMethod(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "checkStatus" -> {
                val permissionKey = call.argument<String>("permission")
                if (permissionKey == null) {
                    result.error("INVALID_ARGS", "Missing permission key", null)
                    return
                }
                result.success(checkPermissionStatus(permissionKey))
            }

            "requestPermission" -> {
                val permissionKey = call.argument<String>("permission")
                if (permissionKey == null) {
                    result.error("INVALID_ARGS", "Missing permission key", null)
                    return
                }
                requestRuntimePermission(permissionKey, result)
            }

            "openAppSettings" -> {
                val permissionKey = call.argument<String>("permission")
                val channelId = call.argument<String>("channelId")
                result.success(openSystemSettings(permissionKey, channelId))
            }

            "checkNotificationAvailability" -> {
                val channelId = call.argument<String>("channelId")
                    ?: MEDIA_NOTIFICATION_CHANNEL_ID
                result.success(checkNotificationAvailability(channelId))
            }

            else -> result.notImplemented()
        }
    }

    private fun resolveAndroidPermission(permissionKey: String): String? {
        return when (permissionKey) {
            "notifications" -> {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                    Manifest.permission.POST_NOTIFICATIONS
                } else {
                    null
                }
            }

            "microphone" -> Manifest.permission.RECORD_AUDIO
            "storage" -> {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                    Manifest.permission.READ_MEDIA_AUDIO
                } else {
                    Manifest.permission.READ_EXTERNAL_STORAGE
                }
            }

            else -> null
        }
    }

    private fun checkPermissionStatus(permissionKey: String): String {
        if (permissionKey == "notifications") {
            return checkEffectiveNotificationPermissionStatus(MEDIA_NOTIFICATION_CHANNEL_ID)
        }

        val androidPermission = resolveAndroidPermission(permissionKey)
            ?: return "unavailable"

        val granted = ContextCompat.checkSelfPermission(this, androidPermission) ==
            PackageManager.PERMISSION_GRANTED
        if (granted) {
            return "granted"
        }

        if (ActivityCompat.shouldShowRequestPermissionRationale(this, androidPermission)) {
            return "denied"
        }

        val requestedBefore = getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            .getBoolean("requested_$permissionKey", false)
        return if (requestedBefore) "permanentlyDenied" else "notDetermined"
    }

    private fun checkRawNotificationRuntimeStatus(): String {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) {
            return "notRequired"
        }
        val granted = ContextCompat.checkSelfPermission(
            this,
            Manifest.permission.POST_NOTIFICATIONS
        ) == PackageManager.PERMISSION_GRANTED
        if (granted) {
            return "granted"
        }
        if (ActivityCompat.shouldShowRequestPermissionRationale(
                this,
                Manifest.permission.POST_NOTIFICATIONS
            )
        ) {
            return "denied"
        }
        val requestedBefore = getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            .getBoolean("requested_notifications", false)
        return if (requestedBefore) "permanentlyDenied" else "notDetermined"
    }

    private fun checkEffectiveNotificationPermissionStatus(channelId: String): String {
        val runtimeStatus = checkRawNotificationRuntimeStatus()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
            runtimeStatus != "granted"
        ) {
            return runtimeStatus
        }
        if (!areAppNotificationsEnabled() || !isNotificationChannelEnabled(channelId)) {
            return "permanentlyDenied"
        }
        return "granted"
    }

    private fun checkNotificationAvailability(channelId: String): Map<String, Any> {
        val runtimeStatus = checkRawNotificationRuntimeStatus()
        val appEnabled = areAppNotificationsEnabled()
        val channelEnabled = isNotificationChannelEnabled(channelId)
        val availabilityStatus = when {
            Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
                runtimeStatus != "granted" -> "permissionDenied"
            !appEnabled -> "appNotificationsDisabled"
            !channelEnabled -> "mediaChannelDisabled"
            else -> "available"
        }
        return mapOf(
            "status" to availabilityStatus,
            "runtimePermission" to runtimeStatus,
            "appNotificationsEnabled" to appEnabled,
            "mediaChannelEnabled" to channelEnabled,
            "channelId" to channelId
        )
    }

    private fun requestRuntimePermission(
        permissionKey: String,
        result: MethodChannel.Result
    ) {
        if (permissionKey == "notifications" &&
            Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU
        ) {
            val enabled = areAppNotificationsEnabled() &&
                isNotificationChannelEnabled(MEDIA_NOTIFICATION_CHANNEL_ID)
            result.success(if (enabled) "granted" else "permanentlyDenied")
            return
        }

        val androidPermission = resolveAndroidPermission(permissionKey)
        if (androidPermission == null) {
            result.success("unavailable")
            return
        }

        if (ContextCompat.checkSelfPermission(this, androidPermission) ==
            PackageManager.PERMISSION_GRANTED
        ) {
            result.success("granted")
            return
        }

        if (pendingPermissionResult != null) {
            result.error(
                "ALREADY_IN_PROGRESS",
                "Another runtime permission request is currently active.",
                null
            )
            return
        }

        getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            .edit()
            .putBoolean("requested_$permissionKey", true)
            .apply()

        pendingPermissionResult = result
        pendingPermissionKey = permissionKey
        pendingAndroidPermission = androidPermission

        ActivityCompat.requestPermissions(
            this,
            arrayOf(androidPermission),
            REQUEST_CODE_PERMISSION
        )
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        if (requestCode == REQUEST_CODE_PERMISSION) {
            val callback = pendingPermissionResult
            val requestedAndroidPermission = pendingAndroidPermission
            pendingPermissionResult = null
            pendingPermissionKey = null
            pendingAndroidPermission = null

            if (callback != null) {
                val granted = grantResults.isNotEmpty() &&
                    grantResults[0] == PackageManager.PERMISSION_GRANTED
                val status = when {
                    granted -> "granted"
                    requestedAndroidPermission != null &&
                        ActivityCompat.shouldShowRequestPermissionRationale(
                            this,
                            requestedAndroidPermission
                        ) -> "denied"
                    else -> "permanentlyDenied"
                }
                callback.success(status)
            }
            return
        }
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
    }

    private fun areAppNotificationsEnabled(): Boolean {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
            val manager = getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
            manager?.areNotificationsEnabled() ?: true
        } else {
            true
        }
    }

    private fun isNotificationChannelEnabled(channelId: String): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) {
            return true
        }
        val manager = getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
            ?: return true
        val channel = manager.getNotificationChannel(channelId) ?: return true
        return channel.importance != NotificationManager.IMPORTANCE_NONE
    }

    private fun openSystemSettings(
        permissionKey: String?,
        channelId: String? = null
    ): Boolean {
        return try {
            val intent = if (
                permissionKey == "notifications" &&
                Build.VERSION.SDK_INT >= Build.VERSION_CODES.O
            ) {
                val manager = getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
                val targetChannelId = channelId?.takeIf { it.isNotBlank() }
                if (targetChannelId != null &&
                    manager?.getNotificationChannel(targetChannelId) != null
                ) {
                    Intent(Settings.ACTION_CHANNEL_NOTIFICATION_SETTINGS).apply {
                        putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
                        putExtra(Settings.EXTRA_CHANNEL_ID, targetChannelId)
                    }
                } else {
                    Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).apply {
                        putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
                    }
                }
            } else {
                Intent(
                    Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                    Uri.fromParts("package", packageName, null)
                )
            }
            intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            startActivity(intent)
            true
        } catch (_: Exception) {
            try {
                val fallback = if (
                    permissionKey == "notifications" &&
                    Build.VERSION.SDK_INT >= Build.VERSION_CODES.O
                ) {
                    Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).apply {
                        putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
                    }
                } else {
                    Intent(
                        Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                        Uri.fromParts("package", packageName, null)
                    )
                }
                fallback.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                startActivity(fallback)
                true
            } catch (_: Exception) {
                try {
                    val detailsFallback = Intent(
                        Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                        Uri.fromParts("package", packageName, null)
                    )
                    detailsFallback.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                    startActivity(detailsFallback)
                    true
                } catch (_: Exception) {
                    false
                }
            }
        }
    }
}
