library;

import 'package:material_ui/material_ui.dart';

import '../../entities/media/model/media_labels.dart';

class CardTitleBlock extends StatelessWidget {
  final String title;

  /// Platform, author, media type — the single muted line under the title.
  final String subtitle;
  final Widget? trailing;
  final bool deferTooltip;

  const CardTitleBlock({
    super.key,
    required this.title,
    required this.subtitle,
    this.trailing,
    this.deferTooltip = false,
  });

  @override
  Widget build(BuildContext context) {
    const titleStyle = TextStyle(
      fontFamily: 'Inter',
      fontFeatures: [FontFeature.tabularFigures()],
      fontSize: 14,
      height: 1.25,
      fontWeight: FontWeight.w600,
      color: Colors.white,
      shadows: [
        Shadow(color: Color(0x0D000000), offset: Offset(0, 1), blurRadius: 1),
      ],
    );
    final titleText = Text(
      title,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: titleStyle,
      strutStyle: StrutStyle.fromTextStyle(
        titleStyle,
        forceStrutHeight: true,
        leading: 0,
      ),
    );
    final tooltipMessage = titleTooltip(title);
    final titleHeight = MediaQuery.textScalerOf(context).scale(14) * 1.25 * 2;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: titleHeight,
          child: Align(
            alignment: AlignmentDirectional.bottomStart,
            child: deferTooltip
                ? _LazyTitleTooltip(message: tooltipMessage, child: titleText)
                : Tooltip(message: tooltipMessage, child: titleText),
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Row(
            spacing: 4,
            children: [
              Expanded(
                child: Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontFeatures: const [FontFeature.tabularFigures()],
                    fontSize: 12,
                    color: Colors.white.withAlpha(153),
                  ),
                ),
              ),
              ?trailing,
            ],
          ),
        ),
      ],
    );
  }
}

class _LazyTitleTooltip extends StatefulWidget {
  final String message;
  final Widget child;

  const _LazyTitleTooltip({required this.message, required this.child});

  @override
  State<_LazyTitleTooltip> createState() => _LazyTitleTooltipState();
}

class _LazyTitleTooltipState extends State<_LazyTitleTooltip> {
  bool _mounted = false;

  void _maybeActivate() {
    if (_mounted) return;
    if (Scrollable.maybeOf(context)?.position.isScrollingNotifier.value ??
        false) {
      return;
    }
    setState(() => _mounted = true);
  }

  @override
  Widget build(BuildContext context) {
    if (_mounted) {
      return Tooltip(message: widget.message, child: widget.child);
    }
    return MouseRegion(
      onEnter: (_) => _maybeActivate(),
      onHover: (_) => _maybeActivate(),
      child: widget.child,
    );
  }
}
