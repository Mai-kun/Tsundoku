/// 1:1 port of `mediatracker-ui/src/features/stale-triage/StaleBacklogModal.svelte`.
///
/// Review inactive in-progress titles by age. Updates remove the title optimistically from the review list.
library;

import 'package:dio/dio.dart' show CancelToken;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../entities/media/model/media_labels.dart';
import '../../entities/media/model/stale_triage.dart';
import '../../features/drop-reason/drop_reason_prompt.dart';
import '../../shared/api/api.dart';
import '../../shared/api/server_session.dart';
import '../../shared/i18n/index.dart';
import '../../shared/types/index.dart';
import '../../shared/theme/tsundoku_tokens.dart';
import '../../shared/ui/modal.dart';
import '../../shared/ui/tsundoku_scroll.dart';
import '../../shared/ui/toast.dart';
import '../../shared/ui/tsundoku_image.dart';

class StaleBacklogModal extends ConsumerStatefulWidget {
  final bool isOpen;
  final VoidCallback onClose;
  final List<MediaItem>? items;
  final VoidCallback? onMediaChanged;

  const StaleBacklogModal({
    super.key,
    required this.isOpen,
    required this.onClose,
    this.items,
    this.onMediaChanged,
  });

  @override
  ConsumerState<StaleBacklogModal> createState() => _StaleBacklogModalState();
}

