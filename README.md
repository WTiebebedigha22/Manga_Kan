# Manga_kan (漫画館)

**A home for every story.**

Manga_kan is an independent, first-party Flutter client for manga, manhwa, manhua and webtoon reading. It targets Android, iOS, Windows, macOS and Linux from one adaptive codebase.

## Current status

The repository contains a responsive dark-first application shell, persistent Suwayomi server URL configuration, a server reachability check, and an initial typed GraphQL integration. The Sources screen loads installed sources, browses popular titles, searches within a source, and opens manga details with chapter lists. Manga detail and chapter metadata are fetched through Suwayomi GraphQL. The chapter list opens an initial reader with vertical and paged layouts, zoom, and remote page loading. A persistent local library now supports saving and removing titles across app restarts. Offline downloads, reading-progress sync, authentication and cross-device sync remain in development.

## Getting started

Install Flutter (Dart SDK 3.4+; Flutter 3.22+), then:

```bash
flutter pub get
flutter analyze --no-fatal-infos
flutter test
flutter run
```

Generate platform runner projects for a fresh checkout if they are not present:

```bash
flutter create --platforms=android,ios,windows,macos,linux --project-name=manga_kan --org=app.mangakan .
```

## Backend

Manga_kan is a separate repository and app. It can connect to a compatible Suwayomi server; the server code is not vendored into this repository. Configure a reachable server URL in Settings. For remote use, prefer HTTPS and do not expose an unauthenticated server directly to the public internet.

## Branding

Product name: **Manga_kan** · Japanese display name: **漫画館** · Tagline: **A home for every story.** The final product logo is intentionally pending the owner-supplied artwork; the current Material icon is temporary.

## License and attribution

This client is maintained separately from the Suwayomi server. Review and include the applicable license and third-party notices before public distribution. Compatibility with a backend does not transfer ownership of its code, sources, or content.


## Offline chapter downloads

Manga_kan can download a chapter's page images from a connected Suwayomi server into the app's documents directory. Download records and page paths are persisted locally, completed chapters appear in **Downloads**, and tapping a completed item opens the local pages without making a server request. Individual downloads can be removed to reclaim storage.

The initial offline workflow is sequential and does not yet support cancellation, pause/resume, automatic retry, storage quotas or background downloading. A failed download is retained as a failed record with any successfully saved pages; remove it and start again from the chapter list.
