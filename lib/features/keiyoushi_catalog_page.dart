import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/keiyoushi_store.dart';
import '../sources/models/source_models.dart';
import '../sources/source_registry.dart';

const _repoKey = 'manga_kan.extension_repositories';

/// User-managed Mihon/Tachiyomi-compatible repository catalogue manager.
/// Extension execution/installation is deliberately not implied by catalogue support.
class KeiyoushiCatalogPage extends StatefulWidget {
  const KeiyoushiCatalogPage({super.key, this.client});
  final KeiyoushiStoreClient? client;
  @override
  State<KeiyoushiCatalogPage> createState() => _KeiyoushiCatalogPageState();
}

class _KeiyoushiCatalogPageState extends State<KeiyoushiCatalogPage> {
  late final KeiyoushiStoreClient _client = widget.client ?? KeiyoushiStoreClient();
  final _urlController = TextEditingController();
  final _nameController = TextEditingController();
  final _searchController = TextEditingController();
  final List<_Repository> _repositories = [];
  final Map<String, KeiyoushiStore> _stores = {};
  final Map<String, String> _errors = {};
  final SourceRegistry _extensionRegistry = SourceRegistry();
  List<ExtensionDescriptor> _installedExtensions = const [];
  final Set<String> _installingPackages = {};
  bool _loading = true, _showNsfw = false;
  String _query = '';

  @override
  void initState() { super.initState(); _restore(); _refreshInstalledExtensions(); }
  @override
  void dispose() {
    _urlController.dispose(); _nameController.dispose(); _searchController.dispose();
    if (widget.client == null) _client.close();
    super.dispose();
  }

  Future<void> _restore() async {
    final prefs = await SharedPreferences.getInstance();
    final values = prefs.getStringList(_repoKey) ?? const [];
    if (!mounted) return;
    setState(() {
      _repositories.addAll(values.map((value) {
        final parts = value.split('|');
        return _Repository(parts.length > 1 ? parts.first : '', parts.length > 1 ? parts.sublist(1).join('|') : parts.first);
      }).where((repo) => repo.url.isNotEmpty));
      _loading = false;
    });
    for (final repo in List<_Repository>.from(_repositories)) { _refresh(repo); }
  }

  Future<void> _refreshInstalledExtensions() async {
    try {
      await _extensionRegistry.refreshExtensions();
      if (mounted) setState(() => _installedExtensions = _extensionRegistry.extensions);
    } catch (_) {
      if (mounted) setState(() => _installedExtensions = const []);
    }
  }

  ExtensionDescriptor? _installedFor(String packageName) {
    for (final item in _installedExtensions) {
      if (item.packageName == packageName) return item;
    }
    return null;
  }

  KeiyoushiStore? _storeForExtension(KeiyoushiExtension extension) {
    for (final store in _stores.values) {
      if (store.extensions.contains(extension)) return store;
    }
    return null;
  }

