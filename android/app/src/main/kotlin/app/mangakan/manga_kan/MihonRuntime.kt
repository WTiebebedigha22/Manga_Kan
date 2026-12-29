package app.mangakan.manga_kan

import android.app.Application
import android.content.Context
import android.content.SharedPreferences
import android.content.pm.PackageInfo
import android.content.pm.PackageManager
import android.os.Build
import android.util.Log
import eu.kanade.tachiyomi.network.NetworkHelper
import eu.kanade.tachiyomi.network.interceptor.CloudflareInterceptor
import eu.kanade.tachiyomi.network.interceptor.UncaughtExceptionInterceptor
import eu.kanade.tachiyomi.network.interceptor.UserAgentInterceptor
import eu.kanade.tachiyomi.source.CatalogueSource
import eu.kanade.tachiyomi.source.Source
import eu.kanade.tachiyomi.source.SourceFactory
import eu.kanade.tachiyomi.source.model.FilterList
import eu.kanade.tachiyomi.source.model.MangasPage
import eu.kanade.tachiyomi.source.model.Page
import eu.kanade.tachiyomi.source.model.SChapter
import eu.kanade.tachiyomi.source.model.SManga
import eu.kanade.tachiyomi.source.online.HttpSource
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.runBlocking
import kotlinx.serialization.SerialFormat
import kotlinx.serialization.StringFormat
import kotlinx.serialization.json.Json
import kotlinx.serialization.protobuf.ProtoBuf
import okhttp3.CookieJar
import okhttp3.OkHttpClient
import okhttp3.JavaNetCookieJar
import uy.kohesive.injekt.Injekt
import uy.kohesive.injekt.api.InjektModule
import uy.kohesive.injekt.api.InjektRegistrar
import uy.kohesive.injekt.api.addSingleton
import java.net.CookieManager
import java.security.MessageDigest
import java.util.Locale
import java.util.concurrent.ConcurrentHashMap

/**
 * Native Mihon/Tachiyomi extension host.
 *
 * The API surface in eu.kanade.tachiyomi is bundled in the host process. A
 * trusted extension APK is loaded with a dedicated child-first DEX loader;
 * API, Kotlin, RxJava, coroutine, serialization and HTTP types are shared
 * with the host so extension and host class identities remain compatible.
 */
