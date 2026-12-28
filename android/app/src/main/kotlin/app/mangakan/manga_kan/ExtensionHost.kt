package app.mangakan.manga_kan

import android.content.Context
import android.content.Intent
import android.content.pm.PackageInfo
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.content.FileProvider
import java.io.File
import java.net.HttpURLConnection
import java.net.URL
import java.security.MessageDigest
import java.util.Locale

/**
 * Package discovery, signing-key trust and user-mediated APK installation.
 * Native source execution is delegated to MihonRuntime.
 */
class ExtensionHost(private val context: Context) {
    private val preferences = context.getSharedPreferences("manga_kan_extension_trust", Context.MODE_PRIVATE)
    private val packageManager = context.packageManager
    private val mihonRuntime = MihonRuntime(context, preferences)

    fun getInstalledExtensions(): List<Map<String, Any?>> =
        mihonRuntime.installedExtensions()

    fun getExtensionDiagnostics(): Map<String, Any?> = mihonRuntime.extensionDiagnostics()

    fun getPopular(sourceId: String, page: Int) = mihonRuntime.popular(sourceId, page)
    fun getLatest(sourceId: String, page: Int) = mihonRuntime.latest(sourceId, page)
    fun search(sourceId: String, page: Int, query: String?) = mihonRuntime.search(sourceId, page, query)
    fun getDetails(sourceId: String, mangaId: String) = mihonRuntime.details(sourceId, mangaId)
    fun getChapters(sourceId: String, mangaId: String, language: String?) = mihonRuntime.chapters(sourceId, mangaId, language)
    fun getPages(sourceId: String, chapterId: String) = mihonRuntime.pages(sourceId, chapterId)

    fun trustFingerprint(value: String) {
        val normalized = normalizeFingerprint(value)
        require(normalized.length == 64) { "Signing fingerprint must be a SHA-256 hex digest." }
        val trusted = preferences.getStringSet("trusted_fingerprints", emptySet()).orEmpty().toMutableSet()
        trusted.add(normalized)
        preferences.edit().putStringSet("trusted_fingerprints", trusted).apply()
    }

    fun downloadVerifyAndPromptInstall(rawUrl: String, expectedPackage: String, expectedFingerprint: String): Map<String, Any?> {
        val uri = Uri.parse(rawUrl)
        require(uri.scheme == "https" && uri.host != null) { "Extension APK downloads must use HTTPS." }
        val expected = normalizeFingerprint(expectedFingerprint)
        require(expected.length == 64) { "Repository signing fingerprint is invalid." }

        val apk = File(context.cacheDir, "extension-" + System.currentTimeMillis() + ".apk")
        downloadHttpsApk(rawUrl, apk)
        require(apk.length() > 0L) { "Downloaded APK is empty." }
        val archiveInfo = getArchivePackageInfo(apk) ?: throw IllegalStateException("Downloaded file is not a readable Android APK.")
        require(archiveInfo.packageName == expectedPackage) { "APK package name does not match the catalogue entry." }
        val actual = signingFingerprint(archiveInfo) ?: throw SecurityException("APK has no verifiable signing certificate.")
        require(actual == expected) { "APK signing fingerprint does not match repository trust metadata." }

        if (Build.VERSION.SDK_INT >= 26 && !packageManager.canRequestPackageInstalls()) {
            val settings = Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES, Uri.parse("package:" + context.packageName))
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            context.startActivity(settings)
            return mapOf("status" to "permission_required", "packageName" to expectedPackage)
        }

        val contentUri = FileProvider.getUriForFile(context, context.packageName + ".fileprovider", apk)
        val install = Intent(Intent.ACTION_VIEW).apply {
            setDataAndType(contentUri, "application/vnd.android.package-archive")
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_GRANT_READ_URI_PERMISSION)
        }
        context.startActivity(install)
        return mapOf("status" to "installer_opened", "packageName" to expectedPackage, "signingFingerprint" to actual)
    }


    /** Follows only HTTPS redirects and caps the downloaded archive size. */
    private fun downloadHttpsApk(rawUrl: String, destination: File) {
        var current = java.net.URI(rawUrl)
        repeat(6) { redirectCount ->
            require(current.scheme.equals("https", ignoreCase = true) && current.host != null) {
                "APK download and every redirect must use HTTPS."
            }
            val connection = URL(current.toString()).openConnection() as HttpURLConnection
            connection.connectTimeout = 20_000
            connection.readTimeout = 45_000
            connection.instanceFollowRedirects = false
            try {
                connection.connect()
                val status = connection.responseCode
                if (status in 300..399) {
                    val location = connection.getHeaderField("Location")
                        ?: throw IllegalStateException("APK server returned a redirect without a Location header.")
                    require(redirectCount < 5) { "APK download exceeded the redirect limit." }
                    current = current.resolve(location)
                    return@repeat
                }
                require(status in 200..299) { "APK download returned HTTP " + status + "." }
                val length = connection.contentLengthLong
                require(length <= 150L * 1024L * 1024L) { "APK exceeds the 150 MiB safety limit." }
                connection.inputStream.use { input ->
                    destination.outputStream().use { output ->
                        val buffer = ByteArray(32 * 1024)
                        var total = 0L
                        while (true) {
                            val read = input.read(buffer)
                            if (read < 0) break
                            total += read
                            require(total <= 150L * 1024L * 1024L) { "APK exceeds the 150 MiB safety limit." }
                            output.write(buffer, 0, read)
                        }
                    }
                }
                return
            } finally {
                connection.disconnect()
            }
        }
        throw IllegalStateException("APK download did not reach a final response.")
    }

    private fun getArchivePackageInfo(apk: File): PackageInfo? {
        val signatureFlags = if (Build.VERSION.SDK_INT >= 28) {
            PackageManager.GET_SIGNING_CERTIFICATES
        } else {
            @Suppress("DEPRECATION")
            PackageManager.GET_SIGNATURES
        }
        val flags = PackageManager.GET_META_DATA or signatureFlags
        return if (Build.VERSION.SDK_INT >= 33) {
            packageManager.getPackageArchiveInfo(apk.absolutePath, PackageManager.PackageInfoFlags.of(flags.toLong()))
        } else {
            @Suppress("DEPRECATION")
            packageManager.getPackageArchiveInfo(apk.absolutePath, flags)
        }
    }

    private fun signingFingerprint(info: PackageInfo): String? {
        val signatures = if (Build.VERSION.SDK_INT >= 28) {
            val signing = info.signingInfo ?: return null
            if (signing.hasMultipleSigners()) signing.apkContentsSigners else signing.signingCertificateHistory
        } else {
            @Suppress("DEPRECATION")
            info.signatures
        } ?: return null
        val certificate = signatures.firstOrNull()?.toByteArray() ?: return null
        return MessageDigest.getInstance("SHA-256").digest(certificate)
            .joinToString("") { "%02x".format(Locale.ROOT, it) }
    }

    private fun normalizeFingerprint(value: String): String =
        value.lowercase(Locale.ROOT).replace(":", "").replace(" ", "")

    fun close() = mihonRuntime.close()
}
