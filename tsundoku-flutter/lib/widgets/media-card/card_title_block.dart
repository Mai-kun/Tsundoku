library;

import 'package:material_ui/material_ui.dart';

import '../../entities/media/model/media_labels.dart';
import '../../entities/media/model/progress_rules.dart';
import '../../shared/i18n/index.dart';
import '../../shared/theme/tsundoku_tokens.dart';
import '../../shared/types/enums.dart';
import '../../shared/types/models.dart';

const _titleLeading = 1.2;
const _bodyLeading = 1.4;
const cardCaptionGap = Workspace.tight;

// The same two scaled lines determine both the grid extent and the actual
// title slot. Flutter rounds lines independently, including fractional scales.
double _titleHeight(BuildContext context) {
  final size = Theme.of(context).textTheme.titleSmall!.fontSize!;
  final scaled = MediaQuery.textScalerOf(context).scale(size);
  return (scaled * _titleLeading).ceilToDouble() * 2;
}

/// Size the grid once from its real type scale, never by measuring every item.
double cardCaptionHeight(BuildContext context, {required bool progress}) {
  final size = Theme.of(context).textTheme.bodySmall!.fontSize!;
  final scaled = MediaQuery.textScalerOf(context).scale(size);
  final body = (scaled * _bodyLeading).ceilToDouble();
  return cardCaptionGap +
      _titleHeight(context) +
      body +
      (progress ? body + Workspace.micro + Workspace.tight : 0);
}

/// An absent total means unbounded progress, never a false 0% or completion.
typedef ProgressCaption = ({String label, int current, int? total});

String unboundedProgressLabel(MediaItem item, int current, Translations t) {
  switch (item.type) {
    case MediaType.game:
      return t.card.hours(hours: current);
    case MediaType.tvshow:
      return '$current ${t.progress.unitShortEp}';
    case MediaType.manga:
      return '$current ${t.progress.unitShortCh}';
    case MediaType.book:
      // A group can combine pages, chapters and volumes. The first member's
      // format alone cannot identify the summed unit.
      if (item.isGroup && current > 0) {
        if (item.currentPage == current) {
          return '$current ${t.progress.unitShortPg}';
        }
        if (item.currentChapter == current) {
          return '$current ${t.progress.unitShortCh}';
        }
        return '$current · ${t.franchise.progressUnits}';
      }
      return usesNovelChapters(item)
          ? '$current ${t.progress.unitShortCh}'
          : '$current ${t.progress.unitShortPg}';
    case MediaType.movie:
      return '$current · ${t.stats.moviesCompleted}';
  }
}

class CardProgressReadout extends StatelessWidget {
  final ProgressCaption progress;
  const CardProgressReadout(this.progress, {super.key});

  @override
  Widget build(BuildContext context) {
    final roles = TsundokuTheme.of(context).roles;
    final total = progress.total;
    final known = total != null && total > 0;
    final fraction = known
        ? (progress.current / total).clamp(0.0, 1.0).toDouble()
        : null;
    final style = Theme.of(context).textTheme.bodySmall!.copyWith(
      color: roles.muted,
      height: _bodyLeading,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    // Keep the numbers on the same baseline even in mixed rows. Only a
    // determinate count has a track below it.
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: Workspace.micro,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                progress.label,
                style: style,
                overflow: TextOverflow.ellipsis,
                maxLines: 1,
              ),
            ),
            if (known)
              Padding(
                padding: const EdgeInsets.only(left: Workspace.tight),
                child: Text(
                  '${(progress.current * 100 ~/ total).clamp(0, 100)}%',
                  maxLines: 1,
                  style: style.copyWith(fontWeight: FontWeight.w600),
                ),
              ),
          ],
        ),
        if (fraction != null)
          SizedBox(
            height: Workspace.tight,
            child: ExcludeSemantics(
              child: LinearProgressIndicator(
                value: fraction,
                backgroundColor: roles.track,
                color: roles.progress,
                borderRadius: BorderRadius.circular(Workspace.micro),
              ),
            ),
          ),
      ],
    );
  }
}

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
    final type = Theme.of(context).textTheme;
    final th = TsundokuTheme.of(context);
    final titleStyle = type.titleSmall!.copyWith(
      height: _titleLeading,
      color: th.textPrimary,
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

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: _titleHeight(context),
          child: deferTooltip
              ? _LazyTitleTooltip(message: tooltipMessage, child: titleText)
              : Tooltip(message: tooltipMessage, child: titleText),
        ),
        Text(
          subtitle,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: type.bodySmall!.copyWith(
            height: _bodyLeading,
            color: th.textMuted,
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
