@file:Suppress("DEPRECATION", "unused")

package eu.kanade.tachiyomi.network.interceptor

import java.io.IOException
import java.util.concurrent.TimeUnit
import kotlin.time.Duration
import kotlin.time.Duration.Companion.seconds
import okhttp3.HttpUrl
import okhttp3.HttpUrl.Companion.toHttpUrl
import okhttp3.Interceptor
import okhttp3.OkHttpClient
import okhttp3.Response

/**
 * A stubbed CloudflareInterceptor for Mihon extension compatibility.
 * Modern Mihon handles Cloudflare via the main client, so this is mostly a passthrough.
 */
class CloudflareInterceptor : Interceptor {
    override fun intercept(chain: Interceptor.Chain): Response {
        return chain.proceed(chain.request())
    }
}

/**
 * Required by newer Mihon extensions as the first interceptor in the default client.
 */
class UncaughtExceptionInterceptor : Interceptor {

	override fun intercept(chain: Interceptor.Chain): Response {
		return try {
			chain.proceed(chain.request())
		} catch (error: Exception) {
			if (error is IOException) {
				throw error
			}
			throw IOException(error)
		}
	}
}

class UserAgentInterceptor(
	private val defaultUserAgentProvider: () -> String,
) : Interceptor {

	override fun intercept(chain: Interceptor.Chain): Response {
		val originalRequest = chain.request()

		return if (originalRequest.header("User-Agent").isNullOrEmpty()) {
			val newRequest = originalRequest
				.newBuilder()
				.removeHeader("User-Agent")
				.addHeader("User-Agent", defaultUserAgentProvider())
				.build()
			chain.proceed(newRequest)
		} else {
			chain.proceed(originalRequest)
		}
	}
}

/**
 * A stubbed RateLimitInterceptor for Mihon extension compatibility.
 * In a real implementation, this would handle actual rate limiting.
 */
fun OkHttpClient.Builder.rateLimit(
    permits: Int,
    period: Long = 1,
    unit: TimeUnit = TimeUnit.SECONDS,
): OkHttpClient.Builder {
    return addInterceptor(RateLimitInterceptor(permits, period, unit))
}

/**
 * Duration-based overload used by Aniyomi extension-lib 14+.
 */
fun OkHttpClient.Builder.rateLimit(
    permits: Int,
    period: Duration = 1.seconds,
): OkHttpClient.Builder {
    return addInterceptor(RateLimitInterceptor(permits, period.inWholeMilliseconds, TimeUnit.MILLISECONDS))
}

/**
 * Overload for extensions using milliseconds.
 */
fun OkHttpClient.Builder.rateLimitHost(
    permits: Int,
    period: Long = 1,
    unit: TimeUnit = TimeUnit.SECONDS,
): OkHttpClient.Builder {
    return addInterceptor(RateLimitInterceptor(permits, period, unit))
}

class RateLimitInterceptor(
    private val permits: Int,
    private val period: Long,
    private val unit: TimeUnit,
) : Interceptor {
    
    // Minimal implementation: just pass through or a simple delay
    override fun intercept(chain: Interceptor.Chain): Response {
        return chain.proceed(chain.request())
    }
}

/**
 * Rate limit interceptor for specific hosts.
 * 
 * This is a compatibility shim for Mihon extensions that use SpecificHostRateLimitInterceptor.
 */
class SpecificHostRateLimitInterceptor(
    private val host: HttpUrl,
    private val permits: Int = 1,
    private val period: Long = 1,
    private val unit: TimeUnit = TimeUnit.SECONDS,
) : Interceptor {
    
    private val requestQueue = ArrayList<Long>(permits)
    private val rateLimitMillis = unit.toMillis(period)
    
    @Synchronized
    override fun intercept(chain: Interceptor.Chain): Response {
        val request = chain.request()
        
        // Only apply rate limiting to requests matching the host
        if (!request.url.host.equals(host.host, ignoreCase = true)) {
            return chain.proceed(request)
        }
        
        // Clean up old requests
        val now = System.currentTimeMillis()
        requestQueue.removeAll { it < now - rateLimitMillis }
        
        // Wait if necessary
        if (requestQueue.size >= permits) {
            val oldestRequest = requestQueue.minOrNull() ?: now
            val waitTime = rateLimitMillis - (now - oldestRequest)
            if (waitTime > 0) {
                try {
                    Thread.sleep(waitTime)
                } catch (e: InterruptedException) {
                    throw IOException("Rate limit wait interrupted", e)
                }
            }
            // Remove oldest request
            requestQueue.removeAll { it <= oldestRequest }
        }
        
        // Add current request
        requestQueue.add(System.currentTimeMillis())
        
        return chain.proceed(request)
    }
}

/**
 * Extension function to add specific host rate limiting to OkHttpClient.
 */
fun OkHttpClient.Builder.rateLimit(
    host: HttpUrl,
    permits: Int = 1,
    period: Long = 1,
    unit: TimeUnit = TimeUnit.SECONDS,
): OkHttpClient.Builder {
    return addInterceptor(SpecificHostRateLimitInterceptor(host, permits, period, unit))
}

/**
 * Extension function to add specific host rate limiting by hostname.
 */
fun OkHttpClient.Builder.rateLimit(
    hostname: String,
    permits: Int = 1,
    period: Long = 1,
    unit: TimeUnit = TimeUnit.SECONDS,
): OkHttpClient.Builder {
    val url = HttpUrl.Builder()
        .scheme("https")
        .host(hostname)
        .build()
    return rateLimit(url, permits, period, unit)
}

/**
 * Alias for rateLimit(HttpUrl, ...) - used by some extensions.
 */
fun OkHttpClient.Builder.rateLimitHost(
    url: HttpUrl,
    permits: Int = 1,
    period: Long = 1,
    unit: TimeUnit = TimeUnit.SECONDS,
): OkHttpClient.Builder {
    return rateLimit(url, permits, period, unit)
}

/**
 * Duration-based overload used by Aniyomi extension-lib 14+.
 */
fun OkHttpClient.Builder.rateLimitHost(
    httpUrl: HttpUrl,
    permits: Int,
    period: Duration = 1.seconds,
): OkHttpClient.Builder {
    return addInterceptor(
        SpecificHostRateLimitInterceptor(
            host = httpUrl,
            permits = permits,
            period = period.inWholeMilliseconds,
            unit = TimeUnit.MILLISECONDS,
        ),
    )
}

/**
 * Alias for rateLimit(String, ...) - used by some extensions.
 */
fun OkHttpClient.Builder.rateLimitHost(
    hostname: String,
    permits: Int = 1,
    period: Long = 1,
    unit: TimeUnit = TimeUnit.SECONDS,
): OkHttpClient.Builder {
    return rateLimit(hostname, permits, period, unit)
}

/**
 * Duration-based string overload used by Aniyomi extension-lib 14+.
 */
fun OkHttpClient.Builder.rateLimitHost(
    url: String,
    permits: Int,
    period: Duration = 1.seconds,
): OkHttpClient.Builder {
    return rateLimitHost(url.toHttpUrl(), permits, period)
}
