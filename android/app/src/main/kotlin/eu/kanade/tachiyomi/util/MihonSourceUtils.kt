@file:Suppress("DEPRECATION", "OVERRIDE_DEPRECATION", "unused")

package eu.kanade.tachiyomi.util

import kotlin.coroutines.resume
import kotlin.coroutines.resumeWithException
import kotlinx.coroutines.suspendCancellableCoroutine
import okhttp3.Response
import org.jsoup.Jsoup
import org.jsoup.nodes.Document
import org.jsoup.nodes.Element
import rx.Observable
import rx.Subscription

/**
 * Awaits a single value from the [Observable] and returns it.
 */
suspend fun <T> Observable<T>.awaitSingle(): T = suspendCancellableCoroutine { continuation ->
    val subscription: Subscription = first().subscribe(
        { continuation.resume(it) },
        { continuation.resumeWithException(it) }
    )
    
    continuation.invokeOnCancellation {
        subscription.unsubscribe()
    }
}

/**
 * Jsoup extension functions for Mihon compatibility.
 */

fun Element.selectText(css: String, defaultValue: String? = null): String? {
    return select(css).first()?.text() ?: defaultValue
}

fun Element.selectInt(css: String, defaultValue: Int = 0): Int {
    return select(css).first()?.text()?.toInt() ?: defaultValue
}

fun Element.attrOrText(css: String): String {
    return if (css != "text") attr(css) else text()
}

/**
 * Returns a Jsoup document for this response.
 * @param html the body of the response. Use only if the body was read before calling this method.
 */
fun Response.asJsoup(html: String? = null): Document {
    return Jsoup.parse(html ?: body.string(), request.url.toString())
}
