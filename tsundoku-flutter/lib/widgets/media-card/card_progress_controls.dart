library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_tokens.dart';

import '../../../shared/api/api.dart';
import '../../../shared/i18n/index.dart';

class CardProgressControls extends ConsumerWidget {
  /// Standalone steppers can show their value. Poster captions already carry it.
  final String? text;
  final void Function(int delta) onStep;
  final bool decrementDisabled;
  final bool incrementDisabled;

  /// Progress request failure, surfaced under the stepper.
  final Object? error;

  const CardProgressControls({
    super.key,
    this.text,
    required this.onStep,
    this.decrementDisabled = false,
    this.incrementDisabled = false,
    this.error,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(tProvider);
    final locale = ref.watch(i18nProvider);

    final th = TsundokuTheme.of(context);
    final stepSize = th.target(context);
    final stepDown = IconButton(
      tooltip: t.card.decrement,
      onPressed: decrementDisabled ? null : () => onStep(-1),
      icon: const Icon(LucideIcons.minus, size: Workspace.icon),
    );
    final stepUp = IconButton(
      tooltip: t.card.increment,
      onPressed: incrementDisabled ? null : () => onStep(1),
      icon: const Icon(LucideIcons.plus, size: Workspace.icon),
    );
    final value = text == null
        ? null
        : Text(
            text!,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: th.textPrimary,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          );
    return Material(
      type: MaterialType.transparency,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (value == null)
            Row(
              mainAxisSize: MainAxisSize.min,
              spacing: Workspace.tight,
              children: [stepDown, stepUp],
            )
          else
            LayoutBuilder(
              builder: (context, constraints) {
                // Reserve enough room for both full hit areas, even when a
                // translated progress label must sit above rather than between.
                final textWidth =
                    MediaQuery.textScalerOf(context).scale(12) * 9;
                if (constraints.maxWidth < stepSize * 2 + textWidth) {
                  return Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      value,
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [stepDown, stepUp],
                      ),
                    ],
                  );
                }
                return Row(
                  children: [
                    stepDown,
                    Expanded(child: value),
                    stepUp,
                  ],
                );
              },
            ),
          if (error != null)
            Semantics(
              liveRegion: true,
              child: Text(
                errorMessage(error!, locale),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: th.roles.error),
              ),
            ),
        ],
      ),
    );
  }
}
