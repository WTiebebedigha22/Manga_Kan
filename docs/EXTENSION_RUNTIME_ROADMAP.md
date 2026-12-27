# Manga_kan unified source and extension runtime

## Compatibility target

Manga_kan uses one Dart SourceAdapter contract on every platform. Native Dart adapters remain cross-platform. Android may additionally expose enabled Mihon/Tachiyomi extension sources through the app.mangakan/extensions MethodChannel.

Mihon extensions are executable third-party code. Repository metadata is not a trust decision. The host must verify the APK signing certificate SHA-256 against the repository signing key or an explicit user-approved fingerprint before enabling an extension. Unknown fingerprints remain untrusted. A valid signature proves publisher continuity, not that code is benign.

## Runtime requirements

- Read extension manifests with PackageManager and validate the tachiyomi.extension feature, extension API metadata, and declared source classes.
- Support only API generations for which Manga_kan ships the matching runtime. Current Mihon ecosystem packages may target TachiyomiX 1.6; legacy packages can use incompatible metadata and dependencies. Never infer compatibility from package name alone.
- A compile-only extension stub is not a runtime implementation. The host must supply compatible API classes and dependency versions.
- Verify trust before loading. PathClassLoader is not a sandbox: loaded code executes with host-process privileges.
- APK installation must be user initiated through Android's package installer. REQUEST_INSTALL_PACKAGES does not permit silent installation.
- Execute extension work off the UI thread, isolate failures per source, and preserve request headers and source-scoped cookies.
- On iOS, Windows, macOS and Linux, keep APK execution unavailable and continue using native Dart adapters.

## M-Extension-Server evaluation (December 2026)

M-Extension-Server is a plausible implementation base: its Android plugin bundles a Mihon-compatible source API, extension class loader, network helpers, and an HTTP bridge. Its source is published under MPL-2.0, so any vendored or modified source must retain the required notices and make corresponding source available.

It is not a drop-in dependency for Manga_kan yet:

- The Flutter package currently declares Dart SDK `^3.9.2`, while Manga_kan promises Dart `>=3.4.0`.
- Its Android library build pins AGP 9.1.0, Kotlin 2.4.0, and compileSdk 36; these versions must be reconciled with the Flutter-generated host build, not assumed compatible.
- Its current `/dalvik` request protocol loads an APK and invokes `loadedExtension.source`, which is only the first source. The request model has no source selector, so multi-source extension APKs cannot be routed correctly.
- The bridge exposes catalogue, details, chapter and page methods, but Manga_kan still needs an adapter for source discovery, stable source IDs, language metadata, image headers, cookies, and per-source error handling.
- The desktop server JAR and iOS embedded JVM are separate runtime deliverables; Android integration alone does not satisfy the cross-platform extension requirement.

Do not add the package as a dependency or raise Manga_kan's minimum Dart/Flutter versions until the build matrix and runtime contract have been validated. Prefer a pinned, auditable upstream revision over a floating branch.

## Delivery stages

1. Shared typed models, adapter contract, MethodChannel boundary, platform-safe behavior, and isolated aggregation.
2. Migrate persistence and page networking to (sourceId, mangaId, chapterId) identities without discarding legacy records or downloaded files.
3. Add Android package discovery, repository-key verification, user-mediated installation, API-version compatibility checks, and compatible runtime implementations.
4. Route Browse, Search, Details, Chapters, Reader, and Downloads through SourceRegistry.
5. Remove Suwayomi GraphQL only after all callers and migration tests have been removed.
6. Validate a real Keiyoushi extension APK end-to-end, including every source declared by a multi-source APK, before marking the runtime enabled.

## Security invariant

Do not install or execute an APK solely because it appears in index.pb. Verify package identity and signing key, expose trust/compatibility state, and require user consent. Never label catalogue-only metadata as an installed source.

## Android runtime implementation decision (27 December 2026)

The implementation reference selected for the Android APK host is the Apache-2.0
Kototoro Mihon integration, pinned for review to
`Kototoro-app/Kototoro@556a7c8a16137203500dbaa5ecd275213ae5e30e`. Relevant upstream implementation areas:

- `app/src/main/kotlin/org/skepsun/kototoro/mihon/MihonExtensionLoader.kt`:
  installed APK discovery, source-class and SourceFactory loading, API/library
  compatibility checks, and per-extension failure reporting.
- `app/src/main/kotlin/org/skepsun/kototoro/mihon/util/ChildFirstPathClassLoader.kt`:
  extension class loading with host API classes delegated to the host.
- `app/src/main/kotlin/org/skepsun/kototoro/mihon/compat/KotoInjektBridge.kt`:
  host dependency registration expected by Mihon extensions.
- `app/src/main/kotlin/org/skepsun/kototoro/mihon/compat/KotoNetworkHelper.kt`:
  extension HTTP client, cookies, and request context.
- `app/src/main/kotlin/org/skepsun/kototoro/mihon/model/MihonMangaSource.kt`:
  conversion of Mihon source operations and models to application-facing content.

This is an implementation reference, not a drop-in Android library. These files
depend on Kototoro's network, preferences, model, DI, and extension-runtime
infrastructure. Porting only the class loader would still fail at runtime because
extension constructors and HTTP sources resolve Mihon API and Injekt services
from the host class loader.

### Required Manga_kan port

1. Vendor/adapt the compatible Mihon source API and model implementations,
   preserving upstream license and copyright notices.
2. Implement a parent-first host API class space plus child-first extension APK
   class loading; support both manifest-declared source classes and factories.
3. Register the actual Injekt dependencies expected by the selected extension
   ABI, including Android context/resources, serialization, network helper,
   OkHttp and cookie handling. Pin versions as a single tested ABI set.
4. Add source-scoped request context and map popular/latest/search, manga
   details, chapters, page lists, page resolution, and image headers into the
   existing Flutter MethodChannel contract.
5. Keep trust checks before class loading, isolate failures per package/source,
   and invalidate loaded classes when the APK version or trusted signing
   certificate changes.
6. Add real API 1.4 and 1.6 fixture APKs, including a multi-source factory,
   then verify every declared source end-to-end on Android.

The current Flutter-generated Android project is created inside CI rather than
committed as a complete Gradle project. Therefore the Android runtime dependency
and Kotlin source integration must be added to the APK workflow's generated
Gradle project (or the Android platform project must be committed first). Do not
introduce an unpinned floating dependency or claim runtime support before the
fixture APKs pass.

**Status:** investigation and integration target selected; the execution runtime
is still unavailable. The current `ExtensionHost` intentionally returns no
source IDs and the MethodChannel source operations remain fail-closed.
