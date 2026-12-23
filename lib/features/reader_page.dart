import 'dart:ui' show DisplayFeatureType;
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';

import '../data/reading_progress_store.dart';
import '../data/suwayomi_api.dart';
import '../widgets/liquid_glass.dart';

class MangaReaderPage extends StatefulWidget {
  const MangaReaderPage({
    super.key,
    required this.api,
    required this.serverUrl,
    required this.chapter,
    required this.progressStore,
    required this.mangaTitle,
    this.offlinePages,
  });

  final SuwayomiApi api;
  final String serverUrl;
  final MangaChapter chapter;
  final ReadingProgressStore progressStore;
  final String mangaTitle;
  final List<String>? offlinePages;

  @override
  State<MangaReaderPage> createState() => _MangaReaderPageState();
}

class _MangaReaderPageState extends State<MangaReaderPage> {
  late final Future<(List<String>, int)> _readerData;
  bool _vertical = true;
  int _currentPage = 0;
  bool _hasRestoredProgress = false;
  bool? _pageFlipEnabled;
  bool? _twoPageSpreadEnabled;
  bool? _rightToLeftEnabled;

  bool _isFoldableInnerScreen(BuildContext context) {
    final media = MediaQuery.of(context);
    final hasHinge = media.displayFeatures.any((feature) =>
        feature.type == DisplayFeatureType.hinge ||
        feature.type == DisplayFeatureType.fold);
    return hasHinge && media.size.shortestSide >= 600;
  }

  bool _usePageFlip(BuildContext context) =>
      _pageFlipEnabled ?? _isFoldableInnerScreen(context);

  bool _useTwoPageSpread(BuildContext context) {
    final media = MediaQuery.of(context);
    final canFitSpread = _isFoldableInnerScreen(context) && media.size.width >= 600;
    return canFitSpread && (_twoPageSpreadEnabled ?? true);
  }

  bool _useRightToLeft() => _rightToLeftEnabled ?? false;

  Future<void> _toggleReadingDirection() async {
    final enabled = !_useRightToLeft();
    _pageController?.dispose();
    _pageController = null;
    setState(() => _rightToLeftEnabled = enabled);
    await widget.progressStore.setRightToLeftEnabled(enabled);
  }

  Future<void> _toggleTwoPageSpread(BuildContext context) async {
    final enabled = !_useTwoPageSpread(context);
    _pageController?.dispose();
    _pageController = null;
    setState(() => _twoPageSpreadEnabled = enabled);
    await widget.progressStore.setTwoPageSpreadEnabled(enabled);
  }

  Future<void> _togglePageFlip(BuildContext context) async {
    final enabled = !_usePageFlip(context);
    setState(() => _pageFlipEnabled = enabled);
    await widget.progressStore.setPageFlipEnabled(enabled);
  }
  PageController? _pageController;
  final ItemScrollController _verticalScrollController = ItemScrollController();
  final ItemPositionsListener _verticalPositionsListener = ItemPositionsListener.create();
  Future<void> _pendingProgressSave = Future<void>.value();

  void _onVerticalPositionsChanged() {
    if (!_vertical) return;
    final visible = _verticalPositionsListener.itemPositions.value
        .where((position) => position.itemTrailingEdge > 0)
        .toList()
      ..sort((a, b) => a.index.compareTo(b.index));
    if (visible.isEmpty) return;
    final pageIndex = visible.first.index;
    if (pageIndex == _currentPage) return;
    _currentPage = pageIndex;
    if (mounted) setState(() {});
    _saveProgress(pageIndex, _readerPageCount);
  }

  int _readerPageCount = 0;

  @override
  void initState() {
    super.initState();
    _pageFlipEnabled = widget.progressStore.pageFlipEnabled;
    _twoPageSpreadEnabled = widget.progressStore.twoPageSpreadEnabled;
    _rightToLeftEnabled = widget.progressStore.rightToLeftEnabled;
    _verticalPositionsListener.itemPositions.addListener(_onVerticalPositionsChanged);
    _readerData = _loadReaderData();
  }

