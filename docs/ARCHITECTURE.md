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

Suwayomi executes Mihon/Tachiyomi Android extensions in a JVM/Android-compatibility runtime and exposes its own GraphQL API. Those APK/JAR extensions are not Dart plugins and cannot be executed directly by Flutter on every target platform. Manga_kan therefore uses native Dart adapters for cross-platform sources. An Android-only Mihon-compatible extension host is the next integration target. Until that host is implemented and validated, Keiyoushi packages are metadata-only in Manga_kan. The primary UI no longer asks users to configure a Suwayomi server, but legacy reader/detail/download code still needs migration to the direct-source adapter contract. The runtime must not become a required server or break iOS/desktop builds.

Do not download or execute arbitrary extension code without explicit user consent, signature/integrity checks, sandboxing and license review. Source adapters must respect source terms, access controls and applicable law.

## Platform strategy

- Android, iOS, Windows, macOS and Linux share the same adapter contract.
- Platform-specific networking, cookies, secure storage, downloads and background work stay behind services.
- No user-configured localhost address or exposed port is part of the direct-source experience.

## Security and licensing

Use HTTPS for remote sources. Validate remote URLs and redirects, isolate source cookies, avoid storing credentials in plain preferences, preserve third-party notices and review each source's terms before release. Do not bundle copyrighted manga or bypass publisher/source access controls.
