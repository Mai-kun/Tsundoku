library;

import 'package:material_ui/material_ui.dart';

import '../../entities/media/model/media_labels.dart';
import '../../shared/theme/tsundoku_tokens.dart';

/// Reserve a two-line title, one line of attribution, and an optional meter.
/// Size the grid once from its real type scale, never by measuring every item.
double cardCaptionHeight(BuildContext context, {required bool progress}) {
  final scaler = MediaQuery.textScalerOf(context);
  final type = Theme.of(context).textTheme;
  final title = scaler.scale(type.titleSmall!.fontSize!) * 1.25;
  final body = (scaler.scale(type.bodySmall!.fontSize!) * 1.4).ceilToDouble();
  return TsundokuTheme.of(context).gap +
      title * 2 +
      Workspace.micro +
      body +
      (progress ? Workspace.related + Workspace.tight * 2 + body : 0);
}

/// An absent total means unbounded progress, never a false 0% or completion.
typedef ProgressCaption = ({String label, int current, int? total});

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
      height: 1.4,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    return Padding(
      padding: const EdgeInsets.only(top: Workspace.related),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: Workspace.tight,
            child: fraction == null
                ? null
                : ExcludeSemantics(
                    child: LinearProgressIndicator(
                      value: fraction,
                      backgroundColor: roles.track,
                      color: roles.progress,
                      borderRadius: BorderRadius.circular(Workspace.micro),
                    ),
                  ),
          ),
          const SizedBox(height: Workspace.tight),
          Row(
            children: [
              Expanded(
                child: RichText(
                  text: TextSpan(text: progress.label, style: style),
                  textScaler: MediaQuery.textScalerOf(context),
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
        ],
      ),
    );
  }
}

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
    final type = Theme.of(context).textTheme;
    final th = TsundokuTheme.of(context);
    final titleStyle = type.titleSmall!.copyWith(
      height: 1.25,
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
    final titleHeight =
        MediaQuery.textScalerOf(context).scale(titleStyle.fontSize!) * 1.25 * 2;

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
          padding: const EdgeInsets.only(top: Workspace.micro),
          child: Row(
            spacing: Workspace.tight,
            children: [
              Expanded(
                child: Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: type.bodySmall!.copyWith(
                    height: 1.4,
                    color: th.textMuted,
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
