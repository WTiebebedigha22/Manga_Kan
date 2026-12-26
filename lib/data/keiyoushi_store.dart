import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

/// Legacy default URL retained for backwards-compatible callers.
const keiyoushiIndexUrl =
    'https://raw.githubusercontent.com/keiyoushi/extensions/repo/index.json';

class KeiyoushiStore {
  const KeiyoushiStore({
    required this.name,
    required this.badgeLabel,
    required this.signingKey,
    required this.website,
    this.discord,
    this.iconUrl,
    required this.indexUrl,
    required this.extensions,
  });

  final String name, badgeLabel, signingKey, website, indexUrl;
  final String? discord, iconUrl;
  final List<KeiyoushiExtension> extensions;
}

class KeiyoushiExtension {
  const KeiyoushiExtension({
    required this.name,
    required this.packageName,
    required this.apkUrl,
    required this.iconUrl,
    required this.extensionLib,
    required this.versionCode,
    required this.versionName,
    required this.contentWarning,
    required this.sources,
  });
  final String name, packageName, apkUrl, iconUrl, extensionLib, versionName;
  final int versionCode;
  final KeiyoushiContentWarning contentWarning;
  final List<KeiyoushiSource> sources;
}

class KeiyoushiSource {
  const KeiyoushiSource({
    required this.id,
    required this.name,
    required this.language,
    required this.homeUrl,
    this.message,
    this.mirrorUrls = const [],
  });
  final int id;
  final String name, language, homeUrl;
  final String? message;
  final List<String> mirrorUrls;
}

enum KeiyoushiContentWarning { unspecified, safe, mixed, nsfw }

/// Reads Mihon/Tachiyomi repo.json descriptors, JSON extension catalogues,
/// and protobuf index.pb files. Catalogue metadata only; APKs are not executed.
class KeiyoushiStoreClient {
  KeiyoushiStoreClient({http.Client? client}) : _client = client ?? http.Client();
  final http.Client _client;

