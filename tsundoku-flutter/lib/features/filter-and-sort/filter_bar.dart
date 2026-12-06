/// 1:1 port of `mediatracker-ui/src/features/filter-and-sort/FilterBar.svelte`.
///
/// Тулбар фильтров библиотеки: группировка (status/franchise/all — иконки),
/// статус-селектор с бейджем-счётчиком, центрированный TotalBadge, поиск с
/// дебаунсом 300ms, селектор сортировки (newest/oldest/rating/title — иконки).
/// Иконки опций — PopoverOption.leading (renderOption-аналог).
///
/// `LibrarySort` — typedef String из category_model.dart (1-в-1 с TS-union,
/// решение #2); `GroupBy` — такой же строковый union отсюда.
library;

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../entities/media/model/media_labels.dart';
import '../../shared/i18n/index.dart';
import '../../shared/theme/tsundoku_tokens.dart';
import '../../shared/types/enums.dart';
import '../../shared/ui/badge.dart';
import '../../shared/ui/popover_menu.dart';
import '../../shared/ui/text_field.dart';
import '../../shared/ui/total_badge.dart';
import '../../views/category_model.dart' show SortRule, defaultSortPriorities;
import 'sort_priority_popover.dart';

/// TS-union `GroupBy = "status" | "franchise" | "all"` — открытый строковый
/// union (конвенция решения #2).
typedef GroupBy = String;

const String groupByStatus = 'status';
const String groupByFranchise = 'franchise';
const String groupByAll = 'all';

/// SORT_ICONS/GROUP_ICONS (script module) — 1-в-1.
IconData groupIcon(String group) {
  switch (group) {
    case groupByStatus:
      return LucideIcons.listChecks;
    case groupByFranchise:
      return LucideIcons.tag;
    case groupByAll:
      return LucideIcons.layoutGrid;
    default:
      return LucideIcons.listChecks;
  }
}

class FilterBar extends ConsumerStatefulWidget {
  final StatusFilter status;
  final List<SortRule> sortPriorities;
  final GroupBy groupBy;
  final String search;
  final Map<StatusFilter, int> counts;

  /// Полный total из БД; когда показан — центрирует TotalBadge вместо
  /// плавающего счётчика.
  final int? totalCount;

  /// Сколько из total показывают текущие фильтры.
  final int? shownCount;

  final void Function(StatusFilter status) onStatusChange;
  final void Function(List<SortRule> priorities) onSortPrioritiesChange;
  final void Function(GroupBy groupBy)? onGroupByChange;
  final void Function(String query) onSearchChange;

  const FilterBar({
    super.key,
    required this.status,
    this.sortPriorities = defaultSortPriorities,
    this.groupBy = groupByStatus,
    required this.search,
    this.counts = const {},
    this.totalCount,
    this.shownCount,
    required this.onStatusChange,
    required this.onSortPrioritiesChange,
    this.onGroupByChange,
    required this.onSearchChange,
  });

  @override
  ConsumerState<FilterBar> createState() => _FilterBarState();
}

class _FilterBarState extends ConsumerState<FilterBar> {
  /// Список статусов 1-в-1 с Svelte (all + 5 медиа-статусов).
  static const List<StatusFilter> _statuses = <StatusFilter>[
    StatusFilter.all(),
    StatusFilter.status(0), // planned
    StatusFilter.status(1), // inProgress
    StatusFilter.status(2), // completed
    StatusFilter.status(3), // onHold
    StatusFilter.status(4), // dropped
  ];

  Timer? _searchDebounce;

  @override
  void dispose() {
    // $effect(() => () => clearTimeout).
    _searchDebounce?.cancel();
    super.dispose();
  }

  String _labelForStatus(StatusFilter value, Translations t) {
    if (value.isAll) return t.status.all;
    return statusLabel(MediaStatus.tryValue(value.status!)!, t);
  }

