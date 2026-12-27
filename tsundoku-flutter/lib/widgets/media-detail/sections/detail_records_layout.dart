import 'package:flutter/rendering.dart' show OverflowBoxFit;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../shared/i18n/index.dart';
import '../../../shared/theme/tsundoku_tokens.dart';
import '../../../shared/utils/ui_settings.dart';
import 'detail_record_panel.dart';

/// Keep separators between records, clear of the panel heading and footer.
class DetailRecordList extends StatelessWidget {
  const DetailRecordList({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = TsundokuTheme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (index, child) in children.indexed) ...[
          if (index > 0)
            Divider(height: Workspace.inset, color: theme.borderSubtle),
          child,
        ],
      ],
    );
  }
}

/// Keep member actions beside the source title so the full width remains
/// available for prose. A narrow split pane can wrap the entire action pair.
class DetailRecordEntry extends StatelessWidget {
  const DetailRecordEntry({
    super.key,
    required this.child,
    required this.editLabel,
    required this.deleteLabel,
    this.memberTitle,
    this.onEdit,
    this.onDelete,
  });

  final Widget child;
  final String? memberTitle;
  final String editLabel;
  final String deleteLabel;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final actions = onEdit == null && onDelete == null
        ? null
        : Wrap(
            spacing: Workspace.tight,
            children: [
              if (onEdit != null)
                DetailRecordIconButton(
                  tooltip: editLabel,
                  icon: LucideIcons.pencil,
                  onPressed: onEdit,
                ),
              if (onDelete != null)
                DetailRecordIconButton(
                  tooltip: deleteLabel,
                  icon: LucideIcons.trash2,
                  onPressed: onDelete,
                ),
            ],
          );
    if (memberTitle case final title?) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: Workspace.tight,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: Workspace.related,
            children: [
              Text(title, style: Theme.of(context).textTheme.titleSmall),
              ?actions,
            ],
          ),
          child,
        ],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: Workspace.related,
      children: [
        Expanded(child: child),
        ?actions,
      ],
    );
  }
}

/// Keeps both editors mounted while the splitter changes their available space.
class DetailRecordsLayout extends ConsumerStatefulWidget {
  const DetailRecordsLayout({
    super.key,
    required this.quotes,
    required this.notes,
  });

  final Widget? quotes;
  final Widget notes;

  @override
  ConsumerState<DetailRecordsLayout> createState() =>
      _DetailRecordsLayoutState();
}

class _DetailRecordsLayoutState extends ConsumerState<DetailRecordsLayout> {
  static const _minPane = 150.0;
  static const _collapsedPane = 82.0;
  static const _gutter = 16.0;

  double? _dragRatio;
  double _lastOpenRatio = 0.5;

  void _saveRatio(double ratio) =>
      ref.read(uiSettingsProvider.notifier).setQuotesNotesRatio(ratio);

  void _resize(double ratio, double width) {
    final next = ratio.clamp(0.0, 1.0);
    final minimumRatio = _minPane / width;
    if (next >= minimumRatio && next <= 1 - minimumRatio) {
      _lastOpenRatio = next;
    }
    setState(() => _dragRatio = next);
  }

  void _commitRatio(double ratio, double width) {
    final minimumRatio = _minPane / width;
    _saveRatio(
      ratio < minimumRatio
          ? 0
          : ratio > 1 - minimumRatio
          ? 1
          : ratio,
    );
  }

  void _finishDrag(double width) {
    final ratio = _dragRatio;
    if (ratio == null) return;
    setState(() => _dragRatio = null);
    _commitRatio(ratio, width);
  }

  void _restore(double width) {
    final minimumRatio = ((_minPane + 1) / width).clamp(0.0, 0.5);
    _saveRatio(_lastOpenRatio.clamp(minimumRatio, 1 - minimumRatio));
  }