  Future<KeiyoushiStore> fetchRepository(String repositoryUrl) async {
    final uri = Uri.tryParse(repositoryUrl.trim());
    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) {
      throw const KeiyoushiStoreException('Enter a valid HTTPS repository URL.');
    }
    final sourceUri = _normalizeRepositoryUri(uri);
    final response = await _get(sourceUri);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw KeiyoushiStoreException('Repository returned HTTP ${response.statusCode}.');
    }
    final body = utf8.decode(response.bodyBytes, allowMalformed: true);
    dynamic decoded;
    try { decoded = jsonDecode(body); } catch (_) {
      // Mihon users may paste an index.pb URL directly instead of repo.json.
      if (sourceUri.path.toLowerCase().endsWith('.pb')) {
        return fetch(indexUrl: sourceUri.toString());
      }
      throw const KeiyoushiStoreException('URL is neither a valid repo.json nor an index.pb catalogue.');
    }
    if (decoded is List) {
      return _parseJsonCatalogue(decoded, uri);
    }
    if (decoded is! Map<String, dynamic>) {
      if (sourceUri.path.toLowerCase().endsWith('.pb')) {
        return fetch(indexUrl: uri.toString());
      }
      throw const KeiyoushiStoreException('Repository must be a JSON object or extension catalogue array.');
    }
    // Some catalogue mirrors wrap the list in an `extensions` property.
    final wrapped = decoded['extensions'] ?? (decoded['extensionList'] is Map ? (decoded['extensionList'] as Map)['extensions'] : null);
    if (wrapped is List) return _parseJsonCatalogue(wrapped, uri, metadata: decoded);
    final index = decoded['index_v2'] ?? decoded['index'];
    if (index is! String || index.isEmpty) {
      throw const KeiyoushiStoreException('This repo.json has no index_v2/index URL.');
    }
    final indexUri = sourceUri.resolve(index);
    final store = await fetch(indexUrl: indexUri.toString());
    final meta = decoded['meta'];
    if (meta is Map<String, dynamic>) {
      return KeiyoushiStore(
        name: (meta['name'] as String?)?.trim().isNotEmpty == true
            ? meta['name'] as String : store.name,
        badgeLabel: store.badgeLabel,
        signingKey: (meta['signingKeyFingerprint'] as String?) ?? store.signingKey,
        website: (meta['website'] as String?) ?? store.website,
        discord: store.discord,
        iconUrl: store.iconUrl,
        indexUrl: indexUri.toString(),
        extensions: store.extensions,
      );
    }
    return store;
  }


  KeiyoushiStore _parseJsonCatalogue(
    List<dynamic> entries,
    Uri uri, {
    Map<String, dynamic>? metadata,
  }) {
    final extensions = <KeiyoushiExtension>[];
    for (final raw in entries) {
      if (raw is! Map) continue;
      final item = Map<String, dynamic>.from(raw);
      final name = item['name']?.toString().trim() ?? '';
      final packageName = (item['pkg'] ?? item['packageName'] ?? item['package'])
          ?.toString().trim() ?? '';
      if (name.isEmpty || packageName.isEmpty) continue;
      final resources = item['resources'] is Map ? Map<String, dynamic>.from(item['resources'] as Map) : <String, dynamic>{};
      final apk = (item['apk'] ?? item['apkUrl'] ?? resources['apkUrl'] ?? '').toString().trim();
      final apkUri = apk.isEmpty
          ? ''
          : uri.resolve(apk.contains('/') ? apk : 'apk/$apk').toString();
      final sources = <KeiyoushiSource>[];
      final rawSources = item['sources'];
      if (rawSources is List) {
        for (final rawSource in rawSources) {
          if (rawSource is! Map) continue;
          final source = Map<String, dynamic>.from(rawSource);
          final idValue = source['id'];
          final id = idValue is int
              ? idValue
              : int.tryParse(idValue?.toString() ?? '') ?? 0;
          sources.add(KeiyoushiSource(
            id: id,
            name: (source['name'] ?? '').toString(),
            language: (source['lang'] ?? source['language'] ?? '').toString(),
            homeUrl: (source['baseUrl'] ?? source['base_url'] ?? source['url'] ?? '').toString(),
            message: source['message']?.toString(),
          ));
        }
      }
      final nsfwValue = item['nsfw'];
      final nsfw = nsfwValue == true ||
          (nsfwValue is num && nsfwValue > 0) ||
          nsfwValue?.toString() == '1';
      extensions.add(KeiyoushiExtension(
        name: name,
        packageName: packageName,
        apkUrl: apkUri,
        iconUrl: (resources['iconUrl'] ?? item['iconUrl'] ?? '').toString(),
        extensionLib: (item['lib'] ?? item['extensionLib'] ?? '').toString(),
        versionCode: (item['code'] is num)
            ? (item['code'] as num).toInt()
             : int.tryParse((item['code'] ?? item['versionCode'])?.toString() ?? '') ?? 0,
        versionName: (item['version'] ?? item['versionName'] ?? '').toString(),
        contentWarning: nsfw || item['contentWarning']?.toString().contains('NSFW') == true
            ? KeiyoushiContentWarning.nsfw
            : (item['contentWarning']?.toString().contains('MIXED') == true
                ? KeiyoushiContentWarning.mixed
                : KeiyoushiContentWarning.safe),
        sources: List.unmodifiable(sources),
      ));
    }
    if (extensions.isEmpty) {
      throw const KeiyoushiStoreException(
        'JSON catalogue contains no valid extensions (each entry needs name and pkg).',
      );
    }
    final meta = metadata?['meta'];
    final contact = metadata?['contact'];
    final metaMap = meta is Map ? Map<String, dynamic>.from(meta) : metadata ?? {};
    final repoName = (metaMap['name'] ?? metadata?['name'])?.toString();
    return KeiyoushiStore(
      name: repoName?.trim().isNotEmpty == true ? repoName!.trim() : uri.host,
      badgeLabel: repoName?.trim().isNotEmpty == true ? repoName!.trim() : uri.host,
      signingKey: (metaMap['signingKeyFingerprint'] ?? metaMap['signingKey'] ?? metadata?['signingKey'] ?? '').toString(),
      website: (metaMap['website'] ?? (contact is Map ? contact['website'] : null) ?? '').toString(),
      indexUrl: uri.toString(),
      extensions: List.unmodifiable(extensions),
    );
  }

  Future<KeiyoushiStore> fetch({String indexUrl = keiyoushiIndexUrl}) async {
    final uri = _normalizeRepositoryUri(Uri.parse(indexUrl));
    final response = await _get(uri);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw KeiyoushiStoreException('Catalogue returned HTTP ${response.statusCode}.');
    }
    final bytes = response.bodyBytes;
    final first = bytes.indexWhere((byte) => byte != 0x20 && byte != 0x09 && byte != 0x0a && byte != 0x0d);
    if (first < 0) {
      throw const KeiyoushiStoreException('The extension catalogue is empty.');
    }
    // A few mirrors publish the extension list as JSON while retaining an
    // index.pb URL. Detect that format before handing bytes to the protobuf
    // decoder; otherwise an HTML/JSON response can masquerade as wire type 7.
    if (bytes[first] == 0x7b || bytes[first] == 0x5b) {
      try {
        final decoded = jsonDecode(utf8.decode(bytes, allowMalformed: true));
        if (decoded is List) return _parseJsonCatalogue(decoded, uri);
        if (decoded is Map<String, dynamic>) {
          final entries = decoded['extensions'];
          if (entries is List) return _parseJsonCatalogue(entries, uri, metadata: decoded);
        }
      } catch (_) {
        throw const KeiyoushiStoreException('The repository returned invalid JSON instead of a valid protobuf index.');
      }
      throw const KeiyoushiStoreException('The JSON catalogue does not contain an extensions list.');
    }
    final prefix = utf8.decode(bytes.sublist(first, bytes.length > first + 160 ? first + 160 : bytes.length), allowMalformed: true).trimLeft().toLowerCase();
    if (prefix.startsWith('<!doctype html') || prefix.startsWith('<html') || prefix.startsWith('<?xml')) {
      throw const KeiyoushiStoreException('The repository URL returned a web page, not an extension catalogue. Use the raw index.pb or repo.json URL.');
    }
    try {
    final index = _ProtoMessage(bytes);
    final name = index.string(1);
    final badge = index.string(2);
    final key = index.string(3);
    final contact = index.message(4);
    final icon = index.optionalString(5);
    final embedded = index.optionalMessage(101);
    final listUrl = index.optionalString(102);
    final list = embedded ?? (listUrl == null
        ? null
        : await _fetchMessage(uri.resolve(listUrl)));
    if (list == null) {
      throw const KeiyoushiStoreException('Repository index contains no extension list.');
    }
    return KeiyoushiStore(
      name: name.isEmpty ? uri.host : name,
      badgeLabel: badge.isEmpty ? name : badge,
      signingKey: key,
      website: contact.string(1),
      discord: contact.optionalString(2),
      iconUrl: icon,
      indexUrl: indexUrl,
      extensions: List.unmodifiable(_parseExtensionList(list)),
    );
    } catch (error) {
      // Keiyoushi also publishes JSON catalogues. If a mirror serves a
      // protobuf variant this lightweight reader cannot decode, try the
      // sibling JSON indexes before reporting a wire-format error.
      for (final name in const ['index.min.json', 'index.json']) {
        try {
          final fallback = uri.resolve(name);
          final result = await fetch(indexUrl: fallback.toString());
          if (result.extensions.isNotEmpty) return result;
        } catch (_) {
          // Try the next published catalogue representation.
        }
      }
      throw KeiyoushiStoreException(
        'Could not read this repository catalogue ($error). Tried index.min.json and index.json fallbacks; verify the repository URL or choose a supported catalogue.',
      );
    }
  }

  Uri _normalizeRepositoryUri(Uri uri) {
    if (uri.host != 'github.com') return uri;
    final parts = uri.pathSegments.where((part) => part.isNotEmpty).toList();
    if (parts.length >= 5 && (parts[2] == 'blob' || parts[2] == 'raw')) {
      return Uri.https('raw.githubusercontent.com',
        '/${parts[0]}/${parts[1]}/${parts[3]}/${parts.skip(4).join('/')}');
    }
    return uri;
  }

  Future<_ProtoMessage> _fetchMessage(Uri uri) async {
    final response = await _get(uri);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw KeiyoushiStoreException('Extension list returned HTTP ${response.statusCode}.');
    }
    return _ProtoMessage(response.bodyBytes);
  }

  /// Fetches a repository URL, retrying GitHub-hosted files through jsDelivr
  /// when raw.githubusercontent.com cannot be resolved or reached.
  Future<http.Response> _get(Uri uri) async {
    final fallback = _jsDelivrFallback(uri);
    http.Response primary;
    try {
      primary = await _client
          .get(uri, headers: const {
            'accept': 'application/octet-stream, application/json',
            'user-agent': 'Manga_kan/1.0 (repository catalogue)',
          })
          .timeout(const Duration(seconds: 45));
    } catch (_) {
      if (fallback == null) rethrow;
      return _client
          .get(fallback, headers: const {
            'accept': 'application/octet-stream, application/json',
            'user-agent': 'Manga_kan/1.0 (repository catalogue)',
          })
          .timeout(const Duration(seconds: 45));
    }

    // GitHub's raw host can respond with an HTTP error even when its CDN
    // mirror has the requested branch/file. Retry those responses as well as
    // DNS/socket failures; previously only thrown network errors used fallback.
    if (primary.statusCode >= 200 && primary.statusCode < 300) {
      return primary;
    }
    if (fallback == null) return primary;
    try {
      final mirrored = await _client
          .get(fallback, headers: const {
            'accept': 'application/octet-stream, application/json',
            'user-agent': 'Manga_kan/1.0 (repository catalogue)',
          })
          .timeout(const Duration(seconds: 45));
      if (mirrored.statusCode >= 200 && mirrored.statusCode < 300) {
        return mirrored;
      }
    } catch (_) {
      // Keep the original HTTP response for a useful status-code error.
    }
    return primary;
  }

  Uri? _jsDelivrFallback(Uri uri) {
    final segments = uri.pathSegments.where((part) => part.isNotEmpty).toList();
    if (uri.host == 'raw.githubusercontent.com' && segments.length >= 4) {
      final owner = segments[0];
      final repository = segments[1];
      final branch = segments[2];
      final path = segments.skip(3).join('/');
      return Uri.https(
        'cdn.jsdelivr.net',
        '/gh/$owner/$repository@$branch/$path',
        uri.queryParameters.isEmpty ? null : uri.queryParameters,
      );
    }

    // GitHub's /owner/repo/raw/branch/path URLs may redirect to raw.githubusercontent.com.
    if (uri.host == 'github.com' &&
        segments.length >= 5 &&
        segments[2] == 'raw') {
      final owner = segments[0];
      final repository = segments[1];
      final branch = segments[3];
      final path = segments.skip(4).join('/');
      return Uri.https(
        'cdn.jsdelivr.net',
        '/gh/$owner/$repository@$branch/$path',
        uri.queryParameters.isEmpty ? null : uri.queryParameters,
      );
    }
    return null;
  }

  List<KeiyoushiExtension> _parseExtensionList(_ProtoMessage list) =>
      list.messages(1).map((message) {
        final resources = message.message(3);
        final sources = message.messages(8).map((source) => KeiyoushiSource(
          id: source.integer(1), name: source.string(2), language: source.string(3),
          homeUrl: source.string(4), mirrorUrls: source.strings(5),
          message: source.optionalString(7),
        )).toList(growable: false);
        return KeiyoushiExtension(
          name: message.string(1), packageName: message.string(2),
          apkUrl: resources.string(1), iconUrl: resources.string(2),
          extensionLib: message.string(4), versionCode: message.integer(5),
          versionName: message.string(6),
          contentWarning: switch (message.integer(7)) {
            1 => KeiyoushiContentWarning.safe,
            2 => KeiyoushiContentWarning.mixed,
            3 => KeiyoushiContentWarning.nsfw,
            _ => KeiyoushiContentWarning.unspecified,
          },
          sources: List.unmodifiable(sources),
        );
      }).toList(growable: false);

  void close() => _client.close();
}