  Future<(List<String>, int)> _loadReaderData() async {
    final pages = widget.offlinePages ?? await widget.api.fetchChapterPages(widget.serverUrl, widget.chapter.id);
    final saved = widget.offlinePages == null
        ? widget.progressStore.get(widget.serverUrl, widget.chapter.id)
        : null;
    final restored = saved == null ? 0 : saved.pageIndex;
    _currentPage = pages.isEmpty ? 0 : restored.clamp(0, pages.length - 1).toInt();
    _readerPageCount = pages.length;
    _hasRestoredProgress = saved != null && _currentPage > 0;
    return (pages, _currentPage);
  }

  String _pageUrl(String path) {
    if (path.startsWith('http://') || path.startsWith('https://')) return path;
    final base = widget.serverUrl.replaceAll(RegExp(r'/+$'), '');
    return '$base${path.startsWith('/') ? '' : '/'}$path';
  }

  Future<void> _saveProgress(int index, int count) async {
    if (widget.offlinePages != null) return;
    // Serialize writes so rapid page turns cannot let an older save overwrite
    // a newer reading position.
    _pendingProgressSave = _pendingProgressSave
        .catchError((_) {})
        .then((_) => widget.progressStore.save(
              serverUrl: widget.serverUrl,
              chapterId: widget.chapter.id,
              chapterName: widget.chapter.name,
              mangaTitle: widget.mangaTitle,
              pageIndex: index,
              pageCount: count,
            ));
    await _pendingProgressSave;
  }

