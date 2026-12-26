import '../data/manga_source.dart' as legacy;
import '../data/sources/mangadex_source.dart';
import 'models/source_models.dart';
import 'source_adapter.dart';

/// Bridges the existing, tested MangaDex REST implementation into the
/// unified SourceAdapter contract without changing its network behavior.
class MangaDexSourceAdapter implements SourceAdapter {
  MangaDexSourceAdapter({String languageCode = 'en', MangaDexSource? source})
      : _source = source ?? MangaDexSource(languageCode: languageCode);

  final MangaDexSource _source;

  @override
  String get id => _source.id;
  @override
  String get name => _source.name;
  @override
  String get language => _source.language;
  @override
  bool get supportsLatest => true;

  MangaCard _card(legacy.DirectManga item) => MangaCard(
    sourceId: id,
    id: item.id,
    title: item.title,
    coverUrl: item.coverUrl,
    author: item.author,
    description: item.description,
    status: item.status,
    tags: item.tags,
    language: language,
  );

  ChapterInfo _chapter(legacy.DirectChapter item, String mangaId) => ChapterInfo(
    sourceId: id,
    mangaId: mangaId,
    id: item.id,
    name: item.name,
    number: item.number,
    language: item.language,
    scanlator: item.scanlator,
    publishedAt: item.publishedAt,
  );

  @override
  Future<SourcePage> getPopular({int page = 1}) async {
    final result = await _source.popular(page: page);
    return SourcePage(items: result.items.map(_card).toList(growable: false), hasNextPage: result.hasNextPage);
  }

  @override
  Future<SourcePage> getLatest({int page = 1}) async {
    final result = await _source.latest(page: page);
    return SourcePage(items: result.items.map(_card).toList(growable: false), hasNextPage: result.hasNextPage);
  }

  @override
  Future<SourcePage> search(String query, {int page = 1}) async {
    final result = await _source.search(query, page: page);
    return SourcePage(items: result.items.map(_card).toList(growable: false), hasNextPage: result.hasNextPage);
  }

  @override
  Future<MangaDetails> getDetails(String mangaId) async {
    final result = await _source.details(mangaId);
    final chapters = result.chapters.map((item) => _chapter(item, mangaId)).toList(growable: false);
    return MangaDetails(
      manga: _card(result.manga),
      synopsis: result.manga.description,
      tags: result.manga.tags,
      status: result.manga.status,
      author: result.manga.author,
      chapters: chapters,
    );
  }

  @override
  Future<List<ChapterInfo>> getChapters(String mangaId, {String? language, int page = 1}) async {
    final result = await _source.chapters(mangaId, page: page);
    return result.where((item) => language == null || item.language == language)
        .map((item) => _chapter(item, mangaId)).toList(growable: false);
  }

  @override
  Future<List<PageImage>> getPages(String chapterId) async {
    final urls = await _source.pages(chapterId);
    return urls.indexed.map((entry) => PageImage(
      url: entry.$2,
      index: entry.$1,
      headers: const {'User-Agent': 'Manga_kan/0.1.0 (https://github.com/WTiebebedigha22/Manga_Kan)'},
    )).toList(growable: false);
  }

  void close() => _source.close();
}
