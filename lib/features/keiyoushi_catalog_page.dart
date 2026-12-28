import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/keiyoushi_store.dart';
import '../sources/declarative_source_adapter.dart';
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
  final _sourcePackController = TextEditingController();
  final List<_Repository> _repositories = [];
  final Map<String, KeiyoushiStore> _stores = {};
  final Map<String, String> _errors = {};
  final SourceRegistry _extensionRegistry = SourceRegistry();
  List<ExtensionDescriptor> _installedExtensions = const [];
  List<DeclarativeSourceAdapter> _portableSources = const [];
  Map<String, Object?>? _extensionDiagnostics;
  String? _diagnosticsError;
  bool _diagnosticsLoading = false;
  bool _loading = true, _showNsfw = false;
  String _query = '';
  String _statusFilter = 'all';
  bool get _supportsApkInstall => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  @override
  void initState() { super.initState(); _restore(); _refreshInstalledExtensions(); _refreshPortableSources(); _refreshDiagnostics(); }
  @override
  void dispose() {
    _urlController.dispose(); _nameController.dispose(); _searchController.dispose(); _sourcePackController.dispose();
    if (widget.client == null) _client.close();
    super.dispose();
  }

  Future<void> _restore() async {
    final prefs = await SharedPreferences.getInstance();
    final values = prefs.getStringList(_repoKey) ?? const [];
    final initialValues = values.isEmpty
        ? const ['Keiyoushi|https://raw.githubusercontent.com/keiyoushi/extensions/repo/index.json']
        : values;
    if (!mounted) return;
    setState(() {
      _repositories.addAll(initialValues.map((value) {
        final parts = value.split('|');
        return _Repository(parts.length > 1 ? parts.first : '', parts.length > 1 ? parts.sublist(1).join('|') : parts.first);
      }).where((repo) => repo.url.isNotEmpty));
      _loading = false;
    });
    if (values.isEmpty) await _persist();
    for (final repo in List<_Repository>.from(_repositories)) { _refresh(repo); }
  }

  Future<void> _installExtension(KeiyoushiExtension extension) async {
    final store = _stores.values.cast<KeiyoushiStore?>().firstWhere(
      (candidate) => candidate?.extensions.any((item) => item.packageName == extension.packageName) ?? false,
      orElse: () => null,
    );
    if (extension.apkUrl.isEmpty) {
      _notice('This catalogue entry does not provide an APK download URL.');
      return;
    }
    final fingerprint = store?.signingKey.trim() ?? '';
    if (fingerprint.isEmpty) {
      _notice('This repository does not publish a signing fingerprint. Manga_kan cannot safely install this extension.');
      return;
    }
    try {
      _notice('Downloading and verifying ${extension.name}…');
      final result = await _extensionRegistry.installExtension(
        url: extension.apkUrl,
        packageName: extension.packageName,
        expectedSigningFingerprint: fingerprint,
      );
      final status = result['status']?.toString() ?? 'unknown';
      if (status == 'permission_required') {
        _notice('Allow Manga_kan to install unknown apps, then return here and tap Install again.');
      } else if (status == 'installer_opened') {
        _notice('Android installer opened for ${extension.name}. Complete installation, then return to refresh its status.');
      } else {
        _notice('Install request status: $status');
      }
    } catch (error) {
      _notice('Could not install ${extension.name}: $error');
    }
  }

  Future<void> _installPortableSource() async {
    final url = _sourcePackController.text.trim();
    if (url.isEmpty) return;
    try {
      await DeclarativeSourceAdapter.installFromUrl(url);
      _sourcePackController.clear();
      await _refreshPortableSources();
      _notice('Cross-platform source installed. Return to Explore; its source list will refresh automatically.');
    } catch (error) {
      _notice('Could not install source package: $error');
    }
  }

  Future<void> _refreshPortableSources() async {
    final sources = await DeclarativeSourceAdapter.loadInstalled();
    if (mounted) setState(() => _portableSources = sources);
  }

  Future<void> _removePortableSource(String id) async {
    await _extensionRegistry.removeInstalledSourcePack(id);
    await _refreshPortableSources();
    _notice('Source removed.');
  }

  Future<void> _refreshDiagnostics() async {
    if (!_supportsApkInstall) return;
    if (mounted) setState(() { _diagnosticsLoading = true; _diagnosticsError = null; });
    try {
      final result = await _extensionRegistry.getExtensionDiagnostics();
      if (mounted) setState(() { _extensionDiagnostics = result; _diagnosticsLoading = false; });
    } catch (error) {
      if (mounted) setState(() { _diagnosticsError = error.toString(); _diagnosticsLoading = false; });
    }
  }

  Future<void> _refreshInstalledExtensions() async {
    try {
      await _extensionRegistry.refreshExtensions();
      if (mounted) setState(() => _installedExtensions = _extensionRegistry.extensions);
    } catch (_) {
      if (mounted) setState(() => _installedExtensions = const []);
    }
  }

  Future<void> _trustInstalledExtension(ExtensionDescriptor extension) async {
    final fingerprint = extension.signingFingerprint?.trim() ?? '';
    if (fingerprint.isEmpty) {
      _notice('Cannot trust this package: no verifiable signing fingerprint was found.');
      return;
    }
    final approved = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Trust extension signing key?'),
        content: SelectableText(
          "This trusts the signing certificate for ${extension.name}. Only proceed if you trust the repository and its publisher.\n\nSHA-256: $fingerprint\n\nTrusting only approves this publisher's signing key. A compatible extension must also pass runtime loading before its sources become selectable.",
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Trust key')),
        ],
      ),
    );
    if (approved != true) return;
    try {
      await _extensionRegistry.trustExtensionFingerprint(fingerprint);
      await _refreshInstalledExtensions();
      _notice('Signing key trusted. Refresh the installed status to load compatible sources.');
    } catch (error) {
      _notice('Could not trust extension key: $error');
    }
  }

  bool _isVerifiedRepositoryFingerprint(String? fingerprint) {
    final normalized = fingerprint?.replaceAll(RegExp(r'[^a-fA-F0-9]'), '').toLowerCase() ?? '';
    if (normalized.length != 64) return false;
    return _stores.values.any((store) {
      final published = store.signingKey.replaceAll(RegExp(r'[^a-fA-F0-9]'), '').toLowerCase();
      return published.length == 64 && published == normalized;
    });
  }

  Future<void> _trustVerifiedFingerprint(String fingerprint) async {
    await _extensionRegistry.trustExtensionFingerprint(fingerprint);
    await _refreshInstalledExtensions();
    await _refreshDiagnostics();
    if (mounted) _notice('Verified repository signing key trusted. Extension loading was retried; check the runtime result below.');
  }

  ExtensionDescriptor? _installedFor(String packageName) {
    for (final item in _installedExtensions) {
      if (item.packageName == packageName) return item;
    }
    return null;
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
      final installed = _installedFor(e.packageName);
      final isReady = installed?.status == 'enabled' && installed?.runtimeSupported == true;
      final matchesStatus = switch (_statusFilter) {
        'installed' => installed != null,
        'not_installed' => installed == null,
        'attention' => installed != null && !isReady,
        _ => true,
      };
      final matchesQuery = q.isEmpty || e.name.toLowerCase().contains(q) ||
          e.packageName.toLowerCase().contains(q) ||
          e.sources.any((s) => s.name.toLowerCase().contains(q) || s.language.toLowerCase().contains(q));
      return matchesStatus && matchesQuery;
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = theme.colorScheme.primary;
    final panel = theme.colorScheme.surface;
    final muted = theme.colorScheme.onSurfaceVariant;
    return ListView(padding: EdgeInsets.zero, children: [
    Padding(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 12),
      child: Row(children: [
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Manga sources', style: TextStyle(fontSize: 21, fontWeight: FontWeight.w800)),
          SizedBox(height: 4),
          Text('Add the repositories you want to use.', style: TextStyle(color: muted, fontSize: 12)),
        ])),
        IconButton(tooltip: 'Refresh all', onPressed: _repositories.isEmpty ? () { _refreshInstalledExtensions(); _refreshDiagnostics(); } : () { for (final r in _repositories) { _refresh(r); } _refreshInstalledExtensions(); _refreshDiagnostics(); }, icon: const Icon(Icons.refresh_rounded)),
      ]),
    ),
    if (_supportsApkInstall) Padding(
      padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
      child: Card(
        color: panel,
        child: ExpansionTile(
          initiallyExpanded: true,
          leading: Icon(Icons.troubleshoot_rounded, color: accent),
          title: const Text('Installed extension diagnostics', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
          subtitle: Text(
            _diagnosticsLoading ? 'Scanning Android packages…' :
            _diagnosticsError != null ? 'Diagnostic scan failed' :
            _extensionDiagnostics == null ? 'Not scanned yet' :
            '${_extensionDiagnostics!['candidateCount'] ?? 0} extension-like packages found · ${_extensionDiagnostics!['packageCount'] ?? 0} packages visible',
            style: TextStyle(color: muted, fontSize: 10),
          ),
          trailing: IconButton(
            tooltip: 'Rescan installed packages',
            onPressed: _diagnosticsLoading ? null : _refreshDiagnostics,
            icon: const Icon(Icons.refresh_rounded),
          ),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
              child: Builder(builder: (context) {
                final diagnostic = _extensionDiagnostics;
                final rows = (diagnostic?['candidates'] as List? ?? const [])
                    .whereType<Map>()
                    .map((item) => item.map((key, value) => MapEntry(key.toString(), value)))
                    .toList(growable: false);
                if (_diagnosticsLoading) return const LinearProgressIndicator();
                if (_diagnosticsError != null) return SelectableText(_diagnosticsError!, style: TextStyle(color: theme.colorScheme.error, fontSize: 11));
                if (diagnostic == null) return Text('No diagnostic data returned.', style: TextStyle(color: muted, fontSize: 11));
                return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Text('QUERY_ALL_PACKAGES: ${diagnostic['queryAllPackagesPermission'] == true ? 'available' : 'not confirmed'}',
                    style: TextStyle(color: muted, fontSize: 10)),
                  const SizedBox(height: 6),
                  if (rows.isEmpty)
                    Text('Android returned no packages matching extension, Mihon or Tachiyomi identifiers. This points to package visibility or extension package naming.',
                      style: TextStyle(color: theme.colorScheme.error, fontSize: 11))
                  else
                    ...rows.map((item) {
                      final fingerprint = item['fingerprint']?.toString();
                      final recognized = item['recognized'] == true;
                      final loaded = item['loaded'] == true;
                      return Container(
                        margin: const EdgeInsets.only(top: 7),
                        padding: const EdgeInsets.all(9),
                        decoration: BoxDecoration(
                          border: Border.all(color: theme.colorScheme.outlineVariant),
                          borderRadius: BorderRadius.circular(9),
                        ),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(item['label']?.toString() ?? item['packageName']?.toString() ?? 'Unknown package',
                            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
                          SelectableText(item['packageName']?.toString() ?? '', style: TextStyle(color: muted, fontSize: 10)),
                          Text('Recognized: ${recognized ? 'yes' : 'no'} · Runtime loaded: ${loaded ? 'yes' : 'no'} · Trusted: ${item['trusted'] == true ? 'yes' : 'no'}',
                            style: TextStyle(color: loaded ? theme.colorScheme.tertiary : theme.colorScheme.error, fontSize: 10)),
                          Text('Version: ${item['version'] ?? 'unknown'} · API: ${item['apiVersion'] ?? 'unknown'} · Feature: ${item['declaresFeature'] == true ? 'yes' : 'no'}',
                            style: TextStyle(color: muted, fontSize: 10)),
                          Text('Entry point: ${item['sourceClass'] ?? item['sourceFactory'] ?? 'missing'}',
                            style: TextStyle(color: muted, fontSize: 10)),
                          if (fingerprint != null && fingerprint.isNotEmpty)
                            SelectableText('SHA-256: $fingerprint', style: TextStyle(color: muted, fontSize: 9)),
                          if (item['loadError'] != null)
                            SelectableText('Load error: ${item['loadError']}', style: TextStyle(color: theme.colorScheme.error, fontSize: 10)),
                          if (item['trusted'] != true && fingerprint != null && _isVerifiedRepositoryFingerprint(fingerprint))
                            Align(
                              alignment: Alignment.centerLeft,
                              child: Padding(
                                padding: const EdgeInsets.only(top: 5),
                                child: OutlinedButton.icon(
                                  onPressed: () => _trustVerifiedFingerprint(fingerprint),
                                  icon: const Icon(Icons.verified_user_outlined, size: 15),
                                  label: const Text('Trust verified repository key'),
                                ),
                              ),
                            ),
                        ]),
                      );
                    }),
                  const SizedBox(height: 8),
                  Text('Send a screenshot of this expanded panel. It reports Android package IDs, signing keys, extension metadata and runtime loading state.',
                    style: TextStyle(color: muted, fontSize: 10)),
                ]);
              }),
            ),
          ],
        ),
      ),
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
    if (_portableSources.isNotEmpty) Padding(padding: const EdgeInsets.fromLTRB(18, 10, 18, 2), child: Text('INSTALLED CROSS-PLATFORM SOURCES', style: TextStyle(color: accent, fontSize: 10, letterSpacing: 1, fontWeight: FontWeight.w800))),
    if (_portableSources.isNotEmpty) ..._portableSources.map((source) => Card(color: panel, margin: const EdgeInsets.symmetric(horizontal: 14, vertical: 3), child: ListTile(
      dense: true, leading: Icon(Icons.check_circle_outline, color: theme.colorScheme.tertiary),
      title: Text(source.name, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
      subtitle: Text(source.id + ' · ' + source.language, style: TextStyle(color: muted, fontSize: 10)),
      trailing: IconButton(tooltip: 'Remove source', onPressed: () => _removePortableSource(source.id), icon: const Icon(Icons.delete_outline)),
    ))),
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
    Padding(padding: const EdgeInsets.fromLTRB(14, 0, 14, 8), child: Wrap(spacing: 6, runSpacing: 4, children: [
      for (final entry in const [('all', 'All'), ('installed', 'Installed'), ('not_installed', 'Not installed'), ('attention', 'Needs attention')])
        ChoiceChip(
          label: Text(entry.$2),
          selected: _statusFilter == entry.$1,
          onSelected: (_) => setState(() => _statusFilter = entry.$1),
          visualDensity: VisualDensity.compact,
        ),
    ])),
    _extensions.isEmpty
      ? Padding(padding: const EdgeInsets.symmetric(vertical: 36), child: Center(child: Text(_repositories.isEmpty ? 'Add a repository to browse extensions.' : 'No extensions loaded yet.', style: TextStyle(color: muted, fontSize: 12))))
      : ListView.builder(shrinkWrap: true, physics: const NeverScrollableScrollPhysics(), padding: const EdgeInsets.fromLTRB(14, 4, 14, 24), itemCount: _extensions.length, itemBuilder: (context, i) {
          final ext = _extensions[i];
          return Card(color: panel, child: ExpansionTile(
            leading: CircleAvatar(backgroundColor: accent.withOpacity(.16), child: Text(ext.name.isEmpty ? '?' : ext.name[0].toUpperCase(), style: TextStyle(color: accent))),
            title: Text(ext.name, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
            subtitle: Builder(builder: (context) {
              final installed = _installedFor(ext.packageName);
              final state = installed == null ? 'Not installed' : (installed.status == 'enabled' && installed.runtimeSupported ? 'Installed · ready to use' : 'Installed · needs attention');
              return Text(ext.sources.length.toString() + ' sources · ' + ext.versionName + ' · ' + state + ' · ' + ext.packageName, maxLines: 3, overflow: TextOverflow.ellipsis, style: TextStyle(color: installed == null ? muted : (installed.status == 'enabled' && installed.runtimeSupported ? theme.colorScheme.tertiary : theme.colorScheme.error), fontSize: 10));
            }),
            children: [Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 14), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Version ${ext.versionCode} · API ${ext.extensionLib}', style: TextStyle(color: accent, fontSize: 10)),
              const SizedBox(height: 8),
              ...ext.sources.map((s) => ListTile(dense: true, contentPadding: EdgeInsets.zero, leading: const Icon(Icons.menu_book_outlined, size: 16), title: Text(s.name, style: const TextStyle(fontSize: 11)), subtitle: Text(s.language + ' · ' + s.homeUrl, style: TextStyle(fontSize: 9, color: muted)))),
              const SizedBox(height: 8),
              Builder(builder: (context) {
                final installed = _installedFor(ext.packageName);
                final store = _stores.values.cast<KeiyoushiStore?>().firstWhere(
                  (candidate) => candidate?.extensions.any((item) => item.packageName == ext.packageName) ?? false,
                  orElse: () => null,
                );
                final canInstall = ext.apkUrl.isNotEmpty && (store?.signingKey.trim().isNotEmpty ?? false);
                return Wrap(spacing: 8, runSpacing: 6, children: [
                  if (installed == null && _supportsApkInstall)
                    FilledButton.icon(
                      onPressed: canInstall ? () => _installExtension(ext) : null,
                      icon: const Icon(Icons.download_rounded, size: 16),
                      label: const Text('Install extension'),
                    )
                  else
                    OutlinedButton.icon(
                      onPressed: () => _refreshInstalledExtensions(),
                      icon: const Icon(Icons.refresh_rounded, size: 16),
                      label: const Text('Refresh installed status'),
                    ),
                  if (installed?.status == 'untrusted' && (installed?.signingFingerprint?.isNotEmpty ?? false))
                    FilledButton.tonalIcon(
                      onPressed: () => _trustInstalledExtension(installed!),
                      icon: const Icon(Icons.verified_user_outlined, size: 16),
                      label: const Text('Trust signing key'),
                    ),
                  if (installed == null && !_supportsApkInstall)
                    Text('APK extensions are Android-only. Use a portable source package to install this source on iOS.', style: TextStyle(color: muted, fontSize: 10)),
                  if (!canInstall && installed == null && _supportsApkInstall)
                    Text('Install unavailable: missing APK URL or repository signing fingerprint.',
                      style: TextStyle(color: theme.colorScheme.error, fontSize: 10)),
                ]);
              }),
              Builder(builder: (context) {
                final installed = _installedFor(ext.packageName);
                return Align(alignment: Alignment.centerLeft, child: Text(
                  installed?.reason ?? (installed == null ? 'Not installed. Install this extension to make its sources available on Android.' : (installed.status == 'enabled' && installed.runtimeSupported ? 'Installed and ready. Its catalogue sources can be selected from Explore.' : 'Installed, but it needs attention before its sources can be selected.')),
                  style: TextStyle(
                    color: installed == null ? muted : installed.status == 'enabled' && installed.runtimeSupported
                        ? theme.colorScheme.tertiary : theme.colorScheme.error,
                    fontSize: 10,
                  ),
                ));
              }),
              Builder(builder: (context) {
                final installed = _installedFor(ext.packageName);
                if (installed == null) return const SizedBox.shrink();
                final api = installed.extensionLibVersion ?? 'unknown';
                final sourceClass = installed.sourceClass;
                return Padding(
                  padding: const EdgeInsets.only(top: 5),
                  child: Text(
                    'API: $api · Source class: ${sourceClass?.isNotEmpty == true ? sourceClass : 'missing'} · Runtime: ${installed.runtimeSupported ? 'available' : 'not available'}',
                    style: TextStyle(color: muted, fontSize: 9),
                  ),
                );
              }),
            ]))],
          ));
        }),
    Padding(padding: const EdgeInsets.fromLTRB(14, 12, 14, 4), child: Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(14), border: Border.all(color: accent.withOpacity(.18))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('CROSS-PLATFORM SOURCE PACKAGE', style: TextStyle(color: accent, fontSize: 10, letterSpacing: 1, fontWeight: FontWeight.w800)),
        const SizedBox(height: 5),
        Text('Install data-only source definitions on Android and iOS. No APK or downloaded code is executed.', style: TextStyle(color: muted, fontSize: 10)),
        TextField(controller: _sourcePackController, keyboardType: TextInputType.url, decoration: const InputDecoration(labelText: 'HTTPS source package URL', hintText: 'https://example.com/source.json')),
        const SizedBox(height: 6),
        Align(alignment: Alignment.centerRight, child: FilledButton.icon(onPressed: _installPortableSource, icon: const Icon(Icons.install_mobile), label: const Text('Install source'))),
      ]),
    )),
    Container(width: double.infinity, margin: const EdgeInsets.fromLTRB(14, 0, 14, 12), padding: const EdgeInsets.all(11),
      decoration: BoxDecoration(color: accent.withOpacity(.10), borderRadius: BorderRadius.circular(12)),
      child: Text('Manga_Kan supports portable, data-only source packages on Android and iOS. Mihon/Tachiyomi APK extensions remain Android-only and require a compatible runtime; adding a catalogue repository does not make its APK executable.', style: TextStyle(color: muted, fontSize: 10, height: 1.4))),
  ]);
  }

}

class _Repository {
  const _Repository(this.name, this.url);
  final String name, url;
}
