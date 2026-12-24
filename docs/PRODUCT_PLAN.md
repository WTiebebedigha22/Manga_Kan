# Manga_kan (漫画館)

**A home for every story.**

Manga_kan is a standalone Flutter manga reader for manga, manhwa, manhua and webtoons. It connects directly to supported online sources through native source adapters. Users do not need to install or configure Suwayomi Server.

## Product direction

- Direct source discovery, popular/latest catalogues and search.
- Manga details, chapter lists and chapter page resolution.
- Personal library, categories, favourites and reading status.
- Online reading, offline downloads and persistent reading progress.
- Configurable reader with RTL, vertical/paged modes, foldable spreads and page-turn animation.
- Source-specific networking, cookies, rate-limit handling and error recovery.
- Backup/restore and optional supported tracker integrations.
- Responsive Android, iOS, Windows, macOS and Linux experience.

## Source strategy

The first native source adapter is MangaDex. Additional sources are implemented as Dart adapters behind the shared `MangaSourceAdapter` contract. Suwayomi/Mihon APK/JAR extensions are not directly executable as Flutter plugins: Suwayomi uses a JVM and Android compatibility runtime. Manga_kan will not require a separate Suwayomi server; cross-platform source support will be implemented natively. An Android-only extension compatibility layer is a separate future investigation, not a dependency.

## Principles

- No user-entered server URL or port for normal browsing.
- Keep source adapters isolated and independently testable.
- Respect source terms, copyright, rate limits and access controls.
- Never execute downloaded source code without explicit consent and robust sandboxing.
- Do not claim a source is implemented until it has tests and is connected to the UI.
- Preserve third-party notices and dependency licences.

## Delivery phases

1. **Foundation** — Flutter shell, CI, reader, themes, local library and downloads.
2. **Native source engine** — shared adapter contract, registry, network policy and MangaDex adapter.
3. **Discovery UI** — source catalogue, popular/latest, search, details and chapters driven by the registry.
4. **Reader integration** — direct chapter page resolution, headers and image loading.
5. **More sources** — add and test adapters one at a time; investigate Android extension compatibility separately.
6. **Release quality** — pagination, secure storage, resilient downloads, accessibility, performance, backup/restore and platform release builds.
