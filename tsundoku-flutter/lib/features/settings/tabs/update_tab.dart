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
import '../../../shared/ui/toast.dart';
import '../../../shared/ui/tsundoku_scroll.dart';

class UpdateTab extends ConsumerStatefulWidget {
  const UpdateTab({super.key});

  @override
  ConsumerState<UpdateTab> createState() => _UpdateTabState();
}

class _UpdateTabState extends ConsumerState<UpdateTab> {
  static const Duration _progressPollInterval = Duration(milliseconds: 200);

  UpdateCheckResult? _updateCheck;
  UpdateInstallProgress? _installProgress;
  String? _applyError;
  bool _isChecking = false;
  bool _isApplying = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _handleCheckUpdate());
  }

  void _toast({
    required String title,
    required String description,
    ToastType type = ToastType.info,
  }) {
    if (!mounted) return;
    ref.read(toastStoreProvider.notifier).show(
          ToastOptions(title: title, description: description, type: type),
        );
  }

  Future<void> _handleCheckUpdate() async {
    if (_isChecking) return;
    setState(() => _isChecking = true);
    try {
      final res = await ref.read(apiClientProvider).checkAppUpdate();
      if (mounted) setState(() => _updateCheck = res);
    } catch (e) {
      if (!mounted) return;
      final t = ref.read(tProvider);
      _toast(
        title: t.toast.actionFailed,
        description: e.toString(),
        type: ToastType.error,
      );
    } finally {
      if (mounted) setState(() => _isChecking = false);
    }
  }

  Future<void> _handleApplyUpdate() async {
    if (_isApplying) return;
    setState(() {
      _isApplying = true;
      _applyError = null;
      _installProgress = UpdateInstallProgress(
        stage: 'downloading',
        bytesReceived: 0,
        totalBytes: _updateCheck?.assetSizeBytes,
        percent: 0,
      );
    });
    final api = ref.read(apiClientProvider);
    final t = ref.read(tProvider);

    try {
      await api.applyAppUpdate();
      if (!mounted) return;

      while (mounted) {
        try {
          final progress = await api.getUpdateProgress();
          if (!mounted) return;
          setState(() => _installProgress = progress);

          if (progress.stage == 'failed') {
            final msg = (progress.errorMessage != null &&
                    progress.errorMessage!.trim().isNotEmpty)
                ? progress.errorMessage!.trim()
                : t.toast.actionFailed;
            setState(() {
              _applyError = msg;
              _isApplying = false;
            });
            return;
          }

          if (progress.stage == 'restarting' || progress.stage == 'idle') {
            break;
          }
        } catch (_) {
          // Connection dropped because backend started restarting.
          break;
        }

        await Future<void>.delayed(_progressPollInterval);
      }

      if (!mounted) return;
      _toast(
        title: t.settingsModal.update.appliedToast,
        description: t.toast.descActionDone,
        type: ToastType.info,
      );

      await waitForBackendRestart(
        api,
        true,
        onRestartingChange: (val) {
          if (mounted) {
            ref.read(serverRestartProvider.notifier).setRestarting(val);
          }
        },
      );

      if (!mounted) return;
      _toast(
        title: t.settingsModal.update.restartedToast,
        description: t.toast.descSaved,
        type: ToastType.success,
      );
      await _handleCheckUpdate();
    } catch (e) {
      if (!mounted) return;
      setState(() => _applyError = e.toString());
      _toast(
        title: t.toast.actionFailed,
        description: e.toString(),
        type: ToastType.error,
      );
    } finally {
      if (mounted) setState(() => _isApplying = false);
    }
  }

  String _resolveStageLabel(Translations t, String stage) {
    final u = t.settingsModal.update;
    return switch (stage) {
      'extracting' => u.stageExtracting,
      'restarting' => u.stageRestarting,
      _ => u.stageDownloading,
    };
  }

  String _formatProgressMetrics(Translations t, UpdateInstallProgress progress) {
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

  String _fallbackChangelog(Translations t, String version) {
    final isRu = t.$meta.locale == AppLocale.ru;
    if (isRu) {
      return '''
### Ключевые возможности v$version
- **Нативный стек (.NET 10 NativeAOT + Flutter Desktop)** — быстрый старт, низкое потребление памяти и плавный интерфейс
- **Единый файл настроек (`settings.jsonc`)** — перенос конфигурации, прокси и пресетов импорта между устройствами
- **Гранулярные API-токены и режимы доступа** — права на чтение/запись/удаление, allow/deny-скоупы и защита локальных подключений
- **Управление хранилищем и кэшем** — перенос базы, обложек и логов с чекпоинтом WAL и мгновенная очистка кэша поиска
- **Автообновление в 1 клик** — потоковое скачивание архива с живым прогресс-баром и сохранением пользовательских данных''';
    }
    return '''
### Key highlights in v$version
- **Native stack (.NET 10 NativeAOT + Flutter Desktop)** — fast startup, low memory footprint, and smooth desktop UI
- **Unified configuration (`settings.jsonc`)** — portable settings, proxy rules, and import presets across devices
- **Granular API tokens & access policies** — read/write/delete permissions, endpoint allow/deny scopes, and IP access modes
- **Storage & search cache controls** — safe data migration with WAL checkpointing and one-click search cache cleanup
- **One-click self-update** — streamed archive download with live progress and full user data preservation''';
  }

  Widget _buildChangelogCard(
    Translations t,
    TsundokuTheme theme,
    UpdateCheckResult update,
  ) {
    final u = t.settingsModal.update;
    final rawNotes = update.releaseNotes?.trim() ?? '';
    final hasRemoteNotes = rawNotes.isNotEmpty;
    final effectiveNotes = hasRemoteNotes
        ? rawNotes
        : _fallbackChangelog(t, update.currentVersion);
    final releaseTitle = update.releaseTitle?.trim();
    final publishedFormatted = _formatPublishedDate(update.publishedAt);
    final versionBadge = update.isUpdateAvailable
        ? (update.latestVersion?.trim().isNotEmpty == true
            ? update.latestVersion!.trim()
            : update.currentVersion)
        : 'v${update.currentVersion}';

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: theme.bgSurface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: theme.borderSubtle),
      ),
      child: Column(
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
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: theme.accent.withAlpha(28),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: theme.accent.withAlpha(75)),
                ),
                child: Text(
                  (releaseTitle != null && releaseTitle.isNotEmpty)
                      ? releaseTitle
                      : versionBadge,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: theme.accentSoft,
                  ),
                ),
              ),
              if (publishedFormatted.isNotEmpty)
                Text(
                  u.changelogPublishedAt(date: publishedFormatted),
                  style: TextStyle(
                    fontSize: 11,
                    color: theme.textMuted,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
            ],
          ),
          if (!hasRemoteNotes) ...[
            const SizedBox(height: 8),
            Text(
              u.changelogFallbackHint,
              style: TextStyle(
                fontSize: 11,
                color: theme.textMuted,
              ),
            ),
          ],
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
              markdown: effectiveNotes,
              theme: theme,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(tProvider);
    final u = t.settingsModal.update;
    final theme = TsundokuTheme.of(context);
    final update = _updateCheck;
    final progress = _installProgress;

    return TsundokuSmoothScrollView(
      padding: const EdgeInsets.all(24),
      child: Align(
        alignment: Alignment.topLeft,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 920),
          child: Column(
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
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: theme.bgSurface,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: theme.borderSubtle),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Expanded(
                          child: _isChecking && update == null
                              ? Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      u.currentVersion(version: '0.1.0'),
                                      style: TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w600,
                                        color: theme.textPrimary,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      u.checking,
                                      style: TextStyle(fontSize: 12, color: theme.textMuted),
                                    ),
                                  ],
                                )
                              : update != null
                                  ? Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          u.currentVersion(version: update.currentVersion),
                                          style: TextStyle(
                                            fontSize: 14,
                                            fontWeight: FontWeight.w600,
                                            color: theme.textPrimary,
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        if (update.isUpdateAvailable && update.canSelfUpdate) ...[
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
                                            style: TextStyle(fontSize: 12, color: theme.textMuted),
                                          ),
                                      ],
                                    )
                                  : Text(
                                      u.loadFailed,
                                      style: TextStyle(fontSize: 13, color: theme.textMuted),
                                    ),
                        ),
                        const SizedBox(width: 16),
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: theme.textSecondary,
                            side: BorderSide(color: theme.borderSubtle),
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                          ),
                          onPressed: (_isChecking || _isApplying) ? null : _handleCheckUpdate,
                          icon: _isChecking
                              ? const SizedBox(
                                  width: 13,
                                  height: 13,
                                  child: CircularProgressIndicator(strokeWidth: 2),
                                )
                              : const Icon(LucideIcons.refreshCw, size: 13),
                          label: Text(u.checkButton, style: const TextStyle(fontSize: 12)),
                        ),
                      ],
                    ),
                    if (update != null && update.isUpdateAvailable && update.canSelfUpdate) ...[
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
                              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(8),
                              ),
                            ),
                            onPressed: _isApplying ? null : _handleApplyUpdate,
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
                              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                            ),
                          ),
                          if (update.releaseUrl != null && update.releaseUrl!.isNotEmpty)
                            OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                foregroundColor: theme.textSecondary,
                                side: BorderSide(color: theme.borderSubtle),
                                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(8),
                                ),
                              ),
                              onPressed: _isApplying
                                  ? null
                                  : () => platformService.openExternalUrl(update.releaseUrl!),
                              icon: const Icon(LucideIcons.externalLink, size: 14),
                              label: Text(u.openOnGithub, style: const TextStyle(fontSize: 13)),
                            ),
                        ],
                      ),
                      if (_isApplying && progress != null) ...[
                        const SizedBox(height: 16),
                        Container(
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
                                      _resolveStageLabel(t, progress.stage),
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                        color: theme.textPrimary,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Text(
                                    _formatProgressMetrics(t, progress),
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: theme.textSecondary,
                                      fontFeatures: const [FontFeature.tabularFigures()],
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              ClipRRect(
                                borderRadius: BorderRadius.circular(999),
                                child: TweenAnimationBuilder<double>(
                                  tween: Tween<double>(
                                    end: progress.percent.clamp(0, 100) / 100.0,
                                  ),
                                  duration: const Duration(milliseconds: 180),
                                  curve: Curves.easeOutCubic,
                                  builder: (context, value, _) => LinearProgressIndicator(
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
                      ],
                      if (_applyError != null) ...[
                        const SizedBox(height: 14),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF87171).withAlpha(20),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: const Color(0xFFF87171).withAlpha(90)),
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
                                  side: BorderSide(color: const Color(0xFFF87171).withAlpha(120)),
                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                ),
                                onPressed: _isApplying ? null : _handleApplyUpdate,
                                icon: const Icon(LucideIcons.rotateCcw, size: 13),
                                label: Text(u.retryButton, style: const TextStyle(fontSize: 12)),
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
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: theme.accent,
                          side: BorderSide(color: theme.accent.withAlpha(100)),
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                        ),
                        onPressed: () => platformService.openExternalUrl(update.releaseUrl!),
                        icon: const Icon(LucideIcons.externalLink, size: 14),
                        label: Text(u.openOnGithub),
                      ),
                    ],
                  ],
                ),
              ),
              if (update != null) ...[
                const SizedBox(height: 16),
                _buildChangelogCard(t, theme, update),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _ChangelogMarkdownView extends StatelessWidget {
  final String markdown;
  final TsundokuTheme theme;

  const _ChangelogMarkdownView({
    required this.markdown,
    required this.theme,
  });

  static final RegExp _headingRe = RegExp(r'^(#{1,4})\s+(.+)$');
  static final RegExp _bulletRe = RegExp(r'^(\s*)[-*]\s+(.+)$');
  static final RegExp _numberedRe = RegExp(r'^(\s*)(\d+\.)\s+(.+)$');
  static final RegExp _inlineTokenRe = RegExp(r'(\*\*[^*]+\*\*|__[^_]+__|`[^`]+`)');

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
      if ((token.startsWith('**') && token.endsWith('**')) ||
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
