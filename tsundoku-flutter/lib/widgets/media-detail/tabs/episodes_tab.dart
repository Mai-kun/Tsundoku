library;

import 'dart:async';
import 'dart:math' as math;

import 'package:collection/collection.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../shared/api/api.dart';
import '../../../shared/i18n/generated/legacy_widgets.g.dart' as legacy;
import '../../../shared/i18n/index.dart';
import '../../../shared/theme/tsundoku_tokens.dart';
import '../../../shared/types/index.dart';
import '../../../shared/ui/button.dart';
import '../../../shared/ui/selection_tile.dart';
import '../../../shared/ui/tsundoku_scroll.dart';
import '../detail_types.dart';
import '../../../shared/utils/ui_settings.dart';

const int _kSegmentLimit = 60;
const List<int> _kPaceOptions = [1, 2, 3, 5];

class EpisodesTab extends ConsumerStatefulWidget {
  final List<TvSeason> seasons;
  final NextUp? nextUp;
  final ({int current, int total}) seriesEpisodes;
  final double seriesProgressPercent;
  final Object? episodeBusy;
  final Object? progressError;
  final String sortOrder; // asc | desc
  final VoidCallback onToggleSort;
  final Future<void> Function(String seasonId) onToggleSeasonCompleteOf;
  final Future<void> Function(String seasonId, int number) onToggleEpisodeOf;
  final Future<void> Function(String seasonId, int number)
  onSetSeasonProgressOf;
  final Future<void> Function(NextUp target) onWatchNextUp;
  final void Function(int value) onSetSeriesCounter;
  final Future<void> Function() onMarkAll;
  final Future<void> Function() onResetAll;
  final VoidCallback onOpenLists;
  final String? Function(String? value) formatDate;
  final String? startedAt;
  final String? finishedAt;

  /// Episode runtime in minutes, used to display time estimates.
  final int episodeDuration;

  /// Episode rows grouped by season.
  final List<({TvSeason season, List<EpisodeRow> episodes})> episodesBySeason;

  const EpisodesTab({
    super.key,
    required this.seasons,
    required this.nextUp,
    required this.seriesEpisodes,
    required this.seriesProgressPercent,
    required this.episodeBusy,
    required this.progressError,
    required this.sortOrder,
    required this.onToggleSort,
    required this.onToggleSeasonCompleteOf,
    required this.onToggleEpisodeOf,
    required this.onSetSeasonProgressOf,
    required this.onWatchNextUp,
    required this.onSetSeriesCounter,
    required this.onMarkAll,
    required this.onResetAll,
    required this.onOpenLists,
    required this.formatDate,
    this.startedAt,
    this.finishedAt,
    this.episodeDuration = 24,
    this.episodesBySeason = const [],
  });

  @override
  ConsumerState<EpisodesTab> createState() => _EpisodesTabState();
}

class _EpisodesTabState extends ConsumerState<EpisodesTab> {
  /// Load the saved viewing pace, defaulting to two episodes per day.
  late int _pace = ref
      .read(uiSettingsProvider.notifier)
      .paceFor(paceKindEpisode, 2);
  String _activeSeasonId = '';
  _EpisodeFilter _filter = _EpisodeFilter.all;
  bool _resetArmed = false;
  Timer? _resetTimer;

  bool _isFinished(TvSeason season) =>
      season.totalEpisodes > 0 && season.currentEpisode >= season.totalEpisodes;

  bool get _seriesFinished =>
      widget.seasons.isNotEmpty &&
      widget.seasons.every(
        (season) => season.totalEpisodes <= 0 || _isFinished(season),
      );

  double get _pct => math.min(100, math.max(0, widget.seriesProgressPercent));

  String _heading(Translations t) {
    if (widget.seasons.length > 1) {
      return t.episodes.seriesHeading(n: widget.seasons.length);
    }
    final first = widget.seasons.firstOrNull;
    return first != null ? t.progress.seasonN(n: first.seasonNumber) : '';
  }

