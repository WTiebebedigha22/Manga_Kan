package app.mangakan.manga_kan

import dalvik.system.DexClassLoader
import java.io.File

/**
 * Child-first loader for a single trusted Mihon/Tachiyomi extension APK.
 *
 * The extension must not get private copies of host API or shared runtime classes:
 * those types cross the extension/host boundary and must have one class identity.
 * Extension implementation and bundled libraries remain child-first so unrelated
 * APK dependencies cannot collide with Manga_Kan's dependencies.
 *
 * The host bundles the compatible source API and registers Injekt services
 * before an extension entry point is instantiated. This loader keeps each
 * extension's implementation and private dependencies isolated from siblings.
 */
internal class MihonExtensionClassLoader(
    apkPath: String,
    optimizedDirectory: File,
    librarySearchPath: String?,
    parent: ClassLoader,
) : DexClassLoader(
    apkPath,
    optimizedDirectory.absolutePath,
    librarySearchPath,
    parent,
) {
    override fun loadClass(name: String, resolve: Boolean): Class<*> {
        // DexClassLoader on Android does not expose getClassLoadingLock to Kotlin.
        // A per-loader monitor still serializes class definition safely.
        synchronized(this) {
            findLoadedClass(name)?.let { return it }

            if (mustDelegateToHost(name)) {
                return parent.loadClass(name)
            }

            val loaded = try {
                findClass(name)
            } catch (_: ClassNotFoundException) {
                parent.loadClass(name)
            }

            if (resolve && loaded.classLoader === this) {
                resolveClass(loaded)
            }
            return loaded
        }
    }

    private fun mustDelegateToHost(className: String): Boolean =
        HOST_CLASS_PREFIXES.any(className::startsWith) ||
            className in HOST_CLASSES

    private companion object {
        val HOST_CLASS_PREFIXES = arrayOf(
            "android.",
            "androidx.",
            "java.",
            "javax.",
            "kotlin.",
            "kotlinx.coroutines.",
            "kotlinx.serialization.",
            "rx.",
            "org.jsoup.",
            "androidx.preference.",
            "okhttp3.",
            "okio.",
            "eu.kanade.tachiyomi.source.",
            "eu.kanade.tachiyomi.network.",
            "eu.kanade.tachiyomi.util.",
            "uy.kohesive.injekt.",
        )

        val HOST_CLASSES = setOf(
            "kotlin.Metadata",
        )
    }
}