internal class MihonRuntime(
    private val context: Context,
    private val trustPreferences: SharedPreferences,
) {
    private data class LoadedSource(
        val id: String,
        val packageName: String,
        val source: Source,
        val extensionName: String,
        val language: String,
    )

    private data class LoadedExtension(
        val fingerprint: String,
        val versionCode: Long,
        val sources: List<LoadedSource>,
        val classLoader: ClassLoader,
        val apkLastModified: Long,
        val apkLength: Long,
    )

    private val packageManager = context.packageManager
    private val extensions = ConcurrentHashMap<String, LoadedExtension>()
    private val extensionLoadErrors = ConcurrentHashMap<String, String>()
    private val sources = ConcurrentHashMap<String, LoadedSource>()
    private val cookieJar: CookieJar = JavaNetCookieJar(CookieManager())
    private val defaultUserAgent =
        "Mozilla/5.0 (Linux; Android 15) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Mobile Safari/537.36"
    private val httpClient = OkHttpClient.Builder()
        .cookieJar(cookieJar)
        .addInterceptor(UncaughtExceptionInterceptor())
        .addInterceptor(UserAgentInterceptor { defaultUserAgent })
        .addInterceptor(CloudflareInterceptor())
        .followRedirects(true)
        .followSslRedirects(true)
        .build()
    private val networkHelper = object : NetworkHelper() {
        override val client: OkHttpClient = httpClient
        override val cloudflareClient: OkHttpClient = httpClient
        override fun defaultUserAgentProvider(): String = defaultUserAgent
    }

    @Volatile private var injektReady = false

    fun installedExtensions(): List<Map<String, Any?>> {
        // Package discovery and diagnostics must not initialize extension dependency
        // injection. Some extension API builds expose incomplete generic type tokens;
        // keep that failure inside the per-extension load attempt instead of aborting
        // the entire installed-package scan.
        val flags = PackageManager.GET_META_DATA or PackageManager.GET_CONFIGURATIONS or signingFlags()
        val installed = if (Build.VERSION.SDK_INT >= 33) {
            packageManager.getInstalledPackages(PackageManager.PackageInfoFlags.of(flags.toLong()))
        } else {
            @Suppress("DEPRECATION")
            packageManager.getInstalledPackages(flags)
        }
        val results = installed.mapNotNull { info ->
            // Package metadata is absent in some repackaged/legacy extension APKs.
            // Keep packages using the established Mihon/Tachiyomi extension namespace
            // visible in the repository UI so they are not falsely labelled "Not installed".
            val metadata = info.applicationInfo?.metaData
            val className = metadata?.getString(META_CLASS)
            val factoryName = metadata?.getString(META_FACTORY)
            val isExtensionPackage = info.packageName.contains(".extension.", ignoreCase = true)
            val declaresExtensionFeature = info.reqFeatures.orEmpty().any { it.name == FEATURE }
            if (!declaresExtensionFeature && className.isNullOrBlank() && factoryName.isNullOrBlank() && !isExtensionPackage) {
                return@mapNotNull null
            }
            val entryPoint = className?.takeIf(String::isNotBlank)
                ?: factoryName?.takeIf(String::isNotBlank)
            val fingerprint = signingFingerprint(info)
            val trusted = fingerprint != null && isTrusted(fingerprint)
            val apiVersion = metadata?.get("tachiyomix.extensionLib")?.toString()
                ?: metadata?.get("tachiyomi.extension-lib")?.toString()
                ?: inferApiVersion(info.versionName)
            val language = extractLanguage(info.packageName)
            val label = metadata?.getString("tachiyomix.name")
                ?: runCatching { packageManager.getApplicationLabel(info.applicationInfo!!).toString() }.getOrDefault(info.packageName)
            val versionCode = longVersionCode(info)
            val loaded = if (trusted && entryPoint != null && isSupportedApi(apiVersion)) {
                runCatching { loadExtension(info, fingerprint!!, versionCode, entryPoint, factoryName != null) }
                    .onFailure {
                        // Keep the complete cause chain and stack frames in the
                        // on-device diagnostics. A message alone hides which
                        // extension/library constructs the failing TypeReference.
                        val trace = it.stackTraceToString()
                        extensionLoadErrors[info.packageName] = trace.take(6000)
                        Log.e(TAG, "Could not load extension ${info.packageName}", it)
                    }
                    .onSuccess { extensionLoadErrors.remove(info.packageName) }
                    .getOrNull()
            } else null

            val reason = when {
                fingerprint == null -> "No verifiable signing certificate."
                !trusted -> "Signing key is not trusted. Verify the repository fingerprint before trusting this extension."
                entryPoint == null -> "No tachiyomi.extension.class or tachiyomi.extension.factory metadata."
                !isSupportedApi(apiVersion) -> "Unsupported extension API ${apiVersion ?: "unknown"}. Supported: 1.4 and 1.6."
                loaded == null -> "The extension was trusted but failed to load. Check its compatibility and logcat details."
                else -> null
            }
            val extensionSources = loaded?.sources.orEmpty()
            mapOf(
                "packageName" to info.packageName,
                "name" to label,
                "version" to (info.versionName ?: ""),
                "status" to if (loaded != null) "enabled" else if (trusted) "trusted" else "untrusted",
                "language" to language,
                "signingFingerprint" to fingerprint,
                "reason" to reason,
                "sourceIds" to extensionSources.map { it.id },
                "sources" to extensionSources.map { mapOf("id" to it.id, "name" to it.source.name, "language" to it.source.lang.ifBlank { it.language }, "supportsLatest" to (it.source as? CatalogueSource)?.supportsLatest) },
                "extensionLibVersion" to apiVersion,
                "sourceClass" to className,
                "sourceFactory" to factoryName,
                "declaredEntryPoint" to entryPoint,
                "runtimeSupported" to (loaded != null),
            )
        }
        return results
    }

    /** Raw package visibility diagnostics for troubleshooting missing extension entries. */
    fun extensionDiagnostics(): Map<String, Any?> {
        // Diagnostics must actively retry loading trusted packages; merely reading
        // the package list does not invoke loadExtension().
        val runtimeResults = installedExtensions().associateBy { it["packageName"]?.toString().orEmpty() }
        val flags = PackageManager.GET_META_DATA or PackageManager.GET_CONFIGURATIONS or signingFlags()
        val installed = if (Build.VERSION.SDK_INT >= 33) {
            packageManager.getInstalledPackages(PackageManager.PackageInfoFlags.of(flags.toLong()))
        } else {
            @Suppress("DEPRECATION")
            packageManager.getInstalledPackages(flags)
        }
        val candidates = installed.mapNotNull { info ->
            val metadata = info.applicationInfo?.metaData
            val className = metadata?.getString(META_CLASS)
            val factoryName = metadata?.getString(META_FACTORY)
            val feature = info.reqFeatures.orEmpty().any { it.name == FEATURE }
            val namespace = info.packageName.contains(".extension.", ignoreCase = true) ||
                info.packageName.contains("tachiyomi", ignoreCase = true) ||
                info.packageName.contains("mihon", ignoreCase = true)
            val hasEntryPoint = !className.isNullOrBlank() || !factoryName.isNullOrBlank()
            if (!namespace && !feature && !hasEntryPoint) return@mapNotNull null
            val fingerprint = signingFingerprint(info)
            val trusted = fingerprint != null && isTrusted(fingerprint)
            val api = metadata?.get("tachiyomix.extensionLib")?.toString()
                ?: metadata?.get("tachiyomi.extension-lib")?.toString()
                ?: inferApiVersion(info.versionName)
            val label = runCatching {
                packageManager.getApplicationLabel(info.applicationInfo!!).toString()
            }.getOrDefault(info.packageName)
            mapOf(
                "packageName" to info.packageName,
                "label" to label,
                "version" to (info.versionName ?: ""),
                "fingerprint" to fingerprint,
                "trusted" to trusted,
                "apiVersion" to api,
                "sourceClass" to className,
                "sourceFactory" to factoryName,
                "declaresFeature" to feature,
                "namespaceMatch" to namespace,
                "hasEntryPoint" to hasEntryPoint,
                "recognized" to (feature || hasEntryPoint || info.packageName.contains(".extension.", ignoreCase = true)),
                "loaded" to extensions.containsKey(info.packageName),
                "loadError" to (extensionLoadErrors[info.packageName]
                    ?: runtimeResults[info.packageName]?.get("reason")?.toString()),
            )
        }.sortedBy { it["packageName"].toString() }
        return mapOf(
            "packageCount" to installed.size,
            "candidateCount" to candidates.size,
            "candidates" to candidates,
            "queryAllPackagesPermission" to (context.checkSelfPermission("android.permission.QUERY_ALL_PACKAGES") == android.content.pm.PackageManager.PERMISSION_GRANTED),
        )
    }

    private fun loadExtension(
        info: PackageInfo,
        fingerprint: String,
        versionCode: Long,
        entryPoint: String,
        isFactory: Boolean,
    ): LoadedExtension {
        // Initialize Mihon's dependency registry only when a trusted, supported
        // extension is actually about to be instantiated. Any DI/type-token error
        // is then captured as that extension's loadError by installedExtensions().
        ensureInjekt()
        val packageName = info.packageName
        val current = extensions[packageName]
        val appInfo = info.applicationInfo ?: error("Extension has no ApplicationInfo.")
        val apkPath = appInfo.sourceDir ?: error("Extension APK path is unavailable.")
        val apkFile = java.io.File(apkPath)
        val apkLastModified = apkFile.lastModified()
        val apkLength = apkFile.length()
        if (current != null && current.fingerprint == fingerprint && current.versionCode == versionCode &&
            current.apkLastModified == apkLastModified && current.apkLength == apkLength) {
            return current
        }

        // Reinstalling the same version can replace the APK without changing its versionCode.
        // Compare the APK file metadata as well so stale DEX classloaders are invalidated.
        current?.sources?.forEach { sources.remove(it.id) }
        extensions.remove(packageName)

        val optimized = context.codeCacheDir.resolve("mihon").resolve(packageName).apply { mkdirs() }
        val loader = MihonExtensionClassLoader(
            apkPath = apkPath,
            optimizedDirectory = optimized,
            librarySearchPath = appInfo.nativeLibraryDir,
            parent = context.classLoader,
        )

        val sourceObjects = ArrayList<Source>()
        val names = entryPoint.split(',', ';').map(String::trim).filter(String::isNotEmpty)
        for (declaredName in names) {
            val className = if (declaredName.startsWith(".")) packageName + declaredName else declaredName
            val type = Class.forName(className, true, loader)
            // Most Mihon entry points are no-argument classes. Also accept Kotlin
            // singleton entry points and generated factories discovered by method,
            // because some extension compiler versions emit different factory shapes.
            val instance = runCatching {
                type.getDeclaredConstructor().apply { isAccessible = true }.newInstance()
            }.getOrElse {
                type.fields.firstOrNull { field ->
                    field.name == "INSTANCE" && java.lang.reflect.Modifier.isStatic(field.modifiers)
                }?.get(null) ?: throw IllegalStateException(
                    "Cannot instantiate extension entry point $className: ${it.message}", it,
                )
            }
            when {
                instance is SourceFactory -> sourceObjects += instance.createSources()
                instance is Source -> sourceObjects += instance
                else -> {
                    val factoryMethod = type.methods.firstOrNull {
                        it.name == "createSources" && it.parameterCount == 0
                    } ?: error("$className is neither a Mihon Source nor a SourceFactory (no createSources() method).")
                    val produced = factoryMethod.invoke(instance)
                    val candidates = when (produced) {
                        is Iterable<*> -> produced.toList()
                        is Array<*> -> produced.toList()
                        else -> error("$className.createSources() returned ${produced?.javaClass?.name ?: "null"}, expected a collection.")
                    }
                    candidates.forEach { candidate ->
                        if (candidate is Source) sourceObjects += candidate
                        else error("$className.createSources() returned an incompatible source: ${candidate?.javaClass?.name ?: "null"}.")
                    }
                }
            }
        }
        if (isFactory && sourceObjects.isEmpty()) error("The declared SourceFactory returned no sources.")
        val catalogueObjects = sourceObjects.filterIsInstance<CatalogueSource>()
        if (catalogueObjects.isEmpty()) error("The extension did not expose any catalogue manga sources.")

        val language = extractLanguage(packageName)
        val extensionName = info.applicationInfo?.let {
            info.applicationInfo?.metaData?.getString("tachiyomix.name")
                ?: runCatching { packageManager.getApplicationLabel(it).toString() }.getOrDefault(packageName)
        } ?: packageName
        val loadedSources = catalogueObjects.distinctBy { it.id }.map { source ->
            val id = "$packageName:${source.id}"
            LoadedSource(id, packageName, source, extensionName, language)
        }
        val loaded = LoadedExtension(fingerprint, versionCode, loadedSources, loader, apkLastModified, apkLength)
        extensions[packageName] = loaded
        loadedSources.forEach { sources[it.id] = it }
        Log.i(TAG, "Loaded ${loadedSources.size} source(s) from $packageName")
        return loaded
    }

    fun popular(sourceId: String, page: Int): List<Map<String, Any?>> {
        val source = catalogueSource(sourceId)
        val result = runBlocking(Dispatchers.IO) { source.getPopularManga(page) }
        return mangasToMaps(sourceId, result)
    }

    fun latest(sourceId: String, page: Int): List<Map<String, Any?>> {
        val source = catalogueSource(sourceId)
        if (!source.supportsLatest) throw UnsupportedOperationException("${source.name} does not support latest updates.")
        val result = runBlocking(Dispatchers.IO) { source.getLatestUpdates(page) }
        return mangasToMaps(sourceId, result)
    }

    fun search(sourceId: String, page: Int, query: String?): List<Map<String, Any?>> {
        val source = catalogueSource(sourceId)
        val result = runBlocking(Dispatchers.IO) { source.getSearchManga(page, query.orEmpty(), source.getFilterList().let { FilterList(it) }) }
        return mangasToMaps(sourceId, result)
    }

    fun details(sourceId: String, mangaId: String): Map<String, Any?> {
        val loaded = requireSource(sourceId)
        val manga = findManga(loaded, mangaId)
        val details = runBlocking(Dispatchers.IO) { loaded.source.getMangaUpdate(manga, emptyList(), fetchDetails = true, fetchChapters = false).manga }
        mangaCache[cacheKey(sourceId, mangaId)] = details
        return mapOf(
            "manga" to mangaToMap(sourceId, details),
            "alternativeTitles" to runCatching { details.altTitles }.getOrDefault(emptyList()),
            "synopsis" to details.description,
            "tags" to runCatching { details.genres }.getOrDefault(details.genre?.split(",")?.map { it.trim() }.orEmpty()),
            "status" to statusName(details.status),
            "author" to details.author,
            "artist" to details.artist,
        )
    }

    fun chapters(sourceId: String, mangaId: String, language: String?): List<Map<String, Any?>> {
        val loaded = requireSource(sourceId)
        val manga = mangaCache[cacheKey(sourceId, mangaId)] ?: runBlocking(Dispatchers.IO) {
            loaded.source.getMangaDetails(findManga(loaded, mangaId))
        }
        mangaCache[cacheKey(sourceId, mangaId)] = manga
        val chapters = runBlocking(Dispatchers.IO) { loaded.source.getMangaUpdate(manga, emptyList(), fetchDetails = false, fetchChapters = true).chapters }
        return chapters.map { chapter ->
            mapOf(
                "sourceId" to sourceId,
                "mangaId" to mangaId,
                "id" to chapter.url,
                "name" to chapter.name,
                "number" to chapter.number,
                "language" to (language ?: loaded.source.lang),
                "scanlator" to chapter.scanlator,
                "publishedAt" to if (chapter.date_upload > 0L) java.text.SimpleDateFormat("yyyy-MM-dd'T'HH:mm:ss'Z'", Locale.US).format(java.util.Date(chapter.date_upload)) else null,
            )
        }
    }

    fun pages(sourceId: String, chapterId: String): List<Map<String, Any?>> {
        val loaded = requireSource(sourceId)
        val chapter = SChapter.create().apply { url = chapterId; name = chapterId }
        val pages = runBlocking(Dispatchers.IO) { loaded.source.getPageList(chapter) }
        return pages.mapIndexed { index, page ->
            val imageUrl = runBlocking(Dispatchers.IO) {
                page.imageUrl?.takeIf(String::isNotBlank)
                    ?: (loaded.source as? HttpSource)?.getImageUrl(page)
                    ?: page.url
            }
            page.imageUrl = imageUrl
            val headers = (loaded.source as? HttpSource)?.getPageHeaders(page)?.toMultimap()
                ?.mapValues { it.value.joinToString(", ") }.orEmpty()
            mapOf("url" to imageUrl, "headers" to headers, "index" to index)
        }
    }

    private val mangaCache = ConcurrentHashMap<String, SManga>()

    private fun mangasToMaps(sourceId: String, page: MangasPage): List<Map<String, Any?>> {
        return page.mangas.map { manga ->
            mangaCache[cacheKey(sourceId, manga.url)] = manga
            mangaToMap(sourceId, manga)
        }
    }

    private fun mangaToMap(sourceId: String, manga: SManga): Map<String, Any?> = mapOf(
        "sourceId" to sourceId,
        "id" to manga.url,
        "title" to manga.title,
        "coverUrl" to manga.thumbnail_url,
        "author" to manga.author,
        "description" to manga.description,
        "status" to statusName(manga.status),
        "tags" to runCatching { manga.genres }.getOrDefault(manga.genre?.split(",")?.map(String::trim).orEmpty()),
        "language" to (sources[sourceId]?.source?.lang ?: ""),
    )

    private fun findManga(loaded: LoadedSource, mangaId: String): SManga =
        mangaCache[cacheKey(loaded.id, mangaId)] ?: SManga.create().apply {
            url = mangaId
            title = mangaId
            initialized = false
        }

    private fun cacheKey(sourceId: String, mangaId: String) = "$sourceId|$mangaId"

    private fun catalogueSource(id: String): CatalogueSource =
        requireSource(id).source as? CatalogueSource
            ?: throw UnsupportedOperationException("This extension source does not support manga catalogue operations.")

    private fun requireSource(id: String): LoadedSource {
        val loaded = sources[id] ?: throw IllegalStateException("Source is not loaded. Refresh extensions and verify its signing key.")
        val currentInfo = packageInfo(loaded.packageName) ?: run {
            invalidate(loaded.packageName)
            throw SecurityException("The extension package is no longer installed.")
        }
        val fingerprint = signingFingerprint(currentInfo)
        if (fingerprint == null || !isTrusted(fingerprint)) {
            invalidate(loaded.packageName)
            throw SecurityException("Extension signing key is no longer trusted.")
        }
        val current = extensions[loaded.packageName]
        if (current == null || current.fingerprint != fingerprint || current.versionCode != longVersionCode(currentInfo)) {
            invalidate(loaded.packageName)
            throw SecurityException("Extension changed after it was loaded. Refresh the extension list.")
        }
        return loaded
    }

    private fun invalidate(packageName: String) {
        extensions.remove(packageName)?.sources?.forEach {
            sources.remove(it.id)
            mangaCache.keys.removeIf { key -> key.startsWith(it.id + "|") }
        }
    }

    private fun packageInfo(packageName: String): PackageInfo? {
        val flags = PackageManager.GET_META_DATA or signingFlags()
        return try {
            if (Build.VERSION.SDK_INT >= 33) packageManager.getPackageInfo(packageName, PackageManager.PackageInfoFlags.of(flags.toLong()))
            else {
                @Suppress("DEPRECATION")
                packageManager.getPackageInfo(packageName, flags)
            }
        } catch (_: PackageManager.NameNotFoundException) { null }
    }

    private fun ensureInjekt() {
        if (injektReady) return
        synchronized(this) {
            if (injektReady) return
            val application = context.applicationContext as Application
            val json = Json { ignoreUnknownKeys = true }
            Injekt.importModule(object : InjektModule {
                override fun InjektRegistrar.registerInjectables() {
                    // Register concrete singleton instances instead of factory type tokens.
                    // The factory helper in this Injekt build can lose generic type information
                    // at runtime and throw: "TypeReference constructed without actual type information".
                    addSingleton<Application>(application)
                    addSingleton<Context>(application)
                    addSingleton<NetworkHelper>(networkHelper)
                    addSingleton<OkHttpClient>(httpClient)
                    addSingleton<CookieJar>(cookieJar)
                    addSingleton<Json>(json)
                    addSingleton<StringFormat>(json)
                    addSingleton<SerialFormat>(json)
                    addSingleton<ProtoBuf>(ProtoBuf)
                }
            })
            injektReady = true
        }
    }

    private fun isTrusted(fingerprint: String): Boolean =
        trustPreferences.getStringSet("trusted_fingerprints", emptySet()).orEmpty()
            .any { normalizeFingerprint(it) == normalizeFingerprint(fingerprint) }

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

    private fun signingFlags() = if (Build.VERSION.SDK_INT >= 28) PackageManager.GET_SIGNING_CERTIFICATES else {
        @Suppress("DEPRECATION")
        PackageManager.GET_SIGNATURES
    }

    private fun longVersionCode(info: PackageInfo): Long =
        if (Build.VERSION.SDK_INT >= 28) info.longVersionCode else {
            @Suppress("DEPRECATION")
            info.versionCode.toLong()
        }

    private fun normalizeFingerprint(value: String) = value.lowercase(Locale.ROOT).replace(":", "").replace(" ", "")

    private fun inferApiVersion(version: String?): String? = version?.split('.')?.take(2)?.joinToString(".")
        ?.takeIf { it.toDoubleOrNull() != null }

    private fun isSupportedApi(value: String?): Boolean =
        value?.toDoubleOrNull()?.let { it == 1.4 || it == 1.6 } == true

    private fun extractLanguage(packageName: String): String {
        val parts = packageName.split('.')
        val index = parts.indexOf("extension")
        return if (index >= 0 && parts.size > index + 1) parts[index + 1] else ""
    }

    private fun statusName(status: Int): String = when (status) {
        SManga.ONGOING -> "Ongoing"
        SManga.COMPLETED -> "Completed"
        SManga.LICENSED -> "Licensed"
        SManga.PUBLISHING_FINISHED -> "Publishing finished"
        SManga.CANCELLED -> "Cancelled"
        SManga.ON_HIATUS -> "On hiatus"
        else -> "Unknown"
    }

    fun close() {
        extensions.clear()
        sources.clear()
        mangaCache.clear()
        httpClient.dispatcher.executorService.shutdown()
        httpClient.connectionPool.evictAll()
    }

    private companion object {
        const val TAG = "MangaKanMihonRuntime"
        const val FEATURE = "tachiyomi.extension"
        const val META_CLASS = "tachiyomi.extension.class"
        const val META_FACTORY = "tachiyomi.extension.factory"
    }
}
