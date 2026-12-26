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
/// - Selected tab uses the selected surface and strong text.
/// - Inactive tabs: transparent, text-muted, font-weight 500, hover: text-ink.
class TsundokuSegmentedControl<T> extends StatefulWidget {
  final List<SegmentedOption<T>> options;
  final T value;
  final ValueChanged<T> onChanged;
  final bool enabled;
  final bool expand;
  final bool equalWidth;
  final bool animateSelection;
  final bool showCheckmark;

  /// Stack equal-width options when their scaled labels no longer fit.
  final bool adaptive;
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
    this.enabled = true,
    this.expand = false,
    this.equalWidth = false,
    this.animateSelection = true,
    this.showCheckmark = false,
    this.adaptive = false,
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
  static const _optionPadding = 12.0;
  static const _optionGap = 4.0;
  static const _iconGap = Workspace.tight;
  double get _iconSize => Workspace.iconSmall;

  final GlobalKey _stackKey = GlobalKey();
  late List<GlobalKey> _itemKeys = List.generate(
    widget.options.length,
    (_) => GlobalKey(),
  );
  int? _hoveredIndex;
  int? _focusedIndex;
  double? _pillLeft;
  double? _pillWidth;

  String _label(SegmentedOption<T> option, bool selected) =>
      widget.showCheckmark && selected ? '✓ ${option.label}' : option.label;

