import 'extension_platform.dart';
import 'extension_source_adapter.dart';
import 'models/source_models.dart';
import 'source_adapter.dart';

/// Unified registry for native Dart adapters and Android extension adapters.
class SourceRegistry {
  SourceRegistry({Iterable<SourceAdapter> adapters = const [], ExtensionPlatform? extensionPlatform})
      : _extensionPlatform = extensionPlatform ?? MethodChannelExtensionPlatform() {
    for (final adapter in adapters) {
      register(adapter);
    }
  }

  final ExtensionPlatform _extensionPlatform;
  final Map<String, SourceAdapter> _adapters = {};
  List<ExtensionDescriptor> _extensions = const [];
  final Set<String> _extensionSourceIds = {};

  List<SourceAdapter> get all => List.unmodifiable(_adapters.values);
  List<SourceAdapter> get enabled => all;
  List<ExtensionDescriptor> get extensions => List.unmodifiable(_extensions);
  SourceAdapter? operator [](String id) => _adapters[id];

  void register(SourceAdapter adapter) {
    final key = adapter.id.trim();
    if (key.isEmpty) throw ArgumentError.value(adapter.id, 'adapter.id');
    _adapters[key] = adapter;
  }

  bool unregister(String id) => _adapters.remove(id) != null;

  Future<void> trustExtensionFingerprint(String fingerprint) =>
      _extensionPlatform.trustExtension(fingerprint);

  Future<Map<String, Object?>> installExtension({
    required String url,
    required String packageName,
    required String expectedSigningFingerprint,
  }) => _extensionPlatform.installExtension(
        url: url,
        packageName: packageName,
        expectedSigningFingerprint: expectedSigningFingerprint,
      );

  /// Catalogue-only and untrusted entries are deliberately not registered.
  Future<void> refreshExtensions() async {
    for (final id in _extensionSourceIds) {
      _adapters.remove(id);
    }
    _extensionSourceIds.clear();
    _extensions = await _extensionPlatform.getInstalledExtensions();
    for (final extension in _extensions.where((item) => item.status == 'enabled')) {
      for (final sourceId in extension.sourceIds) {
        if (_adapters.containsKey(sourceId)) continue;
        _adapters[sourceId] = ExtensionSourceAdapter(id: sourceId, name: extension.name, language: extension.language, platform: _extensionPlatform);
        _extensionSourceIds.add(sourceId);
      }
    }
  }

  Future<AggregatedSourceResult<MangaCard>> searchAll(String query, {int page = 1}) =>
      _aggregate((source) => source.search(query, page: page));
  Future<AggregatedSourceResult<MangaCard>> popularAll({int page = 1}) =>
      _aggregate((source) => source.getPopular(page: page));
  Future<AggregatedSourceResult<MangaCard>> latestAll({int page = 1}) =>
      _aggregate((source) => source.getLatest(page: page));

  Future<AggregatedSourceResult<MangaCard>> _aggregate(Future<SourcePage> Function(SourceAdapter source) request) async {
    final results = await Future.wait(enabled.map((source) async {
      try {
        return (source.id, await request(source), null as Object?);
      } catch (error) {
        return (source.id, null as SourcePage?, error);
      }
    }));
    final items = <MangaCard>[];
    final failures = <SourceFailure>[];
    for (final result in results) {
      if (result.$2 != null) {
        items.addAll(result.$2!.items);
      } else if (result.$3 != null) {
        failures.add(SourceFailure(sourceId: result.$1, error: result.$3!));
      }
    }
    return AggregatedSourceResult(items: List.unmodifiable(items), failures: List.unmodifiable(failures));
  }
}
