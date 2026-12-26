# Manga_kan architecture

## Product boundary

Manga_kan is a standalone Flutter application. It must discover and read manga directly from supported online sources. A separately installed Suwayomi server is **not** required, and users must never be asked to enter a server URL or port for normal browsing.

## Direct-source architecture

- **Flutter client**: presentation, navigation, reader, local library, downloads and platform integration.
- **Source adapter API**: a typed Dart contract for popular titles, search, details, chapter feeds and page resolution.
- **Source registry**: discovers and registers first-party adapters and future compatible native source packages.
- **Network layer**: per-source HTTP headers, timeouts, rate-limit handling, retry policy, cookie/session isolation and safe URL validation.
- **Local services**: cache, download queue, reading progress, storage management and optional tracking.

The first native adapter is MangaDex, using its public REST API. More adapters can be added independently behind `MangaSourceAdapter`. The Sources screen now reads the Keiyoushi `index.pb` catalogue and presents extension/source metadata. This is catalogue discovery only; it does not install or execute extension packages.

## Extension compatibility

Suwayomi executes Mihon/Tachiyomi Android extensions in a JVM/Android-compatibility runtime and exposes its own GraphQL API. Those APK/JAR extensions are not Dart plugins and cannot be executed directly by Flutter on every target platform. Manga_kan therefore uses native Dart adapters for cross-platform sources. An Android-only Mihon-compatible extension host is the next integration target. Until that host is implemented and validated, Keiyoushi packages are metadata-only in Manga_kan. The old Suwayomi GraphQL client and reader have been removed from the active app. Legacy server-based library, progress and download records remain readable as metadata; they are not sent to GraphQL. Previously downloaded local pages remain available through the offline reader. The runtime must not become a required server or break iOS/desktop builds.

Do not download or execute arbitrary extension code without explicit user consent, signature/integrity checks, sandboxing and license review. Source adapters must respect source terms, access controls and applicable law.

## Platform strategy

- Android, iOS, Windows, macOS and Linux share the same adapter contract.
- Platform-specific networking, cookies, secure storage, downloads and background work stay behind services.
- No user-configured localhost address or exposed port is part of the direct-source experience.

## Security and licensing

Use HTTPS for remote sources. Validate remote URLs and redirects, isolate source cookies, avoid storing credentials in plain preferences, preserve third-party notices and review each source's terms before release. Do not bundle copyrighted manga or bypass publisher/source access controls.


## Unified source contract rollout

The shared contract now lives under lib/sources. Browse and search can consume SourceAdapter, and the MangaDex adapter bridges the existing REST implementation. SourceRegistry aggregates Popular, Latest and Search results concurrently while isolating individual source errors. Source models retain page request headers.

The shared source reader and details page use the same contract. Source downloads pass each PageImage header map to the HTTP client and persist sourceId, mangaId and sourceChapterId so identical numeric or string IDs from different sources cannot collide. Existing server-based records remain readable.

Android now has the MethodChannel boundary, installed-package metadata inspection, signing fingerprint verification and user-mediated APK installation groundwork. This is not yet a full Mihon execution runtime: the Android bridge deliberately reports extension packages as incompatible until Manga_kan bundles the matching Mihon host implementations and dependency baseline. It does not claim that PathClassLoader alone is sufficient or execute untrusted extension code. See docs/EXTENSION_RUNTIME_ROADMAP.md.


## Current migration state

Browse, Latest and global Search aggregate every enabled SourceAdapter. MangaDex Details and the unified reader use the same adapter contract. Library and reading progress use source-aware identities, and downloads preserve per-page request headers. Legacy Suwayomi GraphQL calls and the old API implementation have been removed; historical server-backed records are retained but cannot fetch new remote pages without their original server. Existing downloaded files remain readable offline.

The Android package bridge currently handles installed-package metadata, API version checks, signing fingerprints, and verified user-mediated installation. It deliberately does not execute APKs until the matching Mihon host runtime implementation is included and validated.
