import 'manga_source.dart';

/// Binds a catalogue source ID (protobuf int64) to an executable native
/// adapter. Catalogue descriptors alone are not executable sources.
class RegisteredMangaSource {
  const RegisteredMangaSource({
    required this.sourceId,
    required this.name,
    required this.language,
    required this.baseUrl,
    required this.adapter,
  });

  final int sourceId;
  final String name;
  final String language;
  final Uri baseUrl;
  final MangaSourceAdapter adapter;
}

/// Runtime registry keyed by the stable int64 source IDs published in
/// Mihon-compatible extension catalogues. Android APK execution is not
/// implied; only explicitly registered native adapters are callable.
class ExtensionSourceRegistry {
  final Map<int, RegisteredMangaSource> _sources = {};

  List<RegisteredMangaSource> get all =>
      List.unmodifiable(_sources.values);

  RegisteredMangaSource? operator [](int sourceId) => _sources[sourceId];

  void register(RegisteredMangaSource source) {
    if (source.sourceId <= 0) {
      throw ArgumentError.value(source.sourceId, 'sourceId', 'Must be a positive int64 source ID.');
    }
    if (source.adapter.id.trim().isEmpty) {
      throw ArgumentError('A registered source adapter must have a stable ID.');
    }
    _sources[source.sourceId] = source;
  }

  bool unregister(int sourceId) => _sources.remove(sourceId) != null;

  void clear() => _sources.clear();
}
