/// Theme-aware button with hover, pressed, loading, and hold-progress states.
library;

import 'package:material_ui/material_ui.dart';

import '../theme/tsundoku_tokens.dart';

/// `"primary" | "secondary" | "ghost" | "outline" | "danger"`.
enum ButtonVariant { primary, secondary, ghost, outline, danger }

/// `"xs" | "sm" | "md" | "lg" | "icon"`.
enum ButtonSize { xs, sm, md, lg, icon }

/// Height, spacing, radius, padding, and text size for each button size.
class ButtonGeometry {
  final double height;
  final double gap;
  final double radius;
  final EdgeInsetsGeometry padding;
  final double fontSize;

  const ButtonGeometry({
    required this.height,
    required this.gap,
    required this.radius,
    required this.padding,
    required this.fontSize,
  });

  static const ButtonGeometry xs = ButtonGeometry(
    height: 24,
    gap: 4,
    radius: Workspace.radius,
    padding: EdgeInsets.symmetric(horizontal: 8),
    fontSize: 11,
  );
  static const ButtonGeometry sm = ButtonGeometry(
    height: 32,
    gap: Workspace.tight,
    radius: Workspace.radius,
    padding: EdgeInsets.symmetric(horizontal: 12),
    fontSize: 12,
  );
  static const ButtonGeometry md = ButtonGeometry(
    height: 36,
    gap: 8,
    radius: Workspace.radius,
    padding: EdgeInsets.symmetric(horizontal: Workspace.inset),
    fontSize: 14,
  );
  static const ButtonGeometry lg = ButtonGeometry(
    height: 40,
    gap: 8,
    radius: Workspace.radius,
    padding: EdgeInsets.symmetric(horizontal: 16),
    fontSize: 14,
  );
  static const ButtonGeometry icon = ButtonGeometry(
    height: 36,
    gap: 0,
    radius: Workspace.radius,
    padding: EdgeInsets.zero,
    fontSize: 14,
  );
}

/// Background and foreground for each variant. Hover is handled in build.
({Color background, Color text}) _variantColors(
  ButtonVariant variant,
  TsundokuTheme th,
) {
  switch (variant) {
    case ButtonVariant.primary:
      return (background: th.accent, text: th.roles.onAccent);
    case ButtonVariant.secondary:
      return (background: th.bgElevated, text: th.textPrimary);
    case ButtonVariant.ghost:
      return (background: Colors.transparent, text: th.textMuted);
    case ButtonVariant.outline:
      return (background: Colors.transparent, text: th.textPrimary);
    case ButtonVariant.danger:
      return (
        background: th.danger,
        text: th.danger.computeLuminance() > .179 ? Colors.black : Colors.white,
      );
  }
}

/// Shared button with variants, sizes, loading, and hold-to-confirm feedback.
class TsundokuButton extends StatefulWidget {
  final ButtonVariant variant;
  final ButtonSize size;
  final bool loading;

  /// Collapse to a square (w = h of the chosen size) for icon-only buttons.
  final bool iconOnly;

  /// 0..1 hold-to-confirm fill (holdToDelete controller); null hides it.
  final double? holdProgress;
  final bool disabled;
  final bool autofocus;

  /// Opt into the local cover accent only for a detail primary action.
  final bool detailAction;
  final VoidCallback? onPressed;
  final Widget child;

  const TsundokuButton({
    super.key,
    this.variant = ButtonVariant.secondary,
    this.size = ButtonSize.md,
    this.loading = false,
    this.iconOnly = false,
    this.holdProgress,
    this.disabled = false,
    this.autofocus = false,
    this.detailAction = false,
    this.onPressed,
    required this.child,
  });

  @override
  State<TsundokuButton> createState() => _TsundokuButtonState();
}

class _TsundokuButtonState extends State<TsundokuButton> {
  bool _pressed = false;
  bool _focusVisible = false;
  bool _hovered = false;

  void _setPressed(bool value) {
    if (_pressed == value) return;
    setState(() => _pressed = value);
  }

  void _setHovered(bool value) {
    if (_hovered == value) return;
    setState(() => _hovered = value);
  }

