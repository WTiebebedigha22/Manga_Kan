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
2. **Discovery** — source listing, search, manga details, filtering and pagination.
3. **Library** — categories, favourites, reading status, history and progress synchronisation.
4. **Reader** — chapter loading, page rendering, reading modes, gestures, keyboard navigation and accessibility.
5. **Offline** — download queue, storage management, retries and offline chapter access.
6. **Release quality** — backup/restore, security, performance, regression tests and platform packaging/signing.

## Current status

This is the product roadmap, not a claim that every listed feature is already available. The current app is an early shell with server URL configuration and a basic reachability check.
