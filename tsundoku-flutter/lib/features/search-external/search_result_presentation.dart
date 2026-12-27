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
    final duration = theme.motion(Workspace.quick);
    return Semantics(
      selected: selected,
      button: true,
      child: TweenAnimationBuilder<double>(
        tween: Tween(end: selected ? 1.0 : 0.0),
        duration: duration,
        curve: Workspace.curve,
        builder: (context, amount, content) => Material(
          color: theme.roles.selected.withValues(alpha: amount),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(Workspace.radius),
          ),
          clipBehavior: Clip.antiAlias,
          child: content,
        ),
        child: ExcludeFocus(
          child: InkWell(
            canRequestFocus: false,
            onTap: onTap,
            onHover: onHover,
            // InkHighlight retains its initial alpha while its color changes.
            // Keep the tint stable as pointer selection moves between rows.
            hoverColor: theme.roles.focusOverlay,
            hoverDuration: duration,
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
        duration: TsundokuTheme.of(context).motion(Workspace.settle),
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
          spacing: Workspace.related,
          children: [
            Center(
              child: SizedBox.fromSize(
                size: SearchResultInspector.coverSize,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(Workspace.radius),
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
            Text(data.title, style: Theme.of(context).textTheme.titleMedium),
            if (data.alternateTitle case final alternate?
                when alternate.isNotEmpty && alternate != data.title)
              Text(alternate, style: muted),
            Text(data.summary, style: muted),
            if (data.source != null || data.rating != null)
              Wrap(
                spacing: Workspace.related,
                runSpacing: 4,
                children: [
                  if (data.source case final source?)
                    TsundokuBadge(child: Text(source)),
                  if (data.rating case final rating?)
                    TsundokuBadge(
                      tone: BadgeTone.warning,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        spacing: 4,
                        children: [
                          const Icon(
                            LucideIcons.star,
                            size: Workspace.iconSmall,
                          ),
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
