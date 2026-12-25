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
 * Package discovery, certificate verification and user-mediated installation.
 * This is not yet the Mihon execution runtime: compile-only extension API stubs
 * are not a substitute for the runtime implementations supplied by Mihon.
 */
class ExtensionHost(private val context: Context) {
    private val preferences = context.getSharedPreferences("manga_kan_extension_trust", Context.MODE_PRIVATE)
    private val packageManager = context.packageManager

    fun getInstalledExtensions(): List<Map<String, Any?>> {
        val packages = if (Build.VERSION.SDK_INT >= 33) {
            packageManager.getInstalledPackages(PackageManager.PackageInfoFlags.of(
                (PackageManager.GET_META_DATA or PackageManager.GET_SIGNING_CERTIFICATES).toLong(),
            ))
        } else {
            @Suppress("DEPRECATION")
            packageManager.getInstalledPackages(PackageManager.GET_META_DATA or PackageManager.GET_SIGNING_CERTIFICATES)
        }
        return packages.mapNotNull { toExtensionDescriptor(it) }
    }

    private fun toExtensionDescriptor(info: PackageInfo): Map<String, Any?>? {
        val appInfo = info.applicationInfo ?: return null
        if (info.reqFeatures.orEmpty().none { it.name == "tachiyomi.extension" }) return null
        val metadata = appInfo.metaData
        val className = metadata?.getString("tachiyomi.extension.class")
            ?: metadata?.getString("tachiyomix.sourceClass")
        val apiVersion = metadata?.get("tachiyomix.extensionLib")?.toString()
            ?: metadata?.get("tachiyomi.extension-lib")?.toString()
        val fingerprint = signingFingerprint(info)
        val trusted = fingerprint != null && isTrusted(fingerprint)
        val apiSupported = apiVersion?.toDoubleOrNull()?.let { it >= 1.0 && it <= 1.6 } == true
        val status = when {
            fingerprint == null || !trusted -> "untrusted"
            className.isNullOrBlank() || !apiSupported -> "incompatible"
            else -> "incompatible"
        }
        val reason = when {
            fingerprint == null -> "The package has no verifiable signing certificate."
            !trusted -> "Signing key has not been explicitly trusted."
            className.isNullOrBlank() -> "The extension manifest does not declare a source class."
            !apiSupported -> "Unsupported or missing extension API version: " + (apiVersion ?: "unknown") + "."
            else -> "The compatible Mihon runtime implementation is not bundled; this APK is not executable."
        }
        val label = packageManager.getApplicationLabel(appInfo).toString()
        @Suppress("DEPRECATION")
        val version = info.versionName ?: ""
        return mapOf(
            "packageName" to info.packageName,
            "name" to (metadata?.getString("tachiyomix.name") ?: label),
            "version" to version,
            "status" to status,
            "language" to "",
            "signingFingerprint" to fingerprint,
            "reason" to reason,
            "sourceIds" to emptyList<String>(),
        )
    }

    fun trustFingerprint(value: String) {
        val normalized = normalizeFingerprint(value)
        require(normalized.length == 64) { "Signing fingerprint must be a SHA-256 hex digest." }
        val trusted = preferences.getStringSet("trusted_fingerprints", emptySet()).orEmpty().toMutableSet()
        trusted.add(normalized)
        preferences.edit().putStringSet("trusted_fingerprints", trusted).apply()
    }

    private fun isTrusted(fingerprint: String): Boolean {
        val trusted = preferences.getStringSet("trusted_fingerprints", emptySet()).orEmpty()
        return trusted.any { normalizeFingerprint(it) == normalizeFingerprint(fingerprint) }
    }

    fun downloadVerifyAndPromptInstall(rawUrl: String, expectedPackage: String, expectedFingerprint: String): Map<String, Any?> {
        val uri = Uri.parse(rawUrl)
        require(uri.scheme == "https" && uri.host != null) { "Extension APK downloads must use HTTPS." }
        val expected = normalizeFingerprint(expectedFingerprint)
        require(expected.length == 64) { "Repository signing fingerprint is invalid." }

        val connection = URL(rawUrl).openConnection() as HttpURLConnection
        connection.connectTimeout = 20_000
        connection.readTimeout = 45_000
        connection.instanceFollowRedirects = false
        val apk = File(context.cacheDir, "extension-" + System.currentTimeMillis() + ".apk")
        try {
            connection.connect()
            require(connection.responseCode in 200..299) { "APK download returned HTTP " + connection.responseCode + "." }
            require(connection.url.protocol == "https") { "APK download redirected away from HTTPS." }
            connection.inputStream.use { input -> apk.outputStream().use { output -> input.copyTo(output) } }
        } finally {
            connection.disconnect()
        }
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

    private fun getArchivePackageInfo(apk: File): PackageInfo? =
        if (Build.VERSION.SDK_INT >= 33) {
            packageManager.getPackageArchiveInfo(apk.absolutePath, PackageManager.PackageInfoFlags.of(
                (PackageManager.GET_META_DATA or PackageManager.GET_SIGNING_CERTIFICATES).toLong(),
            ))
        } else {
            @Suppress("DEPRECATION")
            packageManager.getPackageArchiveInfo(apk.absolutePath, PackageManager.GET_META_DATA or PackageManager.GET_SIGNING_CERTIFICATES)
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

    fun close() = Unit
}
