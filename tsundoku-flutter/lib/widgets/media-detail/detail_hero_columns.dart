import 'package:material_ui/material_ui.dart';

import '../../shared/theme/tsundoku_tokens.dart';

/// Keeps title and synopsis beside characteristics when both have room.
class DetailHeroColumns extends StatelessWidget {
  const DetailHeroColumns({
    super.key,
    required this.primary,
    required this.characteristics,
  });

  final Widget primary;
  final Widget? characteristics;

  @override
  Widget build(BuildContext context) {
    final card = characteristics;
    if (card == null) return primary;

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 600) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: Workspace.inset,
            children: [primary, card],
          );
        }
        // Each column ends at its own content. Expanding one should never
        // introduce a blank region inside the other panel.
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: Workspace.group,
          children: [
            Expanded(flex: 3, child: primary),
            Expanded(flex: 2, child: card),
          ],
        );
      },
    );
  }
}
