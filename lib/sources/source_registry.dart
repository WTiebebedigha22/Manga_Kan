import 'declarative_source_adapter.dart';
import 'extension_platform.dart';
import 'extension_source_adapter.dart';
import 'models/source_models.dart';
import 'source_adapter.dart';
import 'package:shared_preferences/shared_preferences.dart';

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
  final Set<String> _portableSourceIds = {};
  static const _defaultSourceKey = 'manga_kan.default_source_id';
  String? _defaultSourceId;
  String? get defaultSourceId => _defaultSourceId;
  SourceAdapter? get defaultSource => _defaultSourceId == null ? null : _adapters[_defaultSourceId];

  List<SourceAdapter> get all => List.unmodifiable(_adapters.values);
  List<SourceAdapter> get enabled => all;
  List<ExtensionDescriptor> get extensions => List.unmodifiable(_extensions);
  SourceAdapter? operator [](String id) => _adapters[id];

  void register(SourceAdapter adapter) {
    final key = adapter.id.trim();
    if (key.isEmpty) throw ArgumentError.value(adapter.id, 'adapter.id');
    _adapters[key] = adapter;
  }

  bool unregister(String id) {
    final removed = _adapters.remove(id) != null;
    if (removed && _defaultSourceId == id) {
      _defaultSourceId = _adapters.isEmpty ? null : _adapters.keys.first;
    }
    return removed;
  }

  /// Restores the user's preferred executable source, falling back safely
  /// when that source is no longer available.
  Future<void> restoreDefaultSource() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_defaultSourceKey);
    _defaultSourceId = saved != null && _adapters.containsKey(saved)
        ? saved
        : (_adapters.containsKey(_defaultSourceId)
            ? _defaultSourceId
            : (_adapters.isEmpty ? null : _adapters.keys.first));
    if (_defaultSourceId != null && saved != _defaultSourceId) {
      await prefs.setString(_defaultSourceKey, _defaultSourceId!);
    }
  }

  Future<bool> setDefaultSource(String sourceId) async {
    if (!_adapters.containsKey(sourceId)) return false;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_defaultSourceKey, sourceId);
    _defaultSourceId = sourceId;
    return true;
  }

  Future<SourcePage> popularDefault({int page = 1}) =>
      _requireDefault().getPopular(page: page);

  Future<SourcePage> latestDefault({int page = 1}) {
    final source = _requireDefault();
    if (!source.supportsLatest) {
      throw UnsupportedError('${source.name} does not support latest updates.');
    }
    return source.getLatest(page: page);
  }

  Future<SourcePage> searchDefault(String query, {int page = 1}) =>
      _requireDefault().search(query, page: page);

  SourceAdapter _requireDefault() {
    final source = defaultSource;
    if (source == null) {
      throw StateError('No executable manga source is available. Add a supported source or choose an available source.');
    }
    return source;
  }

  Future<Map<String, Object?>> getExtensionDiagnostics() =>
      _extensionPlatform.getExtensionDiagnostics();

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
    for (final adapter in await DeclarativeSourceAdapter.loadInstalled()) {
      // A portable package must never shadow a built-in or already registered adapter.
      if (!_adapters.containsKey(adapter.id)) register(adapter);
    }
    for (final id in _extensionSourceIds) {
      _adapters.remove(id);
    }
    _extensionSourceIds.clear();
    _extensions = await _extensionPlatform.getInstalledExtensions();
    for (final extension in _extensions.where((item) => item.status == 'enabled' && item.runtimeSupported)) {
      final declaredSources = extension.sources.isNotEmpty
          ? extension.sources
          : extension.sourceIds.map((id) => ExtensionSourceDescriptor(
              id: id, name: extension.name, language: extension.language,
            )).toList(growable: false);
      for (final source in declaredSources) {
        if (_adapters.containsKey(source.id)) continue;
        _adapters[source.id] = ExtensionSourceAdapter(
          id: source.id,
          name: source.name,
          language: source.language,
          platform: _extensionPlatform,
          supportsLatest: source.supportsLatest,
        );
        _extensionSourceIds.add(source.id);
      }
    }
  }

  Future<void> removeInstalledSourcePack(String sourceId) async {
    await DeclarativeSourceAdapter.removeInstalled(sourceId);
    unregister(sourceId);
    _portableSourceIds.remove(sourceId);
  }

  Future<AggregatedSourceResult<MangaCard>> searchAll(String query, {int page = 1, Set<String>? sourceIds}) =>
      _aggregate((source) => source.search(query, page: page), sourceIds: sourceIds);
  Future<AggregatedSourceResult<MangaCard>> popularAll({int page = 1, Set<String>? sourceIds}) =>
      _aggregate((source) => source.getPopular(page: page), sourceIds: sourceIds);
  Future<AggregatedSourceResult<MangaCard>> latestAll({int page = 1, Set<String>? sourceIds}) =>
      _aggregate((source) => source.getLatest(page: page), sourceIds: sourceIds);

  Future<AggregatedSourceResult<MangaCard>> _aggregate(Future<SourcePage> Function(SourceAdapter source) request, {Set<String>? sourceIds}) async {
    final sources = enabled.where((source) => sourceIds == null || sourceIds.contains(source.id)).toList(growable: false);
    final results = await Future.wait(sources.map((source) async {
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
