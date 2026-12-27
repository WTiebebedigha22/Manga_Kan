import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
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
  static const _selectedSourcesKey = 'manga_kan.selected_source_ids';
  String _languageCode = 'en';
  String _languageFilter = 'all';
  Set<String> _selectedSourceIds = <String>{};
  late MangaDexSource _source = MangaDexSource(languageCode: _languageCode);
  late SourceRegistry _sourceRegistry = SourceRegistry(adapters: [MangaDexSourceAdapter(source: _source)]);
  final TextEditingController _search = TextEditingController();
  List<DirectManga> _popular = [];
  List<DirectManga> _latest = [];
  List<DirectManga> _results = [];
  final Map<String, DirectManga> _library = {};
  bool _loading = true;
  bool _latestLoading = true;
  bool _latestRequested = false;
  bool _searching = false;
  String? _error;
  String? _latestError;
  String? _searchError;
  int _tab = 0;

  @override
  void initState() {
    super.initState();
    _restoreLibrary();
    _refreshSources();
  }

  @override
  void dispose() {
    _search.dispose();
    _source.close();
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

  void _showUpdates() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: _panel,
      builder: (context) => SafeArea(
        child: SizedBox(
          height: MediaQuery.of(context).size.height * .65,
          child: Column(children: [
            const Padding(
              padding: EdgeInsets.all(18),
              child: Row(children: [
                Expanded(child: Text('Manga chapter alerts', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900))),
                Icon(Icons.notifications_active_outlined, color: _accent),
              ]),
            ),
            Expanded(child: _library.isEmpty
              ? const Center(child: Text('Save manga to your library to follow new chapters.', style: TextStyle(color: _muted)))
              : ListView(
                  children: _library.values.map((manga) => ListTile(
                    leading: const Icon(Icons.menu_book_outlined, color: _accent),
                    title: Text(manga.title),
                    subtitle: Text('Following new chapters from ' + manga.sourceId),
                  )).toList(),
                )),
            const Padding(
              padding: EdgeInsets.fromLTRB(18, 8, 18, 18),
              child: Text('Android checks followed MangaDex titles for new chapters periodically. GitHub commits and app development updates are not used for manga alerts.',
                style: TextStyle(color: _muted, fontSize: 11)),
            ),
          ]),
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
    final prefs = await SharedPreferences.getInstance();
    final savedSources = prefs.getStringList(_selectedSourcesKey);
    final availableIds = _sourceRegistry.enabled.map((source) => source.id).toSet();
    _selectedSourceIds = savedSources == null
        ? availableIds
        : savedSources.toSet().intersection(availableIds);
    if (_selectedSourceIds.isEmpty && savedSources == null && _sourceRegistry.defaultSourceId != null) {
      _selectedSourceIds.add(_sourceRegistry.defaultSourceId!);
    }
    if (!mounted) return;
    setState(() {});
    await _loadPopular();
  }

  Set<String> get _effectiveSourceIds => _sourceRegistry.enabled
      .where((source) => _selectedSourceIds.contains(source.id) &&
          (_languageFilter == 'all' || source.language.toLowerCase() == _languageFilter))
      .map((source) => source.id).toSet();

  Future<void> _showSourceSelection() async {
    final selected = Set<String>.from(_selectedSourceIds);
    await showDialog<void>(context: context, builder: (dialogContext) => StatefulBuilder(
      builder: (context, setDialogState) => AlertDialog(
        backgroundColor: _panel,
        title: const Text('Choose manga sources'),
        content: SizedBox(width: 420, child: ListView(shrinkWrap: true, children: [
          if (_sourceRegistry.enabled.isEmpty)
            const Text('No executable sources are available yet. Install a supported source or source package first.'),
          ..._sourceRegistry.enabled.map((source) => CheckboxListTile(
            value: selected.contains(source.id), dense: true, activeColor: _accent,
            title: Text(source.name), subtitle: Text('${source.language} · ${source.id}', style: const TextStyle(color: _muted, fontSize: 10)),
            onChanged: (value) => setDialogState(() { if (value == true) { selected.add(source.id); } else { selected.remove(source.id); } }),
          )),
          if (_sourceRegistry.extensions.isNotEmpty) ...[
            const Divider(height: 22),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              child: Text('INSTALLED EXTENSIONS', style: TextStyle(color: _accent, fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: 1)),
            ),
            ..._sourceRegistry.extensions.map((extension) {
              final executable = extension.status == 'enabled' && extension.runtimeSupported;
              return ListTile(
                dense: true,
                leading: Icon(executable ? Icons.check_circle : Icons.warning_amber_rounded,
                    color: executable ? Colors.greenAccent : Colors.orangeAccent, size: 20),
                title: Text(extension.name, style: const TextStyle(fontSize: 12)),
                subtitle: Text(
                  executable
                      ? 'Installed · runtime ready · ${extension.sources.length} source(s)'
                      : 'Installed · ${extension.status} · ${extension.reason ?? 'Needs attention'}',
                  style: const TextStyle(color: _muted, fontSize: 10),
                ),
                trailing: Text(executable ? 'READY' : 'CHECK', style: TextStyle(
                  color: executable ? Colors.greenAccent : Colors.orangeAccent,
                  fontSize: 9, fontWeight: FontWeight.w800,
                )),
              );
            }),
          ],
          const Divider(height: 22),
          ListTile(
            dense: true,
            leading: const Icon(Icons.storefront_outlined, color: _accent),
            title: const Text('Not installed', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
            subtitle: const Text('Browse repository catalogues to find and install more extensions.', style: TextStyle(color: _muted, fontSize: 10)),
            trailing: const Icon(Icons.chevron_right, color: _muted),
            onTap: () {
              Navigator.pop(dialogContext);
              Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => const Scaffold(body: SafeArea(child: KeiyoushiCatalogPage())),
              )).then((_) { if (mounted) _refreshSources(); });
            },
          ),
        ])),
        actions: [
          TextButton(onPressed: () => setDialogState(() => selected.addAll(_sourceRegistry.enabled.map((s) => s.id))), child: const Text('Select all')),
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Cancel')),
          FilledButton(onPressed: () async {
            setState(() => _selectedSourceIds = selected);
            final prefs = await SharedPreferences.getInstance();
            await prefs.setStringList(_selectedSourcesKey, selected.toList());
            if (dialogContext.mounted) Navigator.pop(dialogContext);
            await _reloadSelectedSources();
          }, child: const Text('Apply')),
        ],
      ),
    ));
  }

  Future<void> _reloadSelectedSources() async {
    setState(() { _popular = []; _latest = []; _results = []; _error = null; _latestError = null; _searchError = null; _loading = true; _latestLoading = true; _latestRequested = false; });
    await _loadPopular();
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
      final ids = _effectiveSourceIds;
      if (ids.isEmpty) {
        if (mounted) setState(() { _error = 'No sources selected'; _loading = false; });
        return;
      }
      final result = await _sourceRegistry.popularAll(sourceIds: ids);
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
    _latestRequested = true;
    if (mounted) setState(() => _latestLoading = true);
    try {
      final ids = _effectiveSourceIds;
      if (ids.isEmpty) {
        if (mounted) setState(() { _latestError = 'No sources selected'; _latestLoading = false; });
        return;
      }
      final result = await _sourceRegistry.latestAll(sourceIds: ids);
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
      final ids = _effectiveSourceIds;
      if (ids.isEmpty) {
        if (mounted) setState(() { _searchError = 'No sources selected'; _searching = false; });
        return;
      }
      final result = await _sourceRegistry.searchAll(query, sourceIds: ids);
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
                onPressed: () async {
                await Navigator.of(context).push(MaterialPageRoute<void>(
                  builder: (_) => const Scaffold(body: SafeArea(child: KeiyoushiCatalogPage())),
                ));
                if (mounted) await _refreshSources();
              },
                icon: const Icon(Icons.extension_outlined, color: _accent),
              ),
              IconButton(
                tooltip: 'Releases and news',
                onPressed: _showUpdates,
                icon: const Icon(Icons.notifications_active_outlined, color: _accent),
              ),
            ]);
            final languages = _sourceRegistry.enabled.map((source) => source.language.trim().toLowerCase()).where((value) => value.isNotEmpty).toSet().toList()..sort();
            final selectors = Wrap(
              spacing: 10,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                OutlinedButton.icon(
                  onPressed: _showSourceSelection,
                  icon: const Icon(Icons.tune, size: 17),
                  label: Text('Sources · ${_effectiveSourceIds.length}'),
                ),
                ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: compact ? constraints.maxWidth - 36 : 180),
                  child: DropdownButton<String>(
                    isExpanded: true,
                    value: languages.contains(_languageFilter) || _languageFilter == 'all' ? _languageFilter : 'all',
                    underline: const SizedBox.shrink(),
                    dropdownColor: _panel,
                    hint: const Text('Language'),
                    items: [
                      const DropdownMenuItem(value: 'all', child: Text('All languages')),
                      ...languages.map((language) => DropdownMenuItem(value: language, child: Text(language.toUpperCase()))),
                    ],
                    onChanged: (value) async {
                      if (value == null || value == _languageFilter) return;
                      setState(() => _languageFilter = value);
                      await _reloadSelectedSources();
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
    onPressed: () {
      setState(() => _tab = index);
      if (index == 2 && !_latestRequested) {
        _latestRequested = true;
        _loadLatest();
      }
    },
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
    final candidates = _popular.where((m) => !_library.containsKey(_libraryKey(m)));
    if (savedTags.isEmpty) return candidates.toList();
    final matched = candidates.where((m) => m.tags.any((tag) => savedTags.contains(tag.toLowerCase()))).toList();
    return matched.isEmpty ? candidates.toList() : matched;
  }

  Widget _recent() {
    if (_latestLoading) return const Center(child: CircularProgressIndicator());
    if (_latestError != null) return _errorView(_latestError!, _loadLatest);
    return RefreshIndicator(onRefresh: _loadLatest, child: ListView(padding: const EdgeInsets.all(16), children: [
      const Text('Recently updated', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
      const Text('Latest updates from the selected source', style: TextStyle(color: _muted, fontSize: 11)),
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
        if (_library.containsKey(_libraryKey(manga))) const Positioned(right: 5, top: 5, child: Icon(Icons.bookmark, color: _accent)),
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
        sourceId: manga.sourceId,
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
