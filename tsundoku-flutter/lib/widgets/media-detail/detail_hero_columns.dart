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
        return AnimatedSize(
          duration: const Duration(milliseconds: 240),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: constraints.maxWidth < 600
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 16,
                  children: [primary, card],
                )
              : IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 24,
                    children: [
                      Expanded(flex: 3, child: primary),
                      Expanded(flex: 2, child: card),
                    ],
                  ),
                ),
        );
      },
    );
  }
}
