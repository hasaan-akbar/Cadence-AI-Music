package com.example.cadence_ai

import android.Manifest
import android.app.Activity
import android.content.pm.PackageManager
import android.media.audiofx.Visualizer
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import androidx.core.content.ContextCompat
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import kotlin.math.hypot
import kotlin.math.ln
import kotlin.math.max
import kotlin.math.min

/**
 * Native Android [Visualizer] FFT bridge attached to `just_audio`'s active
 * `audioSessionId`.
 *
 * Captures real FFT spectrum magnitudes off the Flutter UI thread, groups them
 * into 16 logarithmically-spaced bass/mid/treble bands normalized to `[0.0, 1.0]`,
 * throttles emissions to ~25 FPS (~40ms), and releases native resources cleanly
 * on track/session switches, pause/stop, or stream cancellation.
 */
class AudioVisualizerChannelHandler(private val activity: Activity) :
    MethodChannel.MethodCallHandler {

    companion object {
        const val METHOD_CHANNEL_NAME = "com.cadence_ai/audio_visualizer"
        const val EVENT_CHANNEL_NAME = "com.cadence_ai/audio_visualizer_stream"
        private const val BAND_COUNT = 16
        private const val MIN_EMIT_INTERVAL_MS = 40L // ~25 FPS
    }

    private val mainHandler = Handler(Looper.getMainLooper())
    private val lock = Any()

    private var visualizer: Visualizer? = null
    private var attachedSessionId: Int = -1
    private var lastEmitElapsedMs: Long = 0L

    @Volatile
    private var eventSink: EventChannel.EventSink? = null

    val streamHandler: EventChannel.StreamHandler = object : EventChannel.StreamHandler {
        override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
            eventSink = events
        }

        override fun onCancel(arguments: Any?) {
            eventSink = null
            releaseVisualizerLocked()
        }
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "attach" -> {
                val sessionId = (call.argument<Number>("audioSessionId"))?.toInt() ?: -1
                result.success(attachSession(sessionId))
            }
            "setEnabled" -> {
                val enabled = call.argument<Boolean>("enabled") ?: false
                result.success(setCaptureEnabled(enabled))
            }
            "detach" -> {
                releaseVisualizerLocked()
                result.success(true)
            }
            "hasPermission" -> {
                result.success(hasRecordAudioPermission())
            }
            else -> result.notImplemented()
        }
    }

    private fun hasRecordAudioPermission(): Boolean {
        return ContextCompat.checkSelfPermission(
            activity,
            Manifest.permission.RECORD_AUDIO
        ) == PackageManager.PERMISSION_GRANTED
    }

    private fun attachSession(sessionId: Int): Map<String, Any?> {
        if (sessionId <= 0) {
            releaseVisualizerLocked()
            return mapOf(
                "attached" to false,
                "reason" to "invalid_session"
            )
        }
        if (!hasRecordAudioPermission()) {
            releaseVisualizerLocked()
            return mapOf(
                "attached" to false,
                "reason" to "permission_denied"
            )
        }

        synchronized(lock) {
            // Avoid creating duplicate Visualizer instances for the same session.
            if (visualizer != null && attachedSessionId == sessionId) {
                return try {
                    visualizer?.enabled = true
                    mapOf("attached" to true, "sessionId" to sessionId)
                } catch (_: Exception) {
                    releaseVisualizerInternal()
                    mapOf("attached" to false, "reason" to "capture_unavailable")
                }
            }

            releaseVisualizerInternal()

            return try {
                val instance = Visualizer(sessionId)
                val range = Visualizer.getCaptureSizeRange()
                val captureSize = range[1].coerceAtMost(1024).coerceAtLeast(range[0])
                instance.captureSize = captureSize

                val maxRate = Visualizer.getMaxCaptureRate()
                val targetRate = min(maxRate, 20000) // ~20 Hz native callback ceiling

                instance.setDataCaptureListener(
                    object : Visualizer.OnDataCaptureListener {
                        override fun onWaveFormDataCapture(
                            visualizer: Visualizer?,
                            waveform: ByteArray?,
                            samplingRate: Int
                        ) {
                            // FFT capture is used for frequency bands.
                        }

                        override fun onFftDataCapture(
                            visualizer: Visualizer?,
                            fft: ByteArray?,
                            samplingRate: Int
                        ) {
                            if (fft == null || fft.size < 4) return
                            val now = SystemClock.elapsedRealtime()
                            if (now - lastEmitElapsedMs < MIN_EMIT_INTERVAL_MS) return
                            lastEmitElapsedMs = now

                            val sink = eventSink ?: return
                            val bands = computeNormalizedBands(fft, BAND_COUNT)
                            mainHandler.post {
                                try {
                                    sink.success(bands)
                                } catch (_: Exception) {
                                    // Ignore if Flutter listener detached mid-frame.
                                }
                            }
                        }
                    },
                    targetRate,
                    false,
                    true
                )

                instance.enabled = true
                visualizer = instance
                attachedSessionId = sessionId
                mapOf("attached" to true, "sessionId" to sessionId)
            } catch (_: SecurityException) {
                releaseVisualizerInternal()
                mapOf("attached" to false, "reason" to "permission_denied")
            } catch (_: Throwable) {
                // OEM or DSP restriction: fail gracefully without interrupting playback.
                releaseVisualizerInternal()
                mapOf("attached" to false, "reason" to "capture_unavailable")
            }
        }
    }

    private fun setCaptureEnabled(enabled: Boolean): Boolean {
        synchronized(lock) {
            val instance = visualizer ?: return false
            return try {
                instance.enabled = enabled
                true
            } catch (_: Exception) {
                false
            }
        }
    }

    private fun releaseVisualizerLocked() {
        synchronized(lock) {
            releaseVisualizerInternal()
        }
    }

    private fun releaseVisualizerInternal() {
        val instance = visualizer
        visualizer = null
        attachedSessionId = -1
        if (instance != null) {
            try {
                instance.enabled = false
            } catch (_: Exception) {
                // Best-effort disable.
            }
            try {
                instance.release()
            } catch (_: Exception) {
                // Best-effort native release.
            }
        }
    }

    /**
     * Converts Android's signed-byte FFT output into [bandCount] logarithmically
     * spaced frequency bands (bass -> mids -> treble) normalized to `[0.0, 1.0]`.
     */
    private fun computeNormalizedBands(fft: ByteArray, bandCount: Int): List<Double> {
        val binCount = fft.size / 2
        if (binCount <= 2) {
            return List(bandCount) { 0.0 }
        }
        val bands = ArrayList<Double>(bandCount)
        val maxBin = binCount - 1

        for (band in 0 until bandCount) {
            val startRatio = band.toDouble() / bandCount.toDouble()
            val endRatio = (band + 1).toDouble() / bandCount.toDouble()
            // Logarithmic distribution gives richer bass & vocal-mid resolution.
            val startBin = max(1, (Math.pow(maxBin.toDouble(), startRatio)).toInt())
            val endBin = max(startBin + 1, min(maxBin, (Math.pow(maxBin.toDouble(), endRatio)).toInt()))

            var peakMagnitude = 0.0
            for (k in startBin until endBin) {
                val re = fft[2 * k].toDouble()
                val im = if (2 * k + 1 < fft.size) fft[2 * k + 1].toDouble() else 0.0
                val mag = hypot(re, im)
                if (mag > peakMagnitude) {
                    peakMagnitude = mag
                }
            }
            // Logarithmic dB-like normalization into [0.0, 1.0].
            val normalized = if (peakMagnitude <= 0.5) {
                0.0
            } else {
                (ln(1.0 + peakMagnitude) / ln(1.0 + 96.0)).coerceIn(0.0, 1.0)
            }
            bands.add(normalized)
        }
        return bands
    }

    fun dispose() {
        eventSink = null
        releaseVisualizerLocked()
    }
}
