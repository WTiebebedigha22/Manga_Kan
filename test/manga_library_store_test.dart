import 'package:flutter_test/flutter_test.dart';
import 'package:manga_kan/data/manga_library_store.dart';
import 'package:manga_kan/data/suwayomi_api.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('MangaLibraryStore', () {
    late SharedPreferences preferences;
    late MangaLibraryStore store;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      preferences = await SharedPreferences.getInstance();
      store = MangaLibraryStore(preferences);
    });

    test('persists saved manga and restores it from preferences', () async {
      const manga = SourceManga(
        id: 11,
        title: 'Moonlit Archive',
        author: 'A. Writer',
        description: 'A fantasy story',
        genres: ['Fantasy', 'Adventure'],
      );
      await store.save(SavedManga.fromManga(manga, 'http://localhost:4567'));

      final restored = MangaLibraryStore(preferences).load();
      expect(restored, hasLength(1));
      expect(restored.single.title, 'Moonlit Archive');
      expect(restored.single.serverUrl, 'http://localhost:4567');
      expect(restored.single.genres, ['Fantasy', 'Adventure']);
    });

    test('updates an existing saved title rather than duplicating it', () async {
      const first = SavedManga(id: 11, title: 'Old title', serverUrl: 'http://server');
      const revised = SavedManga(id: 11, title: 'New title', serverUrl: 'http://server');
      await store.save(first);
      await store.save(revised);

      expect(store.load(), hasLength(1));
      expect(store.load().single.title, 'New title');
    });


    test('keeps identical provider IDs separate across native sources', () async {
      const dex = SavedManga(
        id: 99, title: 'MangaDex title', serverUrl: 'mangadex://',
        sourceId: 'mangadex', sourceMangaId: 'same-id',
      );
      const other = SavedManga(
        id: 99, title: 'Other source title', serverUrl: 'other://',
        sourceId: 'other-source', sourceMangaId: 'same-id',
      );
      await store.save(dex);
      await store.save(other);

      expect(store.load(), hasLength(2));
      await store.remove(dex);
      expect(store.load(), hasLength(1));
      expect(store.load().single.sourceId, 'other-source');
    });

    test('reads old library records without native source metadata', () async {
      await preferences.setString(MangaLibraryStore.storageKey,
          '[{"id":7,"title":"Legacy title","serverUrl":"http://old-server"}]');

      final restored = store.load();
      expect(restored, hasLength(1));
      expect(restored.single.title, 'Legacy title');
      expect(restored.single.sourceId, isNull);
      expect(restored.single.sourceMangaId, isNull);
    });

    test('removes only the matching server copy', () async {
      const local = SavedManga(id: 11, title: 'Title', serverUrl: 'http://one');
      const remote = SavedManga(id: 11, title: 'Title', serverUrl: 'http://two');
      await store.save(local);
      await store.save(remote);
      await store.remove(local);

      expect(store.load(), hasLength(1));
      expect(store.load().single.serverUrl, 'http://two');
    });
  });
}
