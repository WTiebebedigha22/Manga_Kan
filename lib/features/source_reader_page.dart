import 'dart:io';
import 'package:flutter/material.dart';
import '../data/chapter_download_store.dart';
import '../data/reading_progress_store.dart';
import '../sources/models/source_models.dart';
import '../sources/source_adapter.dart';

class SourceReaderPage extends StatefulWidget {
  const SourceReaderPage({super.key, required this.source, required this.chapter, required this.mangaId, required this.mangaTitle, required this.progressStore, this.downloadStore});
  final SourceAdapter source;
  final ChapterInfo chapter;
  final String mangaId;
  final String mangaTitle;
  final ReadingProgressStore progressStore;
  final ChapterDownloadStore? downloadStore;
  @override
  State<SourceReaderPage> createState() => _SourceReaderPageState();
}

class _SourceReaderPageState extends State<SourceReaderPage> {
  late final Future<List<PageImage>> _pages = _loadPages();
  int _index = 0;
  PageController? _controller;
  bool _saving = false;
  bool _downloading = false;

  Future<List<PageImage>> _loadPages() async {
    final saved = widget.downloadStore?.getForSource(sourceId: widget.source.id, mangaId: widget.mangaId, chapterId: widget.chapter.id);
    if (saved != null && saved.isComplete) {
      final pages = saved.pages.asMap().entries
          .map((entry) => PageImage(url: Uri.file(entry.value), index: entry.key))
          .toList(growable: false);
      final progress = widget.progressStore.getForSource(
        sourceId: widget.source.id,
        mangaId: widget.mangaId,
        chapterId: widget.chapter.id,
      );
      _index = progress?.pageIndex ?? 0;
      // Record a title as soon as the reader opens, even if the reader never
      // swipes away from the first page.
      await _saveProgress(_index.clamp(0, pages.length - 1).toInt(), pages.length);
      return pages;
    }
    final pages = await widget.source.getPages(widget.chapter.id);
    final progress = widget.progressStore.getForSource(sourceId: widget.source.id, mangaId: widget.mangaId, chapterId: widget.chapter.id);
    _index = progress?.pageIndex ?? 0;
    if (pages.isNotEmpty) {
      await _saveProgress(_index.clamp(0, pages.length - 1).toInt(), pages.length);
    }
    return pages;
  }

  Future<void> _saveProgress(int page, int count) async {
    if (_saving || count == 0) return;
    _saving = true;
    try {
      await widget.progressStore.saveForSource(sourceId: widget.source.id, mangaId: widget.mangaId, chapterId: widget.chapter.id, chapterName: widget.chapter.name, mangaTitle: widget.mangaTitle, pageIndex: page, pageCount: count);
    } finally { _saving = false; }
  }

  Future<void> _download(List<PageImage> pages) async {
    final store = widget.downloadStore;
    if (store == null || _downloading) return;
    setState(() => _downloading = true);
    try {
      await store.downloadSourceChapter(sourceId: widget.source.id, mangaId: widget.mangaId, chapterId: widget.chapter.id, chapterName: widget.chapter.name, mangaTitle: widget.mangaTitle, pageImages: pages);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Chapter downloaded for offline reading.')));
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Download failed: ' + error.toString())));
    } finally { if (mounted) setState(() => _downloading = false); }
  }

  Widget _image(PageImage page) {
    final isFile = page.url.scheme == 'file';
    final image = isFile
      ? Image.file(File(page.url.toFilePath()), fit: BoxFit.contain, width: double.infinity)
      : Image.network(page.url.toString(), headers: page.headers, fit: BoxFit.contain, width: double.infinity,
          loadingBuilder: (context, child, progress) {
            if (progress == null) return child;
            final total = progress.expectedTotalBytes;
            return Center(child: CircularProgressIndicator(value: total == null ? null : progress.cumulativeBytesLoaded / total));
          },
          errorBuilder: (_, __, ___) => const Center(child: Text('This page could not be loaded.', style: TextStyle(color: Colors.white))));
    return InteractiveViewer(minScale: 1, maxScale: 4, child: Center(child: image));
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.black,
    appBar: AppBar(
      backgroundColor: Colors.black,
      title: Text(widget.chapter.name, maxLines: 1, overflow: TextOverflow.ellipsis),
      actions: [FutureBuilder<List<PageImage>>(future: _pages, builder: (context, snapshot) => IconButton(
        tooltip: 'Download chapter',
        onPressed: snapshot.hasData && !_downloading ? () => _download(snapshot.data!) : null,
        icon: _downloading ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.download_outlined),
      ))],
    ),
    body: FutureBuilder<List<PageImage>>(
      future: _pages,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
        if (snapshot.hasError) return Center(child: Padding(padding: const EdgeInsets.all(24), child: Text('Could not load chapter pages.\n' + snapshot.error.toString(), style: const TextStyle(color: Colors.white), textAlign: TextAlign.center)));
        final pages = snapshot.data ?? const <PageImage>[];
        if (pages.isEmpty) return const Center(child: Text('No pages available.', style: TextStyle(color: Colors.white)));
        return Stack(children: [
          PageView.builder(
            controller: _controller ??= PageController(initialPage: _index.clamp(0, pages.length - 1)),
            itemCount: pages.length,
            onPageChanged: (index) { setState(() => _index = index); _saveProgress(index, pages.length); },
            itemBuilder: (context, index) => _image(pages[index]),
          ),
          Positioned(right: 14, bottom: 14, child: DecoratedBox(
            decoration: BoxDecoration(color: Colors.black87, borderRadius: BorderRadius.circular(18)),
            child: Padding(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7), child: Text((_index + 1).toString() + ' / ' + pages.length.toString(), style: const TextStyle(color: Colors.white))),
          )),
        ]);
      },
    ),
  );
}
