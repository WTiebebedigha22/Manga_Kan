import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:manga_kan/sources/extension_platform.dart';
import 'package:manga_kan/sources/models/source_models.dart';
import 'package:manga_kan/sources/source_adapter.dart';
import 'package:manga_kan/sources/source_registry.dart';

class FakePlatform implements ExtensionPlatform {
  FakePlatform({this.extensions = const []});
  final List<ExtensionDescriptor> extensions;
  @override Future<List<ExtensionDescriptor>> getInstalledExtensions() async => extensions;
  @override Future<Map<String, Object?>> getExtensionDiagnostics() async => const {};
  @override Future<void> trustExtension(String fingerprint) async {}
  @override Future<Map<String, Object?>> installExtension({required String url, required String packageName, required String expectedSigningFingerprint}) async => const {};
  @override Future<List<MangaCard>> fetchMangaList(String method, {required String sourceId, required int page, String? query}) async => const [];
  @override Future<MangaDetails> getDetails(String sourceId, String mangaId) async => throw UnimplementedError();
  @override Future<List<ChapterInfo>> getChapters(String sourceId, String mangaId, {String? language, int page = 1}) async => const [];
  @override Future<List<PageImage>> getPages(String sourceId, String chapterId) async => const [];
}

class FakeAdapter implements SourceAdapter {
  FakeAdapter(this.id, {this.fail = false});
  @override final String id;
  final bool fail;
  @override String get name => id;
  @override String get language => 'en';
  @override bool get supportsLatest => true;
  Future<SourcePage> result() async {
    if (fail) throw StateError('source unavailable');
    return SourcePage(items: [MangaCard(sourceId: id, id: '1', title: id)], hasNextPage: false);
  }
  @override Future<SourcePage> getPopular({int page = 1}) => result();
  @override Future<SourcePage> getLatest({int page = 1}) => result();
  @override Future<SourcePage> search(String query, {int page = 1}) => result();
  @override Future<MangaDetails> getDetails(String mangaId) async => throw UnimplementedError();
  @override Future<List<ChapterInfo>> getChapters(String mangaId, {String? language, int page = 1}) async => const [];
  @override Future<List<PageImage>> getPages(String chapterId) async => const [];
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));
  test('aggregates results while isolating source errors', () async {
    final registry = SourceRegistry(adapters: [FakeAdapter('healthy'), FakeAdapter('offline', fail: true)], extensionPlatform: FakePlatform());
    final result = await registry.searchAll('query');
    expect(result.items.single.sourceId, 'healthy');
    expect(result.failures.single.sourceId, 'offline');
  });

  test('aggregates only the selected source IDs', () async {
    final registry = SourceRegistry(
      adapters: [FakeAdapter('english'), FakeAdapter('japanese')],
      extensionPlatform: FakePlatform(),
    );
    final result = await registry.popularAll(sourceIds: {'japanese'});
    expect(result.items.map((item) => item.sourceId), ['japanese']);
    expect(result.failures, isEmpty);
  });

  test('does not expose extension catalogue entries as executable sources', () async {
    final platform = FakePlatform(extensions: const [
      ExtensionDescriptor(
        packageName: 'eu.kanade.tachiyomi.extension.en.example',
        name: 'Example',
        version: '1.0',
        status: 'incompatible',
        sourceIds: ['example-source'],
      ),
    ]);
    final registry = SourceRegistry(extensionPlatform: platform);
    await registry.refreshExtensions();
    expect(registry.extensions.single.status, 'incompatible');
    expect(registry.all, isEmpty);
  });

  test('persists and restores the selected default source', () async {
    SharedPreferences.setMockInitialValues({});
    final registry = SourceRegistry(
      adapters: [FakeAdapter('mangadex'), FakeAdapter('alternate')],
      extensionPlatform: FakePlatform(),
    );
    await registry.restoreDefaultSource();
    expect(registry.defaultSourceId, 'mangadex');

    expect(await registry.setDefaultSource('alternate'), isTrue);
    final nextLaunch = SourceRegistry(
      adapters: [FakeAdapter('mangadex'), FakeAdapter('alternate')],
      extensionPlatform: FakePlatform(),
    );
    await nextLaunch.restoreDefaultSource();
    expect(nextLaunch.defaultSourceId, 'alternate');
    expect((await nextLaunch.popularDefault()).items.single.sourceId, 'alternate');
  });

  test('falls back when the saved source is no longer registered', () async {
    SharedPreferences.setMockInitialValues({'manga_kan.default_source_id': 'removed-source'});
    final registry = SourceRegistry(
      adapters: [FakeAdapter('mangadex')],
      extensionPlatform: FakePlatform(),
    );
    await registry.restoreDefaultSource();
    expect(registry.defaultSourceId, 'mangadex');
    expect((await registry.searchDefault('title')).items.single.sourceId, 'mangadex');
  });

  test('page image retains anti-hotlink headers', () {
    final page = PageImage.fromMap({'url': 'https://example.org/p.jpg', 'headers': {'Referer': 'https://example.org/', 'User-Agent': 'Manga_kan'}});
    expect(page.headers['Referer'], 'https://example.org/');
    expect(page.headers['User-Agent'], 'Manga_kan');
  });
}