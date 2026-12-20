/// 1:1 port of `mediatracker-ui/src/features/settings/FirstRunStorageModal.svelte`.
///
/// Choose storage on first launch, save the configuration, and wait for the server to restart.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../shared/api/api.dart';
import '../../shared/api/server_restart.dart';
import '../../shared/api/server_connections.dart';
import '../../shared/api/server_session.dart';
import '../../shared/i18n/index.dart';
import '../../shared/types/models.dart';
import '../../shared/ui/modal.dart';
import '../../shared/ui/text_field.dart';

/// A failed startup check must leave the library usable.
class StorageCheckNotice extends ConsumerWidget {
  final VoidCallback onRetry;
  final VoidCallback onDismiss;

  const StorageCheckNotice({
    super.key,
    required this.onRetry,
    required this.onDismiss,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(tProvider);
    return SafeArea(
      child: Align(
        alignment: Alignment.bottomCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: Card(
            margin: const EdgeInsets.all(12),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(12),
              child: Wrap(
                spacing: 8,
                alignment: WrapAlignment.end,
                children: [
                  Semantics(
                    liveRegion: true,
                    child: Text(t.shellFlow.storageCheckFailed),
                  ),
                  TextButton(
                    onPressed: onDismiss,
                    child: Text(t.common.close),
                  ),
                  TextButton(
                    key: const ValueKey('retry-storage-check'),
                    onPressed: onRetry,
                    child: Text(t.common.retry),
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

class FirstRunStorageModal extends ConsumerStatefulWidget {
  final bool isOpen;
  final VoidCallback? onSaved;
  final StorageSettings? initialSettings;

  const FirstRunStorageModal({
    super.key,
    this.isOpen = true,
    this.onSaved,
    this.initialSettings,
  });

  @override
  ConsumerState<FirstRunStorageModal> createState() =>
      _FirstRunStorageModalState();
}

class _FirstRunStorageModalState extends ConsumerState<FirstRunStorageModal>
    with ServerDataState<FirstRunStorageModal> {
  bool _loading = true;
  bool _saving = false;
  StorageMode _mode = StorageMode.defaultMode;
  late final TextEditingController _customPathController;
  StorageSettings? _settings;
  StorageRequest? _pending;
  String? _error;
  int _generation = 0;

  bool _active(int generation) =>
      isCurrentServerData && widget.isOpen && generation == _generation;

  @override
  void initState() {
    super.initState();
    _customPathController = TextEditingController();
    if (widget.isOpen) {
      _loadSettings();
    }
  }

  @override
  void didUpdateWidget(FirstRunStorageModal oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.isOpen && widget.isOpen) {
      _saving = false;
      _pending = null;
      _loadSettings();
    }
  }

  @override
  void dispose() {
    _customPathController.dispose();
    super.dispose();
  }

  Future<void> _loadSettings() async {
    if (_saving) return;
    final generation = ++_generation;
    setState(() {
      _loading = true;
      _settings = null;
      _error = null;
    });
    try {
      final res =
          widget.initialSettings ??
          await ref.read(apiClientProvider).getStorageSettings();
      if (!_active(generation)) return;
      if (!res.isFirstRunSetupRequired || res.isDevSandbox) {
        _settings = res;
        widget.onSaved?.call();
        return;
      }
      _settings = res;
      _mode = res.mode;
      _customPathController.text = res.customPath ?? '';
    } catch (e) {
      if (_active(generation)) {
        _error = errorMessage(e, ref.read(i18nProvider));
      }
    } finally {
      if (_active(generation)) setState(() => _loading = false);
    }
  }

  bool _usingTarget(StorageSettings current, StorageRequest request) {
    if (current.isFirstRunSetupRequired || current.mode != request.mode) {
      return false;
    }
    // During shutdown the old process may already report the new storage.json.
    // Only the active root proves the selected directory is actually in use.
    final actual = current.dataDirectory ?? current.currentPaths?.rootDirectory;
    if (actual == null || actual.isEmpty) return false;
    if (request.mode == StorageMode.custom) {
      final path = request.customPath;
      final windows = RegExp(r'^[A-Za-z]:[\\/]|^\\\\').hasMatch(path);
      if (windows || path.startsWith('/')) {
        String canonical(String input) {
          final normalized = Uri.file(
            input,
            windows: windows,
          ).normalizePath().toString().replaceFirst(RegExp(r'/+$'), '');
          return windows ? normalized.toLowerCase() : normalized;
        }

        if (canonical(path) != canonical(actual)) return false;
      }
    }
    final expected = switch (request.mode) {
      StorageMode.defaultMode => _settings!.defaultDirectory,
      StorageMode.portable => _settings!.portableDirectory,
      // Relative paths are resolved by the server, not the client.
      StorageMode.custom => current.customPath,
    };
    return expected == actual;
  }

  Future<void> _handleSave() async {
    final generation = _generation;
    if (!_active(generation) || _saving || _loading || _settings == null) {
      return;
    }
    final customPath = _customPathController.text.trim();
    if (_pending == null && _mode == StorageMode.custom && customPath.isEmpty) {
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });
    final api = ref.read(apiClientProvider);
    try {
      if (_pending == null) {
        final request = StorageRequest(
          mode: _mode,
          customPath: _mode == StorageMode.custom ? customPath : '',
          migrateExistingData: false,
        );
        final reportRestart = ref.read(serverRestartProvider.notifier).reporter;
        final restartScheduled = await api.saveStorageSettings(request);
        if (!_active(generation)) return;
        if (restartScheduled) {
          _pending = request;
          await waitForBackendRestart(
            api,
            true,
            onRestartingChange: reportRestart,
          );
          if (!_active(generation)) return;
        }
      }

      if (_pending case final request?) {
        final current = await api.getStorageSettings();
        if (!_active(generation) || !_usingTarget(current, request)) return;
      }
    } catch (e) {
      if (_active(generation) && _pending == null) {
        _error = errorMessage(e, ref.read(i18nProvider));
      }
      return;
    } finally {
      if (_active(generation)) setState(() => _saving = false);
    }
    widget.onSaved?.call();
    if (_pending != null && isCurrentServerData) {
      ref.read(serverConnectionsProvider.notifier).clearAllInMemoryCaches();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.isOpen ||
        (_settings?.isDevSandbox ?? false) ||
        _settings?.isFirstRunSetupRequired == false) {
      return const SizedBox.shrink();
    }

    final t = ref.watch(tProvider);

    return TsundokuModal(
      isOpen: widget.isOpen,
      onClose: () {},
      closable: false,
      size: ModalSize.md,
      contentPadding: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Header
            Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: const Color(0x266366F1),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0x336366F1)),
                  ),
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
                      Text(
                        t.settings.storageSetupRequired,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        t.settingsModal.storage.description,
                        style: const TextStyle(
                          fontSize: 12,
                          color: Color(0xFF94A3B8),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),

            // Content
            Flexible(
              child: SingleChildScrollView(
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 180),
                  switchInCurve: Curves.easeOutCubic,
                  switchOutCurve: Curves.easeInCubic,
                  child: _saving
                      ? Padding(
                          key: const ValueKey('storage-saving'),
                          padding: const EdgeInsets.symmetric(vertical: 40),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const SizedBox(
                                width: 32,
                                height: 32,
                                child: CircularProgressIndicator(
                                  strokeWidth: 3,
                                  color: Color(0xFF818CF8),
                                ),
                              ),
                              const SizedBox(height: 16),
                              Text(
                                t.settings.storageApplying,
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w500,
                                  color: Colors.white,
                                ),
                              ),
                            ],
                          ),
                        )
                      : _loading
                      ? const SizedBox(
                          key: ValueKey('storage-loading'),
                          height: 160,
                          child: Center(
                            child: SizedBox(
                              width: 24,
                              height: 24,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Color(0xFF818CF8),
                              ),
                            ),
                          ),
                        )
                      : _pending != null
                      ? Column(
                          key: const ValueKey('storage-check'),
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Semantics(
                              liveRegion: true,
                              child: Text(t.settings.storageUnconfirmed),
                            ),
                            const SizedBox(height: 16),
                            Wrap(
                              spacing: 12,
                              children: [
                                TextButton(
                                  onPressed: () {
                                    if (!_saving) {
                                      setState(() => _pending = null);
                                    }
                                  },
                                  child: Text(t.common.back),
                                ),
                                ElevatedButton(
                                  onPressed: () async {
                                    if (_pending != null) await _handleSave();
                                  },
                                  child: Text(t.settings.storageCheckAgain),
                                ),
                              ],
                            ),
                          ],
                        )
                      : _settings == null
                      ? Column(
                          key: const ValueKey('storage-load-error'),
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (_error case final message?)
                              Semantics(liveRegion: true, child: Text(message)),
                            const SizedBox(height: 16),
                            ElevatedButton(
                              onPressed: _loadSettings,
                              child: Text(t.common.retry),
                            ),
                          ],
                        )
                      : Column(
                          key: const ValueKey('storage-options'),
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            // Option cards
                            Column(
                              children: [
                                _buildOptionCard(
                                  mode: StorageMode.defaultMode,
                                  icon: LucideIcons.server,
                                  title: t.settings.storageDefault,
                                  subtitle: _settings!.defaultDirectory,
                                ),
                                const SizedBox(height: 10),
                                _buildOptionCard(
                                  mode: StorageMode.portable,
                                  icon: LucideIcons.archive,
                                  title: t.settings.storagePortable,
                                  subtitle: _settings!.portableDirectory,
                                ),
                                const SizedBox(height: 10),
                                _buildOptionCard(
                                  mode: StorageMode.custom,
                                  icon: LucideIcons.folderOpen,
                                  title: t.settings.storageCustom,
                                  subtitle:
                                      t.settingsModal.storage.customPathLabel,
                                ),
                                AnimatedSize(
                                  duration: const Duration(milliseconds: 180),
                                  curve: Curves.easeOutCubic,
                                  child: _mode == StorageMode.custom
                                      ? Padding(
                                          padding: const EdgeInsets.only(
                                            top: 10,
                                          ),
                                          child: TsundokuTextField(
                                            controller: _customPathController,
                                            style: const TextStyle(
                                              fontSize: 13,
                                              color: Colors.white,
                                            ),
                                            backgroundColor: const Color(
                                              0x0AFFFFFF,
                                            ),
                                            borderColor: const Color(
                                              0x1AFFFFFF,
                                            ),
                                            focusedBorderColor: const Color(
                                              0x806366F1,
                                            ),
                                            placeholder: t
                                                .settingsModal
                                                .storage
                                                .customPathPlaceholder,
                                            hintStyle: const TextStyle(
                                              fontSize: 12,
                                              color: Color(0xFF64748B),
                                            ),
                                            onChanged: (_) => setState(() {}),
                                          ),
                                        )
                                      : const SizedBox.shrink(),
                                ),
                              ],
                            ),
                            if (_error case final message?) ...[
                              const SizedBox(height: 12),
                              Semantics(liveRegion: true, child: Text(message)),
                            ],
                            const SizedBox(height: 24),

                            // Action button
                            Row(
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: [
                                ElevatedButton(
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: const Color(0xFF4F46E5),
                                    foregroundColor: Colors.white,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 20,
                                      vertical: 10,
                                    ),
                                  ),
                                  onPressed:
                                      (_saving ||
                                          (_mode == StorageMode.custom &&
                                              _customPathController.text
                                                  .trim()
                                                  .isEmpty))
                                      ? null
                                      : _handleSave,
                                  child: Text(
                                    t.settings.storageConfirm,
                                    style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildOptionCard({
    required StorageMode mode,
    required IconData icon,
    required String title,
    required String subtitle,
  }) {
    final isSelected = _mode == mode;

    return InkWell(
      onTap: () => setState(() => _mode = mode),
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: isSelected ? const Color(0x266366F1) : const Color(0x05FFFFFF),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isSelected
                ? const Color(0x996366F1)
                : const Color(0x1AFFFFFF),
            width: isSelected ? 1.5 : 1,
          ),
        ),
        child: Row(
          children: [
            Icon(
              icon,
              size: 18,
              color: isSelected
                  ? const Color(0xFF818CF8)
                  : const Color(0xFF94A3B8),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: isSelected
                          ? Colors.white
                          : const Color(0xFFCBD5E1),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: const TextStyle(
                      fontSize: 11,
                      color: Color(0xFF94A3B8),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
