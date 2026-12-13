/// 1:1 port of `mediatracker-ui/src/features/settings/SettingsModal.svelte` (Tab: "backup").
///
/// Import and export configuration, restore archives, and reset the library after confirmation.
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
import '../../../shared/ui/toast.dart';
import '../../../shared/utils/ui_settings.dart';
import '../settings_layout.dart';
import 'library_reset_dialog.dart';

class BackupTab extends ConsumerStatefulWidget {
  const BackupTab({super.key, this.embedded = false});

  final bool embedded;

  @override
  ConsumerState<BackupTab> createState() => _BackupTabState();
}

enum _FileOperation {
  backup,
  json,
  csv,
  exportConfig,
  pickRestore,
  confirmRestore,
  restore,
  pickConfig,
  importConfig,
}

class _BackupTabState extends ConsumerState<BackupTab> {
  _FileOperation? _fileOperation;
  bool _isResetDialogOpen = false;
  bool _isResetting = false;

  bool get _isExporting => _fileOperation == _FileOperation.backup;
  bool get _isRestoring => _fileOperation == _FileOperation.restore;
  bool get _isPickingRestore => _fileOperation == _FileOperation.pickRestore;
  bool get _isExportingConfig => _fileOperation == _FileOperation.exportConfig;
  bool get _isImportingConfig => _fileOperation == _FileOperation.importConfig;
  bool get _isPickingConfig => _fileOperation == _FileOperation.pickConfig;
  bool get _isResetInProgress => _isResetDialogOpen || _isResetting;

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

  String _formatTimestamp(DateTime dt, {bool includeTime = true}) {
    String pad(int n) => n.toString().padLeft(2, '0');
    final date = '${dt.year}${pad(dt.month)}${pad(dt.day)}';
    if (!includeTime) return date;
    return '$date-${pad(dt.hour)}${pad(dt.minute)}${pad(dt.second)}';
  }

  Future<void> _handleExportBackup(Translations t) async {
    if (_fileOperation != null || _isResetInProgress) return;
    setState(() => _fileOperation = _FileOperation.backup);
    final epoch = ref.read(serverSessionEpochProvider);
    try {
      await ref.read(uiSettingsProvider.notifier).flushPendingWrites();
      if (!mounted || epoch != ref.read(serverSessionEpochProvider)) return;
      final bytes = await ref.read(apiClientProvider).exportBackup();
      if (!mounted || epoch != ref.read(serverSessionEpochProvider)) return;
      final filename =
          'tsundoku-backup-${_formatTimestamp(DateTime.now())}.zip';
      await platformService.saveFile(
        suggestedName: filename,
        bytes: bytes,
        atomic: true,
      );
    } catch (e) {
      _toast(
        title: t.toast.actionFailed,
        description: errorMessage(e, t.locale),
        type: ToastType.error,
      );
    } finally {
      if (mounted) setState(() => _fileOperation = null);
    }
  }

  Future<void> _handleExportTable(_FileOperation format, Translations t) async {
    if (_fileOperation != null || _isResetInProgress) return;
    setState(() => _fileOperation = format);
    try {
      final api = ref.read(apiClientProvider);
      final Uint8List bytes;
      if (format == _FileOperation.json) {
        bytes = await api.exportLibraryJson();
      } else {
        bytes = await api.exportLibraryCsv();
      }
      final filename =
          'tsundoku-library-${_formatTimestamp(DateTime.now(), includeTime: false)}.${format.name}';
      await platformService.saveFile(suggestedName: filename, bytes: bytes);
    } catch (e) {
      _toast(
        title: t.toast.actionFailed,
        description: errorMessage(e, t.locale),
        type: ToastType.error,
      );
    } finally {
      if (mounted) setState(() => _fileOperation = null);
    }
  }

