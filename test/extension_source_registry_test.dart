import 'package:flutter_test/flutter_test.dart';
import 'package:manga_kan/data/extension_source_registry.dart';
import 'package:manga_kan/data/manga_source.dart';
import 'package:manga_kan/domain/manga_models.dart';

class _FakeSource implements MangaSourceAdapter {
  @override
  String get id => 'fake';
  @override
  String get name => 'Fake';
  @override
  String get language => 'en';
  @override
  Uri get baseUri => Uri.https('example.org', '/');
  @override
  Future<SourcePage> popular({int page = 1}) async =>
      const SourcePage(items: [], hasNextPage: false);
  @override
  Future<SourcePage> search(String query, {int page = 1}) async =>
      const SourcePage(items: [], hasNextPage: false);
  @override
  Future<DirectMangaDetails> details(String mangaId) async =>
      throw UnimplementedError();
  @override
  Future<List<DirectChapter>> chapters(String mangaId, {int page = 1}) async =>
      const [];
  @override
  Future<List<Uri>> pages(String chapterId) async => const [];
}

void main() {
  test('registers native adapters by stable int64 source ID', () {
    final registry = ExtensionSourceRegistry();
    final adapter = _FakeSource();
    final source = RegisteredMangaSource(
      sourceId: 9124545289113350724,
      name: 'Example',
      language: 'en',
      baseUrl: adapter.baseUri,
      adapter: adapter,
    );

    registry.register(source);
    expect(registry[source.sourceId], same(source));
    expect(registry.all, hasLength(1));
    expect(registry.unregister(source.sourceId), isTrue);
    expect(registry.all, isEmpty);
  });

  test('rejects invalid source IDs', () {
    final adapter = _FakeSource();
    final registry = ExtensionSourceRegistry();
    expect(
      () => registry.register(RegisteredMangaSource(
        sourceId: 0,
        name: 'Invalid',
        language: 'en',
        baseUrl: adapter.baseUri,
        adapter: adapter,
      )),
      throwsArgumentError,
    );
  });

  test('normalized manga copy preserves identity and source ID', () {
    const manga = SManga(
      id: 'manga-1',
      sourceId: 1234567890123,
      title: 'Old title',
      tags: ['action'],
    );
    final updated = manga.copyWith(title: 'New title');
    expect(updated.title, 'New title');
    expect(updated.id, manga.id);
    expect(updated.sourceId, manga.sourceId);
    expect(updated.tags, ['action']);
  });

  test('normalized chapter copy updates reading state without losing IDs', () {
    const chapter = SChapter(
      id: 'chapter-1',
      mangaId: 'manga-1',
      sourceId: 123,
      name: 'Chapter 1',
    );
    final read = chapter.copyWith(read: true);
    expect(read.read, isTrue);
    expect(read.id, chapter.id);
    expect(read.mangaId, chapter.mangaId);
    expect(read.sourceId, chapter.sourceId);
  });

  test('page model stores image and offline state', () {
    const page = Page(
      index: 0,
      imageUrl: 'https://example.org/page.jpg',
      isDownloaded: true,
    );
    expect(page.imageUrl, startsWith('https://'));
    expect(page.isDownloaded, isTrue);
  });
}
