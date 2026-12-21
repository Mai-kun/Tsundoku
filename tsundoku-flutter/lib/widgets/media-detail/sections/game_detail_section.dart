/// Game playtime and achievements with search, bulk toggles and pagination.
library;

import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../entities/media/model/media_labels.dart';
import '../../../shared/i18n/index.dart';
import '../../../shared/theme/tsundoku_tokens.dart';
import '../../../shared/types/index.dart';
import '../../../shared/ui/button.dart';
import '../../../shared/ui/text_field.dart';
import '../../../shared/ui/tsundoku_image.dart';
import '../../../shared/ui/tsundoku_scroll.dart';
import 'progress_card.dart';

class GameDetailSection extends ConsumerStatefulWidget {
  final int progressValue;
  final String progressLabel;
  final Object? progressError;
  final void Function(int value) onCounterChange;
  final List<GameAchievementItem> achievements;
  final int achievementsTotal;
  final bool achievementsLoading;
  final bool achievementsBusy;
  final bool achievementsTruncated;

  /// Normalized achievement names supplied by the parent.
  final Set<String> unlockedNames;
  final Future<void> Function(String name) onToggleAchievement;
  final Future<void> Function() onToggleAllAchievements;
  final Future<void> Function()? onSyncAchievements;
  final bool achievementsSyncing;
  final bool achievementsStored;

  const GameDetailSection({
    super.key,
    required this.progressValue,
    required this.progressLabel,
    required this.progressError,
    required this.onCounterChange,
    required this.achievements,
    required this.achievementsTotal,
    required this.achievementsLoading,
    required this.achievementsBusy,
    required this.achievementsTruncated,
    required this.unlockedNames,
    required this.onToggleAchievement,
    required this.onToggleAllAchievements,
    this.onSyncAchievements,
    this.achievementsSyncing = false,
    this.achievementsStored = false,
  });

  @override
  ConsumerState<GameDetailSection> createState() => _GameDetailSectionState();
}

class _GameDetailSectionState extends ConsumerState<GameDetailSection> {
  static const int _pageSize = 60;

