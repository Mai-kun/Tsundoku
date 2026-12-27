library;

import 'package:material_ui/material_ui.dart';

import '../../shared/theme/tsundoku_tokens.dart';
import '../../shared/ui/panel.dart';

bool shouldAnimateProgress(BuildContext context) =>
    TickerMode.valuesOf(context).enabled &&
    ModalRoute.isCurrentOf(context) != false &&
    !MediaQuery.disableAnimationsOf(context) &&
    !TsundokuTheme.of(context).reducedMotion;

/// Keeps the readout separate from the seek target or member distribution.
/// Both columns keep their state when the panel reflows during an edit.
class ProgressLayout extends StatelessWidget {
  const ProgressLayout({
    super.key,
    this.ring,
    required this.summary,
    required this.details,
    this.footer,
  });

  final CompletionRing? ring;
  final Widget summary;
  final Widget details;
  final ({Widget summary, Widget details})? footer;

  @override
  Widget build(BuildContext context) => TsundokuPanel(
    child: LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
        // Reserve room for the count and a full row of adjustment buttons.
        final summaryWidth = 176 * scale;
        final remaining = width - summaryWidth - Workspace.inset;
        final stacked = remaining < 240 * scale;
        return Wrap(
          spacing: Workspace.inset,
          runSpacing: Workspace.field,
          children: [
            SizedBox(
              width: stacked ? width : summaryWidth,
              child: Wrap(
                alignment: WrapAlignment.center,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: Workspace.inset,
                runSpacing: Workspace.related,
                children: [?ring, summary],
              ),
            ),
            SizedBox(
              width: stacked ? width : remaining,
              child: Align(
                alignment: AlignmentDirectional.topStart,
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: 520 * scale),
                  child: details,
                ),
              ),
            ),
            if (footer case final row?) ...[
              SizedBox(
                width: stacked ? width : summaryWidth,
                child: row.summary,
              ),
              SizedBox(
                width: stacked ? width : remaining,
                child: row.details,
              ),
            ],
          ],
        );
      },
    ),
  );
}

/// The same completion readout is used for individual works and franchises.
class CompletionRing extends StatelessWidget {
  final double percent;
  final Color? color;

  const CompletionRing({super.key, required this.percent, this.color});

  @override
  Widget build(BuildContext context) {
    final th = TsundokuTheme.of(context);
    final style = Theme.of(context).textTheme.titleLarge;
    final fontSize = style?.fontSize ?? 14;
    final scale = MediaQuery.textScalerOf(context).scale(fontSize) / fontSize;
    final fraction = percent / 100;
    Widget arc(double value) => CircularProgressIndicator(
      value: value,
      strokeWidth: 6,
      strokeCap: StrokeCap.round,
      strokeAlign: CircularProgressIndicator.strokeAlignInside,
      color: color ?? th.roles.localProgress,
      backgroundColor: th.roles.track,
    );

    return SizedBox.square(
      dimension: 112 * scale,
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