  int get _watchedMinutes =>
      widget.seriesEpisodes.current * widget.episodeDuration;
  int get _remainingEpisodes =>
      math.max(0, widget.seriesEpisodes.total - widget.seriesEpisodes.current);
  int get _remainingMinutes => _remainingEpisodes * widget.episodeDuration;

  String _formatDuration(int minutes, Translations t) {
    final hours = minutes ~/ 60;
    final mins = (minutes % 60).round();
    if (hours > 0 && mins > 0) {
      return t.progress.durationHM(hours: hours, minutes: mins);
    }
    if (hours > 0) return t.progress.durationH(hours: hours);
    return t.progress.durationM(minutes: mins);
  }

  String? _finishEstimate(Translations t, Locale locale) {
    final days = _pace > 0 && _remainingEpisodes > 0
        ? (_remainingEpisodes / _pace).ceil()
        : null;
    if (days == null) return null;
    initializeDateFormatting(locale.wire, null);
    final label = DateFormat(
      'd MMMM',
      locale.wire,
    ).format(DateTime.now().add(Duration(days: days)));
    return t.progress.finishAt(date: label, days: days);
  }

  /// Show one segment per episode when the series has at most 60 episodes.
  List<({String seasonId, int seasonNumber, int episode, int cumulative})>
  get _segments {
    if (widget.seriesEpisodes.total <= 0 ||
        widget.seriesEpisodes.total > _kSegmentLimit) {
      return const [];
    }
    final out =
        <({String seasonId, int seasonNumber, int episode, int cumulative})>[];
    var cumulative = 0;
    for (final season in widget.seasons) {
      if (season.totalEpisodes <= 0) continue;
      for (var episode = 1; episode <= season.totalEpisodes; episode += 1) {
        cumulative += 1;
        out.add((
          seasonId: season.id,
          seasonNumber: season.seasonNumber,
          episode: episode,
          cumulative: cumulative,
        ));
      }
    }
    return out;
  }

  List<TvSeason> get _seasonBars => widget.seriesEpisodes.total > _kSegmentLimit
      ? widget.seasons.where((s) => s.totalEpisodes > 0).toList()
      : const [];

  void _clickSegment(
    ({String seasonId, int seasonNumber, int episode, int cumulative}) seg,
  ) {
    // Click the last watched episode to unwatch it, or click another episode to mark progress
    // through that point.
    final target = seg.cumulative == widget.seriesEpisodes.current
        ? seg.cumulative - 1
        : seg.cumulative;
    widget.onSetSeriesCounter(math.max(0, target));
  }

  TvSeason? get _activeSeason {
    return widget.seasons
            .where((season) => season.id == _activeSeasonId)
            .firstOrNull ??
        widget.seasons.firstOrNull;
  }

  List<EpisodeRow> get _activeRowsRaw {
    final active = _activeSeason;
    if (active == null) return const [];
    return widget.episodesBySeason
            .where((view) => view.season.id == active.id)
            .map((view) => view.episodes)
            .firstOrNull ??
        const [];
  }

  List<EpisodeRow> get _activeRows {
    final ordered = widget.sortOrder == 'asc'
        ? _activeRowsRaw
        : [..._activeRowsRaw].reversed.toList();
    switch (_filter) {
      case _EpisodeFilter.watched:
        return ordered.where((row) => row.watched).toList();
      case _EpisodeFilter.unwatched:
        return ordered.where((row) => !row.watched).toList();
      case _EpisodeFilter.all:
        return ordered;
    }
  }

  bool get _activeDatesVary {
    final dates = _activeRowsRaw
        .map((row) => row.airDate)
        .whereType<String>()
        .toList();
    return dates.isNotEmpty && dates.toSet().length > 1;
  }

  bool _isNextUp(EpisodeRow episode) =>
      widget.nextUp != null &&
      widget.nextUp!.seasonId == _activeSeason?.id &&
      widget.nextUp!.episodeNumber == episode.number;

