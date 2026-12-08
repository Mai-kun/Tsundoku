/// 1:1 port of `mediatracker-ui/src/features/settings/SettingsModal.svelte` (Tab: "update").
///
/// Вкладка «Обновление»:
/// - Проверка наличия обновлений приложения (checkAppUpdate).
/// - Отображение текущей версии, новой версии (current → latest), release notes.
/// - Живой прогресс-бар скачивания/распаковки (GET /api/system/updates/progress каждые 200 мс),
///   автообновление в 1 клик (applyAppUpdate) и ожидание перезапуска бэкенда (waitForBackendRestart).
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../shared/api/api.dart';
import '../../../shared/api/server_restart.dart';
import '../../../shared/i18n/index.dart';
import '../../../shared/platform/platform.dart';
import '../../../shared/theme/tsundoku_tokens.dart';
import '../../../shared/ui/context_menu_controller.dart';
import '../../../shared/ui/toast.dart';
import '../../../shared/utils/app_version.dart';
import '../settings_layout.dart';

final _updateCheckProvider =
    NotifierProvider<_UpdateCheckCache, UpdateCheckResult?>(
      _UpdateCheckCache.new,
      dependencies: [apiClientProvider, appVersionProvider],
    );

class _UpdateCheckCache extends Notifier<UpdateCheckResult?> {
  Future<UpdateCheckResult>? _pending;

  @override
  UpdateCheckResult? build() {
    ref.watch(apiClientProvider);
    _pending = null;
    return null;
  }

  Future<UpdateCheckResult> check() {
    final api = ref.read(apiClientProvider);
    return _pending ??= api
        .checkAppUpdate()
        .then((result) {
          if (ref.mounted && identical(api, ref.read(apiClientProvider))) {
            state = result;
            ref
                .read(appVersionProvider.notifier)
                .setConfirmedVersion(result.currentVersion);
          }
          return result;
        })
        .whenComplete(() {
          if (ref.mounted && identical(api, ref.read(apiClientProvider))) {
            _pending = null;
          }
        });
  }
}

class UpdateTab extends ConsumerStatefulWidget {
  const UpdateTab({super.key, this.embedded = false});

  final bool embedded;

  @override
  ConsumerState<UpdateTab> createState() => _UpdateTabState();
}

class _UpdateTabState extends ConsumerState<UpdateTab> {
  static const Duration _progressPollInterval = Duration(milliseconds: 200);

  late TsundokuApi _api;
  final _installProgress = ValueNotifier<UpdateInstallProgress?>(null);
  String? _applyError;
  bool _isChecking = false;
  bool _checkFailed = false;
  bool _isApplying = false;

