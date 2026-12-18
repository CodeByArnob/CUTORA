package com.arnobrazz.cutora.cutora.channels

import android.content.Context
import android.os.Handler
import android.os.Looper
import com.arnobrazz.cutora.cutora.image.ImageProcessor
import com.arnobrazz.cutora.cutora.inference.Ben3InferenceEngine
import com.arnobrazz.cutora.cutora.storage.StorageManager
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.launch
import java.io.File
import java.util.concurrent.atomic.AtomicBoolean

class CutoraMethodChannel(
    private val context: Context,
    messenger: BinaryMessenger,
) : MethodChannel.MethodCallHandler {

    companion object {
        const val METHOD_CHANNEL = "com.arnobrazz.cutora/native"
        const val STAGE_EVENT_CHANNEL = "com.arnobrazz.cutora/stages"
    }

    private val methodChannel = MethodChannel(messenger, METHOD_CHANNEL)
    private val stageChannel = EventChannel(messenger, STAGE_EVENT_CHANNEL)
    private val mainHandler = Handler(Looper.getMainLooper())
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Default)

    private val engine = Ben3InferenceEngine()
    private val imageProcessor = ImageProcessor()
    private val storageManager = StorageManager(context)

    private val isProcessing = AtomicBoolean(false)
    private val cancelRequested = AtomicBoolean(false)

    @Volatile
    private var stageSink: EventChannel.EventSink? = null

    init {
        methodChannel.setMethodCallHandler(this)
        stageChannel.setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                stageSink = events
            }

            override fun onCancel(arguments: Any?) {
                stageSink = null
            }
        })
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "getStorageInfo" -> {
                scope.launch(Dispatchers.IO) {
                    try {
                        val info = HashMap<String, Any>()
                        info.putAll(storageManager.getUsedStorageBreakdown())
                        info["modelsDir"] = storageManager.getModelsDir().absolutePath
                        info["projectsDir"] = storageManager.getProjectsDir().absolutePath
                        info["cpuCount"] = Runtime.getRuntime().availableProcessors()
                        replySuccess(result, info)
                    } catch (t: Throwable) {
                        replyError(result, "STORAGE_ERROR", t.message)
                    }
                }
            }

            "verifySha256" -> {
                val filePath = call.argument<String>("filePath")
                val expected = call.argument<String>("expectedSha256")
                if (filePath.isNullOrBlank() || expected.isNullOrBlank()) {
                    result.error("INVALID_ARGS", "filePath and expectedSha256 required", null)
                    return
                }
                scope.launch(Dispatchers.IO) {
                    try {
                        val file = File(filePath)
                        if (!file.exists()) {
                            replySuccess(result, mapOf("valid" to false, "actual" to ""))
                            return@launch
                        }
                        val actual = storageManager.computeSha256(file)
                        replySuccess(
                            result,
                            mapOf(
                                "valid" to actual.equals(expected, ignoreCase = true),
                                "actual" to actual,
                            )
                        )
                    } catch (t: Throwable) {
                        replyError(result, "HASH_ERROR", t.message)
                    }
                }
            }

            "clearTempFiles" -> {
                scope.launch(Dispatchers.IO) {
                    try {
                        val freed = storageManager.clearTempFiles()
                        replySuccess(result, mapOf("freedBytes" to freed))
                    } catch (t: Throwable) {
                        replyError(result, "STORAGE_ERROR", t.message)
                    }
                }
            }

            "cancelInference" -> {
                cancelRequested.set(true)
                result.success(true)
            }

            "removeBackground" -> {
                val imagePath = call.argument<String>("imagePath")
                val modelPath = call.argument<String>("modelPath")
                val rawOutputDir = call.argument<String>("outputDir")
                val outputDir = if (rawOutputDir.isNullOrBlank()) {
                    storageManager.getProjectsDir().absolutePath
                } else {
                    rawOutputDir
                }
                val projectId = call.argument<String>("projectId")
                val numThreads = call.argument<Int>("numThreads") ?: 4

                if (imagePath.isNullOrBlank() || modelPath.isNullOrBlank() || projectId.isNullOrBlank()) {
                    result.error("INVALID_ARGS", "Missing required arguments", null)
                    return
                }

                if (!isProcessing.compareAndSet(false, true)) {
                    result.error("BUSY", "Another background removal job is already running.", null)
                    return
                }

                cancelRequested.set(false)
                scope.launch(Dispatchers.Default) {
                    var sourceBmp: android.graphics.Bitmap? = null
                    var fgBmp: android.graphics.Bitmap? = null
                    var maskBmp: android.graphics.Bitmap? = null
                    try {
                        emitStage("decoding_image")
                        sourceBmp = imageProcessor.decodeWithExifOrientation(imagePath)
                        if (cancelRequested.get()) throw InterruptedException("INFERENCE_CANCELLED")

                        val projDir = File(outputDir, projectId).apply { mkdirs() }
                        val origNormalizedFile = File(projDir, "original.png")
                        val fgFile = File(projDir, "foreground.png")
                        val maskFile = File(projDir, "mask.png")

                        imageProcessor.savePng(sourceBmp, origNormalizedFile)

                        val out = engine.runInference(
                            sourceBitmap = sourceBmp,
                            modelPath = modelPath,
                            numThreads = numThreads,
                            cancelFlag = cancelRequested,
                            onStage = { stage -> emitStage(stage) },
                        )
                        val outWidth = out.foregroundRgba.width
                        val outHeight = out.foregroundRgba.height
                        sourceBmp.recycle()
                        sourceBmp = null

                        fgBmp = out.foregroundRgba
                        maskBmp = out.alphaMask

                        emitStage("saving_results")
                        imageProcessor.savePng(fgBmp, fgFile)
                        fgBmp.recycle()
                        fgBmp = null

                        imageProcessor.savePng(maskBmp, maskFile)
                        maskBmp.recycle()
                        maskBmp = null

                        replySuccess(
                            result,
                            mapOf(
                                "originalPath" to origNormalizedFile.absolutePath,
                                "foregroundPath" to fgFile.absolutePath,
                                "maskPath" to maskFile.absolutePath,
                                "width" to outWidth,
                                "height" to outHeight,
                                "selectedHypothesis" to out.selectedHypothesis,
                                "scores" to out.scores.map { it.toDouble() },
                                "preprocessMs" to out.preprocessMs,
                                "inferenceMs" to out.inferenceMs,
                                "postprocessMs" to out.postprocessMs,
                                "peakHeapMb" to out.peakHeapMb,
                            )
                        )
                    } catch (_: InterruptedException) {
                        replyError(result, "INFERENCE_CANCELLED", "Background removal was cancelled.")
                    } catch (_: OutOfMemoryError) {
                        System.gc()
                        replyError(
                            result,
                            "OUT_OF_MEMORY",
                            "Not enough memory to process this image. Try closing other apps or reducing threads."
                        )
                    } catch (t: Throwable) {
                        val msg = t.message ?: t.javaClass.simpleName
                        val code = when {
                            msg.startsWith("MODEL_NOT_INSTALLED") -> "MODEL_NOT_INSTALLED"
                            msg.startsWith("CORRUPTED_IMAGE") -> "CORRUPTED_IMAGE"
                            msg.startsWith("RUNTIME_INIT_FAILED") -> "RUNTIME_INIT_FAILED"
                            else -> "INFERENCE_FAILED"
                        }
                        replyError(result, code, msg)
                    } finally {
                        sourceBmp?.recycle()
                        fgBmp?.recycle()
                        maskBmp?.recycle()
                        isProcessing.set(false)
                    }
                }
            }

            "composeAndExport" -> {
                val foregroundPath = call.argument<String>("foregroundPath") ?: ""
                val bgType = call.argument<String>("bgType") ?: "transparent"
                val solidColor = (call.argument<Number>("solidColor") ?: 0xFFFFFFFF).toInt()
                val gradientColorsList = call.argument<List<Number>>("gradientColors") ?: emptyList()
                val gradientRadial = call.argument<Boolean>("gradientRadial") ?: false
                val bgImagePath = call.argument<String>("bgImagePath")
                val bgFitMode = call.argument<String>("bgFitMode") ?: "fill"
                val bgOffsetX = (call.argument<Number>("bgOffsetX") ?: 0.0).toFloat()
                val bgOffsetY = (call.argument<Number>("bgOffsetY") ?: 0.0).toFloat()
                val bgScale = (call.argument<Number>("bgScale") ?: 1.0).toFloat()
                val bgBlurRadius = (call.argument<Number>("bgBlurRadius") ?: 0.0).toFloat()
                val format = call.argument<String>("format") ?: "png"
                val quality = call.argument<Int>("quality") ?: 95
                val saveToGallery = call.argument<Boolean>("saveToGallery") ?: true
                val fileName = call.argument<String>("fileName") ?: "cutora_export"

                scope.launch(Dispatchers.Default) {
                    var composed: android.graphics.Bitmap? = null
                    try {
                        composed = imageProcessor.composeWithBackground(
                            foregroundPath = foregroundPath,
                            bgType = bgType,
                            solidColor = solidColor,
                            gradientColors = gradientColorsList.map { it.toInt() }.toIntArray(),
                            gradientRadial = gradientRadial,
                            bgImagePath = bgImagePath,
                            bgFitMode = bgFitMode,
                            bgOffsetX = bgOffsetX,
                            bgOffsetY = bgOffsetY,
                            bgScale = bgScale,
                            bgBlurRadius = bgBlurRadius,
                        )
                        val tmpDir = storageManager.getTempDir()
                        val ext = if (format.lowercase() == "jpg" || format.lowercase() == "jpeg") "jpg" else "png"
                        val mime = if (ext == "jpg") "image/jpeg" else "image/png"
                        val outFile = File(tmpDir, "$fileName.$ext")
                        if (ext == "jpg") {
                            imageProcessor.saveJpg(composed, outFile, quality)
                        } else {
                            imageProcessor.savePng(composed, outFile)
                        }

                        var galleryUri: String? = null
                        if (saveToGallery) {
                            galleryUri = storageManager.saveToGallery(outFile, "$fileName.$ext", mime)
                        }
                        replySuccess(
                            result,
                            mapOf(
                                "filePath" to outFile.absolutePath,
                                "galleryUri" to galleryUri,
                                "width" to composed.width,
                                "height" to composed.height,
                                "fileSizeBytes" to outFile.length(),
                            )
                        )
                    } catch (_: OutOfMemoryError) {
                        System.gc()
                        replyError(result, "OUT_OF_MEMORY", "Ran out of memory while composing export image.")
                    } catch (t: Throwable) {
                        replyError(result, "EXPORT_FAILED", t.message ?: "Export failed")
                    } finally {
                        composed?.recycle()
                    }
                }
            }

            else -> result.notImplemented()
        }
    }

    private fun emitStage(stage: String) {
        mainHandler.post {
            stageSink?.success(stage)
        }
    }

    private fun replySuccess(result: MethodChannel.Result, payload: Any?) {
        mainHandler.post { result.success(payload) }
    }

    private fun replyError(result: MethodChannel.Result, code: String, message: String?) {
        mainHandler.post { result.error(code, message, null) }
    }

    fun onTrimMemory(level: Int) {
        if (!isProcessing.get() && level >= android.content.ComponentCallbacks2.TRIM_MEMORY_RUNNING_LOW) {
            engine.close()
        }
    }

    fun dispose() {
        engine.close()
        scope.cancel()
        methodChannel.setMethodCallHandler(null)
    }
}
