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
          child: AnimatedContainer(
            duration: theme.motion(Workspace.quick),
            curve: Workspace.curve,
            foregroundDecoration: BoxDecoration(
              color: hovered ? theme.roles.focusOverlay : Colors.transparent,
              borderRadius: borderRadius,
              border: focused
                  ? Border.all(
                      color: theme.roles.ring,
                      width: Workspace.focusWidth,
                    )
                  : null,
            ),
            child: ClipRRect(
              borderRadius: borderRadius,
              child: Stack(
                fit: StackFit.expand,
                children: [poster, ?foreground],
              ),
            ),
          ),
        ),
        ConstrainedBox(
          constraints: BoxConstraints(
            minHeight: cardCaptionHeight(context, progress: showProgress),
          ),
          child: Padding(
            padding: const EdgeInsets.only(top: cardCaptionGap),
            child: footer,
          ),
        ),
      ],
    );
  }
}