  void _debouncedSearch(String value) {
    _searchDebounce?.cancel();
    if (value.trim().isEmpty) {
      widget.onSearchChange(value);
      return;
    }
    _searchDebounce = Timer(const Duration(milliseconds: 220), () {
      widget.onSearchChange(value);
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(tProvider);
    final th = TsundokuTheme.of(context);

    final groupOptions = <PopoverOption<String>>[
      PopoverOption(
          value: groupByStatus,
          label: t.grouping.byStatus,
          leading: groupIcon(groupByStatus)),
      PopoverOption(
          value: groupByFranchise,
          label: t.grouping.byFranchise,
          leading: groupIcon(groupByFranchise)),
      PopoverOption(
          value: groupByAll,
          label: t.grouping.all,
          leading: groupIcon(groupByAll)),
    ];

    final statusOptions = <PopoverOption<StatusFilter>>[
      for (final s in _statuses) PopoverOption(value: s, label: _labelForStatus(s, t)),
    ];

    final count = widget.counts[widget.status];

    final pad = MediaQuery.sizeOf(context).width >= 640 ? 14.0 : 12.0;

    return Container(
      padding: EdgeInsets.all(pad),
      decoration: BoxDecoration(
        color: th.bgSurface, // #12151c
        borderRadius: BorderRadius.circular(8), // rounded-lg = 8px
        border: Border.all(color: th.borderSubtle),
      ),
      child: Row(
        children: [
          // Левый кластер: [иконка настроек] -> [группировка] -> [статус]
          Expanded(
            child: Row(
              children: [
                Icon(
                  LucideIcons.slidersHorizontal, // SlidersHorizontal size={16}
                  size: 16,
                  color: th.textMuted, // text-muted
                ),
                const SizedBox(width: 8), // gap-2
                // Группировка: icon-only, openOnHover, closeDelay 220.
                TsundokuPopoverMenu<String>(
                  id: 'library-group',
                  options: groupOptions,
                  selected: widget.groupBy,
                  onSelect: (value) => widget.onGroupByChange?.call(value),
                  label: t.grouping.label,
                  placement: PopoverPlacement.bottomStart,
                  openOnHover: true,
                  closeDelay: 220,
                  trigger: (context, ctx) => _IconButtonTrigger(
                    tooltip: t.grouping.label,
                    icon: groupIcon(widget.groupBy),
                    th: th,
                    showTooltip: !ctx.isOpen,
                  ),
                ),
                const SizedBox(width: 8), // gap-2
                // Статус: лейбл + счётчик-бейдж + ChevronDown.
                TsundokuPopoverMenu<StatusFilter>(
                  id: 'library-status',
                  options: statusOptions,
                  selected: widget.status,
                  onSelect: (value) => widget.onStatusChange(value),
                  label: t.status.label,
                  placement: PopoverPlacement.bottomStart,
                  openOnHover: true,
                  closeDelay: 220,
                  trigger: (context, ctx) => _StatusTrigger(
                    label: _labelForStatus(widget.status, t),
                    count: count,
                    th: th,
                    showTooltip: !ctx.isOpen,
                  ),
                ),
              ],
            ),
          ),
          // Центрированный счётчик (TotalBadge строго по геометрическому центру тулбара).
          if (widget.totalCount != null)
            TsundokuTotalBadge(
              total: widget.totalCount!,
              shown: widget.shownCount,
            )
          else
            const SizedBox.shrink(),
          // Правый кластер: [Поиск тайтлов 240px] + [сортировка].
          Expanded(
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                Flexible(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 220),
                    child: _SearchField(
                      initial: widget.search,
                      hint: t.header.searchButton,
                      th: th,
                      onChanged: _debouncedSearch,
                    ),
                  ),
                ),
                const SizedBox(width: 8), // gap-2
                SortPriorityPopover(
                  priorities: widget.sortPriorities,
                  onChanged: widget.onSortPrioritiesChange,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// icon-only lg-кнопка (secondary, 40px).
class _IconButtonTrigger extends StatelessWidget {
  final String tooltip;
  final IconData icon;
  final TsundokuTheme th;
  final bool showTooltip;

  const _IconButtonTrigger({
    required this.tooltip,
    required this.icon,
    required this.th,
    this.showTooltip = true,
  });

  @override
  Widget build(BuildContext context) {
    // Кнопка — визуал: тап должен уходить в GestureDetector поповера —
    // IgnorePointer исключает кнопку из арены жестов (🐛 #6).
    final body = IgnorePointer(
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        curve: Curves.easeOutCubic,
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          color: !showTooltip ? th.bgHover : th.bgElevated,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
              color: !showTooltip
                  ? th.accent.withAlpha(102)
                  : Colors.white.withAlpha(26)), // white/10
        ),
        child: Icon(icon, size: 16, color: !showTooltip ? th.textPrimary : th.textMuted),
      ),
    );
    if (showTooltip && tooltip.isNotEmpty) {
      return Tooltip(
        message: tooltip,
        child: body,
      );
    }
    return body;
  }
}

/// Статус-триггер: label truncate + Badge-счётчик + ChevronDown.
class _StatusTrigger extends StatelessWidget {
  final String label;
  final int? count;
  final TsundokuTheme th;
  final bool showTooltip;

  const _StatusTrigger({
    required this.label,
    required this.count,
    required this.th,
    this.showTooltip = true,
  });

  @override
  Widget build(BuildContext context) {
    final open = !showTooltip;
    final body = IgnorePointer(
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        curve: Curves.easeOutCubic,
        height: 36,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: open ? th.bgHover : th.bgElevated,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
              color: open ? th.accent.withAlpha(102) : Colors.white.withAlpha(26)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: th.textPrimary,
              ),
            ),
            if (count != null) ...[
              const SizedBox(width: 6),
              TsundokuBadge(
                tone: BadgeTone.neutral,
                size: BadgeSize.xs,
                borderRadius: 9999, // rounded-full
                child: Text('$count'),
              ),
            ],
            const SizedBox(width: 6),
            AnimatedRotation(
              turns: open ? 0.5 : 0.0,
              duration: const Duration(milliseconds: 140),
              curve: Curves.easeOutCubic,
              child: Icon(
                LucideIcons.chevronDown,
                size: 14,
                color: open ? th.textPrimary : th.textMuted,
              ),
            ),
          ],
        ),
      ),
    );
    if (showTooltip && label.isNotEmpty) {
      return Tooltip(
        message: label,
        child: body,
      );
    }
    return body;
  }
}

