package app.mangakan.manga_kan

import android.os.Handler
import android.os.Looper
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    private val executor = Executors.newSingleThreadExecutor()
    private lateinit var extensionHost: ExtensionHost

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        extensionHost = ExtensionHost(applicationContext)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "app.mangakan/extensions")
            .setMethodCallHandler { call, result ->
                executor.execute {
                    try {
                        val value = handleExtensionCall(call)
                        Handler(Looper.getMainLooper()).post { result.success(value) }
                    } catch (error: Throwable) {
                        Handler(Looper.getMainLooper()).post {
                            result.error("extension_error", error.message ?: "Extension operation failed.", null)
                        }
                    }
                }
            }
    }

    private fun handleExtensionCall(call: MethodCall): Any? = when (call.method) {
        "getInstalledExtensions" -> extensionHost.getInstalledExtensions()
        "trustExtension" -> {
            val fingerprint = call.argument<String>("fingerprint")
                ?: throw IllegalArgumentException("Missing signing fingerprint.")
            extensionHost.trustFingerprint(fingerprint)
            mapOf("trusted" to true)
        }
        "installExtension" -> {
            val url = call.argument<String>("url") ?: throw IllegalArgumentException("Missing APK URL.")
            val packageName = call.argument<String>("packageName") ?: throw IllegalArgumentException("Missing package name.")
            val fingerprint = call.argument<String>("expectedSigningFingerprint")
                ?: throw IllegalArgumentException("Missing repository signing fingerprint.")
            extensionHost.downloadVerifyAndPromptInstall(url, packageName, fingerprint)
        }
        "getPopular", "getLatest", "search", "getDetails", "getChapters", "getPages" ->
            throw UnsupportedOperationException(
                "No compatible Mihon runtime is bundled. The catalogue APK has not been executed.",
            )
        else -> throw NotImplementedError("Unknown extension operation: " + call.method)
    }

    override fun onDestroy() {
        if (::extensionHost.isInitialized) extensionHost.close()
        executor.shutdown()
        super.onDestroy()
    }
}
