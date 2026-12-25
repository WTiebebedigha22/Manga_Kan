import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import '../data/app_updates_service.dart';
import '../data/manga_source.dart';
import '../data/manga_library_store.dart';
import '../data/sources/mangadex_source.dart';
import '../sources/mangadex_source_adapter.dart';
import '../sources/source_registry.dart';
import '../sources/models/source_models.dart' as source_models;
import 'source_manga_details_page.dart';
import 'keiyoushi_catalog_page.dart';

const _bg = Color(0xFF100D17);
const _panel = Color(0xFF1C1726);
const _accent = Color(0xFFB99AFF);
const _muted = Color(0xFFAAA1B9);

/// Native, executable source browser. No Suwayomi server is required.
class NativeSourceHubPage extends StatefulWidget {
  const NativeSourceHubPage({super.key});
  @override
  State<NativeSourceHubPage> createState() => _NativeSourceHubPageState();
}

class _NativeSourceHubPageState extends State<NativeSourceHubPage> {
  String _languageCode = 'en';
  late MangaDexSource _source = MangaDexSource(languageCode: _languageCode);
  late SourceRegistry _sourceRegistry = SourceRegistry(adapters: [MangaDexSourceAdapter(source: _source)]);
  final TextEditingController _search = TextEditingController();
  final AppUpdatesService _updatesService = AppUpdatesService();
  List<AppUpdateItem> _updates = [];
  bool _updatesLoading = false;
  List<DirectManga> _popular = [];
  List<DirectManga> _latest = [];
  List<DirectManga> _results = [];
  final Map<String, DirectManga> _library = {};
  bool _loading = true;
  bool _latestLoading = true;
  bool _searching = false;
  String? _error;
  String? _latestError;
  String? _searchError;
  int _tab = 0;

  @override
  void initState() {
    super.initState();
    _restoreLibrary();
    _checkUpdates();
    _loadPopular();
    _loadLatest();
  }

  @override
  void dispose() {
    _search.dispose();
    _source.close();
    _updatesService.close();
    super.dispose();
  }


  Future<void> _restoreLibrary() async {
    final prefs = await SharedPreferences.getInstance();
    final store = MangaLibraryStore(prefs);

    // Migrate the earlier native-only key into the shared library. The old
    // key is removed only after every record has been safely persisted.
    final legacyRaw = prefs.getString('manga_kan_native_library_v1');
    if (legacyRaw != null && legacyRaw.isNotEmpty) {
      try {
        final rows = jsonDecode(legacyRaw) as List<dynamic>;
        for (final value in rows) {
          if (value is! Map<String, dynamic>) continue;
          final sourceMangaId = value['id']?.toString() ?? '';
          if (sourceMangaId.isEmpty) continue;
          await store.save(SavedManga(
            id: _stableLibraryId('mangadex', sourceMangaId),
            title: value['title']?.toString() ?? 'Untitled',
            serverUrl: 'mangadex://',
            description: value['description']?.toString(),
            thumbnailUrl: value['coverUrl']?.toString(),
            status: value['status']?.toString(),
            author: value['author']?.toString(),
            genres: (value['tags'] as List<dynamic>? ?? const [])
                .map((tag) => tag.toString()).toList(),
            sourceId: 'mangadex',
            sourceMangaId: sourceMangaId,
          ));
        }
        await prefs.remove('manga_kan_native_library_v1');
      } catch (_) {
        // Keep the legacy value intact if migration encounters malformed data.
      }
    }

    final nativeItems = store.load().where((item) =>
        item.sourceId == 'mangadex' && item.sourceMangaId != null);
    if (!mounted) return;
    setState(() {
      _library
        ..clear()
        ..addEntries(nativeItems.map((item) {
          final manga = DirectManga(
            id: item.sourceMangaId!,
            title: item.title,
            description: item.description,
            coverUrl: Uri.tryParse(item.thumbnailUrl ?? ''),
            status: item.status,
            author: item.author,
            tags: item.genres,
          );
          return MapEntry(manga.id, manga);
        }));
    });
  }

  int _stableLibraryId(String sourceId, String mangaId) {
    // FNV-1a 32-bit: deterministic across launches and Dart runtimes.
    var hash = 0x811c9dc5;
    for (final unit in '$sourceId:$mangaId'.codeUnits) {
      hash = ((hash ^ unit) * 0x01000193) & 0xffffffff;
    }
    return hash & 0x7fffffff;
  }

