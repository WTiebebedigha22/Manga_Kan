import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

/// The official Keiyoushi extension store. This is a catalogue URL, not a
/// Suwayomi server endpoint.
const keiyoushiIndexUrl =
    'https://github.com/keiyoushi/extensions/raw/repo/index.pb';
const _keiyoushiRawFallbackUrl =
    'https://raw.githubusercontent.com/keiyoushi/extensions/repo/index.pb';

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

  final String name;
  final String badgeLabel;
  final String signingKey;
  final String website;
  final String? discord;
  final String? iconUrl;
  final String indexUrl;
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

  final String name;
  final String packageName;
  final String apkUrl;
  final String iconUrl;
  final String extensionLib;
  final int versionCode;
  final String versionName;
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
  final String name;
  final String language;
  final String homeUrl;
  final String? message;
  final List<String> mirrorUrls;
}

enum KeiyoushiContentWarning { unspecified, safe, mixed, nsfw }

/// Downloads and decodes the current Keiyoushi protobuf catalogue.
///
/// The field numbers mirror Mihon's NetworkExtensionStore protobuf model.
/// This client intentionally only reads catalogue metadata; it does not
/// install or execute extension APKs.
class KeiyoushiStoreClient {
  KeiyoushiStoreClient({http.Client? client})
      : _client = client ?? http.Client();

  final http.Client _client;

  Future<KeiyoushiStore> fetch({String indexUrl = keiyoushiIndexUrl}) async {
    final indexUri = Uri.parse(indexUrl);
    http.Response response;
    try {
      response = await _getIndex(indexUri);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw KeiyoushiStoreException(
          'Keiyoushi returned HTTP ${response.statusCode}.',
        );
      }
    } catch (primaryError) {
      // Try hosts that do not require resolving github.com. Some mobile
      // networks resolve raw.githubusercontent.com or jsDelivr independently.
      if (indexUri.host != 'github.com') rethrow;
      Object? lastError = primaryError;
      var loaded = false;
      for (final mirror in [
        _keiyoushiRawFallbackUrl,
        'https://cdn.jsdelivr.net/gh/keiyoushi/extensions@repo/index.pb',
      ]) {
        try {
          response = await _getIndex(Uri.parse(mirror));
          if (response.statusCode >= 200 && response.statusCode < 300) {
            loaded = true;
            break;
          }
          lastError = 'HTTP ${response.statusCode} from $mirror';
        } catch (mirrorError) {
          lastError = mirrorError;
        }
      }
      if (!loaded) {
        throw KeiyoushiStoreException(
          'Unable to reach the Keiyoushi catalogue through GitHub, '
          'raw GitHub, or jsDelivr. This usually means the device/network '
          'cannot resolve or reach these hosts. Check DNS or try another '
          'network. Primary request: $primaryError; last mirror error: $lastError',
        );
      }
    }

    final index = _ProtoMessage(response.bodyBytes);
    final name = index.string(1);
    final badgeLabel = index.string(2);
    final signingKey = index.string(3);
    final contact = index.message(4);
    final iconUrl = index.optionalString(5);
    final embeddedList = index.optionalMessage(101);
    final listUrl = index.optionalString(102);

    List<KeiyoushiExtension> extensions;
    if (embeddedList != null) {
      extensions = _parseExtensionList(embeddedList);
    } else if (listUrl != null && listUrl.isNotEmpty) {
      final resolved = indexUri.resolve(listUrl);
      final listResponse = await _client
          .get(resolved)
          .timeout(const Duration(seconds: 30));
      if (listResponse.statusCode < 200 || listResponse.statusCode >= 300) {
        throw KeiyoushiStoreException(
          'Keiyoushi extension list returned HTTP ${listResponse.statusCode}.',
        );
      }
      extensions = _parseExtensionList(
        _ProtoMessage(listResponse.bodyBytes),
      );
    } else {
      throw const KeiyoushiStoreException(
        'The Keiyoushi index contains no extension list.',
      );
    }

    if (name.isEmpty || signingKey.isEmpty) {
      throw const KeiyoushiStoreException(
        'The Keiyoushi index is missing required store metadata.',
      );
    }

