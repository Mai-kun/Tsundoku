import 'package:material_ui/material_ui.dart';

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
            spacing: 16,
            children: [primary, card],
          );
        }

        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 24,
          children: [
            Expanded(flex: 3, child: primary),
            Expanded(flex: 2, child: card),
          ],
        );
      },
    );
  }
}