class _StaleBacklogModalState extends ConsumerState<StaleBacklogModal>
    with ServerDataState<StaleBacklogModal> {
  int _threshold = 180;
  List<MediaItem> _allInProgress = [];
  bool _loading = false;
  bool _loadFailed = false;
  final _pending = <String, MediaItem>{};
  int _offset = 0;
  CancelToken? _request;
  final SmoothScrollController _listScrollController =
      createTsundokuScrollController();

  @override
  void dispose() {
    _request?.cancel();
    _listScrollController.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    if (widget.isOpen) {
      _initData();
    }
  }

  @override
  void didUpdateWidget(StaleBacklogModal oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isOpen && !widget.isOpen) {
      _request?.cancel();
    } else if (!oldWidget.isOpen && widget.isOpen) {
      _initData();
    }
  }

  void _initData() {
    _offset = 0;
    _pending.clear();
    _loadFailed = false;
    _loading = false;
    _allInProgress = List.of(widget.items ?? const []);
    if (widget.items == null) _loadRemaining();
  }

  Future<void> _loadRemaining() async {
    if (_loading || !isCurrentServerData || !widget.isOpen) return;
    final request = _request = CancelToken();
    final api = ref.read(apiClientProvider);
    setState(() {
      _loading = true;
      _loadFailed = false;
    });
    try {
      while (true) {
        final page = await api.getMediaPage(
          MediaFilters(
            status: MediaStatus.inProgress,
            limit: TsundokuApi.libraryPageSize,
            offset: _offset,
          ),
          includeGroupMembers: true,
          cancelToken: request,
        );
        if (request.isCancelled || !isCurrentServerData) return;
        // A server can cap the page size. Trust the count when supplied,
        // and advance by wire rows even when IDs overlap between pages.
        final next = page.nextOffset(
          _offset,
          limit: page.hasTotalCount ? 1 : TsundokuApi.libraryPageSize,
        );
        if (page.hasTotalCount &&
            page.totalCount > _offset &&
            page.items.isEmpty &&
            next == null) {
          throw StateError('Empty page before the advertised total');
        }
        final previousSize = _pending.length;
        for (final item in page.items) {
          _pending[item.id] = item;
        }
        if (next == null) break;
        if (!page.hasTotalCount && _pending.length == previousSize) {
          throw StateError('No progress in uncounted pages');
        }
        _offset = next;
      }
      setState(() {
        _allInProgress = _pending.values.toList();
        _pending.clear();
        _loading = false;
      });
    } catch (_) {
      if (request.isCancelled || !isCurrentServerData) return;
      setState(() {
        _loading = false;
        _loadFailed = true;
      });
    }
  }

  List<MediaItem> get _staleItems {
    return _allInProgress
        .where((item) => isStaleInProgress(item, thresholdDays: _threshold))
        .toList();
  }

  String _formatProgress(MediaItem item, Translations t) {
    if (item.type == MediaType.tvshow) {
      final cur = item.totalEpisodesWatched ?? 0;
      final tot = item.totalEpisodesCount ?? 0;
      final pct = tot > 0 ? ' (${((cur / tot) * 100).round()}%)' : '';
      return '${t.card.episodes(current: cur, total: tot)}$pct';
    }
    if (item.type == MediaType.book) {
      final cur = item.currentPage ?? 0;
      final tot = item.totalPages ?? 0;
      final pct = tot > 0 ? ' (${((cur / tot) * 100).round()}%)' : '';
      return '${t.card.pages(current: cur, total: tot)}$pct';
    }
    if (item.type == MediaType.manga) {
      final cur = item.currentChapter ?? 0;
      final tot = item.totalChapters ?? 0;
      final pct = tot > 0 ? ' (${((cur / tot) * 100).round()}%)' : '';
      return '${t.card.chapters(current: cur, total: tot)}$pct';
    }
    if (item.type == MediaType.game) {
      return t.card.hours(hours: item.hoursPlayed ?? 0);
    }
    if (item.type == MediaType.movie) {
      return item.durationMinutes != null
          ? t.card.movie(minutes: item.durationMinutes!)
          : '';
    }
    return '';
  }

  String _formatDate(String? rawDate, Locale locale) {
    if (rawDate == null || rawDate.isEmpty) return '—';
    try {
      final d = DateTime.parse(rawDate).toLocal();
      initializeDateFormatting(locale.wire);
      return DateFormat('d MMM yyyy', locale.wire).format(d);
    } catch (_) {
      return '—';
    }
  }

  Future<void> _handleFocus(MediaItem item) =>
      _apply(item, ref.read(tProvider).staleTriage.toastFocus);

  Future<void> _handlePause(MediaItem item) => _apply(
    item,
    ref.read(tProvider).staleTriage.toastOnHold,
    status: MediaStatus.onHold,
  );

  Future<void> _handleDrop(MediaItem item) => _apply(
    item,
    ref.read(tProvider).staleTriage.toastDropped,
    status: MediaStatus.dropped,
  );

  Future<void> _handleToPlanned(MediaItem item) => _apply(
    item,
    ref.read(tProvider).staleTriage.toastPlanned,
    status: MediaStatus.planned,
  );

  Future<void> _apply(
    MediaItem item,
    String title, {
    MediaStatus? status,
  }) async {
    if (!isCurrentServerData) return;
    setState(() {
      _allInProgress = _allInProgress.where((x) => x.id != item.id).toList();
    });

    final t = ref.read(tProvider);
    final locale = ref.read(i18nProvider);
    final api = ref.read(apiClientProvider);
    try {
      if (status == null) {
        await api.updateMedia(
          item.id,
          UpdateMediaPayload(
            lastActivityAt: DateTime.now().toUtc().toIso8601String(),
          ),
          cycleToken: item.cycleToken,
        );
      } else {
        await api.updateStatus(item.id, status, cycleToken: item.cycleToken);
      }
    } catch (e) {
      if (!isCurrentServerData) return;
      if (!_allInProgress.any((row) => row.id == item.id)) {
        setState(() => _allInProgress.add(item));
      }
      showToast(
        ref,
        ToastOptions(
          title: t.toast.actionFailed,
          description: errorMessage(e, locale),
          type: ToastType.error,
        ),
      );
      return;
    }
    if (!isCurrentServerData) return;
    showToast(
      ref,
      ToastOptions(title: title, description: t.toast.descUpdated),
    );
    widget.onMediaChanged?.call();
    if (status == MediaStatus.dropped && isCurrentServerData) {
      ref
          .read(dropPromptStateProvider.notifier)
          .open(
            DropPromptTarget(
              id: item.id,
              cycleToken: item.cycleToken,
              title: item.title,
              type: item.type.name,
              isAnime: item.isAnime,
              dropReason: item.dropReason,
              dropNotes: item.dropNotes,
              onSaved: (_, _) {
                if (isCurrentServerData) widget.onMediaChanged?.call();
              },
            ),
          );
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.isOpen) return const SizedBox.shrink();

    final t = ref.watch(tProvider);
    final locale = ref.watch(i18nProvider);
    final stale = _staleItems;

    final thresholdOptions = [
      (90, t.staleTriage.threshold90),
      (180, t.staleTriage.threshold180),
      (365, t.staleTriage.threshold365),
    ];

    final type = Theme.of(context).textTheme;
    final th = TsundokuTheme.of(context);
    return TsundokuModal(
      isOpen: widget.isOpen,
      onClose: widget.onClose,
      size: ModalSize.lg,
      child: LayoutBuilder(
        builder: (context, box) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ConstrainedBox(
              constraints: BoxConstraints(maxHeight: box.maxHeight * .45),
              child: SingleChildScrollView(
                primary: false,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            t.staleTriage.staleTriageTitle,
                            style: type.titleLarge,
                          ),
                        ),
                        IconButton(
                          onPressed: widget.onClose,
                          tooltip: t.common.close,
                          icon: const Icon(LucideIcons.x),
                        ),
                      ],
                    ),
                    Text(
                      t.staleTriage.staleTriageSubtitle,
                      style: type.bodyMedium?.copyWith(color: th.textMuted),
                    ),
                    SizedBox(height: th.gap),
                    Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: Workspace.related,
                      runSpacing: Workspace.related,
                      children: [
                        for (final (days, label) in thresholdOptions)
                          ChoiceChip(
                            label: Text(label),
                            selected: _threshold == days,
                            showCheckmark: true,
                            onSelected: (_) =>
                                setState(() => _threshold = days),
                          ),
                        if (!_loading && !_loadFailed)
                          Text(
                            t.staleTriage.foundCount(count: stale.length),
                            style: type.labelLarge,
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            SizedBox(height: th.gap),
            Expanded(child: _buildBody(t, locale, stale)),
          ],
        ),
      ),
    );
  }

  Widget _buildBody(Translations t, Locale locale, List<MediaItem> stale) {
    final th = TsundokuTheme.of(context);
    final type = Theme.of(context).textTheme;
    final muted = type.bodySmall?.copyWith(color: th.textMuted);
    final Widget child;
    if (_loading) {
      child = Center(
        key: const ValueKey('loading'),
        child: Text(t.common.loading, style: muted),
      );
    } else if (_loadFailed) {
      child = Center(
        key: const ValueKey('error'),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Semantics(liveRegion: true, child: Text(t.toast.actionFailed)),
              const SizedBox(height: 12),
              TextButton(
                key: const ValueKey('retry-backlog'),
                onPressed: _loadRemaining,
                child: Text(t.common.retry),
              ),
            ],
          ),
        ),
      );
    } else if (stale.isEmpty) {
      child = Center(
        key: const ValueKey('empty'),
        child: SingleChildScrollView(
          child: Column(
            children: [
              Icon(
                LucideIcons.checkCircle2,
                color: th.success,
                size: Workspace.iconLarge,
              ),
              const SizedBox(height: Workspace.related),
              Text(
                t.staleTriage.triageCompleteTitle,
                style: type.titleMedium,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: Workspace.tight),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Text(
                  t.staleTriage.triageCompleteText(threshold: _threshold),
                  textAlign: TextAlign.center,
                  style: muted,
                ),
              ),
            ],
          ),
        ),
      );
    } else {
      child = ListView.separated(
        key: const ValueKey('list'),
        controller: _listScrollController,
        itemCount: stale.length,
        separatorBuilder: (_, _) =>
            Divider(color: th.borderSubtle, height: Workspace.group),
        itemBuilder: (context, index) {
          final item = stale[index];
          final rawDate =
              item.lastActivityAt ?? item.startedAt ?? item.createdAt;
          final days = getDaysInactive(
            lastActivityAt: item.lastActivityAt,
            startedAt: item.startedAt,
            createdAt: item.createdAt,
          );
          final progress = _formatProgress(item, t);
          final fallback = Center(
            child: Icon(LucideIcons.image, color: th.textMuted),
          );
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: Workspace.field,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(Workspace.radius),
                    child: Container(
                      width: 56,
                      height: 84,
                      color: th.bgSurface,
                      child: item.coverUrl?.isNotEmpty == true
                          ? TsundokuImage(
                              imageUrl: item.coverUrl!,
                              blurred: item.isCoverBlurred,
                              fit: BoxFit.cover,
                              errorWidget: fallback,
                            )
                          : fallback,
                    ),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: Workspace.tight,
                      children: [
                        Text(item.title, style: type.titleSmall),
                        Wrap(
                          spacing: Workspace.related,
                          children: [
                            Text(cardTypeLabel(item, t), style: muted),
                            if (progress.isNotEmpty)
                              Text(progress, style: muted),
                          ],
                        ),
                        Text(
                          t.staleTriage.daysInactive(
                            days: days,
                            date: _formatDate(rawDate, locale),
                          ),
                          style: type.bodyMedium?.copyWith(
                            color: th.warningText,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              SizedBox(height: th.gap),
              Wrap(
                spacing: Workspace.related,
                runSpacing: Workspace.related,
                children: [
                  for (final (label, icon, apply) in [
                    (
                      t.staleTriage.actionFocus,
                      LucideIcons.flame,
                      _handleFocus,
                    ),
                    (
                      t.staleTriage.actionOnHold,
                      LucideIcons.pause,
                      _handlePause,
                    ),
                    (t.staleTriage.actionDrop, LucideIcons.ban, _handleDrop),
                    (
                      t.staleTriage.actionToPlanned,
                      LucideIcons.bookmark,
                      _handleToPlanned,
                    ),
                  ])
                    OutlinedButton.icon(
                      onPressed: () => apply(item),
                      icon: Icon(icon),
                      label: Text(label),
                    ),
                ],
              ),
            ],
          );
        },
      );
    }
    return AnimatedSwitcher(
      duration: th.motion(Workspace.settle),
      switchInCurve: Workspace.curve,
      switchOutCurve: Curves.easeInCubic,
      child: child,
    );
  }
}