  Future<void> _toggleLibrary(DirectManga manga) async {
    final prefs = await SharedPreferences.getInstance();
    final store = MangaLibraryStore(prefs);
    final saved = SavedManga(
      id: _stableLibraryId('mangadex', manga.id),
      title: manga.title,
      serverUrl: 'mangadex://',
      author: manga.author,
      thumbnailUrl: manga.coverUrl?.toString(),
      description: manga.description,
      status: manga.status,
      genres: manga.tags,
      sourceId: 'mangadex',
      sourceMangaId: manga.id,
    );
    if (_library.containsKey(manga.id)) {
      await store.remove(saved);
      if (!mounted) return;
      setState(() => _library.remove(manga.id));
    } else {
      await store.save(saved);
      if (!mounted) return;
      setState(() => _library[manga.id] = manga);
    }
  }

  Future<void> _checkUpdates() async {
    if (mounted) setState(() => _updatesLoading = true);
    try {
      final items = await _updatesService.fetch();
      if (!mounted) return;
      final prefs = await SharedPreferences.getInstance();
      final releases = items.where((item) => item.kind == 'Release').toList();
      final news = items.where((item) => item.kind == 'News').toList();
      final latestRelease = releases.isEmpty ? null : releases.first;
      final latestNews = news.isEmpty ? null : news.first;
      final oldRelease = prefs.getString('manga_kan_seen_release');
      final oldNews = prefs.getString('manga_kan_seen_news');
      if (latestRelease?.id != null && oldRelease != null && latestRelease!.id != oldRelease) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('A new Manga_kan release is available.')));
      }
      if (latestNews?.id != null && oldNews != null && latestNews!.id != oldNews) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('New Manga_kan development news is available.')));
      }
      if (latestRelease?.id != null) await prefs.setString('manga_kan_seen_release', latestRelease!.id!);
      if (latestNews?.id != null) await prefs.setString('manga_kan_seen_news', latestNews!.id!);
      if (mounted) setState(() { _updates = items; _updatesLoading = false; });
    } catch (_) {
      if (mounted) setState(() => _updatesLoading = false);
    }
  }

  void _showUpdates() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: _panel,
      builder: (context) => SafeArea(
        child: SizedBox(
          height: MediaQuery.of(context).size.height * .72,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(18),
                child: Row(children: [
                  const Expanded(child: Text('Manga_kan updates', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900))),
                  IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close)),
                ]),
              ),
              Expanded(child: _updatesLoading
                ? const Center(child: CircularProgressIndicator())
                : _updates.isEmpty
                  ? const Center(child: Text('No release or news updates are available.', style: TextStyle(color: _muted)))
                  : ListView.separated(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      itemCount: _updates.length,
                      separatorBuilder: (_, __) => const Divider(color: Colors.white12),
                      itemBuilder: (_, index) {
                        final item = _updates[index];
                        return ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: Icon(item.kind == 'Release' ? Icons.system_update_alt : Icons.newspaper_outlined, color: _accent),
                          title: Text(item.title, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                          subtitle: Text(item.kind + (item.publishedAt == null ? '' : ' · ' + item.publishedAt!.toLocal().toString().split('.').first),
                            style: const TextStyle(color: _muted, fontSize: 10)),
                          trailing: const Icon(Icons.open_in_new, size: 16),
                          onTap: () => launchUrl(item.url, mode: LaunchMode.externalApplication),
                        );
                      },
                    )),
            ],
          ),
        ),
      ),
    );
  }


  DirectManga _toDirectManga(source_models.MangaCard item) => DirectManga(
    id: item.id,
    title: item.title,
    description: item.description,
    coverUrl: item.coverUrl,
    status: item.status,
    author: item.author,
    tags: item.tags,
  );

  Future<void> _loadPopular() async {
    setState(() { _loading = true; _error = null; });
    try {
      final page = await _sourceRegistry['mangadex']!.getPopular();
      if (!mounted) return;
      setState(() { _popular = page.items.map(_toDirectManga).toList(growable: false); _loading = false; });
    } catch (e) {
      if (mounted) setState(() { _error = e.toString(); _loading = false; });
    }
  }

  Future<void> _loadLatest() async {
    try {
      final page = await _sourceRegistry['mangadex']!.getLatest();
      if (mounted) setState(() { _latest = page.items.map(_toDirectManga).toList(growable: false); _latestLoading = false; });
    } catch (e) {
      if (mounted) setState(() { _latestError = e.toString(); _latestLoading = false; });
    }
  }

  Future<void> _searchManga(String query) async {
    if (query.trim().isEmpty) {
      setState(() { _results = []; _searching = false; _searchError = null; });
      return;
    }
    setState(() { _searching = true; _searchError = null; });
    try {
      final page = await _sourceRegistry['mangadex']!.search(query);
      if (mounted) setState(() { _results = page.items.map(_toDirectManga).toList(growable: false); _searching = false; });
    } catch (e) {
      if (mounted) setState(() { _searchError = e.toString(); _searching = false; });
    }
  }

  @override
  Widget build(BuildContext context) {
    final searching = _search.text.trim().isNotEmpty;
    return Container(
      color: _bg,
      child: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 18, 18, 10),
          child: Row(children: [
            const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Explore manga', style: TextStyle(fontSize: 23, fontWeight: FontWeight.w900)),
              SizedBox(height: 4),
              Text('Select a live source and start reading.', style: TextStyle(color: _muted, fontSize: 12)),
            ])),
            IconButton(
              tooltip: 'Extension repositories',
              onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => const Scaffold(body: SafeArea(child: KeiyoushiCatalogPage())),
              )),
              icon: const Icon(Icons.extension_outlined, color: _accent),
            ),
            IconButton(
              tooltip: 'Releases and news',
              onPressed: _showUpdates,
              icon: const Icon(Icons.notifications_active_outlined, color: _accent),
            ),
            DropdownButton<String>(
              value: _languageCode,
              underline: const SizedBox.shrink(),
              dropdownColor: _panel,
              items: const [
                DropdownMenuItem(value: 'en', child: Text('MangaDex · English')),
                DropdownMenuItem(value: 'ja', child: Text('MangaDex · Japanese')),
              ],
              onChanged: (value) {
                if (value == null || value == _languageCode) return;
                _source.close();
                setState(() {
                  _languageCode = value;
                  _source = MangaDexSource(languageCode: value);
                  _sourceRegistry = SourceRegistry(adapters: [MangaDexSourceAdapter(source: _source)]);
                  _popular = [];
                  _latest = [];
                });
                _loadPopular();
                _loadLatest();
                if (_search.text.trim().isNotEmpty) _searchManga(_search.text);
              },
            ),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: TextField(
            controller: _search,
            textInputAction: TextInputAction.search,
            onSubmitted: _searchManga,
            onChanged: (v) { if (v.isEmpty) _searchManga(''); setState(() {}); },
            decoration: InputDecoration(
              hintText: 'Search manga titles',
              prefixIcon: const Icon(Icons.search),
              suffixIcon: IconButton(onPressed: () { _search.clear(); _searchManga(''); setState(() {}); }, icon: const Icon(Icons.close)),
              filled: true, fillColor: _panel,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
            ),
          ),
        ),
        if (searching)
          Expanded(child: _searching ? const Center(child: CircularProgressIndicator()) :
            _searchError != null ? _errorView(_searchError!, () => _searchManga(_search.text)) : _grid(_results))
        else ...[
          const SizedBox(height: 8),
          Row(children: [
            _tabButton('For you', 0), _tabButton('Trending', 1), _tabButton('Recent', 2), _tabButton('Library', 3),
          ]),
          Expanded(child: IndexedStack(index: _tab, children: [
            _discover(), _trending(), _recent(), _saved(),
          ])),
        ],
      ]),
    );
  }

  Widget _tabButton(String title, int index) => Expanded(child: TextButton(
    onPressed: () => setState(() => _tab = index),
    child: Text(title, style: TextStyle(color: _tab == index ? _accent : _muted, fontWeight: FontWeight.bold)),
  ));

  Widget _discover() {
    if (_loading && _popular.isEmpty) return const Center(child: CircularProgressIndicator());
    if (_error != null && _popular.isEmpty) return _errorView(_error!, _loadPopular);
    return RefreshIndicator(
      onRefresh: _loadPopular,
      child: ListView(padding: const EdgeInsets.all(16), children: [
        if (_popular.isNotEmpty) _featured(_popular.first),
        const SizedBox(height: 22),
        const Text('Popular right now', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900)),
        const SizedBox(height: 10),
        SizedBox(height: 220, child: ListView.separated(
          scrollDirection: Axis.horizontal, itemCount: _popular.length,
          separatorBuilder: (_, __) => const SizedBox(width: 12),
          itemBuilder: (_, i) => SizedBox(width: 125, child: _poster(_popular[i])),
        )),
        const SizedBox(height: 22),
        Text(_library.isEmpty ? 'Recommended for you' : 'More stories to explore',
          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900)),
        const SizedBox(height: 8),
        Text(_library.isEmpty ? 'Save titles to personalise your reading list.' : 'Based on the stories you saved.',
          style: const TextStyle(color: _muted, fontSize: 11)),
        const SizedBox(height: 10),
        _grid(_recommendations()),
      ]),
    );
  }

  Widget _trending() {
    if (_loading && _popular.isEmpty) return const Center(child: CircularProgressIndicator());
    if (_error != null && _popular.isEmpty) return _errorView(_error!, _loadPopular);
    return RefreshIndicator(onRefresh: _loadPopular, child: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text('Trending manga', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
        const Text('Most followed titles from the selected source', style: TextStyle(color: _muted, fontSize: 11)),
        const SizedBox(height: 12),
        _grid(_popular),
      ],
    ));
  }

  List<DirectManga> _recommendations() {
    final savedTags = _library.values.expand((m) => m.tags).map((t) => t.toLowerCase()).toSet();
    final candidates = _popular.where((m) => !_library.containsKey(m.id));
    if (savedTags.isEmpty) return candidates.toList();
    final matched = candidates.where((m) => m.tags.any((tag) => savedTags.contains(tag.toLowerCase()))).toList();
    return matched.isEmpty ? candidates.toList() : matched;
  }

  Widget _recent() {
    if (_latestLoading) return const Center(child: CircularProgressIndicator());
    if (_latestError != null) return _errorView(_latestError!, _loadLatest);
    return RefreshIndicator(onRefresh: _loadLatest, child: ListView(padding: const EdgeInsets.all(16), children: [
      const Text('Recently updated', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
      const Text('Latest updates from MangaDex', style: TextStyle(color: _muted, fontSize: 11)),
      const SizedBox(height: 12), _grid(_latest),
    ]));
  }

  Widget _saved() => _library.isEmpty
    ? const Center(child: Text('Your library is empty. Bookmark a manga to save it here.', textAlign: TextAlign.center, style: TextStyle(color: _muted)))
    : _grid(_library.values.toList());

  Widget _featured(DirectManga manga) => InkWell(
    onTap: () => _details(manga),
    child: Container(height: 190, clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(18), color: _panel),
      child: Stack(fit: StackFit.expand, children: [
        if (manga.coverUrl != null) Opacity(opacity: .48, child: Image.network(manga.coverUrl.toString(), fit: BoxFit.cover)),
        const DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Colors.transparent, Colors.black87]))),
        Positioned(left: 16, bottom: 15, right: 16, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('FEATURED STORY', style: TextStyle(color: _accent, fontSize: 9, fontWeight: FontWeight.w900, letterSpacing: 1.3)),
          Text(manga.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
          const Text('Explore story  →', style: TextStyle(color: Colors.white70, fontSize: 11)),
        ])),
      ]),
    ),
  );

  Widget _grid(List<DirectManga> items) {
    if (items.isEmpty) return const Padding(padding: EdgeInsets.all(20), child: Text('No manga found.', style: TextStyle(color: _muted)));
    return GridView.builder(
      shrinkWrap: true, physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 3, crossAxisSpacing: 10, mainAxisSpacing: 13, childAspectRatio: .56),
      itemCount: items.length,
      itemBuilder: (_, i) => _poster(items[i]),
    );
  }

  Widget _poster(DirectManga manga) => InkWell(
    onTap: () => _details(manga),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Expanded(child: ClipRRect(borderRadius: BorderRadius.circular(10), child: Stack(fit: StackFit.expand, children: [
        Container(color: _panel, child: const Icon(Icons.auto_stories, color: _accent)),
        if (manga.coverUrl != null) Image.network(manga.coverUrl.toString(), fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => const SizedBox()),
        if (_library.containsKey(manga.id)) const Positioned(right: 5, top: 5, child: Icon(Icons.bookmark, color: _accent)),
      ]))),
      const SizedBox(height: 5),
      Text(manga.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700)),
    ]),
  );

  Widget _errorView(String message, VoidCallback retry) => Center(child: Padding(
    padding: const EdgeInsets.all(24),
    child: Column(mainAxisSize: MainAxisSize.min, children: [
      const Icon(Icons.cloud_off, color: _muted, size: 38),
      Text(message, textAlign: TextAlign.center, style: const TextStyle(color: _muted, fontSize: 11)),
      FilledButton.tonal(onPressed: retry, child: const Text('Try again')),
    ]),
  ));

  void _details(DirectManga manga) => Navigator.of(context).push(MaterialPageRoute<void>(
    builder: (_) => SourceMangaDetailsPage(
      source: _sourceRegistry['mangadex']!,
      manga: source_models.MangaCard(
        sourceId: 'mangadex',
        id: manga.id,
        title: manga.title,
        coverUrl: manga.coverUrl,
        author: manga.author,
        description: manga.description,
        status: manga.status,
        tags: manga.tags,
        language: _languageCode,
      ),
      saved: _library.containsKey(manga.id),
      onSave: () => _toggleLibrary(manga),
    ),
  ));
}

