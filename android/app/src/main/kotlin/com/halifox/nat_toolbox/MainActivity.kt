package com.halifox.nat_toolbox

import android.app.Activity
import android.content.Intent
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.IOException
import java.security.KeyStore

class MainActivity : FlutterActivity() {
    private data class PendingExport(val bytes: ByteArray, val result: MethodChannel.Result)

    private var pendingExport: PendingExport? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "nat_tester/trust")
            .setMethodCallHandler { call, result ->
                if (call.method != "systemRoots") {
                    result.notImplemented()
                } else {
                    try {
                        val store = KeyStore.getInstance("AndroidCAStore").apply { load(null) }
                        result.success(
                            store.aliases().toList()
                                .filter { it.startsWith("system:") }
                                .mapNotNull { store.getCertificate(it)?.encoded }
                        )
                    } catch (error: Exception) {
                        result.error("trust_store_unavailable", error.message, null)
                    }
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "nat_tester/reports")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "dataDirectory" -> result.success(filesDir.absolutePath)
                    "exportJson" -> export(
                        call.argument<String>("json")?.toByteArray(Charsets.UTF_8),
                        call.argument<String>("filename"),
                        "application/json",
                        result
                    )
                    "exportCsv" -> export(
                        call.argument<String>("csv")?.toByteArray(Charsets.UTF_8),
                        call.argument<String>("filename"),
                        "text/csv",
                        result
                    )
                    "exportPacketCapture" -> export(
                        call.argument<ByteArray>("bytes"),
                        call.argument<String>("filename"),
                        "application/vnd.tcpdump.pcap",
                        result
                    )
                    else -> result.notImplemented()
                }
            }
    }

    private fun export(
        bytes: ByteArray?,
        filename: String?,
        mime: String,
        result: MethodChannel.Result
    ) {
        if (bytes == null || filename.isNullOrBlank()) {
            result.error("invalid_export", "Missing export data or filename.", null)
            return
        }
        if (pendingExport != null) {
            result.error("export_in_progress", "A diagnostic export is already open.", null)
            return
        }
        pendingExport = PendingExport(bytes, result)
        val intent = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = mime
            putExtra(Intent.EXTRA_TITLE, filename)
        }
        try {
            startActivityForResult(intent, reportExportRequest)
        } catch (error: RuntimeException) {
            pendingExport = null
            result.error("export_unavailable", error.message, null)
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
            stream.buffered().use { it.write(pending.bytes) }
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
