/// The detail sidebar contains the cover, status, ratings, history, and actions.
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../entities/media/model/cover_url.dart';
import '../../entities/media/model/detailed_score.dart';
import '../../entities/media/model/drop_reasons.dart';
import '../../entities/media/model/media_labels.dart';
import '../../features/calendar/calendar_schedule_cache.dart';
import '../../features/drop-reason/drop_reason_prompt.dart';
import '../../features/lists/create_list_modal.dart';
import '../../features/lists/list_picker.dart';
import '../../shared/api/api.dart';
import '../../shared/api/jobs_client.dart';
import '../../shared/i18n/index.dart';
import '../../shared/theme/tsundoku_tokens.dart';
import '../../shared/types/index.dart';
import '../../shared/ui/badge.dart';
import '../../shared/ui/button.dart';
import '../../shared/ui/hold_to_delete.dart';
import '../../shared/ui/lightbox.dart';
import '../../shared/ui/media_cover_placeholder.dart';
import '../../shared/ui/modal.dart';
import '../../shared/ui/tsundoku_scroll.dart';
import '../../shared/ui/panel.dart';
import '../../shared/ui/text_field.dart';
import '../../shared/ui/tsundoku_image.dart';
import '../../shared/ui/detail_artwork.dart';
import '../../shared/ui/popover_menu.dart';
import '../../shared/ui/toast.dart';
import '../../shared/utils/ui_settings.dart';
import 'cover_manager_modal.dart';
import 'detail_characteristics_panel.dart';
import 'detail_page_layout.dart';
import 'detail_types.dart';
import 'media_activity_modal.dart';
import 'sections/quick_facts_section.dart';

/// Secondary commands remain reachable from the compact menu.
enum _MoreAction { covers, lists, relink, activity, cycles, check }

class DetailSidebar extends ConsumerStatefulWidget {
  final MediaDetail media;
  final List<MediaStatus> statusOptions;
  final bool statusBusy;
  final Future<void> Function(MediaStatus status) onChangeStatus;
  final Object? statusError;
  final int? scoreValue;
  final bool ratingOpen;
  final bool ratingBusy;
  final bool waitingForDetail;
  final Object? ratingError;
  final VoidCallback onRatingOpen;
  final VoidCallback onRatingClose;
  final VoidCallback onRatingHide;
  final Future<void> Function(int score) onSetScore;
  final VoidCallback onClearScore;
  final Future<void> Function(String? detailedJson, [int? newScore])?
  onSaveDetailedScore;
  final String Function(String? value) formatDate;
  final String watchedOnInput;
  final void Function(String value) onWatchedOnInput;
  final VoidCallback onWatchedOnDirty;
  final Future<void> Function() onSaveWatchedOn;
  final Future<void> Function(String platform) onSelectPlatform;
  final bool refreshBusy;
  final String? syncStep;
  final Object? refreshError;
  final Future<void> Function() onRefreshMetadata;
  final bool fillMissingBusy;
  final VoidCallback onFillMissing;
  final VoidCallback onRelink;
  final VoidCallback? onCycles;
  final VoidCallback onStartEdit;
  final VoidCallback? onGroupTitles;
  final bool deleteBusy;
  final Object? deleteError;
  final Future<void> Function() onDelete;

  final List<SpecRow>? specRows;

  /// Metadata enrichment is waiting for the poster.
  final bool syncing;
  final DetailArtwork? detailArtwork;
  final Widget? stackedProgress;

  /// The item returned by the latest refresh or mutation.
  final void Function(MediaDetail media)? onAutoRefreshed;
  final void Function(MediaDetail media)? onMediaUpdated;

  const DetailSidebar({
    super.key,
    this.detailArtwork,
    this.stackedProgress,
    required this.media,
    required this.statusOptions,
    required this.statusBusy,
    required this.onChangeStatus,
    required this.statusError,
    required this.scoreValue,
    required this.ratingOpen,
    this.ratingBusy = false,
    this.waitingForDetail = false,
    this.ratingError,
    required this.onRatingOpen,
    required this.onRatingClose,
    required this.onRatingHide,
    required this.onSetScore,
    required this.onClearScore,
    this.onSaveDetailedScore,
    required this.formatDate,
    required this.watchedOnInput,
    required this.onWatchedOnInput,
    required this.onWatchedOnDirty,
    required this.onSaveWatchedOn,
    this.syncStep,
    required this.onSelectPlatform,
    required this.refreshBusy,
    required this.refreshError,
    required this.onRefreshMetadata,
    required this.fillMissingBusy,
    required this.onFillMissing,
    required this.onRelink,
    this.onCycles,
    required this.onStartEdit,
    this.onGroupTitles,
    required this.deleteBusy,
    required this.deleteError,
    required this.onDelete,
    this.specRows,
    this.syncing = false,
    this.onAutoRefreshed,
    this.onMediaUpdated,
  });

  @override
  ConsumerState<DetailSidebar> createState() => _DetailSidebarState();
}

