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
  final List<Widget> tools;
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
    this.tools = const [],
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
    final gap = th.target(context) < Workspace.touch
        ? th.gap - Workspace.tight
        : th.gap;

    final filters = Wrap(
      spacing: gap,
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
          trigger: (context, ctx) => FilterTrigger(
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
          label: '${t.status.label}, ${_labelForStatus(widget.status, t)}',
          placement: PopoverPlacement.bottomStart,
          openOnHover: true,
          closeDelay: 220,
          trigger: (context, ctx) => FilterTrigger(
            label: _labelForStatus(widget.status, t),
            count: count,
            tooltip: t.status.label,
            open: ctx.isOpen,
          ),
        ),
        ...widget.tools,
        if (widget.totalCount case final total?)
          TsundokuTotalBadge(total: total, shown: widget.shownCount),
      ],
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
    // Home supplies the outer keyline. Avoid a field-like panel around fields.
    return LayoutBuilder(
      builder: (context, constraints) {
        // Reserve space for the command field and longest sort action.
        // Keep the search element mounted across window width changes.
        const pairWidth = 512.0;
        final scaled = MediaQuery.textScalerOf(context).scale(14) > 18;
        final inline = constraints.maxWidth >= Workspace.desktop && !scaled;
        final stack = constraints.maxWidth < pairWidth || scaled;
        return Flex(
          direction: inline ? Axis.horizontal : Axis.vertical,
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: inline
              ? CrossAxisAlignment.center
              : CrossAxisAlignment.stretch,
          spacing: th.gap,
          children: [
            ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: inline
                    ? constraints.maxWidth - pairWidth - th.gap
                    : constraints.maxWidth,
              ),
              child: filters,
            ),
            Flexible(
              child: Flex(
                direction: stack ? Axis.vertical : Axis.horizontal,
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: stack
                    ? CrossAxisAlignment.stretch
                    : CrossAxisAlignment.center,
                spacing: gap,
                children: [
                  Flexible(
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: stack ? constraints.maxWidth : 288,
                      ),
                      child: search,
                    ),
                  ),
                  // Reserve search space only when both controls share a row.
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: stack ? constraints.maxWidth : pairWidth / 2,
                    ),
                    child: sort,
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

/// Group, status and time filters share a surface. The enclosing
/// TsundokuPopoverMenu owns semantics, focus and activation.
class FilterTrigger extends StatelessWidget {
  final String tooltip;
  final IconData? icon;
  final String? label;
  final int? count;
  final bool open;

  const FilterTrigger({
    super.key,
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
          color: open ? th.roles.selected : th.bgCard,
          borderRadius: BorderRadius.circular(Workspace.radius),
        ),
        child: label == null
            ? Icon(icon, size: Workspace.icon, color: th.textPrimary)
            : Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: Workspace.field,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: Workspace.related,
                  children: [
                    if (icon != null)
                      Icon(icon, size: Workspace.icon, color: th.textPrimary),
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
