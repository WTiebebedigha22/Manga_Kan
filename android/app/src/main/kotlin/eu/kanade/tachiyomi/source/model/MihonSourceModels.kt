@file:Suppress("DEPRECATION", "OVERRIDE_DEPRECATION", "unused")

package eu.kanade.tachiyomi.source.model

import android.net.Uri
import eu.kanade.tachiyomi.network.ProgressListener
import java.io.Serializable
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.serialization.Serializable as KSerializable
import kotlinx.serialization.Transient
import kotlinx.serialization.json.JsonObject

/**
 * Mihon-compatible Filter classes.
 * Ported from Mihon source-api for extension compatibility.
 */
sealed class Filter<T>(val name: String, var state: T) {
    open class Header(name: String) : Filter<Any>(name, 0)
    open class Separator(name: String = "") : Filter<Any>(name, 0)
    abstract class Select<V>(name: String, val values: Array<V>, state: Int = 0) : Filter<Int>(
        name,
        state,
    )
    abstract class Text(name: String, state: String = "") : Filter<String>(name, state)
    abstract class CheckBox(name: String, state: Boolean = false) : Filter<Boolean>(name, state)
    abstract class TriState(name: String, state: Int = STATE_IGNORE) : Filter<Int>(name, state) {
        fun isIgnored() = state == STATE_IGNORE
        fun isIncluded() = state == STATE_INCLUDE
        fun isExcluded() = state == STATE_EXCLUDE

        companion object {
            const val STATE_IGNORE = 0
            const val STATE_INCLUDE = 1
            const val STATE_EXCLUDE = 2
        }
    }

    abstract class Group<V>(name: String, state: List<V>) : Filter<List<V>>(name, state)

    abstract class Sort(name: String, val values: Array<String>, state: Selection? = null) :
        Filter<Sort.Selection?>(name, state) {
        data class Selection(val index: Int, val ascending: Boolean)
    }

    override fun equals(other: Any?): Boolean {
        if (this === other) return true
        if (other !is Filter<*>) return false

        return name == other.name && state == other.state
    }

    override fun hashCode(): Int {
        var result = name.hashCode()
        result = 31 * result + (state?.hashCode() ?: 0)
        return result
    }
}

/**
 * Mihon-compatible FilterList class.
 */
data class FilterList(val list: List<Filter<*>>) : List<Filter<*>> by list {

    constructor(vararg fs: Filter<*>) : this(if (fs.isNotEmpty()) fs.asList() else emptyList())

    override fun equals(other: Any?): Boolean {
        return false
    }

    override fun hashCode(): Int {
        return list.hashCode()
    }
}

/**
 * Mihon-compatible MangasPage data class.
 */
data class MangasPage(val mangas: List<SManga>, val hasNextPage: Boolean)

/**
 * Mihon-compatible Page class.
 * Ported from Mihon source-api for extension compatibility.
 * 
 * Includes [uri] and [ProgressListener] for binary compatibility with extensions.
 * Also carries the Tsundoku novel additions: [text], [statusFlow] and [progressFlow].
 */
@KSerializable
open class Page @JvmOverloads constructor(
    var index: Int,
    var url: String = "",
    var imageUrl: String? = null,
    @Transient var uri: Uri? = null,
) : ProgressListener {

    val number: Int
        get() = index + 1

    /**
     * Novel text content. This is a body property (not a constructor parameter)
     * to preserve binary compatibility with extensions compiled against the
     * upstream 4-param Page(index, url, imageUrl, uri) constructor.
     */
    @Transient
    var text: String? = null

    @Transient
    private val _statusFlow = MutableStateFlow<State>(State.Queue)

    @Transient
    val statusFlow = _statusFlow.asStateFlow()

    @Transient
    var status: State
        get() = _statusFlow.value
        set(value) {
            _statusFlow.value = value
        }

    @Transient
    private val _progressFlow = MutableStateFlow(0)

    @Transient
    val progressFlow = _progressFlow.asStateFlow()

    @Transient
    var progress: Int
        get() = _progressFlow.value
        set(value) {
            _progressFlow.value = value
        }

    override fun update(bytesRead: Long, contentLength: Long, done: Boolean) {
        progress = if (contentLength > 0) {
            (100 * bytesRead / contentLength).toInt()
        } else {
            -1
        }
    }

    fun copy(
        index: Int = this.index,
        url: String = this.url,
        imageUrl: String? = this.imageUrl,
    ): Page = Page(index, url, imageUrl)

    sealed interface State {
        data object Queue : State
        data object LoadPage : State
        data object DownloadImage : State
        data object Ready : State
        data class Error(val error: Throwable) : State
    }
}

