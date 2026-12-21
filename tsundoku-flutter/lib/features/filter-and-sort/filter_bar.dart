/// Library toolbar with grouping, status filters, search, and sort controls. Search is debounced.
library;

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../entities/media/model/media_labels.dart';
import '../../shared/i18n/index.dart';
import '../../shared/search/search_command_field.dart';
import '../../shared/search/search_commands.dart';
import '../../shared/theme/tsundoku_tokens.dart';
import '../../shared/types/enums.dart';
import '../../shared/ui/popover_menu.dart';
import '../../shared/ui/total_badge.dart';
import '../../shared/utils/ui_settings.dart';
import '../../views/category_model.dart' show SortRule, defaultSortPriorities;
import 'sort_priority_popover.dart';

/// The wire values for grouping are status, franchise, and all.
typedef GroupBy = String;

const String groupByStatus = 'status';
const String groupByFranchise = 'franchise';
const String groupByAll = 'all';
const String groupByType = 'type';

IconData groupIcon(String group) {
  switch (group) {
    case groupByStatus:
      return LucideIcons.listChecks;
    case groupByFranchise:
      return LucideIcons.tag;
    case groupByAll:
      return LucideIcons.layoutGrid;
    case groupByType:
      return LucideIcons.layers;
    default:
      return LucideIcons.listChecks;
  }
}

class FilterBar extends ConsumerStatefulWidget {
  final StatusFilter status;
  final List<SortRule> sortPriorities;
  final GroupBy groupBy;
  final String search;
  final Widget? footer;
  final Map<StatusFilter, int> counts;

  /// Unfiltered library count. When available, it replaces the floating count.
  final int? totalCount;

  /// Number of titles matching the current filters.
  final int? shownCount;

  final void Function(StatusFilter status) onStatusChange;
  final void Function(List<SortRule> priorities) onSortPrioritiesChange;
  final void Function(GroupBy groupBy)? onGroupByChange;
  final void Function(String query) onSearchChange;
  final ValueChanged<SearchCommand>? onSearchCommand;
  final VoidCallback? onSearchCommandSettings;

  const FilterBar({
    super.key,
    required this.status,
    this.sortPriorities = defaultSortPriorities,
    this.groupBy = groupByStatus,
    required this.search,
    this.footer,
    this.counts = const {},
    this.totalCount,
    this.shownCount,
    required this.onStatusChange,
    required this.onSortPrioritiesChange,
    this.onGroupByChange,
    required this.onSearchChange,
    this.onSearchCommand,
    this.onSearchCommandSettings,
  });

  @override
  ConsumerState<FilterBar> createState() => _FilterBarState();
}

class _FilterBarState extends ConsumerState<FilterBar> {
  static const List<StatusFilter> _statuses = <StatusFilter>[
    StatusFilter.all(),
    StatusFilter.status(0), // planned
    StatusFilter.status(1), // inProgress
    StatusFilter.status(2), // completed
    StatusFilter.status(3), // onHold
    StatusFilter.status(4), // dropped
  ];

  Timer? _searchDebounce;
  late final _searchController = TextEditingController(
    text: escapeSearchQuery(widget.search),
  );