  Future<void> _handlePickAndRestore(Translations t) async {
    if (_fileOperation != null || _isResetInProgress) return;
    setState(() => _fileOperation = _FileOperation.pickRestore);
    final api = ref.read(apiClientProvider);
    try {
      final picked = await platformService.pickFile();
      if (picked == null || !mounted || api != ref.read(apiClientProvider)) {
        return;
      }
      if (picked.bytes.isEmpty) {
        _toast(
          title: t.toast.actionFailed,
          description: t.settingsModal.backup.emptyArchive,
          type: ToastType.error,
        );
        return;
      }

      setState(() => _fileOperation = _FileOperation.confirmRestore);
      final confirmed = await _showRestoreConfirmDialog(
        context,
        picked.name,
        picked.bytes.length,
        t,
      );
      if (confirmed != true || !mounted || api != ref.read(apiClientProvider)) {
        return;
      }

      setState(() => _fileOperation = _FileOperation.restore);
      final clearCaches = ref
          .read(serverConnectionsProvider.notifier)
          .clearAllInMemoryCaches;
      final staged = await api.restoreBackup(
        picked.bytes,
        fileName: picked.name,
      );
      if (!staged) clearCaches();

      _toast(
        title: staged
            ? t.settingsModal.backup.restoreQueued
            : t.settingsModal.backup.restoreSuccess,
        description: staged
            ? t.settingsModal.backup.restoreRestartDescription
            : t.toast.descSaved,
        type: ToastType.success,
      );
    } catch (e) {
      _toast(
        title: t.toast.actionFailed,
        description: errorMessage(e, t.locale),
        type: ToastType.error,
      );
    } finally {
      if (mounted) setState(() => _fileOperation = null);
    }
  }

  // ------------------------------------------------------------------
  // ------------------------------------------------------------------

  Future<void> _handleExportConfig(Translations t) async {
    if (_fileOperation != null) return;
    setState(() => _fileOperation = _FileOperation.exportConfig);
    final settings = ref.read(uiSettingsProvider.notifier);
    final epoch = ref.read(serverSessionEpochProvider);
    try {
      await settings.flushPendingWrites();
      if (!mounted || epoch != ref.read(serverSessionEpochProvider)) return;
      // Prefer the server's annotated settings file and fall back to a local snapshot when offline.
      final raw =
          await ref.read(apiClientProvider).getUnifiedSettingsRaw() ??
          UiSettingsController.composeLocalJsonc(settings.unifiedSnapshot());
      if (!mounted || epoch != ref.read(serverSessionEpochProvider)) return;
      final bytes = Uint8List.fromList(utf8.encode(raw));
      await platformService.saveFile(
        suggestedName: 'settings.jsonc',
        bytes: bytes,
        atomic: true,
      );
    } catch (e) {
      _toast(
        title: t.toast.actionFailed,
        description: errorMessage(e, t.locale),
        type: ToastType.error,
      );
    } finally {
      if (mounted) setState(() => _fileOperation = null);
    }
  }

