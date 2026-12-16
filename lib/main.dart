import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:http/http.dart' as http;
import 'data/suwayomi_api.dart';
import 'data/manga_library_store.dart';
import 'data/reading_progress_store.dart';
import 'data/chapter_download_store.dart';
import 'theme/app_theme.dart';
import 'features/reader_page.dart';
import 'widgets/liquid_glass.dart';

const _ink = Color(0xFF100D18);
const _surface = Color(0xFF191522);
const _surfaceAlt = Color(0xFF211B2D);
const _violet = Color(0xFF9B75E8);
const _lavender = Color(0xFFD7C4FF);
const _muted = Color(0xFFAAA1B9);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final preferences = await SharedPreferences.getInstance();
  runApp(MangaKanApp(
    preferences: preferences,
    themeController: MangaKanThemeController(preferences),
  ));
}

class MangaKanApp extends StatelessWidget {
  const MangaKanApp({
    super.key,
    required this.preferences,
    required this.themeController,
  });
  final SharedPreferences preferences;
  final MangaKanThemeController themeController;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: themeController,
      builder: (context, _) => MaterialApp(
        title: 'Manga_kan',
        debugShowCheckedModeBanner: false,
        theme: themeController.theme,
        home: MangaKanShell(
          preferences: preferences,
          themeController: themeController,
        ),
      ),
    );
  }
}

enum _Destination { discover, library, sources, downloads, settings }

class MangaKanShell extends StatefulWidget {
  const MangaKanShell({super.key, required this.preferences, required this.themeController});
  final SharedPreferences preferences;
  final MangaKanThemeController themeController;

  @override
  State<MangaKanShell> createState() => _MangaKanShellState();
}

class _MangaKanShellState extends State<MangaKanShell> {
  _Destination _destination = _Destination.discover;
  late final TextEditingController _serverController;
  bool _connected = false;
  bool _checking = false;
  String? _connectionMessage;
  late final SuwayomiApi _api;
  late final MangaLibraryStore _libraryStore;
  late final ReadingProgressStore _progressStore;
  late final ChapterDownloadStore _downloadStore;
  List<DownloadedChapter> _downloads = [];
  final Map<String, String> _downloadActivity = {};
  List<SavedManga> _library = [];
  List<MangaSource> _sources = [];
  bool _loadingSources = false;
  String? _sourceError;
  final Map<int, List<SourceManga>> _sourceTitles = {};

  @override
  void initState() {
    super.initState();
    _api = SuwayomiApi();
    _libraryStore = MangaLibraryStore(widget.preferences);
    _progressStore = ReadingProgressStore(widget.preferences);
    _downloadStore = ChapterDownloadStore(widget.preferences);
    _downloads = _downloadStore.loadAll();
    _downloadStore.recoverInterruptedDownloads().then((items) {
      if (mounted) setState(() => _downloads = items);
    });
    _library = _libraryStore.load();
    _serverController = TextEditingController(
      text: widget.preferences.getString('server_url') ?? '',
    );
  }

  @override
  void dispose() {
    _serverController.dispose();
    _api.close();
    _downloadStore.close();
    super.dispose();
  }

