import 'models/source_models.dart';

/// The platform-neutral contract consumed by all Manga_kan features.
abstract interface class SourceAdapter {
  String get id;
  String get name;
  String get language;
  bool get supportsLatest;

  Future<SourcePage> getPopular({int page = 1});
  Future<SourcePage> getLatest({int page = 1});
  Future<SourcePage> search(String query, {int page = 1});
  Future<MangaDetails> getDetails(String mangaId);
  Future<List<ChapterInfo>> getChapters(String mangaId, {String? language, int page = 1});
  Future<List<PageImage>> getPages(String chapterId);
}
