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
    _refreshSources();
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
            id: _stableLibraryId(value['sourceId']?.toString() ?? 'mangadex', sourceMangaId),
            title: value['title']?.toString() ?? 'Untitled',
            serverUrl: 'mangadex://',
            description: value['description']?.toString(),
            thumbnailUrl: value['coverUrl']?.toString(),
            status: value['status']?.toString(),
            author: value['author']?.toString(),
            genres: (value['tags'] as List<dynamic>? ?? const [])
                .map((tag) => tag.toString()).toList(),
            sourceId: value['sourceId']?.toString() ?? 'mangadex',
            sourceMangaId: sourceMangaId,
          ));
        }
        await prefs.remove('manga_kan_native_library_v1');
      } catch (_) {
        // Keep the legacy value intact if migration encounters malformed data.
      }
    }

    final nativeItems = store.load().where((item) =>
        item.sourceMangaId != null);
    if (!mounted) return;
    setState(() {
      _library
        ..clear()
        ..addEntries(nativeItems.map((item) {
          final manga = DirectManga(
            id: item.sourceMangaId!,
            title: item.title,
            sourceId: item.sourceId ?? 'mangadex',
            description: item.description,
            coverUrl: Uri.tryParse(item.thumbnailUrl ?? ''),
            status: item.status,
            author: item.author,
            tags: item.genres,
          );
          return MapEntry(_libraryKey(manga), manga);
        }));
    });
  }

  String _libraryKey(DirectManga manga) => '${manga.sourceId}:${manga.id}';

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
      id: _stableLibraryId(manga.sourceId, manga.id),
      title: manga.title,
      serverUrl: 'mangadex://',
      author: manga.author,
      thumbnailUrl: manga.coverUrl?.toString(),
      description: manga.description,
      status: manga.status,
      genres: manga.tags,
      sourceId: manga.sourceId,
      sourceMangaId: manga.id,
    );
    if (_library.containsKey(_libraryKey(manga))) {
      await store.remove(saved);
      if (!mounted) return;
      setState(() => _library.remove(_libraryKey(manga)));
    } else {
      await store.save(saved);
      if (!mounted) return;
      setState(() => _library[_libraryKey(manga)] = manga);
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


  Future<void> _refreshSources() async {
    try {
      await _sourceRegistry.refreshExtensions();
    } catch (_) {
      // Native Dart sources remain usable if Android extension discovery fails.
    }
    await _sourceRegistry.restoreDefaultSource();
    if (!mounted) return;
    setState(() {});
    await Future.wait([_loadPopular(), _loadLatest()]);
  }

  Future<void> _selectDefaultSource(String? sourceId) async {
    if (sourceId == null || sourceId == _sourceRegistry.defaultSourceId) return;
    final saved = await _sourceRegistry.setDefaultSource(sourceId);
    if (!saved || !mounted) return;
    setState(() {
      _popular = [];
      _latest = [];
      _results = [];
      _error = null;
      _latestError = null;
      _searchError = null;
      _loading = true;
      _latestLoading = true;
    });
    await Future.wait([_loadPopular(), _loadLatest()]);
    if (_search.text.trim().isNotEmpty) await _searchManga(_search.text);
  }

  DirectManga _toDirectManga(source_models.MangaCard item) => DirectManga(
    id: item.id,
    title: item.title,
    sourceId: item.sourceId,
    description: item.description,
    coverUrl: item.coverUrl,
    status: item.status,
    author: item.author,
    tags: item.tags,
  );

  Future<void> _loadPopular() async {
    setState(() { _loading = true; _error = null; });
    try {
      final result = await _sourceRegistry.popularDefault();
      if (!mounted) return;
      setState(() {
        _popular = result.items.map(_toDirectManga).toList(growable: false);
        _error = result.items.isEmpty ? 'No manga returned by the selected source.' : null;
        _loading = false;
      });
    } catch (e) {
      if (mounted) setState(() { _error = e.toString(); _loading = false; });
    }
  }

  Future<void> _loadLatest() async {
    try {
      final result = await _sourceRegistry.latestDefault();
      if (mounted) setState(() {
        _latest = result.items.map(_toDirectManga).toList(growable: false);
        _latestError = result.items.isEmpty ? 'No recent manga returned by the selected source.' : null;
        _latestLoading = false;
      });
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
      final result = await _sourceRegistry.searchDefault(query);
      if (mounted) setState(() {
        _results = result.items.map(_toDirectManga).toList(growable: false);
        _searchError = result.items.isEmpty ? 'No results from the selected source.' : null;
        _searching = false;
      });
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
          child: LayoutBuilder(builder: (context, constraints) {
            final compact = constraints.maxWidth < 680;
            final heading = Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: const [
                Text('Explore manga', style: TextStyle(fontSize: 23, fontWeight: FontWeight.w900)),
                SizedBox(height: 4),
                Text('Select a live source and start reading.', style: TextStyle(color: _muted, fontSize: 12)),
              ],
            );
            final actions = Row(mainAxisSize: MainAxisSize.min, children: [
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
            ]);
            final selectors = Wrap(
              spacing: 12,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (_sourceRegistry.enabled.isNotEmpty)
                  ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: compact ? constraints.maxWidth - 36 : 220),
                    child: DropdownButton<String>(
                      isExpanded: true,
                      value: _sourceRegistry.defaultSourceId,
                      underline: const SizedBox.shrink(),
                      dropdownColor: _panel,
                      hint: const Text('Choose source'),
                      items: _sourceRegistry.enabled.map((source) => DropdownMenuItem<String>(
                        value: source.id,
                        child: Text(source.name + ' · ' + source.language, overflow: TextOverflow.ellipsis),
                      )).toList(),
                      onChanged: _selectDefaultSource,
                    ),
                  ),
                ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: compact ? constraints.maxWidth - 36 : 220),
                  child: DropdownButton<String>(
                    isExpanded: true,
                    value: _languageCode,
                    underline: const SizedBox.shrink(),
                    dropdownColor: _panel,
                    items: const [
                      DropdownMenuItem(value: 'en', child: Text('MangaDex · English', overflow: TextOverflow.ellipsis)),
                      DropdownMenuItem(value: 'ja', child: Text('MangaDex · Japanese', overflow: TextOverflow.ellipsis)),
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
                      _refreshSources().then((_) {
                        if (mounted && _search.text.trim().isNotEmpty) _searchManga(_search.text);
                      });
                    },
                  ),
                ),
              ],
            );
            if (compact) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(children: [Expanded(child: heading), actions]),
                  const SizedBox(height: 8),
                  selectors,
                ],
              );
            }
            return Row(children: [
              Expanded(child: heading),
              actions,
              const SizedBox(width: 8),
              selectors,
            ]);
          }),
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
      source: _sourceRegistry[manga.sourceId]!,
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
      saved: _library.containsKey(_libraryKey(manga)),
      onSave: () => _toggleLibrary(manga),
    ),
  ));
}
