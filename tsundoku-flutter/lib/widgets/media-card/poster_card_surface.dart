import 'package:material_ui/material_ui.dart';

import '../../shared/theme/tsundoku_tokens.dart';

/// The cover and caption are separate layers. Only the artwork is clipped.
/// Both work and franchise tiles reserve the same caption space in a row.
class PosterCardSurface extends StatelessWidget {
  const PosterCardSurface({
    super.key,
    required this.borderRadius,
    required this.poster,
    required this.footer,
    this.foreground,
    this.focused = false,
    this.hovered = false,
  });

  final BorderRadius borderRadius;
  final Widget poster;
  final Widget footer;
  final Widget? foreground;
  final bool focused;
  final bool hovered;

  @override
  Widget build(BuildContext context) {
    final theme = TsundokuTheme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: Container(
            foregroundDecoration: focused || hovered
                ? BoxDecoration(
                    borderRadius: borderRadius,
                    border: Border.all(
                      color: focused ? theme.roles.ring : theme.roles.input,
                      width: focused
                          ? Workspace.focusWidth
                          : Workspace.hairline,
                    ),
                  )
                : null,
            child: ClipRRect(
              borderRadius: borderRadius,
              child: Stack(
                fit: StackFit.expand,
                children: [poster, ?foreground],
              ),
            ),
          ),
        ),
        SizedBox(height: theme.gap),
        footer,
      ],
    );
  }
}
