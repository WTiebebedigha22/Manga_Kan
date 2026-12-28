import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'models/source_models.dart';

abstract interface class ExtensionPlatform {
  Future<List<ExtensionDescriptor>> getInstalledExtensions();
  Future<Map<String, Object?>> getExtensionDiagnostics();
  Future<void> trustExtension(String fingerprint);
  Future<Map<String, Object?>> installExtension({required String url, required String packageName, required String expectedSigningFingerprint});
  Future<List<MangaCard>> fetchMangaList(String method, {required String sourceId, required int page, String? query});
  Future<MangaDetails> getDetails(String sourceId, String mangaId);
  Future<List<ChapterInfo>> getChapters(String sourceId, String mangaId, {String? language, int page = 1});
  Future<List<PageImage>> getPages(String sourceId, String chapterId);
}

/// Android MethodChannel implementation. Other platforms report no installed APK extensions.
class MethodChannelExtensionPlatform implements ExtensionPlatform {
  MethodChannelExtensionPlatform() : _channel = const MethodChannel('app.mangakan/extensions');
  final MethodChannel _channel;
  bool get _isAndroid => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  @override
  Future<List<ExtensionDescriptor>> getInstalledExtensions() async {
    if (!_isAndroid) return const [];
    final rows = await _channel.invokeListMethod<Object?>('getInstalledExtensions') ?? const [];
    return rows.whereType<Map>().map(ExtensionDescriptor.fromMap).toList(growable: false);
  }

  @override
  Future<Map<String, Object?>> getExtensionDiagnostics() async {
    if (!_isAndroid) return const {'error': 'Android diagnostics are only available on Android.'};
    final result = await _channel.invokeMapMethod<Object?, Object?>('getExtensionDiagnostics');
    return result?.map((key, value) => MapEntry(key.toString(), value)) ?? const {};
  }

  @override
  Future<void> trustExtension(String fingerprint) async {
    _requireAndroid();
    await _channel.invokeMethod<void>('trustExtension', {'fingerprint': fingerprint});
  }

  @override
  Future<Map<String, Object?>> installExtension({required String url, required String packageName, required String expectedSigningFingerprint}) async {
    _requireAndroid();
    final result = await _channel.invokeMapMethod<Object?, Object?>('installExtension', {
      'url': url, 'packageName': packageName,
      'expectedSigningFingerprint': expectedSigningFingerprint,
    });
    return result?.map((key, value) => MapEntry(key.toString(), value)) ?? const {};
  }

  @override
  Future<List<MangaCard>> fetchMangaList(String method, {required String sourceId, required int page, String? query}) async {
    _requireAndroid();
    final rows = await _channel.invokeListMethod<Object?>(method, {'sourceId': sourceId, 'page': page, 'query': query}) ?? const [];
    return rows.whereType<Map>().map(MangaCard.fromMap).toList(growable: false);
  }

  @override
  Future<MangaDetails> getDetails(String sourceId, String mangaId) async {
    _requireAndroid();
    final map = await _channel.invokeMapMethod<Object?, Object?>('getDetails', {'sourceId': sourceId, 'mangaId': mangaId});
    if (map == null || map['manga'] is! Map) throw StateError('The extension returned invalid manga details.');
    return MangaDetails(
      manga: MangaCard.fromMap(map['manga'] as Map),
      alternativeTitles: (map['alternativeTitles'] as List<Object?>? ?? const []).map((v) => v.toString()).toList(growable: false),
      synopsis: map['synopsis']?.toString(),
      tags: (map['tags'] as List<Object?>? ?? const []).map((v) => v.toString()).toList(growable: false),
      status: map['status']?.toString(),
      author: map['author']?.toString(),
      artist: map['artist']?.toString(),
    );
  }

  @override
  Future<List<ChapterInfo>> getChapters(String sourceId, String mangaId, {String? language, int page = 1}) async {
    _requireAndroid();
    final rows = await _channel.invokeListMethod<Object?>('getChapters', {'sourceId': sourceId, 'mangaId': mangaId, 'language': language, 'page': page}) ?? const [];
    return rows.whereType<Map>().map(ChapterInfo.fromMap).toList(growable: false);
  }

  @override
  Future<List<PageImage>> getPages(String sourceId, String chapterId) async {
    _requireAndroid();
    final rows = await _channel.invokeListMethod<Object?>('getPages', {'sourceId': sourceId, 'chapterId': chapterId}) ?? const [];
    return rows.whereType<Map>().map(PageImage.fromMap).toList(growable: false);
  }

  void _requireAndroid() {
    if (!_isAndroid) throw UnsupportedError('Mihon APK extensions are supported on Android only.');
  }
}

/// Injectable no-op for unit tests and non-Android implementations.
class UnsupportedExtensionPlatform implements ExtensionPlatform {
  @override
  Future<List<ExtensionDescriptor>> getInstalledExtensions() async => const [];
  Never _unsupported() => throw UnsupportedError('Mihon APK extensions are supported on Android only.');
  @override
  Future<Map<String, Object?>> getExtensionDiagnostics() async => const {'error': 'Android diagnostics are only available on Android.'};
  @override
  Future<void> trustExtension(String fingerprint) async => _unsupported();
  @override
  Future<Map<String, Object?>> installExtension({required String url, required String packageName, required String expectedSigningFingerprint}) async => _unsupported();

  @override
  Future<List<MangaCard>> fetchMangaList(String method, {required String sourceId, required int page, String? query}) async => _unsupported();
  @override
  Future<MangaDetails> getDetails(String sourceId, String mangaId) async => _unsupported();
  @override
  Future<List<ChapterInfo>> getChapters(String sourceId, String mangaId, {String? language, int page = 1}) async => _unsupported();
  @override
  Future<List<PageImage>> getPages(String sourceId, String chapterId) async => _unsupported();
}
