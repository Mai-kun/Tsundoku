/// 1:1 port of `mediatracker-ui/src/features/settings/SettingsModal.svelte` (Tab: "storage").
///
/// Вкладка «Хранилище»:
/// - Выбор режима хранения данных (По умолчанию / Portable / Свой путь)
/// - Перенос существующих данных при смене пути
/// - Отображение текущих путей (БД, обложки, логи)
/// - Сохранение с перезапуском бэкенда (waitForBackendRestart)
/// - Инструмент пересканирования франшиз (reindexFranchises)
/// - Управление постоянным кэшем поиска (статистика, очистка)
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../shared/api/api.dart';
import '../../../shared/api/server_restart.dart';
import '../../../shared/api/server_connections.dart';
import '../../../shared/i18n/index.dart';
import '../../../shared/platform/platform.dart';
import '../../../shared/theme/tsundoku_tokens.dart';
import '../../../shared/types/models.dart';
import '../../../shared/ui/confirm_dialog.dart';
import '../../../shared/ui/text_field.dart';
import '../../../shared/ui/toast.dart';
import '../../../shared/ui/tsundoku_scroll.dart';
import '../../../shared/utils/settings_jsonc_file.dart';

class StorageTab extends ConsumerStatefulWidget {
  const StorageTab({super.key});

  @override
  ConsumerState<StorageTab> createState() => _StorageTabState();
}

class _StorageTabState extends ConsumerState<StorageTab> {
  StorageSettings? _storage;
  bool _loading = false;
  String? _error;

  StorageMode _storageMode = StorageMode.defaultMode;
  late final TextEditingController _customPathController;
  bool _migrateExistingData = false;
  bool _isSavingStorage = false;

  // Franchise reindexing
  bool _franchiseRescanning = false;

  // Search cache
  SearchCacheInfoDto? _searchCacheInfo;
  bool _searchCacheClearing = false;

