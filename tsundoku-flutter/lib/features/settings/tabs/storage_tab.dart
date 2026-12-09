/// 1:1 port of `mediatracker-ui/src/features/settings/SettingsModal.svelte` (Tab: "storage").
///
/// Configure and migrate storage, inspect current paths, and run maintenance operations.
library;

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../shared/api/api.dart';
import '../../../shared/api/franchise_counting.dart';
import '../../../shared/api/franchise_relations.dart';
import '../../../shared/api/jobs_client.dart';
import '../../../shared/api/server_restart.dart';
import '../../../shared/api/server_connections.dart';
import '../../../shared/i18n/index.dart';
import '../../../shared/platform/platform.dart';
import '../../../shared/theme/tsundoku_tokens.dart';
import '../../../shared/types/models.dart';
import '../../../shared/ui/button.dart';
import '../../../shared/ui/confirm_dialog.dart';
import '../../../shared/ui/text_field.dart';
import '../../../shared/ui/toast.dart';
import '../../../shared/utils/settings_jsonc_file.dart';
import '../settings_layout.dart';

class StorageTab extends ConsumerStatefulWidget {
  const StorageTab({super.key, this.embedded = false});

  final bool embedded;

  @override
  ConsumerState<StorageTab> createState() => _StorageTabState();
}

class _StorageTabState extends ConsumerState<StorageTab> {
  late TsundokuApi _api;
  StorageSettings? _storage;
  bool _loading = false;
  String? _error;
  final _clientSettingsPath = createSettingsJsoncFileStore().path;

  StorageMode _storageMode = StorageMode.defaultMode;
  final _customPathController = TextEditingController();
  bool _migrateExistingData = false;
  bool _isSavingStorage = false;

  bool _franchiseRescanning = false;
  bool _franchiseRelationsEnqueuing = false;

  // Search cache
  SearchCacheInfoDto? _searchCacheInfo;
  bool _searchCacheLoading = false;
  bool _searchCacheLoadFailed = false;
  int _searchCacheRequest = 0;
  bool _searchCacheConfirming = false;
  bool _searchCacheClearing = false;

  String get _customPath => _customPathController.text.trim();

  bool _hasSelectionChange(StorageSettings storage) =>
      _storageMode != storage.mode ||
      (_storageMode == StorageMode.custom &&
          _customPath != (storage.customPath ?? '').trim());

  StoragePathsInfo? _previewStorageChange(StorageSettings storage) {
    final target = storage.previewPathsFor(_storageMode, _customPath);
    if (target == null || _hasSelectionChange(storage)) return target;

    String rootKey(String path) => path
        .replaceAll('\\', '/')
        .replaceFirst(RegExp(r'/+$'), '')
        .toLowerCase();
    return rootKey(target.rootDirectory) ==
            rootKey(storage.resolvedCurrentPaths.rootDirectory)
        ? null
        : target;
  }

  bool get _canSaveStorage {
    final storage = _storage;
    return storage != null &&
        !_loading &&
        !_isSavingStorage &&
        !_searchCacheConfirming &&
        !_searchCacheClearing &&
        !_franchiseRescanning &&
        !(storage.isDevSandbox && _storageMode == StorageMode.defaultMode) &&
        (_storageMode != StorageMode.custom || _customPath.isNotEmpty) &&
        (_previewStorageChange(storage) != null ||
            storage.isFirstRunSetupRequired);
  }

  @override
  void initState() {
    super.initState();
    _api = ref.read(apiClientProvider);
    ref.listenManual(apiClientProvider, (_, api) {
      _api = api;
      setState(() {
        _storage = null;
        _loading = false;
        _isSavingStorage = false;
        _franchiseRescanning = false;
        _franchiseRelationsEnqueuing = false;
        _searchCacheInfo = null;
        _searchCacheConfirming = false;
        _searchCacheClearing = false;
      });
      _loadStorage();
      _loadSearchCacheInfo();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _loadStorage();
      _loadSearchCacheInfo();
    });
  }

  @override
  void dispose() {
    _customPathController.dispose();
    super.dispose();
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

  String _formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    if (bytes < 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(1)} GB';
  }