  @override
  void initState() {
    super.initState();
    _api = ref.read(apiClientProvider);
    ref.listenManual(apiClientProvider, (_, api) {
      _api = api;
      setState(() {
        _isChecking = false;
        _checkFailed = false;
        _isApplying = false;
        _applyError = null;
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && identical(api, _api)) _handleCheckUpdate();
      });
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _handleCheckUpdate();
    });
  }

  @override
  void dispose() {
    _installProgress.dispose();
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

  Future<void> _handleCheckUpdate() async {
    if (_isChecking || _isApplying) return;
    final api = _api;
    setState(() {
      _isChecking = true;
      _checkFailed = false;
    });
    try {
      await ref.read(_updateCheckProvider.notifier).check();
    } catch (e) {
      if (!mounted || !identical(api, _api)) return;
      setState(() => _checkFailed = true);
      final t = ref.read(tProvider);
      _toast(
        title: t.toast.actionFailed,
        description: errorMessage(e, t.locale),
        type: ToastType.error,
      );
    } finally {
      if (mounted && identical(api, _api)) {
        setState(() => _isChecking = false);
      }
    }
  }

  Future<void> _handleApplyUpdate() async {
    if (_isApplying || _isChecking) return;
    final update = ref.read(_updateCheckProvider);
    if (update == null || !update.isUpdateAvailable || !update.canSelfUpdate) {
      return;
    }
    _installProgress.value = null;
    setState(() {
      _isApplying = true;
      _applyError = null;
    });
    final api = _api;
    final restart = ref.read(serverRestartProvider.notifier);
    final t = ref.read(tProvider);

    bool isCurrentSession() => mounted && identical(api, _api);

    try {
      await api.applyAppUpdate();
      var consecutivePollFailures = 0;
      while (isCurrentSession()) {
        UpdateInstallProgress? progress;
        try {
          progress = await api.getUpdateProgress();
          consecutivePollFailures = 0;
        } catch (_) {
          consecutivePollFailures++;
        }
        if (!isCurrentSession()) return;
        if (progress?.stage == 'failed') {
          final message = progress?.errorMessage?.trim();
          setState(() {
            _applyError = message == null || message.isEmpty
                ? t.toast.actionFailed
                : message;
          });
          return;
        }
        if (progress?.stage == 'idle') break;
        if (progress != null) _publishProgress(progress);
        if (progress?.stage == 'restarting' || consecutivePollFailures >= 3) {
          if (progress?.stage == 'restarting') {
            _toast(
              title: t.settingsModal.update.appliedToast,
              description: t.toast.descActionDone,
              type: ToastType.info,
            );
          }
          await waitForBackendRestart(
            api,
            true,
            onRestartingChange: restart.setRestarting,
          );
          break;
        }
        await Future<void>.delayed(_progressPollInterval);
      }

      if (!isCurrentSession()) return;
      final installed = await ref.read(_updateCheckProvider.notifier).check();
      if (!isCurrentSession()) return;
      final version = _normalizeVersionTag(installed.currentVersion);
      if (version.isEmpty ||
          version == _normalizeVersionTag(update.currentVersion)) {
        setState(() {
          _applyError = t.$meta.locale == AppLocale.ru
              ? 'Запущенная версия не изменилась.'
              : 'The running version did not change.';
        });
        return;
      }
      _toast(
        title: t.settingsModal.update.restartedToast,
        description: t.toast.descSaved,
        type: ToastType.success,
      );
    } catch (e) {
      if (!isCurrentSession()) return;
      setState(() => _applyError = errorMessage(e, t.locale));
      _toast(
        title: t.toast.actionFailed,
        description: errorMessage(e, t.locale),
        type: ToastType.error,
      );
    } finally {
      if (isCurrentSession()) setState(() => _isApplying = false);
    }
  }

  void _publishProgress(UpdateInstallProgress progress) {
    final current = _installProgress.value;
    if (current?.stage == progress.stage &&
        current?.bytesReceived == progress.bytesReceived &&
        current?.totalBytes == progress.totalBytes &&
        current?.percent == progress.percent) {
      return;
    }
    _installProgress.value = progress;
  }

  String _resolveStageLabel(Translations t, String stage) {
    final u = t.settingsModal.update;
    return switch (stage) {
      'extracting' => u.stageExtracting,
      'restarting' => u.stageRestarting,
      _ => u.stageDownloading,
    };
  }

  String _formatProgressMetrics(
    Translations t,
    UpdateInstallProgress progress,
  ) {
    final pct = '${progress.percent.clamp(0, 100)}%';
    if (progress.totalBytes != null && progress.totalBytes! > 0) {
      final received = formatLocalizedFileSize(t, progress.bytesReceived);
      final total = formatLocalizedFileSize(t, progress.totalBytes!);
      return '$pct · $received / $total';
    }
    if (progress.bytesReceived > 0) {
      final received = formatLocalizedFileSize(t, progress.bytesReceived);
      return '$pct · $received';
    }
    return pct;
  }

  String _resolveUnavailableReason(Translations t, String? code) {
    final reasons = t.settingsModal.update.unavailableReasons;
    return switch (code) {
      'container' => reasons.container,
      'read_only' => reasons.readOnly,
      'no_asset_windows' => reasons.noAssetWindows,
      'no_asset_linux' => reasons.noAssetLinux,
      'no_asset_linux_appimage' => reasons.noAssetLinuxAppImage,
      'unsupported_os' => reasons.unsupportedOs,
      _ => reasons.fallback,
    };
  }

  String _formatPublishedDate(String? raw) {
    if (raw == null || raw.trim().isEmpty) return '';
    final parsed = DateTime.tryParse(raw.trim());
    if (parsed == null) return raw.trim();
    final local = parsed.toLocal();
    final y = local.year.toString().padLeft(4, '0');
    final m = local.month.toString().padLeft(2, '0');
    final d = local.day.toString().padLeft(2, '0');
    return '$d.$m.$y';
  }

  static final RegExp _fullChangelogLineRe = RegExp(
    r'^\s*\*{0,2}Full Changelog\*{0,2}:\s*(https?://\S+)\s*$',
    caseSensitive: false,
    multiLine: true,
  );

  static ({String body, String? compareUrl}) _splitCompareLink(String? raw) {
    if (raw == null || raw.trim().isEmpty) {
      return (body: '', compareUrl: null);
    }
    String? compareUrl;
    final cleaned = raw.replaceAllMapped(_fullChangelogLineRe, (m) {
      compareUrl ??= m.group(1)?.trim();
      return '';
    }).trim();
    return (body: cleaned, compareUrl: compareUrl);
  }

  static String _normalizeVersionTag(String raw) =>
      raw.trim().replaceFirst(RegExp(r'^[vV]'), '');

  static final _stableVersionPattern = RegExp(r'^\d+\.\d+\.\d+$');

  static String? _stableVersion(String? raw) {
    final normalized = _normalizeVersionTag(raw ?? '');
    if (!_stableVersionPattern.hasMatch(normalized)) return null;
    return normalized.split('.').map(BigInt.parse).join('.');
  }

  static int _compareVersions(String first, String second) {
    final a = first.split('.');
    final b = second.split('.');
    for (var i = 0; i < a.length; i++) {
      final order = BigInt.parse(a[i]).compareTo(BigInt.parse(b[i]));
      if (order != 0) return order;
    }
    return 0;
  }

  static Map<String, ReleaseEntry> _publishedReleases(
    UpdateCheckResult update,
  ) {
    final releases = <String, ReleaseEntry>{};

    void addRelease(ReleaseEntry release) {
      final version = _stableVersion(release.tagName);
      if (version == null) return;
      final previous = releases[version];
      final previousNotes = previous?.notes;
      releases[version] = ReleaseEntry(
        tagName: 'v$version',
        title: previous?.title ?? release.title,
        notes: previousNotes?.trim().isNotEmpty == true
            ? previousNotes
            : release.notes,
        publishedAt: previous?.publishedAt ?? release.publishedAt,
        releaseUrl: previous?.releaseUrl ?? release.releaseUrl,
      );
    }

    for (final release in update.releases) {
      addRelease(release);
    }

    final latest = _stableVersion(update.latestVersion);
    final current = _stableVersion(update.currentVersion);
    final urlTag = Uri.tryParse(update.releaseUrl ?? '')
        ?.pathSegments
        .lastOrNull;
    final metadataVersion = update.isUpdateAvailable || latest == current
        ? latest
        : _stableVersion(urlTag);
    if (metadataVersion != null &&
        (metadataVersion == current || metadataVersion == latest)) {
      addRelease(
        ReleaseEntry(
          tagName: metadataVersion,
          title: update.releaseTitle,
          notes: update.releaseNotes,
          publishedAt: update.publishedAt,
          releaseUrl: update.releaseUrl,
        ),
      );
    }
    if (latest != null) {
      releases.putIfAbsent(latest, () => ReleaseEntry(tagName: 'v$latest'));
    }
    return releases;
  }

  Widget _buildChangelogCard(
    Translations t,
    TsundokuTheme theme,
    UpdateCheckResult? update,
  ) {
    if (update == null) return const SizedBox.shrink();
    final u = t.settingsModal.update;
    final releases = _publishedReleases(update);
    final currentVersion = _stableVersion(update.currentVersion);
    final offeredVersion = update.isUpdateAvailable
        ? _stableVersion(update.latestVersion)
        : null;
    final featuredVersion = offeredVersion ?? currentVersion;
    final featured = releases.remove(featuredVersion);
    final missingNotes = t.$meta.locale == AppLocale.ru
        ? 'Описание релиза отсутствует.'
        : 'No release notes are available.';
    final historyLimit = offeredVersion == null && featured != null ? 4 : 5;
    final historyItems = _buildHistoryEntries(releases)
        .take(historyLimit)
        .toList();
    if (featured == null && historyItems.isEmpty) {
      return const SizedBox.shrink();
    }

    final split = _splitCompareLink(featured?.notes);
    final compareUrl = split.compareUrl;
    final releaseTitle = featured?.title?.trim();
    final publishedFormatted = _formatPublishedDate(featured?.publishedAt);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Divider(color: Color(0x14FFFFFF), height: 32),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 10,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(LucideIcons.fileText, size: 15, color: theme.accent),
                    const SizedBox(width: 8),
                    Text(
                      u.changelogTitle,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: theme.textPrimary,
                      ),
                    ),
                  ],
                ),
                if (featured != null)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: theme.accent.withAlpha(28),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: theme.accent.withAlpha(75)),
                    ),
                    child: Text(
                      (releaseTitle != null && releaseTitle.isNotEmpty)
                          ? releaseTitle
                          : featured.tagName,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: theme.accentSoft,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                if (publishedFormatted.isNotEmpty)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withAlpha(10),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: Colors.white.withAlpha(20)),
                    ),
                    child: Text(
                      u.changelogPublishedAt(date: publishedFormatted),
                      style: TextStyle(
                        fontSize: 11,
                        color: theme.textMuted,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
              ],
            ),
            if (featured != null) ...[
              const SizedBox(height: 8),
              Text(
                offeredVersion != null
                    ? u.changelogNewVersionTitle(version: featured.tagName)
                    : u.changelogCurrentVersionTitle(version: featuredVersion!),
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: theme.textSecondary,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              if (split.body.isEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  missingNotes,
                  style: TextStyle(fontSize: 11, color: theme.textMuted),
                ),
              ] else ...[
                const SizedBox(height: 12),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Colors.black.withAlpha(45),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Colors.white.withAlpha(15)),
                  ),
                  child: _ChangelogMarkdownView(
                    markdown: split.body,
                    theme: theme,
                  ),
                ),
              ],
              if (compareUrl != null) ...[
                const SizedBox(height: 10),
                Align(
                  alignment: Alignment.centerLeft,
                  child: _buildCompareLink(
                    theme,
                    u.changelogCompareCommits,
                    compareUrl,
                  ),
                ),
              ],
            ],
          ],
        ),
        if (historyItems.isNotEmpty) ...[
          const Divider(color: Color(0x14FFFFFF), height: 32),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(LucideIcons.history, size: 15, color: theme.accent),
                  const SizedBox(width: 8),
                  Text(
                    u.changelogHistoryTitle,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: theme.textPrimary,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              for (var i = 0; i < historyItems.length; i++) ...[
                if (i > 0) const SizedBox(height: 10),
                _ReleaseHistoryItemCard(
                  key: ValueKey(historyItems[i].tag),
                  entry: historyItems[i],
                  theme: theme,
                  compareLabel: u.changelogCompareCommits,
                  missingNotes: missingNotes,
                ),
              ],
            ],
          ),
        ],
      ],
    );
  }

  Iterable<_ReleaseHistoryEntry> _buildHistoryEntries(
    Map<String, ReleaseEntry> releases,
  ) sync* {
    final versions = releases.keys.toList()
      ..sort((a, b) => _compareVersions(b, a));
    for (final version in versions) {
      final release = releases[version]!;
      final split = _splitCompareLink(release.notes);
      yield (
        tag: release.tagName,
        date: _formatPublishedDate(release.publishedAt),
        notes: split.body,
        url: release.releaseUrl?.trim(),
        compareUrl: split.compareUrl,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(tProvider);
    final u = t.settingsModal.update;
    final theme = TsundokuTheme.of(context);
    final knownVersion = ref.watch(appVersionProvider);
    final update = ref.watch(_updateCheckProvider);

    return SettingsTabLayout(
      embedded: widget.embedded,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                t.settingsModal.tabs.update,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: theme.textPrimary,
                ),
              ),
              const SizedBox(height: 16),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: !_checkFailed && update == null
                            ? Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    u.currentVersion(version: knownVersion),
                                    style: TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w600,
                                      color: theme.textPrimary,
                                      fontFeatures: const [
                                        FontFeature.tabularFigures(),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    u.checking,
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: theme.textMuted,
                                    ),
                                  ),
                                ],
                              )
                            : update != null
                            ? Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    u.currentVersion(
                                      version: update.currentVersion,
                                    ),
                                    style: TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w600,
                                      color: theme.textPrimary,
                                      fontFeatures: const [
                                        FontFeature.tabularFigures(),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  if (update.isUpdateAvailable &&
                                      update.canSelfUpdate) ...[
                                    Text(
                                      u.updateAvailable(
                                        current: update.currentVersion,
                                        latest: update.latestVersion ?? '',
                                      ),
                                      style: const TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600,
                                        color: Color(0xFF34D399),
                                      ),
                                    ),
                                    if (update.assetSizeBytes != null &&
                                        update.assetSizeBytes! > 0) ...[
                                      const SizedBox(height: 2),
                                      Text(
                                        u.assetSize(
                                          size: formatLocalizedFileSize(
                                            t,
                                            update.assetSizeBytes!,
                                          ),
                                        ),
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: theme.textMuted,
                                        ),
                                      ),
                                    ],
                                  ] else if (update.isUpdateAvailable) ...[
                                    Text(
                                      u.updateAvailable(
                                        current: update.currentVersion,
                                        latest: update.latestVersion ?? '',
                                      ),
                                      style: const TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600,
                                        color: Color(0xFFFBBF24),
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      _resolveUnavailableReason(
                                        t,
                                        update.selfUpdateUnavailableReason,
                                      ),
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                        color: Color(0xFFF87171),
                                      ),
                                    ),
                                  ] else
                                    Text(
                                      u.upToDate,
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: theme.textMuted,
                                      ),
                                    ),
                                ],
                              )
                            : Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    u.currentVersion(version: knownVersion),
                                    style: TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w600,
                                      color: theme.textPrimary,
                                      fontFeatures: const [
                                        FontFeature.tabularFigures(),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    u.loadFailed,
                                    style: TextStyle(
                                      fontSize: 13,
                                      color: theme.textMuted,
                                    ),
                                  ),
                                ],
                              ),
                      ),
                      const SizedBox(width: 16),
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: theme.textSecondary,
                          side: BorderSide(color: theme.borderSubtle),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                        onPressed: (_isChecking || _isApplying)
                            ? null
                            : _handleCheckUpdate,
                        icon: _isChecking
                            ? const SizedBox(
                                width: 13,
                                height: 13,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(LucideIcons.refreshCw, size: 13),
                        label: Text(
                          u.checkButton,
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                    ],
                  ),
                  if (_checkFailed && update != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        u.loadFailed,
                        style: TextStyle(fontSize: 12, color: theme.textMuted),
                      ),
                    ),
                  if (update != null &&
                      update.isUpdateAvailable &&
                      update.canSelfUpdate) ...[
                    const SizedBox(height: 16),
                    Wrap(
                      spacing: 12,
                      runSpacing: 10,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: theme.accent,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 20,
                              vertical: 12,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                          onPressed: _isApplying || _isChecking
                              ? null
                              : _handleApplyUpdate,
                          icon: _isApplying
                              ? const SizedBox(
                                  width: 14,
                                  height: 14,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Icon(LucideIcons.download, size: 14),
                          label: Text(
                            u.installButton,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        if (update.releaseUrl != null &&
                            update.releaseUrl!.isNotEmpty)
                          LinkContextArea(
                            url: update.releaseUrl,
                            child: OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                foregroundColor: theme.textSecondary,
                                side: BorderSide(color: theme.borderSubtle),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 12,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(8),
                                ),
                              ),
                              onPressed: _isApplying
                                  ? null
                                  : () => platformService.openExternalUrl(
                                      update.releaseUrl!,
                                    ),
                              icon: const Icon(
                                LucideIcons.externalLink,
                                size: 14,
                              ),
                              label: Text(
                                u.openOnGithub,
                                style: const TextStyle(fontSize: 13),
                              ),
                            ),
                          ),
                      ],
                    ),
                    if (_isApplying) ...[
                      const SizedBox(height: 16),
                      ValueListenableBuilder<UpdateInstallProgress?>(
                        valueListenable: _installProgress,
                        builder: (context, progress, _) => Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: Colors.black.withAlpha(40),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: theme.borderSubtle),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      progress == null
                                          ? (t.$meta.locale == AppLocale.ru
                                                ? 'Подготовка обновления…'
                                                : 'Preparing update…')
                                          : _resolveStageLabel(
                                              t,
                                              progress.stage,
                                            ),
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                        color: theme.textPrimary,
                                      ),
                                    ),
                                  ),
                                  if (progress != null) ...[
                                    const SizedBox(width: 12),
                                    Text(
                                      _formatProgressMetrics(t, progress),
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                        color: theme.textSecondary,
                                        fontFeatures: const [
                                          FontFeature.tabularFigures(),
                                        ],
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                              const SizedBox(height: 8),
                              ClipRRect(
                                borderRadius: BorderRadius.circular(999),
                                child: progress == null
                                    ? LinearProgressIndicator(
                                        minHeight: 6,
                                        color: theme.accent,
                                        backgroundColor: theme.bgElevated,
                                      )
                                    : TweenAnimationBuilder<double>(
                                        tween: Tween<double>(
                                          end:
                                              progress.percent.clamp(0, 100) /
                                              100.0,
                                        ),
                                        duration: const Duration(
                                          milliseconds: 180,
                                        ),
                                        curve: Curves.easeOutCubic,
                                        builder: (context, value, _) =>
                                            LinearProgressIndicator(
                                              value: value,
                                              minHeight: 6,
                                              color: theme.accent,
                                              backgroundColor: theme.bgElevated,
                                            ),
                                      ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                    if (_applyError != null) ...[
                      const SizedBox(height: 14),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF87171).withAlpha(20),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: const Color(0xFFF87171).withAlpha(90),
                          ),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              LucideIcons.circleAlert,
                              size: 16,
                              color: Color(0xFFF87171),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                _applyError!,
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: Color(0xFFF87171),
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                foregroundColor: const Color(0xFFF87171),
                                side: BorderSide(
                                  color: const Color(0xFFF87171).withAlpha(120),
                                ),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 8,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(6),
                                ),
                              ),
                              onPressed: _isApplying || _isChecking
                                  ? null
                                  : _handleApplyUpdate,
                              icon: const Icon(LucideIcons.rotateCcw, size: 13),
                              label: Text(
                                u.retryButton,
                                style: const TextStyle(fontSize: 12),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ] else if (update != null &&
                      update.isUpdateAvailable &&
                      update.releaseUrl != null &&
                      update.releaseUrl!.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    LinkContextArea(
                      url: update.releaseUrl,
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: theme.accent,
                          side: BorderSide(color: theme.accent.withAlpha(100)),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 10,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                        onPressed: () =>
                            platformService.openExternalUrl(update.releaseUrl!),
                        icon: const Icon(LucideIcons.externalLink, size: 14),
                        label: Text(u.openOnGithub),
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
          _buildChangelogCard(t, theme, update),
        ],
      ),
    );
  }
}

