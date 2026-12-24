# Manga_kan (漫画館)

**A home for every story.**

Manga_kan is a Flutter manga reader for Android, iOS, Windows, macOS and Linux.

## Current implementation status

- Adaptive reader shell, themes, local library, reading progress and offline chapter storage are present.
- The Sources screen now fetches and displays the official Keiyoushi protobuf catalogue, including extension packages, content warnings, languages and source descriptors.
- The app no longer displays a Suwayomi server URL field or server-connection status in its primary navigation/settings.
- Keiyoushi APK installation and execution are **not** implemented yet. The existing manga details, chapter reader and some library/download flows still contain legacy Suwayomi GraphQL dependencies; the standalone migration is not complete.

## Extension repositories

Manga_kan supports user-managed Mihon/Tachiyomi-compatible catalogue URLs. The following community repositories are useful starting points; repository maintainers control their contents and availability.

| Repository | Catalogue URL | Notes |
|---|---|---|
| [Project Nox](https://github.com/ProjectNox-org/manga-extensoes) | `https://raw.githubusercontent.com/ProjectNox-org/manga-extensoes/repo/index.pb` | Protobuf v2 catalogue. Also publishes `index.min.json` and `index.json`. |
| [MHRepo / MHExtensions](https://github.com/marbou92/MHRepo) | `https://raw.githubusercontent.com/marbou92/MHRepo/main/repo.json` | Repository descriptor that points to its protobuf catalogue and publishes signing-key metadata. |
| [Yūzōnō Cursed Manga](https://github.com/yuzono/cursed-manga-extensions) | `https://raw.githubusercontent.com/yuzono/cursed-manga-repo/repo/index.pb` | Community-maintained catalogue for additional Mihon-compatible sources. |

The main [Keiyoushi repository](https://github.com/keiyoushi/extensions) is also available:

```text
https://github.com/keiyoushi/extensions/raw/repo/index.pb
```

### Adding a repository

1. Open **Sources** in Manga_kan.
2. Choose **Add repository**.
3. Paste one of the catalogue URLs above (or another trusted HTTPS repository URL).
4. Refresh the catalogue to load its published extension metadata.

Only add repositories you trust. Third-party repositories and their extensions are not reviewed or endorsed by Manga_kan. Catalogue availability can change, and an extension listed by a repository may still be unavailable or incompatible.

**Runtime status:** Manga_kan currently discovers and displays catalogue metadata; it does not yet install or execute third-party extension APKs. A compatible extension runtime, package/signature verification, trust controls and source lifecycle integration are still required before these entries can provide live manga search, chapters or page loading in Manga_kan. Do not treat adding a repository as installing a working source.

## Development

Requires Dart 3.4+ and Flutter 3.22+.

```bash
flutter pub get
flutter analyze --no-fatal-infos
flutter test
flutter run
```

Generate platform runner projects if they are absent:

```bash
flutter create --platforms=android,ios,windows,macos,linux --project-name=manga_kan --org=app.mangakan .
```

## Product direction

The intended product is standalone: no user-supplied Suwayomi URL, host or port should be required for ordinary browsing. Cross-platform native Dart adapters and any Android-specific extension host must sit behind a shared source interface. An Android-only runtime must not break iOS or desktop builds.

## Branding and licensing

Product name: **Manga_kan** · Japanese display name: **漫画館** · Tagline: **A home for every story.**

Review and include applicable third-party licenses and notices before distribution. Manga_kan does not host manga content or claim affiliation with content providers, Mihon or Keiyoushi.