class KeiyoushiStoreException implements Exception {
  const KeiyoushiStoreException(this.message);
  final String message;
  @override
  String toString() => message;
}

class _ProtoMessage {
  _ProtoMessage(List<int> bytes) : _bytes = Uint8List.fromList(bytes);
  final Uint8List _bytes;
  Iterable<_ProtoField> get _fields sync* {
    var offset = 0;
    while (offset < _bytes.length) {
      final tag = _readVarint(_bytes, offset); offset = tag.nextOffset;
      final number = tag.value >> 3, wire = tag.value & 7;
      if (number == 0) throw const KeiyoushiStoreException('Invalid protobuf tag.');
      if (wire == 0) {
        final value = _readVarint(_bytes, offset); offset = value.nextOffset;
        yield _ProtoField(number, wire, value.value);
      } else if (wire == 2) {
        final length = _readVarint(_bytes, offset); offset = length.nextOffset;
        _ensureAvailable(offset, length.value, _bytes.length);
        yield _ProtoField(number, wire, Uint8List.sublistView(_bytes, offset, offset + length.value));
        offset += length.value;
      } else if (wire == 1 || wire == 5) {
        final size = wire == 1 ? 8 : 4;
        _ensureAvailable(offset, size, _bytes.length);
        yield _ProtoField(number, wire, Uint8List.sublistView(_bytes, offset, offset + size));
        offset += size;
      } else {
        throw KeiyoushiStoreException('Invalid protobuf wire type $wire at byte $offset. The response is not a valid index.pb file; verify that the repository URL points to the raw catalogue, not a GitHub webpage or APK.');
      }
    }
  }
  _ProtoField? _first(int n) { for (final f in _fields) { if (f.number == n) return f; } return null; }
  String string(int n) => optionalString(n) ?? '';
  String? optionalString(int n) {
    final f = _first(n); if (f == null) return null;
    if (f.wireType != 2) throw KeiyoushiStoreException('Field $n is not a string.');
    return utf8.decode(f.value as Uint8List, allowMalformed: true);
  }
  int integer(int n) { final f = _first(n); if (f == null) return 0; if (f.wireType != 0) throw KeiyoushiStoreException('Field $n is not an integer.'); return f.value as int; }
  _ProtoMessage message(int n) => optionalMessage(n) ?? _ProtoMessage(const []);
  _ProtoMessage? optionalMessage(int n) {
    final f = _first(n); if (f == null) return null;
    if (f.wireType != 2) throw KeiyoushiStoreException('Field $n is not a message.');
    return _ProtoMessage(f.value as Uint8List);
  }
  List<_ProtoMessage> messages(int n) => _fields.where((f) => f.number == n).map((f) {
    if (f.wireType != 2) throw KeiyoushiStoreException('Field $n is not a message.');
    return _ProtoMessage(f.value as Uint8List);
  }).toList(growable: false);
  List<String> strings(int n) => _fields.where((f) => f.number == n).map((f) {
    if (f.wireType != 2) throw KeiyoushiStoreException('Field $n is not a string.');
    return utf8.decode(f.value as Uint8List, allowMalformed: true);
  }).toList(growable: false);
}
class _ProtoField { const _ProtoField(this.number, this.wireType, this.value); final int number, wireType; final Object value; }
class _Varint { const _Varint(this.value, this.nextOffset); final int value, nextOffset; }
_Varint _readVarint(Uint8List bytes, int start) {
  var value = 0, shift = 0, offset = start;
  while (offset < bytes.length && shift < 70) {
    final byte = bytes[offset++]; value |= (byte & 0x7f) << shift;
    if ((byte & 0x80) == 0) return _Varint(value, offset);
    shift += 7;
  }
  throw const KeiyoushiStoreException('Malformed protobuf varint.');
}
void _ensureAvailable(int offset, int length, int total) {
  if (length < 0 || offset < 0 || offset + length > total) {
    throw const KeiyoushiStoreException('Truncated protobuf catalogue.');
  }
}