class _ChangelogMarkdownView extends StatelessWidget {
  final String markdown;
  final TsundokuTheme theme;

  const _ChangelogMarkdownView({required this.markdown, required this.theme});

  static final RegExp _headingRe = RegExp(r'^(#{1,4})\s+(.+)$');
  static final RegExp _bulletRe = RegExp(r'^(\s*)[-*]\s+(.+)$');
  static final RegExp _numberedRe = RegExp(r'^(\s*)(\d+\.)\s+(.+)$');
  static final RegExp _inlineTokenRe = RegExp(
    r'\*\*[^*]+\*\*|__[^_]+__|`[^`]+`|\[([^\]]+)\]\((https?://[^\s)]+)\)',
  );

  @override
  Widget build(BuildContext context) {
    final lines = markdown.replaceAll('\r\n', '\n').split('\n');
    final children = <Widget>[];

    for (final rawLine in lines) {
      final line = rawLine.trimRight();
      if (line.trim().isEmpty) {
        if (children.isNotEmpty) {
          children.add(const SizedBox(height: 6));
        }
        continue;
      }

      final headingMatch = _headingRe.firstMatch(line.trim());
      if (headingMatch != null) {
        final level = headingMatch.group(1)!.length;
        final text = headingMatch.group(2)!.trim();
        children.add(
          Padding(
            padding: EdgeInsets.only(top: children.isEmpty ? 0 : 8, bottom: 4),
            child: Text.rich(
              _parseInline(
                text,
                baseStyle: TextStyle(
                  fontSize: level <= 2 ? 13.5 : 12.5,
                  fontWeight: FontWeight.w700,
                  color: theme.textPrimary,
                  height: 1.4,
                ),
              ),
            ),
          ),
        );
        continue;
      }

      final bulletMatch = _bulletRe.firstMatch(line);
      if (bulletMatch != null) {
        final indent = (bulletMatch.group(1)!.length ~/ 2) * 14.0;
        final body = bulletMatch.group(2)!.trim();
        children.add(
          Padding(
            padding: EdgeInsets.only(left: indent, bottom: 4),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 1, right: 8),
                  child: Text(
                    '•',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                      color: theme.accentSoft,
                      height: 1.4,
                    ),
                  ),
                ),
                Expanded(
                  child: Text.rich(
                    _parseInline(
                      body,
                      baseStyle: TextStyle(
                        fontSize: 12.5,
                        color: theme.textSecondary,
                        height: 1.45,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
        continue;
      }

      final numberedMatch = _numberedRe.firstMatch(line);
      if (numberedMatch != null) {
        final indent = (numberedMatch.group(1)!.length ~/ 2) * 14.0;
        final marker = numberedMatch.group(2)!;
        final body = numberedMatch.group(3)!.trim();
        children.add(
          Padding(
            padding: EdgeInsets.only(left: indent, bottom: 4),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: Text(
                    marker,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: theme.accentSoft,
                      height: 1.45,
                    ),
                  ),
                ),
                Expanded(
                  child: Text.rich(
                    _parseInline(
                      body,
                      baseStyle: TextStyle(
                        fontSize: 12.5,
                        color: theme.textSecondary,
                        height: 1.45,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
        continue;
      }

      children.add(
        Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Text.rich(
            _parseInline(
              line.trim(),
              baseStyle: TextStyle(
                fontSize: 12.5,
                color: theme.textSecondary,
                height: 1.45,
              ),
            ),
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: children,
    );
  }

  TextSpan _parseInline(String text, {required TextStyle baseStyle}) {
    final spans = <InlineSpan>[];
    var cursor = 0;

    for (final match in _inlineTokenRe.allMatches(text)) {
      if (match.start > cursor) {
        spans.add(TextSpan(text: text.substring(cursor, match.start)));
      }
      final token = match.group(0)!;
      final linkUrl = match.group(2);
      if (linkUrl != null) {
        spans.add(
          WidgetSpan(
            alignment: PlaceholderAlignment.baseline,
            baseline: TextBaseline.alphabetic,
            child: LinkContextArea(
              url: linkUrl,
              child: InkWell(
                onTap: () => platformService.openExternalUrl(linkUrl),
                child: Text(
                  match.group(1)!,
                  style: baseStyle.copyWith(
                    color: theme.accentSoft,
                    decoration: TextDecoration.underline,
                  ),
                ),
              ),
            ),
          ),
        );
      } else if ((token.startsWith('**') && token.endsWith('**')) ||
          (token.startsWith('__') && token.endsWith('__'))) {
        spans.add(
          TextSpan(
            text: token.substring(2, token.length - 2),
            style: baseStyle.copyWith(
              fontWeight: FontWeight.w700,
              color: theme.textPrimary,
            ),
          ),
        );
      } else if (token.startsWith('`') && token.endsWith('`')) {
        spans.add(
          TextSpan(
            text: token.substring(1, token.length - 1),
            style: baseStyle.copyWith(
              fontFamily: 'Consolas',
              color: theme.accentSoft,
            ),
          ),
        );
      }
      cursor = match.end;
    }

    if (cursor < text.length) {
      spans.add(TextSpan(text: text.substring(cursor)));
    }

    return TextSpan(style: baseStyle, children: spans);
  }
}

Widget _buildCompareLink(TsundokuTheme theme, String label, String url) {
  return LinkContextArea(
    url: url,
    child: OutlinedButton.icon(
      style: OutlinedButton.styleFrom(
        foregroundColor: theme.textSecondary,
        side: BorderSide(color: theme.borderSubtle),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
      ),
      onPressed: () => platformService.openExternalUrl(url),
      icon: const Icon(LucideIcons.gitCompare, size: 13),
      label: Text(label, style: const TextStyle(fontSize: 12)),
    ),
  );
}

typedef _ReleaseHistoryEntry = ({
  String tag,
  String date,
  String notes,
  String? url,
  String? compareUrl,
});

class _ReleaseHistoryItemCard extends StatefulWidget {
  final _ReleaseHistoryEntry entry;
  final TsundokuTheme theme;
  final String compareLabel;
  final String missingNotes;

  const _ReleaseHistoryItemCard({
    super.key,
    required this.entry,
    required this.theme,
    required this.compareLabel,
    required this.missingNotes,
  });

  @override
  State<_ReleaseHistoryItemCard> createState() =>
      _ReleaseHistoryItemCardState();
}

class _ReleaseHistoryItemCardState extends State<_ReleaseHistoryItemCard> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final theme = widget.theme;
    final entry = widget.entry;
    final compareUrl = entry.compareUrl;

    return Container(
      decoration: BoxDecoration(
        color: Colors.black.withAlpha(35),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.white.withAlpha(15)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: () => setState(() => _expanded = !_expanded),
            borderRadius: BorderRadius.circular(8),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: theme.accent.withAlpha(24),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: theme.accent.withAlpha(65)),
                    ),
                    child: Text(
                      entry.tag,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: theme.accentSoft,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                  if (entry.date.isNotEmpty) ...[
                    const SizedBox(width: 10),
                    Text(
                      entry.date,
                      style: TextStyle(
                        fontSize: 11.5,
                        color: theme.textMuted,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                  const Spacer(),
                  if (entry.url != null && entry.url!.isNotEmpty)
                    LinkContextArea(
                      url: entry.url,
                      child: IconButton(
                        icon: Icon(
                          LucideIcons.externalLink,
                          size: 13,
                          color: theme.textMuted,
                        ),
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(
                          minWidth: 28,
                          minHeight: 28,
                        ),
                        onPressed: () =>
                            platformService.openExternalUrl(entry.url!),
                      ),
                    ),
                  Icon(
                    _expanded
                        ? LucideIcons.chevronDown
                        : LucideIcons.chevronRight,
                    size: 15,
                    color: theme.textMuted,
                  ),
                ],
              ),
            ),
          ),
          if (_expanded) ...[
            Divider(color: Colors.white.withAlpha(14), height: 1),
            Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (entry.notes.isEmpty)
                    Text(
                      widget.missingNotes,
                      style: TextStyle(fontSize: 11, color: theme.textMuted),
                    )
                  else
                    _ChangelogMarkdownView(markdown: entry.notes, theme: theme),
                  if (compareUrl != null) ...[
                    const SizedBox(height: 10),
                    _buildCompareLink(theme, widget.compareLabel, compareUrl),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
