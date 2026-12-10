import 'package:material_ui/material_ui.dart';

import '../../shared/theme/tsundoku_theme.dart';

class PosterCardSurface extends StatelessWidget {
  const PosterCardSurface({
    super.key,
    required this.borderRadius,
    required this.poster,
    required this.footer,
    this.foreground,
  });

  final BorderRadius borderRadius;
  final Widget poster;
  final Widget footer;
  final Widget? foreground;

  @override
  Widget build(BuildContext context) {
    const surface = TsundokuPalette.posterSurface;
    return ClipRRect(
      borderRadius: borderRadius,
      clipBehavior: Clip.antiAliasWithSaveLayer,
      child: ColoredBox(
        color: surface,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned.fill(child: poster),
            Positioned(
              left: -1,
              right: -1,
              bottom: -1,
              child: Stack(
                clipBehavior: Clip.none,
                fit: StackFit.passthrough,
                children: [
                  Positioned(
                    left: 0,
                    right: 0,
                    top: -64,
                    height: 65,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          stops: const [0, .55, 1],
                          colors: [
                            surface.withValues(alpha: 0),
                            surface.withValues(alpha: .64),
                            surface,
                          ],
                        ),
                      ),
                    ),
                  ),
                  ColoredBox(
                    color: surface,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(1, 0, 1, 1),
                      child: footer,
                    ),
                  ),
                ],
              ),
            ),
            ?foreground,
          ],
        ),
      ),
    );
  }
}
