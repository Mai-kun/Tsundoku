import 'dart:math' as math;

import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../shared/i18n/index.dart';
import '../../shared/theme/tsundoku_tokens.dart';
import '../../shared/ui/button.dart';
import '../../shared/ui/panel.dart';
import '../../shared/ui/tsundoku_scroll.dart';

class DetailSynopsisPanel extends StatelessWidget {
  const DetailSynopsisPanel({
    super.key,
    required this.header,
    required this.body,
    this.spacing = 8,
  });

  final Widget header;
  final Widget body;
  final double spacing;

  @override
  Widget build(BuildContext context) => TsundokuPanel(
    // Fill the aligned desktop row while allowing a shrinking body to clip.
    child: Align(
      alignment: Alignment.topCenter,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: spacing,
        children: [
          header,
          Flexible(child: body),
        ],
      ),
    ),
  );
}

/// Keeps expansion and scrolling inside the existing synopsis card.
class DetailSynopsisBody extends StatefulWidget {
  const DetailSynopsisBody({
    super.key,
    required this.t,
    required this.content,
    required this.previewHeight,
    this.selection,
    this.expandOnSelect = false,
  });

  static const _maxHeight = 300.0;
  static const duration = Duration(milliseconds: 240);
  static const curve = Curves.easeOutCubic;

  final Translations t;
  final Widget content;
  final double previewHeight;
  final Object? selection;
  final bool expandOnSelect;

  // The new section determines the size throughout the crossfade.
  static Widget transitionLayout(Widget? current, List<Widget> outgoing) =>
      Stack(
        alignment: AlignmentDirectional.topStart,
        children: [
          for (final child in outgoing)
            Positioned.fill(
              child: IgnorePointer(
                child: ExcludeFocus(
                  child: ExcludeSemantics(
                    child: ClipRect(
                      child: OverflowBox(
                        alignment: AlignmentDirectional.topStart,
                        minHeight: 0,
                        maxHeight: double.infinity,
                        child: child,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ?current,
        ],
      );

  @override
  State<DetailSynopsisBody> createState() => _DetailSynopsisBodyState();
}

class _DetailSynopsisBodyState extends State<DetailSynopsisBody> {
  late bool _expanded = widget.expandOnSelect;
  bool _hasMore = false;

  double get _previewHeight =>
      math.min(widget.previewHeight, DetailSynopsisBody._maxHeight);

  @override
  void didUpdateWidget(covariant DetailSynopsisBody oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selection != widget.selection) {
      _expanded = widget.expandOnSelect;
      _hasMore = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final section = (widget.selection, _expanded);
    final theme = TsundokuTheme.of(context);
    return AnimatedSize(
      duration: DetailSynopsisBody.duration,
      curve: DetailSynopsisBody.curve,
      alignment: Alignment.topCenter,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        spacing: 6,
        children: [
          AnimatedSwitcher(
            duration: DetailSynopsisBody.duration,
            switchInCurve: DetailSynopsisBody.curve,
            switchOutCurve: DetailSynopsisBody.curve,
            layoutBuilder: DetailSynopsisBody.transitionLayout,
            child: _SynopsisViewport(
              key: ValueKey(section),
              maxHeight: _expanded
                  ? DetailSynopsisBody._maxHeight
                  : _previewHeight,
              scrollable: _expanded,
              onContentHeight: (height) {
                if (!mounted || section != (widget.selection, _expanded)) {
                  return;
                }
                final hasMore = height > _previewHeight + .5;
                if (hasMore != _hasMore) setState(() => _hasMore = hasMore);
              },
              child: widget.content,
            ),
          ),
          if (_hasMore)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TsundokuButton(
                variant: ButtonVariant.ghost,
                size: ButtonSize.xs,
                onPressed: () => setState(() => _expanded = !_expanded),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 4,
                  children: [
                    Text(
                      _expanded
                          ? widget.t.detail.collapse
                          : widget.t.detail.readMore,
                      style: TextStyle(color: theme.accentSoft),
                    ),
                    Icon(
                      _expanded
                          ? LucideIcons.chevronUp
                          : LucideIcons.chevronDown,
                      size: 14,
                      color: theme.accentSoft,
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _SynopsisViewport extends StatefulWidget {
  const _SynopsisViewport({
    super.key,
    required this.maxHeight,
    required this.scrollable,
    required this.onContentHeight,
    required this.child,
  });

  final double maxHeight;
  final bool scrollable;
  final ValueChanged<double> onContentHeight;
  final Widget child;

  @override
  State<_SynopsisViewport> createState() => _SynopsisViewportState();
}

class _SynopsisViewportState extends State<_SynopsisViewport> {
  final _controller = createTsundokuScrollController(
    keepScrollOffset: false,
    containOverscroll: false,
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    key: const ValueKey('detail-synopsis-body'),
    constraints: BoxConstraints(maxHeight: widget.maxHeight),
    child: NotificationListener<ScrollMetricsNotification>(
      onNotification: (notification) {
        final metrics = notification.metrics;
        widget.onContentHeight(
          metrics.viewportDimension + metrics.maxScrollExtent,
        );
        return false;
      },
      child: Scrollbar(
        controller: _controller,
        thumbVisibility: widget.scrollable,
        thickness: 4,
        radius: const Radius.circular(4),
        child: ScrollConfiguration(
          behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
          child: TsundokuSmoothScrollView(
            controller: _controller,
            containOverscroll: false,
            physics: widget.scrollable
                ? null
                : const NeverScrollableScrollPhysics(),
            padding: widget.scrollable
                ? const EdgeInsetsDirectional.only(end: 12)
                : null,
            child: widget.child,
          ),
        ),
      ),
    ),
  );
}
