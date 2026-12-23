# Manga_kan (漫画館)

**A home for every story.**

Manga_kan is a standalone manga-reading product. The first-party client is a Flutter application in this repository; compatible Suwayomi servers are external backend dependencies, not part of this codebase.

## Product direction

Build a polished, dependable reading experience for manga, manhwa, manhua and webtoons, with:

- Personal library with categories, favourites and reading status.
- Chapter discovery, progress tracking and automatic library updates.
- Online reading and offline chapter downloads.
- Configurable reader (reading direction, fit mode, gestures and page navigation).
- Search and browsing across compatible content sources.
- Backup and restore, with clear ownership of user data.
- Optional reading statistics and supported tracker integrations.
- Responsive, accessible interface with dark-first styling.

## Design system

- Product name: **Manga_kan**
- Japanese display name: **漫画館**
- Tagline: **A home for every story.**
- Palette direction: midnight black, deep violet and restrained lavender accents.
- Logo: pending owner-supplied asset; keep a neutral placeholder until supplied.
- Design goal: distinctive, calm, premium, readable and fast.

## Principles

- Keep this app independent of backend source code and release cycles.
- Preserve third-party notices and comply with applicable licenses.
- Keep server integration behind a typed API/data layer.
- Never bundle copyrighted manga or bypass publisher/source access controls. Users must comply with applicable laws and each source's terms.
- Protect library, account and reading-history data; make backup and deletion behaviour explicit.
- Do not claim roadmap features are implemented before they are built and tested.

## Delivery phases

1. **Foundation** — repository, product documentation, Flutter shell, CI and server connection setup.
2. **Discovery** — source listing, popular-title browsing, source search, manga details and chapter metadata are implemented in the initial form; filters and pagination remain next.
3. **Library** — persistent local save/remove and a library screen are implemented. Categories, reading status, history, server sync and progress synchronisation remain.
4. **Reader** — initial chapter-page fetching, vertical and paged reading layouts, zoom, page navigation, persisted reading direction, foldable two-page spreads and page-turn animation are implemented; gestures, keyboard navigation and accessibility refinements remain.
5. **Offline** — basic chapter downloads, persistent download records, local page storage and offline chapter reading are implemented. Cancellation, resumable retries, storage management and queue controls remain.
6. **Release quality** — backup/restore, security, performance, regression tests and platform packaging/signing.

## Current status

This is the product roadmap, not a claim that every listed feature is already available. The current app includes the responsive shell, server configuration, typed Suwayomi GraphQL integration, installed-source discovery, popular browsing, source search, manga details, chapter lists, an online reader with paged and vertical scroll-position restoration, a persistent local manga library, and basic offline chapter downloads with local-file reading. Offline downloads, reading-progress sync, authentication, cross-device sync and release signing are not implemented yet. Flutter analysis, tests and desktop packaging run through the cross-platform CI workflow; the latest reader changes remain pending CI verification.