    return KeiyoushiStore(
      name: name,
      badgeLabel: badgeLabel.isEmpty ? name : badgeLabel,
      signingKey: signingKey,
      website: contact.string(1),
      discord: contact.optionalString(2),
      iconUrl: iconUrl,
      indexUrl: indexUrl,
      extensions: List.unmodifiable(extensions),
    );
  }

  List<KeiyoushiExtension> _parseExtensionList(_ProtoMessage list) {
    return list.messages(1).map((message) {
      final resources = message.message(3);
      final sources = message.messages(8).map((source) {
        return KeiyoushiSource(
          id: source.integer(1),
          name: source.string(2),
          language: source.string(3),
          homeUrl: source.string(4),
          mirrorUrls: source.strings(5),
          message: source.optionalString(7),
        );
      }).toList(growable: false);

      final warning = switch (message.integer(7)) {
        1 => KeiyoushiContentWarning.safe,
        2 => KeiyoushiContentWarning.mixed,
        3 => KeiyoushiContentWarning.nsfw,
        _ => KeiyoushiContentWarning.unspecified,
      };

      return KeiyoushiExtension(
        name: message.string(1),
        packageName: message.string(2),
        apkUrl: resources.string(1),
        iconUrl: resources.string(2),
        extensionLib: message.string(4),
        versionCode: message.integer(5),
        versionName: message.string(6),
        contentWarning: warning,
        sources: List.unmodifiable(sources),
      );
    }).toList(growable: false);
  }

  Future<http.Response> _getIndex(Uri uri) => _client
      .get(uri, headers: const {'accept': 'application/octet-stream'})
      .timeout(const Duration(seconds: 30));

  void close() => _client.close();
}

class KeiyoushiStoreException implements Exception {
  const KeiyoushiStoreException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// Minimal protobuf wire reader for the published Keiyoushi store schema.
/// Unknown fields are skipped, allowing additive schema changes.
class _ProtoMessage {
  _ProtoMessage(List<int> bytes) : _bytes = Uint8List.fromList(bytes);

  final Uint8List _bytes;

  Iterable<_ProtoField> get _fields sync* {
    var offset = 0;
    while (offset < _bytes.length) {
      final tag = _readVarint(_bytes, offset);
      offset = tag.nextOffset;
      final number = tag.value >> 3;
      final wireType = tag.value & 7;
      if (number == 0) {
        throw const KeiyoushiStoreException('Invalid protobuf field tag.');
      }

      switch (wireType) {
        case 0:
          final value = _readVarint(_bytes, offset);
          offset = value.nextOffset;
          yield _ProtoField(number, wireType, value.value);
        case 1:
          _ensureAvailable(offset, 8, _bytes.length);
          yield _ProtoField(
            number,
            wireType,
            Uint8List.sublistView(_bytes, offset, offset + 8),
          );
          offset += 8;
        case 2:
          final length = _readVarint(_bytes, offset);
          offset = length.nextOffset;
          _ensureAvailable(offset, length.value, _bytes.length);
          yield _ProtoField(
            number,
            wireType,
            Uint8List.sublistView(_bytes, offset, offset + length.value),
          );
          offset += length.value;
        case 5:
          _ensureAvailable(offset, 4, _bytes.length);
          yield _ProtoField(
            number,
            wireType,
            Uint8List.sublistView(_bytes, offset, offset + 4),
          );
          offset += 4;
        default:
          throw KeiyoushiStoreException(
            'Unsupported protobuf wire type: $wireType.',
          );
      }
    }
  }

  String string(int number) => optionalString(number) ?? '';

  String? optionalString(int number) {
    final field = _first(number);
    if (field == null) return null;
    if (field.wireType != 2) {
      throw KeiyoushiStoreException('Field $number is not a string.');
    }
    return utf8.decode(field.value as Uint8List, allowMalformed: true);
  }

  int integer(int number) {
    final field = _first(number);
    if (field == null) return 0;
    if (field.wireType != 0) {
      throw KeiyoushiStoreException('Field $number is not an integer.');
    }
    return field.value as int;
  }

  _ProtoMessage message(int number) =>
      optionalMessage(number) ?? _ProtoMessage(const []);

  _ProtoMessage? optionalMessage(int number) {
    final field = _first(number);
    if (field == null) return null;
    if (field.wireType != 2) {
      throw KeiyoushiStoreException('Field $number is not a message.');
    }
    return _ProtoMessage(field.value as Uint8List);
  }

  List<_ProtoMessage> messages(int number) => _fields
      .where((field) => field.number == number)
      .map((field) {
        if (field.wireType != 2) {
          throw KeiyoushiStoreException('Field $number is not a message.');
        }
        return _ProtoMessage(field.value as Uint8List);
      })
      .toList(growable: false);

  List<String> strings(int number) => _fields
      .where((field) => field.number == number)
      .map((field) {
        if (field.wireType != 2) {
          throw KeiyoushiStoreException('Field $number is not a string.');
        }
        return utf8.decode(field.value as Uint8List, allowMalformed: true);
      })
      .toList(growable: false);

  _ProtoField? _first(int number) {
    for (final field in _fields) {
      if (field.number == number) return field;
    }
    return null;
  }
}

class _ProtoField {
  const _ProtoField(this.number, this.wireType, this.value);
  final int number;
  final int wireType;
  final Object value;
}

class _Varint {
  const _Varint(this.value, this.nextOffset);
  final int value;
  final int nextOffset;
}

_Varint _readVarint(Uint8List bytes, int start) {
  var value = 0;
  var shift = 0;
  var offset = start;
  while (offset < bytes.length && shift < 70) {
    final byte = bytes[offset++];
    value |= (byte & 0x7f) << shift;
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
