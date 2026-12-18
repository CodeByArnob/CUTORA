package com.arnobrazz.cutora.cutora.inference

import ai.onnxruntime.OnnxTensor
import ai.onnxruntime.OrtEnvironment
import ai.onnxruntime.OrtSession
import android.graphics.Bitmap
import android.graphics.Color
import android.os.SystemClock
import java.io.File
import java.nio.FloatBuffer
import java.util.concurrent.atomic.AtomicBoolean
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt

data class InferenceOutput(
    val alphaMask: Bitmap,
    val foregroundRgba: Bitmap,
    val selectedHypothesis: Int,
    val scores: FloatArray,
    val preprocessMs: Long,
    val inferenceMs: Long,
    val postprocessMs: Long,
    val peakHeapMb: Long,
)

class Ben3InferenceEngine {
    companion object {
        const val MODEL_INPUT_SIZE = 1024
        const val NUM_HYPOTHESES = 3
    }

    private val env: OrtEnvironment by lazy { OrtEnvironment.getEnvironment() }
    private var session: OrtSession? = null
    private var loadedModelPath: String? = null
    private var loadedThreads: Int = -1
    private val lock = Any()

    fun isLoaded(): Boolean = synchronized(lock) { session != null }

    fun ensureLoaded(modelPath: String, numThreads: Int): Long {
        synchronized(lock) {
            val file = File(modelPath)
            if (!file.exists() || !file.isFile) {
                throw IllegalStateException("MODEL_NOT_INSTALLED: Model file not found at $modelPath")
            }
            val maxCores = max(1, Runtime.getRuntime().availableProcessors())
            val safeThreads = numThreads.coerceIn(1, min(4, maxCores))
            if (session != null && loadedModelPath == modelPath && loadedThreads == safeThreads) {
                return 0L
            }
            closeSessionLocked()
            val t0 = SystemClock.elapsedRealtime()
            val options = OrtSession.SessionOptions().apply {
                setIntraOpNumThreads(safeThreads)
                setInterOpNumThreads(1)
                setOptimizationLevel(OrtSession.SessionOptions.OptLevel.BASIC_OPT)
                setCPUArenaAllocator(false)
                setMemoryPatternOptimization(false)
                addConfigEntry("session.disable_prepacking", "1")
                addConfigEntry("session.enable_mem_reuse", "1")
                addConfigEntry("session.set_denormal_as_zero", "1")
            }
            session = try {
                env.createSession(modelPath, options)
            } finally {
                try {
                    options.close()
                } catch (_: Throwable) {
                }
            }
            loadedModelPath = modelPath
            loadedThreads = safeThreads
            return SystemClock.elapsedRealtime() - t0
        }
    }

    fun runInference(
        sourceBitmap: Bitmap,
        modelPath: String,
        numThreads: Int,
        cancelFlag: AtomicBoolean,
        onStage: (String) -> Unit,
    ): InferenceOutput {
        if (cancelFlag.get()) throw InterruptedException("INFERENCE_CANCELLED")

        onStage("loading_model")
        ensureLoaded(modelPath, numThreads)
        if (cancelFlag.get()) throw InterruptedException("INFERENCE_CANCELLED")

        onStage("preprocessing")
        val tPre0 = SystemClock.elapsedRealtime()
        val origW = sourceBitmap.width
        val origH = sourceBitmap.height
        val resized = if (origW == MODEL_INPUT_SIZE && origH == MODEL_INPUT_SIZE) {
            sourceBitmap
        } else {
            Bitmap.createScaledBitmap(sourceBitmap, MODEL_INPUT_SIZE, MODEL_INPUT_SIZE, true)
        }
        val nchwBuffer = bitmapToNchwFloatBuffer(resized)
        if (resized !== sourceBitmap) {
            resized.recycle()
        }
        val preprocessMs = SystemClock.elapsedRealtime() - tPre0

        if (cancelFlag.get()) throw InterruptedException("INFERENCE_CANCELLED")

        onStage("running_ben3")
        val tInf0 = SystemClock.elapsedRealtime()
        val shape = longArrayOf(1L, 3L, MODEL_INPUT_SIZE.toLong(), MODEL_INPUT_SIZE.toLong())
        var inputTensor: OnnxTensor? = null
        var result: OrtSession.Result? = null

        val masks1024: FloatArray
        val scoresArr: FloatArray
        val bestIdx: Int
        val inferenceMs: Long
        try {
            inputTensor = OnnxTensor.createTensor(env, nchwBuffer, shape)
            val activeSession = synchronized(lock) {
                session ?: throw IllegalStateException("RUNTIME_INIT_FAILED: ORT session unavailable")
            }
            result = activeSession.run(mapOf("images" to inputTensor))
            if (cancelFlag.get()) throw InterruptedException("INFERENCE_CANCELLED")

            val masksTensor = result.get("masks").get() as OnnxTensor
            val scoresTensor = result.get("scores").get() as OnnxTensor

            val scoresBuf = scoresTensor.floatBuffer
            val scoreCount = min(NUM_HYPOTHESES, scoresBuf.remaining())
            if (scoreCount <= 0) {
                throw IllegalStateException("INFERENCE_FAILED: Empty scores tensor")
            }
            scoresArr = FloatArray(scoreCount)
            scoresBuf.get(scoresArr)

            bestIdx = selectBestHypothesis(scoresArr)
            val planeSize = MODEL_INPUT_SIZE * MODEL_INPUT_SIZE
            val masksBuf = masksTensor.floatBuffer
            val requiredOffset = bestIdx * planeSize
            if (masksBuf.remaining() < requiredOffset + planeSize) {
                throw IllegalStateException(
                    "INFERENCE_FAILED: Unexpected masks tensor size (${masksBuf.remaining()})"
                )
            }
            masksBuf.position(requiredOffset)
            masks1024 = FloatArray(planeSize)
            masksBuf.get(masks1024)

            inferenceMs = SystemClock.elapsedRealtime() - tInf0
        } finally {
            try {
                result?.close()
            } catch (_: Throwable) {
            }
            try {
                inputTensor?.close()
            } catch (_: Throwable) {
            }
            // Release ORT session immediately after inference so the ~431 MB model + native
            // buffers do not stay resident in RAM during bitmap postprocessing & UI editing.
            close()
        }

        if (cancelFlag.get()) throw InterruptedException("INFERENCE_CANCELLED")

        onStage("postprocessing")
        val tPost0 = SystemClock.elapsedRealtime()
        val alphaMask1024 = alphaFloatToMaskBitmap(masks1024, MODEL_INPUT_SIZE, MODEL_INPUT_SIZE)
        val alphaMask = if (origW == MODEL_INPUT_SIZE && origH == MODEL_INPUT_SIZE) {
            alphaMask1024
        } else {
            Bitmap.createScaledBitmap(alphaMask1024, origW, origH, true).also {
                alphaMask1024.recycle()
            }
        }
        val foregroundRgba = applyAlphaToBitmap(sourceBitmap, alphaMask)
        val postprocessMs = SystemClock.elapsedRealtime() - tPost0

        val runtime = Runtime.getRuntime()
        val usedMb = (runtime.totalMemory() - runtime.freeMemory()) / (1024L * 1024L)

        return InferenceOutput(
            alphaMask = alphaMask,
            foregroundRgba = foregroundRgba,
            selectedHypothesis = bestIdx,
            scores = scoresArr,
            preprocessMs = preprocessMs,
            inferenceMs = inferenceMs,
            postprocessMs = postprocessMs,
            peakHeapMb = usedMb,
        )
    }

