import 'package:flutter/material.dart';

import '../data/suwayomi_api.dart';

class MangaReaderPage extends StatefulWidget {
  const MangaReaderPage({
    super.key,
    required this.api,
    required this.serverUrl,
    required this.chapter,
  });

  final SuwayomiApi api;
  final String serverUrl;
  final MangaChapter chapter;

  @override
  State<MangaReaderPage> createState() => _MangaReaderPageState();
}

class _MangaReaderPageState extends State<MangaReaderPage> {
  late final Future<List<String>> _pages;
  bool _vertical = true;
  int _currentPage = 0;

  @override
  void initState() {
    super.initState();
    _pages = widget.api.fetchChapterPages(widget.serverUrl, widget.chapter.id);
  }

  String _pageUrl(String path) {
    if (path.startsWith('http://') || path.startsWith('https://')) return path;
    final base = widget.serverUrl.replaceAll(RegExp(r'/+$'), '');
    return '$base${path.startsWith('/') ? '' : '/'}$path';
  }

  Widget _pageImage(String path) => InteractiveViewer(
    minScale: 1,
    maxScale: 4,
    child: Center(
      child: Image.network(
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
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF100D18),
      appBar: AppBar(
        backgroundColor: const Color(0xFF191522),
        title: Text(widget.chapter.name, maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [
          IconButton(
            tooltip: _vertical ? 'Switch to paged reading' : 'Switch to vertical reading',
            onPressed: () => setState(() => _vertical = !_vertical),
            icon: Icon(_vertical ? Icons.view_carousel_outlined : Icons.view_day_outlined),
          ),
        ],
      ),
      body: FutureBuilder<List<String>>(
        future: _pages,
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
          final pages = snapshot.data ?? const <String>[];
          if (pages.isEmpty) {
            return const Center(child: Text('No pages were returned for this chapter.'));
          }
          if (_vertical) {
            return ListView.builder(
              itemCount: pages.length,
              itemBuilder: (context, index) => _pageImage(pages[index]),
            );
          }
          return Stack(
            children: [
              PageView.builder(
                itemCount: pages.length,
                onPageChanged: (index) => setState(() => _currentPage = index),
                itemBuilder: (context, index) => _pageImage(pages[index]),
              ),
              Positioned(
                bottom: 14,
                left: 0,
                right: 0,
                child: Center(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: const Color(0xDD191522),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                      child: Text('${_currentPage + 1} / ${pages.length}', style: const TextStyle(fontSize: 12)),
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
