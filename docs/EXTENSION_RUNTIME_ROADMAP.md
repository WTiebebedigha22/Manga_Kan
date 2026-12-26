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