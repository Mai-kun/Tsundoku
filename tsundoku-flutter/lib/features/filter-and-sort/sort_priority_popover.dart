import 'dart:async';

import 'package:collection/collection.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../shared/i18n/index.dart';
import '../../entities/media/model/media_labels.dart';
import '../../shared/theme/tsundoku_theme.dart';
import '../../shared/theme/tsundoku_tokens.dart';
import '../../shared/types/enums.dart';
import '../../shared/ui/popover_menu.dart';
import '../../shared/ui/segmented_control.dart';
import '../../shared/ui/tsundoku_scroll.dart';
import '../../shared/utils/ui_settings.dart';
import '../../views/category_model.dart';

const double _popoverEdge = 8;
const double _popoverGap = 8;

/// Toolbar control for reordering sort fields and selecting their directions.
class SortPriorityPopover extends ConsumerStatefulWidget {
  final List<SortRule> priorities;
  final ValueChanged<List<SortRule>> onChanged;

  const SortPriorityPopover({
    super.key,
    required this.priorities,
    required this.onChanged,
  });

  @override
  ConsumerState<SortPriorityPopover> createState() =>
      _SortPriorityPopoverState();
}

class _SortPriorityPopoverState extends ConsumerState<SortPriorityPopover>
    with SingleTickerProviderStateMixin {
  final OverlayPortalController _portalController = OverlayPortalController();
  final GlobalKey _triggerKey = GlobalKey();
  late final AnimationController _animController;
  late final Animation<double> _fadeAnim;
  late final Animation<double> _scaleAnim;
  Rect? _lastKnownTriggerRect;
  bool _isOpen = false;

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(
      vsync: this,
      duration: TsundokuPalette.durationPopover,
    );
    _fadeAnim = CurvedAnimation(
      parent: _animController,
      curve: Curves.easeOutCubic,
    );
    _scaleAnim = Tween<double>(begin: 0.96, end: 1.0).animate(_fadeAnim);
  }

  @override
  void dispose() {
    PopoverCoordinator.instance.unregister(_hide);
    _animController.dispose();
    super.dispose();
  }

  void _toggle() => _isOpen ? _hide() : _show();

  void _show() {
    PopoverCoordinator.instance.registerOpen(context, _hide);
    setState(() => _isOpen = true);
    _portalController.show();
    _animController.duration = TsundokuTheme.of(context)
        .motion(Workspace.quick);
    _animController.forward(from: 0.0);
  }

  void _hide() {
    PopoverCoordinator.instance.unregister(_hide);
    if (!mounted) return;
    if (_isOpen || _portalController.isShowing) {
      _animController.reset();
      setState(() => _isOpen = false);
      if (_portalController.isShowing) _portalController.hide();
    }
  }

  Rect? _triggerRect() {
    final box = _triggerKey.currentContext?.findRenderObject() as RenderBox?;
    if (box != null && box.hasSize && box.attached) {
      final rect = box.localToGlobal(Offset.zero) & box.size;
      _lastKnownTriggerRect = rect;
      return rect;
    }
    return _lastKnownTriggerRect;
  }

  String _triggerLabel(Translations t) {
    final active = widget.priorities.where((r) => r.enabled).toList();
    if (active.isEmpty) return t.sort.label;
    final first = shortCriterionLabel(active.first.criterion, t);
    if (active.length == 1) return first;
    return '$first · +${active.length - 1}';
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(tProvider);
    final th = TsundokuTheme.of(context);
    final label = _triggerLabel(t);

    return OverlayPortal(
      controller: _portalController,
      overlayChildBuilder: (_) => _buildOverlay(context, t, th),
      child: TapRegion(
        groupId: 'library-sort-priority',
        child: KeyedSubtree(
          key: _triggerKey,
          child: Semantics(
            expanded: _isOpen,
            child: OutlinedButton.icon(
              onPressed: _toggle,
              icon: Icon(
                LucideIcons.arrowUpDown,
                size: Workspace.iconSmall,
                color: _isOpen ? th.roles.link : th.textMuted,
              ),
              label: Tooltip(
                message: t.sort.priorityTitle,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 180),
                  child: Text(
                    label,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildOverlay(BuildContext context, Translations t, TsundokuTheme th) {
    final triggerRect = _triggerRect();
    final slideAnim = Tween<Offset>(
      begin: const Offset(0, -0.03),
      end: Offset.zero,
    ).animate(_fadeAnim);

    return TapRegion(
      groupId: 'library-sort-priority',
      onTapOutside: (_) => _hide(),
      child: CustomSingleChildLayout(
        delegate: _SortPopoverLayoutDelegate(triggerRect: triggerRect),
        child: FadeTransition(
          opacity: _fadeAnim,
          child: SlideTransition(
            position: slideAnim,
            child: ScaleTransition(
              scale: _scaleAnim,
              alignment: Alignment.topRight,
              child: TsundokuScrollBarrier(
                child: _SortPopoverPanel(
                  priorities: widget.priorities,
                  onChanged: widget.onChanged,
                  t: t,
                  th: th,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SortPopoverPanel extends ConsumerStatefulWidget {
  final List<SortRule> priorities;
  final ValueChanged<List<SortRule>> onChanged;
  final Translations t;
  final TsundokuTheme th;

  const _SortPopoverPanel({
    required this.priorities,
    required this.onChanged,
    required this.t,
    required this.th,
  });

  @override
  ConsumerState<_SortPopoverPanel> createState() => _SortPopoverPanelState();
}

class _SortPopoverPanelState extends ConsumerState<_SortPopoverPanel> {
  bool _showStatuses = false;
  List<SortRule> get priorities => widget.priorities;
  ValueChanged<List<SortRule>> get onChanged => widget.onChanged;

  bool get _isDefault {
    if (priorities.length != defaultSortPriorities.length) return false;
    for (var i = 0; i < priorities.length; i++) {
      if (priorities[i] != defaultSortPriorities[i]) return false;
    }
    return true;
  }

  void _handleReorder(int oldIndex, int newIndex) {
    final next = List<SortRule>.of(priorities);
    final moved = next.removeAt(oldIndex);
    next.insert(newIndex, moved);
    onChanged(next);
  }

  void _toggleEnabled(int index) {
    final next = List<SortRule>.of(priorities);
    next[index] = next[index].copyWith(enabled: !next[index].enabled);
    onChanged(next);
  }

  void _toggleDirection(int index) {
    final next = List<SortRule>.of(priorities);
    final current = next[index].direction;
    next[index] = next[index].copyWith(
      direction: current == SortOrder.desc ? SortOrder.asc : SortOrder.desc,
    );
    onChanged(next);
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.t;
    final th = widget.th;
    final order = ref.watch(
      uiSettingsProvider.select((s) => s.statusGroupOrder),
    );
    final settings = ref.read(uiSettingsProvider.notifier);
    var activeRank = 0;
    final ranks = <int?>[
      for (final rule in priorities) rule.enabled ? ++activeRank : null,
    ];

    return Material(
      color: th.bgOverlay,
      elevation: 4,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Workspace.panelRadius),
        side: BorderSide(color: th.borderStrong),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minWidth: 340, maxWidth: 430),
        child: Padding(
          padding: const EdgeInsets.all(Workspace.field),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _SortPopoverHeader(
                title: t.sort.priorityTitle,
                resetLabel: t.sort.reset,
                canReset: _showStatuses
                    ? !const ListEquality<MediaStatus>().equals(
                        order,
                        defaultStatusGroupOrder,
                      )
                    : !_isDefault,
                onReset: () {
                  if (_showStatuses) {
                    unawaited(
                      settings.setStatusGroupOrder(defaultStatusGroupOrder),
                    );
                  } else {
                    onChanged(defaultSortPriorities);
                  }
                },
                th: th,
              ),
              const SizedBox(height: Workspace.field),
              TsundokuSegmentedControl<bool>(
                adaptive: true,
                expand: true,
                equalWidth: true,
                options: [
                  SegmentedOption(value: false, label: t.sort.titlesTab),
                  SegmentedOption(value: true, label: t.sort.statusGroupsOrder),
                ],
                value: _showStatuses,
                onChanged: (value) => setState(() => _showStatuses = value),
              ),
              const SizedBox(height: Workspace.field),
              Flexible(
                child: ReorderableListView.builder(
                  key: ValueKey(_showStatuses),
                  shrinkWrap: true,
                  primary: false,
                  buildDefaultDragHandles: false,
                  itemCount: _showStatuses ? order.length : priorities.length,
                  onReorderItem: (oldIndex, newIndex) {
                    if (_showStatuses) {
                      final next = List<MediaStatus>.of(order);
                      final moved = next.removeAt(oldIndex);
                      next.insert(newIndex, moved);
                      unawaited(settings.setStatusGroupOrder(next));
                    } else {
                      _handleReorder(oldIndex, newIndex);
                    }
                  },
                  proxyDecorator: (child, index, animation) => Material(
                    color: th.bgElevated,
                    elevation: 4,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(
                        TsundokuPalette.radiusField,
                      ),
                      side: BorderSide(color: th.accent),
                    ),
                    child: child,
                  ),
                  itemBuilder: (context, index) => _showStatuses
                      ? ReorderableDragStartListener(
                          key: ValueKey(order[index]),
                          index: index,
                          child: MouseRegion(
                            cursor: SystemMouseCursors.grab,
                            child: ConstrainedBox(
                              constraints: BoxConstraints(
                                minHeight: th.target(context),
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    LucideIcons.gripVertical,
                                    size: 16,
                                    color: th.textMuted,
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Text(
                                      statusLabel(order[index], t),
                                      style: TextStyle(
                                        fontFamily: 'Inter',
                                        color: th.textPrimary,
                                        fontFeatures: const [
                                          FontFeature.tabularFigures(),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        )
                      : _SortPriorityRow(
                          key: ValueKey<SortCriterion>(
                            priorities[index].criterion,
                          ),
                          index: index,
                          rule: priorities[index],
                          activeRank: ranks[index],
                          onToggleEnabled: () => _toggleEnabled(index),
                          onToggleDirection: () => _toggleDirection(index),
                          t: t,
                          th: th,
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SortPopoverHeader extends StatelessWidget {
  final String title;
  final String resetLabel;
  final bool canReset;
  final VoidCallback onReset;
  final TsundokuTheme th;

  const _SortPopoverHeader({
    required this.title,
    required this.resetLabel,
    required this.canReset,
    required this.onReset,
    required this.th,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: Theme.of(context).textTheme.titleSmall
                ?.copyWith(color: th.textPrimary),
          ),
        ),
        const SizedBox(width: Workspace.related),
        Flexible(
          child: TextButton.icon(
            onPressed: canReset ? onReset : null,
            icon: const Icon(LucideIcons.rotateCcw, size: Workspace.iconSmall),
            label: Text(resetLabel),
          ),
        ),
      ],
    );
  }
}

class _SortPriorityRow extends StatelessWidget {
  final int index;
  final SortRule rule;
  final int? activeRank;
  final VoidCallback onToggleEnabled;
  final VoidCallback onToggleDirection;
  final Translations t;
  final TsundokuTheme th;

  const _SortPriorityRow({
    super.key,
    required this.index,
    required this.rule,
    required this.activeRank,
    required this.onToggleEnabled,
    required this.onToggleDirection,
    required this.t,
    required this.th,
  });

  @override
  Widget build(BuildContext context) {
    final label = criterionLabel(rule.criterion, t);
    final isDesc = rule.direction == SortOrder.desc;

    final direction = isDesc ? t.sort.descending : t.sort.ascending;
    final compact =
        MediaQuery.sizeOf(context).width < 480 ||
        MediaQuery.textScalerOf(context).scale(14) > 18;
    return Padding(
      padding: const EdgeInsets.only(bottom: Workspace.tight),
      child: Row(
        children: [
          ReorderableDragStartListener(
            index: index,
            child: MouseRegion(
              cursor: SystemMouseCursors.grab,
              child: SizedBox.square(
                dimension: th.target(context),
                child: Icon(
                  LucideIcons.gripVertical,
                  size: Workspace.iconSmall,
                  color: th.textMuted,
                ),
              ),
            ),
          ),
          Text(
            activeRank != null ? '$activeRank' : '—',
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
              color: rule.enabled ? th.roles.link : th.textMuted,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          Expanded(
            child: CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              value: rule.enabled,
              onChanged: (_) => onToggleEnabled(),
              controlAffinity: ListTileControlAffinity.leading,
              title: Text(
                label,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: rule.enabled ? th.textPrimary : th.textMuted,
                ),
              ),
            ),
          ),
          if (compact)
            IconButton(
              tooltip: direction,
              onPressed: onToggleDirection,
              icon: Icon(
                isDesc ? LucideIcons.arrowDown : LucideIcons.arrowUp,
                size: Workspace.iconSmall,
              ),
            )
          else
            TextButton.icon(
              onPressed: onToggleDirection,
              icon: Icon(
                isDesc ? LucideIcons.arrowDown : LucideIcons.arrowUp,
                size: Workspace.iconSmall,
              ),
              label: Text(direction),
            ),
        ],
      ),
    );
  }
}

String criterionLabel(SortCriterion criterion, Translations t) =>
    switch (criterion) {
      SortCriterion.completedAt => t.sort.criteria.completedAt,
      SortCriterion.activityDate => t.franchiseNavigation.activityDate,
      SortCriterion.title => t.sort.criteria.title,
      SortCriterion.userRating => t.sort.criteria.userRating,
      SortCriterion.releaseYear => t.sort.criteria.releaseYear,
      SortCriterion.createdAt => t.sort.criteria.createdAt,
      SortCriterion.progress => t.sort.criteria.progress,
    };

String shortCriterionLabel(SortCriterion criterion, Translations t) =>
    switch (criterion) {
      SortCriterion.completedAt => t.sort.shortCriteria.completedAt,
      SortCriterion.activityDate => t.franchiseNavigation.activityDate,
      SortCriterion.title => t.sort.shortCriteria.title,
      SortCriterion.userRating => t.sort.shortCriteria.userRating,
      SortCriterion.releaseYear => t.sort.shortCriteria.releaseYear,
      SortCriterion.createdAt => t.sort.shortCriteria.createdAt,
      SortCriterion.progress => t.sort.shortCriteria.progress,
    };

class _SortPopoverLayoutDelegate extends SingleChildLayoutDelegate {
  final Rect? triggerRect;

  const _SortPopoverLayoutDelegate({required this.triggerRect});

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) {
    final maxW = (constraints.maxWidth - 2 * _popoverEdge).clamp(
      0.0,
      constraints.maxWidth,
    );
    final maxH = (constraints.maxHeight - 2 * _popoverEdge).clamp(
      0.0,
      constraints.maxHeight,
    );
    return BoxConstraints(maxWidth: maxW, maxHeight: maxH);
  }

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    final width = childSize.width;
    final height = childSize.height;

    if (triggerRect == null ||
        (triggerRect!.width == 0 && triggerRect!.height == 0)) {
      return Offset(
        ((size.width - width) / 2).clamp(
          _popoverEdge,
          (size.width - width - _popoverEdge).clamp(
            _popoverEdge,
            double.infinity,
          ),
        ),
        (56.0 + _popoverGap).clamp(
          _popoverEdge,
          (size.height - height - _popoverEdge).clamp(
            _popoverEdge,
            double.infinity,
          ),
        ),
      );
    }

    final rect = triggerRect!;
    final left = (rect.right - width).clamp(
      _popoverEdge,
      (size.width - width - _popoverEdge).clamp(_popoverEdge, double.infinity),
    );
    var top = rect.bottom + _popoverGap;
    if (top + height > size.height - _popoverEdge &&
        rect.top - height - _popoverGap > _popoverEdge) {
      top = rect.top - height - _popoverGap;
    } else if (top + height > size.height - _popoverEdge) {
      top = size.height - height - _popoverEdge;
    }
    top = top.clamp(
      _popoverEdge,
      (size.height - height - _popoverEdge).clamp(
        _popoverEdge,
        double.infinity,
      ),
    );
    return Offset(left, top);
  }

  @override
  bool shouldRelayout(_SortPopoverLayoutDelegate oldDelegate) =>
      triggerRect != oldDelegate.triggerRect;
}
