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

  static final _scrim = BoxDecoration(
    gradient: LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      stops: const [.48, .60, .74, .88, 1],
      colors: [
        for (final alpha in const [0.0, .15, .48, .82, .94])
          TsundokuPalette.posterSurface.withValues(alpha: alpha),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: borderRadius,
      clipBehavior: Clip.antiAliasWithSaveLayer,
      child: ColoredBox(
        color: TsundokuPalette.posterSurface,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned.fill(child: poster),
            Positioned(
              top: 0,
              left: -1,
              right: -1,
              bottom: -1,
              child: IgnorePointer(child: DecoratedBox(decoration: _scrim)),
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                child: footer,
              ),
            ),
            ?foreground,
          ],
        ),
      ),
    );
  }
}
