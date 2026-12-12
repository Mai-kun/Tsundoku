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
          accent: ProgressAccent.theme,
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
      padding: const EdgeInsets.all(20), // p-5
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12), // rounded-xl
        border: Border.all(color: Colors.white.withAlpha(15)), // /[0.06]
        color: th.bgSurface, // panel-line
        boxShadow: const [
          BoxShadow(
            color: Color(0x0D000000),
            offset: Offset(0, 1),
            blurRadius: 2,
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              final inlineSearch = constraints.maxWidth >= 560;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 8,
                children: [
                  Row(
                    children: [
                      const Icon(
                        LucideIcons.trophy,
                        size: 16,
                        color: Color(0xFFFBBF24),
                      ), // text-amber-400
                      const SizedBox(width: 8), // gap-2
                      Expanded(
                        child: Text.rich(
                          TextSpan(
                            text: title.toUpperCase(),
                            children: [
                              if (!widget.achievementsLoading)
                                TextSpan(
                                  text:
                                      ' · $count${widget.achievementsTruncated ? ' *' : ''}',
                                  style: TextStyle(
                                    color: th.textMuted,
                                    fontWeight: FontWeight.w600,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                            ],
                          ),
                          semanticsLabel: widget.achievementsLoading
                              ? title
                              : countLabel,
                          style: const TextStyle(
                            fontSize: 12, // text-xs
                            fontWeight: FontWeight.w700, // font-bold
                            letterSpacing: 0.6, // tracking-wider
                            color: Color(0xFFCBD5E1), // text-slate-300
                          ),
                        ),
                      ),
                      if (showSearch && inlineSearch) Flexible(child: search),
                      const SizedBox(width: 8), // gap-2
                      _ToggleAllButton(
                        label: allUnlocked ? strings.clearAll : strings.markAll,
                        tooltip: allUnlocked
                            ? strings.clearAllTooltip
                            : strings.markAllTooltip,
                        disabled:
                            widget.achievementsBusy ||
                            widget.achievements.isEmpty,
                        onTap: () => widget.onToggleAllAchievements(),
                      ),
                      if (sync != null) ...[
                        const SizedBox(width: 8),
                        Tooltip(
                          message: strings.syncTooltip,
                          child: TsundokuButton(
                            variant: ButtonVariant.outline,
                            size: ButtonSize.xs,
                            loading: widget.achievementsSyncing,
                            disabled:
                                widget.achievementsBusy ||
                                widget.achievementsLoading,
                            onPressed: sync,
                            child: widget.achievementsSyncing
                                ? Text(strings.sync)
                                : Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(
                                        LucideIcons.refreshCw,
                                        size: 13,
                                      ),
                                      const SizedBox(width: 4),
                                      Text(strings.sync),
                                    ],
                                  ),
                          ),
                        ),
                      ],
                      if (widget.achievementsLoading) ...[
                        const SizedBox(width: 8),
                        SizedBox(
                          width: 12,
                          height: 12,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: th.textMuted,
                          ),
                        ),
                      ],
                    ],
                  ),
                  if (showSearch && !inlineSearch) search,
                ],
              );
            },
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
        height: 30,
        onChanged: _updateSearch,
        placeholder: t.detail.gameAchievements.searchPlaceholder,
        prefixIcon: Icon(LucideIcons.search, size: 14, color: th.textMuted),
        suffix: _searchQuery.isNotEmpty
            ? IconButton(
                tooltip: t.settingsModal.sections.clearSearch,
                constraints: const BoxConstraints.tightFor(
                  width: 24,
                  height: 24,
                ),
                padding: EdgeInsets.zero,
                icon: const Icon(LucideIcons.x),
                iconSize: 14,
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

class _ToggleAllButton extends StatefulWidget {
  final String label;
  final String tooltip;
  final bool disabled;
  final VoidCallback onTap;

  const _ToggleAllButton({
    required this.label,
    required this.tooltip,
    required this.disabled,
    required this.onTap,
  });

  @override
  State<_ToggleAllButton> createState() => _ToggleAllButtonState();
}

class _ToggleAllButtonState extends State<_ToggleAllButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: widget.tooltip,
      child: MouseRegion(
        cursor: widget.disabled
            ? SystemMouseCursors.basic
            : SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          onTap: widget.disabled ? null : widget.onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            curve: Curves.easeOutCubic,
            padding: const EdgeInsets.symmetric(
              horizontal: 10,
              vertical: 4,
            ), // px-2.5 py-1
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(8), // rounded-lg
              border: Border.all(
                color: const Color(0x4DFBBF24),
              ), // border-amber-400/30
              color: _hovered && !widget.disabled
                  ? const Color(0x33FBBF24) // hover:bg-amber-400/20
                  : const Color(0x1AFBBF24), // bg-amber-400/10
            ),
            child: Text(
              widget.label,
              style: TextStyle(
                fontSize: 11, // text-[11px]
                fontWeight: FontWeight.w600, // font-semibold
                color: widget.disabled
                    ? const Color(0xFFFCD34D)
                          .withAlpha(102) // disabled:opacity-40
                    : const Color(0xFFFCD34D), // text-amber-300
              ),
            ),
          ),
        ),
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
      child: GestureDetector(
        onTap: onToggle,
        child: Container(
          padding: const EdgeInsets.all(10), // p-2.5
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8), // rounded-lg
            border: Border.all(
              color: isUnlocked
                  ? const Color(0x6610B981) // border-emerald-500/40
                  : Colors.white.withAlpha(15), // /[0.06]
            ),
            color: isUnlocked
                ? const Color(0xFF13231B) // success-deep
                : th.bgSurface, // color-field → bg-surface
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
                        borderRadius: BorderRadius.circular(6), // rounded-md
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
                          borderRadius: BorderRadius.circular(6),
                          color: isUnlocked
                              ? const Color(0x9905542F) // bg-emerald-950/60
                              : th.bgSurface, // panel-line
                        ),
                        child: Icon(
                          LucideIcons.trophy,
                          size: 16,
                          color: isUnlocked
                              ? const Color(0xFF34D399) // text-emerald-400
                              : const Color(0xFFFBBF24), // text-amber-400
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
                            color: const Color(0xE610B981), // bg-emerald-500/90
                            boxShadow: [
                              BoxShadow(
                                color: const Color(
                                  0xFF13231B,
                                ), // ring-success-deep (lit.)
                                blurRadius: 0,
                                spreadRadius: 1,
                              ),
                            ],
                          ),
                          child: const Icon(
                            LucideIcons.check,
                            size: 10,
                            color: Colors.black,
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
                        color: isUnlocked
                            ? const Color(0xFF6EE7B7) // text-emerald-300
                            : Colors.white,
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
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: Color(0x0FFFFFFF))), // /[0.06]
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
          const SizedBox(height: 6), // gap-3 vertical
          Wrap(
            spacing: 6, // gap-1.5
            runSpacing: 6,
            children: [
              _PageNavButton(
                label: previousLabel,
                icon: LucideIcons.chevronLeft,
                iconFirst: true,
                disabled: currentPage == 1,
                th: th,
                onTap: () => onGoToPage(currentPage - 1),
              ),
              for (final p in pages)
                if (p == '...')
                  Container(
                    width: 36, // w-9
                    height: 36,
                    alignment: Alignment.center,
                    child: const Text(
                      '...',
                      style: TextStyle(
                        fontSize: 12,
                        color: Color(0xFF94A3B8), // text-muted
                      ),
                    ),
                  )
                else
                  _PageNumberButton(
                    page: p as int,
                    active: currentPage == p,
                    th: th,
                    onTap: () => onGoToPage(p),
                  ),
              _PageNavButton(
                label: nextLabel,
                icon: LucideIcons.chevronRight,
                iconFirst: false,
                disabled: currentPage == totalPages,
                th: th,
                onTap: () => onGoToPage(currentPage + 1),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _PageNavButton extends StatefulWidget {
  final String label;
  final IconData icon;
  final bool iconFirst;
  final bool disabled;
  final TsundokuTheme th;
  final VoidCallback onTap;

  const _PageNavButton({
    required this.label,
    required this.icon,
    required this.iconFirst,
    required this.disabled,
    required this.th,
    required this.onTap,
  });

  @override
  State<_PageNavButton> createState() => _PageNavButtonState();
}

class _PageNavButtonState extends State<_PageNavButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.disabled ? null : widget.onTap,
        child: Container(
          height: 36, // h-9
          constraints: const BoxConstraints(minWidth: 80),
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(6), // rounded-md
            border: Border.all(color: Colors.white.withAlpha(26)), // /10
            color: _hovered && !widget.disabled
                ? widget.th.bgHover
                : Colors.transparent,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (widget.iconFirst)
                Icon(
                  widget.icon,
                  size: 14,
                  color: widget.disabled
                      ? Colors.white.withAlpha(102)
                      : const Color(0xFFCBD5E1),
                ),
              const SizedBox(width: 4),
              Text(
                widget.label,
                style: TextStyle(
                  fontSize: 12, // text-xs
                  fontWeight: FontWeight.w500, // font-medium
                  color: widget.disabled
                      ? Colors.white.withAlpha(102) // disabled:opacity-40
                      : _hovered
                      ? Colors
                            .white // hover:text-white
                      : const Color(0xFFCBD5E1), // text-slate-300
                ),
              ),
              if (!widget.iconFirst)
                Icon(
                  widget.icon,
                  size: 14,
                  color: widget.disabled
                      ? Colors.white.withAlpha(102)
                      : const Color(0xFFCBD5E1),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PageNumberButton extends StatefulWidget {
  final int page;
  final bool active;
  final TsundokuTheme th;
  final VoidCallback onTap;

  const _PageNumberButton({
    required this.page,
    required this.active,
    required this.th,
    required this.onTap,
  });

  @override
  State<_PageNumberButton> createState() => _PageNumberButtonState();
}

class _PageNumberButtonState extends State<_PageNumberButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          curve: Curves.easeOutCubic,
          width: 36, // w-9
          height: 36,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(6), // rounded-md
            color: widget.active
                ? widget
                      .th
                      .accentBright // bg-accent-bright
                : _hovered
                ? widget.th.bgHover
                : Colors.transparent,
            border: widget.active
                ? null
                : Border.all(color: Colors.white.withAlpha(26)), // /10
          ),
          child: Text(
            '${widget.page}',
            style: TextStyle(
              fontSize: 12, // text-xs
              fontWeight: widget.active ? FontWeight.w500 : FontWeight.w400,
              color: widget.active
                  ? Colors.white
                  : _hovered
                  ? Colors
                        .white // hover:text-white
                  : const Color(0xFFCBD5E1), // text-slate-300
            ),
          ),
        ),
      ),
    );
  }
}