  Future<void> _connect() async {
    final raw = _serverController.text.trim();
    if (raw.isEmpty) {
      setState(() => _connectionMessage = 'Enter your Suwayomi server address.');
      return;
    }
    final normalized = raw.replaceAll(RegExp(r'/+$'), '');
    final uri = Uri.tryParse(normalized);
    if (uri == null || !uri.hasAuthority ||
        (uri.scheme != 'http' && uri.scheme != 'https')) {
      setState(() => _connectionMessage = 'Use a valid http:// or https:// address.');
      return;
    }
    setState(() {
      _checking = true;
      _connectionMessage = null;
    });
    try {
      final response = await http
          .get(Uri.parse('$normalized/api/v1/settings'))
          .timeout(const Duration(seconds: 12));
      if (response.statusCode >= 200 && response.statusCode < 300) {
        await widget.preferences.setString('server_url', normalized);
        if (!mounted) return;
        setState(() {
          _connected = true;
          _connectionMessage = 'Server reachable. Manga_kan is connected.';
        });
        await _loadSources();
        if (!mounted) return;
        setState(() {
          _connectionMessage = 'Server reachable. Manga_kan is connected.';
        });
      } else {
        setState(() {
          _connected = false;
          _connectionMessage = 'Server responded with HTTP ${response.statusCode}. Check the address and server access settings.';
        });
      }
    } catch (_) {
      setState(() {
        _connected = false;
        _connectionMessage = 'Could not reach the server. Check the URL, network and server status.';
      });
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  String get _title => switch (_destination) {
    _Destination.discover => 'Discover',
    _Destination.library => 'My library',
    _Destination.sources => 'Sources',
    _Destination.downloads => 'Downloads',
    _Destination.settings => 'Settings',
  };

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, constraints) {
      final desktop = constraints.maxWidth >= 850;
      final content = _buildContent();
      return Scaffold(
        body: SafeArea(
          child: Row(
            children: [
              if (desktop) _desktopNavigation(),
              Expanded(
                child: Column(
                  children: [
                    _topBar(desktop),
                    Expanded(
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 180),
                        child: content,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        bottomNavigationBar: desktop ? null : _mobileNavigation(),
      );
    });
  }

  Widget _desktopNavigation() {
    return LiquidGlass(
      radius: 0,
      blur: 22,
      opacity: .72,
      borderOpacity: .08,
      child: SizedBox(
        width: 248,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 24, 12, 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _brand(),
              const SizedBox(height: 38),
              const Padding(
                padding: EdgeInsets.only(left: 12, bottom: 12),
                child: Text('YOUR SPACE', style: TextStyle(color: _muted, fontSize: 10, letterSpacing: 1.8, fontWeight: FontWeight.w700)),
              ),
              ..._navItems(compact: false),
              const Spacer(),
              _serverStatus(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _brand() => Row(
    children: [
      Container(
        width: 42, height: 42,
        decoration: BoxDecoration(
          gradient: const LinearGradient(colors: [_violet, Color(0xFF6240A5)], begin: Alignment.topLeft, end: Alignment.bottomRight),
          borderRadius: BorderRadius.circular(13),
        ),
        child: const Icon(Icons.auto_stories_rounded, color: Colors.white, size: 23),
      ),
      const SizedBox(width: 11),
      const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Manga_kan', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, letterSpacing: -.5)),
          Text('漫画館  ·  YOUR STORY SPACE', style: TextStyle(fontSize: 8, color: _muted, letterSpacing: .8)),
        ],
      ),
    ],
  );

  List<Widget> _navItems({required bool compact}) {
    const items = [
      (_Destination.discover, Icons.explore_outlined, 'Discover'),
      (_Destination.library, Icons.collections_bookmark_outlined, 'Library'),
      (_Destination.sources, Icons.travel_explore_rounded, 'Sources'),
      (_Destination.downloads, Icons.download_for_offline_outlined, 'Downloads'),
      (_Destination.settings, Icons.settings_outlined, 'Settings'),
    ];
    return items.map((item) {
      final selected = _destination == item.$1;
      return Padding(
        padding: const EdgeInsets.only(bottom: 5),
        child: InkWell(
          borderRadius: BorderRadius.circular(13),
          onTap: () => setState(() => _destination = item.$1),
          child: Container(
            padding: EdgeInsets.symmetric(horizontal: compact ? 8 : 12, vertical: 12),
            decoration: BoxDecoration(
              color: selected ? _violet.withOpacity(.16) : Colors.transparent,
              borderRadius: BorderRadius.circular(13),
            ),
            child: Row(
              children: [
                Icon(item.$2, size: 20, color: selected ? _lavender : _muted),
                if (!compact) ...[
                  const SizedBox(width: 12),
                  Text(item.$3, style: TextStyle(color: selected ? Colors.white : _muted, fontWeight: selected ? FontWeight.w700 : FontWeight.w500)),
                ],
              ],
            ),
          ),
        ),
      );
    }).toList();
  }

  Widget _mobileNavigation() {
    const items = [
      (_Destination.discover, Icons.explore_outlined, 'Discover'),
      (_Destination.library, Icons.collections_bookmark_outlined, 'Library'),
      (_Destination.sources, Icons.travel_explore_rounded, 'Sources'),
      (_Destination.downloads, Icons.download_for_offline_outlined, 'Downloads'),
      (_Destination.settings, Icons.settings_outlined, 'Settings'),
    ];
    return LiquidGlass(
      radius: 0,
      blur: 24,
      opacity: .82,
      borderOpacity: .10,
      child: NavigationBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        selectedIndex: _destination.index,
        onDestinationSelected: (index) => setState(() => _destination = _Destination.values[index]),
        destinations: items.map((item) => NavigationDestination(icon: Icon(item.$2), label: item.$3)).toList(),
      ),
    );
  }

  Widget _topBar(bool desktop) {
    return Padding(
      padding: EdgeInsets.fromLTRB(desktop ? 30 : 20, 12, desktop ? 34 : 20, 12),
      child: LiquidGlass(
        radius: 18,
        blur: 16,
        opacity: .62,
        padding: EdgeInsets.symmetric(horizontal: desktop ? 18 : 13, vertical: 9),
        child: Row(
          children: [
            if (!desktop) ...[_brand(), const Spacer()],
            if (desktop) Text(_title, style: const TextStyle(fontSize: 23, fontWeight: FontWeight.w800)),
            if (!desktop) IconButton(onPressed: () => setState(() => _destination = _Destination.settings), icon: const Icon(Icons.tune_rounded)),
            if (desktop) const Spacer(),
            if (desktop) _serverStatus(),
          ],
        ),
      ),
    );
  }

  Widget _serverStatus() => Container(
    padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
    decoration: BoxDecoration(color: _surfaceAlt, borderRadius: BorderRadius.circular(30)),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(width: 7, height: 7, decoration: BoxDecoration(color: _connected ? const Color(0xFF63D6A1) : Colors.orangeAccent, shape: BoxShape.circle)),
        const SizedBox(width: 8),
        Text(_connected ? 'Server connected' : 'Server not connected', style: const TextStyle(fontSize: 11, color: _muted)),
      ],
    ),
  );

  Widget _buildContent() => switch (_destination) {
    _Destination.discover => _discover(),
    _Destination.library => _libraryView(),
    _Destination.sources => _sourcesView(),
    _Destination.downloads => _downloadsView(),
    _Destination.settings => _settings(),
  };

  Widget _discover() {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 36),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1100),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(28),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(24),
                  gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF302047), Color(0xFF1B1727), Color(0xFF171321)]),
                  border: Border.all(color: _lavender.withOpacity(.12)),
                ),
                child: Stack(
                  children: [
                    Positioned(right: 8, top: 0, child: Icon(Icons.auto_stories_rounded, size: 115, color: _lavender.withOpacity(.08))),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('漫画館  /  THE HOUSE OF STORIES', style: TextStyle(color: _lavender, fontSize: 10, letterSpacing: 2, fontWeight: FontWeight.w700)),
                        const SizedBox(height: 18),
                        const Text('Every story\nhas a home.', style: TextStyle(fontSize: 34, height: 1.08, fontWeight: FontWeight.w900, letterSpacing: -1.1)),
                        const SizedBox(height: 12),
                        const Text('Discover manga, manhwa, manhua and more.', style: TextStyle(color: _muted, fontSize: 13)),
                        const SizedBox(height: 22),
                        FilledButton.icon(
                          onPressed: () => setState(() => _destination = _Destination.sources),
                          icon: const Icon(Icons.explore_outlined, size: 18),
                          label: const Text('Explore sources'),
                          style: FilledButton.styleFrom(backgroundColor: _violet, foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14)),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 30),
              TextField(
                decoration: const InputDecoration(prefixIcon: Icon(Icons.search_rounded), hintText: 'Search titles, authors and genres'),
                onSubmitted: (_) => setState(() => _destination = _Destination.sources),
              ),
              const SizedBox(height: 28),
              const Text('Make it yours', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
              const SizedBox(height: 5),
              const Text('Your reading space, across every screen.', style: TextStyle(color: _muted, fontSize: 12)),
              const SizedBox(height: 16),
              LayoutBuilder(builder: (context, box) {
                final columns = box.maxWidth > 760 ? 3 : (box.maxWidth > 470 ? 2 : 1);
                final cards = [
                  _Feature(Icons.library_add_outlined, 'Build your library', 'Collect favourites and keep your reading organised.'),
                  _Feature(Icons.auto_awesome_outlined, 'Pick up anywhere', 'Keep your reading progress in one place.'),
                  _Feature(Icons.offline_pin_outlined, 'Read offline', 'Keep chapters ready for when you are away.'),
                ];
                return GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: columns, crossAxisSpacing: 12, mainAxisSpacing: 12, mainAxisExtent: 132),
                  itemCount: cards.length,
                  itemBuilder: (context, index) => Container(
                    padding: const EdgeInsets.all(17),
                    decoration: BoxDecoration(color: _surface, borderRadius: BorderRadius.circular(17), border: Border.all(color: Colors.white.withOpacity(.05))),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Icon(cards[index].icon, color: _lavender, size: 22),
                      const SizedBox(height: 12),
                      Text(cards[index].title, style: const TextStyle(fontWeight: FontWeight.w700)),
                      const SizedBox(height: 4),
                      Text(cards[index].description, style: const TextStyle(color: _muted, fontSize: 11, height: 1.35)),
                    ]),
                  ),
                );
              }),
              if (!_connected) ...[
                const SizedBox(height: 24),
                _connectPrompt(),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _connectPrompt() => Container(
    padding: const EdgeInsets.all(18),
    decoration: BoxDecoration(color: _surfaceAlt, borderRadius: BorderRadius.circular(17)),
    child: Row(
      children: [
        const Icon(Icons.link_rounded, color: _lavender, size: 25),
        const SizedBox(width: 13),
        const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Connect your server', style: TextStyle(fontWeight: FontWeight.w700)),
          SizedBox(height: 4),
          Text('Link your Suwayomi server to start using your sources and library.', style: TextStyle(color: _muted, fontSize: 11)),
        ])),
        TextButton(onPressed: () => setState(() => _destination = _Destination.settings), child: const Text('Set up')),
      ],
    ),
  );


  Future<void> _loadSources() async {
    if (_serverController.text.trim().isEmpty) return;
    setState(() { _loadingSources = true; _sourceError = null; });
    try {
      final result = await _api.getSources(_serverController.text.trim());
      if (!mounted) return;
      setState(() { _sources = result; });
    } catch (error) {
      if (!mounted) return;
      setState(() { _sourceError = error.toString(); });
    } finally {
      if (mounted) setState(() { _loadingSources = false; });
    }
  }

  Future<void> _loadPopular(MangaSource source) async {
    try {
      final titles = await _api.fetchPopularManga(_serverController.text.trim(), source.id);
      if (!mounted) return;
      _sourceTitles[source.id] = titles;
      _openSourceBrowser(source, titles);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not load titles: $error')));
    }
  }

  void _openSourceBrowser(MangaSource source, List<SourceManga> initialTitles) {
    final searchController = TextEditingController();
    var titles = initialTitles;
    var searching = false;
    String? searchError;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: _surface,
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setSheetState) => SafeArea(
          child: SizedBox(
            height: MediaQuery.of(context).size.height * .86,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 18, 12, 12),
                  child: Row(children: [
                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(source.displayName, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                      Text('${source.lang.toUpperCase()} · ${titles.length} titles', style: const TextStyle(color: _muted, fontSize: 11)),
                    ])),
                    IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close)),
                  ]),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                  child: TextField(
                    controller: searchController,
                    textInputAction: TextInputAction.search,
                    decoration: InputDecoration(
                      hintText: 'Search this source',
                      prefixIcon: const Icon(Icons.search),
                      suffixIcon: IconButton(
                        tooltip: 'Search',
                        onPressed: searching ? null : () async {
                          final term = searchController.text.trim();
                          if (term.isEmpty) return;
                          setSheetState(() { searching = true; searchError = null; });
                          try {
                            final results = await _api.searchSourceManga(_serverController.text.trim(), source.id, term);
                            setSheetState(() { titles = results; });
                          } catch (error) {
                            setSheetState(() { searchError = error.toString(); });
                          } finally {
                            setSheetState(() { searching = false; });
                          }
                        },
                        icon: const Icon(Icons.arrow_forward_rounded),
                      ),
                    ),
                    onSubmitted: (_) async {
                      final term = searchController.text.trim();
                      if (term.isEmpty) return;
                      setSheetState(() { searching = true; searchError = null; });
                      try {
                        final results = await _api.searchSourceManga(_serverController.text.trim(), source.id, term);
                        setSheetState(() { titles = results; });
                      } catch (error) {
                        setSheetState(() { searchError = error.toString(); });
                      } finally {
                        setSheetState(() { searching = false; });
                      }
                    },
                  ),
                ),
                if (searching) const LinearProgressIndicator(minHeight: 2),
                if (searchError != null)
                  Padding(padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8), child: Text(searchError!, style: const TextStyle(color: Colors.orangeAccent, fontSize: 12))),
                Expanded(
                  child: titles.isEmpty && !searching
                    ? const Center(child: Text('No titles found. Try another search.', style: TextStyle(color: _muted)))
                    : ListView.separated(
                        itemCount: titles.length,
                        separatorBuilder: (_, __) => const Divider(height: 1, color: Colors.white12),
                        itemBuilder: (context, index) {
                          final manga = titles[index];
                          return ListTile(
                            title: Text(manga.title),
                            subtitle: Text(manga.author?.isNotEmpty == true ? manga.author! : 'Author not listed'),
                            leading: manga.thumbnailUrl == null
                              ? const CircleAvatar(backgroundColor: _surfaceAlt, child: Icon(Icons.menu_book_outlined, color: _lavender))
                              : ClipRRect(borderRadius: BorderRadius.circular(7), child: Image.network(
                                  _absoluteImageUrl(manga.thumbnailUrl!),
                                  width: 42, height: 58, fit: BoxFit.cover,
                                  errorBuilder: (_, __, ___) => const Icon(Icons.menu_book_outlined, color: _lavender),
                                )),
                            trailing: const Icon(Icons.chevron_right_rounded, color: _muted),
                            onTap: () => _openMangaDetails(manga),
                          );
                        },
                      ),
                ),
              ],
            ),
          ),
        ),
      ),
    ).whenComplete(searchController.dispose);
  }

  String _absoluteImageUrl(String path) {
    final base = _serverController.text.trim().replaceAll(RegExp(r'/+$'), '');
    return path.startsWith('http') ? path : '$base${path.startsWith('/') ? '' : '/'}$path';
  }

  Future<void> _openMangaDetails(SourceManga manga) async {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: _surface,
      builder: (context) => SafeArea(
        child: SizedBox(
          height: MediaQuery.of(context).size.height * .88,
          child: FutureBuilder<MangaDetails>(
            future: _api.fetchMangaDetails(_serverController.text.trim(), manga.id),
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return const Center(child: CircularProgressIndicator());
              }
              if (snapshot.hasError) {
                return Center(child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text('Could not load manga details: ${snapshot.error}', textAlign: TextAlign.center, style: const TextStyle(color: Colors.orangeAccent)),
                ));
              }
              final details = snapshot.data!;
              final item = details.manga;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 18, 12, 8),
                    child: Row(children: [
                      Expanded(child: Text(item.title, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800))),
                      IconButton(
                        tooltip: _isSaved(item) ? 'Remove from library' : 'Add to library',
                        onPressed: () async {
                          if (_isSaved(item)) {
                            final saved = _library.firstWhere((entry) => entry.id == item.id && entry.serverUrl == _serverController.text.trim());
                            await _removeFromLibrary(saved);
                          } else {
                            await _saveToLibrary(item);
                          }
                        },
                        icon: Icon(_isSaved(item) ? Icons.bookmark : Icons.bookmark_add_outlined, color: _lavender),
                      ),
                      IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close)),
                    ]),
                  ),
                  Expanded(child: ListView(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                    children: [
                      if (item.thumbnailUrl != null)
                        Center(child: ClipRRect(borderRadius: BorderRadius.circular(12), child: Image.network(
                          _absoluteImageUrl(item.thumbnailUrl!), height: 190, fit: BoxFit.contain,
                          errorBuilder: (_, __, ___) => const SizedBox(height: 60, child: Icon(Icons.menu_book, color: _lavender)),
                        ))),
                      const SizedBox(height: 12),
                      Text([if (item.author?.isNotEmpty == true) item.author!, if (item.artist?.isNotEmpty == true) item.artist!].join(' · ').isEmpty ? 'Author not listed' : [if (item.author?.isNotEmpty == true) item.author!, if (item.artist?.isNotEmpty == true) item.artist!].join(' · '), style: const TextStyle(color: _lavender, fontSize: 12)),
                      const SizedBox(height: 8),
                      if (item.status != null) Text('Status: ${item.status}', style: const TextStyle(color: _muted, fontSize: 11)),
                      if (item.genres.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 7), child: Text(item.genres.join(' · '), style: const TextStyle(color: _muted, fontSize: 11))),
                      if (item.description?.isNotEmpty == true) Padding(padding: const EdgeInsets.only(top: 14), child: Text(item.description!, style: const TextStyle(fontSize: 13, height: 1.5))),
                      const SizedBox(height: 22),
                      Text('Chapters · ${details.chapters.length}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                      const SizedBox(height: 8),
                      if (details.chapters.isEmpty) const Text('No chapters returned by this source.', style: TextStyle(color: _muted, fontSize: 12)),
                      ...details.chapters.map((chapter) => ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(chapter.isRead ? Icons.check_circle : Icons.menu_book_outlined, color: chapter.isRead ? const Color(0xFF63D6A1) : _lavender, size: 19),
                        title: Text(chapter.name, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                        subtitle: Text('${chapter.pageCount} pages${chapter.scanlator?.isNotEmpty == true ? ' · ${chapter.scanlator}' : ''}', style: const TextStyle(color: _muted, fontSize: 10)),
                        trailing: IconButton(
                          tooltip: _downloadStore.get(_serverController.text.trim(), chapter.id)?.isComplete == true ? 'Downloaded' : 'Download chapter',
                          onPressed: (_downloadStore.get(_serverController.text.trim(), chapter.id)?.isComplete == true || _downloadActivity.containsKey('${_serverController.text.trim()}|${chapter.id}')) ? null : () => _downloadChapter(item.title, chapter),
                          icon: Icon(
                            _downloadStore.get(_serverController.text.trim(), chapter.id)?.isComplete == true
                                ? Icons.download_done
                                : Icons.download_for_offline_outlined,
                            color: _downloadStore.get(_serverController.text.trim(), chapter.id)?.isComplete == true
                                ? const Color(0xFF63D6A1) : _lavender,
                            size: 19,
                          ),
                        ),
                        onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                          builder: (_) => MangaReaderPage(
                            api: _api,
                            serverUrl: _serverController.text.trim(),
                            chapter: chapter,
                            progressStore: _progressStore,
                            mangaTitle: item.title,
                          ),
                        )),
                      )),
                    ],
                  )),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _sourcesView() {
    if (!_connected) {
      return _emptyState(Icons.travel_explore_rounded, 'Connect to discover', 'Add your Suwayomi server in Settings to load its installed sources.');
    }
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 12),
          child: Row(
            children: [
              const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Your sources', style: TextStyle(fontSize: 21, fontWeight: FontWeight.w800)),
                SizedBox(height: 4),
                Text('Browse installed catalogue extensions.', style: TextStyle(color: _muted, fontSize: 12)),
              ])),
              IconButton(onPressed: _loadingSources ? null : _loadSources, icon: const Icon(Icons.refresh_rounded)),
            ],
          ),
        ),
        if (_loadingSources) const LinearProgressIndicator(minHeight: 2),
        if (_sourceError != null)
          Padding(padding: const EdgeInsets.all(20), child: Text(_sourceError!, style: const TextStyle(color: Colors.orangeAccent))),
        Expanded(
          child: _sources.isEmpty && !_loadingSources
            ? Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
                const Icon(Icons.travel_explore, size: 42, color: _lavender),
                const SizedBox(height: 12),
                const Text('No sources loaded yet', style: TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 8),
                FilledButton(onPressed: _loadSources, child: const Text('Load sources')),
              ]))
            : ListView.separated(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                itemCount: _sources.length,
                separatorBuilder: (_, __) => const SizedBox(height: 8),
                itemBuilder: (context, index) {
                  final source = _sources[index];
                  return Material(
                    color: _surface,
                    borderRadius: BorderRadius.circular(15),
                    child: ListTile(
                      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
                      leading: CircleAvatar(backgroundColor: _violet.withOpacity(.18), child: Text(source.lang.toUpperCase(), style: const TextStyle(fontSize: 10, color: _lavender))),
                      title: Text(source.displayName, style: const TextStyle(fontWeight: FontWeight.w700)),
                      subtitle: Text('${source.name} · ${source.lang}'),
                      trailing: const Icon(Icons.chevron_right_rounded, color: _muted),
                      onTap: () => _loadPopular(source),
                    ),
                  );
                },
              ),
        ),
      ],
    );
  }


  String _downloadKey(String server, int chapterId) => '${server.trim().replaceAll(RegExp(r'/+
    final saved = SavedManga.fromManga(manga, _serverController.text.trim());
    final updated = await _libraryStore.save(saved);
    if (!mounted) return;
    setState(() => _library = updated);
  }

  Future<void> _removeFromLibrary(SavedManga manga) async {
    final updated = await _libraryStore.remove(manga);
    if (!mounted) return;
    setState(() => _library = updated);
  }

  bool _isSaved(SourceManga manga) => _library.any(
    (item) => item.id == manga.id && item.serverUrl == _serverController.text.trim(),
  );

  Widget _libraryView() {
    if (_library.isEmpty) {
      return _emptyState(
        Icons.collections_bookmark_outlined,
        'Your library starts here',
        'Save titles from your connected sources and they will appear here, even after you restart Manga_kan.',
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 28),
      itemCount: _library.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (context, index) {
        final item = _library[index];
        return Material(
          color: _surface,
          borderRadius: BorderRadius.circular(14),
          child: ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
            leading: item.thumbnailUrl == null
              ? const CircleAvatar(backgroundColor: _surfaceAlt, child: Icon(Icons.menu_book_outlined, color: _lavender))
              : ClipRRect(
                  borderRadius: BorderRadius.circular(7),
                  child: Image.network(
                    item.thumbnailUrl!.startsWith('http')
                      ? item.thumbnailUrl!
                      : '${item.serverUrl}${item.thumbnailUrl!.startsWith('/') ? '' : '/'}${item.thumbnailUrl}',
                    width: 44,
                    height: 58,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => const Icon(Icons.menu_book_outlined, color: _lavender),
                  ),
                ),
            title: Text(item.title, style: const TextStyle(fontWeight: FontWeight.w700)),
            subtitle: Text(item.author ?? 'Saved manga', style: const TextStyle(color: _muted, fontSize: 11)),
            trailing: IconButton(
              tooltip: 'Remove from library',
              onPressed: () => _removeFromLibrary(item),
              icon: const Icon(Icons.bookmark_remove_outlined, color: _lavender),
            ),
            onTap: () {
              _serverController.text = item.serverUrl;
              _openMangaDetails(item.toSourceManga());
            },
          ),
        );
      },
    );
  }

  Widget _themeChoice(MangaKanPalette palette, String label, Color swatch) {
    final selected = themeController.palette == palette;
    return ChoiceChip(
      avatar: CircleAvatar(radius: 7, backgroundColor: swatch),
      label: Text(label),
      selected: selected,
      onSelected: (_) => themeController.setPalette(palette),
    );
  }

  Widget _settings() => ListView(
    padding: const EdgeInsets.all(22),
    children: [
      const Text('Preferences and connections', style: TextStyle(fontSize: 21, fontWeight: FontWeight.w800)),
      const SizedBox(height: 6),
      const Text('Configure how Manga_kan connects to your reading library.', style: TextStyle(color: _muted, fontSize: 12)),
      const SizedBox(height: 25),
      LiquidGlass(
        padding: const EdgeInsets.all(20),
        radius: 22,
        blur: 20,
        opacity: .72,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Appearance', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
          const SizedBox(height: 5),
          const Text('Choose the atmosphere and accent colour for your reading space.', style: TextStyle(color: _muted, fontSize: 12)),
          const SizedBox(height: 18),
          const Text('Theme collections', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
          const SizedBox(height: 10),
          Wrap(spacing: 8, runSpacing: 8, children: [
            _themeChoice(MangaKanPalette.midnight, 'Midnight', const Color(0xFF9B75E8)),
            _themeChoice(MangaKanPalette.lunora, 'Lunora Bloom', const Color(0xFFE78DB8)),
            _themeChoice(MangaKanPalette.crunchyroll, 'Anime Ember', const Color(0xFFFF7A18)),
            _themeChoice(MangaKanPalette.amoled, 'AMOLED', const Color(0xFF8B9BFF)),
          ]),
          const SizedBox(height: 20),
          const Text('Appearance mode', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
          const SizedBox(height: 9),
          SegmentedButton<Brightness>(
            segments: const [
              ButtonSegment(value: Brightness.dark, icon: Icon(Icons.dark_mode_outlined), label: Text('Dark')),
              ButtonSegment(value: Brightness.light, icon: Icon(Icons.light_mode_outlined), label: Text('Light')),
            ],
            selected: {themeController.brightness},
            onSelectionChanged: (values) => themeController.setBrightness(values.first),
          ),
          const SizedBox(height: 20),
          const Text('Accent colour', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
          const SizedBox(height: 11),
          Wrap(spacing: 12, runSpacing: 10, children: List.generate(
            MangaKanThemeController.accents.length,
            (index) {
              final color = MangaKanThemeController.accents[index];
              final selected = themeController.accentValue == index;
              return InkWell(
                onTap: () => themeController.setAccent(index),
                borderRadius: BorderRadius.circular(30),
                child: Container(
                  width: 34, height: 34,
                  decoration: BoxDecoration(
                    color: color,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: selected ? Theme.of(context).colorScheme.onSurface : Colors.transparent,
                      width: 3,
                    ),
                  ),
                  child: selected ? const Icon(Icons.check, size: 17, color: Colors.white) : null,
                ),
              );
            },
          )),
          const SizedBox(height: 12),
          Text('Your theme and colour choices are saved on this device.', style: TextStyle(color: _muted, fontSize: 11)),
        ]),
      ),
      const SizedBox(height: 16),
      Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(color: _surface, borderRadius: BorderRadius.circular(18)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Suwayomi server', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
          const SizedBox(height: 7),
          const Text('Enter the address of your server. Use a reachable LAN or HTTPS address.', style: TextStyle(color: _muted, fontSize: 12)),
          const SizedBox(height: 16),
          TextField(controller: _serverController, keyboardType: TextInputType.url, decoration: const InputDecoration(labelText: 'Server URL', hintText: 'http://192.168.1.10:4567')),
          const SizedBox(height: 14),
          Row(children: [
            FilledButton.icon(
              onPressed: _checking ? null : _connect,
              icon: _checking ? const SizedBox(width: 15, height: 15, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.link, size: 17),
              label: Text(_checking ? 'Checking…' : 'Save and test'),
            ),
            const SizedBox(width: 10),
            if (_connected) const Icon(Icons.check_circle, color: Color(0xFF63D6A1)),
          ]),
          if (_connectionMessage != null) ...[
            const SizedBox(height: 12),
            Text(_connectionMessage!, style: TextStyle(fontSize: 12, color: _connected ? const Color(0xFF63D6A1) : Colors.orangeAccent)),
          ],
        ]),
      ),
      const SizedBox(height: 16),
      Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(color: _surface, borderRadius: BorderRadius.circular(18)),
        child: const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('About Manga_kan', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
          SizedBox(height: 8),
          Text('漫画館  ·  A home for every story.', style: TextStyle(color: _lavender)),
          SizedBox(height: 5),
          Text('Version 0.1.0 · Early development', style: TextStyle(color: _muted, fontSize: 11)),
          SizedBox(height: 10),
          Text('The product logo will be added when the final artwork is supplied.', style: TextStyle(color: _muted, fontSize: 11)),
        ]),
      ),
    ],
  );

  Widget _emptyState(IconData icon, String title, String message) => Center(
    child: Padding(
      padding: const EdgeInsets.all(30),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 380),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(width: 76, height: 76, decoration: BoxDecoration(color: _violet.withOpacity(.13), borderRadius: BorderRadius.circular(23)), child: Icon(icon, color: _lavender, size: 34)),
          const SizedBox(height: 20),
          Text(title, textAlign: TextAlign.center, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          Text(message, textAlign: TextAlign.center, style: const TextStyle(color: _muted, fontSize: 12, height: 1.5)),
          const SizedBox(height: 20),
          OutlinedButton(onPressed: () => setState(() => _destination = _Destination.settings), child: const Text('Configure server')),
        ]),
      ),
    ),
  );
}