class _NativeMangaDetails extends StatefulWidget {
  const _NativeMangaDetails({required this.source, required this.manga, required this.saved, required this.onSave});
  final MangaDexSource source;
  final DirectManga manga;
  final bool saved;
  final VoidCallback onSave;
  @override
  State<_NativeMangaDetails> createState() => _NativeMangaDetailsState();
}

class _NativeMangaDetailsState extends State<_NativeMangaDetails> {
  late final Future<DirectMangaDetails> _future = widget.source.details(widget.manga.id);
  late bool _saved = widget.saved;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Manga details'), actions: [
      IconButton(onPressed: () { widget.onSave(); setState(() => _saved = !_saved); },
        icon: Icon(_saved ? Icons.bookmark : Icons.bookmark_add_outlined)),
    ]),
    body: FutureBuilder<DirectMangaDetails>(future: _future, builder: (context, snapshot) {
      final manga = snapshot.data?.manga ?? widget.manga;
      return ListView(padding: const EdgeInsets.all(18), children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (manga.coverUrl != null) Image.network(manga.coverUrl.toString(), width: 112, height: 158, fit: BoxFit.cover),
          const SizedBox(width: 14),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(manga.title, style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w900)),
            Text(manga.status ?? '', style: const TextStyle(color: _muted, fontSize: 11)),
            Wrap(spacing: 4, children: manga.tags.take(7).map((t) => Chip(label: Text(t, style: const TextStyle(fontSize: 9)))).toList()),
          ])),
        ]),
        const SizedBox(height: 14),
        if (manga.description != null) Text(manga.description!, style: const TextStyle(color: _muted, fontSize: 12, height: 1.45)),
        const SizedBox(height: 20),
        const Text('Chapters', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
        if (snapshot.connectionState == ConnectionState.waiting) const Center(child: CircularProgressIndicator()),
        if (snapshot.hasError) Text(snapshot.error.toString(), style: const TextStyle(color: Colors.orangeAccent)),
        if (snapshot.hasData) ...snapshot.data!.chapters.map((chapter) => ListTile(
          contentPadding: EdgeInsets.zero, leading: const Icon(Icons.menu_book, color: _accent),
          title: Text(chapter.name, style: const TextStyle(fontSize: 12)),
          subtitle: Text('Chapter ' + (chapter.number ?? '—') + ' · ' + chapter.language.toUpperCase(), style: const TextStyle(color: _muted, fontSize: 10)),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) =>
            _NativeReader(source: widget.source, manga: manga.title, chapter: chapter))),
        )),
      ]);
    }),
  );
}

