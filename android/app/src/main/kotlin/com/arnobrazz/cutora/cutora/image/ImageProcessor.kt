package com.arnobrazz.cutora.cutora.image

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.LinearGradient
import android.graphics.Matrix
import android.graphics.Paint
import android.graphics.RadialGradient
import android.graphics.RectF
import android.graphics.Shader
import androidx.exifinterface.media.ExifInterface
import java.io.File
import java.io.FileOutputStream
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt

class ImageProcessor {
    companion object {
        const val MAX_WORKING_DIMENSION = 2048
    }

    fun decodeWithExifOrientation(path: String, maxDim: Int = MAX_WORKING_DIMENSION): Bitmap {
        val file = File(path)
        if (!file.exists() || !file.isFile) {
            throw IllegalArgumentException("CORRUPTED_IMAGE: File does not exist: $path")
        }

        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeFile(path, bounds)
        if (bounds.outWidth <= 0 || bounds.outHeight <= 0) {
            throw IllegalArgumentException("CORRUPTED_IMAGE: Unable to decode image dimensions")
        }

        var sampleSize = 1
        while (max(bounds.outWidth / sampleSize, bounds.outHeight / sampleSize) > maxDim) {
            sampleSize *= 2
        }

        val opts = BitmapFactory.Options().apply {
            inSampleSize = sampleSize
            inPreferredConfig = Bitmap.Config.ARGB_8888
        }
        val raw = BitmapFactory.decodeFile(path, opts)
            ?: throw IllegalArgumentException("CORRUPTED_IMAGE: Failed to decode bitmap")

        val orientation = try {
            ExifInterface(path).getAttributeInt(
                ExifInterface.TAG_ORIENTATION,
                ExifInterface.ORIENTATION_NORMAL
            )
        } catch (_: Throwable) {
            ExifInterface.ORIENTATION_NORMAL
        }

        val matrix = Matrix()
        when (orientation) {
            ExifInterface.ORIENTATION_ROTATE_90 -> matrix.postRotate(90f)
            ExifInterface.ORIENTATION_ROTATE_180 -> matrix.postRotate(180f)
            ExifInterface.ORIENTATION_ROTATE_270 -> matrix.postRotate(270f)
            ExifInterface.ORIENTATION_FLIP_HORIZONTAL -> matrix.preScale(-1f, 1f)
            ExifInterface.ORIENTATION_FLIP_VERTICAL -> matrix.preScale(1f, -1f)
            ExifInterface.ORIENTATION_TRANSPOSE -> {
                matrix.postRotate(90f)
                matrix.preScale(-1f, 1f)
            }
            ExifInterface.ORIENTATION_TRANSVERSE -> {
                matrix.postRotate(270f)
                matrix.preScale(-1f, 1f)
            }
            else -> return raw
        }

        val rotated = Bitmap.createBitmap(raw, 0, 0, raw.width, raw.height, matrix, true)
        if (rotated !== raw) {
            raw.recycle()
        }
        return rotated
    }

    fun savePng(bitmap: Bitmap, outFile: File) {
        outFile.parentFile?.mkdirs()
        FileOutputStream(outFile).use { fos ->
            if (!bitmap.compress(Bitmap.CompressFormat.PNG, 100, fos)) {
                throw IllegalStateException("EXPORT_FAILED: PNG compression failed")
            }
            fos.flush()
        }
    }

