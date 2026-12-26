import 'dart:io';
import 'package:flutter/material.dart';

/// Minimal offline reader for previously downloaded chapters whose old source
/// metadata is no longer available.
class OfflineReaderPage extends StatefulWidget {
  const OfflineReaderPage({super.key, required this.title, required this.chapterName, required this.pages});
  final String title;
  final String chapterName;
  final List<String> pages;
  @override
  State<OfflineReaderPage> createState() => _OfflineReaderPageState();
}

class _OfflineReaderPageState extends State<OfflineReaderPage> {
  late final PageController _controller = PageController();
  int _index = 0;
  @override
  void dispose() { _controller.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.black,
    appBar: AppBar(backgroundColor: Colors.black, title: Text(widget.title + ' · ' + widget.chapterName, maxLines: 1, overflow: TextOverflow.ellipsis)),
    body: Stack(children: [
      PageView.builder(
        controller: _controller,
        itemCount: widget.pages.length,
        onPageChanged: (value) => setState(() => _index = value),
        itemBuilder: (context, index) => InteractiveViewer(
          minScale: 1, maxScale: 4,
          child: Center(child: Image.file(
            File(widget.pages[index]),
            fit: BoxFit.contain,
            errorBuilder: (_, __, ___) => const Text('Downloaded page is unavailable.', style: TextStyle(color: Colors.white)),
          )),
        ),
      ),
      if (widget.pages.isNotEmpty) Positioned(
        right: 14, bottom: 14,
        child: DecoratedBox(
          decoration: BoxDecoration(color: Colors.black87, borderRadius: BorderRadius.circular(18)),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            child: Text((_index + 1).toString() + ' / ' + widget.pages.length.toString(), style: const TextStyle(color: Colors.white)),
          ),
        ),
      ),
    ]),
  );
}
