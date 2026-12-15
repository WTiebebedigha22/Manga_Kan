import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:manga_kan/data/chapter_download_store.dart';

void main() {
  group('DownloadedChapter', () {
    test('restores persisted completed chapter metadata', () {
      final item = DownloadedChapter.fromJson({
        'serverUrl': 'http://server:4567',
        'chapterId': 18,
        'chapterName': 'Chapter 18',
        'mangaTitle': 'Moonlit Archive',
        'pages': ['/app/files/page_0001.jpg', '/app/files/page_0002.jpg'],
        'status': 'complete',
        'updatedAt': '2026-12-15T12:00:00.000Z',
      });

      expect(item.chapterId, 18);
      expect(item.mangaTitle, 'Moonlit Archive');
      expect(item.pages, hasLength(2));
      expect(item.status, 'complete');
      // Files are not present in a unit-test environment; the metadata itself
      // must not be mistaken for a verified, locally readable download.
      expect(item.isComplete, isFalse);
    });

    test('retains a failed download error and partial page list', () {
      final item = DownloadedChapter.fromJson({
        'serverUrl': 'http://server',
        'chapterId': '19',
        'chapterName': 'Chapter 19',
        'mangaTitle': 'Moonlit Archive',
        'pages': ['/missing/page_0001.jpg'],
        'status': 'failed',
        'error': 'HTTP 503',
        'updatedAt': '2026-12-15T12:00:00.000Z',
      });

      expect(item.status, 'failed');
      expect(item.error, 'HTTP 503');
      expect(item.pages, hasLength(1));
    });
  });

  group('ChapterDownloadStore recovery', () {
    test('marks persisted in-progress downloads as retryable failures', () async {
      SharedPreferences.setMockInitialValues({
        ChapterDownloadStore.storageKey: '''
          [
            {
              "serverUrl": "http://server:4567",
              "chapterId": 42,
              "chapterName": "Chapter 42",
              "mangaTitle": "Moonlit Archive",
              "pages": [],
              "status": "downloading",
              "updatedAt": "2026-12-15T12:00:00.000Z"
            }
          ]
        ''',
      });
      final preferences = await SharedPreferences.getInstance();
      final store = ChapterDownloadStore(preferences);

      final recovered = await store.recoverInterruptedDownloads();

      expect(recovered, hasLength(1));
      expect(recovered.single.status, 'failed');
      expect(recovered.single.chapterId, 42);
      expect(recovered.single.error, contains('interrupted'));
      store.close();
    });
  });

}