  bool _needsColumn(BuildContext context, double width) {
    final count = widget.options.length;
    if (count == 0 || !width.isFinite) return false;
    final inner = width - widget.padding.horizontal - 2; // 1px border per edge
    final cell = (inner - _optionGap * (count - 1)) / count;
    final labelWidth = cell - 2 * _optionPadding;
    final style = DefaultTextStyle.of(context).style.copyWith(
      fontSize: widget.fontSize,
      fontWeight: MediaQuery.boldTextOf(context)
          ? FontWeight.bold
          : FontWeight.w600,
    );
    final painter = TextPainter(
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    );
    try {
      // Reserve the selected style on both sides so a tap cannot change axes.
      for (final option in widget.options) {
        painter.text = TextSpan(text: _label(option, true), style: style);
        painter.layout();
        final iconWidth = option.icon == null ? 0 : _iconSize + _iconGap;
        if (painter.width.ceil() + iconWidth > labelWidth) return true;
      }
      return false;
    } finally {
      painter.dispose();
    }
  }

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
    if (!widget.adaptive) return _buildControl(context, vertical: false);
    return LayoutBuilder(
      builder: (context, constraints) => _buildControl(
        context,
        vertical: _needsColumn(context, constraints.maxWidth),
      ),
    );
  }

  Widget _buildControl(BuildContext context, {required bool vertical}) {
    final th = TsundokuTheme.of(context);
    final bg = widget.backgroundColor ?? th.bgCard;
    final actBg = widget.activeColor ?? th.roles.selected;
    final actText =
        widget.activeTextColor ??
        (widget.activeColor == null
            ? th.textPrimary
            : actBg.computeLuminance() > .179
            ? Colors.black
            : Colors.white);
    final inactText = widget.inactiveTextColor ?? th.textMuted;
    final slide = widget.animateSelection && !vertical && !th.reducedMotion;
    final hasMeasuredPill = slide && _pillLeft != null && _pillWidth != null;

    final children = <Widget>[];
    for (int i = 0; i < widget.options.length; i++) {
      final opt = widget.options[i];
      final isSelected = opt.value == widget.value;
      final isHovered = widget.enabled && _hoveredIndex == i && !isSelected;
      final fgColor = !widget.enabled
          ? th.roles.disabled
          : isSelected
          ? actText
          : isHovered
          ? th.textPrimary
          : inactText;

      final label = Text(
        _label(opt, isSelected),
        semanticsLabel: opt.label,
        textAlign: vertical ? TextAlign.center : null,
        style: TextStyle(
          fontSize: widget.fontSize,
          fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
          color: fgColor,
        ),
      );
      Widget button = MouseRegion(
        cursor: widget.enabled ? SystemMouseCursors.click : MouseCursor.defer,
        onEnter: (_) => setState(() => _hoveredIndex = i),
        onExit: (_) {
          if (_hoveredIndex == i) setState(() => _hoveredIndex = null);
        },
        child: InkWell(
          key: slide ? _itemKeys[i] : null,
          onTap: widget.enabled ? () => widget.onChanged(opt.value) : null,
          onFocusChange: (value) => setState(
            () => _focusedIndex = value
                ? i
                : (_focusedIndex == i ? null : _focusedIndex),
          ),
          splashFactory: NoSplash.splashFactory,
          splashColor: Colors.transparent,
          highlightColor: Colors.transparent,
          hoverColor: Colors.transparent,
          borderRadius: BorderRadius.circular(Workspace.radius),
          child: AnimatedContainer(
            duration: Duration.zero,
            curve: Curves.easeOutCubic,
            height: widget.adaptive ? null : widget.itemHeight,
            constraints: widget.adaptive
                ? BoxConstraints(
                    minHeight: (widget.itemHeight ?? 0).clamp(
                      th.target(context),
                      double.infinity,
                    ),
                  )
                : null,
            alignment: widget.itemHeight != null ? Alignment.center : null,
            padding: EdgeInsets.symmetric(
              horizontal: _optionPadding,
              vertical: widget.adaptive || widget.itemHeight == null
                  ? Workspace.tight
                  : 0,
            ),
            foregroundDecoration: isSelected && _focusedIndex != i
                ? BoxDecoration(
                    border: Border.all(color: th.roles.edge),
                    borderRadius: BorderRadius.circular(Workspace.radius),
                  )
                : null,
            decoration: BoxDecoration(
              color: !hasMeasuredPill && isSelected
                  ? actBg
                  : isHovered
                  ? Theme.of(context).hoverColor
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(Workspace.radius),
              border: _focusedIndex == i
                  ? Border.all(
                      color: isSelected ? actText : th.roles.ring,
                      width: Workspace.focusWidth,
                    )
                  : null,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (opt.icon != null) ...[
                  Icon(opt.icon, size: _iconSize, color: fgColor),
                  const SizedBox(width: _iconGap),
                ],
                vertical ? Flexible(child: label) : label,
              ],
            ),
          ),
        ),
      );

      button = Semantics(
        container: true,
        button: true,
        enabled: widget.enabled,
        selected: isSelected,
        child: button,
      );
      if (!vertical && (widget.expand || widget.equalWidth)) {
        button = Expanded(child: button);
      }
      children.add(button);
      if (i < widget.options.length - 1) {
        children.add(
          vertical
              ? const SizedBox(height: _optionGap)
              : const SizedBox(width: _optionGap),
        );
      }
    }

    Widget options = vertical
        ? Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: children,
          )
        : Row(
            mainAxisSize: widget.expand ? MainAxisSize.max : MainAxisSize.min,
            children: children,
          );
    if (!vertical && !widget.expand && widget.equalWidth) {
      options = IntrinsicWidth(child: options);
    }

    final content = Stack(
      key: slide ? _stackKey : null,
      children: [
        if (hasMeasuredPill)
          AnimatedPositioned(
            duration: th.motion(Workspace.settle),
            curve: Curves.easeOutCubic,
            left: _pillLeft!,
            top: 0,
            bottom: 0,
            width: _pillWidth!,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: actBg,
                  borderRadius: BorderRadius.circular(Workspace.radius),
                ),
              ),
            ),
          ),
        options,
      ],
    );

    return Container(
      padding: widget.padding,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: th.borderSubtle),
      ),
      child: widget.expand || vertical
          ? content
          : SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: content,
            ),
    );
  }
}

/// Unified section header.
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
    final text = Semantics(
      header: true,
      child: Text(title, style: Theme.of(context).textTheme.titleMedium),
    );

    if (trailing == null) {
      return Padding(padding: padding, child: text);
    }

    return Padding(
      padding: padding,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Flexible(child: text),
          const SizedBox(width: Workspace.related),
          trailing!,
        ],
      ),
    );
  }
}
