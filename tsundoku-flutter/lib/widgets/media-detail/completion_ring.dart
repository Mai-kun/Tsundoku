library;

import 'package:material_ui/material_ui.dart';

import '../../shared/theme/tsundoku_tokens.dart';

bool shouldAnimateProgress(BuildContext context) =>
    TickerMode.valuesOf(context).enabled &&
    ModalRoute.isCurrentOf(context) != false &&
    !MediaQuery.disableAnimationsOf(context) &&
    !TsundokuTheme.of(context).reducedMotion;

/// The same completion readout is used for individual works and franchises.
class CompletionRing extends StatelessWidget {
  final double percent;
  final Color? color;

  const CompletionRing({super.key, required this.percent, this.color});

  @override
  Widget build(BuildContext context) {
    final th = TsundokuTheme.of(context);
    final style = Theme.of(context).textTheme.labelLarge;
    final fontSize = style?.fontSize ?? 14;
    final scale = MediaQuery.textScalerOf(context).scale(fontSize) / fontSize;
    final fraction = percent / 100;
    Widget arc(double value) => CircularProgressIndicator(
      value: value,
      strokeWidth: Workspace.tight,
      strokeCap: StrokeCap.round,
      strokeAlign: CircularProgressIndicator.strokeAlignInside,
      color: color ?? th.roles.localProgress,
      backgroundColor: th.roles.track,
    );

    return SizedBox.square(
      dimension: Workspace.spacious * scale,
      child: Stack(
        fit: StackFit.expand,
        children: [
          // The visible percentage provides the single accessible label.
          ExcludeSemantics(
            child: RepaintBoundary(
              child: shouldAnimateProgress(context)
                  ? TweenAnimationBuilder<double>(
                      // No begin value: initial paint is already at the target.
                      tween: Tween<double>(end: fraction),
                      duration: Workspace.settle,
                      curve: Workspace.curve,
                      builder: (context, value, child) => arc(value),
                    )
                  : arc(fraction),
            ),
          ),
          Center(
            child: Text(
              '${percent.round()}%',
              style: style?.copyWith(
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