  @override
  void initState() {
    super.initState();
    _customPathController = TextEditingController()
      ..addListener(_onCustomPathChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadStorage();
      _loadSearchCacheInfo();
    });
  }

  void _onCustomPathChanged() {
    if (mounted && _storageMode == StorageMode.custom) {
      setState(() {});
    }
  }

  @override
  void dispose() {
    _customPathController
      ..removeListener(_onCustomPathChanged)
      ..dispose();
    super.dispose();
  }

  void _toast({
    required String title,
    required String description,
    ToastType type = ToastType.info,
  }) {
    ref.read(toastStoreProvider.notifier).show(
          ToastOptions(title: title, description: description, type: type),
        );
  }

  String _formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    if (bytes < 1024 * 1024 * 1024) return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(1)} GB';
  }

  Future<void> _loadStorage() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await ref.read(apiClientProvider).getStorageSettings();
      if (mounted) {
        setState(() {
          _storage = res;
          _storageMode = res.mode;
          _customPathController.text = res.customPath ?? '';
          _migrateExistingData = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = errorMessage(e, ref.read(i18nProvider)));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _loadSearchCacheInfo() async {
    try {
      final res = await ref.read(apiClientProvider).getSearchCacheInfo();
      if (mounted) setState(() => _searchCacheInfo = res);
    } catch (_) {}
  }

  Future<void> _handleSaveStorage(Translations t) async {
    if (_isSavingStorage) return;
    setState(() => _isSavingStorage = true);
    final api = ref.read(apiClientProvider);

    try {
      final restartScheduled = await api.saveStorageSettings(
        StorageRequest(
          mode: _storageMode,
          customPath: _customPathController.text.trim(),
          migrateExistingData: _migrateExistingData,
        ),
      );

      _toast(
        title: t.settingsModal.storage.savedToast,
        description: t.toast.descSaved,
        type: ToastType.success,
      );

      if (restartScheduled) {
        await waitForBackendRestart(
          api,
          true,
          onRestartingChange: (val) {
            ref.read(serverRestartProvider.notifier).setRestarting(val);
          },
        );
        if (!mounted) return;
        ref.read(serverConnectionsProvider.notifier).clearAllInMemoryCaches();
      } else {
        await _loadStorage();
      }
    } catch (e) {
      _toast(
        title: t.toast.actionFailed,
        description: errorMessage(e, t.locale),
        type: ToastType.error,
      );
    } finally {
      if (mounted) setState(() => _isSavingStorage = false);
    }
  }

  Future<void> _handleRescanFranchises(Translations t) async {
    if (_franchiseRescanning) return;
    setState(() => _franchiseRescanning = true);
    try {
      await ref.read(apiClientProvider).reindexFranchises();
      _toast(
        title: t.settingsModal.storage.franchiseDoneToast,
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
      if (mounted) setState(() => _franchiseRescanning = false);
    }
  }

  Future<void> _handleClearSearchCache(Translations t) async {
    if (_searchCacheClearing) return;

    final confirmed = await confirmAction(
      ref,
      ConfirmRequest(
        key: 'clear-search-cache',
        title: t.settingsModal.storage.searchCacheConfirm,
        confirmLabel: t.settingsModal.storage.searchCacheClearButton,
        danger: true,
      ),
    );
    if (!confirmed) return;

    setState(() => _searchCacheClearing = true);
    try {
      await ref.read(apiClientProvider).clearSearchCache();
      _toast(
        title: t.settingsModal.storage.searchCacheClearedToast,
        description: t.toast.descSaved,
        type: ToastType.success,
      );
      await _loadSearchCacheInfo();
    } catch (e) {
      _toast(
        title: t.toast.actionFailed,
        description: errorMessage(e, t.locale),
        type: ToastType.error,
      );
    } finally {
      if (mounted) setState(() => _searchCacheClearing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(tProvider);
    final theme = TsundokuTheme.of(context);
    final storage = _storage;

    return TsundokuSmoothScrollView(
      padding: const EdgeInsets.all(24),
      child: Align(
        alignment: Alignment.topLeft,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 920),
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

            if (_error != null)
              Container(
                margin: const EdgeInsets.only(bottom: 16),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.red.withAlpha(25),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  _error!,
                  style: const TextStyle(fontSize: 12, color: Color(0xFFFCA5A5)),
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
                          'Активен режим разработки (Dev Sandbox): все данные, база, обложки и логи принудительно изолированы в папке data-dev внутри проекта. Запись в системную папку пользователя заблокирована.',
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
                          children: cards.map((c) => Padding(padding: const EdgeInsets.only(bottom: 8), child: c)).toList(),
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
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: theme.textSecondary),
                    ),
                    const SizedBox(height: 6),
                    TsundokuTextField(
                      controller: _customPathController,
                      placeholder: t.settingsModal.storage.customPathPlaceholder,
                    ),
                  ],

                  const SizedBox(height: 16),
                  InkWell(
                    onTap: () => setState(() => _migrateExistingData = !_migrateExistingData),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Checkbox(
                          value: _migrateExistingData,
                          activeColor: theme.accent,
                          onChanged: (val) => setState(() => _migrateExistingData = val ?? false),
                        ),
                        Flexible(
                          child: Text(
                            t.settingsModal.storage.migrateLabel,
                            style: TextStyle(fontSize: 13, color: theme.textSecondary),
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
                      final isRu = t.$meta.locale == AppLocale.ru;
                      final current = storage.resolvedCurrentPaths;
                      final settingsFilePath = storage.resolvedSettingsFilePath;
                      final storageConfigFilePath =
                          storage.resolvedStorageConfigFilePath;
                      final clientSettingsPath =
                          createSettingsJsoncFileStore().path;
                      final showSeparateClientSettings =
                          clientSettingsPath != null &&
                              clientSettingsPath.isNotEmpty &&
                              clientSettingsPath.toLowerCase() !=
                                  settingsFilePath.toLowerCase();
                      final customInput = _customPathController.text.trim();
                      final hasSelectionChange = _storageMode != storage.mode ||
                          (_storageMode == StorageMode.custom &&
                              customInput != (storage.customPath ?? '').trim());
                      final targetPreview = hasSelectionChange
                          ? storage.previewPathsFor(_storageMode, customInput)
                          : null;

                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Текущее расположение данных (сейчас):',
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
                          const Divider(color: Color(0x0DFFFFFF), height: 1),
                          _buildPathRow(
                            t.settingsModal.storage.coversPathLabel,
                            current.mediaDirectory,
                            theme,
                          ),
                          const Divider(color: Color(0x0DFFFFFF), height: 1),
                          _buildPathRow(
                            t.settingsModal.storage.logsPathLabel,
                            current.logsDirectory,
                            theme,
                          ),
                          const Divider(color: Color(0x0DFFFFFF), height: 1),
                          _buildPathRow(
                            isRu
                                ? 'Файл настроек (settings.jsonc)'
                                : 'Settings file (settings.jsonc)',
                            settingsFilePath,
                            theme,
                          ),
                          const Divider(color: Color(0x0DFFFFFF), height: 1),
                          _buildPathRow(
                            isRu
                                ? 'Конфигурация хранилища (storage.json)'
                                : 'Storage config (storage.json)',
                            storageConfigFilePath,
                            theme,
                          ),
                          if (showSeparateClientSettings) ...[
                            const Divider(color: Color(0x0DFFFFFF), height: 1),
                            _buildPathRow(
                              isRu
                                  ? 'Локальные настройки клиента'
                                  : 'Client local settings',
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
                                crossAxisAlignment: CrossAxisAlignment.start,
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
                                          'Новое расположение (куда переместятся данные после сохранения):',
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
                                    const Divider(color: Color(0x0DFFFFFF), height: 1),
                                    _buildPathRow(
                                      t.settingsModal.storage.coversPathLabel,
                                      '→ ${targetPreview.mediaDirectory}',
                                      theme,
                                      highlight: true,
                                    ),
                                    const Divider(color: Color(0x0DFFFFFF), height: 1),
                                    _buildPathRow(
                                      t.settingsModal.storage.logsPathLabel,
                                      '→ ${targetPreview.logsDirectory}',
                                      theme,
                                      highlight: true,
                                    ),
                                  ] else
                                    Text(
                                      t.settingsModal.storage.customPathPlaceholder,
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
                      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                    onPressed: _isSavingStorage ? null : () => _handleSaveStorage(t),
                    child: _isSavingStorage
                        ? Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                t.settingsModal.storage.saving,
                                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                              ),
                            ],
                          )
                        : Text(
                            t.settingsModal.storage.saveButton,
                            textAlign: TextAlign.center,
                            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                          ),
                  ),
                ],
              ),
              const Divider(color: Color(0x14FFFFFF), height: 36),

              // Franchise Rescan
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    t.settingsModal.storage.franchiseRescanTitle,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                      color: theme.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    t.settingsModal.storage.franchiseRescanDescription,
                    style: TextStyle(fontSize: 12, height: 1.4, color: theme.textMuted),
                  ),
                  const SizedBox(height: 16),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: theme.accent,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                    onPressed: _franchiseRescanning ? null : () => _handleRescanFranchises(t),
                    icon: _franchiseRescanning
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                          )
                        : const Icon(LucideIcons.gitFork, size: 14),
                    label: Text(
                      t.settingsModal.storage.franchiseRescanButton,
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
              const Divider(color: Color(0x14FFFFFF), height: 36),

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
                    style: TextStyle(fontSize: 12, height: 1.4, color: theme.textMuted),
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
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                        ),
                        onPressed: _searchCacheClearing ? null : () => _handleClearSearchCache(t),
                        icon: _searchCacheClearing
                            ? const SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                              )
                            : const Icon(LucideIcons.trash2, size: 14),
                        label: Text(
                          t.settingsModal.storage.searchCacheClearButton,
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                        ),
                      ),
                      if (_searchCacheInfo != null)
                        Text(
                          '${_searchCacheInfo!.entryCount} записей, ${_searchCacheInfo!.imageFileCount} картинок (${_formatBytes((_searchCacheInfo!.entryCount == 0 && _searchCacheInfo!.imageFileCount == 0) ? 0 : _searchCacheInfo!.fileSizeBytes + _searchCacheInfo!.imageFileSizeBytes)})',
                          style: TextStyle(
                            fontSize: 12,
                            color: theme.textMuted,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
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
        onTap: disabled ? null : () => setState(() => _storageMode = mode),
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: isSelected ? theme.accent.withAlpha(35) : Colors.white.withAlpha(5),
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
    final cleanPath =
        rawPath.startsWith('→ ') ? rawPath.substring(2) : rawPath;
    await platformService.copyText(cleanPath);
    if (!mounted) return;
    final t = ref.read(tProvider);
    final isRu = t.$meta.locale == AppLocale.ru;
    _toast(
      title: isRu ? 'Путь скопирован' : 'Path copied',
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
    final isRu = ref.read(tProvider).$meta.locale == AppLocale.ru;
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
              message: isRu
                  ? 'Нажмите, чтобы скопировать путь'
                  : 'Click to copy path',
              child: InkWell(
                onTap: () => _copyPath(path),
                borderRadius: BorderRadius.circular(4),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      Flexible(
                        child: Text(
                          path,
                          textAlign: TextAlign.end,
                          style: TextStyle(
                            fontSize: 12,
                            color: highlight ? Colors.white : theme.textSecondary,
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
