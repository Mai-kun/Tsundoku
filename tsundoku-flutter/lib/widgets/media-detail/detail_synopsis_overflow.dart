import 'dart:math' as math;

import 'package:flutter/rendering.dart' show MatrixUtils, OverflowBoxFit;
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../shared/i18n/index.dart';
import '../../shared/theme/tsundoku_tokens.dart';
import '../../shared/ui/button.dart';
import '../../shared/ui/panel.dart';
import '../../shared/ui/tsundoku_scroll.dart';

/// Keeps the preview in the hero and opens overflowing text over the page.
class DetailSynopsisOverflow extends StatefulWidget {
  const DetailSynopsisOverflow({
    super.key,
    required this.t,
    required this.content,
    required this.previewHeight,
    this.reservePreviewSpace = false,
    this.expandOnSelect = false,
  });

  final Translations t;
  final Widget content;
  final double previewHeight;
  final bool reservePreviewSpace;
  final bool expandOnSelect;

  @override
  State<DetailSynopsisOverflow> createState() => _DetailSynopsisOverflowState();
}

class _DetailSynopsisOverflowState extends State<DetailSynopsisOverflow> {
  final _portal = OverlayPortalController();
  final _overlayFocus = FocusScopeNode(debugLabel: 'Expanded synopsis');
  final _contentKey = GlobalKey();
  final _previewKey = GlobalKey();
  FocusNode? _openingFocus;
  bool _overflows = false;
  bool _measureScheduled = false;
  bool _expandAfterMeasure = false;

  @override
  void didUpdateWidget(covariant DetailSynopsisOverflow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.expandOnSelect != widget.expandOnSelect) {
      _expandAfterMeasure = widget.expandOnSelect;
    }
    _scheduleMeasurement();
  }

  void _scheduleMeasurement() {
    if (_measureScheduled) return;
    _measureScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _measureScheduled = false;
      if (!mounted) return;
      final contentHeight = _contentKey.currentContext?.size?.height ?? 0;
      final previewHeight = _previewKey.currentContext?.size?.height ?? 0;
      final overflows = contentHeight > previewHeight + 0.5;
      if (_overflows != overflows) setState(() => _overflows = overflows);
      if (!overflows && _portal.isShowing) _close();
      if (_expandAfterMeasure && overflows) _open();
      _expandAfterMeasure = false;
    });
  }

  void _open() {
    if (_portal.isShowing) return;
    _openingFocus = FocusManager.instance.primaryFocus;
    _portal.show();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _portal.isShowing) _overlayFocus.requestFocus();
    });
  }

  @override
  void dispose() {
    _overlayFocus.dispose();
    super.dispose();
  }

  void _close({bool restoreFocus = false}) {
    _portal.hide();
    if (restoreFocus && _openingFocus?.context != null) {
      _openingFocus?.requestFocus();
    }
    _openingFocus = null;
  }

  @override
  Widget build(BuildContext context) {
    _scheduleMeasurement();
    return OverlayPortal.overlayChildLayoutBuilder(
      controller: _portal,
      overlayChildBuilder: _buildOverlay,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        spacing: 6,
        children: [
          ConstrainedBox(
            constraints: BoxConstraints(
              minHeight: widget.reservePreviewSpace ? widget.previewHeight : 0,
              maxHeight: widget.previewHeight,
            ),
            child: ClipRect(
              key: _previewKey,
              child: OverflowBox(
                alignment: AlignmentDirectional.topStart,
                minHeight: 0,
                maxHeight: double.infinity,
                fit: OverflowBoxFit.deferToChild,
                child: NotificationListener<SizeChangedLayoutNotification>(
                  onNotification: (_) {
                    _scheduleMeasurement();
                    return false;
                  },
                  child: SizeChangedLayoutNotifier(
                    key: _contentKey,
                    child: widget.content,
                  ),
                ),
              ),
            ),
          ),
          if (_overflows || widget.reservePreviewSpace)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: Visibility(
                visible: _overflows,
                maintainSize: true,
                maintainAnimation: true,
                maintainState: true,
                child: _action(context, expanded: false, onPressed: _open),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildOverlay(BuildContext context, OverlayChildLayoutInfo info) {
    const edge = 8.0;
    const cardPadding = 16.0;
    final window = info.overlaySize;
    final anchor = MatrixUtils.transformPoint(
      info.childPaintTransform,
      Offset.zero,
    );
    final maxWidth = math.max(0.0, window.width - 2 * edge);
    final width = math.min(maxWidth, info.childSize.width + 2 * cardPadding);
    final left = (anchor.dx - cardPadding)
        .clamp(edge, math.max(edge, window.width - width - edge))
        .toDouble();
    final top = (anchor.dy - cardPadding)
        .clamp(edge, math.max(edge, window.height - 176))
        .toDouble();
    final maxHeight = math.max(
      0.0,
      math.min(400.0, window.height - top - edge),
    );
    final theme = TsundokuTheme.of(context);

    return Align(
      alignment: Alignment.topLeft,
      child: Padding(
        padding: EdgeInsets.only(left: left, top: top),
        child: TapRegion(
          onTapOutside: (_) => _close(),
          child: FocusScope(
            node: _overlayFocus,
            onKeyEvent: (_, event) {
              if (event is! KeyDownEvent ||
                  event.logicalKey != LogicalKeyboardKey.escape) {
                return KeyEventResult.ignored;
              }
              _close(restoreFocus: true);
              return KeyEventResult.handled;
            },
            child: Material(
              color: theme.bgSurface,
              borderRadius: BorderRadius.circular(12),
              child: SizedBox(
                width: width,
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: maxHeight),
                  child: TsundokuPanel(
                    key: const ValueKey('detail-synopsis-overflow'),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      mainAxisSize: MainAxisSize.min,
                      spacing: 8,
                      children: [
                        Align(
                          alignment: AlignmentDirectional.centerEnd,
                          child: _action(
                            context,
                            expanded: true,
                            onPressed: () => _close(restoreFocus: true),
                          ),
                        ),
                        Flexible(
                          child: TsundokuSmoothScrollView(
                            padding: const EdgeInsetsDirectional.only(end: 12),
                            child: widget.content,
                          ),
                        ),
                      ],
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

  Widget _action(
    BuildContext context, {
    required bool expanded,
    required VoidCallback onPressed,
  }) {
    final color = TsundokuTheme.of(context).accentSoft;
    return IntrinsicWidth(
      child: TsundokuButton(
        variant: ButtonVariant.ghost,
        size: ButtonSize.xs,
        onPressed: onPressed,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 4,
          children: [
            Text(
              expanded ? widget.t.detail.collapse : widget.t.detail.readMore,
              style: TextStyle(color: color),
            ),
            Icon(
              expanded ? LucideIcons.chevronUp : LucideIcons.chevronDown,
              size: 14,
              color: color,
            ),
          ],
        ),
      ),
    );
  }
}