/// Поле поиска: bg-field border-white/10 rounded-lg h-10 pl-9, Search 18px
/// внутри рамки слева, кнопка мгновенной очистки при непустом вводе.
class _SearchField extends StatefulWidget {
  final String initial;
  final String hint;
  final TsundokuTheme th;
  final void Function(String value) onChanged;

  const _SearchField({
    required this.initial,
    required this.hint,
    required this.th,
    required this.onChanged,
  });

  @override
  State<_SearchField> createState() => _SearchFieldState();
}

class _SearchFieldState extends State<_SearchField> {
  late final TextEditingController _controller =
      TextEditingController(text: widget.initial);

  @override
  void didUpdateWidget(_SearchField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initial != oldWidget.initial &&
        widget.initial != _controller.text) {
      _controller.text = widget.initial;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final th = widget.th;
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: _controller,
      builder: (context, val, _) => TsundokuTextField(
        controller: _controller,
        height: 36,
        onChanged: widget.onChanged,
        placeholder: widget.hint,
        prefixIcon: Icon(
          LucideIcons.search,
          size: 16,
          color: th.textMuted,
        ),
        suffix: val.text.isEmpty
            ? null
            : MouseRegion(
                cursor: SystemMouseCursors.click,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    _controller.clear();
                    widget.onChanged('');
                  },
                  child: Padding(
                    padding: const EdgeInsets.all(2),
                    child: Icon(
                      LucideIcons.x,
                      size: 14,
                      color: th.textMuted,
                    ),
                  ),
                ),
              ),
      ),
    );
  }
}
