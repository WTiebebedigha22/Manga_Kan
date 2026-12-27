# Native Mihon/Tachiyomi extension runtime

## Implemented in PR #18

The Android host now bundles a native compatibility layer for the Mihon
extension API and routes source operations through it. The vendored API
surface is based on the Apache-2.0-licensed Mihon/Kototoro implementations;
see `licenses/MIHON_RUNTIME_NOTICE.md`.

Implemented pieces:

- Android package discovery for installed extension APKs.
- Explicit SHA-256 signing-key trust, with the installed package certificate
  rechecked before each source operation.
- Package version and signing-key changes invalidate cached extension objects.
- Dedicated child-first DEX classloader per extension APK. Shared host API,
  Kotlin, coroutine, serialization, OkHttp/Okio, RxJava, jsoup and Injekt types
  are delegated to the host classloader.
- Both `tachiyomi.extension.class` and `tachiyomi.extension.factory`
  entry points; factories can export multiple catalogue sources.
- Host Injekt bindings for Application, Context, NetworkHelper, OkHttp,
  CookieJar and serialization.
- API version gating for the discrete extension library versions **1.4**
  and **1.6**. Other versions are not silently treated as compatible.
- Flutter MethodChannel operations for popular, latest, search, details,
  chapters and page lists, including image request headers.
- Each loaded source is exposed with its own source ID, display name,
  language and latest-update capability. Dart can select and aggregate
  multiple installed sources rather than falling back to MangaDex.

The runtime uses an Android-hosted OkHttp client and a process-local cookie
jar. This is an initial compatibility layer: advanced Mihon behaviors such as
interactive Cloudflare challenge solving, full per-source preference
namespacing, all optional extension libraries and every source-specific
network interceptor are not yet guaranteed.

## Compatibility and security boundaries

Extensions are third-party executable code and run in the app process. Trust
only signing fingerprints from repositories you deliberately use. A trusted
extension has the same practical access to the app process as other loaded
code; a classloader is dependency isolation, not a security sandbox.

The host accepts only API 1.4 and 1.6 metadata. It does not claim API 1.7
compatibility. Each extension gets a separate classloader. Package updates,
certificate changes, or trust revocation invalidate cached source objects.
The runtime catches extension failures at the MethodChannel boundary so a
source error is reported rather than silently substituting MangaDex.

Android APK extensions are Android-only. iOS continues to use built-in Dart
adapters and portable declarative HTTPS sources; iOS cannot load Android DEX
code.

## Build configuration

The Android workflow pins the host dependency baseline needed by the API
surface, uses Kotlin 2.4.0, JitPack for the Mihon Injekt fork, minSdk 26,
and keep rules for classes invoked reflectively by extension APKs. The
workflow runs Flutter analysis/tests and assembles a release APK.

## Validation still required

A successful compile is not sufficient to prove binary compatibility with
every extension. Before calling the runtime fully validated, test real fixture
APKs built against API 1.4 and 1.6, including:

- A direct `Source` implementation and a multi-source `SourceFactory`.
- Popular/latest/search, manga details, chapters and page lists.
- A source requiring Referer/User-Agent headers and cookies.
- Package signature mismatch, trust revocation, and extension update.
- Constructor errors, missing dependencies, linkage errors, network errors,
  and source-specific parsing failures.
- Release APK execution on a physical Android device.

## References

- [Mihon source API](https://github.com/mihonapp/mihon/tree/main/source-api)
- [Mihon extension loader](https://github.com/mihonapp/mihon/blob/main/app/src/main/java/eu/kanade/tachiyomi/extension/util/ExtensionLoader.kt)
- [TachiyomiX API and host dependency requirements](https://github.com/mihonapp/tachiyomix)
- [Keiyoushi extension dependency notes](https://github.com/keiyoushi/extensions-source/blob/main/docs/libraries.md)
- [Kototoro Mihon integration architecture](https://kototoro-app.github.io/Kototoro/reference/mihon-integration)