class _DetailSidebarState extends ConsumerState<DetailSidebar>
    with SingleTickerProviderStateMixin {
  bool _isCoverManagerOpen = false;
  bool _isActivityOpen = false;
  bool _isListPickerOpen = false;
  bool _isCreateListOpen = false;
  final GlobalKey<ListPickerState> _listPickerKey =
      GlobalKey<ListPickerState>();
  bool _detailedExpanded = false;
  DetailedScoreMap _detailedDraft = <String, int>{};
  String? _lastMediaJson;
  bool _imgError = false;
  int _coverReloadVersion = 0;
  bool _autoRefreshBusy = false;
  bool _autoRefreshSettingsBusy = false;

  /// Use an overlay so the rating popover can receive taps above the rest of the sidebar.
  final OverlayPortalController _ratingPortal = OverlayPortalController();
  late final AnimationController _ratingMotion;
  bool _ratingPinned = false;

  bool get _canRate => !widget.waitingForDetail && !widget.ratingBusy;

  void _pinRating() {
    if (!_canRate) return;
    if (_ratingPinned && widget.ratingOpen) {
      widget.onRatingHide();
      return;
    }
    _ratingPinned = true;
    widget.onRatingOpen();
  }

  void _enterRating() {
    if (_canRate) widget.onRatingOpen();
  }

  void _leaveRating() {
    if (!_ratingPinned && widget.ratingOpen) widget.onRatingClose();
  }

  late HoldToDeleteController _deleteHold;

  @override
  void initState() {
    super.initState();
    _ratingMotion = AnimationController(vsync: this)
      ..addStatusListener((status) {
        if (mounted &&
            status == AnimationStatus.dismissed &&
            !widget.ratingOpen &&
            _ratingPortal.isShowing) {
          _ratingPortal.hide();
        }
      });
    _deleteHold = createHoldToDelete(
      HoldToDeleteOptions(
        onComplete: () => unawaited(widget.onDelete()),
        isEnabled: () => !widget.deleteBusy,
      ),
    );
    _lastMediaJson = widget.media.detailedScoreJson;
    _detailedDraft = parseDetailedScore(widget.media.detailedScoreJson);
    if (widget.ratingOpen) {
      WidgetsBinding.instance.addPostFrameCallback(_syncRatingPortal);
    }
  }

  void _syncRatingPortal(Duration _) {
    if (!mounted) return;
    _ratingMotion.duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : TsundokuTheme.of(context).motion(Workspace.quick);
    if (widget.ratingOpen) {
      PopoverCoordinator.instance.registerOpen(context, _dismissRating);
      if (!_ratingPortal.isShowing) _ratingPortal.show();
      _ratingMotion.forward();
    } else if (_ratingPortal.isShowing) {
      PopoverCoordinator.instance.unregister(_dismissRating);
      _ratingMotion.reverse();
    }
  }

  void _dismissRating() {
    _ratingPinned = false;
    _ratingPortal.hide();
    _ratingMotion.reset();
    widget.onRatingHide();
  }

  void _resetAndReloadCover() {
    final cover = widget.media.coverUrl;
    if (cover != null && cover.isNotEmpty) {
      final resolved = resolveTsundokuImageUrl(
        cover,
        ref.read(apiBaseUrlProvider),
      );
      evictTsundokuImageCache(resolved);
    }
    if (!mounted) return;
    setState(() {
      _imgError = false;
      _coverReloadVersion += 1;
    });
  }

  @override
  void didUpdateWidget(covariant DetailSidebar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.media.coverUrl != widget.media.coverUrl) {
      _imgError = false;
    } else if (oldWidget.syncing && !widget.syncing) {
      _resetAndReloadCover();
    }
    if (widget.media.detailedScoreJson != _lastMediaJson) {
      _lastMediaJson = widget.media.detailedScoreJson;
      _detailedDraft = parseDetailedScore(widget.media.detailedScoreJson);
    }
    // Update the overlay after the frame because it cannot be shown or hidden during build.
    if (widget.ratingOpen != oldWidget.ratingOpen) {
      if (!widget.ratingOpen) {
        _ratingPinned = false;
        _detailedExpanded = false;
        _detailedDraft = parseDetailedScore(widget.media.detailedScoreJson);
      }
      WidgetsBinding.instance.addPostFrameCallback(_syncRatingPortal);
    }
  }

  @override
  void dispose() {
    PopoverCoordinator.instance.unregister(_dismissRating);
    _ratingMotion.dispose();
    _deleteHold.dispose();
    super.dispose();
  }

  List<CriterionAxis> get _axes => getCriteriaAxes(widget.media.type.wire);

  DetailedScoreMap get _savedDetailedMap =>
      parseDetailedScore(widget.media.detailedScoreJson);
  DetailedAverage? get _savedSummary =>
      computeDetailedAverage(_savedDetailedMap);
  DetailedAverage? get _draftSummary => computeDetailedAverage(_detailedDraft);

  /// Reads translations for child widgets that do not have a WidgetRef.
  Translations readT() => ref.read(tProvider);

  void sidebarSetState(VoidCallback fn) => setState(fn);

  bool get _finishedRelease =>
      (widget.media.releaseStatus ?? '').toUpperCase() == 'FINISHED';

  bool get _supportsAutoRefresh =>
      widget.media.type == MediaType.manga ||
      widget.media.type == MediaType.tvshow ||
      (widget.media.type == MediaType.movie && _isAnimeMedia);

  bool get _isOngoing =>
      _supportsAutoRefresh &&
      !_finishedRelease &&
      widget.media.status != MediaStatus.dropped;

  bool get _hasAutoRefreshSettings =>
      _isOngoing ||
      (_supportsAutoRefresh && widget.media.autoRefreshOverrideDays != null);

  VoiceOptionScope? get _comboScope {
    final type = widget.media.type;
    if (type == MediaType.book) return VoiceOptionScope.read;
    if (type == MediaType.movie || type == MediaType.tvshow) {
      return VoiceOptionScope.watch;
    }
    return null;
  }

  bool get _isAnimeMedia => widget.media.isAnime == true;

  List<String> get _comboPresets {
    final scope = _comboScope;
    if (scope == VoiceOptionScope.read) {
      return ref.read(tProvider).detail.readingFormatPresets;
    }
    final t = ref.read(tProvider);
    return _isAnimeMedia
        ? t.detail.voiceStudioPresetsAnime
        : t.detail.voiceStudioPresetsOther;
  }

  VoiceOptionMemory? get _comboMemory {
    final scope = _comboScope;
    if (scope == null) return null;
    return ref.read(uiSettingsProvider.notifier).getVoiceOptions(scope);
  }

  List<String> get _comboOptions {
    final memory = _comboMemory;
    if (memory == null) return const <String>[];
    bool isFavorite(String value) =>
        memory.favorites.any((v) => v.toLowerCase() == value.toLowerCase());
    final seen = <String>{};
    final merged = <String>[];
    for (final value in [..._comboPresets, ...memory.custom]) {
      final key = value.toLowerCase();
      if (seen.contains(key)) continue;
      seen.add(key);
      merged.add(value);
    }
    merged.sort((a, b) => (isFavorite(b) ? 1 : 0) - (isFavorite(a) ? 1 : 0));
    return merged;
  }

  bool _comboIsFavorite(String value) => (_comboMemory?.favorites ?? const [])
      .any((v) => v.toLowerCase() == value.toLowerCase());

  void _toggleComboFavorite(String value) {
    final scope = _comboScope;
    if (scope == null) return;
    unawaited(
      ref.read(uiSettingsProvider.notifier).toggleVoiceFavorite(scope, value),
    );
  }

  /// Store the selection and add it to the favorites list.
  void _commitComboValue(String value) {
    widget.onWatchedOnInput(value);
    final scope = _comboScope;
    if (scope != null) {
      unawaited(
        ref.read(uiSettingsProvider.notifier).rememberVoiceOption(scope, value),
      );
    }
    unawaited(widget.onSaveWatchedOn());
  }

  Future<void> _handleAutoRefresh() async {
    if (_autoRefreshBusy) return;
    setState(() => _autoRefreshBusy = true);
    final t = ref.read(tProvider);
    final locale = ref.read(i18nProvider);
    try {
      final updated = await ref
          .read(apiClientProvider)
          .triggerAutoRefresh(widget.media.id);
      widget.onAutoRefreshed?.call(updated);
      showToast(
        ref,
        ToastOptions(
          title: t.detail.autoRefreshDone,
          description: t.toast.descUpdated,
        ),
      );
    } catch (error) {
      showToast(
        ref,
        ToastOptions(
          title: t.toast.actionFailed,
          description: errorMessage(error, locale),
          type: ToastType.error,
        ),
      );
    } finally {
      if (mounted) setState(() => _autoRefreshBusy = false);
    }
  }

  Future<void> _saveAutoRefreshInterval(int? days) async {
    if (_autoRefreshSettingsBusy ||
        widget.media.autoRefreshOverrideDays == days) {
      return;
    }

    final id = widget.media.id;
    setState(() => _autoRefreshSettingsBusy = true);
    try {
      final updated = await ref.read(saveAutoRefreshIntervalProvider)(id, days);
      if (mounted && widget.media.id == id) {
        widget.onMediaUpdated?.call(updated);
      }
    } catch (error) {
      if (mounted && widget.media.id == id) {
        showToast(
          ref,
          ToastOptions(
            title: ref.read(tProvider).toast.actionFailed,
            description: errorMessage(error, ref.read(i18nProvider)),
            type: ToastType.error,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _autoRefreshSettingsBusy = false);
    }
  }

  String _autoRefreshLabel(Translations t, int? days) => switch (days) {
    null => t.detail.autoRefreshDefault,
    0 => t.detail.autoRefreshDisabled,
    _ => t.detail.autoRefreshFixedInterval(days: days),
  };

  Widget _autoRefreshMenu(
    Translations t,
    Widget Function(bool isOpen) trigger,
  ) {
    // Keep the focus node mounted while the write guard rejects repeats.
    return TsundokuPopoverMenu<int?>(
      id: 'detail-auto-refresh-history-${widget.media.id}',
      options: [
        for (final days in const [null, 1, 3, 7, 10, 0])
          PopoverOption(value: days, label: _autoRefreshLabel(t, days)),
      ],
      selected: widget.media.autoRefreshOverrideDays,
      onSelect: (days) => unawaited(_saveAutoRefreshInterval(days)),
      label: t.detail.autoRefreshSettings,
      placement: PopoverPlacement.bottomEnd,
      optionClass: 'text-xs',
      trigger: (_, state) => Semantics(
        button: true,
        label: t.detail.autoRefreshSettings,
        child: trigger(state.isOpen),
      ),
    );
  }

  void _runMoreAction(_MoreAction value) {
    switch (value) {
      case _MoreAction.check:
        if (_isOngoing) unawaited(_handleAutoRefresh());
      case _MoreAction.covers:
        setState(() => _isCoverManagerOpen = true);
      case _MoreAction.lists:
        setState(() => _isListPickerOpen = true);
      case _MoreAction.relink:
        widget.onRelink();
      case _MoreAction.activity:
        setState(() => _isActivityOpen = true);
      case _MoreAction.cycles:
        widget.onCycles?.call();
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(tProvider);
    final th = TsundokuTheme.of(context);

    final stacked = DetailPageLayout.isStacked(context);

    return Stack(
      clipBehavior: Clip.none,
      children: [
        SizedBox(
          width: stacked ? double.infinity : 320,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildPoster(t, th, stacked: stacked),
              const SizedBox(height: Workspace.inset),
              _buildStatusRow(t, th),
              if (widget.statusError != null)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    errorMessage(widget.statusError!, ref.read(i18nProvider)),
                    style: TextStyle(fontSize: 12, color: th.dangerText),
                  ),
                ),
              if (widget.ratingError != null)
                Semantics(
                  liveRegion: true,
                  child: Text(
                    errorMessage(widget.ratingError!, ref.read(i18nProvider)),
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(color: th.dangerText),
                  ),
                ),
              if (widget.media.status == MediaStatus.dropped) ...[
                const SizedBox(height: 16),
                _DropReasonButton(media: widget.media),
              ],
              if (widget.stackedProgress case final progress?) ...[
                const SizedBox(height: Workspace.field),
                progress,
              ],
              if (_savedSummary != null) ...[
                const SizedBox(height: Workspace.field),
                _buildSavedDetailedCard(t, th),
              ],
              const SizedBox(height: Workspace.group),
              _buildHistoryPanel(t, th),
              const SizedBox(height: Workspace.group),
              _buildActionsPanel(t, th),
              if (widget.specRows case final rows?) ...[
                const SizedBox(height: Workspace.group),
                DetailCharacteristicsPanel(
                  rows: rows,
                  genres: widget.media.genres ?? const [],
                ),
              ],
            ],
          ),
        ),
        // Place dialogs over the viewport instead of limiting them to the sidebar.
        TsundokuOverlayModal(
          isOpen: _isActivityOpen,
          modal: MediaActivityModal(
            isOpen: true,
            mediaId: widget.media.id,
            title: widget.media.title,
            onClose: () => setState(() => _isActivityOpen = false),
          ),
        ),
        TsundokuOverlayModal(
          isOpen: _isListPickerOpen,
          modal: ListPicker(
            key: _listPickerKey,
            mediaId: widget.media.id,
            isOpen: _isListPickerOpen,
            onClose: () => setState(() => _isListPickerOpen = false),
            onCreateList: () => setState(() => _isCreateListOpen = true),
          ),
        ),
        TsundokuOverlayModal(
          isOpen: _isCreateListOpen,
          modal: CreateListModal(
            isOpen: true,
            onClose: () => setState(() => _isCreateListOpen = false),
            onSaved: () {
              setState(() => _isCreateListOpen = false);
              _listPickerKey.currentState?.refreshLists();
            },
          ),
        ),
        TsundokuOverlayModal(
          isOpen: _isCoverManagerOpen,
          modal: CoverManagerModal(
            isOpen: true,
            media: widget.media,
            onClose: () => setState(() => _isCoverManagerOpen = false),
            onUpdate: (updated) {
              widget.onAutoRefreshed?.call(updated);
              widget.onMediaUpdated?.call(updated);
            },
          ),
        ),
      ],
    );
  }

  Widget _buildPoster(
    Translations t,
    TsundokuTheme th, {
    required bool stacked,
  }) {
    ref.listen<JobsState>(jobsClientProvider, (previous, next) {
      if (previous == null || previous.settledVersion == next.settledVersion) {
        return;
      }
      // The first event after reconnect can already be terminal. Eviction
      // alone won't re-resolve an unchanged URL in a mounted Image.
      final job = ref.read(jobsClientProvider.notifier).jobFor(widget.media.id);
      final completed =
          job != null &&
          job.status == JobStatus.completed &&
          !previous.jobs.any(
            (old) => old.jobId == job.jobId && old.status == job.status,
          );
      if (_imgError || widget.syncing || completed) {
        _resetAndReloadCover();
      }
    });

    final media = widget.media;
    final showCover = media.coverUrl != null && !_imgError;

    Widget coverArea;
    if (widget.syncing && media.coverUrl == null) {
      coverArea = Container(
        color: th.roles.track,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(LucideIcons.image, size: 32, color: th.textMuted),
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Text(
                t.activity.loadingCover,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, color: th.textMuted),
              ),
            ),
          ],
        ),
      );
    } else if (showCover) {
      coverArea = GestureDetector(
        onTap: media.isCoverBlurred
            ? null
            : () {
                final cover = media.coverUrl;
                if (cover != null) {
                  ref
                      .read(lightboxProvider.notifier)
                      .openLightbox(
                        proxiedExternalCoverUrl(fullSizeCoverUrl(cover)),
                        media.title,
                      );
                }
              },
        child: TsundokuImage(
          src: media.coverUrl,
          blurred: media.isCoverBlurred,
          fit: BoxFit.cover,
          alignment: Alignment.topCenter, // object-top
          syncing: widget.syncing,
          reloadTrigger: _coverReloadVersion,
          detailArtwork: widget.detailArtwork,
          semanticLabel: media.title, // alt
          errorWidget: const MediaCoverPlaceholder(),
          onRetryExhausted: () {
            if (mounted && !_imgError) setState(() => _imgError = true);
          },
        ),
      );
    } else {
      coverArea = const MediaCoverPlaceholder();
    }

    final touch = switch (Theme.of(context).platform) {
      TargetPlatform.android ||
      TargetPlatform.iOS ||
      TargetPlatform.fuchsia => true,
      _ => false,
    };
    final covers = TextButton.icon(
      onPressed: () => setState(() => _isCoverManagerOpen = true),
      icon: const Icon(LucideIcons.image, size: Workspace.iconSmall),
      label: Text(
        (media.covers?.length ?? 0) > 1
            ? '${t.coversModal.openCovers} (${media.covers!.length})'
            : t.coversModal.openCovers,
        textAlign: TextAlign.center,
      ),
    );
    final poster = AspectRatio(
      key: const ValueKey('detail-poster'),
      aspectRatio: 2 / 3,
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(Workspace.panelRadius),
          border: Border.all(color: th.borderSubtle),
          color: th.bgSurface,
        ),
        clipBehavior: Clip.antiAlias,
        child: stacked && touch
            ? coverArea
            : _PosterAction(
                artwork: coverArea,
                alwaysVisible: touch,
                action: stacked
                    ? IconButton(
                        tooltip: t.coversModal.openCovers,
                        onPressed: covers.onPressed,
                        icon: const Icon(
                          LucideIcons.image,
                          size: Workspace.iconSmall,
                        ),
                      )
                    : covers,
              ),
      ),
    );
    if (!stacked) return poster;

    final title = Semantics(
      header: true,
      child: Text(media.title, style: Theme.of(context).textTheme.titleLarge),
    );
    final facts = QuickFactsSection(media: media);
    return LayoutBuilder(
      builder: (context, constraints) {
        // Preserve the cover aspect ratio and allow the title and cover
        // manager action to wrap at accessibility text sizes.
        final coverWidth = constraints.maxWidth >= 600 ? 144.0 : 96.0;
        final thumbnail = SizedBox(width: coverWidth, child: poster);
        final titleWidth = constraints.maxWidth - coverWidth - Workspace.inset;
        if (titleWidth < MediaQuery.textScalerOf(context).scale(16) * 10) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: Workspace.related,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                spacing: Workspace.inset,
                children: [
                  thumbnail,
                  if (touch) Flexible(child: covers),
                ],
              ),
              title,
              facts,
            ],
          );
        }
        return Row(
          spacing: Workspace.inset,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            thumbnail,
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: Workspace.related,
                children: [title, facts, if (touch) covers],
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildStatusRow(Translations t, TsundokuTheme th) {
    return Row(
      children: [
        Expanded(
          child: TsundokuPopoverMenu<MediaStatus>(
            id: 'detail-status-${widget.media.id}',
            enabled: !widget.statusBusy,
            options: [
              for (final value in widget.statusOptions)
                PopoverOption(value: value, label: statusLabel(value, t)),
            ],
            selected: widget.media.status,
            onSelect: (value) => unawaited(widget.onChangeStatus(value)),
            label: t.status.label,
            matchTriggerWidth: true,
            placement: PopoverPlacement.bottomEnd,
            trigger: (context, ctx) => _HoverBuilder(
              builder: (context, hovered) => AnimatedContainer(
                duration: th.motion(Workspace.quick),
                curve: Workspace.curve,
                constraints: BoxConstraints(minHeight: th.target(context)),
                padding: const EdgeInsets.symmetric(
                  horizontal: Workspace.field,
                ),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(Workspace.radius),
                  color: ctx.isOpen
                      ? th.roles.selected
                      : hovered
                      ? th.bgHover
                      : th.bgCard,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        statusLabel(widget.media.status, t),
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                          color: th.textPrimary,
                        ),
                      ),
                    ),
                    AnimatedRotation(
                      turns: ctx.isOpen ? 0.5 : 0,
                      duration: th.motion(Workspace.quick),
                      child: Icon(
                        LucideIcons.chevronDown,
                        size: Workspace.iconSmall,
                        color: th.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: Workspace.related),
        _buildRatingButton(t, th),
      ],
    );
  }

  Widget _buildRatingButton(Translations t, TsundokuTheme th) {
    final score = widget.scoreValue;
    final hasScore = score != null && score > 0;

    final side = th.target(context);
    const columns = 5;
    final menuWidth = math.max(
      288.0,
      columns * side +
          (columns - 1) * Workspace.related +
          2 * (Workspace.field + Workspace.hairline),
    );
    return OverlayPortal.overlayChildLayoutBuilder(
      controller: _ratingPortal,
      overlayChildBuilder: (context, info) {
        final size = info.overlaySize;
        final anchor = MatrixUtils.transformRect(
          info.childPaintTransform,
          Offset.zero & info.childSize,
        );
        final safe = MediaQuery.paddingOf(context);
        final keyboard = MediaQuery.viewInsetsOf(context);
        final top = safe.top + Workspace.related;
        final bottom = safe.bottom + keyboard.bottom + Workspace.related;
        final above = anchor.top - top > size.height - anchor.bottom - bottom;
        final rightMargin = safe.right + Workspace.related;
        final right = (size.width - anchor.right).clamp(
          rightMargin,
          math.max(
            rightMargin,
            size.width - safe.left - Workspace.related - menuWidth,
          ),
        );
        final inactive = !widget.ratingOpen || !_canRate;
        return Align(
          alignment: above ? Alignment.bottomRight : Alignment.topRight,
          child: Padding(
            padding: EdgeInsets.only(
              right: right.toDouble(),
              left: safe.left + Workspace.related,
              top: above ? top : math.max(top, anchor.bottom),
              bottom: above
                  ? math.max(bottom, size.height - anchor.top)
                  : bottom,
            ),
            child: ExcludeSemantics(
              excluding: inactive,
              child: ExcludeFocus(
                excluding: inactive,
                child: IgnorePointer(
                  ignoring: inactive,
                  child: TapRegion(
                    groupId: _ratingPortal,
                    child: MouseRegion(
                      onEnter: (_) => _enterRating(),
                      onExit: (_) => _leaveRating(),
                      child: Padding(
                        // The gap belongs to the menu's hover target.
                        padding: EdgeInsets.only(
                          top: above ? 0 : Workspace.related,
                          bottom: above ? Workspace.related : 0,
                        ),
                        child: FadeTransition(
                          opacity: _ratingMotion.drive(
                            CurveTween(curve: Workspace.curve),
                          ),
                          child: AnimatedSize(
                            key: const ValueKey('rating-surface'),
                            duration: MediaQuery.disableAnimationsOf(context)
                                ? Duration.zero
                                : th.motion(Workspace.settle),
                            curve: Workspace.curve,
                            alignment: above
                                ? Alignment.bottomRight
                                : Alignment.topRight,
                            child: SizedBox(
                              width: menuWidth,
                              child: _RatingPopover(state: this, th: th),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
      child: TapRegion(
        groupId: _ratingPortal,
        onTapOutside: widget.ratingOpen ? (_) => widget.onRatingHide() : null,
        child: MouseRegion(
          onEnter: (_) => _enterRating(),
          onExit: (_) => _leaveRating(),
          child: Semantics(
            button: true,
            label: hasScore
                ? t.detail.yourRatingWithScore(score: score)
                : t.detail.yourRating,
            child: SizedBox(
              width: side,
              child: TsundokuButton(
                key: const ValueKey('personal-rating'),
                iconOnly: true,
                loading: widget.ratingBusy,
                disabled: widget.waitingForDetail,
                onPressed: _pinRating,
                child: hasScore
                    ? Text(
                        '$score',
                        style: Theme.of(context).textTheme.labelLarge
                            ?.copyWith(color: th.warning),
                      )
                    : const Icon(LucideIcons.star, size: Workspace.icon),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSavedDetailedCard(Translations t, TsundokuTheme th) {
    final savedSummary = _savedSummary!;
    final savedMap = _savedDetailedMap;
    return InkWell(
      borderRadius: BorderRadius.circular(Workspace.panelRadius),
      onTap: !_canRate
          ? null
          : () {
              _ratingPinned = true;
              setState(() {
                _detailedDraft = parseDetailedScore(
                  widget.media.detailedScoreJson,
                );
                _detailedExpanded = true;
              });
              widget.onRatingOpen();
            },
      child: _HoverBuilder(
        builder: (context, hovered) => Ink(
          padding: const EdgeInsets.all(Workspace.field),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(Workspace.panelRadius),
            color: hovered ? th.bgElevated : th.bgSurface, // panel-line
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                spacing: Workspace.related,
                runSpacing: Workspace.tight,
                children: [
                  Text(
                    t.detail.detailedScoreTitle,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600, // font-semibold
                      color: hovered ? th.textPrimary : th.textSecondary,
                    ),
                  ),
                  Text(
                    '★ ${savedSummary.exact.toStringAsFixed(1)}',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: th.warning,
                    ),
                  ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.only(top: Workspace.micro),
                child: Column(
                  children: [
                    for (final axis in _axes)
                      if (savedMap[axis.key] != null)
                        Padding(
                          padding: const EdgeInsets.only(
                            top: Workspace.related,
                          ),
                          child: Row(
                            children: [
                              SizedBox(
                                width: 96,
                                child: Text(
                                  axis.label(t),
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: th.textMuted,
                                  ),
                                ),
                              ),
                              const SizedBox(width: Workspace.related),
                              Expanded(
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(
                                    Workspace.tight,
                                  ),
                                  child: Container(
                                    height: 6,
                                    color: th.roles.track,
                                    child: FractionallySizedBox(
                                      alignment: Alignment.centerLeft,
                                      widthFactor: (savedMap[axis.key]! * 0.1)
                                          .clamp(0, 1),
                                      child: ColoredBox(
                                        color: th.roles.progress,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: Workspace.related),
                              ConstrainedBox(
                                constraints: const BoxConstraints(
                                  minWidth: Workspace.iconSmall,
                                ),
                                child: Text(
                                  '${savedMap[axis.key]}',
                                  textAlign: TextAlign.right,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: th.textPrimary,
                                  ),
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
        ),
      ),
    );
  }

  Widget _buildHistoryPanel(Translations t, TsundokuTheme th) {
    final media = widget.media;
    final rows = <Widget>[];

    void addRow(Widget row, {bool first = false}) {
      if (!first && rows.isNotEmpty) {
        rows.add(Container(height: Workspace.hairline, color: th.borderSubtle));
      }
      rows.add(row);
    }

    Widget dlRow({required Widget left, required Widget right}) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: Workspace.related),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Flexible(child: left),
            const SizedBox(width: 12),
            Flexible(child: right),
          ],
        ),
      );
    }

    if (media.cycleOrdinal > 1 && widget.onCycles != null) {
      addRow(
        TextButton.icon(
          onPressed: widget.onCycles,
          icon: const Icon(LucideIcons.history),
          label: Text(t.cycles.current(number: media.cycleOrdinal)),
        ),
      );
    }
    // Skip the start date for movies, which track a single watch date.
    if (media.type != MediaType.movie) {
      addRow(
        dlRow(
          left: Text(
            t.detail.startedLabel,
            style: TextStyle(fontSize: 12, color: th.textMuted),
          ),
          right: Text(
            widget.formatDate(media.startedAt),
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: th.textPrimary,
            ),
          ),
        ),
        first: true,
      );
    }
    addRow(
      dlRow(
        left: Text(
          t.detail.endedLabel,
          style: TextStyle(fontSize: 12, color: th.textMuted),
        ),
        right: Text(
          widget.formatDate(media.finishedAt),
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w500,
            color: th.textPrimary,
          ),
        ),
      ),
    );

    if (_hasAutoRefreshSettings) {
      final value = switch (media.autoRefreshOverrideDays) {
        final int days => _autoRefreshLabel(t, days),
        null when media.releaseStatus?.toUpperCase() == 'HIATUS' =>
          t.detail.autoRefreshHiatus,
        null
            when media.nextAutoRefreshAt != null &&
                media.autoRefreshIntervalDays != null =>
          t.detail.autoRefreshInterval(days: media.autoRefreshIntervalDays!),
        null => t.detail.autoRefreshDefault,
      };
      addRow(
        _autoRefreshMenu(
          t,
          (isOpen) => dlRow(
            left: Text(
              t.detail.autoRefreshTitle,
              style: TextStyle(fontSize: 12, color: th.textMuted),
            ),
            right: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Text(
                    value,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: th.textPrimary,
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                Icon(
                  isOpen ? LucideIcons.chevronUp : LucideIcons.chevronDown,
                  size: 12,
                  color: th.textMuted,
                ),
              ],
            ),
          ),
        ),
      );
    }

    final comboScope = _comboScope;
    if (comboScope != null) {
      final reading = comboScope == VoiceOptionScope.read;
      final label = reading
          ? t.detail.readingFormatLabel
          : t.detail.voiceStudioLabel;
      final caption = Text(
        label,
        style: Theme.of(context).textTheme.bodySmall
            ?.copyWith(color: th.textMuted),
      );
      final combo = _VoiceCombo(state: this, t: t, th: th, label: label);
      addRow(
        Padding(
          padding: reading
              ? EdgeInsets.zero
              : const EdgeInsets.symmetric(vertical: Workspace.related),
          child: LayoutBuilder(
            builder: (context, constraints) {
              // Keep room for both the localized value and its disclosure.
              final em = MediaQuery.textScalerOf(context).scale(12);
              final stack = constraints.maxWidth - th.target(context) < em * 16;
              // Keep the focused editor and its overlay mounted across reflow.
              return Flex(
                direction: stack ? Axis.vertical : Axis.horizontal,
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: stack
                    ? CrossAxisAlignment.stretch
                    : CrossAxisAlignment.center,
                spacing: stack ? 0 : Workspace.related,
                children: [
                  caption,
                  Flexible(
                    flex: stack ? 0 : 1,
                    fit: stack ? FlexFit.loose : FlexFit.tight,
                    child: combo,
                  ),
                ],
              );
            },
          ),
        ),
      );
    }

    if (media.type == MediaType.game) {
      addRow(
        Padding(
          padding: const EdgeInsets.symmetric(vertical: Workspace.related),
          child: Row(
            children: [
              Text(
                t.detail.playLocationLabel,
                style: TextStyle(fontSize: 12, color: th.textMuted),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _PlayLocationField(
                  key: ValueKey(media.id),
                  value: media.userPlatform ?? '',
                  onSelected: widget.onSelectPlatform,
                  t: t,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text(
            t.detail.historyTitle,
            style: Theme.of(context).textTheme.titleSmall,
          ),
        ),
        TsundokuPanel(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: rows,
          ),
        ),
      ],
    );
  }

  Widget _buildActionsPanel(Translations t, TsundokuTheme th) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                t.detail.actionsTitle,
                style: Theme.of(context).textTheme.titleSmall,
              ),
            ),
            TsundokuPopoverMenu<String>(
              key: const ValueKey('detail-actions-more'),
              id: 'detail-actions-more-${widget.media.id}',
              options: [
                PopoverOption(value: 'covers', label: t.coversModal.openCovers),
                PopoverOption(value: 'lists', label: t.views.listAddTo),
                if (_isOngoing && !_autoRefreshBusy)
                  PopoverOption(
                    value: 'check',
                    label: t.detail.autoRefreshCheckNow,
                  ),
                PopoverOption(value: 'relink', label: t.detail.changeSource),
                PopoverOption(value: 'activity', label: t.detail.activity),
                if (widget.onCycles != null)
                  PopoverOption(value: 'cycles', label: t.cycles.heading),
              ],
              selected: '',
              onSelect: (value) => _runMoreAction(
                _MoreAction.values.firstWhere((a) => a.name == value),
              ),
              label: t.detail.actionsMore,
              placement: PopoverPlacement.bottomEnd,
              matchTriggerWidth: false,
              optionClass: 'text-xs',
              trigger: (context, ctx) => Tooltip(
                message: t.detail.actionsMore,
                excludeFromSemantics: true,
                child: _HoverBuilder(
                  builder: (context, hovered) => Container(
                    width: th.target(context),
                    height: th.target(context),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(Workspace.radius),
                      color: ctx.isOpen
                          ? th.roles.selected
                          : hovered
                          ? th.bgHover
                          : Colors.transparent,
                    ),
                    child: Icon(
                      LucideIcons.ellipsis,
                      size: Workspace.iconSmall,
                      color: ctx.isOpen ? th.textPrimary : th.textMuted,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        TsundokuPanel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (widget.refreshBusy ||
                  widget.fillMissingBusy ||
                  _autoRefreshBusy)
                Semantics(
                  liveRegion: true,
                  child: Text(
                    widget.refreshBusy
                        ? widget.syncStep ?? t.detail.updateMetadata
                        : widget.fillMissingBusy
                        ? t.detail.fillMissingRunning
                        : t.views.calendarChecking,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
              if (widget.refreshError != null)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Text(
                    errorMessage(widget.refreshError!, ref.read(i18nProvider)),
                    style: TextStyle(fontSize: 12, color: th.dangerText),
                  ),
                ),
              _ActionRow(
                th: th,
                icon: LucideIcons.pencil,
                label: t.detailModal.edit,
                onTap: widget.onStartEdit,
              ),
              _ActionRow(
                th: th,
                icon: LucideIcons.refreshCw,
                label: t.detail.updateMetadata,
                onTap: widget.refreshBusy || widget.fillMissingBusy
                    ? null
                    : () => unawaited(widget.onRefreshMetadata()),
              ),
              _ActionRow(
                th: th,
                icon: LucideIcons.sparkles,
                label: t.detail.fillMissing,
                onTap: widget.refreshBusy || widget.fillMissingBusy
                    ? null
                    : widget.onFillMissing,
              ),
              if (widget.onGroupTitles case final groupTitles?)
                _ActionRow(
                  th: th,
                  icon: LucideIcons.layers,
                  label: t.franchiseNavigation.manualGrouping,
                  onTap: groupTitles,
                ),
              const SizedBox(height: Workspace.field),
              // A one-second hold confirms deletion without an additional dialog.
              _HoldDeleteButton(
                th: th,
                t: t,
                hold: _deleteHold,
                deleteBusy: widget.deleteBusy,
                onTapDown: _deleteHold.press,
                onTapUp: _deleteHold.release,
              ),
              if (widget.deleteError != null)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Text(
                    errorMessage(widget.deleteError!, ref.read(i18nProvider)),
                    style: TextStyle(fontSize: 12, color: th.dangerText),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Keep the action in keyboard traversal without blocking the lightbox at rest.
class _PosterAction extends StatelessWidget {
  const _PosterAction({
    required this.artwork,
    required this.action,
    required this.alwaysVisible,
  });

  final Widget artwork;
  final Widget action;
  final bool alwaysVisible;

  @override
  Widget build(BuildContext context) => Focus(
    canRequestFocus: false,
    child: _HoverBuilder(
      builder: (context, hovered) {
        final visible = alwaysVisible || hovered || Focus.of(context).hasFocus;
        final th = TsundokuTheme.of(context);
        return Stack(
          fit: StackFit.expand,
          children: [
            artwork,
            Positioned(
              top: Workspace.related,
              right: Workspace.related,
              left: Workspace.related,
              child: Align(
                alignment: AlignmentDirectional.topEnd,
                child: IgnorePointer(
                  ignoring: !visible,
                  child: AnimatedOpacity(
                    opacity: visible ? 1 : 0,
                    duration: th.motion(Workspace.quick),
                    child: Material(
                      color: th.bgOverlay,
                      borderRadius: BorderRadius.circular(Workspace.radius),
                      child: action,
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    ),
  );
}

/// MouseRegion-hover builder.
class _HoverBuilder extends StatefulWidget {
  final Widget Function(BuildContext context, bool hovered) builder;

  const _HoverBuilder({required this.builder});

  @override
  State<_HoverBuilder> createState() => _HoverBuilderState();
}

class _HoverBuilderState extends State<_HoverBuilder> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: widget.builder(context, _hovered),
    );
  }
}

class _DropReasonButton extends ConsumerWidget {
  final MediaDetail media;

  const _DropReasonButton({required this.media});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(tProvider);
    final th = TsundokuTheme.of(context);
    final reason = media.dropReason ?? 'unspecified';
    final label = getDropReasonLabel(reason, t);

    final notes = media.dropNotes;
    final description = '${t.dropReason.badgePrefix}$label';
    return Tooltip(
      message: t.detailModal.edit,
      child: OutlinedButton(
        onPressed: () {
          ref
              .read(dropPromptStateProvider.notifier)
              .open(
                DropPromptTarget(
                  id: media.id,
                  cycleToken: media.cycleToken,
                  title: media.title,
                  type: media.type.wire,
                  isAnime: media.isAnime,
                  dropReason: media.dropReason,
                  dropNotes: media.dropNotes,
                ),
              );
        },
        child: Row(
          spacing: Workspace.related,
          children: [
            Icon(
              LucideIcons.ban,
              size: Workspace.iconSmall,
              color: th.dangerText,
            ),
            Expanded(
              child: Text(
                notes == null || notes.isEmpty
                    ? description
                    : '$description ($notes)',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const Icon(LucideIcons.pencil, size: Workspace.iconSmall),
          ],
        ),
      ),
    );
  }
}

class _RatingPopover extends ConsumerStatefulWidget {
  final _DetailSidebarState state;
  final TsundokuTheme th;

  const _RatingPopover({required this.state, required this.th});

  @override
  ConsumerState<_RatingPopover> createState() => _RatingPopoverState();
}

class _RatingPopoverState extends ConsumerState<_RatingPopover> {
  @override
  Widget build(BuildContext context) {
    final st = widget.state;
    final t = ref.watch(tProvider);
    final th = widget.th;
    final score = st.widget.scoreValue;
    final savedSummary = st._savedSummary;
    final draftSummary = st._draftSummary;
    return Container(
      // The portal already limits the panel to the usable side of the anchor.
      // Let the scroll view handle short windows without capping taller ones.
      padding: const EdgeInsets.all(Workspace.field),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(Workspace.panelRadius),
        border: Border.all(color: th.borderSubtle),
        color: th.bgOverlay,
      ),
      child: TsundokuSmoothScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text.rich(
                TextSpan(
                  children: [
                    if (score != null)
                      TextSpan(
                        text: '$score ',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: th.warning,
                        ),
                      ),
                    TextSpan(
                      text:
                          t[score != null
                                  ? 'detail.yourRating'
                                  : 'detail.rateButton']
                              as String,
                    ),
                  ],
                ),
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: th.textSecondary,
                ),
              ),
            ),
            for (final first in [1, 6]) ...[
              if (first == 6) const SizedBox(height: Workspace.related),
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                runSpacing: Workspace.related,
                children: [
                  for (var n = first; n < first + 5; n++)
                    _ScoreButton(state: st, th: th, value: n),
                ],
              ),
            ],
            Padding(
              padding: const EdgeInsets.only(top: Workspace.related),
              child: Container(
                decoration: BoxDecoration(
                  border: Border(top: BorderSide(color: th.borderSubtle)),
                ),
                padding: const EdgeInsets.only(top: 8),
                child: TsundokuButton(
                  variant: ButtonVariant.ghost,
                  onPressed: () => st.sidebarSetState(() {
                    st._ratingPinned = true;
                    st._detailedExpanded = !st._detailedExpanded;
                  }),
                  child: Row(
                    children: [
                      Expanded(child: Text(t.detail.byCriteria)),
                      if (savedSummary != null) ...[
                        const SizedBox(width: 6),
                        TsundokuBadge(
                          tone: BadgeTone.warning,
                          size: BadgeSize.xs,
                          child: Text(
                            '★ ${savedSummary.exact.toStringAsFixed(1)}',
                            style: const TextStyle(
                              fontWeight: FontWeight.w700, // font-bold
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(width: Workspace.related),
                      AnimatedRotation(
                        turns: st._detailedExpanded ? 0.5 : 0,
                        duration: th.motion(Workspace.quick),
                        child: Icon(
                          LucideIcons.chevronDown,
                          size: Workspace.iconSmall,
                          color: th.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (st._detailedExpanded)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Container(
                  decoration: BoxDecoration(
                    border: Border(top: BorderSide(color: th.borderSubtle)),
                  ),
                  padding: const EdgeInsets.only(top: Workspace.related),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final axis in st._axes)
                        _AxisSlider(state: st, th: th, axis: axis),
                      if (draftSummary != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Container(
                            decoration: BoxDecoration(
                              border: Border(
                                top: BorderSide(color: th.borderSubtle),
                              ),
                            ),
                            padding: const EdgeInsets.only(top: 8),
                            child: Column(
                              children: [
                                Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text(
                                      t.detail.detailedAverageLabel,
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                        color: th.textSecondary,
                                      ),
                                    ),
                                    Text(
                                      '★ ${draftSummary.exact.toStringAsFixed(1)}',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                        color: th.warning,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                TsundokuButton(
                                  variant: ButtonVariant.primary,
                                  onPressed: () async {
                                    final json = serializeDetailedScore(
                                      st._detailedDraft,
                                    );
                                    if (st.widget.onSaveDetailedScore != null) {
                                      await st.widget.onSaveDetailedScore!(
                                        json,
                                        draftSummary.rounded,
                                      );
                                    } else {
                                      await st.widget.onSetScore(
                                        draftSummary.rounded,
                                      );
                                    }
                                    if (st.mounted) st.widget.onRatingHide();
                                  },
                                  child: Text(
                                    t.detail.saveDetailedScore(
                                      score: draftSummary.rounded,
                                    ),
                                    textAlign: TextAlign.center,
                                  ),
                                ),
                                if (st.widget.onSaveDetailedScore != null &&
                                    (score == null ||
                                        score != draftSummary.rounded))
                                  TsundokuButton(
                                    onPressed: () async {
                                      final json = serializeDetailedScore(
                                        st._detailedDraft,
                                      );
                                      await st.widget.onSaveDetailedScore!(
                                        json,
                                      );
                                      if (st.mounted) st.widget.onRatingHide();
                                    },
                                    child: Text(
                                      t.detail.saveCriteriaOnly,
                                      textAlign: TextAlign.center,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            // Clear rating.
            if (score != null || savedSummary != null)
              Padding(
                padding: const EdgeInsets.only(top: Workspace.related),
                child: Container(
                  decoration: BoxDecoration(
                    border: Border(top: BorderSide(color: th.borderSubtle)),
                  ),
                  padding: const EdgeInsets.only(top: 8),
                  child: TsundokuButton(
                    variant: ButtonVariant.ghost,
                    onPressed: () {
                      st.widget.onClearScore();
                      st.sidebarSetState(
                        () => st._detailedDraft = <String, int>{},
                      );
                      st.widget.onRatingHide();
                    },
                    child: Text(
                      t.detail.clearRating,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: th.dangerText,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _ScoreButton extends StatelessWidget {
  final _DetailSidebarState state;
  final TsundokuTheme th;
  final int value;

  const _ScoreButton({
    required this.state,
    required this.th,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    final selected = value == state.widget.scoreValue;
    return Semantics(
      selected: selected,
      child: SizedBox(
        width: th.target(context),
        child: TsundokuButton(
          key: ValueKey('personal-rating-$value'),
          variant: selected ? ButtonVariant.primary : ButtonVariant.secondary,
          size: ButtonSize.icon,
          autofocus:
              state._ratingPinned &&
              (selected || (value == 1 && state.widget.scoreValue == null)),
          onPressed: () {
            if (!state.widget.ratingOpen || !state._canRate) return;
            unawaited(state.widget.onSetScore(value));
            state.widget.onRatingHide();
          },
          child: Text('$value'),
        ),
      ),
    );
  }
}

class _AxisSlider extends StatelessWidget {
  final _DetailSidebarState state;
  final TsundokuTheme th;
  final CriterionAxis axis;

  const _AxisSlider({
    required this.state,
    required this.th,
    required this.axis,
  });

  @override
  Widget build(BuildContext context) {
    final val = state._detailedDraft[axis.key];
    final t = state.readT();
    final label = axis.label(t);
    return Padding(
      padding: const EdgeInsets.only(bottom: Workspace.related),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: th.textSecondary,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '${val ?? '—'}',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: val != null ? th.warning : th.textMuted,
                ),
              ),
              if (val != null)
                IconButton(
                  key: ValueKey('rating-clear-${axis.key}'),
                  tooltip: t.detailedScore.clearCriterion(criterion: label),
                  icon: const Icon(LucideIcons.x, size: Workspace.iconSmall),
                  onPressed: () {
                    final next = <String, int>{...state._detailedDraft};
                    next.remove(axis.key);
                    state.sidebarSetState(() => state._detailedDraft = next);
                  },
                ),
            ],
          ),
          // range 1..10: track h-1.5 white/10, thumb amber.
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
              trackHeight: 6,
              activeTrackColor: val == null ? th.roles.track : th.warning,
              inactiveTrackColor: th.roles.track,
              thumbColor: th.warning,
              overlayColor: Colors.transparent,
              trackShape: const RoundedRectSliderTrackShape(),
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
            ),
            child: Slider(
              value: (val ?? 5).toDouble(),
              min: 1,
              max: 10,
              divisions: 9, // step 1
              onChanged: (v) {
                final num = v.round();
                state.sidebarSetState(() {
                  state._detailedDraft = <String, int>{
                    ...state._detailedDraft,
                    axis.key: num,
                  };
                });
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// Opens voice or reading suggestions when the user types or opens the dropdown.
class _VoiceCombo extends ConsumerStatefulWidget {
  final _DetailSidebarState state;
  final Translations t;
  final TsundokuTheme th;
  final String label;

  const _VoiceCombo({
    required this.state,
    required this.t,
    required this.th,
    required this.label,
  });

  @override
  ConsumerState<_VoiceCombo> createState() => _VoiceComboState();
}

class _VoiceComboState extends ConsumerState<_VoiceCombo> {
  late final TextEditingController _controller;
  final FocusNode _focusNode = FocusNode();
  final OverlayPortalController _portalController = OverlayPortalController();
  final LayerLink _comboLink = LayerLink();
  final GlobalKey _comboKey = GlobalKey();
  String _lastExternal = '';
  bool _isOpen = false;
  bool _filterByInput = false;

  String get _tapGroupId => 'voice-combo-${widget.state.widget.media.id}';

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(
      text: widget.state.widget.watchedOnInput,
    );
    _lastExternal = widget.state.widget.watchedOnInput;
    _focusNode.addListener(_onFocusChanged);
  }

  void _onFocusChanged() {
    if (!mounted) return;
    if (_focusNode.hasFocus) {
      _openMenu(filterByInput: false);
    } else {
      setState(() {});
    }
  }

  @override
  void didUpdateWidget(covariant _VoiceCombo oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Refresh the field when its value is changed by a selection.
    final external = widget.state.widget.watchedOnInput;
    if (external != _lastExternal && external != _controller.text) {
      _controller.text = external;
    }
    _lastExternal = external;
  }

  @override
  void dispose() {
    PopoverCoordinator.instance.unregister(_closeMenu);
    _focusNode.removeListener(_onFocusChanged);
    _focusNode.dispose();
    _controller.dispose();
    super.dispose();
  }

  List<String> _filteredOptions() {
    final all = widget.state._comboOptions;
    if (!_filterByInput) return all;
    final query = _controller.text.trim().toLowerCase();
    if (query.isEmpty) return all;
    return all.where((o) => o.toLowerCase().contains(query)).toList();
  }

  void _openMenu({required bool filterByInput}) {
    _filterByInput = filterByInput;
    if (_filteredOptions().isEmpty) {
      _closeMenu();
      return;
    }
    PopoverCoordinator.instance.registerOpen(context, _closeMenu);
    if (!_isOpen) {
      setState(() => _isOpen = true);
      _portalController.show();
    } else {
      setState(() {});
    }
  }

  void _closeMenu() {
    PopoverCoordinator.instance.unregister(_closeMenu);
    if (!mounted) return;
    if (_isOpen || _portalController.isShowing) {
      setState(() => _isOpen = false);
      if (_portalController.isShowing) _portalController.hide();
    }
  }

  void _toggleMenu() {
    if (_isOpen) {
      _closeMenu();
    } else {
      _openMenu(filterByInput: false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final widget = this.widget;
    final th = widget.th;
    final state = widget.state;
    final t = widget.t;
    final watchedOnInput = state.widget.watchedOnInput;
    final scope = state._comboScope;
    final reading = scope == VoiceOptionScope.read;
    if (_isOpen && scope != null) {
      // The menu stays open when starring an option. Refresh its order and
      // accessible action label without subscribing the rest of the sidebar.
      ref.watch(
        uiSettingsProvider.select((s) => s.voiceOptionMemory.byScope(scope)),
      );
    }

    return OverlayPortal(
      controller: _portalController,
      overlayChildBuilder: (menuContext) {
        final options = _filteredOptions();
        if (options.isEmpty) return const SizedBox.shrink();

        final box = _comboKey.currentContext?.findRenderObject() as RenderBox?;
        final comboWidth = (box != null && box.hasSize)
            ? box.size.width
            : 190.0;
        final menuWidth = comboWidth < 190.0 ? 190.0 : comboWidth;

        return Align(
          alignment: Alignment.topLeft,
          child: CompositedTransformFollower(
            link: _comboLink,
            targetAnchor: Alignment.bottomRight,
            followerAnchor: Alignment.topRight,
            offset: const Offset(0, 6),
            showWhenUnlinked: false,
            child: TapRegion(
              groupId: _tapGroupId,
              onTapOutside: (_) => _closeMenu(),
              child: Material(
                color: th.bgOverlay,
                elevation: 2,
                borderOnForeground: true,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(Workspace.radius),
                  side: BorderSide(color: th.borderSubtle),
                ),
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    minWidth: menuWidth,
                    maxWidth: menuWidth > 240 ? menuWidth : 240,
                    maxHeight: 256,
                  ),
                  child: TsundokuSmoothScrollView(
                    padding: const EdgeInsets.all(4),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (final value in options)
                          Material(
                            color: Colors.transparent,
                            child: InkWell(
                              borderRadius: BorderRadius.circular(
                                Workspace.radius,
                              ),
                              hoverColor: Theme.of(context).hoverColor,
                              onTap: () {
                                state._commitComboValue(value);
                                _controller.text = value;
                                _closeMenu();
                                _focusNode.unfocus();
                              },
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: Workspace.related,
                                ),
                                child: _ComboOptionRow(
                                  state: state,
                                  option: PopoverOption(
                                    value: value,
                                    label: value,
                                  ),
                                  selected: value == watchedOnInput,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
      child: TapRegion(
        groupId: _tapGroupId,
        child: CompositedTransformTarget(
          link: _comboLink,
          child: Semantics(
            key: _comboKey,
            label: widget.label,
            child: TsundokuTextField(
              controller: _controller,
              focusNode: _focusNode,
              onChanged: (value) {
                state.widget.onWatchedOnInput(value);
                state.widget.onWatchedOnDirty();
                _openMenu(filterByInput: value.trim().isNotEmpty);
              },
              onSubmitted: (value) {
                _closeMenu();
                FocusScope.of(context).unfocus();
                state._commitComboValue(value);
              },
              textAlign: TextAlign.right,
              placeholder: reading && !_focusNode.hasFocus
                  ? '—'
                  : t.detail.watchedOnPlaceholder,
              style: Theme.of(context).textTheme.bodySmall,
              backgroundColor: reading ? Colors.transparent : null,
              borderColor: reading ? Colors.transparent : null,
              contentPadding: reading
                  ? EdgeInsets.zero
                  : const EdgeInsets.only(left: Workspace.field),
              suffix: Semantics(
                expanded: _isOpen,
                child: SizedBox.square(
                  dimension: th.target(context),
                  child: IconButton(
                    tooltip: widget.label,
                    onPressed: _toggleMenu,
                    icon: AnimatedRotation(
                      turns: _isOpen ? 0.5 : 0,
                      duration: th.motion(Workspace.quick),
                      child: Icon(
                        LucideIcons.chevronDown,
                        size: Workspace.iconSmall,
                        color: _isOpen ? th.textPrimary : th.textMuted,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PlayLocationField extends StatefulWidget {
  final String value;
  final Future<void> Function(String) onSelected;
  final Translations t;

  const _PlayLocationField({
    super.key,
    required this.value,
    required this.onSelected,
    required this.t,
  });

  @override
  State<_PlayLocationField> createState() => _PlayLocationFieldState();
}

class _PlayLocationFieldState extends State<_PlayLocationField> {
  late String _savedValue = widget.value;
  late final _controller = TextEditingController(text: _savedValue);
  late final _focus = FocusNode()..addListener(_restoreDraftOnBlur);

  @override
  void didUpdateWidget(covariant _PlayLocationField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.value != oldWidget.value) {
      _savedValue = widget.value;
      _restoreDraftOnBlur();
    }
  }

  @override
  void dispose() {
    _focus.dispose();
    _controller.dispose();
    super.dispose();
  }

  void _restoreDraftOnBlur() {
    if (!_focus.hasFocus && _controller.text != _savedValue) {
      _controller.text = _savedValue;
    }
  }

  void _save(String value) {
    if (value != _savedValue) {
      _savedValue = value;
      unawaited(widget.onSelected(value));
    }
    _focus.unfocus();
  }

  @override
  Widget build(BuildContext context) {
    final options = [
      'Steam',
      'Epic Games Store',
      'GOG',
      'Xbox Game Pass',
      widget.t.detail.playLocationPiratedCopy,
    ];

    return Autocomplete<String>(
      textEditingController: _controller,
      focusNode: _focus,
      optionsMaxHeight: 216,
      optionsBuilder: (value) {
        final input = value.text.trim();
        final query = input.toLowerCase();
        final matches = options.where(
          (option) => option.toLowerCase().contains(query),
        );
        return [
          if (input.isNotEmpty &&
              !matches.any((option) => option.toLowerCase() == query))
            input,
          ...matches,
        ];
      },
      onSelected: _save,
      fieldViewBuilder: (context, controller, focus, submit) => Semantics(
        label: widget.t.detail.playLocationLabel,
        child: TsundokuTextField(
          controller: controller,
          focusNode: focus,
          onSubmitted: (value) {
            if (value.trim().isEmpty) {
              _save('');
            } else {
              submit();
            }
          },
          placeholder: widget.t.detail.playLocationPlaceholder,
          textInputAction: TextInputAction.done,
          style: TextStyle(
            fontSize: 12,
            color: TsundokuTheme.of(context).textPrimary,
          ),
          height: 32,
        ),
      ),
    );
  }
}

class _ActionRow extends StatelessWidget {
  final TsundokuTheme th;
  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  const _ActionRow({
    required this.th,
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return TsundokuButton(
      variant: ButtonVariant.ghost,
      size: ButtonSize.sm,
      onPressed: onTap,
      child: Align(
        alignment: Alignment.centerLeft,
        child: Row(
          children: [
            Icon(icon, size: Workspace.iconSmall, color: th.textMuted),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                label,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  color: onTap == null ? th.textMuted : th.textPrimary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HoldDeleteButton extends StatelessWidget {
  final TsundokuTheme th;
  final Translations t;
  final HoldToDeleteController hold;
  final bool deleteBusy;
  final VoidCallback onTapDown;
  final VoidCallback onTapUp;

  const _HoldDeleteButton({
    required this.th,
    required this.t,
    required this.hold,
    required this.deleteBusy,
    required this.onTapDown,
    required this.onTapUp,
  });

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onExit: (_) => onTapUp(),
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: deleteBusy ? null : (_) => onTapDown(),
        onPointerUp: deleteBusy ? null : (_) => onTapUp(),
        onPointerCancel: deleteBusy ? null : (_) => onTapUp(),
        child: Focus(
          canRequestFocus: !deleteBusy,
          onKeyEvent: (node, event) {
            if (event is! KeyDownEvent ||
                (event.logicalKey != LogicalKeyboardKey.enter &&
                    event.logicalKey != LogicalKeyboardKey.space)) {
              return KeyEventResult.ignored;
            }
            hold.completeNow();
            return KeyEventResult.handled;
          },
          child: ListenableBuilder(
            listenable: hold.changes,
            builder: (context, _) {
              final label = hold.holding
                  ? t.holdToDelete.deleting
                  : hold.hintVisible
                  ? t.holdToDelete.hint
                  : t.detailModal.delete;

              return TsundokuButton(
                variant: ButtonVariant.ghost,
                size: ButtonSize.sm,
                disabled: deleteBusy,
                holdProgress: hold.progress,
                onPressed: () {},
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Row(
                    children: [
                      Icon(
                        LucideIcons.trash2,
                        size: Workspace.iconSmall,
                        color: th.dangerText,
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w500,
                            color: th.dangerText,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _ComboOptionRow extends StatelessWidget {
  final _DetailSidebarState state;
  final PopoverOption<String> option;
  final bool selected;

  const _ComboOptionRow({
    required this.state,
    required this.option,
    required this.selected,
  });

  @override
  Widget build(BuildContext context) {
    final th = TsundokuTheme.of(context);
    final t = state.readT();
    final isFavorite = state._comboIsFavorite(option.value);
    final isSelected = selected;

    return Row(
      children: [
        Expanded(
          child: Text(
            option.label,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12, // optionClass text-xs
              color: isSelected ? th.accentSoft : th.textMuted,
            ),
          ),
        ),
        const SizedBox(width: Workspace.related),
        // Toggling a favorite does not select the option or close the menu.
        SizedBox.square(
          dimension: th.target(context),
          child: IconButton(
            tooltip: isFavorite
                ? t.detail.unmarkFavorite
                : t.detail.markFavorite,
            onPressed: () => state._toggleComboFavorite(option.value),
            isSelected: isFavorite,
            icon: Icon(
              LucideIcons.star,
              size: Workspace.iconSmall,
              color: isFavorite ? th.warning : th.textMuted,
            ),
          ),
        ),
        if (isSelected)
          Icon(
            LucideIcons.check,
            size: Workspace.iconSmall,
            color: th.accentSoft,
          ),
      ],
    );
  }
}