    fun close() {
        synchronized(lock) {
            closeSessionLocked()
        }
    }

    private fun closeSessionLocked() {
        try {
            session?.close()
        } catch (_: Throwable) {
        }
        session = null
        loadedModelPath = null
        loadedThreads = -1
    }

    internal fun selectBestHypothesis(scores: FloatArray): Int {
        var bestIdx = 0
        var bestVal = Float.NEGATIVE_INFINITY
        for (i in scores.indices) {
            if (scores[i] > bestVal) {
                bestVal = scores[i]
                bestIdx = i
            }
        }
        return bestIdx
    }

    internal fun bitmapToNchwFloatBuffer(bitmap: Bitmap): FloatBuffer {
        val w = bitmap.width
        val h = bitmap.height
        val planeSize = w * h
        val pixels = IntArray(planeSize)
        bitmap.getPixels(pixels, 0, w, 0, 0, w, h)

        val buffer = FloatBuffer.allocate(3 * planeSize)
        val arr = buffer.array()
        val gOffset = planeSize
        val bOffset = planeSize * 2

        for (i in 0 until planeSize) {
            val px = pixels[i]
            arr[i] = ((px ushr 16) and 0xFF) / 255.0f
            arr[gOffset + i] = ((px ushr 8) and 0xFF) / 255.0f
            arr[bOffset + i] = (px and 0xFF) / 255.0f
        }
        buffer.rewind()
        return buffer
    }

    internal fun alphaFloatToMaskBitmap(alpha: FloatArray, w: Int, h: Int): Bitmap {
        val planeSize = w * h
        val pixels = IntArray(planeSize)
        for (i in 0 until planeSize) {
            val v = min(1.0f, max(0.0f, alpha[i]))
            val a = (v * 255.0f).roundToInt().coerceIn(0, 255)
            pixels[i] = Color.argb(255, a, a, a)
        }
        return Bitmap.createBitmap(pixels, w, h, Bitmap.Config.ARGB_8888)
    }

    internal fun applyAlphaToBitmap(source: Bitmap, alphaMask: Bitmap): Bitmap {
        val w = source.width
        val h = source.height
        val out = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888).apply {
            setHasAlpha(true)
        }
        val srcRow = IntArray(w)
        val maskRow = IntArray(w)
        for (y in 0 until h) {
            source.getPixels(srcRow, 0, w, 0, y, w, 1)
            alphaMask.getPixels(maskRow, 0, w, 0, y, w, 1)
            for (x in 0 until w) {
                val alpha = maskRow[x] and 0xFF
                srcRow[x] = (alpha shl 24) or (srcRow[x] and 0x00FFFFFF)
            }
            out.setPixels(srcRow, 0, w, 0, y, w, 1)
        }
        return out
    }
}