  Widget _pageImage(String path) => InteractiveViewer(
        minScale: 1,
        maxScale: 4,
        child: Center(
          child: widget.offlinePages != null
              ? Image.file(File(path), fit: BoxFit.contain, width: double.infinity,
                  errorBuilder: (_, __, ___) => const Center(child: Text('Downloaded page is unavailable.')))
              : Image.network(
            _pageUrl(path),
            fit: BoxFit.contain,
            width: double.infinity,
            loadingBuilder: (context, child, progress) {
              if (progress == null) return child;
              final total = progress.expectedTotalBytes;
              final value = total == null ? null : progress.cumulativeBytesLoaded / total;
              return Center(child: CircularProgressIndicator(value: value));
            },
            errorBuilder: (_, __, ___) => const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.broken_image_outlined, size: 42, color: Color(0xFFD7C4FF)),
                  SizedBox(height: 10),
                  Text('This page could not be loaded.', textAlign: TextAlign.center),
                ]),
              ),
            ),
          ),
        ),
      );

  @override
  void dispose() {
    _verticalPositionsListener.itemPositions.removeListener(_onVerticalPositionsChanged);
    _pageController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        flexibleSpace: const LiquidGlass(
          radius: 0,
          blur: 22,
          opacity: .82,
          borderOpacity: .10,
          child: SizedBox.expand(),
        ),
        title: Text(widget.chapter.name, maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [
          if (!_vertical)
            IconButton(
              tooltip: _useRightToLeft()
                  ? 'Switch to left-to-right reading'
                  : 'Switch to right-to-left reading',
              onPressed: _toggleReadingDirection,
              icon: const Icon(Icons.swap_horiz_rounded),
            ),
          if (!_vertical && _isFoldableInnerScreen(context))
            IconButton(
              tooltip: _useTwoPageSpread(context)
                  ? 'Switch to single-page reading'
                  : 'Switch to two-page spread',
              onPressed: () => _toggleTwoPageSpread(context),
              icon: Icon(_useTwoPageSpread(context)
                  ? Icons.menu_book_rounded
                  : Icons.chrome_reader_mode_outlined),
            ),
          if (!_vertical)
            IconButton(
              tooltip: _usePageFlip(context) ? 'Turn off book page animation' : 'Turn on book page animation',
              onPressed: () => _togglePageFlip(context),
              icon: Icon(_usePageFlip(context) ? Icons.auto_stories_rounded : Icons.menu_book_outlined),
            ),
          IconButton(
            tooltip: _vertical ? 'Switch to paged reading' : 'Switch to vertical reading',
            onPressed: () => setState(() => _vertical = !_vertical),
            icon: Icon(_vertical ? Icons.view_carousel_outlined : Icons.view_day_outlined),
          ),
        ],
      ),
      body: FutureBuilder<(List<String>, int)>(
        future: _readerData,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text('Could not load chapter pages.\n${snapshot.error}', textAlign: TextAlign.center),
            ));
          }
          final pages = snapshot.data!.$1;
          if (pages.isEmpty) {
            return const Center(child: Text('No pages were returned for this chapter.'));
          }
          if (_vertical) {
            return ScrollablePositionedList.builder(
              initialScrollIndex: _currentPage,
              itemScrollController: _verticalScrollController,
              itemPositionsListener: _verticalPositionsListener,
              itemCount: pages.length,
              itemBuilder: (context, index) => _pageImage(pages[index]),
            );
          }
          final spread = _useTwoPageSpread(context);
          final flip = _usePageFlip(context);
          final rightToLeft = _useRightToLeft();
          final itemCount = spread ? (pages.length + 1) ~/ 2 : pages.length;
          final startingItem = spread ? _currentPage ~/ 2 : _currentPage;
          return Stack(
            children: [
              PageView.builder(
                key: ValueKey('reader-${widget.chapter.id}-${flip}-${spread}-${rightToLeft}'),
                controller: _pageController ??= PageController(initialPage: startingItem),
                itemCount: itemCount,
                reverse: rightToLeft,
                onPageChanged: (index) {
                  final pageIndex = spread ? index * 2 : index;
                  setState(() => _currentPage = pageIndex);
                  _saveProgress(pageIndex, pages.length);
                },
                itemBuilder: (context, index) {
                  final firstPage = spread ? index * 2 : index;
                  final pageContent = spread
                      ? Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: rightToLeft
                              ? [
                                  Expanded(
                                    child: firstPage + 1 < pages.length
                                        ? _pageImage(pages[firstPage + 1])
                                        : const SizedBox.shrink(),
                                  ),
                                  Expanded(child: _pageImage(pages[firstPage])),
                                ]
                              : [
                                  Expanded(child: _pageImage(pages[firstPage])),
                                  Expanded(
                                    child: firstPage + 1 < pages.length
                                        ? _pageImage(pages[firstPage + 1])
                                        : const SizedBox.shrink(),
                                  ),
                                ],
                        )
                      : _pageImage(pages[firstPage]);
                  if (!flip) return pageContent;
                  final controller = _pageController!;
                  return AnimatedBuilder(
                    animation: controller,
                    child: pageContent,
                    builder: (context, child) {
                      final page = controller.hasClients && controller.page != null
                          ? controller.page!
                          : startingItem.toDouble();
                      final delta = (index - page).clamp(-1.0, 1.0);
                      final angle = delta * 1.57079632679;
                      final isTurning = delta.abs() < 1;
                      return Stack(
                        fit: StackFit.expand,
                        children: [
                          Transform(
                            alignment: delta >= 0 ? Alignment.centerLeft : Alignment.centerRight,
                            transform: Matrix4.identity()
                              ..setEntry(3, 2, 0.0012)
                              ..rotateY(angle),
                            child: child,
                          ),
                          if (isTurning)
                            IgnorePointer(
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    begin: delta >= 0 ? Alignment.centerLeft : Alignment.centerRight,
                                    end: delta >= 0 ? Alignment.centerRight : Alignment.centerLeft,
                                    colors: [
                                      Colors.black.withOpacity(0.22 * (1 - delta.abs())),
                                      Colors.transparent,
                                      Colors.white.withOpacity(0.07 * (1 - delta.abs())),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                        ],
                      );
                    },
                  );
                },
              ),
              Positioned(
                bottom: 14,
                left: 0,
                right: 0,
                child: Center(
                  child: LiquidGlass(
                    radius: 22,
                    blur: 18,
                    opacity: .84,
                    borderOpacity: .14,
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                    child: Text(
                      '${_currentPage + 1}${spread && _currentPage + 1 < pages.length ? '–${(_currentPage + 2).clamp(1, pages.length)}' : ''} / ${pages.length}${_hasRestoredProgress ? ' · Resumed' : ''}',
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