  late final TextEditingController _searchController;
  String _searchQuery = '';
  int _currentPage = 1;

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController();
  }

  @override
  void didUpdateWidget(covariant GameDetailSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    _currentPage = math.min(_currentPage, _totalPages);
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  bool _isUnlocked(GameAchievementItem ach) =>
      widget.unlockedNames.contains(ach.name.toLowerCase().trim());

  List<GameAchievementItem> get _filteredAchievements {
    final q = _searchQuery.toLowerCase().trim();
    if (q.isEmpty) return widget.achievements;
    return widget.achievements
        .where(
          (ach) =>
              ach.name.toLowerCase().contains(q) ||
              (ach.description?.toLowerCase().contains(q) ?? false),
        )
        .toList();
  }

  int get _totalPages =>
      math.max(1, (_filteredAchievements.length / _pageSize).ceil());

  List<GameAchievementItem> get _pagedAchievements => _filteredAchievements
      .skip((_currentPage - 1) * _pageSize)
      .take(_pageSize)
      .toList();

  List<Object> get _paginationPages {
    if (_totalPages <= 7) {
      return [for (var i = 1; i <= _totalPages; i++) i];
    }
    if (_currentPage <= 4) {
      return [1, 2, 3, 4, 5, '...', _totalPages];
    }
    if (_currentPage >= _totalPages - 3) {
      return [
        1,
        '...',
        _totalPages - 4,
        _totalPages - 3,
        _totalPages - 2,
        _totalPages - 1,
        _totalPages,
      ];
    }
    return [
      1,
      '...',
      _currentPage - 1,
      _currentPage,
      _currentPage + 1,
      '...',
      _totalPages,
    ];
  }

  void _goToPage(int page) {
    if (page < 1 || page > _totalPages || page == _currentPage) return;
    setState(() => _currentPage = page);
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(tProvider);
    final th = TsundokuTheme.of(context);
    final locale = ref.watch(i18nProvider);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Games track hours without a known total.
        ProgressCard(
          label: widget.progressLabel,
          unitShort: t.progress.unitShortH,
          value: widget.progressValue,
          counterText: t.detail.factsHours(
            count: widget.progressValue,
            displayCount: formatNumber(widget.progressValue, locale),
          ),
          total: 0,
          percent: 0,
          minsPerUnit: null,
          doneLabel: t.progress.playedVerb,
          remainLabel: t.progress.remainPlayVerb,
          paceOptions: const [],
          startHint: t.progress.startHours,
          error: widget.progressError,
          onStep: (delta) =>
              widget.onCounterChange(widget.progressValue + delta),
          onCounterChange: widget.onCounterChange,
        ),
        const SizedBox(height: 16), // gap-4
        _achievementsSection(t, th),
      ],
    );
  }

  Widget _achievementsSection(Translations t, TsundokuTheme th) {
    final filtered = _filteredAchievements;
    final paged = _pagedAchievements;
    final strings = t.detail.gameAchievements;
    final title = strings.title;
    final unlocked = widget.achievements.where(_isUnlocked).length;
    final total = widget.achievementsTotal;
    final count = unlocked > 0 ? '$unlocked / $total' : '$total';
    final countLabel = unlocked > 0
        ? strings.unlockedCountLabel(title: title, count: count)
        : strings.totalCountLabel(title: title, count: count);
    final allUnlocked = unlocked > 0 && unlocked == widget.achievements.length;
    final sync = widget.onSyncAchievements;
    final showSearch = widget.achievements.isNotEmpty;
    final search = _achievementSearch(t, th);

    return Container(
      padding: const EdgeInsets.all(Workspace.inset), // p-5
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12), // rounded-xl
        border: Border.all(color: th.borderSubtle),
        color: th.bgSurface, // panel-line
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: Workspace.related,
            runSpacing: Workspace.related,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Semantics(
                header: true,
                child: Text(
                  widget.achievementsLoading
                      ? title
                      : '$title · $count${widget.achievementsTruncated ? ' *' : ''}',
                  semanticsLabel: widget.achievementsLoading
                      ? title
                      : countLabel,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              if (showSearch) search,
              Tooltip(
                message: allUnlocked
                    ? strings.clearAllTooltip
                    : strings.markAllTooltip,
                child: OutlinedButton(
                  onPressed:
                      widget.achievementsBusy || widget.achievements.isEmpty
                      ? null
                      : widget.onToggleAllAchievements,
                  child: Text(allUnlocked ? strings.clearAll : strings.markAll),
                ),
              ),
              if (sync != null)
                Tooltip(
                  message: strings.syncTooltip,
                  child: TsundokuButton(
                    variant: ButtonVariant.outline,
                    loading: widget.achievementsSyncing,
                    disabled:
                        widget.achievementsBusy || widget.achievementsLoading,
                    onPressed: sync,
                    child: Text(strings.sync),
                  ),
                ),
              if (widget.achievementsLoading)
                const SizedBox.square(
                  dimension: Workspace.iconSmall,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
            ],
          ),
          const SizedBox(height: 12), // space-y-3
          if (widget.achievementsLoading)
            Wrap(
              spacing: 12, // gap-3
              runSpacing: 12,
              children: [
                for (var i = 0; i < 4; i++)
                  Container(
                    width: 140,
                    height: 56, // h-14
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(8),
                      color: th.bgSurface, // color-field → bg-surface
                    ),
                  ),
              ],
            )
          else if (widget.achievements.isNotEmpty)
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (filtered.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 16), // py-4
                    child: Center(
                      child: Text(
                        strings.noResults,
                        style: TextStyle(
                          fontSize: 12,
                          color: th.textMuted,
                        ), // text-xs
                      ),
                    ),
                  )
                else ...[
                  ConstrainedBox(
                    constraints: const BoxConstraints(
                      maxHeight: 520,
                    ), // max-h-[520px]
                    child: TsundokuSmoothScrollView(
                      child: LayoutBuilder(
                        builder: (context, constraints) {
                          // grid grid-cols-1 gap-2.5 sm:grid-cols-2 lg:grid-cols-3
                          final w = constraints.maxWidth;
                          final int cols = w >= 900 ? 3 : (w >= 540 ? 2 : 1);
                          final cardWidth = (w - (cols - 1) * 10) / cols;
                          return Wrap(
                            spacing: 10, // gap-2.5
                            runSpacing: 10,
                            children: [
                              for (final ach in paged)
                                SizedBox(
                                  width: cardWidth,
                                  child: _AchievementCard(
                                    ach: ach,
                                    isUnlocked: _isUnlocked(ach),
                                    unlockedTooltip: strings.unlockedTooltip,
                                    lockedTooltip: strings.lockedTooltip,
                                    th: th,
                                    onToggle: widget.achievementsBusy
                                        ? null
                                        : () => widget.onToggleAchievement(
                                            ach.name,
                                          ),
                                  ),
                                ),
                            ],
                          );
                        },
                      ),
                    ),
                  ),
                  if (_totalPages > 1)
                    _Pagination(
                      currentPage: _currentPage,
                      totalPages: _totalPages,
                      pages: _paginationPages,
                      summary: strings.pageSummary(
                        page: _currentPage,
                        totalPages: _totalPages,
                        visible: paged.length,
                        total: filtered.length,
                      ),
                      previousLabel: strings.previousPage,
                      nextLabel: strings.nextPage,
                      th: th,
                      onGoToPage: _goToPage,
                    ),
                ],
              ],
            )
          else
            Text(
              sync == null
                  ? strings.notLoaded
                  : widget.achievementsStored
                  ? strings.syncEmpty
                  : strings.syncNotLoaded,
              style: TextStyle(fontSize: 12, color: th.textMuted), // text-xs
            ),
        ],
      ),
    );
  }

  void _updateSearch(String value) => setState(() {
    _searchQuery = value;
    _currentPage = 1;
  });

  Widget _achievementSearch(Translations t, TsundokuTheme th) {
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 256),
      child: TsundokuTextField(
        controller: _searchController,
        onChanged: _updateSearch,
        placeholder: t.detail.gameAchievements.searchPlaceholder,
        prefixIcon: Icon(
          LucideIcons.search,
          size: Workspace.iconSmall,
          color: th.textMuted,
        ),
        suffix: _searchQuery.isNotEmpty
            ? IconButton(
                tooltip: t.settingsModal.sections.clearSearch,
                icon: const Icon(LucideIcons.x),
                iconSize: Workspace.iconSmall,
                color: th.textMuted,
                onPressed: () {
                  _searchController.clear();
                  _updateSearch('');
                },
              )
            : null,
      ),
    );
  }
}

