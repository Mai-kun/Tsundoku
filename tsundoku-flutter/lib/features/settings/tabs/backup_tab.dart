/// 1:1 port of `mediatracker-ui/src/features/settings/SettingsModal.svelte` (Tab: "backup").
///
/// Вкладка «Резервная копия»:
/// - Перенос конфигурации settings.jsonc (экспорт/импорт единого файла настроек)
/// - Экспорт полного архива медиатеки (SQLite + обложки) в .zip
/// - Экспорт таблицы данных (JSON / CSV)
/// - Восстановление из .zip архива с подтверждением и отображением размера файла
/// - Полный сброс медиатеки (Danger Zone) с обязательным вводом проверочного слова (УДАЛИТЬ)
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../shared/api/api.dart';
import '../../../shared/api/server_connections.dart';
import '../../../shared/i18n/index.dart';
import '../../../shared/platform/platform.dart';
import '../../../shared/theme/tsundoku_tokens.dart';
import '../../../shared/ui/button.dart';
import '../../../shared/ui/confirm_dialog.dart';
import '../../../shared/ui/text_field.dart';
import '../../../shared/ui/toast.dart';
import '../../../shared/ui/tsundoku_scroll.dart';
import '../../../shared/utils/ui_settings.dart';

final _resetCategoryCountsProvider = FutureProvider.autoDispose((ref) {
  ref.watch(serverSessionEpochProvider);
  return ref.watch(apiClientProvider).getResetCategoryCounts();
});

class BackupTab extends ConsumerStatefulWidget {
  const BackupTab({super.key});

  @override
  ConsumerState<BackupTab> createState() => _BackupTabState();
}

class _BackupTabState extends ConsumerState<BackupTab> {
  bool _isExporting = false;
  String? _exportingTableFormat; // 'json' | 'csv' | null
  bool _isRestoring = false;
  bool _isResetting = false;
  String? _resettingCategory;
  bool _isExportingConfig = false;
  bool _isImportingConfig = false;

  void _toast({
    required String title,
    required String description,
    ToastType type = ToastType.info,
  }) {
    ref.read(toastStoreProvider.notifier).show(
          ToastOptions(title: title, description: description, type: type),
        );
  }

  Future<void> _resetCategory(
    String key,
    String label,
    int count,
    Translations t,
  ) async {
    if (_isResetting || _resettingCategory != null) return;
    final api = ref.read(apiClientProvider);
    final copy = t.settingsModal.backup;
    try {
      final confirmed = await confirmAction(
        ref,
        ConfirmRequest(
          key: 'reset-category-$key',
          title: copy.resetCategoryTitle(category: label),
          description: copy.resetCategoryWarning(count: count),
          confirmLabel: t.common.delete,
          cancelLabel: t.common.cancel,
          danger: true,
          allowRemember: false,
        ),
      );
      if (!confirmed || !mounted) return;

      setState(() => _resettingCategory = key);
      await api.resetMediaCategory(key, count);
      if (!mounted) return;
      _toast(
        title: copy.resetCategorySuccess(category: label),
        description: t.toast.descSaved,
        type: ToastType.success,
      );
      ref.read(serverConnectionsProvider.notifier).clearAllInMemoryCaches();
    } catch (e) {
      if (!mounted) return;
      ref.invalidate(_resetCategoryCountsProvider);
      _toast(
        title: t.toast.actionFailed,
        description: errorMessage(e, t.locale),
        type: ToastType.error,
      );
    } finally {
      if (mounted) setState(() => _resettingCategory = null);
    }
  }

