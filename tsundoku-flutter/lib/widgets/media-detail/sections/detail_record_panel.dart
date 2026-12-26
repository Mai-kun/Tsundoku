import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../shared/theme/tsundoku_tokens.dart';

class DetailRecordPanel extends StatefulWidget {
  const DetailRecordPanel({
    super.key,
    required this.title,
    required this.icon,
    required this.child,
    this.action,
    this.count = 0,
    this.onEmptyTap,
    this.dragging = false,
  });

  final String title;
  final IconData icon;
  final Widget child;
  final Widget? action;
  final int count;
  final VoidCallback? onEmptyTap;
  final bool dragging;

  @override
  State<DetailRecordPanel> createState() => _DetailRecordPanelState();
}

class _DetailRecordPanelState extends State<DetailRecordPanel> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final theme = TsundokuTheme.of(context);
    final onEmptyTap = widget.onEmptyTap;
    final panel = AnimatedContainer(
      duration: theme.motion(Workspace.settle),
      curve: Workspace.curve,
      padding: EdgeInsets.all(theme.padding),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(Workspace.panelRadius),
        border: Border.all(
          color: widget.dragging
              ? theme.roles.ring
              : onEmptyTap != null && _hovered
              ? theme.borderHover
              : theme.borderSubtle,
        ),
        color: widget.dragging ? theme.roles.selected : theme.bgSurface,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: Workspace.related,
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(minHeight: Workspace.section),
            child: Row(
              spacing: Workspace.related,
              children: [
                Icon(
                  widget.icon,
                  size: Workspace.iconField,
                  color: theme.textMuted,
                ),
                Expanded(
                  child: Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: Workspace.related,
                    children: [
                      Semantics(
                        header: true,
                        child: Tooltip(
                          message: widget.title,
                          excludeFromSemantics: true,
                          child: Text(
                            widget.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.titleSmall,
                          ),
                        ),
                      ),
                      if (widget.count > 0)
                        Text(
                          '${widget.count}',
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                                color: theme.textMuted,
                              ),
                        ),
                    ],
                  ),
                ),
                if (widget.action != null) widget.action!,
              ],
            ),
          ),
          widget.child,
        ],
      ),
    );
    return MouseRegion(
      cursor: onEmptyTap == null ? MouseCursor.defer : SystemMouseCursors.click,
      onEnter: onEmptyTap == null
          ? null
          : (_) => setState(() => _hovered = true),
      onExit: _hovered ? (_) => setState(() => _hovered = false) : null,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        excludeFromSemantics: true,
        onTap: onEmptyTap,
        child: panel,
      ),
    );
  }
}

class DetailRecordIconButton extends StatelessWidget {
  const DetailRecordIconButton({
    super.key,
    required this.tooltip,
    required this.icon,
    required this.onPressed,
    this.primary = false,
    this.loading = false,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback? onPressed;
  final bool primary;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final glyph = loading
        ? const SizedBox.square(
            dimension: Workspace.iconSmall,
            child: CircularProgressIndicator(strokeWidth: 2),
          )
        : Icon(icon, size: Workspace.iconSmall);
    return SizedBox.square(
      dimension: TsundokuTheme.of(context).target(context),
      child: primary
          ? IconButton.filled(
              tooltip: tooltip,
              onPressed: loading ? null : onPressed,
              icon: glyph,
            )
          : IconButton(
              tooltip: tooltip,
              onPressed: loading ? null : onPressed,
              icon: glyph,
            ),
    );
  }
}

class DetailRecordEditorActions extends StatelessWidget {
  const DetailRecordEditorActions({
    super.key,
    required this.cancelLabel,
    required this.saveLabel,
    required this.onCancel,
    required this.onSave,
    this.saving = false,
  });

  final String cancelLabel;
  final String saveLabel;
  final VoidCallback onCancel;
  final VoidCallback? onSave;
  final bool saving;

  @override
  Widget build(BuildContext context) => Wrap(
    alignment: WrapAlignment.end,
    runSpacing: Workspace.related,
    spacing: Workspace.related,
    children: [
      DetailRecordIconButton(
        tooltip: cancelLabel,
        icon: LucideIcons.x,
        onPressed: saving ? null : onCancel,
      ),
      DetailRecordIconButton(
        tooltip: saveLabel,
        icon: LucideIcons.check,
        onPressed: onSave,
        primary: true,
        loading: saving,
      ),
    ],
  );
}
