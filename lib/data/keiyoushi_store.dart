import 'dart:async';
import 'dart:convert';
import 'dart:io' show gzip;
import 'dart:typed_data';

import 'package:http/http.dart' as http;

/// Legacy default URL retained for backwards-compatible callers.
const keiyoushiIndexUrl =
    'https://github.com/keiyoushi/extensions/raw/repo/index.pb';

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
    if (uri.path.toLowerCase().endsWith('.pb')) {
      return fetch(indexUrl: uri.toString());
    }
    final response = await _get(uri);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw KeiyoushiStoreException('Repository returned HTTP ${response.statusCode}.');
    }
    final body = utf8.decode(response.bodyBytes, allowMalformed: true);
    dynamic decoded;
    try { decoded = jsonDecode(body); } catch (_) {
      // Mihon users may paste an index.pb URL directly instead of repo.json.
      if (uri.path.toLowerCase().endsWith('.pb')) {
        return fetch(indexUrl: uri.toString());
      }
      throw const KeiyoushiStoreException('URL is neither a valid repo.json nor an index.pb catalogue.');
    }
    if (decoded is List) {
      return _parseJsonCatalogue(decoded, uri);
    }
    if (decoded is! Map<String, dynamic>) {
      if (uri.path.toLowerCase().endsWith('.pb')) {
        return fetch(indexUrl: uri.toString());
      }
      throw const KeiyoushiStoreException('Repository must be a JSON object or extension catalogue array.');
    }
    // Some catalogue mirrors wrap the list in an `extensions` property.
    final wrapped = decoded['extensions'];
    if (wrapped is List) return _parseJsonCatalogue(wrapped, uri, metadata: decoded);
    final extensionList = decoded['extensionList'];
    if (extensionList is Map && extensionList['extensions'] is List) {
      return _parseJsonCatalogue(
        extensionList['extensions'] as List,
        uri,
        metadata: decoded,
      );
    }
    final index = decoded['index_v2'] ?? decoded['index'];
    if (index is! String || index.isEmpty) {
      throw const KeiyoushiStoreException('This repo.json has no index_v2/index URL.');
    }
    final indexUri = uri.resolve(index);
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
      final resources = item['resources'] is Map
          ? Map<String, dynamic>.from(item['resources'] as Map)
          : <String, dynamic>{};
      final name = (item['name'] ?? '').toString().trim();
      final packageName = (item['pkg'] ?? item['packageName'] ??
              item['package'] ?? item['package_name'])
          ?.toString().trim() ?? '';
      if (name.isEmpty || packageName.isEmpty) continue;

      final rawApk = (item['apk'] ?? item['apkUrl'] ??
              resources['apkUrl'] ?? resources['apk_url'] ?? '')
          .toString().trim();
      final apkUri = rawApk.isEmpty
          ? ''
          : (Uri.tryParse(rawApk)?.hasScheme == true
              ? rawApk
              : uri.resolve(rawApk.contains('/') ? rawApk : 'apk/$rawApk').toString());
      final icon = (item['icon'] ?? item['iconUrl'] ??
              resources['iconUrl'] ?? resources['icon_url'] ?? '')
          .toString();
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
            homeUrl: (source['baseUrl'] ?? source['base_url'] ??
                    source['homeUrl'] ?? source['url'] ?? '')
                .toString(),
            message: source['message']?.toString(),
          ));
        }
      }
      final warning = (item['contentWarning'] ?? item['content_warning'] ?? '')
          .toString().toUpperCase();
      final nsfwValue = item['nsfw'];
      final contentWarning = warning.contains('NSFW') ||
              nsfwValue == true ||
              (nsfwValue is num && nsfwValue > 0) ||
              nsfwValue?.toString() == '1'
          ? KeiyoushiContentWarning.nsfw
          : warning.contains('MIXED')
              ? KeiyoushiContentWarning.mixed
              : KeiyoushiContentWarning.safe;
      final codeValue = item['code'] ?? item['versionCode'] ?? item['version_code'];
      extensions.add(KeiyoushiExtension(
        name: name,
        packageName: packageName,
        apkUrl: apkUri,
        iconUrl: icon,
        extensionLib: (item['lib'] ?? item['extensionLib'] ?? '').toString(),
        versionCode: codeValue is num
            ? codeValue.toInt()
            : int.tryParse(codeValue?.toString() ?? '') ?? 0,
        versionName: (item['version'] ?? item['versionName'] ?? '').toString(),
        contentWarning: contentWarning,
        sources: List.unmodifiable(sources),
      ));
    }
    if (extensions.isEmpty) {
      throw const KeiyoushiStoreException(
        'JSON catalogue contains no valid extensions (expected name and packageName/pkg fields).',
      );
    }
    final meta = metadata?['meta'];
    final metaMap = meta is Map ? Map<String, dynamic>.from(meta) : metadata ?? {};
    final repoName = (metaMap['name'] ?? metadata?['name'])?.toString();
    return KeiyoushiStore(
      name: repoName?.trim().isNotEmpty == true ? repoName!.trim() : uri.host,
      badgeLabel: (metaMap['badgeLabel'] ?? repoName)?.toString() ??
          (uri.host),
      signingKey: (metaMap['signingKeyFingerprint'] ?? metaMap['signingKey'] ?? '').toString(),
      website: (metaMap['website'] ?? metadata?['contact']?['website'] ?? '').toString(),
      discord: (metadata?['contact'] is Map
          ? (metadata!['contact'] as Map)['discord']?.toString()
          : null),
      iconUrl: (metadata?['iconUrl'] ?? '').toString(),
      indexUrl: uri.toString(),
      extensions: List.unmodifiable(extensions),
    );
  }

  Future<KeiyoushiStore> fetch({String indexUrl = keiyoushiIndexUrl}) async {
    final uri = Uri.parse(indexUrl);
    late final http.Response response;
    try {
      response = await _get(uri);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw KeiyoushiStoreException('Catalogue returned HTTP ${response.statusCode}.');
      }
    } catch (error) {
      // JSON is a transport fallback only. A successfully downloaded but
      // malformed protobuf must remain a visible decoding error.
      if (!_isJsonFallbackEligible(error)) rethrow;
      return _fetchJsonFallback(uri, error);
    }
    final index = _ProtoMessage(await _decodeProtobuf(response.bodyBytes));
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
  }

  Future<_ProtoMessage> _fetchMessage(Uri uri) async {
    final response = await _get(uri);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw KeiyoushiStoreException('Extension list returned HTTP ${response.statusCode}.');
    }
    return _ProtoMessage(await _decodeProtobuf(response.bodyBytes));
  }

  /// Try the configured URL, then GitHub's API. Do not silently route
  /// requests through jsDelivr: that hid the useful failure on affected devices.
  Future<http.Response> _get(Uri uri) async {
    http.Response? originalResponse;
    Object? originalError;
    try {
      final response = await _client.get(uri, headers: const {
        'accept': 'application/octet-stream, application/json',
      }).timeout(const Duration(seconds: 30));
      if (response.statusCode >= 200 && response.statusCode < 300) {
        return response;
      }
      originalResponse = response;
      originalError = 'HTTP ${response.statusCode}';
    } catch (error) {
      originalError = error;
    }

    final apiFallback = _githubApiFallback(uri);
    if (apiFallback == null) {
      if (originalResponse != null) return originalResponse;
      throw KeiyoushiStoreException(
        'Could not load repository from ${uri.host}: $originalError',
      );
    }

    late final http.Response apiResponse;
    try {
      apiResponse = await _client.get(apiFallback, headers: const {
        'accept': 'application/vnd.github.raw',
        'x-github-api-version': '2022-11-28',
      }).timeout(const Duration(seconds: 30));
    } catch (apiError) {
      throw KeiyoushiStoreException(
        'Repository request failed. Original host (${uri.host}): '
        '$originalError. GitHub API (api.github.com): $apiError',
      );
    }
    if (apiResponse.statusCode < 200 || apiResponse.statusCode >= 300) {
      throw KeiyoushiStoreException(
        'Repository request failed. Original host (${uri.host}): '
        '$originalError. GitHub API (api.github.com): HTTP ${apiResponse.statusCode}.',
      );
    }
    return apiResponse;
  }

  Uri? _githubApiFallback(Uri uri) {
    final segments = uri.pathSegments.where((part) => part.isNotEmpty).toList();
    String? owner;
    String? repository;
    String? branch;
    String? path;

    if (uri.host == 'raw.githubusercontent.com' && segments.length >= 4) {
      owner = segments[0];
      repository = segments[1];
      branch = segments[2];
      path = segments.skip(3).join('/');
    } else if (uri.host == 'github.com' &&
        segments.length >= 5 &&
        segments[2] == 'raw') {
      // Supports the exact /owner/repo/raw/branch/path URL used in the app.
      owner = segments[0];
      repository = segments[1];
      branch = segments[3];
      path = segments.skip(4).join('/');
    }

    if (owner == null || repository == null || branch == null ||
        path == null || path.isEmpty) {
      return null;
    }
    return Uri.https(
      'api.github.com',
      '/repos/$owner/$repository/contents/$path',
      {'ref': branch},
    );
  }

  bool _isJsonFallbackEligible(Object error) {
    final message = error.toString().toLowerCase();
    return message.contains('404') ||
        message.contains('socketexception') ||
        message.contains('failed host lookup') ||
        message.contains('clientexception') ||
        message.contains('timeoutexception') ||
        message.contains('connection refused') ||
        message.contains('connection reset');
  }

  Future<KeiyoushiStore> _fetchJsonFallback(Uri protobufUri, Object originalError) async {
    final segments = [...protobufUri.pathSegments];
    if (segments.isEmpty || !segments.last.toLowerCase().endsWith('.pb')) {
      throw KeiyoushiStoreException('Protobuf catalogue unavailable: $originalError');
    }
    segments[segments.length - 1] = 'index.min.json';
    final jsonUri = protobufUri.replace(pathSegments: segments);
    try {
      final response = await _get(jsonUri);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw KeiyoushiStoreException('JSON catalogue returned HTTP ${response.statusCode}.');
      }
      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      if (decoded is List) return _parseJsonCatalogue(decoded, jsonUri);
      if (decoded is Map<String, dynamic>) {
        final extensionList = decoded['extensionList'];
        if (extensionList is Map && extensionList['extensions'] is List) {
          return _parseJsonCatalogue(extensionList['extensions'] as List, jsonUri, metadata: decoded);
        }
        final extensions = decoded['extensions'];
        if (extensions is List) return _parseJsonCatalogue(extensions, jsonUri, metadata: decoded);
      }
      throw const KeiyoushiStoreException('JSON fallback has an unsupported catalogue structure.');
    } catch (error) {
      throw KeiyoushiStoreException(
        'Protobuf catalogue unavailable ($originalError); JSON fallback failed ($error).',
      );
    }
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

/// Keiyoushi publishes index.pb as a gzip-compressed protobuf file.
/// GitHub's raw/Contents endpoints return those stored bytes without decoding
/// the file-level compression, so unwrap gzip before parsing protobuf fields.
Future<List<int>> _decodeProtobuf(List<int> bytes) async {
  if (bytes.length < 2 || bytes[0] != 0x1f || bytes[1] != 0x8b) {
    return bytes;
  }
  const maxExpandedBytes = 50 * 1024 * 1024;
  final output = <int>[];
  try {
    await for (final chunk in gzip.decoder.bind(Stream<List<int>>.value(bytes))) {
      if (output.length + chunk.length > maxExpandedBytes) {
        throw const KeiyoushiStoreException(
          'Decompressed repository catalogue exceeds the 50 MB safety limit.',
        );
      }
      output.addAll(chunk);
    }
    return output;
  } on FormatException catch (error) {
    throw KeiyoushiStoreException('Could not decompress repository catalogue: $error');
  }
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
        throw KeiyoushiStoreException('Unsupported protobuf wire type: $wire.');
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