class _NativeReader extends StatefulWidget {
  const _NativeReader({required this.source, required this.manga, required this.chapter});
  final MangaDexSource source;
  final String manga;
  final DirectChapter chapter;
  @override
  State<_NativeReader> createState() => _NativeReaderState();
}

class _NativeReaderState extends State<_NativeReader> {
  late final Future<List<Uri>> _future = widget.source.pages(widget.chapter.id);
  final PageController _controller = PageController();
  int _index = 0;
  @override
  void dispose() { _controller.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.black,
    appBar: AppBar(backgroundColor: Colors.black, title: Text(widget.manga, style: const TextStyle(fontSize: 13))),
    body: FutureBuilder<List<Uri>>(future: _future, builder: (context, snapshot) {
      if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());
      if (snapshot.hasError) return Center(child: Text(snapshot.error.toString(), style: const TextStyle(color: Colors.white)));
      final pages = snapshot.data ?? const <Uri>[];
      if (pages.isEmpty) return const Center(child: Text('No pages available.', style: TextStyle(color: Colors.white)));
      return Stack(children: [
        PageView.builder(controller: _controller, itemCount: pages.length,
          onPageChanged: (i) => setState(() => _index = i),
          itemBuilder: (_, i) => InteractiveViewer(child: Center(child: Image.network(pages[i].toString(), fit: BoxFit.contain,
            errorBuilder: (_, __, ___) => const Text('Page failed to load', style: TextStyle(color: Colors.white)))))),
        Positioned(right: 12, bottom: 14, child: Container(padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(color: Colors.black87, borderRadius: BorderRadius.circular(18)),
          child: Text((_index + 1).toString() + ' / ' + pages.length.toString(), style: const TextStyle(color: Colors.white)))),
      ]);
    }),
  );
}
