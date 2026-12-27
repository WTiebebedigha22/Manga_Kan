@file:Suppress("DEPRECATION", "OVERRIDE_DEPRECATION", "unused")

package eu.kanade.tachiyomi.source

import android.app.Application
import android.content.Context
import android.content.SharedPreferences
import androidx.preference.PreferenceScreen as AndroidPreferenceScreen
import eu.kanade.tachiyomi.source.model.FilterList
import eu.kanade.tachiyomi.source.model.MangasPage
import eu.kanade.tachiyomi.source.model.Page
import eu.kanade.tachiyomi.source.model.RefreshContext
import eu.kanade.tachiyomi.source.model.SChapter
import eu.kanade.tachiyomi.source.model.SManga
import eu.kanade.tachiyomi.source.model.SMangaUpdate
import kotlin.coroutines.Continuation
import kotlin.coroutines.resume
import kotlin.coroutines.resumeWithException
import kotlin.coroutines.suspendCoroutine
import rx.Observable
import uy.kohesive.injekt.Injekt
import uy.kohesive.injekt.api.get

/**
 * A basic interface for creating a source. It could be an online source, a local source, etc.
 * Ported from Mihon source-api for extension compatibility.
 */
interface Source {

    /**
     * ID for the source. Must be unique.
     */
    val id: Long

    /**
     * Name of the source.
     */
    val name: String

    val lang: String
        get() = ""

    /**
     * Whether this source provides novel (text-based) content instead of manga (image-based).
     * Novel sources should return text content via [fetchPageText].
     *
     * Declared as a default *method* (not a property) so the host's `-Xjvm-default` bridges
     * (`NovelSource$-CC.$default$isNovelSource`) match the real Tsundoku/NovelSourcery
     * source-api, whose `NovelSource` interface carries `isNovelSource()` as a default method.
     * This is what lets extensions compiled against extensions-lib 1.6/tsundoku link and load.
     *
     * @since extensions-lib 1.5
     */
    fun isNovelSource(): Boolean = false

    /**
     * Whether the source has support for latest updates.
     *
     * @since tachiyomix 1.6
     */
    val supportsLatest: Boolean
        get() = false

    /**
     * Returns the list of filters for the source.
     *
     * @since tachiyomix 1.6
     */
    fun getFilterList(): FilterList = FilterList()

    /**
     * Get a page with a list of manga.
     *
     * @since tachiyomix 1.6
     */
    suspend fun getPopularManga(page: Int): MangasPage {
        throw IllegalStateException("Not used")
    }

    /**
     * Get a page with a list of latest manga updates.
     *
     * @since tachiyomix 1.6
     */
    suspend fun getLatestUpdates(page: Int): MangasPage {
        throw IllegalStateException("Not used")
    }

    /**
     * Get a page with a list of manga.
     *
     * @since tachiyomix 1.6
     */
    suspend fun getSearchManga(page: Int, query: String, filters: FilterList): MangasPage {
        throw IllegalStateException("Not used")
    }

    /**
     * Get the updated details for a manga.
     *
     * @since extensions-lib 1.5
     * @param manga the manga to update.
     * @return the updated manga.
     */
    @Suppress("DEPRECATION")
    suspend fun getMangaDetails(manga: SManga): SManga {
        return fetchMangaDetails(manga).toBlocking().first()
    }

    /**
     * Get all the available chapters for a manga.
     *
     * @since extensions-lib 1.5
     * @param manga the manga to update.
     * @return the chapters for the manga.
     */
    @Suppress("DEPRECATION")
    suspend fun getChapterList(manga: SManga): List<SChapter> {
        return fetchChapterList(manga).toBlocking().first()
    }

