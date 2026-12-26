import 'dart:math' as math;

import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:material_ui/material_ui.dart';

import '../../shared/theme/tsundoku_tokens.dart';
import '../../shared/ui/tsundoku_scroll.dart';

/// A horizontally scrollable tab strip with a single moving selection line.
class DetailSynopsisTabs extends StatelessWidget {
  const DetailSynopsisTabs({
    super.key,
    required this.tabs,
    required this.selectedIndex,
    required this.onSelect,
  });

  static const underlineSpacing = 6.0;
  static const _padding = EdgeInsets.fromLTRB(8, 6, 8, 8 + underlineSpacing);
  static const _gap = 6.0;
  static const _style = TextStyle(
    fontFamily: 'Inter',
    fontFeatures: [FontFeature.tabularFigures()],
    fontSize: 14,
    fontWeight: FontWeight.w500,
    letterSpacing: 0,
  );

  final List<({Key key, String label})> tabs;
  final int selectedIndex;
  final ValueChanged<int> onSelect;

  static ButtonStyle buttonStyle(
    TsundokuTheme theme, {
    Color? foregroundColor,
    EdgeInsetsGeometry padding = EdgeInsets.zero,
    Size minimumSize = Size.zero,
    double? fontSize,
  }) {
    final foreground = WidgetStateProperty.resolveWith<Color>((states) {
      if (states.contains(WidgetState.disabled)) return theme.textMuted;
      if (states.contains(WidgetState.hovered) ||
          states.contains(WidgetState.focused) ||
          states.contains(WidgetState.pressed)) {
        return foregroundColor == theme.textPrimary
            ? theme.accentSoft
            : theme.textPrimary;
      }
      return foregroundColor ?? theme.textMuted;
    });
    return ButtonStyle(
      foregroundColor: foreground,
      iconColor: foreground,
      backgroundColor: const WidgetStatePropertyAll(Colors.transparent),
      overlayColor: const WidgetStatePropertyAll(Colors.transparent),
      splashFactory: NoSplash.splashFactory,
      padding: WidgetStatePropertyAll(padding),
      minimumSize: WidgetStatePropertyAll(minimumSize),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      textStyle: WidgetStatePropertyAll(_style.copyWith(fontSize: fontSize)),
    );
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: _strip);

  Widget _strip(BuildContext context, BoxConstraints constraints) {
    final theme = TsundokuTheme.of(context);
    final direction = Directionality.of(context);
    final painter = TextPainter(
      textDirection: direction,
      textScaler: MediaQuery.textScalerOf(context),
      locale: Localizations.maybeLocaleOf(context),
      maxLines: 1,
    );
    final target = theme.target(context);
    final natural = <double>[];
    for (final tab in tabs) {
      painter.text = TextSpan(text: tab.label, style: _style);
      painter.layout();
      natural.add(
        math.max(target, painter.width.ceilToDouble() + _padding.horizontal),
      );
    }
    painter.dispose();

    // A few long part names should not push the active part off screen.
    // Share the excess across long labels. Keep short labels intact and
    // retain horizontal scrolling for large collections and large text.
    final minimum = MediaQuery.textScalerOf(context).scale(Workspace.touch * 2);
    final excess =
        natural.fold(0.0, (a, b) => a + b) +
        _gap * (tabs.length - 1) -
        constraints.maxWidth;
    double slack(double width) => math.max(0.0, width - minimum);
    final available = natural.fold(0.0, (a, b) => a + slack(b));
    final widths = excess > 0 && available >= excess
        ? [
            for (final width in natural)
              width - slack(width) * excess / available,
          ]
        : natural;

    Widget label(int index) {
      final text = Text(
        tabs[index].label,
        maxLines: 1,
        softWrap: false,
        overflow: TextOverflow.ellipsis,
      );
      return widths[index] < natural[index]
          ? Tooltip(
              message: tabs[index].label,
              excludeFromSemantics: true,
              child: text,
            )
          : text;
    }

    final hasSelection = selectedIndex >= 0 && selectedIndex < tabs.length;
    final offset = hasSelection
        ? widths.take(selectedIndex).fold(0.0, (a, b) => a + b + _gap)
        : 0.0;
    final behavior = ScrollConfiguration.of(context);
    return ScrollConfiguration(
      behavior: behavior.copyWith(
        dragDevices: {...behavior.dragDevices, PointerDeviceKind.mouse},
        scrollbars: false,
      ),
      child: TsundokuSmoothScrollView(
        scrollDirection: Axis.horizontal,
        containOverscroll: false,
        child: Stack(
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              spacing: _gap,
              children: [
                for (final (index, tab) in tabs.indexed)
                  SizedBox(
                    key: tab.key,
                    width: widths[index],
                    child: Semantics(
                      selected: index == selectedIndex,
                      child: TextButton(
                        style: buttonStyle(
                          theme,
                          foregroundColor: index == selectedIndex
                              ? theme.textPrimary
                              : null,
                          padding: _padding,
                          minimumSize: Size.square(target),
                        ),
                        onPressed: () => onSelect(index),
                        child: label(index),
                      ),
                    ),
                  ),
              ],
            ),
            if (hasSelection)
              AnimatedPositioned(
                left: direction == TextDirection.ltr ? offset : null,
                right: direction == TextDirection.rtl ? offset : null,
                bottom: 0,
                width: widths[selectedIndex],
                height: 2,
                duration: MediaQuery.disableAnimationsOf(context)
                    ? Duration.zero
                    : theme.motion(Workspace.settle),
                curve: Curves.easeOutCubic,
                child: IgnorePointer(
                  child: DecoratedBox(
                    key: const ValueKey('synopsis-tab-underline'),
                    decoration: BoxDecoration(
                      color: theme.accentSoft,
                      borderRadius: BorderRadius.circular(1),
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
