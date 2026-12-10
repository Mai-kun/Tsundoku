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
  Widget build(BuildContext context) {
    final theme = TsundokuTheme.of(context);
    final direction = Directionality.of(context);
    final painter = TextPainter(
      textDirection: direction,
      textScaler: MediaQuery.textScalerOf(context),
      locale: Localizations.maybeLocaleOf(context),
      maxLines: 1,
    );
    final widths = <double>[];
    for (final tab in tabs) {
      painter.text = TextSpan(text: tab.label, style: _style);
      painter.layout();
      widths.add(painter.width.ceilToDouble() + _padding.horizontal);
    }
    painter.dispose();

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
                        ),
                        onPressed: () => onSelect(index),
                        child: Text(
                          tab.label,
                          maxLines: 1,
                          softWrap: false,
                          overflow: TextOverflow.ellipsis,
                        ),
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
                duration: const Duration(milliseconds: 220),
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
