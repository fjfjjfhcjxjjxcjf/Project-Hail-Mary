package com.holkimanyus

import android.content.ActivityNotFoundException
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.pdf.PdfRenderer
import android.net.Uri
import android.os.ParcelFileDescriptor
import android.webkit.MimeTypeMap
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileOutputStream
import java.util.Locale
import java.util.concurrent.Executors
import kotlin.math.max
import kotlin.math.min

class MainActivity : FlutterActivity() {
    companion object {
        private const val FILE_OPENER_CHANNEL = "com.holkimanyus/file_opener"
        private const val PDF_RENDERER_CHANNEL = "com.holkimanyus/pdf_renderer"
    }

    private val pdfExecutor = Executors.newSingleThreadExecutor()

    override fun onDestroy() {
        pdfExecutor.shutdownNow()
        super.onDestroy()
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            FILE_OPENER_CHANNEL
        ).setMethodCallHandler { call, result ->
            if (call.method != "openFile") {
                result.notImplemented()
                return@setMethodCallHandler
            }

            val path = call.argument<String>("path")?.trim()
            val requestedMime = call.argument<String>("mimeType")?.trim()
            if (path.isNullOrEmpty()) {
                result.error("INVALID_ARGS", "Missing file path", null)
                return@setMethodCallHandler
            }

            try {
                val uri: Uri
                val resolvedMime: String
                if (path.startsWith("content://")) {
                    uri = Uri.parse(path)
                    resolvedMime = requestedMime?.takeIf { it.isNotEmpty() }
                        ?: contentResolver.getType(uri)
                        ?: "*/*"
                } else {
                    val file = File(path)
                    if (!file.exists()) {
                        result.error("FILE_NOT_FOUND", "File does not exist: $path", null)
                        return@setMethodCallHandler
                    }
                    uri = FileProvider.getUriForFile(
                        this,
                        "${applicationContext.packageName}.fileprovider",
                        file
                    )
                    val ext = file.extension.lowercase(Locale.ROOT)
                    resolvedMime = requestedMime?.takeIf { it.isNotEmpty() }
                        ?: MimeTypeMap.getSingleton().getMimeTypeFromExtension(ext)
                        ?: "*/*"
                }

                val viewIntent = Intent(Intent.ACTION_VIEW).apply {
                    setDataAndType(uri, resolvedMime)
                    addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                }
                startActivity(viewIntent)
                result.success(true)
            } catch (e: ActivityNotFoundException) {
                try {
                    val fallbackUri = if (path.startsWith("content://")) {
                        Uri.parse(path)
                    } else {
                        FileProvider.getUriForFile(
                            this,
                            "${applicationContext.packageName}.fileprovider",
                            File(path)
                        )
                    }
                    val fallbackIntent = Intent(Intent.ACTION_VIEW).apply {
                        setDataAndType(fallbackUri, "*/*")
                        addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                        addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                    }
                    startActivity(Intent.createChooser(fallbackIntent, "باز کردن فایل"))
                    result.success(true)
                } catch (inner: Exception) {
                    result.error(
                        "NO_APP_FOUND",
                        inner.localizedMessage ?: "No application found to open this file",
                        null
                    )
                }
            } catch (e: Exception) {
                result.error(
                    "OPEN_FAILED",
                    e.localizedMessage ?: e.toString(),
                    null
                )
            }
        }

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            PDF_RENDERER_CHANNEL
        ).setMethodCallHandler { call, result ->
            if (call.method != "renderPdfToImages") {
                result.notImplemented()
                return@setMethodCallHandler
            }

            val path = call.argument<String>("path")?.trim()
            val maxPages = call.argument<Int>("maxPages") ?: 250
            val maxEdgePx = call.argument<Int>("maxEdgePx") ?: 1800

            if (path.isNullOrEmpty()) {
                result.error("INVALID_ARGS", "Missing PDF path", null)
                return@setMethodCallHandler
            }

            pdfExecutor.execute {
                var pfd: ParcelFileDescriptor? = null
                var renderer: PdfRenderer? = null
                try {
                    val pdfFile = File(path)
                    if (!pdfFile.exists()) {
                        runOnUiThread {
                            result.error("FILE_NOT_FOUND", "PDF file does not exist: $path", null)
                        }
                        return@execute
                    }

                    pfd = ParcelFileDescriptor.open(pdfFile, ParcelFileDescriptor.MODE_READ_ONLY)
                    renderer = PdfRenderer(pfd)
                    val total = min(renderer.pageCount, max(1, maxPages))
                    val outDir = File(cacheDir, "manga_pdf_${System.currentTimeMillis()}").apply {
                        mkdirs()
                    }
                    val outPaths = ArrayList<String>(total)

                    for (i in 0 until total) {
                        val page = renderer.openPage(i)
                        try {
                            val pageLong = max(1, max(page.width, page.height))
                            val scale = (maxEdgePx.toFloat() / pageLong.toFloat()).coerceIn(1.0f, 3.0f)
                            val targetW = max(1, (page.width * scale).toInt())
                            val targetH = max(1, (page.height * scale).toInt())

                            val bitmap = Bitmap.createBitmap(targetW, targetH, Bitmap.Config.ARGB_8888)
                            try {
                                val canvas = Canvas(bitmap)
                                canvas.drawColor(Color.WHITE)
                                page.render(bitmap, null, null, PdfRenderer.Page.RENDER_MODE_FOR_DISPLAY)

                                val outFile = File(outDir, String.format(Locale.US, "page_%03d.jpg", i + 1))
                                FileOutputStream(outFile).use { fos ->
                                    bitmap.compress(Bitmap.CompressFormat.JPEG, 92, fos)
                                }
                                outPaths.add(outFile.absolutePath)
                            } finally {
                                bitmap.recycle()
                            }
                        } finally {
                            page.close()
                        }
                    }

                    runOnUiThread { result.success(outPaths) }
                } catch (e: Exception) {
                    runOnUiThread {
                        result.error("PDF_RENDER_ERROR", e.localizedMessage ?: e.toString(), null)
                    }
                } finally {
                    try {
                        renderer?.close()
                    } catch (_: Exception) {}
                    try {
                        pfd?.close()
                    } catch (_: Exception) {}
                }
            }
        }
    }
}
