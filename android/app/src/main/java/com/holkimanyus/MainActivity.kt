package com.holkimanyus

import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.Uri
import android.webkit.MimeTypeMap
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.Locale

class MainActivity : FlutterActivity() {
    companion object {
        private const val FILE_OPENER_CHANNEL = "com.holkimanyus/file_opener"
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
    }
}
