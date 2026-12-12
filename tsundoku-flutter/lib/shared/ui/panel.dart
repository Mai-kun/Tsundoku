/// Theme-aware surface with rounded corners, border, and shadow. The caller
/// manages outer spacing.
library;

import 'package:material_ui/material_ui.dart';

import '../theme/tsundoku_tokens.dart';
import '../theme/tsundoku_theme.dart';

class TsundokuPanel extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;

  const TsundokuPanel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
  });

  @override
  Widget build(BuildContext context) {
    final th = TsundokuTheme.of(context);
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: th.bgSurface, // bg-panel-line → --bg-surface
        borderRadius: BorderRadius.circular(
          TsundokuPalette.radiusBox,
        ), // rounded-xl
        border: Border.all(color: th.borderSubtle),
        boxShadow: const [
          // shadow-md: 0 4px 6px -1px rgb(0 0 0/0.1), 0 2px 4px -2px rgb(0 0 0/0.1)
          BoxShadow(
            color: Color(0x1A000000),
            offset: Offset(0, 4),
            blurRadius: 6,
            spreadRadius: -1,
          ),
          BoxShadow(
            color: Color(0x1A000000),
            offset: Offset(0, 2),
            blurRadius: 4,
            spreadRadius: -2,
          ),
        ],
      ),
      child: child,
    );
  }
}