  void _requestReset(Translations t) {
    if (!_resetArmed) {
      setState(() => _resetArmed = true);
      _resetTimer?.cancel();
      _resetTimer = Timer(const Duration(milliseconds: 4000), () {
        if (mounted) setState(() => _resetArmed = false);
      });
      return;
    }
    _resetArmed = false;
    _resetTimer?.cancel();
    widget.onResetAll();
  }

  @override
  void didUpdateWidget(covariant EpisodesTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Keep the first unwatched season active when the previous selection disappears.
    if (widget.seasons.isNotEmpty &&
        !widget.seasons.any((season) => season.id == _activeSeasonId)) {
      final firstUnwatched = widget.seasons.firstWhereOrNull(
        (season) =>
            season.totalEpisodes > 0 &&
            season.currentEpisode < season.totalEpisodes,
      );
      _activeSeasonId = (firstUnwatched ?? widget.seasons.first).id;
    }
  }

  @override
  void dispose() {
    _resetTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(tProvider);
    final th = TsundokuTheme.of(context);
    final locale = ref.watch(i18nProvider);
    if (widget.seasons.isEmpty) return const SizedBox.shrink();

    // Select the first unwatched season on initial build.
    if (!widget.seasons.any((season) => season.id == _activeSeasonId)) {
      final firstUnwatched = widget.seasons.firstWhereOrNull(
        (season) =>
            season.totalEpisodes > 0 &&
            season.currentEpisode < season.totalEpisodes,
      );
      _activeSeasonId = (firstUnwatched ?? widget.seasons.first).id;
    }

    final heading = _heading(t);
    final busy = widget.episodeBusy != null;
    final segments = _segments;
    final seasonBars = _seasonBars;
    final activeRows = _activeRows;
    final activeAll = _activeRowsRaw.length;
    final activeWatched = _activeRowsRaw.where((row) => row.watched).length;
    final finishEstimate = _finishEstimate(t, locale);

    String cleanEpisodeTitle(String title) {
      final pattern = RegExp(
        legacy.episodeTitlePrefixPattern,
        caseSensitive: false,
      );
      final cleaned = title.replaceFirst(pattern, '').trim();
      return cleaned.isNotEmpty ? cleaned : title;
    }

    final sections = <Widget>[
      Container(
        padding: EdgeInsets.all(th.padding),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(Workspace.panelRadius),
          border: Border.all(color: th.borderSubtle),
          color: th.bgCard,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: Workspace.related,
              alignment: WrapAlignment.spaceBetween,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    heading,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                Text(
                  '${_pct.round()}%',
                  style: Theme.of(context).textTheme.labelLarge,
                ),
              ],
            ),
            const SizedBox(height: Workspace.related),
            Wrap(
              spacing: Workspace.related,
              runSpacing: Workspace.related,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: '${widget.seriesEpisodes.current}',
                        style: Theme.of(context).textTheme.headlineSmall,
                      ),
                      TextSpan(
                        text: t.episodes.totalEpProgress(
                          total: widget.seriesEpisodes.total,
                        ),
                        style: Theme.of(context).textTheme.bodyMedium
                            ?.copyWith(color: th.textMuted),
                      ),
                    ],
                  ),
                ),
                if (widget.nextUp != null)
                  Tooltip(
                    message: t.detail.bannerNextEpisode,
                    child: TsundokuButton(
                      variant: ButtonVariant.primary,
                      detailAction: true,
                      onPressed: busy
                          ? null
                          : () => widget.onWatchNextUp(widget.nextUp!),
                      child: Text(
                        t.detail.bannerNextEpisodeTag(
                          season: widget.nextUp!.seasonNumber,
                          episode: widget.nextUp!.episodeNumber,
                        ),
                      ),
                    ),
                  )
                else if (_seriesFinished)
                  Text(
                    t.progress.completedBadge,
                    style: Theme.of(context).textTheme.labelMedium
                        ?.copyWith(color: th.success),
                  ),
                OutlinedButton(
                  onPressed: _seriesFinished || busy ? null : widget.onMarkAll,
                  child: Text(t.episodes.markAll),
                ),
              ],
            ),
            const SizedBox(height: Workspace.related),
            if (segments.isNotEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 16), // my-4
                child: Row(
                  children: [
                    for (final season in widget.seasons)
                      if (season.totalEpisodes > 0)
                        Expanded(
                          flex: season.totalEpisodes,
                          child: Row(
                            children: [
                              for (final seg in segments.where(
                                (s) => s.seasonId == season.id,
                              ))
                                Expanded(
                                  child: GestureDetector(
                                    onTap: () => _clickSegment(seg),
                                    child: Tooltip(
                                      message: t.mediaDetailUi
                                          .seasonEpisodeNumber(
                                            season: seg.seasonNumber,
                                            episode: seg.episode,
                                          ),
                                      child: Container(
                                        height: 10, // h-2.5
                                        margin: const EdgeInsets.only(
                                          right: Workspace.micro,
                                        ), // gap-[3px]
                                        decoration: BoxDecoration(
                                          borderRadius: BorderRadius.circular(
                                            3,
                                          ),
                                          color:
                                              seg.cumulative <=
                                                  widget.seriesEpisodes.current
                                              ? TsundokuTheme.of(context)
                                                    .roles
                                                    .localProgress
                                              : seg.cumulative ==
                                                    widget
                                                            .seriesEpisodes
                                                            .current +
                                                        1
                                              ? th.roles.localProgress
                                              : th.roles.track,
                                          border:
                                              seg.cumulative ==
                                                  widget
                                                          .seriesEpisodes
                                                          .current +
                                                      1
                                              ? Border.all(
                                                  color: th.roles.localProgress,
                                                  width: 1.5,
                                                )
                                              : null,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                  ],
                ),
              )
            else if (seasonBars.isNotEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 16), // my-4
                child: Row(
                  children: [
                    for (final season in seasonBars)
                      Expanded(
                        flex: season.totalEpisodes,
                        child: _SeasonBar(
                          season: season,

                          t: t,
                          onTap: (value) {
                            if (value == season.currentEpisode) return;
                            widget.onSetSeasonProgressOf(season.id, value);
                          },
                        ),
                      ),
                  ],
                ),
              ),
            Wrap(
              spacing: 20, // gap-x-5
              runSpacing: 4, // gap-y-1
              children: [
                Text.rich(
                  TextSpan(
                    text: '${t.progress.watchedVerb} ',
                    style: TextStyle(fontSize: 12, color: th.textMuted),
                    children: [
                      TextSpan(
                        text: _formatDuration(_watchedMinutes, t),
                        style: TextStyle(
                          fontWeight: FontWeight.w600, // font-semibold
                          color: th.textPrimary,
                        ),
                      ),
                    ],
                  ),
                ),
                Text.rich(
                  TextSpan(
                    text: '${t.progress.remainingTimeLabel} ',
                    style: TextStyle(fontSize: 12, color: th.textMuted),
                    children: [
                      TextSpan(
                        text: _formatDuration(_remainingMinutes, t),
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          color: th.textPrimary,
                        ),
                      ),
                    ],
                  ),
                ),
                Text.rich(
                  TextSpan(
                    text: '${t.detail.startedLabel}: ',
                    style: TextStyle(fontSize: 12, color: th.textMuted),
                    children: [
                      TextSpan(
                        text: widget.formatDate(widget.startedAt) ?? '—',
                        style: TextStyle(color: th.textPrimary),
                      ),
                    ],
                  ),
                ),
                if (widget.finishedAt != null)
                  Text.rich(
                    TextSpan(
                      text: '${t.detail.endedLabel}: ',
                      style: TextStyle(fontSize: 12, color: th.textMuted),
                      children: [
                        TextSpan(
                          text: widget.formatDate(widget.finishedAt) ?? '—',
                          style: TextStyle(color: th.textPrimary),
                        ),
                      ],
                    ),
                  ),
                if (widget.episodeDuration > 0)
                  Text(
                    '${widget.episodeDuration} ${t.detail.minPerEp}',
                    style: TextStyle(
                      fontSize: 12,
                      color: th.textMuted,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
              ],
            ),
            if (_remainingEpisodes > 0)
              Container(
                margin: const EdgeInsets.only(top: 12), // mt-3
                padding: const EdgeInsets.only(top: 12), // pt-3
                decoration: BoxDecoration(
                  border: Border(
                    top: BorderSide(color: th.borderSubtle),
                  ), // white/5
                ),
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      Icon(LucideIcons.clock, size: 13, color: th.roles.link),
                      const SizedBox(width: 8),
                      Text(
                        '${t.progress.paceLabel}:',
                        style: TextStyle(fontSize: 12, color: th.textMuted),
                      ),
                      const SizedBox(width: 8),
                      for (final p in _kPaceOptions) ...[
                        ChoiceChip(
                          label: Text(p.toString()),
                          selected: _pace == p,
                          onSelected: (_) {
                            setState(() => _pace = p);
                            unawaited(
                              ref
                                  .read(uiSettingsProvider.notifier)
                                  .setPace(paceKindEpisode, p),
                            );
                          },
                        ),
                        const SizedBox(width: 8),
                      ],
                      Text(
                        t.episodes.perDay,
                        style: TextStyle(fontSize: 12, color: th.textMuted),
                      ),
                      if (finishEstimate != null) ...[
                        const SizedBox(width: 8),
                        Text(
                          '→ $finishEstimate',
                          style: TextStyle(fontSize: 12, color: th.textPrimary),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
      if (widget.seasons.length > 1)
        SingleChildScrollView(
          scrollDirection: Axis.horizontal, // overflow-x-auto
          child: Wrap(
            spacing: 8, // gap-2
            children: [
              for (final season in widget.seasons)
                _SeasonRibbonCard(
                  season: season,
                  active: season.id == _activeSeasonId,
                  finished: _isFinished(season),
                  t: t,
                  th: th,
                  onTap: () => setState(() => _activeSeasonId = season.id),
                ),
            ],
          ),
        ),
      Builder(
        builder: (context) {
          final filterChips = <Widget>[
            for (final f in [
              (_EpisodeFilter.all, t.episodes.filterAll, activeAll),
              (
                _EpisodeFilter.unwatched,
                t.episodes.filterUnwatched,
                activeAll - activeWatched,
              ),
              (_EpisodeFilter.watched, t.episodes.filterWatched, activeWatched),
            ])
              ChoiceChip(
                label: Text('${f.$2} (${f.$3})'),
                selected: _filter == f.$1,
                onSelected: (_) => setState(() => _filter = f.$1),
              ),
          ];
          final canReset = widget.seriesEpisodes.current > 0 && !busy;
          final season = _activeSeason;
          return Wrap(
            spacing: Workspace.related,
            runSpacing: Workspace.related,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              ...filterChips,
              Tooltip(
                message: t.episodes.sortTitle,
                child: TextButton.icon(
                  onPressed: widget.onToggleSort,
                  icon: const Icon(
                    LucideIcons.arrowUpDown,
                    size: Workspace.iconSmall,
                  ),
                  label: Text(
                    widget.sortOrder == 'asc'
                        ? t.episodes.sortOldFirst
                        : t.episodes.sortNewFirst,
                  ),
                ),
              ),
              if (season != null && widget.seasons.length > 1)
                TextButton(
                  onPressed: busy || season.totalEpisodes <= 0
                      ? null
                      : () => widget.onToggleSeasonCompleteOf(season.id),
                  child: Text(
                    _isFinished(season)
                        ? t.episodes.unmarkSeason
                        : t.episodes.markSeason,
                  ),
                ),
              if (_resetArmed) ...[
                TsundokuButton(
                  variant: ButtonVariant.danger,
                  onPressed: canReset ? () => _requestReset(t) : null,
                  child: Text(t.episodes.confirmReset),
                ),
                TextButton(
                  onPressed: () => setState(() => _resetArmed = false),
                  child: Text(t.episodes.cancelReset),
                ),
              ] else
                TextButton(
                  onPressed: canReset ? () => _requestReset(t) : null,
                  child: Text(t.episodes.resetAll),
                ),
            ],
          );
        },
      ),
      Column(
        children: [
          if (activeRows.isEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 24,
              ), // px-4 py-6
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12), // rounded-xl
                border: Border.all(color: th.borderSubtle),
                color: th.bgSurface,
              ),
              child: Text(
                activeAll == 0 ? t.episodes.noEpisodes : t.common.noData,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 14, color: th.textMuted),
              ),
            )
          else
            ConstrainedBox(
              constraints: const BoxConstraints(
                maxHeight: 560,
              ), // max-h-[560px]
              child: TsundokuSmoothScrollView(
                child: Column(
                  children: [
                    for (final episode in activeRows)
                      _EpisodeRowWidget(
                        episode: episode,
                        watched: episode.watched,
                        next: _isNextUp(episode),
                        datesVary: _activeDatesVary,
                        busy: busy,
                        formatDate: widget.formatDate,
                        cleanTitle: cleanEpisodeTitle,
                        episodeLabel: t.mediaDetailUi.episodeNumber(
                          episode: episode.number,
                        ),
                        markUpToLabel: t.episodes.markUpTo,
                        nextBadgeLabel: t.episodes.nextBadge,
                        unwatchLabel: t.detail.unwatchAction,
                        markWatchedLabel: t.detail.markWatched,
                        th: th,
                        onMarkUpTo: () => widget.onSetSeasonProgressOf(
                          _activeSeason?.id ?? '',
                          episode.number,
                        ),
                        onToggle: () => widget.onToggleEpisodeOf(
                          _activeSeason?.id ?? '',
                          episode.number,
                        ),
                      ),
                  ],
                ),
              ),
            ),
        ],
      ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (widget.progressError != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 16), // space-y-4
            child: Semantics(
              liveRegion: true,
              child: Text(
                errorMessage(widget.progressError!, locale),
                style: TextStyle(fontSize: 12, color: th.danger),
              ),
            ),
          ),
        for (var i = 0; i < sections.length; i++) ...[
          if (i > 0) const SizedBox(height: 16), // space-y-4
          sections[i],
        ],
      ],
    );
  }
}

enum _EpisodeFilter { all, unwatched, watched }

class _SeasonBar extends StatelessWidget {
  final TvSeason season;

  final Translations t;
  final void Function(int value) onTap;

  const _SeasonBar({
    required this.season,

    required this.t,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 8), // gap-2
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          return GestureDetector(
            onTapUp: (details) {
              if (width <= 0) return;
              final ratio = (details.localPosition.dx / width).clamp(0.0, 1.0);
              final value = (ratio * season.totalEpisodes).round();
              onTap(value);
            },
            child: Tooltip(
              message: t.progress.seasonProgressSummary(
                season: t.progress.seasonN(n: season.seasonNumber),
                current: season.currentEpisode,
                total: season.totalEpisodes,
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(4), // rounded-[4px]
                child: Container(
                  height: 10, // h-2.5
                  color: TsundokuTheme.of(context).roles.track,
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: AnimatedFractionallySizedBox(
                      duration: TsundokuTheme.of(context)
                          .motion(Workspace.settle),
                      curve: Curves.easeOutCubic,
                      alignment: Alignment.centerLeft,
                      widthFactor:
                          (season.currentEpisode / season.totalEpisodes)
                              .clamp(0.0, 1.0)
                              .toDouble(),
                      heightFactor: 1,
                      child: Container(
                        color: TsundokuTheme.of(context).roles.localProgress,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _SeasonRibbonCard extends StatelessWidget {
  final TvSeason season;
  final bool active;
  final bool finished;
  final Translations t;
  final TsundokuTheme th;
  final VoidCallback onTap;

  const _SeasonRibbonCard({
    required this.season,
    required this.active,
    required this.finished,
    required this.t,
    required this.th,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return SelectionSurface(
      selected: active,
      onTap: onTap,
      child: Container(
        // The scroller can grow with the label. Keep the season number visible.
        width: math.max(
          112,
          40 + MediaQuery.textScalerOf(context).scale(12) * 6,
        ),
        padding: const EdgeInsets.symmetric(
          horizontal: Workspace.field,
          vertical: Workspace.related,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Semantics(
                    selected: active,
                    child: Text(
                      t.progress.seasonN(n: season.seasonNumber),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: th.textPrimary,
                      ),
                    ),
                  ),
                ),
                Icon(
                  active ? LucideIcons.check : null,
                  size: Workspace.iconSmall,
                  color: th.roles.link,
                ),
              ],
            ),
            Text(
              t.card.episodes(
                current: season.currentEpisode,
                total: season.totalEpisodes,
              ),
              style: TextStyle(
                fontSize: 11,
                color: th.textMuted,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
            const SizedBox(height: 8), // mt-1.5
            ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: Container(
                height: 4, // h-1
                color: th.roles.track,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: FractionallySizedBox(
                    widthFactor: season.totalEpisodes > 0
                        ? math.min(
                            1,
                            season.currentEpisode / season.totalEpisodes,
                          )
                        : 0,
                    heightFactor: 1,
                    child: Container(
                      color: finished ? th.success : th.roles.localProgress,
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

class _EpisodeRowWidget extends StatelessWidget {
  final EpisodeRow episode;
  final bool watched;
  final bool next;
  final bool datesVary;
  final bool busy;
  final String? Function(String?) formatDate;
  final String Function(String) cleanTitle;
  final String episodeLabel;
  final String markUpToLabel;
  final String nextBadgeLabel;
  final String unwatchLabel;
  final String markWatchedLabel;
  final TsundokuTheme th;
  final VoidCallback onMarkUpTo;
  final VoidCallback onToggle;

  const _EpisodeRowWidget({
    required this.episode,
    required this.watched,
    required this.next,
    required this.datesVary,
    required this.busy,
    required this.formatDate,
    required this.cleanTitle,
    required this.episodeLabel,
    required this.markUpToLabel,
    required this.nextBadgeLabel,
    required this.unwatchLabel,
    required this.markWatchedLabel,
    required this.th,
    required this.onMarkUpTo,
    required this.onToggle,
  });

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    Text(
                      episodeLabel,
                      style: text.labelMedium?.copyWith(color: th.textMuted),
                    ),
                    if (next)
                      Text(
                        nextBadgeLabel,
                        style: text.labelMedium?.copyWith(color: th.roles.link),
                      ),
                  ],
                ),
                Text(
                  cleanTitle(episode.title),
                  style: text.bodyMedium?.copyWith(
                    color: watched ? th.textMuted : th.textPrimary,
                  ),
                ),
                if (datesVary && episode.airDate != null)
                  Text(
                    formatDate(episode.airDate) ?? '',
                    style: text.bodySmall?.copyWith(color: th.textMuted),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          if (!watched) ...[
            IconButton(
              tooltip: markUpToLabel,
              onPressed: busy ? null : onMarkUpTo,
              icon: const Icon(Icons.done_all),
            ),
            const SizedBox(width: 8),
          ],
          IconButton(
            tooltip: watched ? unwatchLabel : markWatchedLabel,
            isSelected: watched,
            selectedIcon: const Icon(LucideIcons.circleCheck),
            icon: const Icon(Icons.radio_button_unchecked),
            onPressed: busy ? null : onToggle,
          ),
        ],
      ),
    );
  }
}
