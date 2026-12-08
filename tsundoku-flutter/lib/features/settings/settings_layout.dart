import 'package:material_ui/material_ui.dart';

import '../../shared/theme/tsundoku_tokens.dart';
import '../../shared/ui/tsundoku_scroll.dart';

class SettingsTabLayout extends StatelessWidget {
  const SettingsTabLayout({
    super.key,
    required this.embedded,
    required this.child,
  });

  final bool embedded;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (embedded) return child;
    return TsundokuSmoothScrollView(
      padding: const EdgeInsets.all(24),
      child: Align(
        alignment: Alignment.topLeft,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 920),
          child: child,
        ),
      ),
    );
  }
}

class SettingsCard extends StatelessWidget {
  const SettingsCard({super.key, required this.child, this.danger = false});

  final Widget child;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final theme = TsundokuTheme.of(context);
    return SizedBox(
      width: double.infinity,
      child: Material(
        color: danger ? theme.dangerSoft : theme.bgSurface,
        shape: RoundedRectangleBorder(
          side: BorderSide(
            color: danger ? theme.danger.withAlpha(130) : theme.borderSubtle,
          ),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Padding(padding: const EdgeInsets.all(16), child: child),
      ),
    );
  }
}
