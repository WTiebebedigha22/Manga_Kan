import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../data/chapter_download_store.dart';
import '../data/reading_progress_store.dart';
import '../sources/models/source_models.dart';
import '../sources/source_adapter.dart';
import 'source_reader_page.dart';

class SourceMangaDetailsPage extends StatefulWidget {
  const SourceMangaDetailsPage({super.key, required this.source, required this.manga, this.saved = false, this.onSave});
  final SourceAdapter source;
  final MangaCard manga;
  final bool saved;
  final VoidCallback? onSave;
  @override
  State<SourceMangaDetailsPage> createState() => _SourceMangaDetailsPageState();
}

class _SourceMangaDetailsPageState extends State<SourceMangaDetailsPage> {
  late final Future<MangaDetails> _details = _loadDetails();

  Future<MangaDetails> _loadDetails() async {
    final details = await widget.source.getDetails(widget.manga.id);
    if (details.chapters.isNotEmpty) return details;
    final chapters = await widget.source.getChapters(widget.manga.id);
    return MangaDetails(
      manga: details.manga,
      alternativeTitles: details.alternativeTitles,
      synopsis: details.synopsis,
      tags: details.tags,
      status: details.status,
      author: details.author,
      artist: details.artist,
      chapters: chapters,
    );
  }
  String? _language;
  bool _saved = false;

  @override
  void initState() { super.initState(); _saved = widget.saved; }

  Future<void> _openReader(ChapterInfo chapter, MangaDetails details) async {
    final preferences = await SharedPreferences.getInstance();
    if (!mounted) return;
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => SourceReaderPage(
      source: widget.source, chapter: chapter, mangaId: widget.manga.id,
      mangaTitle: details.manga.title,
      progressStore: ReadingProgressStore(preferences),
      downloadStore: ChapterDownloadStore(preferences),
    )));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Manga details'), actions: [
      IconButton(tooltip: _saved ? 'Remove from library' : 'Add to library',
        onPressed: widget.onSave == null ? null : () { widget.onSave!(); setState(() => _saved = !_saved); },
        icon: Icon(_saved ? Icons.bookmark : Icons.bookmark_add_outlined)),
    ]),
    body: FutureBuilder<MangaDetails>(
      future: _details,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
        if (snapshot.hasError) return Center(child: Padding(padding: const EdgeInsets.all(24), child: Text('Could not load manga details.\n' + snapshot.error.toString(), textAlign: TextAlign.center)));
        final details = snapshot.data!;
        final languages = details.chapters.map((chapter) => chapter.language).whereType<String>().where((value) => value.isNotEmpty).toSet().toList()..sort();
        final selected = _language ?? (languages.contains('en') ? 'en' : (languages.isEmpty ? null : languages.first));
        final chapters = details.chapters.where((chapter) => selected == null || chapter.language == selected).toList(growable: false);
        return ListView(padding: const EdgeInsets.all(18), children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (details.manga.coverUrl != null) ClipRRect(borderRadius: BorderRadius.circular(10), child: Image.network(details.manga.coverUrl.toString(), width: 116, height: 164, fit: BoxFit.cover)),
            const SizedBox(width: 14),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(details.manga.title, style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 6),
              Text(details.status ?? details.manga.status ?? 'Unknown status'),
              if (details.author != null) Text('Author: ' + details.author!),
              if (details.artist != null) Text('Artist: ' + details.artist!),
              Text('Source: ' + widget.source.name + ' · ' + widget.source.language),
            ])),
          ]),
          const SizedBox(height: 14),
          if ((details.synopsis ?? details.manga.description)?.isNotEmpty == true) Text(details.synopsis ?? details.manga.description!),
          const SizedBox(height: 12),
          Wrap(spacing: 6, runSpacing: 4, children: (details.tags.isEmpty ? details.manga.tags : details.tags).map((tag) => Chip(label: Text(tag, style: const TextStyle(fontSize: 11)))).toList()),
          const SizedBox(height: 18),
          Row(children: [
            Expanded(child: Text('Chapters (' + chapters.length.toString() + ')', style: Theme.of(context).textTheme.titleMedium)),
            if (languages.isNotEmpty) DropdownButton<String>(
              value: selected,
              items: languages.map((language) => DropdownMenuItem(value: language, child: Text(language.toUpperCase()))).toList(),
              onChanged: (value) => setState(() => _language = value),
            ),
          ]),
          if (chapters.isEmpty) const Padding(padding: EdgeInsets.all(18), child: Text('No chapters are available for this language.')),
          ...chapters.map((chapter) => ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.menu_book_outlined),
            title: Text(chapter.name),
            subtitle: Text([
              if (chapter.number != null) 'Chapter ' + chapter.number!,
              if (chapter.language != null) chapter.language!.toUpperCase(),
              if (chapter.scanlator != null) chapter.scanlator!,
            ].join(' · ')),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => _openReader(chapter, details),
          )),
        ]);
      },
    ),
  );
}
