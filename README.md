# Manga_kan (漫画館)

**A home for every story.**

Manga_kan is a Flutter manga reader for Android, iOS, Windows, macOS and Linux.

## Current implementation status

- Adaptive reader shell, themes, local library, reading progress and offline chapter storage are present.
- A Keiyoushi protobuf catalogue client is being added. It reads the official `index.pb`, store metadata, extension package metadata and source descriptors.
- The Keiyoushi catalogue client does **not** yet install or execute extension APKs.
- The existing app screens and reader still contain the older Suwayomi GraphQL integration. The standalone migration is not complete, and the current app should not be described as Suwayomi-free yet.

## Keiyoushi

Manga_kan uses the official Keiyoushi index as its intended extension catalogue:

```
https://github.com/keiyoushi/extensions/raw/repo/index.pb
```

The index is a Protocol Buffers store document. It can contain extension metadata directly or point to a separate protobuf extension list. The client decodes the current Mihon store schema and exposes package and source metadata to the app layer.

**Important:** an extension entry is not itself a runnable source. Keiyoushi packages are Android extension APKs built for the Mihon extension API. Listing or downloading an APK does not make its source executable. A compatible Android extension host/runtime, package signature verification, trust UI and source lifecycle integration are still required before Keiyoushi extensions can power search, manga details, chapters and page loading inside Manga_kan. The current catalogue client deliberately does not install or execute third-party code.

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
