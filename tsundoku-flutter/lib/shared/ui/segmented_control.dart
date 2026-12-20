import 'package:material_ui/material_ui.dart';

import '../theme/tsundoku_tokens.dart';

class SegmentedOption<T> {
  final T value;
  final String label;
  final IconData? icon;

  const SegmentedOption({required this.value, required this.label, this.icon});
}

/// Unified segmented control (pill tabs) strictly sized to its content (not stretched
/// full-width unless [expand] is explicitly set to true).
/// Matches Svelte styling:
/// - Background `bgCard` or `#131720` / `white/[0.04]`, border `white/5`, rounded 12px, padding 3px/4px.
/// - Selected tab: `bgAccent` (or custom [activeColor]), font-weight 600, text white.
/// - Inactive tabs: transparent, text-muted, font-weight 500, hover: text-ink.
class TsundokuSegmentedControl<T> extends StatefulWidget {
  final List<SegmentedOption<T>> options;
  final T value;
  final ValueChanged<T> onChanged;
  final bool expand;
  final bool equalWidth;
  final bool animateSelection;
  final bool showCheckmark;
  final double? itemHeight;
  final Color? backgroundColor;
  final Color? activeColor;
  final Color? activeTextColor;
  final Color? inactiveTextColor;
  final double fontSize;
  final EdgeInsetsGeometry padding;

  const TsundokuSegmentedControl({
    super.key,
    required this.options,
    required this.value,
    required this.onChanged,
    this.expand = false,
    this.equalWidth = false,
    this.animateSelection = true,
    this.showCheckmark = false,
    this.itemHeight,
    this.backgroundColor,
    this.activeColor,
    this.activeTextColor,
    this.inactiveTextColor,
    this.fontSize = 13.0,
    this.padding = const EdgeInsets.all(3.0),
  });

  @override
  State<TsundokuSegmentedControl<T>> createState() =>
      _TsundokuSegmentedControlState<T>();
}

