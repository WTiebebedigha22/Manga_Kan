import 'extension_platform.dart';
import 'models/source_models.dart';
import 'source_adapter.dart';

/// One enabled source exported by an installed, trusted Mihon extension.
class ExtensionSourceAdapter implements SourceAdapter {
  ExtensionSourceAdapter({required this.id, required this.name, required this.language, required this.platform, this.supportsLatest = true});
  @override final String id;
  @override final String name;
  @override final String language;
  @override final bool supportsLatest;
  final ExtensionPlatform platform;

  @override
  Future<SourcePage> getPopular({int page = 1}) async {
    final items = await platform.fetchMangaList('getPopular', sourceId: id, page: page);
    return SourcePage(items: items, hasNextPage: items.isNotEmpty);
  }

  @override
  Future<SourcePage> getLatest({int page = 1}) async {
    if (!supportsLatest) return const SourcePage(items: [], hasNextPage: false);
    final items = await platform.fetchMangaList('getLatest', sourceId: id, page: page);
    return SourcePage(items: items, hasNextPage: items.isNotEmpty);
  }

  @override
  Future<SourcePage> search(String query, {int page = 1}) async {
    final items = await platform.fetchMangaList('search', sourceId: id, page: page, query: query);
    return SourcePage(items: items, hasNextPage: items.isNotEmpty);
  }
  @override
  Future<MangaDetails> getDetails(String mangaId) => platform.getDetails(id, mangaId);
  @override
  Future<List<ChapterInfo>> getChapters(String mangaId, {String? language, int page = 1}) => platform.getChapters(id, mangaId, language: language, page: page);
  @override
  Future<List<PageImage>> getPages(String chapterId) => platform.getPages(id, chapterId);
}