class _AchievementCard extends StatelessWidget {
  final GameAchievementItem ach;
  final bool isUnlocked;
  final String unlockedTooltip;
  final String lockedTooltip;
  final TsundokuTheme th;
  final VoidCallback? onToggle;

  const _AchievementCard({
    required this.ach,
    required this.isUnlocked,
    required this.unlockedTooltip,
    required this.lockedTooltip,
    required this.th,
    required this.onToggle,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: isUnlocked ? unlockedTooltip : lockedTooltip,
      child: InkWell(
        onTap: onToggle,
        child: Container(
          padding: const EdgeInsets.all(10), // p-2.5
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8), // rounded-lg
            border: Border.all(
              color: isUnlocked ? th.success : th.borderSubtle,
            ),
            color: th.bgSurface,
          ),
          child: Row(
            children: [
              SizedBox(
                width: 40, // h-10 w-10
                height: 40,
                child: Stack(
                  children: [
                    if (ach.iconUrl != null && ach.iconUrl!.isNotEmpty)
                      ClipRRect(
                        borderRadius: BorderRadius.circular(Workspace.radius),
                        child: Container(
                          color: Colors.black.withAlpha(102), // bg-black/40
                          child: Opacity(
                            opacity: isUnlocked
                                ? 1.0
                                : 0.6, // grayscale/contrast ⏭️
                            child: TsundokuImage(
                              imageUrl: ach.iconUrl,
                              fit: BoxFit.cover,
                              width: 40,
                              height: 40,
                              errorWidget: const SizedBox.shrink(),
                            ),
                          ),
                        ),
                      )
                    else
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(Workspace.radius),
                          color: isUnlocked
                              ? th.bgActive
                              : th.bgSurface, // panel-line
                        ),
                        child: Icon(
                          LucideIcons.trophy,
                          size: 16,
                          color: isUnlocked ? th.success : th.warning,
                        ),
                      ),
                    if (isUnlocked)
                      Positioned(
                        right: -4, // -right-1
                        bottom: -4,
                        child: Container(
                          width: 16, // h-4 w-4
                          height: 16,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: th.bgSurface,
                          ),
                          child: Icon(
                            LucideIcons.circleCheck,
                            size: Workspace.iconSmall,
                            color: th.success,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 12), // gap-3
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      ach.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12, // text-xs
                        fontWeight: FontWeight.w600, // font-semibold
                        color: isUnlocked ? th.success : th.textPrimary,
                      ),
                    ),
                    if (ach.description != null && ach.description!.isNotEmpty)
                      Text(
                        ach.description!,
                        maxLines: 1, // line-clamp-1
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11, // text-[11px]
                          color: th.textMuted, // text-muted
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
}

class _Pagination extends StatelessWidget {
  final int currentPage;
  final int totalPages;
  final List<Object> pages;
  final String summary;
  final String previousLabel;
  final String nextLabel;
  final TsundokuTheme th;
  final void Function(int page) onGoToPage;

  const _Pagination({
    required this.currentPage,
    required this.totalPages,
    required this.pages,
    required this.summary,
    required this.previousLabel,
    required this.nextLabel,
    required this.th,
    required this.onGoToPage,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(top: 12), // pt-3
      padding: const EdgeInsets.only(top: 12),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: th.borderSubtle)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            summary,
            style: TextStyle(
              fontSize: 12, // text-xs
              color: th.textMuted, // text-muted
            ),
          ),
          const SizedBox(height: Workspace.related), // gap-3 vertical
          Wrap(
            spacing: Workspace.related, // gap-1.5
            runSpacing: Workspace.related,
            children: [
              TextButton(
                onPressed: currentPage == 1
                    ? null
                    : () => onGoToPage(currentPage - 1),
                child: Text(previousLabel),
              ),
              for (final page in pages)
                if (page is int)
                  ChoiceChip(
                    label: Text(page.toString()),
                    selected: currentPage == page,
                    onSelected: (_) => onGoToPage(page),
                  )
                else
                  const Text('...'),
              TextButton(
                onPressed: currentPage == totalPages
                    ? null
                    : () => onGoToPage(currentPage + 1),
                child: Text(nextLabel),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
