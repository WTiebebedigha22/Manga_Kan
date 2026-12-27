# Manga_Kan portable source package format

Manga_Kan can install data-only JSON source packages on Android and iOS. A package describes HTTPS JSON endpoints and field mappings. It cannot contain Dart, JavaScript, native libraries, APKs, or executable scripts.

## Install

Host the JSON file at an HTTPS URL, then enter that URL under **Manga sources → Cross-platform source package**. The app validates and stores the manifest locally. Installed packages are loaded into the shared source registry on refresh and can be selected as the default source.

## Manifest

```json
{
  "format": "mangakan-source-v1",
  "id": "example-manga",
  "name": "Example Manga",
  "language": "en",
  "baseUrl": "https://api.example.com/",
  "endpoints": {
    "popular": { "path": "manga/popular?page={page}" },
    "latest": { "path": "manga/latest?page={page}" },
    "search": { "path": "manga/search?q={query}&page={page}" },
    "details": { "path": "manga/{id}" },
    "chapters": { "path": "manga/{id}/chapters?page={page}" },
    "pages": { "path": "chapters/{id}/pages" }
  },
  "fields": {
    "items": "data.items",
    "hasNextPage": "data.hasNextPage",
    "id": "id",
    "title": "title",
    "cover": "cover",
    "author": "author",
    "description": "description",
    "status": "status",
    "tags": "genres",
    "item": "data",
    "number": "number",
    "language": "language",
    "url": "url"
  }
}
```

Field paths are dot-separated JSON object paths; numeric array indexes such as `data.items[0].title` are supported. Configure `fields.items` as the array path returned by list endpoints. Details use `fields.item` to select the manga object. Chapter objects use `id`, `title`, `number`, and optional `language`; page entries can be URL strings or objects addressed by `fields.url`.

All requests use HTTPS, a JSON Accept header and a Manga_Kan user agent. Endpoint-specific `referer` may be supplied in an endpoint object. Pagination and search values are substituted into `{page}`, `{query}`, and `{id}` placeholders.

## Platform behavior

- Android and iOS: portable packages are installed and executed by the in-app declarative HTTP adapter.
- Android only: Mihon/Tachiyomi APK installation remains a separate, optional native path and still requires a compatible runtime.
- iOS: APKs and arbitrary native extension code are not installed or executed.

A catalogue entry from a Mihon repository is not automatically a portable source package. Its API needs a compatible declarative manifest or a first-party Dart adapter.
