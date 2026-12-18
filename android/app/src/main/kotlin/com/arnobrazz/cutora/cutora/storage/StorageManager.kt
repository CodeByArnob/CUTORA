package com.arnobrazz.cutora.cutora.storage

import android.content.ContentValues
import android.content.Context
import android.os.Environment
import android.os.StatFs
import android.provider.MediaStore
import java.io.File
import java.io.FileInputStream
import java.security.MessageDigest

class StorageManager(private val context: Context) {
    fun getModelsDir(): File = File(context.filesDir, "models").apply { mkdirs() }

    fun getProjectsDir(): File = File(context.filesDir, "projects").apply { mkdirs() }

    fun getTempDir(): File = File(context.cacheDir, "cutora_tmp").apply { mkdirs() }

    fun getAvailableBytes(): Long {
        val stat = StatFs(context.filesDir.absolutePath)
        return stat.availableBytes
    }

    fun getUsedStorageBreakdown(): Map<String, Long> {
        val modelsBytes = dirSize(getModelsDir())
        val projectsBytes = dirSize(getProjectsDir())
        val tempBytes = dirSize(getTempDir())
        return mapOf(
            "modelsBytes" to modelsBytes,
            "projectsBytes" to projectsBytes,
            "tempBytes" to tempBytes,
            "availableBytes" to getAvailableBytes(),
        )
    }

    fun clearTempFiles(): Long {
        val tmp = getTempDir()
        val freed = dirSize(tmp)
        tmp.deleteRecursively()
        tmp.mkdirs()
        return freed
    }

    fun computeSha256(file: File): String {
        val digest = MessageDigest.getInstance("SHA-256")
        val buf = ByteArray(1024 * 1024)
        FileInputStream(file).use { fis ->
            while (true) {
                val read = fis.read(buf)
                if (read <= 0) break
                digest.update(buf, 0, read)
            }
        }
        return digest.digest().joinToString("") { "%02x".format(it) }
    }

    fun saveToGallery(
        sourceFile: File,
        displayName: String,
        mimeType: String,
    ): String {
        val resolver = context.contentResolver
        val values = ContentValues().apply {
            put(MediaStore.Images.Media.DISPLAY_NAME, displayName)
            put(MediaStore.Images.Media.MIME_TYPE, mimeType)
            put(MediaStore.Images.Media.RELATIVE_PATH, "${Environment.DIRECTORY_PICTURES}/CUTORA")
            put(MediaStore.Images.Media.IS_PENDING, 1)
        }
        val uri = resolver.insert(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, values)
            ?: throw IllegalStateException("EXPORT_FAILED: Could not create MediaStore entry")

        try {
            resolver.openOutputStream(uri)?.use { out ->
                FileInputStream(sourceFile).use { input ->
                    input.copyTo(out)
                }
                out.flush()
            } ?: throw IllegalStateException("EXPORT_FAILED: Could not open MediaStore output stream")

            values.clear()
            values.put(MediaStore.Images.Media.IS_PENDING, 0)
            resolver.update(uri, values, null, null)
            return uri.toString()
        } catch (t: Throwable) {
            resolver.delete(uri, null, null)
            throw t
        }
    }

    private fun dirSize(dir: File): Long {
        if (!dir.exists()) return 0L
        var total = 0L
        dir.walkTopDown().forEach { f ->
            if (f.isFile) total += f.length()
        }
        return total
    }
}
