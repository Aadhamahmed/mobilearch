package msdc.newmsdcarrcheive.newarchieve

import android.app.Activity
import android.content.ClipData
import android.content.Intent
import android.net.Uri
import android.os.Bundle
import android.util.Log
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {
    private val requestCode = 6121
    private val sendCode = 6122
    private var pendingContacts: MethodChannel.Result? = null
    private var pendingSend: MethodChannel.Result? = null
    private var sendStartTime: Long = 0L

    companion object {
        private const val TAG = "TabadolNative"
    }

    private fun log(message: String) {
        println("[$TAG] $message")
        Log.i(TAG, message)
    }

    private fun logError(message: String, throwable: Throwable? = null) {
        println("[$TAG] ❌ $message")
        if (throwable != null) {
            throwable.printStackTrace()
            Log.e(TAG, message, throwable)
        } else {
            Log.e(TAG, message)
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        val prefs = getSharedPreferences("FlutterSharedPreferences", MODE_PRIVATE)
        val themeMode = prefs.getString("flutter.theme_mode", "light")
        if (themeMode == "dark") {
            setTheme(R.style.LaunchThemeDark)
        }
        super.onCreate(savedInstanceState)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "tabadol/other_app")
            .setMethodCallHandler { call, result ->
                log("MethodChannel call received: ${call.method}")
                when (call.method) {
                    "contentUriForFile" -> {
                        try {
                            val path = call.argument<String>("path") ?: ""
                            log("Handling contentUriForFile for: $path")
                            val uri = contentUriForFile(path)
                            result.success(uri.toString())
                        } catch (error: Exception) {
                            logError("contentUriForFile failed: ${error.message}", error)
                            result.error("FILE_FAILED", error.message, null)
                        }
                    }
                    "pickContacts" -> {
                        if (pendingContacts != null) {
                            logError("pickContacts requested but contact request is already open (BUSY)")
                            result.error("BUSY", "Contact request already open", null)
                        } else {
                            try {
                                val intent = Intent("com.example.whatapp.ACTION_PICK_CONTACTS")
                                    .setClassName(
                                        "com.example.whatapp",
                                        "com.example.whatapp.ContactExportActivity",
                                    )
                                val resolved = intent.resolveActivity(packageManager)
                                log("pickContacts resolving ContactExportActivity: $resolved")
                                if (resolved == null) {
                                    logError("ContactExportActivity not found in com.example.whatapp!")
                                }
                                pendingContacts = result
                                startActivityForResult(intent, requestCode)
                            } catch (error: Exception) {
                                logError("pickContacts startActivityForResult failed: ${error.message}", error)
                                pendingContacts = null
                                result.error("TABADOL_UNAVAILABLE", error.message, null)
                            }
                        }
                    }
                    "send" -> {
                        if (pendingSend != null) {
                            logError("send requested but send is already in progress (BUSY)")
                            result.error("BUSY", "Send already in progress", null)
                            return@setMethodCallHandler
                        }
                        try {
                            val names = (call.argument<List<String>>("usernames") ?: emptyList())
                                .distinct()
                            val text = call.argument<String>("text") ?: ""
                            val files = (call.argument<List<String>>("uris") ?: emptyList())
                                .take(21)
                                .map(Uri::parse)
                            val requestId = call.argument<String>("requestId") ?: ""

                            log("Preparing send: recipients=${names.size}, files=${files.size}, requestId=$requestId, textLen=${text.length}")

                            require(names.size in 1..20 &&
                                names.all { it.matches(Regex("[a-z0-9_.-]{3,40}")) }) {
                                "Choose valid recipients (${names.size})"
                            }
                            require(files.size <= 20 && text.length <= 8000 &&
                                (files.isNotEmpty() || text.isNotBlank())) {
                                "Choose content to send (files=${files.size}, text=${text.length})"
                            }
                            require(files.all { it.scheme == "content" }) {
                                "Share content:// URIs from a FileProvider, not file:// paths"
                            }
                            require(requestId.matches(Regex("[A-Za-z0-9_-]{12,80}"))) {
                                "Invalid requestId: $requestId"
                            }

                            val intent = Intent("com.example.whatapp.ACTION_DIRECT_SEND")
                                .setClassName(
                                    "com.example.whatapp",
                                    "com.example.whatapp.DirectSendActivity",
                                )
                                .apply {
                                    type = if (files.isEmpty()) "text/plain" else "*/*"
                                    putExtra(Intent.EXTRA_TEXT, text)
                                    putExtra("com.example.whatapp.EXTRA_REQUEST_ID", requestId)
                                    putStringArrayListExtra(
                                        "com.example.whatapp.EXTRA_RECIPIENT_USERNAMES",
                                        ArrayList(names),
                                    )
                                    if (files.isNotEmpty()) {
                                        putParcelableArrayListExtra(
                                            Intent.EXTRA_STREAM,
                                            ArrayList(files),
                                        )
                                        clipData = ClipData.newUri(
                                            contentResolver,
                                            "attachment",
                                            files.first(),
                                        )
                                        files.drop(1).forEach { clipData?.addItem(ClipData.Item(it)) }
                                        addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                                        files.forEach { uri ->
                                            grantUriPermission(
                                                "com.example.whatapp",
                                                uri,
                                                Intent.FLAG_GRANT_READ_URI_PERMISSION,
                                            )
                                        }
                                    }
                                }

                            val resolved = intent.resolveActivity(packageManager)
                            log("DirectSendActivity resolved target: $resolved")
                            if (resolved == null) {
                                logError("DirectSendActivity could not be resolved! Check if Tabadol (com.example.whatapp) is installed.")
                            }

                            pendingSend = result
                            sendStartTime = System.currentTimeMillis()
                            log("Launching DirectSendActivity with requestCode $sendCode...")
                            startActivityForResult(intent, sendCode)
                        } catch (error: Exception) {
                            logError("send preparation failed: ${error.message}", error)
                            pendingSend = null
                            result.error("SEND_FAILED", error.message, null)
                        }
                    }
                    else -> {
                        log("Method not implemented: ${call.method}")
                        result.notImplemented()
                    }
                }
            }
    }

    private fun contentUriForFile(path: String): Uri {
        log("contentUriForFile: checking $path")
        val source = File(path)
        if (!source.exists() || !source.isFile) {
            val msg = "ملف المكاتبة غير موجود: $path"
            logError(msg)
            throw IllegalArgumentException(msg)
        }
        val dir = File(cacheDir, "tabadol").apply { mkdirs() }
        val safeName = source.name.replace(Regex("[^A-Za-z0-9._-]"), "_")
            .ifBlank { "document.pdf" }
        val target = File(dir, safeName)
        source.inputStream().use { input ->
            target.outputStream().use { output -> input.copyTo(output) }
        }
        val uri = FileProvider.getUriForFile(
            this,
            "$packageName.tabadol",
            target,
        )
        log("contentUriForFile: copied ${source.length()} bytes to ${target.absolutePath} -> URI: $uri")
        return uri
    }

    @Deprecated("Android ActivityResult bridge for a FlutterActivity template")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == sendCode) {
            val durationMs = if (sendStartTime > 0) System.currentTimeMillis() - sendStartTime else -1
            log("============================================================")
            log("onActivityResult received for sendCode ($sendCode):")
            log("   - Duration: $durationMs ms (${durationMs / 1000.0} seconds)")
            log("   - resultCode: $resultCode (${if (resultCode == Activity.RESULT_OK) "RESULT_OK" else if (resultCode == Activity.RESULT_CANCELED) "RESULT_CANCELED" else "OTHER"})")

            val extrasMap = mutableMapOf<String, Any?>()
            if (data?.extras != null) {
                log("   - Extras inside Intent data:")
                for (key in data.extras!!.keySet()) {
                    val value = data.extras!!.get(key)
                    extrasMap[key] = value
                    log("       • $key = $value")
                }
            } else {
                log("   - Intent data or data.extras is NULL")
            }
            log("============================================================")

            val callback = pendingSend ?: return
            pendingSend = null
            val count = data?.getIntExtra("com.example.whatapp.SEND_CONFIRMED_COUNT", 0) ?: 0
            val sendError = data?.getStringExtra("com.example.whatapp.SEND_ERROR")

            if (resultCode == Activity.RESULT_OK && count > 0) {
                log("✅ Send confirmed successfully by Tabadol app! Count: $count")
                callback.success(count)
            } else {
                val errorReason = when {
                    !sendError.isNullOrBlank() -> sendError
                    resultCode == Activity.RESULT_CANCELED ->
                        "تم إلغاء الإرسال أو انتهت مهلة الاتصال بالخادم في تطبيق تبادل (RESULT_CANCELED بعد ${durationMs / 1000} ثانية)"
                    count <= 0 ->
                        "لم يتم تأكيد وصول الإرسال لأي مستلم (count = 0)"
                    else ->
                        "فشل الإرسال عبر تطبيق تبادل كود: $resultCode"
                }
                logError("Returning error to Flutter: $errorReason")
                val details = mutableMapOf<String, Any?>(
                    "resultCode" to resultCode,
                    "confirmedCount" to count,
                    "durationMs" to durationMs,
                    "sendError" to sendError,
                )
                if (extrasMap.isNotEmpty()) {
                    details["allExtras"] = extrasMap
                }
                callback.error("SEND_FAILED", errorReason, details)
            }
            return
        }
        if (requestCode != this.requestCode) return
        log("onActivityResult received for pickContacts ($requestCode), resultCode: $resultCode")
        val callback = pendingContacts ?: return
        pendingContacts = null
        callback.success(
            if (resultCode == Activity.RESULT_OK) {
                val json = data?.getStringExtra("com.example.whatapp.CONTACTS_JSON")
                log("pickContacts success! JSON size: ${json?.length ?: 0} chars")
                json
            } else {
                log("pickContacts cancelled or failed with resultCode: $resultCode")
                null
            },
        )
    }
}