  @override
  Widget build(BuildContext context) {
    final th = TsundokuTheme.of(context);
    final geometry = widget.size == ButtonSize.icon
        ? ButtonGeometry.icon
        : switch (widget.size) {
            ButtonSize.xs => ButtonGeometry.xs,
            ButtonSize.sm => ButtonGeometry.sm,
            ButtonSize.md => ButtonGeometry.md,
            ButtonSize.lg => ButtonGeometry.lg,
            ButtonSize.icon => ButtonGeometry.icon,
          };
    final local =
        widget.detailAction && widget.variant == ButtonVariant.primary;
    final (:background, :text) = local
        ? (background: th.roles.local, text: th.roles.onLocal)
        : _variantColors(widget.variant, th);
    final enabled =
        !widget.disabled && !widget.loading && widget.onPressed != null;
    final target = th.target(context);
    final iconOnly = widget.iconOnly || widget.size == ButtonSize.icon;
    final height = widget.size == ButtonSize.lg && target < geometry.height
        ? geometry.height
        : target;
    final activeHover = enabled && _hovered;

    final Color effectiveBg = !enabled && !widget.loading
        ? widget.variant == ButtonVariant.ghost
              ? Colors.transparent
              : th.roles.subdued
        : enabled && _pressed && widget.variant == ButtonVariant.primary
        ? local
              ? th.roles.localHover
              : th.roles.pressed
        : activeHover
        ? switch (widget.variant) {
            ButtonVariant.primary =>
              local ? th.roles.localHover : th.accentHover,
            ButtonVariant.danger => th.danger,
            _ => th.bgHover,
          }
        : background;

    final Color effectiveText = !enabled && !widget.loading
        ? th.roles.disabled
        : activeHover && widget.variant == ButtonVariant.ghost
        ? th.textPrimary
        : text;

    final BorderSide borderSide = _focusVisible && enabled
        ? BorderSide(
            width: Workspace.focusWidth,
            color: switch (widget.variant) {
              ButtonVariant.primary || ButtonVariant.danger => effectiveText,
              _ => th.roles.ring,
            },
          )
        : switch (widget.variant) {
            ButtonVariant.secondary => BorderSide(
              color: activeHover ? th.borderStrong : th.borderSubtle,
            ),
            ButtonVariant.outline => BorderSide(
              color: activeHover ? th.borderStrong : th.borderSubtle,
            ),
            ButtonVariant.primary when enabled => BorderSide(
              color: local ? th.roles.localEdge : th.roles.edge,
            ),
            _ => BorderSide.none,
          };

    final Widget label = DefaultTextStyle.merge(
      style: (Theme.of(context).textTheme.labelLarge ?? const TextStyle())
          .copyWith(fontSize: geometry.fontSize, color: effectiveText),
      child: IconTheme.merge(
        data: IconThemeData(color: effectiveText),
        child: widget.child,
      ),
    );

    Widget content = AnimatedSwitcher(
      duration: th.motion(Workspace.quick),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      child: widget.loading
          ? Row(
              key: const ValueKey('loading'),
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: effectiveText,
                  ), // LoaderCircle size-4
                ),
                if (widget.size != ButtonSize.icon)
                  SizedBox(width: geometry.gap),
                if (widget.size != ButtonSize.icon) label,
              ],
            )
          : KeyedSubtree(key: const ValueKey('idle'), child: label),
    );

    final button = MouseRegion(
      onEnter: (_) => _setHovered(true),
      onExit: (_) => _setHovered(false),
      child: Material(
        color: effectiveBg,
        animationDuration: Duration.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(geometry.radius),
          side: borderSide,
        ),
        child: InkWell(
          mouseCursor: enabled
              ? SystemMouseCursors.click
              : SystemMouseCursors.basic,
          autofocus: widget.autofocus,
          canRequestFocus: enabled,
          onFocusChange: (value) => setState(() => _focusVisible = value),
          onTap: enabled ? widget.onPressed : null,
          onTapDown: enabled ? (_) => _setPressed(true) : null,
          onTapUp: enabled ? (_) => _setPressed(false) : null,
          onTapCancel: enabled ? () => _setPressed(false) : null,
          splashFactory: NoSplash.splashFactory,
          splashColor: Colors.transparent,
          highlightColor: Colors.transparent,
          focusColor: Colors.transparent,
          hoverColor: Colors.transparent,
          borderRadius: BorderRadius.circular(geometry.radius),
          child: Container(
            // Icon-only buttons are square and have no padding.
            padding: (widget.iconOnly || widget.size == ButtonSize.icon)
                ? EdgeInsets.zero
                : geometry.padding,
            constraints: BoxConstraints(
              minWidth: iconOnly ? height : 0,
              minHeight: height,
            ),
            child: Center(widthFactor: 1, heightFactor: 1, child: content),
          ),
        ),
      ),
    );

    return Semantics(
      button: true,
      enabled: enabled,
      child: AnimatedScale(
        scale: !th.reducedMotion && enabled && _pressed ? 0.97 : 1.0,
        duration: th.motion(Workspace.quick),
        curve: Curves.easeOutCubic,
        child: Stack(
          children: [
            button,
            // A short track above the surface remains visible on opaque
            // destructive actions without tinting the label or focus outline.
            if (widget.holdProgress != null)
              Positioned(
                left: Workspace.related,
                right: Workspace.related,
                bottom: Workspace.tight,
                height: Workspace.focusWidth,
                child: IgnorePointer(
                  child: AnimatedFractionallySizedBox(
                    duration: th.motion(Workspace.quick),
                    curve: Workspace.curve,
                    alignment: AlignmentDirectional.centerStart,
                    widthFactor: widget.holdProgress!.clamp(0.0, 1.0),
                    child: ColoredBox(
                      color: enabled && widget.variant == ButtonVariant.ghost
                          ? th.danger
                          : effectiveText,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
