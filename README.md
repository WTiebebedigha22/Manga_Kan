# Manga_kan (漫画館)

**A home for every story.**

Manga_kan is an independent, first-party Flutter client for manga, manhwa, manhua and webtoon reading. It targets Android, iOS, Windows, macOS and Linux from one adaptive codebase.

## Current status

The repository contains a responsive dark-first application shell, reader, local library and offline downloads. A new direct-source engine foundation is being introduced: a typed Dart adapter contract, source registry and native MangaDex REST adapter. The Sources screen loads installed sources, browses popular titles, searches within a source, and opens manga details with chapter lists. The reader supports vertical and paged layouts, zoom, and remote page loading. Both vertical and paged reading restore and persist the current page position, including chapters with differently sized page images. Paged reading restores progress, and foldable inner displays with a detected hinge/fold default to a 3D book-style page-turn animation. The animation can be toggled in the reader and the preference is persisted. On a detected foldable inner display, paged reading also defaults to a two-page book spread; readers can switch back to single-page mode, and that choice is remembered. Paged reading also offers a persisted right-to-left direction for Japanese manga; two-page spreads place the first page on the right when this direction is selected. A local library and offline chapter downloads are also available. Appearance settings include Midnight Violet, Lunora Bloom-inspired, Anime Ember/Crunchyroll-inspired and AMOLED palettes, light/dark modes, selectable accent colours, and a reusable liquid-glass treatment across navigation, settings and the reader toolbar; choices persist on the device.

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

Manga_kan can download a chapter's page images from a connected Suwayomi server into the app's documents directory. Download records and page paths are persisted locally, completed chapters appear in **Downloads**, and tapping a completed item opens the local pages without making a server request. Interrupted downloads are recovered as failed records when the app restarts, failed downloads can be retried, and deletion requires confirmation. The download workflow is sequential and does not yet support in-flight cancellation, pause/resume, storage quotas or background downloading.