    /**
     * Get all the available chapters for a manga with a [RefreshContext].
     *
     * Fork-only API from the real Tsundoku source-api (present in extensions-lib 1.4
     * and tsundoku main). Sources can use the provided context to avoid redundant requests
     * and implement intelligent delta refresh logic. The default implementation ignores the
     * context and falls back to the plain [getChapterList], so 1.4-compiled extensions that
     * override this keep working and everything else is unaffected.
     *
     * @since extensions-lib 1.6 (tsundoku fork only, superseded by [getMangaUpdate])
     * @param manga the manga to update.
     * @param context refresh context containing existing local state
     * @return the chapters for the manga.
     */
    @Deprecated(
        "Fork-only API superseded by upstream's getMangaUpdate, which now accepts existing chapters directly. " +
            "Kept temporarily so already-published extensions keep working; migrate to getMangaUpdate.",
        ReplaceWith("getMangaUpdate"),
    )
    @Suppress("DEPRECATION")
    suspend fun getChapterList(manga: SManga, context: RefreshContext): List<SChapter> {
        // Default implementation falls back to original method for backwards compatibility
        return getChapterList(manga)
    }

    /**
     * Fetch updated manga details and/or chapters using the TachiyomiX 1.6 combined API.
     *
     * @since tachiyomix 1.6
     */
    suspend fun getMangaUpdate(
        manga: SManga,
        chapters: List<SChapter>,
        fetchDetails: Boolean,
        fetchChapters: Boolean,
    ): SMangaUpdate {
        val updatedManga = if (fetchDetails) getMangaDetails(manga) else manga
        val updatedChapters = if (fetchChapters) getChapterList(manga) else chapters
        return SMangaUpdate(updatedManga, updatedChapters)
    }

    /**
     * Get the list of pages a chapter has. Pages should be returned
     * in the expected order; the index is ignored.
     *
     * @since extensions-lib 1.5
     * @param chapter the chapter.
     * @return the pages for the chapter.
     */
    @Suppress("DEPRECATION")
    suspend fun getPageList(chapter: SChapter): List<Page> {
        return fetchPageList(chapter).toBlocking().first()
    }

    /**
     * Fetches the text content for a novel page. Only meaningful when [isNovelSource] is true;
     * manga sources never call this. A novel chapter is a single [Page] whose text is returned
     * here, so the one content fetch happens in this method.
     *
     * The default throws for non-novel sources, preserving manga behavior; novel extensions
     * override this to return the chapter body. The default also keeps extensions compiled
     * against extensions-lib 1.4 (which predates this member) fully compatible.
     *
     * @since extensions-lib 1.5
     * @param page the page to fetch; use [Page.url] to make the request.
     * @return the HTML or text content to display.
     */
    suspend fun fetchPageText(page: Page): String =
        throw UnsupportedOperationException("Not a novel source")

    @Deprecated(
        "Use the non-RxJava API instead",
        ReplaceWith("getMangaDetails"),
    )
    fun fetchMangaDetails(manga: SManga): Observable<SManga> =
        throw IllegalStateException("Not used")

    @Deprecated(
        "Use the non-RxJava API instead",
        ReplaceWith("getChapterList"),
    )
    fun fetchChapterList(manga: SManga): Observable<List<SChapter>> =
        throw IllegalStateException("Not used")

    @Deprecated(
        "Use the non-RxJava API instead",
        ReplaceWith("getPageList"),
    )
    fun fetchPageList(chapter: SChapter): Observable<List<Page>> =
        throw IllegalStateException("Not used")
}

/**
 * Mihon-compatible CatalogueSource interface.
 * A source that supports browsing and searching.
 */
interface CatalogueSource : Source {

	/**
	 * Whether the source provides related manga directly.
	 *
	 * Keiyoushi's v16 API uses this contract; legacy sources keep the default
	 * disabled value and continue through Kototoro's title-search fallback.
	 */
	open val supportsRelatedMangas: Boolean
		get() = false

	open val disableRelatedMangasBySearch: Boolean
		get() = false

	open val disableRelatedMangas: Boolean
		get() = false

	open suspend fun fetchRelatedMangaList(manga: SManga): List<SManga> = emptyList()

    /**
     * An ISO 639-1 compliant language code (two letters in lower case).
     */
    override val lang: String

    /**
     * Whether the source has support for latest updates.
     */
    override val supportsLatest: Boolean

    /**
     * Get a page with a list of manga.
     *
     * @since extensions-lib 1.5
     * @param page the page number to retrieve.
     */
    @Suppress("DEPRECATION")
    override suspend fun getPopularManga(page: Int): MangasPage {
        return fetchPopularManga(page).toBlocking().first()
    }

