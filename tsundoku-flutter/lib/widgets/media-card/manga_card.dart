/// Uses the same total chapter count as the detail view.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../features/update-progress/progress_controller.dart';
import '../../features/update-progress/status_promotion_toast.dart';
import '../../shared/i18n/index.dart';
import 'base_card.dart';
import 'card_progress_controls.dart';
import 'card_title_block.dart';
import 'card_types.dart';

class MangaCard extends ConsumerStatefulWidget {
  final MediaCardProps props;

  const MangaCard({super.key, required this.props});

  @override
  ConsumerState<MangaCard> createState() => _MangaCardState();
}

class _MangaCardState extends ConsumerState<MangaCard> {
  CardProgressState? _progress;

  void _onControllerChanged() {
    if (mounted) setState(() {});
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_progress != null) return;
    _progress = CardProgressState(
      CardProgressOptions(
        getItem: () => widget.props.item,
        getOnProgress: () => widget.props.onProgress,
        getOnProgressCommitted: () => widget.props.onProgressCommitted ?? () {},
        getOnStatusChange: () => widget.props.onStatusChange,
        showPromotionToast: (spec) => showStatusPromotionToast(ref, spec),
        ref: ProviderScope.containerOf(context),
        onChange: _onControllerChanged,
      ),
    );
    _progress!.addChangeListener(_onControllerChanged);
  }

  @override
  void didUpdateWidget(covariant MangaCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(widget.props.item, oldWidget.props.item)) {
      _progress?.onItemReplaced(widget.props.item);
    }
  }

  @override
  void dispose() {
    _progress
      ?..removeChangeListener(_onControllerChanged)
      ..dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(tProvider);
    final item = widget.props.item;

    // Keep the card and the detail view on the same chapter total.
    final totalChapters =
        (item.totalChapters != null && item.totalChapters! > 0)
        ? item.totalChapters
        : null;
    final subtitle = (item.author?.trim().isNotEmpty ?? false)
        ? item.author!.trim()
        : (item.mangaFormat?.trim().isNotEmpty ?? false)
        ? item.mangaFormat!.trim()
        : t.types.manga;

    final value = _progress!.value;
    final progressText = totalChapters == null
        ? unboundedProgressLabel(item, value, t)
        : t.card.chapters(current: value, total: totalChapters);
    return BaseCard(
      props: widget.props,
      progress: widget.props.showProgress
          ? (label: progressText, current: value, total: totalChapters)
          : null,
      hoverBuilder: widget.props.showProgress
          ? () => CardProgressControls(
              onStep: _progress!.step,
              decrementDisabled: value <= 0,
              error: _progress!.error,
            )
          : null,
      children: CardTitleBlock(
        title: item.title,
        subtitle: subtitle,
        deferTooltip: widget.props.deferHover,
      ),
    );
  }
}
