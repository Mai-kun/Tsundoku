import 'package:material_ui/material_ui.dart';

import '../../shared/theme/tsundoku_tokens.dart';
import 'card_title_block.dart';

/// The cover and caption are separate layers. Only the artwork is clipped.
/// Both work and franchise tiles reserve the same caption space in a row.
class PosterCardSurface extends StatelessWidget {
  const PosterCardSurface({
    super.key,
    required this.borderRadius,
    required this.poster,
    required this.footer,
    this.showProgress = false,
    this.foreground,
    this.focused = false,
    this.hovered = false,
  });

  final BorderRadius borderRadius;
  final Widget poster;
  final Widget footer;
  final bool showProgress;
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
        // Keep spare title space below the whole caption, so one-line titles
        // stay attached to their own poster without moving adjacent covers.
        ConstrainedBox(
          constraints: BoxConstraints(
            minHeight: cardCaptionHeight(context, progress: showProgress),
          ),
          child: Padding(
            padding: EdgeInsets.only(top: theme.gap),
            child: footer,
          ),
        ),
      ],
    );
  }
}
