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
import kotlin.math.ln
import kotlin.math.max
import kotlin.math.min
import kotlin.math.pow
import kotlin.math.sqrt

/**
 * Native Android [Visualizer] FFT bridge attached to `just_audio`'s active
 * `audioSessionId`.
 *
 * Captures real playback FFT spectrum data off the Flutter UI thread, groups
 * bins into 32 logarithmically-spaced bass/mid/treble bands using RMS band
 * energy, perceptual treble-tilt weighting, noise-floor gating, and soft
 * adaptive peak normalization, and releases native resources cleanly on
 * track/session switches, pause/stop, backgrounding, or stream cancellation.
 *
 * Privacy: Analyzes active local playback audio session output in memory only.
 * Never records microphone audio, never saves samples, and never transmits data.
 */
class AudioVisualizerChannelHandler(private val activity: Activity) :
    MethodChannel.MethodCallHandler {

    companion object {
        const val METHOD_CHANNEL_NAME = "com.cadence_ai/audio_visualizer"
        const val EVENT_CHANNEL_NAME = "com.cadence_ai/audio_visualizer_stream"
        private const val BAND_COUNT = 32
        private const val MIN_EMIT_INTERVAL_MS = 28L // ~35 Hz ceiling (matches max Android capture rate)
        private const val NOISE_FLOOR_RMS = 1.15
        private const val MIN_ADAPTIVE_PEAK = 36.0
        private const val PEAK_DECAY_FACTOR = 0.985
    }

    private val mainHandler = Handler(Looper.getMainLooper())
    private val lock = Any()

    private var visualizer: Visualizer? = null
    private var attachedSessionId: Int = -1
    private var lastEmitElapsedMs: Long = 0L
    private var adaptivePeak: Double = MIN_ADAPTIVE_PEAK

    // Pre-allocated working buffers reused across FFT callbacks to minimize GC.
    private var cachedBinCount: Int = -1
    private val bandStartBins = IntArray(BAND_COUNT)
    private val bandEndBins = IntArray(BAND_COUNT)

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
            adaptivePeak = MIN_ADAPTIVE_PEAK

            return try {
                val instance = Visualizer(sessionId)
                val range = Visualizer.getCaptureSizeRange()
                val captureSize = range[1].coerceAtMost(1024).coerceAtLeast(range[0])
                instance.captureSize = captureSize
                instance.scalingMode = Visualizer.SCALING_MODE_NORMALIZED

                val maxRate = Visualizer.getMaxCaptureRate()
                val targetRate = min(maxRate, 25000)

                instance.setDataCaptureListener(
                    object : Visualizer.OnDataCaptureListener {
                        override fun onWaveFormDataCapture(
                            visualizer: Visualizer?,
                            waveform: ByteArray?,
                            samplingRate: Int
                        ) {
                            // Frequency-spectrum FFT capture is used directly.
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
        adaptivePeak = MIN_ADAPTIVE_PEAK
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

    private fun ensureLogBinTable(binCount: Int, bandCount: Int) {
        if (cachedBinCount == binCount) return
        cachedBinCount = binCount
        // Skip DC bin (0) and map bins [1 .. maxUsableBin] logarithmically so
        // bass, vocal midrange, and treble receive balanced musical resolution.
        val maxUsableBin = max(2, (binCount * 0.72).toInt().coerceAtMost(binCount - 1))
        var previousEnd = 1
        for (band in 0 until bandCount) {
            val endRatio = (band + 1).toDouble() / bandCount.toDouble()
            val logEnd = (maxUsableBin.toDouble().pow(endRatio)).toInt()
            val startBin = min(previousEnd, maxUsableBin - 1)
            val endBin = max(startBin + 1, min(maxUsableBin, logEnd))
            bandStartBins[band] = startBin
            bandEndBins[band] = endBin
            previousEnd = endBin
        }
    }

    /**
     * Converts Android's signed-byte FFT output into [bandCount] logarithmically
     * spaced frequency bands (bass -> mids -> treble) normalized to `[0.0, 1.0]`
     * using RMS band energy, perceptual treble-tilt compensation, noise-floor
     * gating, and soft adaptive peak tracking.
     */
    private fun computeNormalizedBands(fft: ByteArray, bandCount: Int): List<Double> {
        val binCount = fft.size / 2
        if (binCount <= 2) {
            return List(bandCount) { 0.0 }
        }
        ensureLogBinTable(binCount, bandCount)

        val rawRms = DoubleArray(bandCount)
        var frameMax = 0.0

        for (band in 0 until bandCount) {
            val startBin = bandStartBins[band]
            val endBin = bandEndBins[band]
            var sumSq = 0.0
            var count = 0
            for (k in startBin until endBin) {
                val reIndex = 2 * k
                val imIndex = reIndex + 1
                if (imIndex >= fft.size) break
                val re = fft[reIndex].toDouble()
                val im = fft[imIndex].toDouble()
                sumSq += (re * re) + (im * im)
                count++
            }
            val rms = if (count > 0) sqrt(sumSq / count) else 0.0
            // Perceptual pink-noise tilt: gently lift upper mids and treble
            // so vocals, hi-hats, and cymbals remain articulate alongside bass.
            val bandRatio = band.toDouble() / max(1, bandCount - 1).toDouble()
            val tilt = 1.0 + (0.65 * bandRatio)
            val weighted = if (rms <= NOISE_FLOOR_RMS) 0.0 else (rms - NOISE_FLOOR_RMS) * tilt
            rawRms[band] = weighted
            if (weighted > frameMax) {
                frameMax = weighted
            }
        }

        // Soft adaptive peak AGC: rises quickly on loud sections, decays gently
        // during quieter passages without amplifying silence.
        adaptivePeak = max(MIN_ADAPTIVE_PEAK, max(frameMax, adaptivePeak * PEAK_DECAY_FACTOR))
        val logDenom = ln(1.0 + adaptivePeak)

        val bands = ArrayList<Double>(bandCount)
        for (band in 0 until bandCount) {
            val energy = rawRms[band]
            val normalized = if (energy <= 0.0 || logDenom <= 0.0) {
                0.0
            } else {
                (ln(1.0 + energy) / logDenom).coerceIn(0.0, 1.0)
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