  Future<void> _loadStorage() async {
    if (_loading) return;
    final api = _api;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await api.getStorageSettings();
      if (mounted && identical(api, _api)) {
        setState(() {
          _storage = res;
          _storageMode = res.mode;
          _customPathController.text = res.customPath ?? '';
          _migrateExistingData = false;
        });
      }
    } catch (e) {
      if (mounted && identical(api, _api)) {
        setState(() => _error = errorMessage(e, ref.read(i18nProvider)));
      }
    } finally {
      if (mounted && identical(api, _api)) setState(() => _loading = false);
    }
  }

  Future<void> _loadSearchCacheInfo() async {
    final request = ++_searchCacheRequest;
    setState(() {
      _searchCacheLoading = true;
      _searchCacheLoadFailed = false;
    });
    try {
      final res = await _api.getSearchCacheInfo();
      if (mounted && request == _searchCacheRequest) {
        setState(() => _searchCacheInfo = res);
      }
    } catch (_) {
      if (mounted && request == _searchCacheRequest) {
        setState(() => _searchCacheLoadFailed = true);
      }
    } finally {
      if (mounted && request == _searchCacheRequest) {
        setState(() => _searchCacheLoading = false);
      }
    }
  }

  Future<void> _handleSaveStorage(Translations t) async {
    if (!_canSaveStorage) return;
    setState(() => _isSavingStorage = true);
    final api = _api;
    final restart = ref.read(serverRestartProvider.notifier);

    try {
      final restartScheduled = await api.saveStorageSettings(
        StorageRequest(
          mode: _storageMode,
          customPath: _customPath,
          migrateExistingData: _migrateExistingData,
        ),
      );

      if (!mounted || !identical(api, _api)) return;
      if (restartScheduled) {
        await waitForBackendRestart(
          api,
          true,
          onRestartingChange: restart.setRestarting,
        );
        if (!mounted || !identical(api, _api)) return;
        ref.read(serverConnectionsProvider.notifier).clearAllInMemoryCaches();
        ref.invalidate(franchiseCountingProvider);
        unawaited(_loadSearchCacheInfo());
      }
      _toast(
        title: t.settingsModal.storage.savedToast,
        description: t.toast.descSaved,
        type: ToastType.success,
      );
      await _loadStorage();
    } catch (e) {
      if (!mounted || !identical(api, _api)) return;
      _toast(
        title: t.toast.actionFailed,
        description: errorMessage(e, t.locale),
        type: ToastType.error,
      );
    } finally {
      if (mounted && identical(api, _api)) {
        setState(() => _isSavingStorage = false);
      }
    }
  }

  Future<void> _handleRescanFranchises(Translations t) async {
    if (_isSavingStorage || _franchiseRescanning) return;
    final api = _api;
    setState(() => _franchiseRescanning = true);
    try {
      final result = await ref
          .read(jobsClientProvider.notifier)
          .scanFranchises();
      if (!mounted || !identical(api, _api)) return;
      _toast(
        title: t.settingsModal.storage.franchiseDoneToast,
        description: t.settingsModal.storage.franchiseScanSummary(
          scanned: result.scannedCount,
          suggestions: result.suggestionsCreated,
        ),
        type: ToastType.success,
      );
    } catch (e) {
      if (!mounted || !identical(api, _api)) return;
      _toast(
        title: t.toast.actionFailed,
        description: errorMessage(e, t.locale),
        type: ToastType.error,
      );
    } finally {
      if (mounted && identical(api, _api)) {
        setState(() => _franchiseRescanning = false);
      }
    }
  }

  Future<void> _queueFranchiseRelations(Translations t) async {
    final jobs = ref.read(jobsClientProvider);
    if (_isSavingStorage ||
        _franchiseRelationsEnqueuing ||
        jobs.activeFranchiseRelations != null) {
      return;
    }

    final api = _api;
    final labels = t.settingsModal.storage;
    setState(() => _franchiseRelationsEnqueuing = true);
    try {
      final result = await ref
          .read(jobsClientProvider.notifier)
          .queueFranchiseRelationBackfill();
      if (!mounted || !identical(api, _api)) return;
      _toast(
        title: result.jobId == null
            ? labels.franchiseRelationsNothingToCheck
            : labels.franchiseRelationsQueued,
        description: labels.franchiseUncheckedCount(
          count: result.uncheckedCount,
        ),
      );
    } catch (error) {
      if (!mounted || !identical(api, _api)) return;
      _toast(
        title: t.toast.actionFailed,
        description: errorMessage(error, t.locale),
        type: ToastType.error,
      );
    } finally {
      if (mounted && identical(api, _api)) {
        setState(() => _franchiseRelationsEnqueuing = false);
      }
    }
  }

  Future<void> _saveFranchiseCounting(
    FranchiseCountingMode mode,
    Translations t,
  ) async {
    final api = _api;
    try {
      await ref.read(franchiseCountingProvider.notifier).save(mode);
    } catch (error) {
      if (!mounted || !identical(api, _api)) return;
      _toast(
        title: t.toast.actionFailed,
        description: errorMessage(error, t.locale),
        type: ToastType.error,
      );
    }
  }

  Future<void> _handleClearSearchCache(Translations t) async {
    if (_isSavingStorage || _searchCacheConfirming || _searchCacheClearing) {
      return;
    }

    final api = _api;
    setState(() => _searchCacheConfirming = true);
    try {
      final confirmed = await confirmAction(
        ref,
        ConfirmRequest(
          key: 'clear-search-cache',
          title: t.settingsModal.storage.searchCacheConfirm,
          confirmLabel: t.settingsModal.storage.searchCacheClearButton,
          danger: true,
        ),
      );
      if (!confirmed || !mounted || !identical(api, _api)) return;

      final previous = _searchCacheInfo;
      ++_searchCacheRequest;
      setState(() {
        _searchCacheClearing = true;
        _searchCacheLoading = false;
        _searchCacheLoadFailed = false;
        _searchCacheInfo = SearchCacheInfoDto(
          entryCount: 0,
          fileSizeBytes: 0,
          imageFileCount: 0,
          imageFileSizeBytes: 0,
          databasePath: previous?.databasePath ?? '',
        );
      });
      try {
        await api.clearSearchCache();
      } catch (_) {
        if (mounted && identical(api, _api)) {
          setState(() => _searchCacheInfo = previous);
        }
        rethrow;
      }
      if (mounted && identical(api, _api)) {
        _toast(
          title: t.settingsModal.storage.searchCacheClearedToast,
          description: t.toast.descSaved,
          type: ToastType.success,
        );
      }
    } catch (e) {
      if (!mounted || !identical(api, _api)) return;
      _toast(
        title: t.toast.actionFailed,
        description: errorMessage(e, t.locale),
        type: ToastType.error,
      );
    } finally {
      if (mounted && identical(api, _api)) {
        final refresh = _searchCacheClearing;
        setState(() {
          _searchCacheConfirming = false;
          _searchCacheClearing = false;
        });
        if (refresh) unawaited(_loadSearchCacheInfo());
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(tProvider);
    final theme = TsundokuTheme.of(context);
    final storage = _storage;
    final cache = _searchCacheInfo;
    final maintenanceDisabled = _isSavingStorage;

    return SettingsTabLayout(
      embedded: widget.embedded,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_error != null)
            Container(
              margin: const EdgeInsets.only(bottom: 16),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.red.withAlpha(25),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      _error!,
                      style: const TextStyle(
                        fontSize: 12,
                        color: Color(0xFFFCA5A5),
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: _isSavingStorage ? null : _loadStorage,
                    child: Text(t.common.retry),
                  ),
                ],
              ),
            ),

          if (_loading && storage == null)
            const Center(child: CircularProgressIndicator())
          else if (storage != null) ...[
            if (storage.isDevSandbox) ...[
              Container(
                margin: const EdgeInsets.only(bottom: 16),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: const Color(0x1FF59E0B),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0x66F59E0B)),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Padding(
                      padding: EdgeInsets.only(top: 2),
                      child: Icon(
                        LucideIcons.shieldAlert,
                        size: 16,
                        color: Color(0xFFFBBF24),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        t.settingsModal.storage.devSandboxNotice,
                        style: TextStyle(
                          fontSize: 12,
                          height: 1.45,
                          color: theme.textPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            SettingsCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Title & Description
                  Text(
                    t.settingsModal.storage.title,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: theme.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    t.settingsModal.storage.description,
                    style: TextStyle(
                      fontSize: 12,
                      height: 1.4,
                      color: theme.textMuted,
                    ),
                  ),
                  const SizedBox(height: 20),

                  // Storage Mode Selection
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // 3 mode radio cards
                      LayoutBuilder(
                        builder: (context, constraints) {
                          final isNarrow = constraints.maxWidth < 600;
                          final cards = [
                            _buildModeCard(
                              mode: StorageMode.defaultMode,
                              icon: LucideIcons.server,
                              label: t.settingsModal.storage.modeDefault,
                              theme: theme,
                              disabled: storage.isDevSandbox,
                            ),
                            _buildModeCard(
                              mode: StorageMode.portable,
                              icon: LucideIcons.archive,
                              label: t.settingsModal.storage.modePortable,
                              theme: theme,
                            ),
                            _buildModeCard(
                              mode: StorageMode.custom,
                              icon: LucideIcons.folderOpen,
                              label: t.settingsModal.storage.modeCustom,
                              theme: theme,
                            ),
                          ];

                          if (isNarrow) {
                            return Column(
                              children: cards
                                  .map(
                                    (c) => Padding(
                                      padding: const EdgeInsets.only(bottom: 8),
                                      child: c,
                                    ),
                                  )
                                  .toList(),
                            );
                          }
                          return Row(
                            children: [
                              Expanded(child: cards[0]),
                              const SizedBox(width: 8),
                              Expanded(child: cards[1]),
                              const SizedBox(width: 8),
                              Expanded(child: cards[2]),
                            ],
                          );
                        },
                      ),

                      if (_storageMode == StorageMode.custom) ...[
                        const SizedBox(height: 16),
                        Text(
                          t.settingsModal.storage.customPathLabel,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: theme.textSecondary,
                          ),
                        ),
                        const SizedBox(height: 6),
                        TsundokuTextField(
                          controller: _customPathController,
                          enabled: !_isSavingStorage,
                          onChanged: (_) => setState(() {}),
                          placeholder:
                              t.settingsModal.storage.customPathPlaceholder,
                        ),
                      ],

                      const SizedBox(height: 16),
                      InkWell(
                        hoverColor: Colors.transparent,
                        onTap: _isSavingStorage
                            ? null
                            : () => setState(
                                () => _migrateExistingData =
                                    !_migrateExistingData,
                              ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Checkbox(
                              value: _migrateExistingData,
                              hoverColor: Colors.transparent,
                              activeColor: theme.accent,
                              onChanged: _isSavingStorage
                                  ? null
                                  : (val) => setState(
                                      () => _migrateExistingData = val ?? false,
                                    ),
                            ),
                            Flexible(
                              child: Text(
                                t.settingsModal.storage.migrateLabel,
                                style: TextStyle(
                                  fontSize: 13,
                                  color: theme.textSecondary,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),

                      const SizedBox(height: 14),
                      const Divider(color: Color(0x14FFFFFF)),
                      const SizedBox(height: 14),

                      // Current active paths
                      Builder(
                        builder: (context) {
                          final current = storage.resolvedCurrentPaths;
                          final settingsFilePath =
                              storage.resolvedSettingsFilePath;
                          final storageConfigFilePath =
                              storage.resolvedStorageConfigFilePath;
                          final clientSettingsPath = _clientSettingsPath;
                          final showSeparateClientSettings =
                              clientSettingsPath != null &&
                              clientSettingsPath.isNotEmpty &&
                              clientSettingsPath.toLowerCase() !=
                                  settingsFilePath.toLowerCase();
                          final targetPreview = _previewStorageChange(storage);
                          final hasSelectionChange =
                              targetPreview != null ||
                              _hasSelectionChange(storage);

                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                t.settingsModal.storage.currentDataLocation,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: theme.textSecondary,
                                ),
                              ),
                              const SizedBox(height: 6),
                              _buildPathRow(
                                t.settingsModal.storage.dbPathLabel,
                                current.databaseFilePath,
                                theme,
                              ),
                              const Divider(
                                color: Color(0x0DFFFFFF),
                                height: 1,
                              ),
                              _buildPathRow(
                                t.settingsModal.storage.coversPathLabel,
                                current.mediaDirectory,
                                theme,
                              ),
                              const Divider(
                                color: Color(0x0DFFFFFF),
                                height: 1,
                              ),
                              _buildPathRow(
                                t.settingsModal.storage.logsPathLabel,
                                current.logsDirectory,
                                theme,
                              ),
                              const Divider(
                                color: Color(0x0DFFFFFF),
                                height: 1,
                              ),
                              _buildPathRow(
                                t.settingsModal.storage.settingsFile,
                                settingsFilePath,
                                theme,
                              ),
                              const Divider(
                                color: Color(0x0DFFFFFF),
                                height: 1,
                              ),
                              _buildPathRow(
                                t.settingsModal.storage.storageConfigFile,
                                storageConfigFilePath,
                                theme,
                              ),
                              if (showSeparateClientSettings) ...[
                                const Divider(
                                  color: Color(0x0DFFFFFF),
                                  height: 1,
                                ),
                                _buildPathRow(
                                  t.settingsModal.storage.clientLocalSettings,
                                  clientSettingsPath,
                                  theme,
                                ),
                              ],
                              if (hasSelectionChange) ...[
                                const SizedBox(height: 14),
                                Container(
                                  padding: const EdgeInsets.all(14),
                                  decoration: BoxDecoration(
                                    color: theme.accent.withAlpha(22),
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(
                                      color: theme.accent.withAlpha(110),
                                    ),
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Icon(
                                            LucideIcons.arrowRight,
                                            size: 14,
                                            color: theme.accentSoft,
                                          ),
                                          const SizedBox(width: 6),
                                          Expanded(
                                            child: Text(
                                              t.settingsModal.storage.nextDataLocation,
                                              style: TextStyle(
                                                fontSize: 12,
                                                fontWeight: FontWeight.w600,
                                                color: theme.textPrimary,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 8),
                                      if (targetPreview != null) ...[
                                        _buildPathRow(
                                          t.settingsModal.storage.dbPathLabel,
                                          '→ ${targetPreview.databaseFilePath}',
                                          theme,
                                          highlight: true,
                                        ),
                                        const Divider(
                                          color: Color(0x0DFFFFFF),
                                          height: 1,
                                        ),
                                        _buildPathRow(
                                          t
                                              .settingsModal
                                              .storage
                                              .coversPathLabel,
                                          '→ ${targetPreview.mediaDirectory}',
                                          theme,
                                          highlight: true,
                                        ),
                                        const Divider(
                                          color: Color(0x0DFFFFFF),
                                          height: 1,
                                        ),
                                        _buildPathRow(
                                          t.settingsModal.storage.logsPathLabel,
                                          '→ ${targetPreview.logsDirectory}',
                                          theme,
                                          highlight: true,
                                        ),
                                      ] else
                                        Text(
                                          t
                                              .settingsModal
                                              .storage
                                              .customPathPlaceholder,
                                          style: TextStyle(
                                            fontSize: 11,
                                            color: theme.textMuted,
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                              ],
                            ],
                          );
                        },
                      ),

                      const SizedBox(height: 20),
                      ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: theme.accent,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 18,
                            vertical: 12,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                        onPressed: _canSaveStorage
                            ? () => _handleSaveStorage(t)
                            : null,
                        child: _isSavingStorage
                            ? Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const SizedBox(
                                    width: 14,
                                    height: 14,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    t.settingsModal.storage.saving,
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              )
                            : Text(
                                t.settingsModal.storage.saveButton,
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 16),
          SettingsCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  t.settingsModal.storage.maintenance,
                  style: TextStyle(
                    color: theme.textPrimary,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 12),
                _buildFranchiseMaintenance(t, theme, maintenanceDisabled),
                const Divider(height: 24),

                // Persistent Search Cache
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      t.settingsModal.storage.searchCacheTitle,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: theme.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      t.settingsModal.storage.searchCacheDescription,
                      style: TextStyle(
                        fontSize: 12,
                        height: 1.4,
                        color: theme.textMuted,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Wrap(
                      spacing: 14,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFFB92B42),
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 12,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                          onPressed:
                              _searchCacheConfirming ||
                                  _searchCacheClearing ||
                                  maintenanceDisabled
                              ? null
                              : () => _handleClearSearchCache(t),
                          icon: _searchCacheClearing
                              ? const SizedBox(
                                  width: 14,
                                  height: 14,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Icon(LucideIcons.trash2, size: 14),
                          label: Text(
                            t.settingsModal.storage.searchCacheClearButton,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        if (cache != null)
                          Text(
                            t.settingsModal.storage.searchCacheSummary(
                              entries: cache.entryCount,
                              images: cache.imageFileCount,
                              size: _formatBytes(cache.entryCount == 0 && cache.imageFileCount == 0 ? 0 : cache.fileSizeBytes + cache.imageFileSizeBytes),
                            ),
                            style: TextStyle(
                              fontSize: 12,
                              color: theme.textMuted,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        if (_searchCacheLoading && cache == null)
                          const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                        if (_searchCacheLoadFailed)
                          TextButton(
                            onPressed: maintenanceDisabled
                                ? null
                                : _loadSearchCacheInfo,
                            child: Text(t.common.retry),
                          ),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          _buildFranchiseCounting(t, theme),
        ],
      ),
    );
  }

  Widget _buildFranchiseMaintenance(
    Translations t,
    TsundokuTheme theme,
    bool maintenanceDisabled,
  ) {
    final labels = t.settingsModal.storage;
    final unchecked = ref.watch(uncheckedFranchiseRelationsProvider);
    final count = unchecked.value;
    final job = ref.watch(
      jobsClientProvider.select((state) => state.activeFranchiseRelations),
    );
    final muted = TextStyle(fontSize: 12, height: 1.4, color: theme.textMuted);

    Widget action({
      required String label,
      required IconData icon,
      required ButtonVariant variant,
      required bool disabled,
      required bool loading,
      required VoidCallback onPressed,
    }) => IntrinsicWidth(
      child: TsundokuButton(
        size: ButtonSize.sm,
        variant: variant,
        disabled: disabled,
        loading: loading,
        onPressed: onPressed,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 6,
          children: [
            Icon(icon, size: 14),
            Flexible(child: Text(label)),
          ],
        ),
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          labels.franchiseRescanTitle,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.bold,
            color: theme.textPrimary,
          ),
        ),
        const SizedBox(height: 4),
        Text(labels.franchiseRescanDescription, style: muted),
        const SizedBox(height: 12),
        action(
          label: labels.franchiseRescanButton,
          icon: LucideIcons.gitFork,
          variant: ButtonVariant.primary,
          disabled: maintenanceDisabled,
          loading: _franchiseRescanning,
          onPressed: () => unawaited(_handleRescanFranchises(t)),
        ),
        const SizedBox(height: 16),
        Text(labels.franchiseRelationsDescription, style: muted),
        const SizedBox(height: 4),
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          children: [
            Text(
              count != null
                  ? labels.franchiseUncheckedCount(count: count)
                  : unchecked.hasError
                  ? labels.franchiseUncheckedFailed
                  : t.common.loading,
              style: muted.copyWith(
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            if (unchecked.hasError)
              TsundokuButton(
                size: ButtonSize.xs,
                variant: ButtonVariant.ghost,
                onPressed: () =>
                    ref.invalidate(uncheckedFranchiseRelationsProvider),
                child: Text(t.common.retry),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            action(
              label: labels.franchiseRelationsButton,
              icon: LucideIcons.cloudDownload,
              variant: ButtonVariant.secondary,
              disabled: maintenanceDisabled || job != null || count == 0,
              loading: _franchiseRelationsEnqueuing,
              onPressed: () => unawaited(_queueFranchiseRelations(t)),
            ),
            if (job != null)
              action(
                label: t.backgroundJobs.openWindow,
                icon: LucideIcons.activity,
                variant: ButtonVariant.ghost,
                disabled: false,
                loading: false,
                onPressed: () =>
                    ref.read(jobsClientProvider.notifier).openModal(),
              ),
          ],
        ),
      ],
    );
  }

  Widget _buildFranchiseCounting(Translations t, TsundokuTheme theme) {
    final state = ref.watch(franchiseCountingProvider);
    final selection = state.value;
    final labels = t.settingsModal.storage;

    ChoiceChip option(FranchiseCountingMode mode, String label) => ChoiceChip(
      label: Text(
        label,
        style: const TextStyle(fontFeatures: [FontFeature.tabularFigures()]),
      ),
      selected: selection?.mode == mode,
      onSelected: state.isLoading ||
              state.hasError ||
              selection == null ||
              selection.saving ||
              _isSavingStorage
          ? null
          : (selected) {
              if (selected) unawaited(_saveFranchiseCounting(mode, t));
            },
    );

    return SettingsCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            labels.franchiseCountingTitle,
            style: TextStyle(
              color: theme.textPrimary,
              fontSize: 14,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            labels.franchiseCountingDescription,
            style: TextStyle(color: theme.textMuted, fontSize: 12, height: 1.4),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              option(
                FranchiseCountingMode.groupAsOne,
                labels.franchiseCountAsOne,
              ),
              option(
                FranchiseCountingMode.countMembers,
                labels.franchiseCountMembers,
              ),
              if (state.isLoading || selection?.saving == true)
                const SizedBox(
                  height: 16,
                  width: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              if (state.hasError)
                TextButton.icon(
                  onPressed: () => ref.invalidate(franchiseCountingProvider),
                  icon: const Icon(LucideIcons.refreshCw, size: 14),
                  label: Text(t.common.retry),
                ),
            ],
          ),
          if (state case AsyncError(:final error))
            Text(
              errorMessage(error, t.locale),
              style: TextStyle(color: theme.danger, fontSize: 12),
            ),
        ],
      ),
    );
  }

  Widget _buildModeCard({
    required StorageMode mode,
    required IconData icon,
    required String label,
    required TsundokuTheme theme,
    bool disabled = false,
  }) {
    final isSelected = _storageMode == mode;

    return Opacity(
      opacity: disabled ? 0.45 : 1.0,
      child: InkWell(
        onTap: disabled || _isSavingStorage || isSelected
            ? null
            : () => setState(() => _storageMode = mode),
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: isSelected
                ? theme.accent.withAlpha(35)
                : Colors.white.withAlpha(5),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: isSelected ? theme.accent : Colors.white.withAlpha(20),
              width: isSelected ? 1.5 : 1.0,
            ),
          ),
          child: Row(
            children: [
              Icon(
                icon,
                size: 16,
                color: isSelected ? theme.accent : theme.textMuted,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                    color: isSelected ? Colors.white : theme.textSecondary,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _copyPath(String rawPath) async {
    final cleanPath = rawPath.startsWith('→ ') ? rawPath.substring(2) : rawPath;
    await platformService.copyText(cleanPath);
    if (!mounted) return;
    final t = ref.read(tProvider);
    _toast(
      title: t.settingsModal.storage.pathCopied,
      description: cleanPath,
      type: ToastType.success,
    );
  }

  Widget _buildPathRow(
    String label,
    String path,
    TsundokuTheme theme, {
    bool highlight = false,
  }) {
    final t = ref.watch(tProvider);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: highlight ? theme.textSecondary : theme.textMuted,
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Tooltip(
              message: t.settingsModal.storage.copyPathHint,
              child: InkWell(
                onTap: () => _copyPath(path),
                borderRadius: BorderRadius.circular(4),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 2,
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      Flexible(
                        child: Text(
                          path,
                          textAlign: TextAlign.end,
                          style: TextStyle(
                            fontSize: 12,
                            color: highlight
                                ? Colors.white
                                : theme.textSecondary,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Icon(
                        LucideIcons.copy,
                        size: 12,
                        color: theme.textMuted.withAlpha(160),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