class _TsundokuSegmentedControlState<T>
    extends State<TsundokuSegmentedControl<T>> {
  final GlobalKey _stackKey = GlobalKey();
  late List<GlobalKey> _itemKeys = List.generate(
    widget.options.length,
    (_) => GlobalKey(),
  );
  int? _hoveredIndex;
  double? _pillLeft;
  double? _pillWidth;

  String _label(SegmentedOption<T> option, bool selected) =>
      widget.showCheckmark && selected ? '✓ ${option.label}' : option.label;

  @override
  void initState() {
    super.initState();
    if (widget.animateSelection) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _measureActivePill());
    }
  }

  @override
  void didUpdateWidget(covariant TsundokuSegmentedControl<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.options.length != widget.options.length) {
      _itemKeys = List.generate(widget.options.length, (_) => GlobalKey());
      _pillLeft = null;
      _pillWidth = null;
    }
    if (widget.animateSelection) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _measureActivePill());
    }
  }

  void _measureActivePill() {
    if (!mounted || !widget.animateSelection) return;
    final activeIdx = widget.options.indexWhere(
      (opt) => opt.value == widget.value,
    );
    if (activeIdx < 0 || activeIdx >= _itemKeys.length) return;
    final stackBox = _stackKey.currentContext?.findRenderObject() as RenderBox?;
    final itemBox =
        _itemKeys[activeIdx].currentContext?.findRenderObject() as RenderBox?;
    if (stackBox == null ||
        !stackBox.hasSize ||
        itemBox == null ||
        !itemBox.hasSize) {
      return;
    }
    final offset = itemBox.localToGlobal(Offset.zero, ancestor: stackBox);
    final nextLeft = offset.dx;
    final nextWidth = itemBox.size.width;
    if (_pillLeft != nextLeft || _pillWidth != nextWidth) {
      setState(() {
        _pillLeft = nextLeft;
        _pillWidth = nextWidth;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final th = TsundokuTheme.of(context);
    final bg = widget.backgroundColor ?? th.bgCard;
    final actBg = widget.activeColor ?? th.accent;
    final actText = widget.activeTextColor ?? Colors.white;
    final inactText = widget.inactiveTextColor ?? th.textMuted;
    final hasMeasuredPill =
        widget.animateSelection && _pillLeft != null && _pillWidth != null;

    final children = <Widget>[];
    for (int i = 0; i < widget.options.length; i++) {
      final opt = widget.options[i];
      final isSelected = opt.value == widget.value;
      final isHovered = _hoveredIndex == i && !isSelected;
      final fgColor = isSelected
          ? actText
          : isHovered
          ? th.textPrimary
          : inactText;

      Widget button = MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hoveredIndex = i),
        onExit: (_) {
          if (_hoveredIndex == i) setState(() => _hoveredIndex = null);
        },
        child: InkWell(
          key: widget.animateSelection ? _itemKeys[i] : null,
          onTap: () => widget.onChanged(opt.value),
          splashFactory: NoSplash.splashFactory,
          splashColor: Colors.transparent,
          highlightColor: Colors.transparent,
          hoverColor: Colors.transparent,
          borderRadius: BorderRadius.circular(8),
          child: AnimatedContainer(
            duration: widget.animateSelection
                ? const Duration(milliseconds: 160)
                : Duration.zero,
            curve: Curves.easeOutCubic,
            height: widget.itemHeight,
            alignment: widget.itemHeight != null ? Alignment.center : null,
            padding: EdgeInsets.symmetric(
              horizontal: 12,
              vertical: widget.itemHeight != null ? 0 : 6,
            ),
            decoration: BoxDecoration(
              color: !hasMeasuredPill && isSelected
                  ? actBg
                  : isHovered
                  ? Theme.of(context).hoverColor
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(8),
              boxShadow: !hasMeasuredPill && isSelected
                  ? [
                      BoxShadow(
                        color: Colors.black.withAlpha(51),
                        blurRadius: 4,
                        offset: const Offset(0, 1),
                      ),
                    ]
                  : null,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (opt.icon != null) ...[
                  Icon(opt.icon, size: widget.fontSize + 1, color: fgColor),
                  const SizedBox(width: 6),
                ],
                Text(
                  _label(opt, isSelected),
                  semanticsLabel: opt.label,
                  style: TextStyle(
                    fontSize: widget.fontSize,
                    fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
                    color: fgColor,
                  ),
                ),
              ],
            ),
          ),
        ),
      );

      button = Semantics(
        container: true,
        button: true,
        selected: isSelected,
        child: button,
      );
      if (widget.expand || widget.equalWidth) {
        button = Expanded(child: button);
      }
      children.add(button);
      if (i < widget.options.length - 1) {
        children.add(const SizedBox(width: 4));
      }
    }

    Widget row = Row(
      mainAxisSize: widget.expand ? MainAxisSize.max : MainAxisSize.min,
      children: children,
    );
    if (!widget.expand && widget.equalWidth) {
      row = IntrinsicWidth(child: row);
    }

    final content = Stack(
      key: widget.animateSelection ? _stackKey : null,
      children: [
        if (hasMeasuredPill)
          AnimatedPositioned(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOutCubic,
            left: _pillLeft!,
            top: 0,
            bottom: 0,
            width: _pillWidth!,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: actBg,
                  borderRadius: BorderRadius.circular(8),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withAlpha(51),
                      blurRadius: 4,
                      offset: const Offset(0, 1),
                    ),
                  ],
                ),
              ),
            ),
          ),
        row,
      ],
    );

    return Container(
      padding: widget.padding,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0x14FFFFFF)), // white/8
      ),
      child: widget.expand
          ? content
          : SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: content,
            ),
    );
  }
}

/// Unified section header:
/// `UPPERCASE`, `11px`, `letterSpacing: 0.8`, `FontWeight.w600`, `text-muted`.
class TsundokuSectionHeader extends StatelessWidget {
  final String title;
  final EdgeInsetsGeometry padding;
  final Widget? trailing;

  const TsundokuSectionHeader(
    this.title, {
    super.key,
    this.padding = EdgeInsets.zero,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    final th = TsundokuTheme.of(context);
    final text = Text(
      title.toUpperCase(),
      style: TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.8,
        color: th.textMuted,
      ),
    );

    if (trailing == null) {
      return Padding(padding: padding, child: text);
    }

    return Padding(
      padding: padding,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [text, trailing!],
      ),
    );
  }
}