  Widget _categoryResetActions(Translations t) {
    final reset = t.settingsModal.backup.resetCategories;
    final navigation = t.navigation;
    final categories = [
      ('tvshow', navigation.tvshow, reset.tvshow, LucideIcons.tv),
      ('movie', navigation.movie, reset.movie, LucideIcons.film),
      ('anime', navigation.anime, reset.anime, LucideIcons.sparkles),
      ('manga', navigation.manga, reset.manga, LucideIcons.library),
      ('game', navigation.game, reset.game, LucideIcons.gamepad2),
      ('book', navigation.book, reset.book, LucideIcons.bookOpen),
    ];

    return ref.watch(_resetCategoryCountsProvider).when(
      loading: () => const SizedBox(
        width: 18,
        height: 18,
        child: CircularProgressIndicator(strokeWidth: 2),
      ),
      error: (_, _) => TextButton(
        onPressed: () => ref.invalidate(_resetCategoryCountsProvider),
        child: Text(t.common.retry),
      ),
      data: (counts) => Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final (key, label, action, icon) in categories)
            IntrinsicWidth(
              child: TsundokuButton(
                variant: ButtonVariant.danger,
                size: ButtonSize.md,
                loading: _resettingCategory == key,
                disabled: _isResetting ||
                    _resettingCategory != null ||
                    (counts[key] ?? 0) == 0,
                onPressed: () => _resetCategory(key, label, counts[key] ?? 0, t),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(icon, size: 14),
                    const SizedBox(width: 6),
                    Text(action),
                    const SizedBox(width: 6),
                    Text(
                      '${counts[key] ?? 0}',
                      style: const TextStyle(
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  String _formatTimestamp(DateTime dt, {bool includeTime = true}) {
    String pad(int n) => n.toString().padLeft(2, '0');
    final date = '${dt.year}${pad(dt.month)}${pad(dt.day)}';
    if (!includeTime) return date;
    return '$date-${pad(dt.hour)}${pad(dt.minute)}${pad(dt.second)}';
  }

  Future<void> _handleExportBackup(Translations t) async {
    if (_isExporting) return;
    setState(() => _isExporting = true);
    try {
      final bytes = await ref.read(apiClientProvider).exportBackup();
      final filename = 'tsundoku-backup-${_formatTimestamp(DateTime.now())}.zip';
      await platformService.saveFile(suggestedName: filename, bytes: bytes);
    } catch (e) {
      _toast(
        title: t.toast.actionFailed,
        description: errorMessage(e, t.locale),
        type: ToastType.error,
      );
    } finally {
      if (mounted) setState(() => _isExporting = false);
    }
  }

  Future<void> _handleExportTable(String format, Translations t) async {
    if (_exportingTableFormat != null) return;
    setState(() => _exportingTableFormat = format);
    try {
      final api = ref.read(apiClientProvider);
      final Uint8List bytes;
      if (format == 'json') {
        bytes = await api.exportLibraryJson();
      } else {
        bytes = await api.exportLibraryCsv();
      }
      final filename = 'tsundoku-library-${_formatTimestamp(DateTime.now(), includeTime: false)}.$format';
      await platformService.saveFile(suggestedName: filename, bytes: bytes);
    } catch (e) {
      _toast(
        title: t.toast.actionFailed,
        description: errorMessage(e, t.locale),
        type: ToastType.error,
      );
    } finally {
      if (mounted) setState(() => _exportingTableFormat = null);
    }
  }

  Future<void> _handlePickAndRestore(Translations t) async {
    if (_isRestoring) return;
    try {
      final picked = await platformService.pickFile();
      if (picked == null) return;

      if (!mounted) return;
      final confirmed = await _showRestoreConfirmDialog(context, picked.name, picked.bytes.length, t);
      if (confirmed != true) return;

      setState(() => _isRestoring = true);
      await ref.read(apiClientProvider).restoreBackup(picked.bytes, fileName: picked.name);
      ref.read(serverConnectionsProvider.notifier).clearAllInMemoryCaches();

      _toast(
        title: t.settingsModal.backup.restoreSuccess,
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
      if (mounted) setState(() => _isRestoring = false);
    }
  }

  // ------------------------------------------------------------------
  // Перенос конфигурации (settings.jsonc): экспорт и импорт единого файла.
  // ------------------------------------------------------------------

  Future<void> _handleExportConfig(Translations t) async {
    if (_isExportingConfig) return;
    setState(() => _isExportingConfig = true);
    try {
      // Серверный файл с комментариями — источник истины; локальный снимок —
      // фолбэк, если сервер недоступен.
      final raw = await ref.read(apiClientProvider).getUnifiedSettingsRaw() ??
          UiSettingsController.composeLocalJsonc(
              ref.read(uiSettingsProvider.notifier).unifiedSnapshot());
      final bytes = Uint8List.fromList(utf8.encode(raw));
      await platformService.saveFile(
        suggestedName: 'settings.jsonc',
        bytes: bytes,
      );
    } catch (e) {
      _toast(
        title: t.toast.actionFailed,
        description: errorMessage(e, t.locale),
        type: ToastType.error,
      );
    } finally {
      if (mounted) setState(() => _isExportingConfig = false);
    }
  }

  Future<void> _handleImportConfig(Translations t) async {
    if (_isImportingConfig) return;
    try {
      final picked = await platformService.pickFile();
      if (picked == null) return;

      setState(() => _isImportingConfig = true);
      final raw = utf8.decode(picked.bytes, allowMalformed: true);
      final error = await ref
          .read(uiSettingsProvider.notifier)
          .applyImportedJsonc(raw);
      if (!mounted) return;
      if (error != null) {
        _toast(
          title: t.settingsModal.backup.transferTitle,
          description: t.settingsModal.backup.transferImportInvalid,
          type: ToastType.error,
        );
        return;
      }
      _toast(
        title: t.settingsModal.backup.transferImportSuccess,
        description: t.settingsModal.backup.transferImportSuccessDesc,
        type: ToastType.success,
      );
    } catch (e) {
      _toast(
        title: t.toast.actionFailed,
        description: errorMessage(e, t.locale),
        type: ToastType.error,
      );
    } finally {
      if (mounted) setState(() => _isImportingConfig = false);
    }
  }

  Future<bool?> _showRestoreConfirmDialog(
    BuildContext context,
    String fileName,
    int byteSize,
    Translations t,
  ) {
    final sizeMb = (byteSize / (1024 * 1024)).toStringAsFixed(2);
    final theme = TsundokuTheme.of(context);

    return showDialog<bool>(
      context: context,
      barrierColor: const Color(0xCC090B10),
      builder: (dialogCtx) => Dialog(
        backgroundColor: const Color(0xFF151A26),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: Colors.white.withAlpha(20)),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: Colors.amber.withAlpha(30),
                        shape: BoxShape.circle,
                      ),
                      alignment: Alignment.center,
                      child: const Icon(LucideIcons.triangleAlert, size: 20, color: Colors.amber),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            t.settingsModal.backup.confirmModalTitle,
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: theme.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            t.settingsModal.backup.confirmModalWarning,
                            style: TextStyle(
                              fontSize: 12,
                              height: 1.4,
                              color: theme.textMuted,
                            ),
                          ),
                          const SizedBox(height: 12),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                            decoration: BoxDecoration(
                              color: theme.bgSurface,
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(color: Colors.white.withAlpha(25)),
                            ),
                            child: Row(
                              children: [
                                Text(
                                  t.settingsModal.backup.selectedFileLabel,
                                  style: TextStyle(fontSize: 12, color: theme.textMuted),
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    '$fileName ($sizeMb MB)',
                                    style: TextStyle(
                                      fontFamily: 'monospace',
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: theme.textPrimary,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 24),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      onPressed: () => Navigator.of(dialogCtx).pop(false),
                      child: Text(
                        t.settingsModal.backup.cancelButton,
                        style: TextStyle(color: theme.textMuted),
                      ),
                    ),
                    const SizedBox(width: 8),
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.red.shade700,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                      onPressed: () => Navigator.of(dialogCtx).pop(true),
                      icon: const Icon(LucideIcons.triangleAlert, size: 14),
                      label: Text(t.settingsModal.backup.confirmButton),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _handleResetModal(Translations t) async {
    if (_isResetting) return;

    final theme = TsundokuTheme.of(context);
    final confirmWord = t.settingsModal.backup.confirmationWord;

    bool keepApiKeys = true;
    final textController = TextEditingController();

    final navigator = Navigator.of(context, rootNavigator: true);
    final route = DialogRoute<bool>(
      context: context,
      barrierColor: const Color(0xCC090B10),
      builder: (dialogCtx) => StatefulBuilder(
        builder: (context, setDialogState) {
          final isMatch = textController.text.trim() == confirmWord;

          return Dialog(
            backgroundColor: const Color(0xFF151A26),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(color: Colors.white.withAlpha(20)),
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: Colors.red.withAlpha(30),
                            shape: BoxShape.circle,
                          ),
                          alignment: Alignment.center,
                          child: const Icon(LucideIcons.triangleAlert, size: 20, color: Colors.redAccent),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                t.settingsModal.backup.resetConfirmTitle,
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                  color: theme.textPrimary,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                t.settingsModal.backup.resetWarning,
                                style: TextStyle(
                                  fontSize: 12,
                                  height: 1.4,
                                  color: theme.textMuted,
                                ),
                              ),
                              const SizedBox(height: 14),
                              InkWell(
                                onTap: () {
                                  setDialogState(() => keepApiKeys = !keepApiKeys);
                                },
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Checkbox(
                                      value: keepApiKeys,
                                      activeColor: Colors.redAccent,
                                      onChanged: (val) {
                                        setDialogState(() => keepApiKeys = val ?? true);
                                      },
                                    ),
                                    Text(
                                      t.settingsModal.backup.keepApiKeys,
                                      style: TextStyle(fontSize: 12, color: theme.textPrimary),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 12),
                              RichText(
                                text: TextSpan(
                                  text: t.settingsModal.backup.typeToConfirm,
                                  style: TextStyle(fontSize: 12, color: theme.textMuted),
                                  children: [
                                    const TextSpan(text: ' '),
                                    TextSpan(
                                      text: confirmWord,
                                      style: const TextStyle(
                                        fontFamily: 'monospace',
                                        fontWeight: FontWeight.bold,
                                        color: Colors.redAccent,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 8),
                              TsundokuTextField(
                                controller: textController,
                                onChanged: (_) => setDialogState(() {}),
                                style: TextStyle(fontSize: 13, color: theme.textPrimary),
                                backgroundColor: theme.bgSurface,
                                borderColor: Colors.white.withAlpha(25),
                                focusedBorderColor: Colors.redAccent,
                                borderRadius: 6,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 24),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        TextButton(
                          onPressed: () => Navigator.of(dialogCtx).pop(false),
                          child: Text(
                            t.settingsModal.backup.cancelButton,
                            style: TextStyle(color: theme.textMuted),
                          ),
                        ),
                        const SizedBox(width: 8),
                        ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.red.shade700,
                            foregroundColor: Colors.white,
                            disabledBackgroundColor: Colors.red.shade900.withAlpha(80),
                            disabledForegroundColor: Colors.white38,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                          ),
                          onPressed: isMatch ? () => Navigator.of(dialogCtx).pop(true) : null,
                          icon: const Icon(LucideIcons.trash2, size: 14),
                          label: Text(t.settingsModal.backup.resetConfirmButton),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
    final result = await navigator.push(route);
    await route.completed;
    textController.dispose();

    if (result == true && mounted) {
      setState(() => _isResetting = true);
      try {
        await ref.read(apiClientProvider).resetAllData(keepApiKeys: keepApiKeys);
        ref.read(serverConnectionsProvider.notifier).clearAllInMemoryCaches();
        _toast(
          title: t.settingsModal.backup.resetSuccess,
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
        if (mounted) setState(() => _isResetting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(tProvider);
    final theme = TsundokuTheme.of(context);

    return TsundokuSmoothScrollView(
      padding: const EdgeInsets.all(24),
      child: Align(
        alignment: Alignment.topLeft,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 920),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // 0. Configuration Transfer (settings.jsonc)
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    t.settingsModal.backup.transferTitle,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: theme.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    t.settingsModal.backup.transferDescription,
                    style: TextStyle(
                      fontSize: 12,
                      height: 1.4,
                      color: theme.textMuted,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      TsundokuButton(
                        variant: ButtonVariant.secondary,
                        size: ButtonSize.md,
                        loading: _isExportingConfig,
                        disabled: _isImportingConfig,
                        onPressed: _isExportingConfig
                            ? null
                            : () => _handleExportConfig(t),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (!_isExportingConfig) ...[
                              const Icon(LucideIcons.fileJson, size: 14),
                              const SizedBox(width: 6),
                            ],
                            Text(
                              _isExportingConfig
                                  ? t.settingsModal.backup.transferExporting
                                  : t.settingsModal.backup.transferExportButton,
                              style: const TextStyle(
                                  fontSize: 12, fontWeight: FontWeight.w600),
                            ),
                          ],
                        ),
                      ),
                      TsundokuButton(
                        variant: ButtonVariant.secondary,
                        size: ButtonSize.md,
                        loading: _isImportingConfig,
                        disabled: _isExportingConfig,
                        onPressed: _isImportingConfig
                            ? null
                            : () => _handleImportConfig(t),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (!_isImportingConfig) ...[
                              const Icon(LucideIcons.fileUp, size: 14),
                              const SizedBox(width: 6),
                            ],
                            Text(
                              _isImportingConfig
                                  ? t.settingsModal.backup.transferImporting
                                  : t.settingsModal.backup.transferImportButton,
                              style: const TextStyle(
                                  fontSize: 12, fontWeight: FontWeight.w600),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              const Divider(color: Color(0x14FFFFFF), height: 36),

              // 1. Export Section
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          t.settingsModal.backup.exportTitle,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: theme.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          t.settingsModal.backup.exportDescription,
                          style: TextStyle(
                            fontSize: 12,
                            height: 1.4,
                            color: theme.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 16),
                  TsundokuButton(
                    variant: ButtonVariant.primary,
                    size: ButtonSize.md,
                    loading: _isExporting,
                    onPressed: _isExporting ? null : () => _handleExportBackup(t),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (!_isExporting) ...[
                          const Icon(LucideIcons.arrowDown, size: 14),
                          const SizedBox(width: 6),
                        ],
                        Text(
                          _isExporting
                              ? t.settingsModal.backup.exporting
                              : t.settingsModal.backup.exportButton,
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const Divider(color: Color(0x14FFFFFF), height: 36),

              // 2. Data Table Export (JSON / CSV)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          t.settingsModal.backup.exportDataTitle,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: theme.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          t.settingsModal.backup.exportDataDescription,
                          style: TextStyle(
                            fontSize: 12,
                            height: 1.4,
                            color: theme.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 16),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      TsundokuButton(
                        variant: ButtonVariant.secondary,
                        size: ButtonSize.md,
                        loading: _exportingTableFormat == 'json',
                        disabled: _exportingTableFormat != null,
                        onPressed: _exportingTableFormat != null
                            ? null
                            : () => _handleExportTable('json', t),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (_exportingTableFormat != 'json') ...[
                              const Icon(LucideIcons.fileText, size: 14),
                              const SizedBox(width: 6),
                            ],
                            Text(
                              _exportingTableFormat == 'json'
                                  ? t.settingsModal.backup.exportingTable
                                  : t.settingsModal.backup.exportJsonButton,
                              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                            ),
                          ],
                        ),
                      ),
                      TsundokuButton(
                        variant: ButtonVariant.secondary,
                        size: ButtonSize.md,
                        loading: _exportingTableFormat == 'csv',
                        disabled: _exportingTableFormat != null,
                        onPressed: _exportingTableFormat != null
                            ? null
                            : () => _handleExportTable('csv', t),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (_exportingTableFormat != 'csv') ...[
                              const Icon(LucideIcons.arrowDown, size: 14),
                              const SizedBox(width: 6),
                            ],
                            Text(
                              _exportingTableFormat == 'csv'
                                  ? t.settingsModal.backup.exportingTable
                                  : t.settingsModal.backup.exportCsvButton,
                              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              const Divider(color: Color(0x14FFFFFF), height: 36),

              // 3. Restore Section
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    t.settingsModal.backup.restoreTitle,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: theme.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    t.settingsModal.backup.restoreDescription,
                    style: TextStyle(fontSize: 12, height: 1.4, color: theme.textMuted),
                  ),
                  const SizedBox(height: 16),
                  IntrinsicWidth(
                    child: TsundokuButton(
                      variant: ButtonVariant.secondary,
                      size: ButtonSize.md,
                      loading: _isRestoring,
                      onPressed: _isRestoring ? null : () => _handlePickAndRestore(t),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (!_isRestoring) ...[
                            const Icon(LucideIcons.rotateCcw, size: 14),
                            const SizedBox(width: 6),
                          ],
                          Text(
                            _isRestoring
                                ? t.settingsModal.backup.restoring
                                : t.settingsModal.backup.selectFileButton,
                            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              const Divider(color: Color(0x14FFFFFF), height: 36),

              // 4. Reset Section
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    t.settingsModal.backup.resetTitle,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: theme.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    t.settingsModal.backup.resetDescription,
                    style: TextStyle(fontSize: 12, height: 1.4, color: theme.textMuted),
                  ),
                  const SizedBox(height: 16),
                  IntrinsicWidth(
                    child: TsundokuButton(
                      variant: ButtonVariant.danger,
                      size: ButtonSize.md,
                      loading: _isResetting,
                      onPressed: _isResetting || _resettingCategory != null
                          ? null
                          : () => _handleResetModal(t),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (!_isResetting) ...[
                            const Icon(LucideIcons.trash2, size: 14),
                            const SizedBox(width: 6),
                          ],
                          Text(
                            _isResetting
                                ? t.settingsModal.backup.resetting
                                : t.settingsModal.backup.resetButton,
                            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              _categoryResetActions(t),
            ],
          ),
        ),
      ),
    );
  }
}