    /**
     * Get a page with a list of manga.
     *
     * @since extensions-lib 1.5
     * @param page the page number to retrieve.
     * @param query the search query.
     * @param filters the list of filters to apply.
     */
    @Suppress("DEPRECATION")
    override suspend fun getSearchManga(page: Int, query: String, filters: FilterList): MangasPage {
        return fetchSearchManga(page, query, filters).toBlocking().first()
    }

    /**
     * Get a page with a list of latest manga updates.
     *
     * @since extensions-lib 1.5
     * @param page the page number to retrieve.
     */
    @Suppress("DEPRECATION")
    override suspend fun getLatestUpdates(page: Int): MangasPage {
        return fetchLatestUpdates(page).toBlocking().first()
    }

    /**
     * Returns the list of filters for the source.
     */
    override fun getFilterList(): FilterList

    @Deprecated(
        "Use the non-RxJava API instead",
        ReplaceWith("getPopularManga"),
    )
    fun fetchPopularManga(page: Int): Observable<MangasPage> =
        throw IllegalStateException("Not used")

    @Deprecated(
        "Use the non-RxJava API instead",
        ReplaceWith("getSearchManga"),
    )
    fun fetchSearchManga(page: Int, query: String, filters: FilterList): Observable<MangasPage> =
        throw IllegalStateException("Not used")

    @Deprecated(
        "Use the non-RxJava API instead",
        ReplaceWith("getLatestUpdates"),
    )
    fun fetchLatestUpdates(page: Int): Observable<MangasPage> =
        throw IllegalStateException("Not used")
}

/**
 * A factory for creating sources at runtime.
 */
interface SourceFactory {
    /**
     * Create a new copy of the sources
     * @return The created sources
     */
    fun createSources(): List<Source>
}

/**
 * Mihon-compatible ConfigurableSource interface.
 * Sources implementing this can provide user-configurable settings.
 */
interface ConfigurableSource : Source {

    /**
     * Gets instance of [SharedPreferences] scoped to the specific source.
     *
     * @since extensions-lib 1.5
     */
    fun getSourcePreferences(): SharedPreferences =
        Injekt.get<Application>().getSharedPreferences(preferenceKey(), Context.MODE_PRIVATE)

    fun setupPreferenceScreen(screen: PreferenceScreen)
}

fun ConfigurableSource.preferenceKey(): String = "source_$id"

// TODO: use getSourcePreferences once all extensions are on ext-lib 1.5
fun ConfigurableSource.sourcePreferences(): SharedPreferences =
    Injekt.get<Application>().getSharedPreferences(preferenceKey(), Context.MODE_PRIVATE)

fun sourcePreferences(key: String): SharedPreferences =
    Injekt.get<Application>().getSharedPreferences(key, Context.MODE_PRIVATE)

/**
 * A source that explicitly states it doesn't require traffic considerations.
 * 
 * Usually used for self-hosted sources that don't have rate limits.
 */
interface UnmeteredSource

/**
 * Mihon-compatible PreferenceScreen type alias.
 */
typealias PreferenceScreen = AndroidPreferenceScreen

/**
 * A source that declares its own request-pacing requirements.
 *
 * Sources implementing this interface tell the host app the minimum and recommended
 * delay to leave between requests to their site. The app uses this to seed and clamp
 * its own per-extension rate-limit settings, but extensions should not rely solely on
 * the host app enforcing this - a resilient extension bakes its own throttling in too.
 *
 * Mirrors the real Tsundoku source-api (extensions-lib 1.6 novel ABI).
 */
interface RateLimited {
    /**
     * The minimum delay (in milliseconds) this source needs between requests.
     * The app will not let a user configure less delay than this for the source.
     */
    val minimumDelayMillis: Long

    /**
     * The delay (in milliseconds) this source's author recommends between requests.
     * Used to seed the default value in the app's per-extension rate-limit settings.
     */
    val recommendedDelayMillis: Long
        get() = minimumDelayMillis

