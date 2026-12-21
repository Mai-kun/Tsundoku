/// Theme-aware surface with rounded corners, and border. The caller
/// manages outer spacing.
library;

import 'package:material_ui/material_ui.dart';

import '../theme/tsundoku_tokens.dart';

class TsundokuPanel extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry? padding;

  const TsundokuPanel({super.key, required this.child, this.padding});

  @override
  Widget build(BuildContext context) {
    final th = TsundokuTheme.of(context);
    return Container(
      padding: padding ?? EdgeInsets.all(th.padding),
      decoration: BoxDecoration(
        color: th.bgCard,
        borderRadius: BorderRadius.circular(Workspace.panelRadius),
        border: Border.all(color: th.borderSubtle),
      ),
      child: child,
    );
  }
}