  Future<void> _handleImportConfig(Translations t) async {
    if (_fileOperation != null) return;
    final epoch = ref.read(serverSessionEpochProvider);
    setState(() => _fileOperation = _FileOperation.pickConfig);
    try {
      final picked = await platformService.pickFile();
      if (picked == null ||
          !mounted ||
          epoch != ref.read(serverSessionEpochProvider)) {
        return;
      }

      setState(() => _fileOperation = _FileOperation.importConfig);
      final raw = utf8.decode(picked.bytes, allowMalformed: true);
      final error = await ref
          .read(uiSettingsProvider.notifier)
          .applyImportedJsonc(raw);
      if (!mounted || epoch != ref.read(serverSessionEpochProvider)) return;
      if (error != null) {
        _toast(
          title: t.settingsModal.backup.transferTitle,
          description: error,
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
      if (mounted) setState(() => _fileOperation = null);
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
                      child: const Icon(
                        LucideIcons.triangleAlert,
                        size: 20,
                        color: Colors.amber,
                      ),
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
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: theme.bgSurface,
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(
                                color: Colors.white.withAlpha(25),
                              ),
                            ),
                            child: Row(
                              children: [
                                Text(
                                  t.settingsModal.backup.selectedFileLabel,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: theme.textMuted,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    '$fileName (${t.detail.filesSizeMb(size: sizeMb)})',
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
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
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
    if (_fileOperation != null || _isResetInProgress) return;
    final api = ref.read(apiClientProvider);
    final serverEpoch = ref.read(serverSessionEpochProvider);
    LibraryResetSelection? selection;
    setState(() => _isResetDialogOpen = true);
    try {
      selection = await showDialog<LibraryResetSelection>(
        context: context,
        builder: (_) => LibraryResetDialog(translations: t),
      );
      if (selection == null ||
          !mounted ||
          api != ref.read(apiClientProvider) ||
          serverEpoch != ref.read(serverSessionEpochProvider)) {
        return;
      }

      setState(() => _isResetting = true);
      final clearCaches = ref
          .read(serverConnectionsProvider.notifier)
          .clearAllInMemoryCaches;
      final counts = selection.categoryCounts;
      if (counts == null) {
        await api.resetAllData(keepApiKeys: selection.keepApiKeys);
      } else {
        await api.resetMediaCategories(counts);
      }
      clearCaches();
      _toast(
        title: counts == null
            ? t.settingsModal.backup.resetSuccess
            : t.settingsModal.backup.resetCategoriesSuccess,
        description: t.toast.descSaved,
        type: ToastType.success,
      );
    } catch (e) {
      final batchUnsupported =
          (selection?.categoryCounts?.length ?? 0) > 1 &&
          e is ApiError &&
          (e.status == 404 || e.status == 405);
      _toast(
        title: t.toast.actionFailed,
        description: batchUnsupported
            ? t.settingsModal.backup.resetBatchRequiresUpdate
            : errorMessage(e, t.locale),
        type: ToastType.error,
      );
    } finally {
      if (mounted) {
        setState(() {
          _isResetting = false;
          _isResetDialogOpen = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(tProvider);
    final theme = TsundokuTheme.of(context);
    final fileBusy = _fileOperation != null;
    final libraryBusy = fileBusy || _isResetInProgress;
    final exportingJson = _fileOperation == _FileOperation.json;
    final exportingCsv = _fileOperation == _FileOperation.csv;

    Widget settingsHeading(Widget child) =>
        widget.embedded ? child : Expanded(child: child);

    Widget pairedActions(List<Widget> buttons) => Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [for (final button in buttons) IntrinsicWidth(child: button)],
    );

    final configuration = Column(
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
          style: TextStyle(fontSize: 12, height: 1.4, color: theme.textMuted),
        ),
        const SizedBox(height: 16),
        pairedActions([
          TsundokuButton(
            variant: ButtonVariant.secondary,
            size: ButtonSize.md,
            loading: _isExportingConfig,
            disabled: fileBusy,
            onPressed: fileBusy ? null : () => _handleExportConfig(t),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (!_isExportingConfig) ...[
                  const Icon(LucideIcons.download, size: 16),
                  const SizedBox(width: 6),
                ],
                Text(
                  _isExportingConfig
                      ? t.settingsModal.backup.transferExporting
                      : (t.settingsModal.backup.transferExport),
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          TsundokuButton(
            variant: ButtonVariant.secondary,
            size: ButtonSize.md,
            loading: _isImportingConfig || _isPickingConfig,
            disabled: fileBusy,
            onPressed: fileBusy ? null : () => _handleImportConfig(t),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (!_isImportingConfig && !_isPickingConfig) ...[
                  const Icon(LucideIcons.upload, size: 16),
                  const SizedBox(width: 6),
                ],
                Text(
                  _isImportingConfig
                      ? t.settingsModal.backup.transferImporting
                      : (t.settingsModal.backup.transferImport),
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ]),
      ],
    );

    final export = Flex(
      direction: widget.embedded ? Axis.vertical : Axis.horizontal,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        settingsHeading(
          Column(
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
        const SizedBox(width: 16, height: 12),
        TsundokuButton(
          variant: ButtonVariant.primary,
          size: ButtonSize.md,
          loading: _isExporting,
          disabled: libraryBusy,
          onPressed: libraryBusy ? null : () => _handleExportBackup(t),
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
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ],
    );

    final table = Flex(
      direction: widget.embedded ? Axis.vertical : Axis.horizontal,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        settingsHeading(
          Column(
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
        const SizedBox(width: 16, height: 12),
        pairedActions([
          TsundokuButton(
            variant: ButtonVariant.secondary,
            size: ButtonSize.md,
            loading: exportingJson,
            disabled: libraryBusy,
            onPressed: libraryBusy
                ? null
                : () => _handleExportTable(_FileOperation.json, t),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (!exportingJson) ...[
                  const Icon(LucideIcons.fileText, size: 14),
                  const SizedBox(width: 6),
                ],
                Text(
                  exportingJson
                      ? t.settingsModal.backup.exportingTable
                      : t.settingsModal.backup.exportJsonButton,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          TsundokuButton(
            variant: ButtonVariant.secondary,
            size: ButtonSize.md,
            loading: exportingCsv,
            disabled: libraryBusy,
            onPressed: libraryBusy
                ? null
                : () => _handleExportTable(_FileOperation.csv, t),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (!exportingCsv) ...[
                  const Icon(LucideIcons.arrowDown, size: 14),
                  const SizedBox(width: 6),
                ],
                Text(
                  exportingCsv
                      ? t.settingsModal.backup.exportingTable
                      : t.settingsModal.backup.exportCsvButton,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ]),
      ],
    );

    final restore = Column(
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
            loading: _isRestoring || _isPickingRestore,
            disabled: libraryBusy,
            onPressed: libraryBusy ? null : () => _handlePickAndRestore(t),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (!_isRestoring && !_isPickingRestore) ...[
                  const Icon(LucideIcons.rotateCcw, size: 14),
                  const SizedBox(width: 6),
                ],
                Text(
                  _isRestoring
                      ? t.settingsModal.backup.restoring
                      : t.settingsModal.backup.selectFileButton,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );

    final reset = SettingsCard(
      danger: true,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final horizontal =
              constraints.maxWidth >=
              400 * MediaQuery.textScalerOf(context).scale(14) / 14;
          final heading = Column(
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
                style: TextStyle(
                  fontSize: 12,
                  height: 1.4,
                  color: theme.textMuted,
                ),
              ),
            ],
          );
          return Flex(
            direction: horizontal ? Axis.horizontal : Axis.vertical,
            crossAxisAlignment: horizontal
                ? CrossAxisAlignment.center
                : CrossAxisAlignment.start,
            children: [
              if (horizontal) Expanded(child: heading) else heading,
              const SizedBox(width: 16, height: 12),
              IntrinsicWidth(
                child: TsundokuButton(
                  variant: ButtonVariant.danger,
                  loading: _isResetting,
                  disabled: libraryBusy,
                  onPressed: libraryBusy ? null : () => _handleResetModal(t),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (!_isResetting) ...[
                        const Icon(LucideIcons.trash2, size: 14),
                        const SizedBox(width: 6),
                      ],
                      Flexible(
                        child: Text(
                          _isResetting
                              ? t.settingsModal.backup.resetting
                              : t.settingsModal.backup.resetButton,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );

    return SettingsTabLayout(
      embedded: widget.embedded,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: widget.embedded
            ? [
                export,
                const SizedBox(height: 16),
                restore,
                const Divider(height: 32),
                table,
                const Divider(height: 32),
                configuration,
                const SizedBox(height: 20),
                reset,
              ]
            : [
                configuration,
                const Divider(height: 36),
                export,
                const Divider(height: 36),
                table,
                const Divider(height: 36),
                restore,
                const Divider(height: 36),
                reset,
              ],
      ),
    );
  }
}
