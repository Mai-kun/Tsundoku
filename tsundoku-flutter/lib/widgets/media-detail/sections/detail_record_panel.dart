import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../shared/theme/tsundoku_tokens.dart';

class DetailRecordPanel extends StatefulWidget {
  const DetailRecordPanel({
    super.key,
    required this.title,
    required this.icon,
    required this.child,
    this.iconColor,
    this.action,
    this.count = 0,
    this.onEmptyTap,
  });

  final String title;
  final IconData icon;
  final Color? iconColor;
  final Widget child;
  final Widget? action;
  final int count;
  final VoidCallback? onEmptyTap;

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
      duration: const Duration(milliseconds: 160),
      curve: Curves.easeOutCubic,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: onEmptyTap != null && _hovered
              ? theme.borderHover
              : theme.borderSubtle,
        ),
        color: theme.bgSurface,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 28),
            child: Row(
              spacing: 6,
              children: [
                Icon(
                  widget.icon,
                  size: 16,
                  color: widget.iconColor ?? theme.textMuted,
                ),
                Expanded(
                  child: Text(
                    widget.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: theme.textPrimary,
                    ),
                  ),
                ),
                if (widget.count > 0)
                  Text(
                    '${widget.count}',
                    style: TextStyle(
                      fontFeatures: const [FontFeature.tabularFigures()],
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: widget.iconColor ?? theme.textMuted,
                    ),
                  ),
                widget.action ?? const SizedBox(width: 28),
              ],
            ),
          ),
          widget.child,
        ],
      ),
    );
    return MouseRegion(
      cursor: onEmptyTap == null ? MouseCursor.defer : SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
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
    this.backgroundColor,
    this.primary = false,
    this.loading = false,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback? onPressed;
  final Color? backgroundColor;
  final bool primary;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final theme = TsundokuTheme.of(context);
    return IconButton(
      tooltip: tooltip,
      style: IconButton.styleFrom(
        fixedSize: const Size.square(28),
        minimumSize: Size.zero,
        padding: EdgeInsets.zero,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
        backgroundColor:
            backgroundColor ?? (primary ? theme.accent : theme.bgElevated),
        foregroundColor: primary ? theme.textPrimary : theme.textMuted,
        disabledForegroundColor: theme.textMuted.withValues(alpha: .6),
        splashFactory: NoSplash.splashFactory,
      ),
      onPressed: loading ? null : onPressed,
      icon: loading
          ? const SizedBox.square(
              dimension: 14,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : Icon(icon, size: 15),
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
  Widget build(BuildContext context) => Row(
    mainAxisAlignment: MainAxisAlignment.end,
    spacing: 6,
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