    fun saveJpg(bitmap: Bitmap, outFile: File, quality: Int) {
        outFile.parentFile?.mkdirs()
        val flattened = Bitmap.createBitmap(bitmap.width, bitmap.height, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(flattened)
        canvas.drawColor(android.graphics.Color.WHITE)
        canvas.drawBitmap(bitmap, 0f, 0f, null)
        try {
            FileOutputStream(outFile).use { fos ->
                if (!flattened.compress(Bitmap.CompressFormat.JPEG, quality.coerceIn(10, 100), fos)) {
                    throw IllegalStateException("EXPORT_FAILED: JPEG compression failed")
                }
                fos.flush()
            }
        } finally {
            flattened.recycle()
        }
    }

    fun composeWithBackground(
        foregroundPath: String,
        bgType: String,
        solidColor: Int,
        gradientColors: IntArray,
        gradientRadial: Boolean,
        bgImagePath: String?,
        bgFitMode: String,
        bgOffsetX: Float,
        bgOffsetY: Float,
        bgScale: Float,
        bgBlurRadius: Float,
    ): Bitmap {
        val fg = BitmapFactory.decodeFile(
            foregroundPath,
            BitmapFactory.Options().apply { inPreferredConfig = Bitmap.Config.ARGB_8888 }
        ) ?: throw IllegalArgumentException("CORRUPTED_IMAGE: Cannot decode foreground")

        val w = fg.width
        val h = fg.height

        if (bgType == "transparent") {
            fg.setHasAlpha(true)
            return fg
        }

        val out = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(out)
        val paint = Paint(Paint.ANTI_ALIAS_FLAG or Paint.FILTER_BITMAP_FLAG)

        when (bgType) {
            "solid" -> {
                canvas.drawColor(solidColor)
            }
            "gradient" -> {
                val c0 = gradientColors.getOrElse(0) { 0xFF1A1A2E.toInt() }
                val c1 = gradientColors.getOrElse(1) { 0xFF16213E.toInt() }
                paint.shader = if (gradientRadial) {
                    RadialGradient(
                        w / 2f,
                        h / 2f,
                        max(w, h) * 0.7f,
                        intArrayOf(c0, c1),
                        null,
                        Shader.TileMode.CLAMP
                    )
                } else {
                    LinearGradient(
                        0f,
                        0f,
                        w.toFloat(),
                        h.toFloat(),
                        intArrayOf(c0, c1),
                        null,
                        Shader.TileMode.CLAMP
                    )
                }
                canvas.drawRect(0f, 0f, w.toFloat(), h.toFloat(), paint)
                paint.shader = null
            }
            "image" -> {
                canvas.drawColor(android.graphics.Color.BLACK)
                if (!bgImagePath.isNullOrBlank()) {
                    var bgBmp = decodeWithExifOrientation(bgImagePath, maxDim = max(w, h).coerceAtLeast(1024))
                    if (bgBlurRadius > 0.5f) {
                        val blurred = fastBlur(bgBmp, bgBlurRadius.roundToInt().coerceIn(1, 25))
                        if (blurred !== bgBmp) {
                            bgBmp.recycle()
                            bgBmp = blurred
                        }
                    }
                    val baseScale = if (bgFitMode == "fit") {
                        min(w.toFloat() / bgBmp.width, h.toFloat() / bgBmp.height)
                    } else {
                        max(w.toFloat() / bgBmp.width, h.toFloat() / bgBmp.height)
                    }
                    val totalScale = baseScale * bgScale.coerceIn(0.25f, 4.0f)
                    val drawW = bgBmp.width * totalScale
                    val drawH = bgBmp.height * totalScale
                    val left = (w - drawW) / 2f + bgOffsetX * w
                    val top = (h - drawH) / 2f + bgOffsetY * h
                    canvas.drawBitmap(bgBmp, null, RectF(left, top, left + drawW, top + drawH), paint)
                    bgBmp.recycle()
                }
            }
        }

        canvas.drawBitmap(fg, 0f, 0f, paint)
        fg.recycle()
        return out
    }

    /**
     * Fast downsampled box blur for background images on API 29+.
     */
    internal fun fastBlur(source: Bitmap, radius: Int): Bitmap {
        val factor = (radius / 4).coerceIn(2, 8)
        val smallW = (source.width / factor).coerceAtLeast(16)
        val smallH = (source.height / factor).coerceAtLeast(16)
        val small = Bitmap.createScaledBitmap(source, smallW, smallH, true)
        val blurredSmall = stackBlur(small, radius.coerceIn(1, 16))
        if (blurredSmall !== small) small.recycle()
        val result = Bitmap.createScaledBitmap(blurredSmall, source.width, source.height, true)
        blurredSmall.recycle()
        return result
    }

    private fun stackBlur(sentBitmap: Bitmap, radius: Int): Bitmap {
        val bitmap = sentBitmap.copy(Bitmap.Config.ARGB_8888, true)
        if (radius < 1) return bitmap
        val w = bitmap.width
        val h = bitmap.height
        val pix = IntArray(w * h)
        bitmap.getPixels(pix, 0, w, 0, 0, w, h)

        val wm = w - 1
        val hm = h - 1
        val wh = w * h
        val div = radius + radius + 1
        val r = IntArray(wh)
        val g = IntArray(wh)
        val b = IntArray(wh)
        val vmin = IntArray(max(w, h))
        var divsum = (div + 1) shr 1
        divsum *= divsum
        val dv = IntArray(256 * divsum)
        for (i in dv.indices) dv[i] = i / divsum

        var yw = 0
        var yi = 0
        val stack = Array(div) { IntArray(3) }
        val r1 = radius + 1

        for (y in 0 until h) {
            var rinsum = 0; var ginsum = 0; var binsum = 0
            var routsum = 0; var goutsum = 0; var boutsum = 0
            var rsum = 0; var gsum = 0; var bsum = 0
            for (i in -radius..radius) {
                val p = pix[yi + min(wm, max(i, 0))]
                val sir = stack[i + radius]
                sir[0] = (p and 0xff0000) shr 16
                sir[1] = (p and 0x00ff00) shr 8
                sir[2] = p and 0x0000ff
                val rbs = r1 - kotlin.math.abs(i)
                rsum += sir[0] * rbs; gsum += sir[1] * rbs; bsum += sir[2] * rbs
                if (i > 0) { rinsum += sir[0]; ginsum += sir[1]; binsum += sir[2] }
                else { routsum += sir[0]; goutsum += sir[1]; boutsum += sir[2] }
            }
            var stackpointer = radius
            for (x in 0 until w) {
                r[yi] = dv[rsum]; g[yi] = dv[gsum]; b[yi] = dv[bsum]
                rsum -= routsum; gsum -= goutsum; bsum -= boutsum
                val stackstart = stackpointer - radius + div
                var sir = stack[stackstart % div]
                routsum -= sir[0]; goutsum -= sir[1]; boutsum -= sir[2]
                if (y == 0) vmin[x] = min(x + radius + 1, wm)
                val p = pix[yw + vmin[x]]
                sir[0] = (p and 0xff0000) shr 16; sir[1] = (p and 0x00ff00) shr 8; sir[2] = p and 0x0000ff
                rinsum += sir[0]; ginsum += sir[1]; binsum += sir[2]
                rsum += rinsum; gsum += ginsum; bsum += binsum
                stackpointer = (stackpointer + 1) % div
                sir = stack[stackpointer % div]
                routsum += sir[0]; goutsum += sir[1]; boutsum += sir[2]
                rinsum -= sir[0]; ginsum -= sir[1]; binsum -= sir[2]
                yi++
            }
            yw += w
        }
        for (x in 0 until w) {
            var rinsum = 0; var ginsum = 0; var binsum = 0
            var routsum = 0; var goutsum = 0; var boutsum = 0
            var rsum = 0; var gsum = 0; var bsum = 0
            var yp = -radius * w
            for (i in -radius..radius) {
                yi = max(0, yp) + x
                val sir = stack[i + radius]
                sir[0] = r[yi]; sir[1] = g[yi]; sir[2] = b[yi]
                val rbs = r1 - kotlin.math.abs(i)
                rsum += r[yi] * rbs; gsum += g[yi] * rbs; bsum += b[yi] * rbs
                if (i > 0) { rinsum += sir[0]; ginsum += sir[1]; binsum += sir[2] }
                else { routsum += sir[0]; goutsum += sir[1]; boutsum += sir[2] }
                if (i < hm) yp += w
            }
            yi = x
            var stackpointer = radius
            for (y in 0 until h) {
                pix[yi] = (-0x1000000 and pix[yi]) or (dv[rsum] shl 16) or (dv[gsum] shl 8) or dv[bsum]
                rsum -= routsum; gsum -= goutsum; bsum -= boutsum
                val stackstart = stackpointer - radius + div
                var sir = stack[stackstart % div]
                routsum -= sir[0]; goutsum -= sir[1]; boutsum -= sir[2]
                if (x == 0) vmin[y] = min(y + r1, hm) * w
                val p = x + vmin[y]
                sir[0] = r[p]; sir[1] = g[p]; sir[2] = b[p]
                rinsum += sir[0]; ginsum += sir[1]; binsum += sir[2]
                rsum += rinsum; gsum += ginsum; bsum += binsum
                stackpointer = (stackpointer + 1) % div
                sir = stack[stackpointer]
                routsum += sir[0]; goutsum += sir[1]; boutsum += sir[2]
                rinsum -= sir[0]; ginsum -= sir[1]; binsum -= sir[2]
                yi += w
            }
        }
        bitmap.setPixels(pix, 0, w, 0, 0, w, h)
        return bitmap
    }
}
