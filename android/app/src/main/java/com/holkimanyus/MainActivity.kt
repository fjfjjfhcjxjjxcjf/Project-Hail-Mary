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
        private const val BACKGROUND_KEEPALIVE_CHANNEL = "com.holkimanyus/background_keepalive"
    }

    private val pdfExecutor = Executors.newSingleThreadExecutor()

    override fun onCreate(savedInstanceState: android.os.Bundle?) {
        super.onCreate(savedInstanceState)
        handleNotificationIntent(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        handleNotificationIntent(intent)
    }

    private fun handleNotificationIntent(intent: Intent?) {
        val actionExtra = intent?.getStringExtra(
            TranslationKeepAliveService.EXTRA_NOTIFICATION_ACTION,
        ) ?: when (intent?.action) {
            TranslationKeepAliveService.ACTION_SWITCH_MODEL -> "switch_model"
            TranslationKeepAliveService.ACTION_RETRY_TRANSLATION -> "retry"
            else -> null
        }
        if (!actionExtra.isNullOrBlank()) {
            TranslationKeepAliveService.clearErrorAlert(applicationContext)
            TranslationKeepAliveService.dispatchNotificationAction(actionExtra)
        }
    }

    override fun onDestroy() {
        pdfExecutor.shutdownNow()
        TranslationKeepAliveService.actionCallback = null
        if (isFinishing) {
            try {
                TranslationKeepAliveService.stop(applicationContext)
            } catch (_: Throwable) {}
        }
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
                    startActivity(Intent.createChooser(fallbackIntent, "Open file"))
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
            when (call.method) {
                "renderPdfToImages" -> {
                    val path = call.argument<String>("path")?.trim()
                    val maxPages = call.argument<Int>("maxPages") ?: 250
                    val maxEdgePx = call.argument<Int>("maxEdgePx") ?: 1650
                    if (path.isNullOrEmpty()) {
                        result.error("INVALID_ARGS", "Missing PDF path", null)
                        return@setMethodCallHandler
                    }
                    handleRenderPdf(
                        path = path,
                        requestedIndices = null,
                        maxPages = maxPages,
                        maxEdgePx = maxEdgePx,
                        skipBlankPages = false,
                        result = result,
                    )
                }
                "renderPdfPages" -> {
                    val path = call.argument<String>("path")?.trim()
                    val rawIndices = call.argument<List<Int>>("pageIndices")
                    val maxEdgePx = call.argument<Int>("maxEdgePx") ?: 1450
                    if (path.isNullOrEmpty() || rawIndices == null) {
                        result.error("INVALID_ARGS", "Missing PDF path or pageIndices", null)
                        return@setMethodCallHandler
                    }
                    handleRenderPdf(
                        path = path,
                        requestedIndices = rawIndices,
                        maxPages = rawIndices.size,
                        maxEdgePx = maxEdgePx,
                        skipBlankPages = true,
                        result = result,
                    )
                }
                else -> result.notImplemented()
            }
        }

        val bgChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            BACKGROUND_KEEPALIVE_CHANNEL
        )
        TranslationKeepAliveService.actionCallback = { action ->
            runOnUiThread {
                try {
                    bgChannel.invokeMethod("onNotificationAction", action)
                } catch (_: Throwable) {}
            }
        }
        bgChannel.setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "setLocaleLabels" -> {
                        TranslationKeepAliveService.updateLocaleLabels(
                            context = applicationContext,
                            retry = call.argument<String>("retryLabel"),
                            switchModel = call.argument<String>("switchModelLabel"),
                            retryTitle = call.argument<String>("retryingTitle"),
                            retryBody = call.argument<String>("retryingBody"),
                            progName = call.argument<String>("progressChannelName"),
                            progDesc = call.argument<String>("progressChannelDesc"),
                            alName = call.argument<String>("alertChannelName"),
                            alDesc = call.argument<String>("alertChannelDesc"),
                        )
                        result.success(true)
                    }
                    "startOrUpdate" -> {
                        TranslationKeepAliveService.updateLocaleLabels(
                            context = applicationContext,
                            retry = call.argument<String>("retryLabel"),
                            switchModel = call.argument<String>("switchModelLabel"),
                            retryTitle = call.argument<String>("retryingTitle"),
                            retryBody = call.argument<String>("retryingBody"),
                            progName = call.argument<String>("progressChannelName"),
                            progDesc = call.argument<String>("progressChannelDesc"),
                            alName = call.argument<String>("alertChannelName"),
                            alDesc = call.argument<String>("alertChannelDesc"),
                        )
                        val title = call.argument<String>("title") ?: "Holkimanyus • Background Translation"
                        val body = call.argument<String>("body") ?: "Translating..."
                        val progress = call.argument<Int>("progress") ?: 0
                        TranslationKeepAliveService.startOrUpdate(
                            applicationContext,
                            title,
                            body,
                            progress,
                        )
                        result.success(true)
                    }
                    "showErrorAlert" -> {
                        TranslationKeepAliveService.updateLocaleLabels(
                            context = applicationContext,
                            retry = call.argument<String>("retryLabel"),
                            switchModel = call.argument<String>("switchModelLabel"),
                            retryTitle = call.argument<String>("retryingTitle"),
                            retryBody = call.argument<String>("retryingBody"),
                            progName = call.argument<String>("progressChannelName"),
                            progDesc = call.argument<String>("progressChannelDesc"),
                            alName = call.argument<String>("alertChannelName"),
                            alDesc = call.argument<String>("alertChannelDesc"),
                        )
                        val title = call.argument<String>("title") ?: "Translation Alert"
                        val body = call.argument<String>("body") ?: "Model / Server Error"
                        val retryLabel = call.argument<String>("retryLabel") ?: "Retry"
                        val switchModelLabel = call.argument<String>("switchModelLabel") ?: "Switch Model"
                        TranslationKeepAliveService.showErrorAlert(
                            applicationContext,
                            title,
                            body,
                            retryLabel,
                            switchModelLabel,
                        )
                        result.success(true)
                    }
                    "clearErrorAlert" -> {
                        TranslationKeepAliveService.clearErrorAlert(applicationContext)
                        result.success(true)
                    }
                    "consumePendingAction" -> {
                        val pending = TranslationKeepAliveService.pendingAction
                        TranslationKeepAliveService.pendingAction = null
                        result.success(pending)
                    }
                    "stop" -> {
                        TranslationKeepAliveService.stop(applicationContext)
                        result.success(true)
                    }
                    else -> result.notImplemented()
                }
            } catch (t: Throwable) {
                result.success(false)
            }
        }
    }

    private fun handleRenderPdf(
        path: String,
        requestedIndices: List<Int>?,
        maxPages: Int,
        maxEdgePx: Int,
        skipBlankPages: Boolean,
        result: MethodChannel.Result,
    ) {
        pdfExecutor.execute {
            var pfd: ParcelFileDescriptor? = null
            var renderer: PdfRenderer? = null
            try {
                pfd = openPdfFileDescriptor(path)
                if (pfd == null) {
                    runOnUiThread {
                        result.error("FILE_NOT_FOUND", "Cannot open PDF path: $path", null)
                    }
                    return@execute
                }

                renderer = PdfRenderer(pfd)
                val outDir = File(cacheDir, "pdf_render_${System.currentTimeMillis()}").apply {
                    mkdirs()
                }

                if (requestedIndices != null) {
                    val outMap = HashMap<Int, String>()
                    for (idx in requestedIndices) {
                        if (idx < 0 || idx >= renderer.pageCount) continue
                        val rendered = renderPageToJpegFile(
                            renderer = renderer,
                            pageIndex = idx,
                            outDir = outDir,
                            maxEdgePx = maxEdgePx,
                            skipBlankPages = skipBlankPages,
                        )
                        if (rendered != null) {
                            outMap[idx] = rendered
                        }
                    }
                    runOnUiThread { result.success(outMap) }
                    return@execute
                }

                val total = min(renderer.pageCount, max(1, maxPages))
                val outPaths = ArrayList<String>(total)
                for (i in 0 until total) {
                    val rendered = renderPageToJpegFile(
                        renderer = renderer,
                        pageIndex = i,
                        outDir = outDir,
                        maxEdgePx = maxEdgePx,
                        skipBlankPages = skipBlankPages,
                    )
                    if (rendered != null) {
                        outPaths.add(rendered)
                    }
                }
                if (outPaths.isEmpty()) {
                    runOnUiThread {
                        result.error("PDF_EMPTY", "PdfRenderer produced 0 pages", null)
                    }
                } else {
                    runOnUiThread { result.success(outPaths) }
                }
            } catch (t: Throwable) {
                runOnUiThread {
                    result.error("PDF_RENDER_ERROR", t.localizedMessage ?: t.toString(), null)
                }
            } finally {
                try {
                    renderer?.close()
                } catch (_: Throwable) {}
                try {
                    pfd?.close()
                } catch (_: Throwable) {}
            }
        }
    }

    private fun openPdfFileDescriptor(path: String): ParcelFileDescriptor? {
        if (path.startsWith("content://")) {
            return contentResolver.openFileDescriptor(Uri.parse(path), "r")
        }
        val pdfFile = File(path)
        if (!pdfFile.exists()) return null
        return ParcelFileDescriptor.open(pdfFile, ParcelFileDescriptor.MODE_READ_ONLY)
    }

    private fun renderPageToJpegFile(
        renderer: PdfRenderer,
        pageIndex: Int,
        outDir: File,
        maxEdgePx: Int,
        skipBlankPages: Boolean,
    ): String? {
        var page: PdfRenderer.Page? = null
        try {
            page = renderer.openPage(pageIndex)
            val pageLong = max(1, max(page.width, page.height))
            var scale = (maxEdgePx.toFloat() / pageLong.toFloat()).coerceIn(0.2f, 2.5f)
            val estPixels = (page.width * scale) * (page.height * scale)
            if (estPixels > 3800000f) {
                val factor = kotlin.math.sqrt(3800000f / estPixels)
                scale *= factor
            }
            var targetW = max(1, (page.width * scale).toInt())
            var targetH = max(1, (page.height * scale).toInt())

            val bitmap = try {
                Bitmap.createBitmap(targetW, targetH, Bitmap.Config.ARGB_8888)
            } catch (_: OutOfMemoryError) {
                System.gc()
                targetW = max(1, targetW / 2)
                targetH = max(1, targetH / 2)
                Bitmap.createBitmap(targetW, targetH, Bitmap.Config.ARGB_8888)
            }

            try {
                val canvas = Canvas(bitmap)
                canvas.drawColor(Color.WHITE)
                page.render(bitmap, null, null, PdfRenderer.Page.RENDER_MODE_FOR_DISPLAY)

                if (skipBlankPages && !bitmapHasVisibleContent(bitmap)) {
                    return null
                }

                val outFile = File(outDir, String.format(Locale.US, "page_%03d.jpg", pageIndex + 1))
                FileOutputStream(outFile).use { fos ->
                    bitmap.compress(Bitmap.CompressFormat.JPEG, 92, fos)
                }
                return outFile.absolutePath
            } finally {
                bitmap.recycle()
            }
        } catch (_: Throwable) {
            return null
        } finally {
            try {
                page?.close()
            } catch (_: Throwable) {}
        }
    }

    private fun bitmapHasVisibleContent(bitmap: Bitmap): Boolean {
        val w = bitmap.width
        val h = bitmap.height
        if (w <= 4 || h <= 4) return false
        val stepX = max(1, w / 28)
        val stepY = max(1, h / 28)
        var nonWhiteSamples = 0
        var totalSamples = 0
        var y = 0
        while (y < h) {
            var x = 0
            while (x < w) {
                val pixel = bitmap.getPixel(x, y)
                val r = Color.red(pixel)
                val g = Color.green(pixel)
                val b = Color.blue(pixel)
                totalSamples++
                if (r < 240 || g < 240 || b < 240) {
                    nonWhiteSamples++
                }
                x += stepX
            }
            y += stepY
        }
        return totalSamples > 0 && (nonWhiteSamples.toFloat() / totalSamples.toFloat()) >= 0.005f
    }
}
