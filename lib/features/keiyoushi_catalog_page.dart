import 'package:flutter/material.dart';

import '../data/keiyoushi_store.dart';

const _catalogViolet = Color(0xFF9B75E8);
const _catalogLavender = Color(0xFFD7C4FF);
const _catalogMuted = Color(0xFFAAA1B9);
const _catalogSurface = Color(0xFF191522);

/// Browses the official Keiyoushi extension catalogue.
///
/// This screen is intentionally catalogue-only until the Android Mihon
/// extension host is available. It never presents an APK download as if that
/// made the extension executable.
class KeiyoushiCatalogPage extends StatefulWidget {
  const KeiyoushiCatalogPage({super.key, this.client});

  final KeiyoushiStoreClient? client;

  @override
  State<KeiyoushiCatalogPage> createState() => _KeiyoushiCatalogPageState();
}

class _KeiyoushiCatalogPageState extends State<KeiyoushiCatalogPage> {
  late final KeiyoushiStoreClient _client;
  late final bool _ownsClient;
  final TextEditingController _searchController = TextEditingController();
  KeiyoushiStore? _store;
  Object? _error;
  bool _loading = true;
  bool _showNsfw = false;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _ownsClient = widget.client == null;
    _client = widget.client ?? KeiyoushiStoreClient();
    _load();
  }

  @override
  void dispose() {
    _searchController.dispose();
    if (_ownsClient) _client.close();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final result = await _client.fetch();
      if (!mounted) return;
      setState(() {
        _store = result;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error;
        _loading = false;
      });
    }
  }

  List<KeiyoushiExtension> get _visibleExtensions {
    final extensions = _store?.extensions ?? const <KeiyoushiExtension>[];
    final query = _query.trim().toLowerCase();
    return extensions.where((extension) {
      if (!_showNsfw &&
          extension.contentWarning == KeiyoushiContentWarning.nsfw) {
        return false;
      }
      if (query.isEmpty) return true;
      return extension.name.toLowerCase().contains(query) ||
          extension.packageName.toLowerCase().contains(query) ||
          extension.sources.any((source) =>
              source.name.toLowerCase().contains(query) ||
              source.language.toLowerCase().contains(query));
    }).toList(growable: false);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 18, 18, 12),
          child: Row(
            children: [
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Keiyoushi extensions',
                        style: TextStyle(
                            fontSize: 21, fontWeight: FontWeight.w800)),
                    SizedBox(height: 4),
                    Text('Browse the official extension catalogue.',
                        style: TextStyle(color: _catalogMuted, fontSize: 12)),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Refresh catalogue',
                onPressed: _loading ? null : _load,
                icon: const Icon(Icons.refresh_rounded),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18),
          child: TextField(
            controller: _searchController,
            onChanged: (value) => setState(() => _query = value),
            decoration: InputDecoration(
              hintText: 'Search extensions, sources or languages',
              prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: _query.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Clear search',
                      onPressed: () {
                        _searchController.clear();
                        setState(() => _query = '');
                      },
                      icon: const Icon(Icons.close_rounded),
                    ),
            ),
          ),
        ),
        if (_store != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 10, 18, 6),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    '${_visibleExtensions.length} of ${_store!.extensions.length} extensions',
                    style: const TextStyle(
                        color: _catalogMuted, fontSize: 11),
                  ),
                ),
                FilterChip(
                  label: const Text('Show NSFW'),
                  selected: _showNsfw,
                  onSelected: (value) => setState(() => _showNsfw = value),
                  visualDensity: VisualDensity.compact,
                ),
              ],
            ),
          ),
        if (_loading) const LinearProgressIndicator(minHeight: 2),
        if (_error != null)
          Expanded(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(28),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.cloud_off_rounded,
                        color: _catalogLavender, size: 38),
                    const SizedBox(height: 12),
                    const Text('Could not load Keiyoushi',
                        style: TextStyle(fontWeight: FontWeight.w800)),
                    const SizedBox(height: 7),
                    Text('$_error',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                            color: _catalogMuted, fontSize: 11)),
                    const SizedBox(height: 16),
                    FilledButton.icon(
                      onPressed: _load,
                      icon: const Icon(Icons.refresh_rounded),
                      label: const Text('Try again'),
                    ),
                  ],
                ),
              ),
            ),
          )
        else if (_loading && _store == null)
          const Expanded(
            child: Center(
              child: Text('Fetching the Keiyoushi catalogue…',
                  style: TextStyle(color: _catalogMuted, fontSize: 12)),
            ),
          )
        else if (_visibleExtensions.isEmpty)
          const Expanded(
            child: Center(
              child: Text('No matching extensions found.',
                  style: TextStyle(color: _catalogMuted, fontSize: 12)),
            ),
          )
        else
          Expanded(
            child: ListView.separated(
              padding: const EdgeInsets.fromLTRB(14, 8, 14, 28),
              itemCount: _visibleExtensions.length,
              separatorBuilder: (_, __) => const SizedBox(height: 8),
              itemBuilder: (context, index) =>
                  _extensionCard(_visibleExtensions[index]),
            ),
          ),
        if (_store != null)
          Container(
            width: double.infinity,
            margin: const EdgeInsets.fromLTRB(14, 0, 14, 12),
            padding: const EdgeInsets.all(13),
            decoration: BoxDecoration(
              color: _catalogViolet.withOpacity(.10),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: _catalogLavender.withOpacity(.13)),
            ),
            child: const Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.info_outline_rounded,
                    color: _catalogLavender, size: 18),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Catalogue connected. Running Keiyoushi extensions requires the Android Mihon-compatible runtime, which is not installed in this build yet. Extensions are not downloaded or executed here.',
                    style: TextStyle(
                        color: _catalogMuted, fontSize: 10, height: 1.45),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _extensionCard(KeiyoushiExtension extension) {
    final warning = extension.contentWarning;
    final warningLabel = switch (warning) {
      KeiyoushiContentWarning.safe => 'SAFE',
      KeiyoushiContentWarning.mixed => 'MIXED',
      KeiyoushiContentWarning.nsfw => 'NSFW',
      KeiyoushiContentWarning.unspecified => 'UNSPECIFIED',
    };

    return Material(
      color: _catalogSurface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(15),
        side: BorderSide(color: Colors.white.withOpacity(.055)),
      ),
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        key: PageStorageKey<String>(extension.packageName),
        leading: CircleAvatar(
          backgroundColor: _catalogViolet.withOpacity(.16),
          child: Text(
            extension.name.isEmpty ? '?' : extension.name[0].toUpperCase(),
            style: const TextStyle(
                color: _catalogLavender, fontWeight: FontWeight.w800),
          ),
        ),
        title: Text(extension.name,
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
        subtitle: Text(
          '${extension.sources.length} sources · ${extension.versionName} · ${extension.packageName}',
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(color: _catalogMuted, fontSize: 10),
        ),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 15),
        expandedCrossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              _tag(warningLabel),
              _tag('API ${extension.extensionLib}'),
              _tag('v${extension.versionCode}'),
            ],
          ),
          const SizedBox(height: 11),
          const Text('SOURCES IN THIS EXTENSION',
              style: TextStyle(
                  color: _catalogLavender,
                  fontSize: 9,
                  letterSpacing: 1,
                  fontWeight: FontWeight.w800)),
          const SizedBox(height: 7),
          if (extension.sources.isEmpty)
            const Text('No source descriptors published.',
                style: TextStyle(color: _catalogMuted, fontSize: 11))
          else
            ...extension.sources.map((source) => Padding(
                  padding: const EdgeInsets.symmetric(vertical: 5),
                  child: Row(
                    children: [
                      const Icon(Icons.menu_book_outlined,
                          color: _catalogMuted, size: 15),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(source.name,
                                style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600)),
                            Text(
                              '${source.language} · ${source.homeUrl}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  color: _catalogMuted, fontSize: 9),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                )),
        ],
      ),
    );
  }

  Widget _tag(String value) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
        decoration: BoxDecoration(
          color: _catalogViolet.withOpacity(.13),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(value,
            style: const TextStyle(
                color: _catalogLavender,
                fontSize: 9,
                fontWeight: FontWeight.w700)),
      );
}
