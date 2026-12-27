# Mihon runtime source notice

The compatibility source files under
`android/app/src/main/kotlin/eu/kanade/tachiyomi/` are adapted from the
Mihon source API and the Apache-2.0-licensed Kototoro Mihon compatibility
implementation.

Upstream projects:
- Mihon: https://github.com/mihonapp/mihon
- Kototoro: https://github.com/Kototoro-app/Kototoro

Both upstream repositories publish the relevant source under the Apache
License, Version 2.0. The complete license text is available at
https://www.apache.org/licenses/LICENSE-2.0. Local adaptations remove
Kototoro-specific application dependencies and route source operations
through Manga_Kan's Android host bridge.

The separately loaded extension APKs remain third-party works and retain
their own licenses and signing identities.
