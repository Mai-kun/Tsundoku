import 'package:material_ui/material_ui.dart';

import '../../shared/theme/tsundoku_tokens.dart';

class SyncRowsSkeleton extends StatelessWidget {
  final String label;

  const SyncRowsSkeleton({super.key, required this.label});

  @override
  Widget build(BuildContext context) {
    final th = TsundokuTheme.of(context);
    return Semantics(
      liveRegion: true,
      label: label,
      child: ExcludeSemantics(
        child: Column(
          children: [
            for (var row = 0; row < 3; row++)
              Padding(
                padding: const EdgeInsets.symmetric(
                  vertical: Workspace.related,
                ),
                child: Row(
                  children: [
                    ColoredBox(
                      color: th.roles.track,
                      child: const SizedBox(width: 36, height: 48),
                    ),
                    const SizedBox(width: Workspace.field),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          FractionallySizedBox(
                            widthFactor: (88 - row * 16) / 100,
                            child: Container(height: 12, color: th.roles.track),
                          ),
                          const SizedBox(height: Workspace.related),
                          FractionallySizedBox(
                            widthFactor: 0.4,
                            child: Container(height: 8, color: th.roles.track),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
