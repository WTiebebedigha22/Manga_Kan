# Native Mihon/Tachiyomi extension runtime

## Current state

Manga_Kan can discover separately installed Android extension APKs, verify their
signing certificate against a repository fingerprint, and let the user explicitly
trust that certificate. The current host does **not** execute extension source
classes. Trusted APKs therefore remain visible but do not export selectable
manga sources yet.

The Android host recognizes the Mihon extension metadata keys:

- `tachiyomi.extension` package feature
- `tachiyomix.name`
- `tachiyomix.extensionLib`
- `tachiyomi.extension.class`

The supported extension-library versions are the discrete versions **1.4** and
**1.6**. Do not treat the interval between them as supported. The installed
extension descriptor exposes its API version, declared source class, trust
status, and runtime availability to Flutter.

## Why APK installation is not execution

Mihon/Tachiyomi extensions are compiled with the extension API as a
`compileOnly` dependency. The extension APK does not contain the host-side
implementations of that API. The host must provide compatible implementations
for source interfaces, manga/chapter/page models, HTTP/network services,
coroutines, serialization, HTML parsing, preferences, and related utilities.
Adding the extension API stub artifact alone is not sufficient: its stub
implementations intentionally throw when called.

The official Mihon loader also does more than call a constructor. It validates
metadata and library compatibility, loads the extension with a delegated class
loader, supports both `Source` and `SourceFactory`, and preserves host
services expected by extension code.

## Runtime implementation requirements

1. Vendor or depend on a compatible, license-compliant host runtime layer for
   the supported API versions. Pin exact upstream revisions and preserve their
   licenses; do not copy only the API stubs and call that a runtime.
2. Load only packages whose signing certificate has been explicitly trusted.
   Re-check the installed package fingerprint at each load and after updates.
3. Validate the extension feature, metadata, library version, declared source
   class/factory, and package identity before class loading.
4. Load with a controlled delegated class loader and provide the expected
   runtime classes and dependencies. Do not execute extension code in the main
   Flutter UI thread.
5. Adapt the upstream source contract to Manga_Kan's `SourceAdapter`:
   popular, latest, search, details, chapters, page list, language, and image
   request headers.
6. Isolate source failures, cancellation, linkage errors, and timeouts so one
   broken extension cannot crash discovery or reading.
7. Add Android instrumentation tests using test extensions compiled against
   both supported API versions, including `SourceFactory`, network headers,
   chapter/page retrieval, signature mismatch, revoked trust, and update cases.

## Platform boundary

APK extensions are Android-only. iOS cannot load Android APKs or execute their
DEX code. iOS continues to use built-in Dart adapters and portable,
data-only HTTPS source packages. A portable package is not an APK runtime and
must not be presented as one.

## References

- Mihon loader: https://github.com/mihonapp/mihon/blob/main/app/src/main/java/eu/kanade/tachiyomi/extension/util/ExtensionLoader.kt
- TachiyomiX extension API and host requirements: https://github.com/mihonapp/tachiyomix
- Keiyoushi extension dependency notes: https://github.com/keiyoushi/extensions-source/blob/main/docs/libraries.md


## Android loader foundation (PR #18)

The first implementation slice adds `MihonExtensionClassLoader`, a per-APK
child-first `DexClassLoader`. Android/framework, Kotlin, coroutine,
serialization, OkHttp/Okio, Mihon API, and Injekt namespaces are delegated to
the host class space so extension and host objects cannot accidentally acquire
different class identities. Extension implementation classes and private
bundled libraries are loaded from the extension APK.

The loader is deliberately not wired into discovery yet. Delegation only works
when the host actually supplies the delegated classes; it does not supply
missing Mihon implementations or register Injekt bindings by itself. Loading
extensions before those services exist would turn a visible-but-unavailable
extension into a crash-prone partially loaded extension.

## Dependency and ABI constraints

TachiyomiX documents itself as a stub-only `compileOnly` API and explicitly
requires host implementations. Its current 1.7 documentation lists Kotlin
2.4.21, coroutines 1.11.0, kotlinx serialization 1.13.0, OkHttp 5.5.1,
jsoup 1.24.1, and the Mihon Injekt fork at revision `91edab2317`. Those are
not automatically safe to mix with the app's current Flutter/Android
dependency graph. The runtime must pin a tested 1.6 ABI dependency matrix
rather than importing the latest 1.7 stack wholesale.

The official Mihon `source-api` module also depends on Mihon's core networking
and common modules, Injekt, RxJava, jsoup, AndroidX preferences, and Compose
runtime. It is therefore not a standalone API artifact that can simply be
added to the generated Flutter app. The host implementation must either port
the needed API/runtime surface with its transitive dependencies or adopt a
maintained integration that supplies those services.

## Activation gate

Do not set `runtimeSupported=true` or expose APK sources until all of these
are implemented and verified:

- exact package/signature revalidation at load time (including package update
  and trust revocation);
- host implementations for API 1.4 and 1.6 contracts and Injekt bindings;
- source and factory entry-point loading;
- source-scoped HTTP client/cookie/header handling;
- actual source operations and Flutter model mapping;
- fixture APK tests for both API versions and factory-based extensions;
- failure isolation for constructor, linkage, network, timeout, and parsing
  failures.

A class successfully loaded by DexClassLoader is not proof that it can execute
a source method successfully.
