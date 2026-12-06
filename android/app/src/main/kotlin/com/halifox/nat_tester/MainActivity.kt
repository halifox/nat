package com.halifox.nat_tester

import android.app.Activity
import android.content.Intent
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.IOException

class MainActivity : FlutterActivity() {
    private data class PendingExport(val json: String, val result: MethodChannel.Result)

    private var pendingExport: PendingExport? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "nat_tester/reports")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "dataDirectory" -> result.success(filesDir.absolutePath)
                    "exportJson" -> {
                        val json = call.argument<String>("json")
                        val filename = call.argument<String>("filename")
                        if (json == null || filename == null) {
                            result.error("invalid_export", "Missing report data or filename.", null)
                        } else if (pendingExport != null) {
                            result.error("export_in_progress", "A report export is already open.", null)
                        } else {
                            pendingExport = PendingExport(json, result)
                            val intent = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                                addCategory(Intent.CATEGORY_OPENABLE)
                                type = "application/json"
                                putExtra(Intent.EXTRA_TITLE, filename)
                            }
                            try {
                                startActivityForResult(intent, reportExportRequest)
                            } catch (error: RuntimeException) {
                                pendingExport = null
                                result.error("export_unavailable", error.message, null)
                            }
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }

    @Deprecated("Uses the platform document picker result")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != reportExportRequest) return
        val pending = pendingExport ?: return
        pendingExport = null
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null) {
            pending.result.success(false)
            return
        }

        try {
            val stream = contentResolver.openOutputStream(uri)
                ?: throw IOException("Cannot open the selected document.")
            stream.bufferedWriter(Charsets.UTF_8).use { it.write(pending.json) }
            pending.result.success(true)
        } catch (error: IOException) {
            pending.result.error("export_failed", error.message, null)
        } catch (error: SecurityException) {
            pending.result.error("export_failed", error.message, null)
        }
    }

    private companion object {
        const val reportExportRequest = 7102
    }
}
