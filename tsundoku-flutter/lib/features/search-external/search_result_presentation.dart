import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../shared/theme/tsundoku_tokens.dart';
import '../../shared/ui/badge.dart';
import '../../shared/ui/tsundoku_image.dart';

class SearchResultSurface extends StatelessWidget {
  const SearchResultSurface({
    super.key,
    required this.selected,
    required this.onTap,
    required this.child,
    this.onHover,
  });

  final bool selected;
  final VoidCallback? onTap;
  final ValueChanged<bool>? onHover;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = TsundokuTheme.of(context);
    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        color: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
          side: BorderSide(
            color: selected
                ? theme.accent.withValues(alpha: 0.55)
                : Colors.transparent,
            width: 1.5,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: ExcludeFocus(
          child: InkWell(
            canRequestFocus: false,
            onTap: onTap,
            onHover: onHover,
            hoverColor: selected
                ? Colors.transparent
                : theme.accent.withValues(alpha: 0.06),
            child: child,
          ),
        ),
      ),
    );
  }
}

typedef SearchResultPreviewData = ({
  Object id,
  String title,
  String? alternateTitle,
  String? cover,
  bool blurred,
  bool isGroup,
  String summary,
  String? source,
  String? rating,
  String? synopsis,
  String actionHint,
});

class SearchResultInspector extends StatelessWidget {
  const SearchResultInspector({super.key, required this.result});

  final SearchResultPreviewData? result;

  static const coverSize = Size(180, 260);

  @override
  Widget build(BuildContext context) {
    final data = result;
    return ClipRect(
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 180),
        layoutBuilder: (current, previous) => Stack(
          alignment: Alignment.topCenter,
          children: [
            for (final child in previous)
              Positioned.fill(
                child: IgnorePointer(child: ExcludeSemantics(child: child)),
              ),
            ?current,
          ],
        ),
        child: data != null
            ? _InspectorContent(key: ValueKey(data.id), data: data)
            : const SizedBox.expand(),
      ),
    );
  }
}

class _InspectorContent extends StatelessWidget {
  const _InspectorContent({super.key, required this.data});

  final SearchResultPreviewData data;

  @override
  Widget build(BuildContext context) {
    final theme = TsundokuTheme.of(context);
    final muted = TextStyle(fontSize: 12, color: theme.textMuted);
    return SingleChildScrollView(
      primary: false,
      padding: const EdgeInsets.all(16),
      child: DefaultTextStyle.merge(
        style: const TextStyle(
          fontFamily: 'Inter',
          fontFeatures: [FontFeature.tabularFigures()],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 8,
          children: [
            Center(
              child: SizedBox.fromSize(
                size: SearchResultInspector.coverSize,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      TsundokuImage(
                        src: data.cover,
                        blurred: data.blurred,
                        fit: BoxFit.cover,
                        errorWidget: ColoredBox(
                          color: theme.bgElevated,
                          child: Icon(
                            LucideIcons.image,
                            size: 28,
                            color: theme.textMuted,
                          ),
                        ),
                      ),
                      if (data.isGroup)
                        Positioned(
                          bottom: 8,
                          right: 8,
                          child: TsundokuBadge(
                            tone: BadgeTone.neutral,
                            child: const Icon(LucideIcons.layers, size: 16),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
            Text(
              data.title,
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
            ),
            if (data.alternateTitle case final alternate?
                when alternate.isNotEmpty && alternate != data.title)
              Text(alternate, style: muted),
            Text(data.summary, style: muted),
            if (data.source != null || data.rating != null)
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: [
                  if (data.source case final source?)
                    TsundokuBadge(size: BadgeSize.xs, child: Text(source)),
                  if (data.rating case final rating?)
                    TsundokuBadge(
                      size: BadgeSize.xs,
                      tone: BadgeTone.warning,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        spacing: 4,
                        children: [
                          const Icon(LucideIcons.star, size: 11),
                          Text(rating),
                        ],
                      ),
                    ),
                ],
              ),
            if (data.synopsis case final synopsis?)
              Text(
                synopsis,
                maxLines: 4,
                overflow: TextOverflow.ellipsis,
                style: muted,
              ),
            Text(data.actionHint, style: muted),
          ],
        ),
      ),
    );
  }
}