class _Feature {
  const _Feature(this.icon, this.title, this.description);
  final IconData icon;
  final String title;
  final String description;
}
), '')}|$chapterId';

  Future<void> _downloadChapter(String mangaTitle, MangaChapter chapter) async {
    final server = _serverController.text.trim();
    if (server.isEmpty) return;
    final key = _downloadKey(server, chapter.id);
    setState(() => _downloadActivity[key] = 'Preparing chapter…');
    try {
      final pages = await _api.fetchChapterPages(server, chapter.id);
      final result = await _downloadStore.downloadChapter(
        serverUrl: server,
        chapterId: chapter.id,
        chapterName: chapter.name,
        mangaTitle: mangaTitle,
        pageUrls: pages,
        onProgress: (completed, total) {
          if (mounted) setState(() => _downloadActivity[key] = 'Downloading $completed / $total');
        },
      );
      if (!mounted) return;
      setState(() {
        _downloads = _downloadStore.loadAll();
        _downloadActivity.remove(key);
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${result.mangaTitle} · ${result.chapterName} saved for offline reading.')),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _downloads = _downloadStore.loadAll();
        _downloadActivity.remove(key);
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Download failed: $error')),
      );
    }
  }

  Future<void> _retryDownload(DownloadedChapter item) async {
    final key = _downloadKey(item.serverUrl, item.chapterId);
    if (_downloadActivity.containsKey(key)) return;
    setState(() => _downloadActivity[key] = 'Preparing retry…');
    try {
      final pages = await _api.fetchChapterPages(item.serverUrl, item.chapterId);
      final result = await _downloadStore.downloadChapter(
        serverUrl: item.serverUrl,
        chapterId: item.chapterId,
        chapterName: item.chapterName,
        mangaTitle: item.mangaTitle,
        pageUrls: pages,
        onProgress: (completed, total) {
          if (mounted) setState(() => _downloadActivity[key] = 'Downloading $completed / $total');
        },
      );
      if (!mounted) return;
      setState(() {
        _downloads = _downloadStore.loadAll();
        _downloadActivity.remove(key);
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${result.mangaTitle} · ${result.chapterName} downloaded.')),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _downloads = _downloadStore.loadAll();
        _downloadActivity.remove(key);
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Retry failed: $error')),
      );
    }
  }

  Future<void> _removeDownload(DownloadedChapter item) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Remove downloaded chapter?'),
        content: Text('This removes the local pages for "${item.mangaTitle} · ${item.chapterName}".'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Keep')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Remove')),
        ],
      ),
    );
    if (confirmed != true) return;
    await _downloadStore.remove(item);
    if (!mounted) return;
    setState(() => _downloads = _downloadStore.loadAll());
  }

  Widget _downloadsView() {
    if (_downloads.isEmpty) {
      return _emptyState(Icons.download_for_offline_outlined, 'Read anywhere', 'Download chapters from a manga’s chapter list. Completed chapters stay on this device for offline reading.');
    }
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 28),
      itemCount: _downloads.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (context, index) {
        final item = _downloads[index];
        final complete = item.isComplete;
        final activity = _downloadActivity[_downloadKey(item.serverUrl, item.chapterId)];
        return Material(
          color: _surface,
          borderRadius: BorderRadius.circular(14),
          child: ListTile(
            leading: Icon(
              complete ? Icons.download_done : item.status == 'downloading' ? Icons.downloading : Icons.error_outline,
              color: complete ? const Color(0xFF63D6A1) : Colors.orangeAccent,
            ),
            title: Text(item.mangaTitle, style: const TextStyle(fontWeight: FontWeight.w700)),
            subtitle: Text('${item.chapterName} · ${complete ? '${item.pages.length} pages · Available offline' : activity ?? item.status}', style: const TextStyle(color: _muted, fontSize: 11)),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (!complete && item.status != 'downloading')
                  IconButton(
                    tooltip: 'Retry download',
                    onPressed: _downloadActivity.containsKey(_downloadKey(item.serverUrl, item.chapterId))
                        ? null
                        : () => _retryDownload(item),
                    icon: const Icon(Icons.refresh_rounded, color: _lavender),
                  ),
                IconButton(
                  tooltip: 'Remove download',
                  onPressed: () => _removeDownload(item),
                  icon: const Icon(Icons.delete_outline, color: _muted),
                ),
              ],
            ),
            onTap: complete
                ? () => Navigator.of(context).push(MaterialPageRoute<void>(
                    builder: (_) => MangaReaderPage(
                      api: _api,
                      serverUrl: item.serverUrl,
                      chapter: MangaChapter(
                        id: item.chapterId,
                        name: item.chapterName,
                        chapterNumber: 0,
                        pageCount: item.pages.length,
                      ),
                      progressStore: _progressStore,
                      mangaTitle: item.mangaTitle,
                      offlinePages: item.pages,
                    ),
                  ))
                : null,
          ),
        );
      },
    );
  }

  Future<void> _saveToLibrary(SourceManga manga) async {
    final saved = SavedManga.fromManga(manga, _serverController.text.trim());
    final updated = await _libraryStore.save(saved);
    if (!mounted) return;
    setState(() => _library = updated);
  }

  Future<void> _removeFromLibrary(SavedManga manga) async {
    final updated = await _libraryStore.remove(manga);
    if (!mounted) return;
    setState(() => _library = updated);
  }

  bool _isSaved(SourceManga manga) => _library.any(
    (item) => item.id == manga.id && item.serverUrl == _serverController.text.trim(),
  );

  Widget _libraryView() {
    if (_library.isEmpty) {
      return _emptyState(
        Icons.collections_bookmark_outlined,
        'Your library starts here',
        'Save titles from your connected sources and they will appear here, even after you restart Manga_kan.',
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 28),
      itemCount: _library.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (context, index) {
        final item = _library[index];
        return Material(
          color: _surface,
          borderRadius: BorderRadius.circular(14),
          child: ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
            leading: item.thumbnailUrl == null
              ? const CircleAvatar(backgroundColor: _surfaceAlt, child: Icon(Icons.menu_book_outlined, color: _lavender))
              : ClipRRect(
                  borderRadius: BorderRadius.circular(7),
                  child: Image.network(
                    item.thumbnailUrl!.startsWith('http')
                      ? item.thumbnailUrl!
                      : '${item.serverUrl}${item.thumbnailUrl!.startsWith('/') ? '' : '/'}${item.thumbnailUrl}',
                    width: 44,
                    height: 58,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => const Icon(Icons.menu_book_outlined, color: _lavender),
                  ),
                ),
            title: Text(item.title, style: const TextStyle(fontWeight: FontWeight.w700)),
            subtitle: Text(item.author ?? 'Saved manga', style: const TextStyle(color: _muted, fontSize: 11)),
            trailing: IconButton(
              tooltip: 'Remove from library',
              onPressed: () => _removeFromLibrary(item),
              icon: const Icon(Icons.bookmark_remove_outlined, color: _lavender),
            ),
            onTap: () {
              _serverController.text = item.serverUrl;
              _openMangaDetails(item.toSourceManga());
            },
          ),
        );
      },
    );
  }

  Widget _settings() => ListView(
    padding: const EdgeInsets.all(22),
    children: [
      const Text('Preferences and connections', style: TextStyle(fontSize: 21, fontWeight: FontWeight.w800)),
      const SizedBox(height: 6),
      const Text('Configure how Manga_kan connects to your reading library.', style: TextStyle(color: _muted, fontSize: 12)),
      const SizedBox(height: 25),
      Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(color: _surface, borderRadius: BorderRadius.circular(18)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Suwayomi server', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
          const SizedBox(height: 7),
          const Text('Enter the address of your server. Use a reachable LAN or HTTPS address.', style: TextStyle(color: _muted, fontSize: 12)),
          const SizedBox(height: 16),
          TextField(controller: _serverController, keyboardType: TextInputType.url, decoration: const InputDecoration(labelText: 'Server URL', hintText: 'http://192.168.1.10:4567')),
          const SizedBox(height: 14),
          Row(children: [
            FilledButton.icon(
              onPressed: _checking ? null : _connect,
              icon: _checking ? const SizedBox(width: 15, height: 15, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.link, size: 17),
              label: Text(_checking ? 'Checking…' : 'Save and test'),
            ),
            const SizedBox(width: 10),
            if (_connected) const Icon(Icons.check_circle, color: Color(0xFF63D6A1)),
          ]),
          if (_connectionMessage != null) ...[
            const SizedBox(height: 12),
            Text(_connectionMessage!, style: TextStyle(fontSize: 12, color: _connected ? const Color(0xFF63D6A1) : Colors.orangeAccent)),
          ],
        ]),
      ),
      const SizedBox(height: 16),
      Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(color: _surface, borderRadius: BorderRadius.circular(18)),
        child: const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('About Manga_kan', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
          SizedBox(height: 8),
          Text('漫画館  ·  A home for every story.', style: TextStyle(color: _lavender)),
          SizedBox(height: 5),
          Text('Version 0.1.0 · Early development', style: TextStyle(color: _muted, fontSize: 11)),
          SizedBox(height: 10),
          Text('The product logo will be added when the final artwork is supplied.', style: TextStyle(color: _muted, fontSize: 11)),
        ]),
      ),
    ],
  );

  Widget _emptyState(IconData icon, String title, String message) => Center(
    child: Padding(
      padding: const EdgeInsets.all(30),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 380),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(width: 76, height: 76, decoration: BoxDecoration(color: _violet.withOpacity(.13), borderRadius: BorderRadius.circular(23)), child: Icon(icon, color: _lavender, size: 34)),
          const SizedBox(height: 20),
          Text(title, textAlign: TextAlign.center, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          Text(message, textAlign: TextAlign.center, style: const TextStyle(color: _muted, fontSize: 12, height: 1.5)),
          const SizedBox(height: 20),
          OutlinedButton(onPressed: () => setState(() => _destination = _Destination.settings), child: const Text('Configure server')),
        ]),
      ),
    ),
  );
}

class _Feature {
  const _Feature(this.icon, this.title, this.description);
  final IconData icon;
  final String title;
  final String description;
}
