/// 1:1 port of `mediatracker-ui/src/features/settings/SettingsModal.svelte` (Tab: "sources").
///
/// Configure offline databases, the proxy, and source connectivity and credentials.
library;

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../shared/api/api.dart';
import '../../../shared/api/offline_mode.dart';
import '../../../shared/api/server_connections.dart';
import '../../../shared/i18n/index.dart';
import '../../../shared/theme/tsundoku_tokens.dart';
import '../../../shared/types/dtos.dart';
import '../../../shared/types/models.dart';
import '../../../shared/ui/badge.dart';
import '../../../shared/ui/confirm_dialog.dart';
import '../../../shared/ui/popover_menu.dart';
import '../../../shared/ui/segmented_control.dart';
import '../../../shared/ui/text_field.dart';
import '../../../shared/ui/toast.dart';
import '../settings_layout.dart';

enum SourcesTabSection { all, providers, network }

class SourcesTab extends ConsumerStatefulWidget {
  final void Function(String sourceId, String? type)? onTestSearch;

  final bool embedded;
  final SourcesTabSection section;

  const SourcesTab({
    super.key,
    this.onTestSearch,
    this.embedded = false,
    this.section = SourcesTabSection.all,
  });

  @override
  ConsumerState<SourcesTab> createState() => _SourcesTabState();
}

class _SourcesTabState extends ConsumerState<SourcesTab> {
  // Offline Databases State
  OfflineDatabasesSummaryDto? _offlineSummary;
  bool _offlineLoading = false;
  String? _offlineLoadError;
  bool _offlineReindexing = false;
  bool _offlineModeToggling = false;
  String _deletingDump = '';

  // Proxy Settings State
  ProxySettings? _proxySettings;
  bool _proxyEnabled = false;
  final TextEditingController _proxyUrlController = TextEditingController();
  final TextEditingController _proxyUsernameController =
      TextEditingController();
  final TextEditingController _proxyPasswordController =
      TextEditingController();
  bool _proxyPasswordDirty = false;
  int _proxyPasswordRevision = 0;
  int _proxyTestRevision = 0;
  bool _savingProxy = false;
  bool _testingProxy = false;
  ProxyTestResult? _proxyTestResult;
  String? _proxyLoadError;
  ({String id, bool value})? _pendingProxied;

  // Sources State
  List<SourceInfo> _sources = [];
  bool _sourcesLoading = false;
  String? _sourcesError;
  String _sourceKindFilter = 'api'; // 'api' | 'scraper'
  String _selectedTypeFilter = 'all'; // 'all' | 'anime' | 'manga' | ...
  final _pendingEnabled = <String, bool>{};
  final _testingSources = <String>{};
  final Map<String, ConnectionTestResult> _testResults = {};
  String _savingKey = '';
  final Map<String, TextEditingController> _keyControllers = {};
  final Map<String, bool> _showKeys = {};
  final Map<String, String> _keyErrors = {};
  final Map<String, String> _keySuccess = {};
  bool _detectingSocialLib = false;
  bool _showSocialLibManualToken = false;
  bool _detectingSimkl = false;
  bool _autoDetectAttempted = false;
  bool _providersStarted = false;
  bool _networkStarted = false;