  @override
  void didUpdateWidget(FilterBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.search != oldWidget.search &&
        widget.search !=
            parseSearchCommand(
              _searchController.text,
              ref.read(searchAliasesProvider),
            ).query) {
      _searchDebounce?.cancel();
      _searchController.text = escapeSearchQuery(widget.search);
    }
  }

  @override
  void dispose() {
    // $effect(() => () => clearTimeout).
    _searchDebounce?.cancel();
    _searchController.dispose();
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

  void _editSearch(SearchCommand command, {bool immediate = false}) {
    if (command.prefix != null && widget.onSearchCommand != null) {
      _searchDebounce?.cancel();
      widget.onSearchCommand!(command);
    } else if (immediate) {
      _searchDebounce?.cancel();
      widget.onSearchChange(command.query);
    } else {
      _debouncedSearch(command.query);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(tProvider);
    final th = TsundokuTheme.of(context);

    final groupOptions = <PopoverOption<String>>[
      PopoverOption(
        value: groupByStatus,
        label: t.grouping.byStatus,
        leading: groupIcon(groupByStatus),
      ),
      PopoverOption(
        value: groupByFranchise,
        label: t.grouping.byFranchise,
        leading: groupIcon(groupByFranchise),
      ),
      PopoverOption(
        value: groupByType,
        label: t.home.groupByType,
        leading: groupIcon(groupByType),
      ),
      PopoverOption(
        value: groupByAll,
        label: t.grouping.all,
        leading: groupIcon(groupByAll),
      ),
    ];

    final statusOptions = <PopoverOption<StatusFilter>>[
      for (final s in _statuses)
        PopoverOption(value: s, label: _labelForStatus(s, t)),
    ];

    final count = widget.counts[widget.status];

    final filters = Wrap(
      spacing: th.gap,
      runSpacing: th.gap,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        TsundokuPopoverMenu<String>(
          id: 'library-group',
          options: groupOptions,
          selected: widget.groupBy,
          onSelect: (value) => widget.onGroupByChange?.call(value),
          label: t.grouping.label,
          placement: PopoverPlacement.bottomStart,
          openOnHover: true,
          closeDelay: 220,
          trigger: (context, ctx) => _FilterTrigger(
            icon: groupIcon(widget.groupBy),
            tooltip: t.grouping.label,
            open: ctx.isOpen,
          ),
        ),
        TsundokuPopoverMenu<StatusFilter>(
          id: 'library-status',
          options: statusOptions,
          selected: widget.status,
          onSelect: widget.onStatusChange,
          label: t.status.label,
          placement: PopoverPlacement.bottomStart,
          openOnHover: true,
          closeDelay: 220,
          trigger: (context, ctx) => _FilterTrigger(
            label: _labelForStatus(widget.status, t),
            count: count,
            tooltip: t.status.label,
            open: ctx.isOpen,
          ),
        ),
        ?widget.footer,
      ],
    );
    final total = widget.totalCount == null
        ? const SizedBox.shrink()
        : TsundokuTotalBadge(
            total: widget.totalCount!,
            shown: widget.shownCount,
          );
    final search = SearchCommandField(
      controller: _searchController,
      placeholder: t.library.searchPlaceholder,
      clearable: true,
      onChanged: _editSearch,
      onCommandDraft: () => _searchDebounce?.cancel(),
      onSubmitted: (command) => _editSearch(command, immediate: true),
      onCommandSettings: widget.onSearchCommandSettings,
    );
    final sort = SortPriorityPopover(
      priorities: widget.sortPriorities,
      onChanged: widget.onSortPrioritiesChange,
    );
    final searchAndSort = LayoutBuilder(
      builder: (context, bounds) {
        // Leave room for the search icons and input beside the sort trigger.
        if (bounds.maxWidth < 440 ||
            MediaQuery.textScalerOf(context).scale(14) > 18) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              search,
              const SizedBox(height: 8),
              Align(alignment: Alignment.centerRight, child: sort),
            ],
          );
        }
        return Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            Flexible(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 220),
                child: search,
              ),
            ),
            const SizedBox(width: 8),
            sort,
          ],
        );
      },
    );
    // Home supplies the outer keyline. Avoid a field-like panel around fields.
    return Padding(
      padding: EdgeInsets.symmetric(vertical: th.gap),
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (constraints.maxWidth >= 660) {
            return Row(
              children: [
                Expanded(child: filters),
                total,
                Expanded(child: searchAndSort),
              ],
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                runSpacing: th.gap,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [filters, total],
              ),
              const SizedBox(height: 8),
              searchAndSort,
            ],
          );
        },
      ),
    );
  }
}

/// PopoverMenu owns focus and activation. Both triggers use one visual contract.
class _FilterTrigger extends StatelessWidget {
  final String tooltip;
  final IconData? icon;
  final String? label;
  final int? count;
  final bool open;

  const _FilterTrigger({
    this.icon,
    this.label,
    this.count,
    required this.open,
    required this.tooltip,
  });

  @override
  Widget build(BuildContext context) {
    final th = TsundokuTheme.of(context);
    final target = th.target(context);
    final content = IgnorePointer(
      child: Container(
        constraints: BoxConstraints(minHeight: target, minWidth: target),
        decoration: BoxDecoration(
          color: open ? th.roles.selected : th.bgElevated,
          border: Border.all(color: open ? th.roles.ring : th.borderStrong),
          borderRadius: BorderRadius.circular(Workspace.radius),
        ),
        child: icon != null
            ? Icon(icon, size: Workspace.iconSmall, color: th.textPrimary)
            : Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: Workspace.field,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: Workspace.related,
                  children: [
                    Flexible(
                      child: Text(
                        label!,
                        style: Theme.of(context).textTheme.labelLarge,
                      ),
                    ),
                    if (count != null)
                      Text(
                        '$count',
                        style: Theme.of(context).textTheme.labelMedium
                            ?.copyWith(
                              color: th.textMuted,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                      ),
                    AnimatedRotation(
                      turns: open ? .5 : 0,
                      duration: th.motion(Workspace.quick),
                      curve: Workspace.curve,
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
    );
    return open ? content : Tooltip(message: tooltip, child: content);
  }
}
