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

Implemented in the initial shell: dark-first design tokens, temporary app mark, responsive navigation, persistent server URL preference, and a basic GET `/api/v1/settings` reachability check.

Not implemented yet: full server API integration, extension management, catalogue search, manga details, chapter pagination, reading engine, offline download manager, authentication/session storage, sync, and production packaging/signing.

## Security and licensing

Use HTTPS for remote server connections. Do not store credentials in plain preferences. Preserve applicable third-party notices and review all dependency, extension and source terms before release. This repository is separate from the Suwayomi server and does not include its code.
