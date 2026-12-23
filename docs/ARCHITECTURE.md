# Manga_kan architecture

## Product boundary

Manga_kan is an independent Flutter application. Its backend is external: it connects to a separately maintained, compatible Suwayomi server. No Suwayomi server source code is copied into this repository.

## Components

- **Flutter client**: presentation, navigation, preferences, reader experience, local caching and platform integrations.
- **Compatible server**: source execution, catalog operations, server-side downloads and APIs; deployed and versioned independently.
- **Integration layer** (to be implemented): typed API client, connection/authentication management, domain repositories, pagination, error mapping and sync orchestration.

## Platform strategy

- Compact layouts use bottom navigation and touch-first controls.
- Wide layouts use a persistent sidebar, keyboard-friendly controls and larger content grids.
- Reader gestures and keyboard shortcuts should be platform-aware.
- File access, notifications, background tasks and secure credential storage belong behind platform services.

## Current implementation boundary

Implemented: responsive dark-first Flutter shell; persistent server URL preference; Suwayomi reachability check and GraphQL integration for installed sources, popular titles, source search, manga details, chapter metadata and chapter pages; initial vertical and paged online reader with zoom; persistent local library; per-server, per-chapter reading progress restoration in paged and vertical modes, and basic offline chapter downloads stored in the application documents directory with local-file reading.

In progress / not yet implemented: robust paginated catalogue browsing, full authentication/session handling, download cancellation/resume, robust queue management and storage controls, advanced reader settings (including gesture controls and keyboard navigation), library history/categories, sync, and production packaging/signing.

## Security and licensing

Use HTTPS for remote server connections. Do not store credentials in plain preferences. Preserve applicable third-party notices and review all dependency, extension and source terms before release. This repository is separate from the Suwayomi server and does not include its code.
