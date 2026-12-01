/// 1:1 port of `mediatracker-ui/src/widgets/media-card/CardTitleBlock.svelte`.
///
/// Заголовок + единственная приглушённая строка (платформа/автор/тип).
/// TS-проп `onOpen` объявлен, но не деструктурируется в let {…} — мёртвый API,
/// не переносился (аналог решения #28).
library;

import 'package:material_ui/material_ui.dart';

import '../../../entities/media/model/media_labels.dart';

class CardTitleBlock extends StatelessWidget {
  final String title;

  /// Platform, author, media type — the single muted line under the title.
  final String subtitle;
  final bool deferTooltip;

  const CardTitleBlock({
    super.key,
    required this.title,
    required this.subtitle,
    this.deferTooltip = false,
  });

  @override
  Widget build(BuildContext context) {
    final titleText = Text(
      title,
      maxLines: 2, // line-clamp-2
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(
        fontSize: 14, // text-sm
        height: 1.25, // leading-tight
        fontWeight: FontWeight.w600, // font-semibold
        color: Colors.white,
        shadows: [
          // drop-shadow-sm: 0 1px 1px rgb(0 0 0 / 0.05)
          Shadow(color: Color(0x0D000000), offset: Offset(0, 1), blurRadius: 1),
        ],
      ),
    );
    final tooltipMessage = titleTooltip(title);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch, // min-w-0 (обрезка в flex)
      children: [
        if (deferTooltip)
          _LazyTitleTooltip(message: tooltipMessage, child: titleText)
        else
          Tooltip(message: tooltipMessage, child: titleText),
        Padding(
          padding: const EdgeInsets.only(top: 2), // mt-0.5
          child: Text(
            subtitle,
            maxLines: 1, // line-clamp-1
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12, // text-xs
              color: Colors.white.withAlpha(153), // text-white/60
            ),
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
    if (Scrollable.maybeOf(context)?.position.isScrollingNotifier.value ?? false) {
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