/**
 * Context provided to a source when fetching chapter list for an existing manga.
 * Contains read-only information about the current state that sources can use
 * to optimize requests and avoid unnecessary network calls.
 *
 * Mirrors the real Tsundoku source-api (extensions-lib 1.4/1.6 novel ABI).
 *
 * @since 1.6.0
 */
data class RefreshContext(
    /**
     * The internal ID of the manga being refreshed.
     */
    val mangaId: Long,

    /**
     * List of chapters that currently exist locally for this manga, ordered by sourceOrder.
     */
    val existingChapters: List<SChapter>,

    /**
     * Unix timestamp (milliseconds) of when this manga was last successfully refreshed.
     */
    val lastFetchTime: Long,

    /**
     * When true, the caller requests a full re-fetch regardless of cached state.
     * Extensions should skip any count-based short-circuit logic.
     */
    val forceRefresh: Boolean = false,
)

/**
 * Mihon-compatible SChapter interface.
 * Ported from Mihon source-api for extension compatibility.
 */
interface SChapter : Serializable {

    var url: String

    var name: String

    var date_upload: Long

    var chapter_number: Float

    var scanlator: String?

    // TachiyomiX 1.6+ additions with default implementations for backward compatibility
    var number: String?
        get() = if (chapter_number >= 0) chapter_number.toString() else null
        set(value) {
            chapter_number = value?.toFloatOrNull() ?: -1f
        }

    var volume: String?
        get() = null
        set(value) {}

    var scanlators: List<String>
        get() = scanlator?.let { listOf(it) } ?: emptyList()
        set(value) {
            scanlator = value.joinToString(", ")
        }

    var note: String?
        get() = null
        set(value) {}

    var memo: JsonObject
        get() = JsonObject(emptyMap())
        set(value) {}

    // Tsundoku source-api additions (extensions-lib 1.4/1.6 novel ABI), all defaulted so
    // existing Mihon-era implementations and 1.4-compiled extensions keep working unchanged.

    /**
     * Whether this chapter is locked (e.g. requires payment or external access).
     */
    var locked: Boolean
        get() = false
        set(value) {}

    /**
     * Local read state. Source implementations should NOT set this — it is populated
     * by the app only when delivering SChapter instances to [SourceTracker] callbacks.
     */
    var read: Boolean
        get() = false
        set(value) {}

    /**
     * Local last-page-read position. Source implementations should NOT set this — it is
     * populated by the app only when delivering SChapter instances to [SourceTracker] callbacks.
     */
    var last_page_read: Int
        get() = 0
        set(value) {}

    fun copyFrom(other: SChapter) {
        name = other.name
        url = other.url
        date_upload = other.date_upload
        chapter_number = other.chapter_number
        scanlator = other.scanlator
        try {
            number = other.number
            volume = other.volume
            scanlators = other.scanlators
            note = other.note
            memo = other.memo
            locked = other.locked
            read = other.read
            last_page_read = other.last_page_read
        } catch (e: NoSuchMethodError) {
            // Fallback for compatibility
        }
    }

    companion object {
        fun create(): SChapter {
            return SChapterImpl()
        }
    }
}

/**
 * Default implementation of SChapter.
 */
class SChapterImpl : SChapter {

    override lateinit var url: String

    override lateinit var name: String

    override var date_upload: Long = 0

    override var chapter_number: Float = -1f

    override var scanlator: String? = null

    // Overridden fields in default implementation to back the new properties
    private var _number: String? = null
    override var number: String?
        get() {
            val local = _number
            if (local != null) return local
            return if (chapter_number >= 0) chapter_number.toString() else null
        }
        set(value) {
            _number = value
            val parsed = value?.toFloatOrNullCompat()
            if (parsed != null) {
                chapter_number = parsed
            }
        }

    override var volume: String? = null

    private var _scanlators: List<String>? = null
    override var scanlators: List<String>
        get() {
            val local = _scanlators
            if (local != null) return local
            return scanlator?.let { listOf(it) } ?: emptyList()
        }
        set(value) {
            _scanlators = value
            scanlator = value.joinToString(", ")
        }

    override var note: String? = null
    override var memo: JsonObject = JsonObject(emptyMap())
    override var locked: Boolean = false
    override var read: Boolean = false
    override var last_page_read: Int = 0
}

/**
 * Compatible helper function to parse float from string chapter number (e.g. "10.5a" -> 10.5f).
 */
fun String.toFloatOrNullCompat(): Float? {
    this.toFloatOrNull()?.let { return it }
    val clean = this.trim().replace(Regex("[a-zA-Z]+$"), "")
    return clean.toFloatOrNull()
}

/**
 * Mihon-compatible SManga interface.
 * Ported from Mihon source-api for extension compatibility.
 */
