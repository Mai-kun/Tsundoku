library;

import 'package:material_ui/material_ui.dart';

import '../../shared/theme/tsundoku_tokens.dart';
import '../../shared/ui/button.dart';

/// Both discovery tabs keep their last successful results below the controls.
class RelationSection extends StatelessWidget {
  final String title;
  final Widget? viewModes;
  final Widget? controls;
  final Widget? results;

  const RelationSection({
    super.key,
    required this.title,
    this.viewModes,
    this.controls,
    this.results,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: Workspace.field,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: Workspace.related,
          runSpacing: Workspace.related,
          children: [
            Semantics(
              header: true,
              child: Text(
                title,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            ?viewModes,
          ],
        ),
        ?controls,
        ?results,
      ],
    );
  }
}

class RelationActions extends StatelessWidget {
  final Widget? selector;
  final String? label;
  final VoidCallback? onPressed;
  final bool loading;
  final String? message;
  final bool error;

  const RelationActions({
    super.key,
    this.selector,
    this.label,
    this.onPressed,
    this.loading = false,
    this.message,
    this.error = false,
  });

  @override
  Widget build(BuildContext context) {
    final th = TsundokuTheme.of(context);
    return Wrap(
      spacing: Workspace.related,
      runSpacing: Workspace.related,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        ?selector,
        if (label != null)
          TsundokuButton(
            size: ButtonSize.sm,
            loading: loading,
            onPressed: loading ? null : onPressed,
            child: Text(label!),
          ),
        if (message != null)
          Semantics(
            liveRegion: true,
            child: Text(
              message!,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: error ? th.dangerText : th.textMuted,
              ),
            ),
          ),
      ],
    );
  }
}
