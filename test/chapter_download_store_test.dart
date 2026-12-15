import 'package:flutter_test/flutter_test.dart';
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
}