interface SManga : Serializable {

    var url: String

    var title: String

    var artist: String?

    var author: String?

    var description: String?

    var genre: String?

    var status: Int

    var thumbnail_url: String?

    var update_strategy: UpdateStrategy

    var initialized: Boolean

    // TachiyomiX 1.6+ additions with default implementations for backward compatibility
    var genres: List<String>
        get() {
            val g = try { genre } catch (e: Exception) { null }
            if (g.isNullOrBlank()) return emptyList()
            return g.split(", ").map { it.trim() }.filterNot { it.isBlank() }.distinct()
        }
        set(value) {
            genre = value.joinToString(", ")
        }

    var altTitles: List<String>
        get() = emptyList()
        set(value) {}

    var banner: String?
        get() = null
        set(value) {}

    // Newer extensions can explicitly omit an item's rating. The JVM ABI is unchanged.
    var contentRating: ContentRating?
        get() = ContentRating.SAFE
        set(value) {}

    var score: Int?
        get() = null
        set(value) {}

    var readingMode: ReadingMode?
        get() = null
        set(value) {}

    var memo: JsonObject
        get() = JsonObject(emptyMap())
        set(value) {}

    fun copy() = create().also {
        it.url = url
        it.title = title
        it.artist = artist
        it.author = author
        it.description = description
        it.genre = genre
        it.status = status
        it.thumbnail_url = thumbnail_url
        it.update_strategy = update_strategy
        it.initialized = initialized
        try {
            it.genres = genres
            it.altTitles = altTitles
            it.banner = banner
            it.contentRating = contentRating
            it.score = score
            it.readingMode = readingMode
            it.memo = memo
        } catch (e: NoSuchMethodError) {
            // Fallback for bytecode/compatibility issues
        }
    }

    // The extension ABI includes the enum field names, not just the setter descriptor.
    // Keep the legacy entries (and their ordinals) alongside TachiyomiX 1.7 names.
    enum class ContentRating { SAFE, SUGGESTIVE, ADULT, Everyone, Teen, Mature, Adults }
    // TachiyomiX 1.7 converts by exact name. Keep the older JVM fields and ordinals
    // for already-published extensions that use the original names.
    enum class ReadingMode { RIGHT_TO_LEFT, LEFT_TO_RIGHT, LONG_STRIP, RightToLeft, LeftToRight, LongStrip }

    companion object {
        const val UNKNOWN = 0
        const val ONGOING = 1
        const val COMPLETED = 2
        const val LICENSED = 3
        const val PUBLISHING_FINISHED = 4
        const val CANCELLED = 5
        const val ON_HIATUS = 6

        fun create(): SManga {
            return SMangaImpl()
        }
    }
}

/**
 * Default implementation of SManga.
 */
class SMangaImpl : SManga {

    override lateinit var url: String

    override lateinit var title: String

    override var artist: String? = null

    override var author: String? = null

    override var description: String? = null

    override var genre: String? = null

    override var status: Int = 0

    override var thumbnail_url: String? = null

    override var update_strategy: UpdateStrategy = UpdateStrategy.ALWAYS_UPDATE

    override var initialized: Boolean = false

    // Overridden fields in default implementation to back the new properties
    private var _genres: List<String>? = null
    override var genres: List<String>
        get() {
            val local = _genres
            if (local != null) return local
            val g = try { genre } catch (e: Exception) { null }
            if (g.isNullOrBlank()) return emptyList()
            return g.split(", ").map { it.trim() }.filterNot { it.isBlank() }.distinct()
        }
        set(value) {
            _genres = value
            genre = value.joinToString(", ")
        }

    override var altTitles: List<String> = emptyList()
    override var banner: String? = null
    override var contentRating: SManga.ContentRating? = SManga.ContentRating.SAFE
    override var score: Int? = null
    override var readingMode: SManga.ReadingMode? = null
    override var memo: JsonObject = JsonObject(emptyMap())
}

/**
 * Mihon-compatible manga update result.
 */
class SMangaUpdate(val manga: SManga, val chapters: List<SChapter>)

/**
 * Define the update strategy for a single [SManga].
 * The strategy used will only take effect on the library update.
 *
 * @since extensions-lib 1.4
 */
@Suppress("UNUSED")
enum class UpdateStrategy {
    /**
     * Series marked as always update will be included in the library
     * update if they aren't excluded by additional restrictions.
     */
    ALWAYS_UPDATE,

    /**
     * Series marked as only fetch once will be automatically skipped
     * during library updates. Useful for cases where the series is previously
     * known to be finished and have only a single chapter, for example.
     */
    ONLY_FETCH_ONCE,
}