    /**
     * How many requests this source can tolerate in a quick burst before [recommendedDelayMillis]
     * needs to be enforced. For example, a value of 3 lets 3 requests through immediately (or
     * with minimal spacing), then the next request waits out the full delay window - useful for
     * sources where a handful of requests per novel (e.g. one per chapter) is fine, but a long
     * unbroken stream is not. Purely a UI-default seed, like [recommendedDelayMillis] - not a
     * hard-enforced cap the way [minimumDelayMillis] is.
     */
    val recommendedPermits: Int
        get() = 1
}

/**
 * Optional interface a [Source] can implement to react to user reading/library events.
 *
 * These are gated by the user's "minimum chapters before
 * tracking" preference.
 * Failures should be raised as exceptions; the dispatcher logs them and shows a toast.
 *
 * Most extensions don't need this — only those backed by a remote service that wants
 * to mirror local reading state.
 *
 * Mirrors the real Tsundoku source-api (extensions-lib 1.6 novel ABI).
 *
 * @since extensions-lib 1.6
 */
interface SourceTracker {

    /** Whether this source wants chapter read/unread callbacks. Default true. */
    val supportsChapterTracking: Boolean
        get() = true

    /** Whether this source wants favorite/unfavorite callbacks. Default false. */
    val supportsFavoritesTracking: Boolean
        get() = false

    /**
     * Called after chapters are marked read.
     *
     * @param manga the manga whose chapters were touched.
     * @param changedChapters chapters whose read state flipped to read in this batch.
     *                        May contain arbitrary numbers (e.g. 1, 3, 4) — not just the latest.
     * @param allChapters every chapter the app knows about for this manga, with current
     *                    [SChapter.read] state populated. Use this if you need full
     *                    "marked vs unmarked" context.
     * @param categories names of categories this manga belongs to. Empty list if the
     *                   manga has no user-named categories (e.g. only in Default).
     */
    suspend fun onChaptersRead(
        manga: SManga,
        changedChapters: List<SChapter>,
        allChapters: List<SChapter>,
        categories: List<String>,
    ) = Unit

    /** Called after chapters are marked unread. Same parameters as [onChaptersRead]. */
    suspend fun onChaptersUnread(
        manga: SManga,
        changedChapters: List<SChapter>,
        allChapters: List<SChapter>,
        categories: List<String>,
    ) = Unit

    /** Called after the user added this manga to the library. */
    suspend fun onFavorited(
        manga: SManga,
        categories: List<String>,
    ) = Unit

    /** Called after the user removed this manga from the library. */
    suspend fun onUnfavorited(
        manga: SManga,
        categories: List<String>,
    ) = Unit
}

/**
 * True when [Source] implements [SourceTracker] under either classloader.
 */
fun Source.isSourceTracker(): Boolean {
    if (this is SourceTracker) return true
    return this::class.java.allInterfaceNames()
        .contains("eu.kanade.tachiyomi.source.SourceTracker")
}

/**
 * Reads a Boolean property on [Source] via reflection. Used for the optional
 * `supportsChapterTracking` / `supportsFavoritesTracking` flags so the dispatcher
 * doesn't have to cast the source to its own SourceTracker class.
 */
fun Source.sourceTrackerBoolean(propertyName: String, default: Boolean): Boolean {
    if (this is SourceTracker) {
        return when (propertyName) {
            "supportsChapterTracking" -> this.supportsChapterTracking
            "supportsFavoritesTracking" -> this.supportsFavoritesTracking
            else -> default
        }
    }
    return try {
        // Try `getSupportsChapterTracking()` Kotlin property accessor first, then the bare name.
        val getter = "get" + propertyName.replaceFirstChar { it.uppercase() }
        val method = runCatching { this::class.java.getMethod(getter) }.getOrNull()
            ?: runCatching { this::class.java.getMethod(propertyName) }.getOrNull()
            ?: return default
        method.invoke(this) as? Boolean ?: default
    } catch (_: Exception) {
        default
    }
}

/**
 * Invokes one of the four [SourceTracker] callbacks by reflection so the call
 * works across classloaders. Same param list as the interface methods.
 */
