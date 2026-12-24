# Manga_kan architecture

## Product boundary

Manga_kan is a standalone Flutter application. It must discover and read manga directly from supported online sources. A separately installed Suwayomi server is **not** required, and users must never be asked to enter a server URL or port for normal browsing.

## Direct-source architecture

- **Flutter client**: presentation, navigation, reader, local library, downloads and platform integration.
- **Source adapter API**: a typed Dart contract for popular titles, search, details, chapter feeds and page resolution.
- **Source registry**: discovers and registers first-party adapters and future compatible native source packages.
- **Network layer**: per-source HTTP headers, timeouts, rate-limit handling, retry policy, cookie/session isolation and safe URL validation.
- **Local services**: cache, download queue, reading progress, storage management and optional tracking.

The first native adapter is MangaDex, using its public REST API. More adapters can be added independently behind `MangaSourceAdapter`.

## Extension compatibility

Suwayomi executes Mihon/Tachiyomi Android extensions in a JVM/Android-compatibility runtime and exposes its own GraphQL API. Those APK/JAR extensions are not Dart plugins and cannot be executed directly by Flutter on every target platform. Manga_kan therefore uses native Dart adapters for cross-platform sources. A future Android-only compatibility runtime may be evaluated separately, but it must not become a required server or break iOS/desktop builds.

Do not download or execute arbitrary extension code without explicit user consent, signature/integrity checks, sandboxing and license review. Source adapters must respect source terms, access controls and applicable law.

## Platform strategy

- Android, iOS, Windows, macOS and Linux share the same adapter contract.
- Platform-specific networking, cookies, secure storage, downloads and background work stay behind services.
- No user-configured localhost address or exposed port is part of the direct-source experience.

## Security and licensing

Use HTTPS for remote sources. Validate remote URLs and redirects, isolate source cookies, avoid storing credentials in plain preferences, preserve third-party notices and review each source's terms before release. Do not bundle copyrighted manga or bypass publisher/source access controls.