  bool get _showsProviders => widget.section != SourcesTabSection.network;
  bool get _showsNetwork => widget.section != SourcesTabSection.providers;
  bool get _proxyMutationBusy => _savingProxy || _pendingProxied != null;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(_loadProxySettings());
      _loadVisibleSection();
    });
  }

  @override
  void didUpdateWidget(covariant SourcesTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.section == widget.section) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _loadVisibleSection();
    });
  }

  @override
  void dispose() {
    _proxyUrlController.dispose();
    _proxyUsernameController.dispose();
    _proxyPasswordController.dispose();
    for (final c in _keyControllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _loadVisibleSection() {
    if (_showsNetwork && !_networkStarted) {
      _networkStarted = true;
      unawaited(_loadOfflineDatabases());
      if (!ref.read(offlineModeProvider).loading) {
        unawaited(ref.read(offlineModeProvider.notifier).init());
      }
    }
    if (_showsProviders && !_providersStarted) {
      _providersStarted = true;
      if (_sources.isEmpty) {
        unawaited(_loadSources());
      } else {
        _startBrowserDetection(_sources);
      }
    }
  }

  TextEditingController _getKeyController(String sourceId) {
    return _keyControllers.putIfAbsent(sourceId, () => TextEditingController());
  }

  void _toast({
    required String title,
    required String description,
    ToastType type = ToastType.info,
  }) {
    if (!mounted) return;
    ref
        .read(toastStoreProvider.notifier)
        .show(ToastOptions(title: title, description: description, type: type));
  }

  // ── Offline Databases ────────────────────────────────────────────────────────

  Future<void> _loadOfflineDatabases() async {
    if (!mounted || _offlineLoading) return;
    setState(() {
      _offlineLoading = true;
      _offlineLoadError = null;
    });
    try {
      final summary = await ref.read(apiClientProvider).getOfflineDatabases();
      if (mounted) {
        setState(() => _offlineSummary = summary);
        final needsSourceStatus = summary.databases.any(
          (db) =>
              db.isActive &&
              !_sources.any((source) => source.id == 'offline:${db.fileName}'),
        );
        if (needsSourceStatus && (!_showsProviders || _sources.isNotEmpty)) {
          unawaited(_loadSources(forceRefresh: _sources.isNotEmpty));
        }
      }
    } catch (e) {
      if (mounted) {
        setState(
          () => _offlineLoadError = errorMessage(e, ref.read(i18nProvider)),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _offlineLoading = false);
      }
    }
  }

  Future<void> _handleReindexOffline(Translations t) async {
    if (_offlineReindexing || _offlineLoading) return;
    setState(() => _offlineReindexing = true);
    try {
      await ref.read(apiClientProvider).reindexOfflineDatabases();
      _toast(
        title: t.settingsModal.sources.offline.reindexToast,
        description: t.toast.descSaved,
        type: ToastType.success,
      );
      await _loadOfflineDatabases();
    } catch (e) {
      _toast(
        title: t.toast.actionFailed,
        description: errorMessage(e, t.locale),
        type: ToastType.error,
      );
    } finally {
      if (mounted) {
        setState(() => _offlineReindexing = false);
      }
    }
  }

  Future<void> _handleToggleOfflineMode(Translations t) async {
    final offlineState = ref.read(offlineModeProvider);
    if (_offlineModeToggling || offlineState.loading) return;
    setState(() => _offlineModeToggling = true);
    try {
      await ref
          .read(offlineModeProvider.notifier)
          .toggle(!offlineState.isOffline);
    } catch (e) {
      _toast(
        title: t.toast.actionFailed,
        description: errorMessage(e, t.locale),
        type: ToastType.error,
      );
    } finally {
      if (mounted) {
        setState(() => _offlineModeToggling = false);
      }
    }
  }

  Future<void> _handleDeleteDump(
    OfflineDatabaseStatusDto db,
    Translations t,
  ) async {
    if (_deletingDump.isNotEmpty || db.sourceDumpFileName == null) return;
    final confirmed = await confirmAction(
      ref,
      ConfirmRequest(
        key: 'delete-source-dump',
        title: t.settingsModal.sources.offline.deleteDumpConfirm(
          file: db.sourceDumpFileName!,
        ),
        confirmLabel: t.settingsModal.sources.offline.confirmDeleteBtn,
        danger: true,
      ),
    );
    if (!confirmed || !mounted || _deletingDump.isNotEmpty) return;

    setState(() => _deletingDump = db.fileName);
    try {
      await ref
          .read(apiClientProvider)
          .deleteOfflineDatabaseDump(db.sourceDumpFileName!);
      _toast(
        title: t.settingsModal.sources.offline.deleteDumpDone,
        description: t.toast.descSaved,
        type: ToastType.success,
      );
      await _loadOfflineDatabases();
    } catch (e) {
      _toast(
        title: t.toast.actionFailed,
        description: errorMessage(e, t.locale),
        type: ToastType.error,
      );
    } finally {
      if (mounted) {
        setState(() => _deletingDump = '');
      }
    }
  }

  // ── Proxy Settings ──────────────────────────────────────────────────────────

  String get _proxyUrl => _proxyUrlController.text.trim();

  String? get _proxyUsername {
    final username = _proxyUsernameController.text.trim();
    return username.isEmpty ? null : username;
  }

  bool get _hasProxyEdits =>
      _proxySettings != null &&
      (_proxyEnabled != _proxySettings!.enabled ||
          _proxyUrl != _proxySettings!.proxyUrl ||
          _proxyUsername != _proxySettings!.username ||
          _proxyPasswordDirty);

  void _editProxy({bool password = false}) {
    setState(() {
      if (password) {
        _proxyPasswordDirty = true;
        _proxyPasswordRevision++;
      }
      _proxyTestRevision++;
      _proxyTestResult = null;
    });
  }

  Future<void> _loadProxySettings() async {
    if (_proxyLoadError != null) setState(() => _proxyLoadError = null);
    try {
      final settings = await ref.read(apiClientProvider).getProxySettings();
      if (!mounted) return;
      setState(() {
        _proxySettings = settings;
        _proxyEnabled = settings.enabled;
        _proxyUrlController.text = settings.proxyUrl;
        _proxyUsernameController.text = settings.username ?? '';
        _proxyPasswordController.clear();
        _proxyPasswordDirty = false;
      });
    } catch (e) {
      if (mounted) {
        setState(
          () => _proxyLoadError = errorMessage(e, ref.read(i18nProvider)),
        );
      }
    }
  }

  Future<void> _handleSaveProxy(Translations t) async {
    if (_proxyMutationBusy || !_hasProxyEdits) return;
    final input = SaveProxySettingsInput(
      enabled: _proxyEnabled,
      proxyUrl: _proxyUrl,
      username: _proxyUsername,
      password: _proxyPasswordDirty ? _proxyPasswordController.text : null,
      proxiedSources: _proxySettings!.proxiedSources,
    );
    final passwordRevision = _proxyPasswordRevision;
    setState(() => _savingProxy = true);
    try {
      final res = await ref.read(apiClientProvider).saveProxySettings(input);
      if (mounted) {
        setState(() {
          _proxySettings = ProxySettings(
            enabled: res.enabled,
            proxyUrl: input.proxyUrl,
            username: input.username,
            hasPassword: res.hasPassword,
            maskedPassword: res.maskedPassword,
            proxiedSources: res.proxiedSources,
          );
          if (_proxyEnabled == input.enabled) _proxyEnabled = res.enabled;
          if (_proxyPasswordRevision == passwordRevision) {
            _proxyPasswordController.clear();
            _proxyPasswordDirty = false;
          }
          _applyProxyAssignments(res.proxiedSources);
          _proxyTestRevision++;
          _proxyTestResult = null;
        });
      }
      _toast(
        title: t.settingsModal.sources.proxy.savedToast,
        description: t.toast.descSaved,
        type: ToastType.success,
      );
    } catch (e) {
      _toast(
        title: t.toast.actionFailed,
        description: errorMessage(e, t.locale),
        type: ToastType.error,
      );
    } finally {
      if (mounted) {
        setState(() => _savingProxy = false);
      }
    }
  }

  Future<void> _handleTestProxy(Translations t) async {
    if (_testingProxy || _savingProxy || _proxyUrl.isEmpty) return;
    final testRevision = _proxyTestRevision;
    setState(() {
      _testingProxy = true;
      _proxyTestResult = null;
    });
    try {
      final res = await ref
          .read(apiClientProvider)
          .testProxy(
            proxyUrl: _proxyUrl,
            username: _proxyUsername,
            password: _proxyPasswordDirty
                ? (_proxyPasswordController.text.isEmpty
                      ? null
                      : _proxyPasswordController.text)
                : null,
            useStoredPassword:
                !_proxyPasswordDirty && (_proxySettings?.hasPassword == true),
          );
      if (!mounted || testRevision != _proxyTestRevision) return;
      setState(() => _proxyTestResult = res);
      _toast(
        title: res.success
            ? t.settingsModal.sources.proxy.testOk
            : t.settingsModal.sources.proxy.testFailed,
        description: res.success
            ? '${res.message} (${t.settingsModal.sources.proxy.latency(value: res.latencyMs)})'
            : res.message,
        type: res.success ? ToastType.success : ToastType.error,
      );
    } catch (e) {
      if (!mounted || testRevision != _proxyTestRevision) return;
      _toast(
        title: t.toast.actionFailed,
        description: errorMessage(e, t.locale),
        type: ToastType.error,
      );
    } finally {
      if (mounted) {
        setState(() => _testingProxy = false);
      }
    }
  }

  void _applyProxyAssignments(List<String> ids) {
    final assignments = ids.map((id) => id.toLowerCase()).toSet();
    _sources = [
      for (final source in _sources)
        if (source.id == 'offline' || source.id.startsWith('offline:'))
          source
        else
          source.copyWith(
            isProxied: assignments.contains(source.id.toLowerCase()),
          ),
    ];
  }

  Future<void> _handleToggleSourceProxy(
    SourceInfo source,
    Translations t,
  ) async {
    if (_proxyMutationBusy || _proxySettings?.proxyUrl.isNotEmpty != true) {
      return;
    }
    final proxied = source.isProxied != true;
    setState(() => _pendingProxied = (id: source.id, value: proxied));
    try {
      final res = await ref
          .read(apiClientProvider)
          .toggleSourceProxy(source.id, proxied);
      if (mounted) {
        setState(() {
          _applyProxyAssignments(res.proxiedSources);
          _proxySettings = _proxySettings?.copyWith(
            proxiedSources: res.proxiedSources,
          );
          _testResults.remove(source.id);
        });
      }
      _toast(
        title: t.settingsModal.sources.proxy.perSourceToggleStatus(
          source: source.name,
          status: res.isProxied ? 'ON' : 'OFF',
        ),
        description: t.toast.descSaved,
        type: ToastType.success,
      );
    } catch (e) {
      _toast(
        title: errorMessage(e, t.locale),
        description: t.toast.actionFailed,
        type: ToastType.error,
      );
    } finally {
      if (mounted) {
        setState(() => _pendingProxied = null);
      }
    }
  }

  // ── Sources List ────────────────────────────────────────────────────────────

  Future<void> _loadSources({bool forceRefresh = false}) async {
    if (!mounted || _sourcesLoading) return;
    setState(() {
      _sourcesLoading = true;
      _sourcesError = null;
    });
    try {
      final res = await ref
          .read(apiClientProvider)
          .getSources(forceRefresh: forceRefresh);
      if (!mounted) return;
      setState(() {
        _sources = forceRefresh && _sources.isNotEmpty
            ? [
                ..._sources.where(
                  (source) => !source.id.startsWith('offline:'),
                ),
                ...res.where((source) => source.id.startsWith('offline:')),
              ]
            : res;
      });
      if (_showsProviders) _startBrowserDetection(res);
    } catch (e) {
      if (mounted) {
        setState(() => _sourcesError = errorMessage(e, ref.read(i18nProvider)));
      }
    } finally {
      if (mounted) {
        setState(() => _sourcesLoading = false);
      }
    }
  }

  void _startBrowserDetection(List<SourceInfo> sources) {
    if (_autoDetectAttempted ||
        !ref.read(serverConnectionsProvider).isLocalServer) {
      return;
    }
    _autoDetectAttempted = true;
    unawaited(_autoDetectBrowserSessions(sources, ref.read(tProvider)));
  }

  Future<void> _autoDetectBrowserSessions(
    List<SourceInfo> sources,
    Translations t,
  ) async {
    if (sources.any((source) => source.id == 'sociallib' && !source.hasKey)) {
      await _detectBrowserSession('sociallib', t, automatic: true);
    }
    if (mounted &&
        sources.any((source) => source.id == 'simkl' && !source.hasSession)) {
      await _detectBrowserSession('simkl', t, automatic: true);
    }
  }

  Future<void> _handleToggleSource(SourceInfo source, Translations t) async {
    // The server updates a single persisted list of disabled sources.
    if (_pendingEnabled.isNotEmpty || _sourcesLoading) return;
    final nextState = !source.isEnabled;
    setState(() => _pendingEnabled[source.id] = nextState);
    try {
      final res = await ref
          .read(apiClientProvider)
          .toggleSourceEnabled(source.id, nextState);
      if (!mounted) return;
      setState(() {
        _sources = [
          for (final item in _sources)
            item.id == source.id
                ? item.copyWith(isEnabled: res.isEnabled)
                : item,
        ];
      });
      _toast(
        title: res.isEnabled
            ? t.settingsModal.sources.sourceEnabledStatus(source: source.name)
            : t.settingsModal.sources.sourceDisabledStatus(source: source.name),
        description: t.toast.descSaved,
        type: ToastType.success,
      );
    } catch (e) {
      if (!mounted) return;
      _toast(
        title: t.toast.actionFailed,
        description: errorMessage(e, t.locale),
        type: ToastType.error,
      );
    } finally {
      if (mounted) {
        setState(() => _pendingEnabled.remove(source.id));
      }
    }
  }

  Future<void> _handleTestSource(String sourceId, Translations t) async {
    if (_testingSources.contains(sourceId)) return;
    setState(() {
      _testingSources.add(sourceId);
      _testResults.remove(sourceId);
    });
    try {
      final res = await ref
          .read(apiClientProvider)
          .testSourceConnection(sourceId);
      if (mounted) {
        setState(() => _testResults[sourceId] = res);
      }
      if (!res.success) {
        _toast(
          title: res.message.isNotEmpty
              ? res.message
              : t.settingsModal.sources.testFailed,
          description: t.toast.descRetry,
          type: ToastType.error,
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _testResults[sourceId] = ConnectionTestResult(
            success: false,
            latencyMs: 0,
            message: errorMessage(e, t.locale),
          );
        });
      }
      _toast(
        title: t.toast.actionFailed,
        description: errorMessage(e, t.locale),
        type: ToastType.error,
      );
    } finally {
      if (mounted) {
        setState(() => _testingSources.remove(sourceId));
      }
    }
  }

  Future<void> _handleSaveKey(String sourceId, Translations t) async {
    if (_savingKey.isNotEmpty ||
        (sourceId == 'sociallib' && _detectingSocialLib)) {
      return;
    }
    final controller = _getKeyController(sourceId);
    final submittedText = controller.text;
    final key = submittedText.trim();
    setState(() {
      _savingKey = sourceId;
      _keyErrors.remove(sourceId);
      _keySuccess.remove(sourceId);
    });

    try {
      final res = await ref
          .read(apiClientProvider)
          .saveSourceKey(sourceId, key);
      if (mounted) {
        setState(() {
          _keySuccess[sourceId] = t.settingsModal.sources.saved;
          _sources = _sources.map((s) {
            if (s.id == sourceId) {
              return s.copyWith(
                hasKey: res.hasKey,
                isConfigured: !s.requiresApiKey || res.hasKey,
                maskedKey: res.maskedKey,
              );
            }
            return s;
          }).toList();
          if (controller.text == submittedText) controller.clear();
          _testResults.remove(sourceId);
        });
      }
      _toast(
        title: t.settingsModal.sources.saved,
        description: t.toast.descSaved,
        type: ToastType.success,
      );
    } catch (e) {
      if (mounted) {
        setState(
          () => _keyErrors[sourceId] = errorMessage(e, ref.read(i18nProvider)),
        );
      }
      _toast(
        title: t.toast.actionFailed,
        description: errorMessage(e, t.locale),
        type: ToastType.error,
      );
    } finally {
      if (mounted) {
        setState(() => _savingKey = '');
      }
    }
  }

  Future<void> _detectBrowserSession(
    String sourceId,
    Translations t, {
    bool automatic = false,
  }) async {
    final socialLib = sourceId == 'sociallib';
    if (_detectingSocialLib ||
        _detectingSimkl ||
        (socialLib && _savingKey == sourceId) ||
        !ref.read(serverConnectionsProvider).isLocalServer) {
      return;
    }
    setState(() {
      _detectingSocialLib = socialLib;
      _detectingSimkl = !socialLib;
    });
    try {
      final api = ref.read(apiClientProvider);
      final res = await (socialLib
          ? api.detectMangalibBrowserSession()
          : api.detectSimklBrowserSession());
      if (!mounted) return;
      final session = t.settingsModal.sources.browserSession;
      final provider = socialLib ? 'MangaLib' : 'Simkl';
      if (res != null && res.success) {
        await _refreshSessionSource(api, sourceId);
        if (!automatic) {
          _toast(
            title: session.detected(source: provider),
            description: t.toast.descSaved,
            type: ToastType.success,
          );
        }
      } else if (!automatic) {
        _toast(
          title: res?.message ?? session.notFound(source: provider),
          description: session.fallbackHint(
            site: socialLib ? 'lib.social' : 'simkl.com',
          ),
          type: ToastType.warning,
        );
      }
    } catch (e) {
      if (!automatic) {
        _toast(
          title: t.toast.actionFailed,
          description: errorMessage(e, t.locale),
          type: ToastType.error,
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _detectingSocialLib = false;
          _detectingSimkl = false;
        });
      }
    }
  }

  Future<void> _refreshSessionSource(TsundokuApi api, String sourceId) async {
    final refreshed = await api.getSources();
    final session = refreshed
        .where((source) => source.id == sourceId)
        .firstOrNull;
    if (!mounted || session == null) return;
    setState(() {
      _sources = [
        for (final source in _sources)
          if (source.id != sourceId)
            source
          else if (sourceId == 'sociallib')
            source.copyWith(
              hasKey: session.hasKey,
              maskedKey: session.maskedKey,
              hasSession: session.hasSession,
              maskedSession: session.maskedSession,
              userId: session.userId,
            )
          else
            source.copyWith(
              hasSession: session.hasSession,
              maskedSession: session.maskedSession,
            ),
      ];
    });
  }

  // ── Helpers ─────────────────────────────────────────────────────────────────

  static String _formatBytes(int bytes) {
    if (bytes <= 0) return '0 B';
    const suffixes = ['B', 'KB', 'MB', 'GB', 'TB'];
    var i = 0;
    double d = bytes.toDouble();
    while (d >= 1024 && i < suffixes.length - 1) {
      d /= 1024;
      i++;
    }
    return '${d.toStringAsFixed(i == 0 ? 0 : 1)} ${suffixes[i]}';
  }

  static IconData _getOfflineDbIcon(String type, String name) {
    final lower = '$type $name'.toLowerCase();
    if (lower.contains('manga') ||
        lower.contains('comic') ||
        lower.contains('ranobe')) {
      return LucideIcons.bookOpen;
    }
    if (lower.contains('anime')) return LucideIcons.film;
    if (lower.contains('game')) return LucideIcons.gamepad2;
    if (lower.contains('book')) return LucideIcons.book;
    return LucideIcons.database;
  }

  static ({Color accent, Color border, Color surface, Color text}) _sourceTheme(
    String sourceId,
    TsundokuTheme theme,
  ) {
    final st = theme.sourceTheme(sourceId);
    return (
      accent: st.accent,
      border: st.border,
      surface: st.surface,
      text: st.text,
    );
  }

  static String _categoryLabel(String key, Translations t) {
    return switch (key) {
      'anime' => t.navigation.anime,
      'manga' => t.types.manga,
      'movie' => t.types.movie,
      'tvshow' => t.types.tvshow,
      'game' => t.types.game,
      'book' => t.types.book,
      _ => key,
    };
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(tProvider);
    final theme = TsundokuTheme.of(context);
    final visibleSources = _sources.where((s) {
      if (s.id == 'offline' || s.id.startsWith('offline:')) return false;
      if (_sourceKindFilter == 'api' && s.isScraper) return false;
      if (_sourceKindFilter == 'scraper' && !s.isScraper) return false;
      if (_selectedTypeFilter != 'all' &&
          !s.mediaTypes.contains(_selectedTypeFilter)) {
        return false;
      }
      return true;
    }).toList();
    final filteredSources = [
      ...visibleSources.where((s) => s.isEnabled),
      ...visibleSources.where((s) => !s.isEnabled),
    ];

    return SettingsTabLayout(
      embedded: widget.embedded,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_showsNetwork) ...[
            _buildOfflineDatabasesBlock(
              t,
              theme,
              ref.watch(offlineModeProvider),
            ),
            const Divider(height: 32),
            _buildProxyBlock(t, theme, _proxyUrl.isNotEmpty),
          ],
          if (widget.section == SourcesTabSection.all)
            const SizedBox(height: 24),
          if (_showsProviders) ...[
            _buildSourcesHeader(t, theme),
            const SizedBox(height: 16),
            if (!_showsNetwork && _proxyLoadError != null)
              _buildLoadError(_proxyLoadError!, t, _loadProxySettings),
            _buildSourcesList(
              t,
              theme,
              filteredSources,
              _proxySettings?.proxyUrl.isNotEmpty == true,
            ),
          ],
        ],
      ),
    );
  }

  // ── Block Builders ──────────────────────────────────────────────────────────

  Widget _buildOfflineDatabasesBlock(
    Translations t,
    TsundokuTheme theme,
    OfflineModeState offlineState,
  ) {
    final totalTitles = _offlineSummary?.totalIndexedTitles ?? 0;
    final pendingDumps = _offlineSummary?.pendingDumps ?? const [];
    final databases = _offlineSummary?.databases ?? const [];

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0x406366F1)),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0x661E1B4B), Color(0xB3151A26), Color(0xE610141D)],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header Row
          LayoutBuilder(
            builder: (context, constraints) {
              final isNarrow = constraints.maxWidth < 550;
              final headerInfo = Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: const Color(0x336366F1),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0x4D6366F1)),
                    ),
                    alignment: Alignment.center,
                    child: const Icon(
                      LucideIcons.server,
                      size: 20,
                      color: Color(0xFF818CF8),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 8,
                          runSpacing: 4,
                          children: [
                            Text(
                              t.settingsModal.sources.offline.title,
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.bold,
                                color: Colors.white,
                              ),
                            ),
                            if (totalTitles > 0)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0x266366F1),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: const Color(0x4D6366F1),
                                  ),
                                ),
                                child: Text(
                                  t.settingsModal.sources.offline.titleCount(
                                    count: totalTitles,
                                  ),
                                  style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: Color(0xFFA5B4FC),
                                  ),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          t.settingsModal.sources.offline.subtitle,
                          style: TextStyle(
                            fontSize: 12,
                            color: theme.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              );

              final isOfflineBusy = _offlineReindexing || _offlineLoading;
              final reindexButton = OutlinedButton.icon(
                onPressed: isOfflineBusy
                    ? null
                    : () => _handleReindexOffline(t),
                style: OutlinedButton.styleFrom(
                  backgroundColor: const Color(0x266366F1),
                  side: const BorderSide(color: Color(0x4D6366F1)),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 8,
                  ),
                ),
                icon: isOfflineBusy
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Color(0xFF818CF8),
                        ),
                      )
                    : const Icon(
                        LucideIcons.refreshCw,
                        size: 14,
                        color: Color(0xFFA5B4FC),
                      ),
                label: Text(
                  t.settingsModal.sources.offline.reindexBtn,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFFC7D2FE),
                  ),
                ),
              );

              if (isNarrow) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    headerInfo,
                    const SizedBox(height: 12),
                    reindexButton,
                  ],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: headerInfo),
                  const SizedBox(width: 12),
                  reindexButton,
                ],
              );
            },
          ),

          // Offline Autonomy Mode Toggle (if databases exist)
          if (offlineState.hasDatabases || databases.isNotEmpty) ...[
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: const Color(0x0FD97706),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0x33F59E0B)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text(
                              t.settingsModal.sources.offline.offlineModeTitle,
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                                color: Colors.white,
                              ),
                            ),
                            if (offlineState.isOffline) ...[
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0x26F59E0B),
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                    color: const Color(0x4DF59E0B),
                                  ),
                                ),
                                child: Text(
                                  t
                                      .settingsModal
                                      .sources
                                      .offline
                                      .offlineModeActive,
                                  style: const TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold,
                                    color: Color(0xFFFBBF24),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          t.settingsModal.sources.offline.offlineModeDesc,
                          style: TextStyle(
                            fontSize: 11,
                            color: theme.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  _buildSwitch(
                    value: offlineState.isOffline,
                    activeColor: const Color(0xFFD97706),
                    disabled: _offlineModeToggling || offlineState.loading,
                    onChanged: (_) => _handleToggleOfflineMode(t),
                  ),
                ],
              ),
            ),
          ],

          // Raw Dumps Warning Banner
          if (pendingDumps.isNotEmpty) ...[
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0x1AF59E0B),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0x4DF59E0B)),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(
                    LucideIcons.triangleAlert,
                    size: 16,
                    color: Color(0xFFFBBF24),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      t.settingsModal.sources.offline.pendingDumpsWarning(
                        files: pendingDumps.join(', '),
                      ),
                      style: const TextStyle(
                        fontSize: 12,
                        color: Color(0xFFFDE68A),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],

          // Databases Grid
          if (_offlineLoadError case final error?)
            _buildLoadError(error, t, _loadOfflineDatabases)
          else if (!_showsProviders && _sourcesError != null)
            _buildLoadError(_sourcesError!, t, () => _loadSources()),
          if (databases.isNotEmpty) ...[
            const SizedBox(height: 16),
            LayoutBuilder(
              builder: (context, constraints) {
                final isWide = constraints.maxWidth >= 700;
                return GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: isWide ? 3 : 1,
                    mainAxisSpacing: 12,
                    crossAxisSpacing: 12,
                    mainAxisExtent: 108,
                  ),
                  itemCount: databases.length,
                  itemBuilder: (context, index) {
                    final db = databases[index];
                    return _buildDatabaseCard(db, t, theme);
                  },
                );
              },
            ),
          ],

          // Bottom Directory Hint
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.only(top: 12),
            decoration: const BoxDecoration(
              border: Border(top: BorderSide(color: Color(0x1AFFFFFF))),
            ),
            child: Row(
              children: [
                Icon(LucideIcons.folderOpen, size: 13, color: theme.textMuted),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    t.settingsModal.sources.offline.hint,
                    style: TextStyle(fontSize: 11, color: theme.textMuted),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDatabaseCard(
    OfflineDatabaseStatusDto db,
    Translations t,
    TsundokuTheme theme,
  ) {
    final id = 'offline:${db.fileName}';
    final source = _sources.where((item) => item.id == id).firstOrNull;
    final isEnabled = _pendingEnabled[id] ?? source?.isEnabled;
    return _HoverSurfaceCard(
      padding: const EdgeInsets.all(12),
      borderRadius: 12,
      color: const Color(0x08FFFFFF),
      hoverColor: Theme.of(context).hoverColor,
      borderColor: const Color(0x1AFFFFFF),
      hoverBorderColor: TsundokuTheme.of(context).borderHover,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Row(
                  children: [
                    Icon(
                      _getOfflineDbIcon(db.type, db.name),
                      size: 16,
                      color: const Color(0xFF94A3B8),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        db.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              _buildSwitch(
                value: isEnabled ?? false,
                activeColor: const Color(0xFF059669),
                disabled:
                    source == null ||
                    _pendingEnabled.isNotEmpty ||
                    _sourcesLoading,
                onChanged: (_) {
                  if (source != null) _handleToggleSource(source, t);
                },
              ),
            ],
          ),
          Row(
            children: [
              Text(
                t.settingsModal.sources.offline.titleCount(
                  count: db.totalTitles,
                ),
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                  color: Colors.white,
                ),
              ),
              const SizedBox(width: 6),
              Text('•', style: TextStyle(fontSize: 11, color: theme.textMuted)),
              const SizedBox(width: 6),
              Text(
                _formatBytes(db.fileSizeBytes),
                style: TextStyle(fontSize: 11, color: theme.textMuted),
              ),
            ],
          ),
          Container(
            padding: const EdgeInsets.only(top: 6),
            decoration: const BoxDecoration(
              border: Border(top: BorderSide(color: Color(0x0FFFFFFF))),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    db.fileName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 10,
                      fontFamily: 'monospace',
                      color: theme.textMuted,
                    ),
                  ),
                ),
                if (_deletingDump == db.fileName)
                  const SizedBox(
                    width: 12,
                    height: 12,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                else if (db.sourceDumpFileName != null)
                  InkWell(
                    onTap: () => _handleDeleteDump(db, t),
                    borderRadius: BorderRadius.circular(6),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0x1AF43F5E),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: const Color(0x4DF43F5E)),
                      ),
                      child: Text(
                        t.settingsModal.sources.offline.deleteDumpBtn,
                        style: const TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFFFDA4AF),
                        ),
                      ),
                    ),
                  )
                else if (isEnabled == true && widget.onTestSearch != null)
                  InkWell(
                    onTap: () =>
                        widget.onTestSearch!('offline:${db.fileName}', db.type),
                    borderRadius: BorderRadius.circular(6),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0x266366F1),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: const Color(0x4D6366F1)),
                      ),
                      child: Text(
                        '🔍 ${t.settingsModal.sources.offline.testSearchBtn}',
                        style: const TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFFC7D2FE),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLoadError(String message, Translations t, VoidCallback retry) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          message,
          style: const TextStyle(color: Color(0xFFFDA4AF), fontSize: 12),
        ),
        TextButton(onPressed: retry, child: Text(t.common.retry)),
      ],
    );
  }

  Widget _buildProxyBlock(
    Translations t,
    TsundokuTheme theme,
    bool proxyReady,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.04),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: theme.borderSubtle),
              ),
              alignment: Alignment.center,
              child: Icon(LucideIcons.globe, size: 20, color: theme.accentSoft),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      Text(
                        t.settingsModal.sources.proxy.title,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),
                      if (_proxySettings?.enabled == true && proxyReady)
                        TsundokuBadge(
                          tone: BadgeTone.success,
                          size: BadgeSize.sm,
                          child: Text(
                            t.settingsModal.sources.proxy.enabledLabel,
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    t.settingsModal.sources.proxy.description,
                    style: TextStyle(fontSize: 12, color: theme.textMuted),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            _buildSwitch(
              value: _proxyEnabled,
              activeColor: theme.accent,
              disabled: _proxySettings == null,
              onChanged: (val) => setState(() => _proxyEnabled = val),
            ),
          ],
        ),
        if (_proxyLoadError case final error?)
          _buildLoadError(error, t, _loadProxySettings)
        else if (_proxySettings == null)
          const LinearProgressIndicator()
        else ...[
          const SizedBox(height: 16),
          Text(
            t.settingsModal.sources.proxy.urlLabel,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: theme.textSecondary,
            ),
          ),
          const SizedBox(height: 6),
          TsundokuTextField(
            controller: _proxyUrlController,
            onChanged: (_) => _editProxy(),
            placeholder: t.settingsModal.sources.proxy.urlPlaceholder,
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      t.settingsModal.sources.proxy.usernameLabel,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: theme.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 6),
                    TsundokuTextField(
                      controller: _proxyUsernameController,
                      onChanged: (_) => _editProxy(),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      t.settingsModal.sources.proxy.passwordLabel,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: theme.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 6),
                    TsundokuTextField(
                      controller: _proxyPasswordController,
                      obscureText: true,
                      onChanged: (_) => _editProxy(password: true),
                      placeholder:
                          t.settingsModal.sources.proxy.passwordPlaceholder,
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (_proxySettings?.hasPassword == true && !_proxyPasswordDirty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                t.settingsModal.sources.proxy.passwordStoredHint,
                style: TextStyle(fontSize: 10, color: theme.textMuted),
              ),
            ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              OutlinedButton.icon(
                onPressed: _testingProxy || _savingProxy || !proxyReady
                    ? null
                    : () => _handleTestProxy(t),
                style: OutlinedButton.styleFrom(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 8,
                  ),
                ),
                icon: _testingProxy
                    ? const SizedBox(
                        width: 13,
                        height: 13,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(LucideIcons.refreshCw, size: 13),
                label: Text(
                  _testingProxy
                      ? t.settingsModal.sources.proxy.testing
                      : t.settingsModal.sources.proxy.testButton,
                  style: const TextStyle(fontSize: 12),
                ),
              ),
              ElevatedButton.icon(
                onPressed: _proxyMutationBusy || !_hasProxyEdits
                    ? null
                    : () => _handleSaveProxy(t),
                style: ElevatedButton.styleFrom(
                  backgroundColor: theme.accent,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 8,
                  ),
                ),
                icon: const Icon(LucideIcons.check, size: 13),
                label: Text(
                  _savingProxy
                      ? t.settingsModal.sources.proxy.saving
                      : t.settingsModal.sources.proxy.saveButton,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              if (_proxyTestResult != null)
                TsundokuBadge(
                  tone: _proxyTestResult!.success
                      ? BadgeTone.success
                      : BadgeTone.danger,
                  size: BadgeSize.sm,
                  child: Text(
                    _proxyTestResult!.success
                        ? '${_proxyTestResult!.message} · ${t.settingsModal.sources.proxy.latency(value: _proxyTestResult!.latencyMs)}'
                        : _proxyTestResult!.message,
                  ),
                ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _buildSourcesHeader(Translations t, TsundokuTheme theme) {
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 16,
      runSpacing: 12,
      children: [
        if (!widget.embedded)
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                t.settingsModal.sources.title,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                t.settingsModal.sources.description,
                style: TextStyle(fontSize: 12, color: theme.textMuted),
              ),
            ],
          ),
        Wrap(
          spacing: 12,
          runSpacing: 10,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            // Pill Switcher: API vs Scrapers
            TsundokuSegmentedControl<String>(
              animateSelection: false,
              value: _sourceKindFilter,
              options: [
                SegmentedOption(
                  value: 'api',
                  label: t.settingsModal.sources.kindApi,
                  icon: LucideIcons.zap,
                ),
                SegmentedOption(
                  value: 'scraper',
                  label: t.settingsModal.sources.kindScrapers,
                  icon: LucideIcons.globe,
                ),
              ],
              onChanged: (val) => setState(() => _sourceKindFilter = val),
            ),
            // Media Type Filter
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  t.settingsModal.sources.filterLabelColon,
                  style: TextStyle(fontSize: 12, color: theme.textMuted),
                ),
                const SizedBox(width: 6),
                TsundokuSelect<String>(
                  id: 'source-type-filter',
                  width: 160,
                  height: 36,
                  value: _selectedTypeFilter,
                  options: [
                    PopoverOption(
                      value: 'all',
                      label: t.settingsModal.sources.filterAll,
                    ),
                    PopoverOption(value: 'anime', label: t.navigation.anime),
                    PopoverOption(value: 'manga', label: t.types.manga),
                    PopoverOption(value: 'movie', label: t.types.movie),
                    PopoverOption(value: 'tvshow', label: t.types.tvshow),
                    PopoverOption(value: 'game', label: t.types.game),
                    PopoverOption(value: 'book', label: t.types.book),
                  ],
                  onChange: (val) {
                    setState(() => _selectedTypeFilter = val);
                  },
                ),
              ],
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildSourcesList(
    Translations t,
    TsundokuTheme theme,
    List<SourceInfo> filteredSources,
    bool proxyReady,
  ) {
    if ((!_providersStarted || _sourcesLoading) && _sources.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(40),
          child: CircularProgressIndicator(),
        ),
      );
    }

    if (_sourcesError case final error? when _sources.isEmpty) {
      return _buildLoadError(error, t, () => _loadSources());
    }

    if (filteredSources.isEmpty && _sourceKindFilter == 'scraper') {
      return Container(
        padding: const EdgeInsets.all(32),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0x1AFFFFFF)),
        ),
        alignment: Alignment.center,
        child: Column(
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: const Color(0x268B5CF6),
                borderRadius: BorderRadius.circular(24),
              ),
              child: const Icon(
                LucideIcons.globe,
                size: 24,
                color: Color(0xFFC4B5FD),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              t.settingsModal.sources.scraperEmptyTitle,
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.bold,
                color: Colors.white,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              t.settingsModal.sources.scraperEmptyText,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: theme.textMuted),
            ),
          ],
        ),
      );
    }

    return ListView.separated(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: filteredSources.length,
      separatorBuilder: (_, _) => const SizedBox(height: 12),
      itemBuilder: (context, index) {
        final source = filteredSources[index];
        return KeyedSubtree(
          key: ValueKey(source.id),
          child: _buildSourceCard(source, t, theme, proxyReady),
        );
      },
    );
  }

  Widget _buildSourceCard(
    SourceInfo source,
    Translations t,
    TsundokuTheme theme,
    bool proxyReady,
  ) {
    final sTheme = _sourceTheme(source.id, theme);
    final pendingEnabled = _pendingEnabled[source.id];
    final isTesting = _testingSources.contains(source.id);
    final testRes = _testResults[source.id];
    final pendingProxy = _pendingProxied;
    final togglingProxy = pendingProxy?.id == source.id;
    final isProxied = togglingProxy
        ? pendingProxy!.value
        : source.isProxied == true;

    return _HoverSurfaceCard(
      padding: const EdgeInsets.all(16),
      borderRadius: 12,
      color: const Color(0x05FFFFFF),
      hoverColor: Theme.of(context).hoverColor,
      borderColor: sTheme.border,
      hoverBorderColor: sTheme.accent.withValues(alpha: 0.45),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Top Row: Info & Controls
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // Left: Indicator dot & Info
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Container(
                          width: 10,
                          height: 10,
                          decoration: BoxDecoration(
                            color: sTheme.accent,
                            shape: BoxShape.circle,
                          ),
                        ),
                        Text(
                          source.name,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                        if (!source.isEnabled)
                          TsundokuBadge(
                            size: BadgeSize.sm,
                            child: Text(t.settingsModal.sources.disabledBadge),
                          )
                        else if (source.isScraper)
                          TsundokuBadge(
                            tone: BadgeTone.info,
                            size: BadgeSize.sm,
                            child: Text(t.settingsModal.sources.scraperBadge),
                          )
                        else if (source.id == 'sociallib')
                          TsundokuBadge(
                            tone: BadgeTone.info,
                            size: BadgeSize.sm,
                            child: Text(
                              t
                                  .settingsModal
                                  .sources
                                  .browserSession
                                  .socialLibTokenBadge,
                            ),
                          )
                        else if (source.optionalApiKey &&
                            !source.requiresApiKey)
                          TsundokuBadge(
                            tone: BadgeTone.info,
                            size: BadgeSize.sm,
                            child: Text(t.settingsModal.sources.optionalKey),
                          )
                        else if (source.requiresApiKey) ...[
                          TsundokuBadge(
                            tone: source.hasKey
                                ? BadgeTone.success
                                : BadgeTone.warning,
                            size: BadgeSize.sm,
                            child: Text(
                              source.hasKey
                                  ? t.settingsModal.sources.keyConfigured
                                  : t.settingsModal.sources.keyRequired,
                            ),
                          ),
                          if (source.id == 'simkl' && source.hasSession)
                            TsundokuBadge(
                              tone: BadgeTone.success,
                              size: BadgeSize.sm,
                              child: Text(
                                t.settingsModal.sources.browserSession.active,
                              ),
                            ),
                        ] else
                          TsundokuBadge(
                            tone: BadgeTone.info,
                            size: BadgeSize.sm,
                            child: Text(t.settingsModal.sources.noKeyRequired),
                          ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      source.description,
                      style: TextStyle(fontSize: 12, color: theme.textMuted),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: source.mediaTypes.map((mt) {
                        return Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0x0FFFFFFF),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            _categoryLabel(mt, t),
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w500,
                              color: theme.textMuted,
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ],
                ),
              ),

              const SizedBox(width: 16),

              // Right: Action buttons
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (source.id != 'offline') ...[
                    // Proxy toggle button
                    OutlinedButton.icon(
                      onPressed: !proxyReady || _proxyMutationBusy
                          ? null
                          : () => _handleToggleSourceProxy(source, t),
                      style: OutlinedButton.styleFrom(
                        backgroundColor: isProxied
                            ? const Color(0x26059669)
                            : Colors.transparent,
                        side: BorderSide(
                          color: isProxied
                              ? const Color(0x4D059669)
                              : const Color(0x1AFFFFFF),
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                      ),
                      icon: togglingProxy
                          ? const SizedBox(
                              width: 12,
                              height: 12,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Icon(
                              LucideIcons.globe,
                              size: 12,
                              color: isProxied
                                  ? const Color(0xFF6EE7B7)
                                  : theme.textMuted,
                            ),
                      label: Text(
                        t.settingsModal.sources.proxy.perSourceToggle,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: isProxied
                              ? const Color(0xFF6EE7B7)
                              : theme.textMuted,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),

                    // Test Connection button
                    OutlinedButton.icon(
                      onPressed: isTesting
                          ? null
                          : () => _handleTestSource(source.id, t),
                      style: OutlinedButton.styleFrom(
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                      ),
                      icon: isTesting
                          ? const SizedBox(
                              width: 12,
                              height: 12,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(LucideIcons.refreshCw, size: 12),
                      label: Text(
                        isTesting
                            ? t.settingsModal.sources.testing
                            : t.settingsModal.sources.testConnection,
                        style: const TextStyle(fontSize: 11),
                      ),
                    ),
                    const SizedBox(width: 8),
                  ],

                  // Master toggle switch
                  _buildSwitch(
                    value: pendingEnabled ?? source.isEnabled,
                    activeColor: const Color(0xFF6366F1),
                    disabled: _pendingEnabled.isNotEmpty || _sourcesLoading,
                    onChanged: (_) => _handleToggleSource(source, t),
                  ),
                ],
              ),
            ],
          ),

          // Connection Test Result Pill
          if (testRes != null) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                if (testRes.success)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0x26059669),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          LucideIcons.check,
                          size: 12,
                          color: Color(0xFF34D399),
                        ),
                        const SizedBox(width: 4),
                        Text(
                          t.settingsModal.sources.testSuccess(
                            ms: testRes.latencyMs,
                          ),
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w500,
                            color: Color(0xFF34D399),
                          ),
                        ),
                      ],
                    ),
                  )
                else
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0x26F43F5E),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          LucideIcons.circleAlert,
                          size: 12,
                          color: Color(0xFFFB7185),
                        ),
                        const SizedBox(width: 4),
                        Text(
                          testRes.message.isNotEmpty
                              ? testRes.message
                              : t.settingsModal.sources.testFailed,
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w500,
                            color: Color(0xFFFB7185),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ],

          // Key Management Section
          if (source.requiresApiKey || source.optionalApiKey) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.only(top: 12),
              decoration: const BoxDecoration(
                border: Border(top: BorderSide(color: Color(0x0FFFFFFF))),
              ),
              child: _buildKeyForm(source, t, theme),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildKeyForm(SourceInfo source, Translations t, TsundokuTheme theme) {
    final isLocalServer = ref.watch(serverConnectionsProvider).isLocalServer;
    final session = t.settingsModal.sources.browserSession;
    if (source.id == 'sociallib') {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (source.hasKey && source.maskedKey != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                children: [
                  const Icon(
                    LucideIcons.check,
                    size: 12,
                    color: Color(0xFF34D399),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    '${session.active}: ',
                    style: const TextStyle(
                      fontSize: 12,
                      color: Color(0xFF34D399),
                    ),
                  ),
                  Text(
                    source.maskedKey!,
                    style: const TextStyle(
                      fontSize: 11,
                      fontFamily: 'monospace',
                      color: Colors.white,
                    ),
                  ),
                ],
              ),
            )
          else
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                session.socialLibHint,
                style: TextStyle(fontSize: 12, color: theme.textMuted),
              ),
            ),
          Row(
            children: [
              if (isLocalServer)
                OutlinedButton.icon(
                  onPressed:
                      _detectingSocialLib ||
                          _detectingSimkl ||
                          _savingKey == source.id
                      ? null
                      : () => _detectBrowserSession(source.id, t),
                  style: OutlinedButton.styleFrom(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                  ),
                  icon: _detectingSocialLib
                      ? const SizedBox(
                          width: 13,
                          height: 13,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(LucideIcons.refreshCw, size: 13),
                  label: Text(
                    session.detect,
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
              if (isLocalServer) const SizedBox(width: 8),
              TextButton.icon(
                onPressed: () => setState(
                  () => _showSocialLibManualToken = !_showSocialLibManualToken,
                ),
                icon: const Icon(LucideIcons.key, size: 13),
                label: Text(
                  session.manualInput,
                  style: const TextStyle(fontSize: 12),
                ),
              ),
            ],
          ),
          if (_showSocialLibManualToken) ...[
            const SizedBox(height: 8),
            _buildStandardKeyInput(source, t, theme, session.socialLibToken),
          ],
        ],
      );
    }

    if (source.id == 'simkl') {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (source.hasSession && source.maskedSession != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                children: [
                  const Icon(
                    LucideIcons.check,
                    size: 12,
                    color: Color(0xFF34D399),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    '${session.activeFor(source: 'Simkl')} ',
                    style: const TextStyle(
                      fontSize: 12,
                      color: Color(0xFF34D399),
                    ),
                  ),
                  Text(
                    source.maskedSession!,
                    style: const TextStyle(
                      fontSize: 11,
                      fontFamily: 'monospace',
                      color: Colors.white,
                    ),
                  ),
                ],
              ),
            )
          else
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                session.simklHint,
                style: TextStyle(fontSize: 12, color: theme.textMuted),
              ),
            ),
          Row(
            children: [
              if (isLocalServer)
                OutlinedButton.icon(
                  onPressed: _detectingSocialLib || _detectingSimkl
                      ? null
                      : () => _detectBrowserSession(source.id, t),
                  style: OutlinedButton.styleFrom(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                  ),
                  icon: _detectingSimkl
                      ? const SizedBox(
                          width: 13,
                          height: 13,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(LucideIcons.refreshCw, size: 13),
                  label: Text(
                    source.hasSession ? session.refresh : session.detect,
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          _buildStandardKeyInput(source, t, theme, session.simklClientId),
        ],
      );
    }

    return _buildStandardKeyInput(source, t, theme, null);
  }

  Widget _buildStandardKeyInput(
    SourceInfo source,
    Translations t,
    TsundokuTheme theme,
    String? customPlaceholder,
  ) {
    final controller = _getKeyController(source.id);
    final isSaving = _savingKey == source.id;
    final showKey = _showKeys[source.id] ?? false;
    final successMsg = _keySuccess[source.id];
    final errorMsg = _keyErrors[source.id];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (source.hasKey && source.maskedKey != null) ...[
          Row(
            children: [
              Text(
                t.settingsModal.sources.currentKeyColon,
                style: TextStyle(fontSize: 11, color: theme.textMuted),
              ),
              Text(
                source.maskedKey!,
                style: const TextStyle(
                  fontSize: 11,
                  fontFamily: 'monospace',
                  color: Colors.white,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
        ],
        Row(
          children: [
            Expanded(
              child: TsundokuTextField(
                controller: controller,
                obscureText: !showKey,
                placeholder:
                    customPlaceholder ??
                    (source.hasKey
                        ? t.settingsModal.sources.replaceKeyPlaceholder
                        : t.settingsModal.sources.inputPlaceholder),
                suffix: IconButton(
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: 24,
                    minHeight: 24,
                  ),
                  style: IconButton.styleFrom(
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  icon: Icon(
                    showKey ? LucideIcons.eyeOff : LucideIcons.eye,
                    size: 14,
                  ),
                  onPressed: () =>
                      setState(() => _showKeys[source.id] = !showKey),
                ),
              ),
            ),
            const SizedBox(width: 8),
            ElevatedButton.icon(
              onPressed:
                  _savingKey.isNotEmpty ||
                      (source.id == 'sociallib' && _detectingSocialLib)
                  ? null
                  : () => _handleSaveKey(source.id, t),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0x266366F1),
                foregroundColor: const Color(0xFFC7D2FE),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
              ),
              icon: isSaving
                  ? const SizedBox(
                      width: 13,
                      height: 13,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(LucideIcons.shieldCheck, size: 13),
              label: Text(
                isSaving
                    ? t.settingsModal.sources.savingKey
                    : t.settingsModal.sources.saveKey,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
        if (successMsg != null)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              successMsg,
              style: const TextStyle(fontSize: 11, color: Color(0xFF34D399)),
            ),
          ),
        if (errorMsg != null)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              errorMsg,
              style: const TextStyle(fontSize: 11, color: Color(0xFFFDA4AF)),
            ),
          ),
      ],
    );
  }

  Widget _buildSwitch({
    required bool value,
    required Color activeColor,
    required ValueChanged<bool> onChanged,
    bool disabled = false,
  }) {
    return Semantics(
      toggled: value,
      enabled: !disabled,
      child: GestureDetector(
        onTap: disabled ? null : () => onChanged(!value),
        child: Opacity(
          opacity: disabled ? 0.5 : 1.0,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOutCubic,
            width: 44,
            height: 24,
            padding: const EdgeInsets.all(2),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              color: value ? activeColor : const Color(0x1AFFFFFF),
              border: Border.all(
                color: value
                    ? activeColor.withAlpha(200)
                    : const Color(0x1AFFFFFF),
              ),
            ),
            alignment: value ? Alignment.centerRight : Alignment.centerLeft,
            child: Container(
              width: 18,
              height: 18,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: value ? Colors.white : const Color(0xFF94A3B8),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withAlpha(60),
                    blurRadius: 4,
                    offset: const Offset(0, 1),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _HoverSurfaceCard extends StatefulWidget {
  final EdgeInsetsGeometry padding;
  final double borderRadius;
  final Color color;
  final Color hoverColor;
  final Color borderColor;
  final Color hoverBorderColor;
  final Widget child;

  const _HoverSurfaceCard({
    required this.padding,
    required this.borderRadius,
    required this.color,
    required this.hoverColor,
    required this.borderColor,
    required this.hoverBorderColor,
    required this.child,
  });

  @override
  State<_HoverSurfaceCard> createState() => _HoverSurfaceCardState();
}

class _HoverSurfaceCardState extends State<_HoverSurfaceCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOutCubic,
        padding: widget.padding,
        decoration: BoxDecoration(
          color: _hovered ? widget.hoverColor : widget.color,
          borderRadius: BorderRadius.circular(widget.borderRadius),
          border: Border.all(
            color: _hovered ? widget.hoverBorderColor : widget.borderColor,
          ),
        ),
        child: widget.child,
      ),
    );
  }
}
