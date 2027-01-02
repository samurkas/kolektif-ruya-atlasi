package com.dreambank.kolektif_ruya_atlasi

import android.content.ClipData
import android.content.Intent
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "com.dreambank/share"
        ).setMethodCallHandler { call, result ->
            if (call.method == "shareImage") {
                val path = call.argument<String>("path")
                val text = call.argument<String>("text") ?: ""
                if (path.isNullOrBlank()) {
                    result.error("INVALID_PATH", "Dosya yolu boş.", null)
                    return@setMethodCallHandler
                }
                val file = File(path)
                if (!file.exists()) {
                    result.error("FILE_NOT_FOUND", "Paylaşılacak görsel bulunamadı.", null)
                    return@setMethodCallHandler
                }
                try {
                    val uri = FileProvider.getUriForFile(
                        this,
                        "${applicationContext.packageName}.fileprovider",
                        file
                    )
                    val sendIntent = Intent(Intent.ACTION_SEND).apply {
                        type = "image/png"
                        putExtra(Intent.EXTRA_STREAM, uri)
                        putExtra(Intent.EXTRA_TEXT, text)
                        clipData = ClipData.newRawUri("Dream Bank Kartı", uri)
                        addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                    }
                    val chooser = Intent.createChooser(
                        sendIntent,
                        "Dream Bank Rüya İkizi Kartını Paylaş"
                    )
                    startActivity(chooser)
                    result.success(true)
                } catch (e: Exception) {
                    result.error("SHARE_FAILED", e.message ?: "Paylaşım başlatılamadı.", null)
                }
            } else {
                result.notImplemented()
            }
        }
    }
}