@Suppress("UNCHECKED_CAST")
suspend fun Source.invokeSourceTrackerCallback(
    method: SourceTrackerMethod,
    manga: SManga,
    changedChapters: List<SChapter>,
    allChapters: List<SChapter>,
    categories: List<String>,
) {
    if (this is SourceTracker) {
        when (method) {
            SourceTrackerMethod.ON_CHAPTERS_READ -> onChaptersRead(manga, changedChapters, allChapters, categories)
            SourceTrackerMethod.ON_CHAPTERS_UNREAD -> onChaptersUnread(manga, changedChapters, allChapters, categories)
            SourceTrackerMethod.ON_FAVORITED -> onFavorited(manga, categories)
            SourceTrackerMethod.ON_UNFAVORITED -> onUnfavorited(manga, categories)
        }
        return
    }
    suspendCoroutine<Unit> { continuation ->
        try {
            val cls = this::class.java
            val reflectMethod = when (method) {
                SourceTrackerMethod.ON_CHAPTERS_READ,
                SourceTrackerMethod.ON_CHAPTERS_UNREAD,
                -> cls.getMethod(
                    method.methodName,
                    SManga::class.java,
                    List::class.java,
                    List::class.java,
                    List::class.java,
                    Continuation::class.java,
                )

                SourceTrackerMethod.ON_FAVORITED,
                SourceTrackerMethod.ON_UNFAVORITED,
                -> cls.getMethod(
                    method.methodName,
                    SManga::class.java,
                    List::class.java,
                    Continuation::class.java,
                )
            }
            val callback = object : Continuation<Any?> {
                override val context = continuation.context
                override fun resumeWith(result: Result<Any?>) {
                    result.fold(
                        onSuccess = { continuation.resume(Unit) },
                        onFailure = { continuation.resumeWithException(it) },
                    )
                }
            }
            val args: Array<Any?> = when (method) {
                SourceTrackerMethod.ON_CHAPTERS_READ,
                SourceTrackerMethod.ON_CHAPTERS_UNREAD,
                -> arrayOf(manga, changedChapters, allChapters, categories, callback)

                SourceTrackerMethod.ON_FAVORITED,
                SourceTrackerMethod.ON_UNFAVORITED,
                -> arrayOf(manga, categories, callback)
            }
            val result = reflectMethod.invoke(this, *args)
            if (result != kotlin.coroutines.intrinsics.COROUTINE_SUSPENDED) {
                continuation.resume(Unit)
            }
        } catch (e: Exception) {
            continuation.resumeWithException(e)
        }
    }
}

enum class SourceTrackerMethod(val methodName: String) {
    ON_CHAPTERS_READ("onChaptersRead"),
    ON_CHAPTERS_UNREAD("onChaptersUnread"),
    ON_FAVORITED("onFavorited"),
    ON_UNFAVORITED("onUnfavorited"),
}

private fun Class<*>.allInterfaceNames(): List<String> {
    val result = mutableListOf<String>()
    var current: Class<*>? = this
    while (current != null) {
        current.interfaces.forEach { collectInterfaces(it, result) }
        current = current.superclass
    }
    return result
}

private fun collectInterfaces(iface: Class<*>, out: MutableList<String>) {
    out += iface.name
    iface.interfaces.forEach { collectInterfaces(it, out) }
}

/**
 * Marker interface for novel (text-based) sources.
 *
 * Detection is via the [Source.isNovelSource] default method and the text API is
 * [Source.fetchPageText]; neither requires this interface. It is kept for source
 * compatibility with existing extensions that declare `: HttpSource(), NovelSource`. New
 * sources just set `isNovelSource()` and override [Source.fetchPageText].
 *
 * The default override here mirrors the real Tsundoku source-api (extensions-lib 1.4/1.6
 * novel ABI), whose `NovelSource.isNovelSource()` default returns true; compiled with
 * `-Xjvm-default=all-compatibility` this emits the `NovelSource$-CC.$default$isNovelSource`
 * bridge that NovelSourcery extensions reference from their own `isNovelSource()` overrides.
 */
interface NovelSource : Source {
    override fun isNovelSource(): Boolean = true
}
