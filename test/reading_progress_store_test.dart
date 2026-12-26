import 'package:flutter_test/flutter_test.dart';
import 'package:manga_kan/data/reading_progress_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('ReadingProgressStore', () {
    late SharedPreferences preferences;
    late ReadingProgressStore store;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      preferences = await SharedPreferences.getInstance();
      store = ReadingProgressStore(preferences);
    });

    test('persists reader layout preferences', () async {
      expect(store.pageFlipEnabled, isNull);
      expect(store.twoPageSpreadEnabled, isNull);
      expect(store.rightToLeftEnabled, isNull);

      await store.setPageFlipEnabled(false);
      await store.setTwoPageSpreadEnabled(true);
      await store.setRightToLeftEnabled(true);

      expect(store.pageFlipEnabled, isFalse);
      expect(store.twoPageSpreadEnabled, isTrue);
      expect(store.rightToLeftEnabled, isTrue);
    });

    test('persists and restores progress for a chapter', () async {
      await store.save(
        serverUrl: 'http://server:4567/',
        chapterId: 42,
        chapterName: 'Chapter 7',
        mangaTitle: 'Moonlit Archive',
        pageIndex: 12,
        pageCount: 30,
      );

      final restored = ReadingProgressStore(preferences).get('http://server:4567', 42);
      expect(restored, isNotNull);
      expect(restored!.pageIndex, 12);
      expect(restored.chapterName, 'Chapter 7');
      expect(restored.mangaTitle, 'Moonlit Archive');
    });

    test('updates rather than duplicates a chapter progress record', () async {
      for (final page in [3, 8]) {
        await store.save(
          serverUrl: 'http://server',
          chapterId: 42,
          chapterName: 'Chapter 7',
          mangaTitle: 'Moonlit Archive',
          pageIndex: page,
          pageCount: 30,
        );
      }
      expect(store.loadAll(), hasLength(1));
      expect(store.get('http://server/', 42)!.pageIndex, 8);
    });

    test('keeps progress isolated by server and clamps page index', () async {
      await store.save(
        serverUrl: 'http://one',
        chapterId: 42,
        chapterName: 'Chapter 7',
        mangaTitle: 'Moonlit Archive',
        pageIndex: 99,
        pageCount: 10,
      );
      expect(store.get('http://one', 42)!.pageIndex, 9);
      expect(store.get('http://two', 42), isNull);
    });

    test('reading history keeps one latest chapter per manga and source', () async {
      await store.saveForSource(
        sourceId: 'mangadex', mangaId: 'manga-a', chapterId: 'chapter-1',
        chapterName: 'Chapter 1', mangaTitle: 'Moonlit Archive',
        pageIndex: 2, pageCount: 20,
      );
      await store.saveForSource(
        sourceId: 'mangadex', mangaId: 'manga-a', chapterId: 'chapter-2',
        chapterName: 'Chapter 2', mangaTitle: 'Moonlit Archive',
        pageIndex: 4, pageCount: 20,
      );
      await store.saveForSource(
        sourceId: 'mangadex', mangaId: 'manga-b', chapterId: 'chapter-1',
        chapterName: 'Chapter 1', mangaTitle: 'Another Story',
        pageIndex: 0, pageCount: 18,
      );

      final history = store.loadRecentManga();
      expect(history, hasLength(2));
      expect(history.map((item) => item.mangaId), containsAll(['manga-a', 'manga-b']));
      expect(history.first.mangaId, 'manga-b');
      expect(history.last.sourceChapterId, 'chapter-2');
    });

    test('removes a chapter progress record', () async {
      await store.save(
        serverUrl: 'http://server',
        chapterId: 42,
        chapterName: 'Chapter 7',
        mangaTitle: 'Moonlit Archive',
        pageIndex: 2,
        pageCount: 10,
      );
      await store.remove('http://server/', 42);
      expect(store.get('http://server', 42), isNull);
    });
  });
}
