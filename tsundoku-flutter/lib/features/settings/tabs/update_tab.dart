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
import '../../../shared/utils/app_version.dart';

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
      if (mounted) {
        ref
            .read(appVersionProvider.notifier)
            .setConfirmedVersion(res.currentVersion);
        setState(() => _updateCheck = res);
      }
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
    final cleaned = raw
        .replaceAllMapped(_fullChangelogLineRe, (m) {
          compareUrl ??= m.group(1)?.trim();
          return '';
        })
        .trim();
    return (body: cleaned, compareUrl: compareUrl);
  }

  static String _normalizeVersionTag(String raw) =>
      raw.trim().replaceFirst(RegExp(r'^[vV]'), '');

  String _fallbackChangelog(Translations t, String version) {
    final isRu = t.$meta.locale == AppLocale.ru;
    final normalized = _normalizeVersionTag(version);
    final known = _knownVersionNotes(normalized, isRu: isRu);
    if (known != null) return known;

    if (isRu) {
      return '''
### Ключевые возможности v$normalized
- **Нативный стек (.NET 10 NativeAOT + Flutter Desktop)** — быстрый старт, низкое потребление памяти и плавный интерфейс
- **Единый файл настроек (`settings.jsonc`)** — перенос конфигурации, прокси и пресетов импорта между устройствами
- **Гранулярные API-токены и режимы доступа** — права на чтение/запись/удаление, allow/deny-скоупы и защита локальных подключений
- **Управление хранилищем и кэшем** — перенос базы, обложек и логов с чекпоинтом WAL и мгновенная очистка кэша поиска
- **Автообновление в 1 клик** — потоковое скачивание архива с живым прогресс-баром и сохранением пользовательских данных''';
    }
    return '''
### Key highlights in v$normalized
- **Native stack (.NET 10 NativeAOT + Flutter Desktop)** — fast startup, low memory footprint, and smooth desktop UI
- **Unified configuration (`settings.jsonc`)** — portable settings, proxy rules, and import presets across devices
- **Granular API tokens & access policies** — read/write/delete permissions, endpoint allow/deny scopes, and IP access modes
- **Storage & search cache controls** — safe data migration with WAL checkpointing and one-click search cache cleanup
- **One-click self-update** — streamed archive download with live progress and full user data preservation''';
  }

  static String? _knownVersionNotes(String version, {required bool isRu}) {
    if (isRu) {
      return switch (version) {
        '0.3.3' => '''
### Новое
- **Двухэтапный импорт с выбором списков** — загрузка реальных папок и категорий из AniList, MangaLib, Steam и Anixart с предпросмотром до сохранения
- **Локальные коллекции Steam и резолв ссылок** — поддержка `steamcommunity.com/id/...`, vanity-ников и автоматическая группировка по времени игры
### Улучшения
- **Мгновенное отображение текущей версии** — устранено мигание версии при открытии настроек обновлений
- **Форматированный Changelog** — структурированное отображение изменений по секциям и история релизов
### Исправления
- **Импорт AniList по никнейму** — корректный разбор списков манги, ранобэ (`NOVEL` → Книги), ваншотов и таймаутов API
- **Парсинг оценок Anixart CSV** — поддержка оценок формата `3 из 5` и многострочных альтернативных названий''',
        '0.3.2' => '''
### Улучшения
- **Кросс-провайдерное обогащение импорта** — двухфазный поиск метаданных и обложек в `BatchImportEnrichmentJob`
- **Надёжность фоновых задач и SocialLib** — исправлена обработка SlashLib/HentaiLib и живое обновление прогресса через SSE''',
        '0.3.1' => '''
### Новое
- **Потоковое скачивание обновлений** — отображение точного размера пакета в МБ и этапов установки
### Исправления
- **Перенос хранилища и перезапуск Windows** — безопасный WAL-чекпоинт SQLite перед миграцией и корректный рестарт UI''',
        '0.3.0' => '''
### Новое
- **Интерактивное окно предпросмотра импорта** — фильтрация, поиск и выборочное сохранение тайтлов
### Улучшения
- **Быстрая проверка обновлений GitHub** — оптимизированы таймауты и автоопределение профиля MangaLib''',
        _ => null,
      };
    }
    return switch (version) {
      '0.3.3' => '''
### New
- **Two-stage import with list selection** — fetch real lists and categories from AniList, MangaLib, Steam, and Anixart with preview before saving
- **Local Steam collections & URL resolution** — support for `steamcommunity.com/id/...`, vanity usernames, and playtime grouping
### Improvements
- **Instant app version display** — eliminated version flicker when opening Updates settings
- **Formatted Changelog** — structured release notes with sections and release history
### Fixes
- **AniList profile import** — fixed parsing of manga, light novels (`NOVEL` → Books), one-shots, and API timeouts
- **Anixart CSV score parsing** — support for `3 из 5` ratings and multiline alternative titles''',
      '0.3.2' => '''
### Improvements
- **Cross-provider import enrichment** — two-phase metadata and cover matching in `BatchImportEnrichmentJob`
- **Background jobs & SocialLib reliability** — fixed SlashLib/HentaiLib enrichment and live SSE progress updates''',
      '0.3.1' => '''
### New
- **Streamed update downloads** — live MB progress and stage indicators during self-update
### Fixes
- **Storage migration & Windows restart** — safe SQLite WAL checkpointing before migration and clean UI restart''',
      '0.3.0' => '''
### New
- **Interactive import preview modal** — filtering, search, and selective commit before saving
### Improvements
- **Faster GitHub update checks** — tighter timeouts and smoother MangaLib session detection''',
      _ => null,
    };
  }

  Widget _buildChangelogCard(
    Translations t,
    TsundokuTheme theme,
    UpdateCheckResult? update,
    String knownVersion,
  ) {
    final u = t.settingsModal.update;
    final currentVer = _normalizeVersionTag(update?.currentVersion ?? knownVersion);
    final latestVer = update?.latestVersion?.trim();
    final targetVer = (update != null &&
            update.isUpdateAvailable &&
            latestVer != null &&
            latestVer.isNotEmpty)
        ? _normalizeVersionTag(latestVer)
        : currentVer;

    final split = _splitCompareLink(update?.releaseNotes);
    final hasRemoteNotes = split.body.isNotEmpty;
    final effectiveNotes = hasRemoteNotes
        ? split.body
        : _fallbackChangelog(t, targetVer);
    final releaseTitle = update?.releaseTitle?.trim();
    final publishedFormatted = _formatPublishedDate(update?.publishedAt);
    final versionBadge = (update != null &&
            update.isUpdateAvailable &&
            latestVer != null &&
            latestVer.isNotEmpty)
        ? latestVer
        : 'v$currentVer';
    final sectionHeading = (update != null && update.isUpdateAvailable)
        ? u.changelogNewVersionTitle(version: versionBadge)
        : u.changelogCurrentVersionTitle(version: currentVer);

    final historyItems = _buildHistoryEntries(t, update, targetVer);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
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
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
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
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                  if (publishedFormatted.isNotEmpty)
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 3),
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
              const SizedBox(height: 8),
              Text(
                sectionHeading,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: theme.textSecondary,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              if (!hasRemoteNotes) ...[
                const SizedBox(height: 4),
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
              if (split.compareUrl != null) ...[
                const SizedBox(height: 10),
                Align(
                  alignment: Alignment.centerLeft,
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: theme.textSecondary,
                      side: BorderSide(color: theme.borderSubtle),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 8),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                    onPressed: () =>
                        platformService.openExternalUrl(split.compareUrl!),
                    icon: const Icon(LucideIcons.gitCompare, size: 13),
                    label: Text(
                      u.changelogCompareCommits,
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        if (historyItems.isNotEmpty) ...[
          const SizedBox(height: 16),
          Container(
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
                    entry: historyItems[i],
                    theme: theme,
                  ),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }

  List<({String tag, String? date, String notes, String? url})>
      _buildHistoryEntries(
    Translations t,
    UpdateCheckResult? update,
    String activeVersion,
  ) {
    final isRu = t.$meta.locale == AppLocale.ru;
    final remote = update?.releases ?? const <ReleaseEntry>[];
    if (remote.isNotEmpty) {
      final results = <({String tag, String? date, String notes, String? url})>[];
      for (final rel in remote) {
        final norm = _normalizeVersionTag(rel.tagName);
        if (norm == activeVersion) continue;
        final split = _splitCompareLink(rel.notes);
        final body = split.body.isNotEmpty
            ? split.body
            : (_knownVersionNotes(norm, isRu: isRu) ?? '');
        if (body.isEmpty) continue;
        results.add((
          tag: rel.tagName.startsWith('v') ? rel.tagName : 'v${rel.tagName}',
          date: _formatPublishedDate(rel.publishedAt),
          notes: body,
          url: rel.releaseUrl ?? split.compareUrl,
        ));
        if (results.length >= 4) break;
      }
      if (results.isNotEmpty) return results;
    }

    // Fallback: show recent known versions when remote releases are absent/unpopulated
    if (_knownVersionNotes(activeVersion, isRu: isRu) == null) {
      return const [];
    }
    const versions = ['0.3.3', '0.3.2', '0.3.1', '0.3.0'];
    final fallback = <({String tag, String? date, String notes, String? url})>[];
    for (final v in versions) {
      if (v == activeVersion) continue;
      final notes = _knownVersionNotes(v, isRu: isRu);
      if (notes != null) {
        fallback.add((tag: 'v$v', date: null, notes: notes, url: null));
      }
    }
    return fallback;
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(tProvider);
    final u = t.settingsModal.update;
    final theme = TsundokuTheme.of(context);
    final knownVersion = ref.watch(appVersionProvider);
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
                                            fontFeatures: const [
                                              FontFeature.tabularFigures(),
                                            ],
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
                                          style: TextStyle(fontSize: 13, color: theme.textMuted),
                                        ),
                                      ],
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
              const SizedBox(height: 16),
              _buildChangelogCard(t, theme, update, knownVersion),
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

class _ReleaseHistoryItemCard extends StatefulWidget {
  final ({String tag, String? date, String notes, String? url}) entry;
  final TsundokuTheme theme;

  const _ReleaseHistoryItemCard({
    required this.entry,
    required this.theme,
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
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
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
                  if (entry.date != null && entry.date!.isNotEmpty) ...[
                    const SizedBox(width: 10),
                    Text(
                      entry.date!,
                      style: TextStyle(
                        fontSize: 11.5,
                        color: theme.textMuted,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                  const Spacer(),
                  if (entry.url != null && entry.url!.isNotEmpty)
                    IconButton(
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
              child: _ChangelogMarkdownView(
                markdown: entry.notes,
                theme: theme,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
