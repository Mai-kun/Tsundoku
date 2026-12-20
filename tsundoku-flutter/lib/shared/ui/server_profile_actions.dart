import 'package:material_ui/material_ui.dart';

/// Keep the profile details readable when actions need their own line.
class ServerProfileActions extends StatelessWidget {
  const ServerProfileActions({
    super.key,
    required this.details,
    required this.actions,
  });

  final Widget details;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final scale = MediaQuery.textScalerOf(context).scale(12) / 12;
      final buttons = Wrap(
        spacing: 4,
        runSpacing: 4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: actions,
      );
      if (constraints.maxWidth < 460 * scale.clamp(1.0, double.infinity)) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [details, const SizedBox(height: 8), buttons],
        );
      }
      return Row(
        children: [
          Expanded(child: details),
          const SizedBox(width: 8),
          buttons,
        ],
      );
    },
  );
}
