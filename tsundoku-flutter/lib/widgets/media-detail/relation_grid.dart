library;

import 'package:material_ui/material_ui.dart';

import '../../shared/theme/tsundoku_tokens.dart';
import '../../shared/ui/media_cover_placeholder.dart';
import '../../shared/ui/tsundoku_image.dart';

/// Both relations and recommendations use the same poster geometry. The
/// caller supplies the source-specific metadata and navigation action.
class RelationGrid extends StatelessWidget {
  const RelationGrid({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final width = constraints.hasBoundedWidth
          ? constraints.maxWidth
          : MediaQuery.sizeOf(context).width;
      const gap = Workspace.field;
      final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
      final columns = ((width + gap) / (140 * scale + gap)).floor().clamp(1, 5);
      final cardWidth = ((width - gap * (columns - 1)) / columns)
          .floorToDouble();
      return Wrap(
        spacing: gap,
        runSpacing: Workspace.inset,
        children: [
          for (final child in children)
            SizedBox(width: cardWidth, child: child),
        ],
      );
    },
  );
}

class RelationCard extends StatelessWidget {
  const RelationCard({
    super.key,
    required this.title,
    required this.cover,
    required this.subtitle,
    this.badges,
    this.trailing,
    this.onOpen,
  });

  final String title;
  final String? cover;
  final String subtitle;
  final Widget? badges;
  final Widget? trailing;
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) {
    final th = TsundokuTheme.of(context);
    final type = Theme.of(context).textTheme;
    final radius = BorderRadius.circular(Workspace.radius);
    return Semantics(
      button: onOpen != null,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onOpen,
          borderRadius: radius,
          hoverColor: th.bgHover,
          focusColor: th.roles.selected,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ClipRRect(
                borderRadius: radius,
                child: AspectRatio(
                  aspectRatio: 2 / 3,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      if (cover?.isNotEmpty ?? false)
                        TsundokuImage(
                          imageUrl: cover,
                          fit: BoxFit.cover,
                          semanticLabel: title,
                          errorWidget: const MediaCoverPlaceholder(),
                        )
                      else
                        const MediaCoverPlaceholder(),
                      if (badges != null)
                        Positioned(
                          top: Workspace.related,
                          left: Workspace.related,
                          child: badges!,
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: Workspace.related),
              Tooltip(
                message: title,
                excludeFromSemantics: true,
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: type.titleSmall,
                ),
              ),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: type.bodySmall?.copyWith(color: th.textMuted),
                    ),
                  ),
                  ?trailing,
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