  void _resetRatio() {
    final ratio = const UiSettingsState().quotesNotesRatio;
    _lastOpenRatio = ratio;
    _saveRatio(ratio);
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(tProvider);
    final (sideBySide, ratio) = ref.watch(
      uiSettingsProvider.select(
        (s) => (s.quotesNotesSideBySide, s.quotesNotesRatio),
      ),
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth - _gutter;
        final quotes = widget.quotes;
        final split =
            sideBySide &&
            quotes != null &&
            width.isFinite &&
            width >= _minPane * 2;
        final position = _dragRatio ?? ratio;
        final requested = width * position;
        final target = !split
            ? 0.0
            : requested < _minPane
            ? _collapsedPane
            : width - requested < _minPane
            ? width - _collapsedPane
            : requested;
        return TweenAnimationBuilder<double>(
          tween: Tween(end: target),
          duration: !split
              ? Duration.zero
              : TsundokuTheme.of(context).motion(
                  _dragRatio == null ? Workspace.settle : Workspace.quick,
                ),
          curve: Workspace.curve,
          builder: (context, value, _) {
            final left = split ? value.clamp(0.0, width) : 0.0;
            final right = split ? width - left : 0.0;
            final collapsedQuotes = split && left < _minPane;
            final collapsedNotes = split && right < _minPane;
            return Stack(
              children: [
                // Paint through the gutter without reparenting live editors.
                Positioned.fill(
                  child: split
                      ? DecoratedBox(
                          key: const ValueKey('records-surface'),
                          decoration: BoxDecoration(
                            color: TsundokuTheme.of(context).bgSurface,
                            borderRadius: BorderRadius.circular(
                              Workspace.panelRadius,
                            ),
                          ),
                        )
                      : const SizedBox.shrink(),
                ),
                IntrinsicHeight(
                  child: Flex(
                    direction: split ? Axis.horizontal : Axis.vertical,
                    crossAxisAlignment: collapsedQuotes || collapsedNotes
                        ? CrossAxisAlignment.start
                        : CrossAxisAlignment.stretch,
                    children: [
                      if (quotes != null) ...[
                        _RecordPane(
                          key: const ValueKey('quotes-pane'),
                          width: split ? left : null,
                          collapsed: collapsedQuotes,
                          title: t.detail.quotesShort,
                          expandLabel: t.detail.restoreQuotes,
                          icon: LucideIcons.quote,
                          onExpand: () => _restore(width),
                          child: quotes,
                        ),
                        SizedBox(
                          width: split ? _gutter : null,
                          height: split ? null : 16,
                        ),
                      ],
                      _RecordPane(
                        key: const ValueKey('notes-pane'),
                        width: split ? right : null,
                        collapsed: collapsedNotes,
                        title: t.detail.notesShort,
                        expandLabel: t.detail.restoreNotes,
                        icon: LucideIcons.bookOpen,
                        onExpand: () => _restore(width),
                        child: widget.notes,
                      ),
                    ],
                  ),
                ),
                if (split)
                  PositionedDirectional(
                    start: left,
                    top: 0,
                    bottom: 0,
                    width: _gutter,
                    child: _RecordSplitter(
                      label: t.detail.resizeQuotesNotes,
                      onDragStart: () => _resize(left / width, width),
                      onDragUpdate: (delta) => _resize(
                        (_dragRatio ?? position) + delta / width,
                        width,
                      ),
                      onDragEnd: () => _finishDrag(width),
                      onReset: _resetRatio,
                      onNudge: (delta) =>
                          _commitRatio((left + delta) / width, width),
                    ),
                  ),
              ],
            );
          },
        );
      },
    );
  }
}

class _RecordPane extends StatelessWidget {
  const _RecordPane({
    super.key,
    required this.width,
    required this.collapsed,
    required this.title,
    required this.expandLabel,
    required this.icon,
    required this.onExpand,
    required this.child,
  });

  final double? width;
  final bool collapsed;
  final String title;
  final String expandLabel;
  final IconData icon;
  final VoidCallback onExpand;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = TsundokuTheme.of(context);
    return SizedBox(
      width: width,
      child: Stack(
        fit: StackFit.passthrough,
        children: [
          Offstage(
            offstage: collapsed,
            child: ExcludeFocus(
              excluding: collapsed,
              child: OverflowBox(
                fit: OverflowBoxFit.deferToChild,
                minWidth: collapsed ? 320 : null,
                maxWidth: collapsed ? 320 : null,
                child: child,
              ),
            ),
          ),
          if (collapsed)
            Tooltip(
              message: expandLabel,
              child: Material(
                color: theme.bgSurface,
                borderRadius: BorderRadius.circular(Workspace.panelRadius),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  splashFactory: NoSplash.splashFactory,
                  onTap: onExpand,
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 128),
                    padding: const EdgeInsets.all(6),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      mainAxisSize: MainAxisSize.min,
                      spacing: 6,
                      children: [
                        Icon(icon, size: 18, color: theme.textMuted),
                        Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            color: theme.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _RecordSplitter extends StatelessWidget {
  const _RecordSplitter({
    required this.label,
    required this.onDragStart,
    required this.onDragUpdate,
    required this.onDragEnd,
    required this.onReset,
    required this.onNudge,
  });

  final String label;
  final VoidCallback onDragStart;
  final ValueChanged<double> onDragUpdate;
  final VoidCallback onDragEnd;
  final VoidCallback onReset;
  final ValueChanged<double> onNudge;

  @override
  Widget build(BuildContext context) {
    final theme = TsundokuTheme.of(context);
    final direction = Directionality.of(context) == TextDirection.ltr ? 1 : -1;
    return Semantics(
      label: label,
      onIncrease: () => onNudge(24),
      onDecrease: () => onNudge(-24),
      child: MouseRegion(
        cursor: SystemMouseCursors.resizeColumn,
        child: GestureDetector(
          key: const ValueKey('quotes-notes-splitter'),
          behavior: HitTestBehavior.opaque,
          onDoubleTap: onReset,
          onHorizontalDragStart: (_) => onDragStart(),
          onHorizontalDragUpdate: (details) =>
              onDragUpdate(details.delta.dx * direction),
          onHorizontalDragEnd: (_) => onDragEnd(),
          onHorizontalDragCancel: onDragEnd,
          child: Stack(
            alignment: Alignment.center,
            children: [
              VerticalDivider(
                width: Workspace.hairline,
                thickness: Workspace.hairline,
                indent: Workspace.inset,
                endIndent: Workspace.inset,
                color: theme.borderSubtle,
              ),
              Icon(LucideIcons.gripVertical, size: 12, color: theme.textMuted),
            ],
          ),
        ),
      ),
    );
  }
}