  Future<void> _installExtension(KeiyoushiStore store, KeiyoushiExtension extension) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      _notice('Mihon APK extensions can only be installed on Android. Native Dart sources remain cross-platform.');
      return;
    }
    final fingerprint = store.signingKey.replaceAll(':', '').replaceAll(' ', '').toLowerCase();
    if (extension.apkUrl.isEmpty || fingerprint.length != 64) {
      _notice('This catalogue entry has no valid APK URL or repository signing fingerprint.');
      return;
    }
    final approved = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Trust and install extension?'),
        content: SelectableText(
          extension.name + '\n\nPackage: ' + extension.packageName +
          '\nRepository: ' + store.name +
          '\nSigning key (SHA-256):\n' + fingerprint +
          '\n\nExtensions are third-party code and run with Manga_kan process permissions. The signature will be checked against this repository key before Android installation. Execution remains disabled if the compatible Mihon runtime is unavailable.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Trust key and install')),
        ],
      ),
    );
    if (approved != true) return;
    setState(() => _installingPackages.add(extension.packageName));
    try {
      await _extensionRegistry.trustExtensionFingerprint(fingerprint);
      final result = await _extensionRegistry.installExtension(
        url: extension.apkUrl,
        packageName: extension.packageName,
        expectedSigningFingerprint: fingerprint,
      );
      final status = result['status']?.toString();
      if (status == 'permission_required') {
        _notice('Allow Manga_kan to install unknown apps in Android settings, then tap Install again.');
      } else {
        _notice('Android package installer opened. After installation, refresh installed extensions to see compatibility status.');
      }
      await _refreshInstalledExtensions();
    } catch (error) {
      _notice('Extension installation failed: ' + error.toString());
    } finally {
      if (mounted) setState(() => _installingPackages.remove(extension.packageName));
    }
  }

  Future<void> _persist() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_repoKey, _repositories.map((r) => '${r.name}|${r.url}').toList());
  }

  Future<void> _addRepository() async {
    final url = _urlController.text.trim();
    final name = _nameController.text.trim();
    if (url.isEmpty) return;
    final uri = Uri.tryParse(url);
    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) {
      _notice('Use a valid HTTPS repo.json or index.pb URL.'); return;
    }
    if (_repositories.any((r) => r.url == url)) { _notice('That repository is already added.'); return; }
    final repo = _Repository(name.isEmpty ? uri.host : name, url);
    setState(() { _repositories.add(repo); _urlController.clear(); _nameController.clear(); });
    await _persist();
    await _refresh(repo);
  }

  Future<void> _refresh(_Repository repo) async {
    setState(() { _errors.remove(repo.url); });
    try {
      final store = await _client.fetchRepository(repo.url);
      if (!mounted) return;
      setState(() { _stores[repo.url] = store; _errors.remove(repo.url); });
    } catch (error) {
      if (!mounted) return;
      setState(() { _errors[repo.url] = error.toString(); });
    }
  }

  Future<void> _remove(_Repository repo) async {
    setState(() { _repositories.remove(repo); _stores.remove(repo.url); _errors.remove(repo.url); });
    await _persist();
  }

  void _notice(String message) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));

  List<KeiyoushiExtension> get _extensions {
    final q = _query.trim().toLowerCase();
    return _stores.values.expand((s) => s.extensions).where((e) {
      if (!_showNsfw && e.contentWarning == KeiyoushiContentWarning.nsfw) return false;
      return q.isEmpty || e.name.toLowerCase().contains(q) ||
          e.packageName.toLowerCase().contains(q) ||
          e.sources.any((s) => s.name.toLowerCase().contains(q) || s.language.toLowerCase().contains(q));
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = theme.colorScheme.primary;
    final panel = theme.colorScheme.surface;
    final muted = theme.colorScheme.onSurfaceVariant;
    return Column(children: [
    Padding(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 12),
      child: Row(children: [
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Manga sources', style: TextStyle(fontSize: 21, fontWeight: FontWeight.w800)),
          SizedBox(height: 4),
          Text('Add the repositories you want to use.', style: TextStyle(color: muted, fontSize: 12)),
        ])),
        IconButton(tooltip: 'Refresh all', onPressed: _repositories.isEmpty ? _refreshInstalledExtensions : () { for (final r in _repositories) { _refresh(r); } _refreshInstalledExtensions(); }, icon: const Icon(Icons.refresh_rounded)),
      ]),
    ),
    Padding(padding: const EdgeInsets.symmetric(horizontal: 14), child: Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(14), border: Border.all(color: accent.withOpacity(.18))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('ADD REPOSITORY', style: TextStyle(color: accent, fontSize: 10, letterSpacing: 1, fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        TextField(controller: _nameController, decoration: const InputDecoration(labelText: 'Name (optional)', hintText: 'My manga repository')),
        const SizedBox(height: 6),
        TextField(controller: _urlController, keyboardType: TextInputType.url, decoration: const InputDecoration(labelText: 'Repository URL', hintText: 'https://example.com/repo.json or index.pb')),
        const SizedBox(height: 8),
        Align(alignment: Alignment.centerRight, child: FilledButton.icon(onPressed: _addRepository, icon: const Icon(Icons.add), label: const Text('Add repository'))),
      ]),
    )),
    if (_repositories.isNotEmpty) Padding(padding: const EdgeInsets.fromLTRB(18, 12, 18, 4), child: Row(children: [
      Expanded(child: Text('YOUR REPOSITORIES', style: TextStyle(color: accent, fontSize: 10, letterSpacing: 1, fontWeight: FontWeight.w800))),
      Text('${_repositories.length} added', style: TextStyle(color: muted, fontSize: 10)),
    ])),
    if (_loading) const LinearProgressIndicator(minHeight: 2),
    if (_repositories.isNotEmpty) SizedBox(
      height: 150,
      child: ListView.builder(padding: const EdgeInsets.symmetric(horizontal: 14), itemCount: _repositories.length, itemBuilder: (context, i) {
        final repo = _repositories[i]; final store = _stores[repo.url]; final error = _errors[repo.url];
        return Card(color: panel, child: ListTile(
          dense: true, leading: Icon(Icons.source_outlined, color: accent),
          title: Text(store?.name ?? repo.name, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
          subtitle: Text(error ?? (store == null ? 'Loading catalogue…' : '${store.extensions.length} extensions · ${repo.url}'), maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: error == null ? muted : theme.colorScheme.error, fontSize: 10)),
          trailing: PopupMenuButton<String>(onSelected: (v) { if (v == 'refresh') _refresh(repo); if (v == 'remove') _remove(repo); if (v == 'copy') { Clipboard.setData(ClipboardData(text: repo.url)); _notice('Repository URL copied'); } }, itemBuilder: (_) => const [
            PopupMenuItem(value: 'refresh', child: Text('Refresh')),
            PopupMenuItem(value: 'copy', child: Text('Copy URL')),
            PopupMenuItem(value: 'remove', child: Text('Remove')),
          ]),
        ));
      }),
    ) else Padding(padding: const EdgeInsets.all(16), child: Text('No repositories added yet. Add a repo.json or index.pb URL above.', style: TextStyle(color: muted, fontSize: 11))),
    Padding(padding: const EdgeInsets.fromLTRB(18, 8, 18, 6), child: TextField(
      controller: _searchController, onChanged: (v) => setState(() => _query = v),
      decoration: InputDecoration(hintText: 'Search extensions or sources', prefixIcon: const Icon(Icons.search_rounded),
        suffixIcon: _query.isEmpty ? null : IconButton(onPressed: () { _searchController.clear(); setState(() => _query = ''); }, icon: const Icon(Icons.close_rounded))),
    )),
    Padding(padding: const EdgeInsets.fromLTRB(18, 0, 18, 6), child: Row(children: [
      Expanded(child: Text('${_extensions.length} extensions across ${_stores.length} repositories', style: TextStyle(color: muted, fontSize: 10))),
      FilterChip(label: const Text('Show NSFW'), selected: _showNsfw, onSelected: (v) => setState(() => _showNsfw = v), visualDensity: VisualDensity.compact),
    ])),
    Expanded(child: _extensions.isEmpty
      ? Center(child: Text(_repositories.isEmpty ? 'Add a repository to browse extensions.' : 'No extensions loaded yet.', style: TextStyle(color: muted, fontSize: 12)))
      : ListView.builder(padding: const EdgeInsets.fromLTRB(14, 4, 14, 24), itemCount: _extensions.length, itemBuilder: (context, i) {
          final ext = _extensions[i];
          return Card(color: panel, child: ExpansionTile(
            leading: CircleAvatar(backgroundColor: accent.withOpacity(.16), child: Text(ext.name.isEmpty ? '?' : ext.name[0].toUpperCase(), style: TextStyle(color: accent))),
            title: Text(ext.name, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
            subtitle: Builder(builder: (context) {
              final installed = _installedFor(ext.packageName);
              final state = installed == null ? 'Catalogue entry · not installed' : 'Installed · ' + installed.status;
              return Text(ext.sources.length.toString() + ' sources · ' + ext.versionName + ' · ' + state + ' · ' + ext.packageName, maxLines: 3, overflow: TextOverflow.ellipsis, style: TextStyle(color: installed == null ? muted : theme.colorScheme.tertiary, fontSize: 10));
            }),
            children: [Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 14), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Version ${ext.versionCode} · API ${ext.extensionLib}', style: TextStyle(color: accent, fontSize: 10)),
              const SizedBox(height: 8),
              ...ext.sources.map((s) => ListTile(dense: true, contentPadding: EdgeInsets.zero, leading: const Icon(Icons.menu_book_outlined, size: 16), title: Text(s.name, style: const TextStyle(fontSize: 11)), subtitle: Text(s.language + ' · ' + s.homeUrl, style: TextStyle(fontSize: 9, color: muted)))),
              const SizedBox(height: 8),
              Builder(builder: (context) {
                final store = _storeForExtension(ext);
                final installed = _installedFor(ext.packageName);
                return Row(children: [
                  Expanded(child: Text(
                    installed?.reason ?? (installed == null ? 'Catalogue metadata only. Installation requires an Android APK and a valid repository signing key.' : 'Installed package status: ' + installed.status),
                    style: TextStyle(color: installed == null ? muted : theme.colorScheme.error, fontSize: 10),
                  )),
                  if (installed == null)
                    TextButton.icon(
                      onPressed: store == null || _installingPackages.contains(ext.packageName) ? null : () => _installExtension(store, ext),
                      icon: _installingPackages.contains(ext.packageName) ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.install_mobile_outlined, size: 16),
                      label: const Text('Install'),
                    ),
                ]);
              }),
            ]))],
          ));
        })),
    Container(width: double.infinity, margin: const EdgeInsets.fromLTRB(14, 0, 14, 12), padding: const EdgeInsets.all(11),
      decoration: BoxDecoration(color: accent.withOpacity(.10), borderRadius: BorderRadius.circular(12)),
      child: Text('Manga_kan reads repository catalogues (repo.json and index.pb). Installing or running extension APKs requires a compatible extension runtime; adding a repository alone does not enable that runtime.', style: TextStyle(color: muted, fontSize: 10, height: 1.4))),
  ]);
  }

}

class _Repository {
  const _Repository(this.name, this.url);
  final String name, url;
}
