library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../entities/media/model/progress_rules.dart';
import '../../features/update-progress/progress_controller.dart';
import '../../features/update-progress/status_promotion_toast.dart';
import '../../shared/i18n/index.dart';
import 'base_card.dart';
import 'card_progress_controls.dart';
import 'card_title_block.dart';
import 'card_types.dart';

class BookCard extends ConsumerStatefulWidget {
  final MediaCardProps props;

  const BookCard({super.key, required this.props});

  @override
  ConsumerState<BookCard> createState() => _BookCardState();
}

class _BookCardState extends ConsumerState<BookCard> {
  /// One controller per card reads the current media item through its accessors.
  CardProgressState? _progress;

  void _onControllerChanged() {
    if (mounted) setState(() {});
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Create the controller lazily once the Riverpod container is available.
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
  void didUpdateWidget(covariant BookCard oldWidget) {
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

    final isNovel = usesNovelChapters(item);

    final value = _progress!.value;
    final total = isNovel ? item.totalChapters : item.totalPages;
    final progressText = total == null || total <= 0
        ? unboundedProgressLabel(item, value, t)
        : isNovel
        ? t.card.chapters(current: value, total: total)
        : t.card.pages(current: value, total: total);
    return BaseCard(
      props: widget.props,
      progress: widget.props.showProgress
          ? (label: progressText, current: value, total: total)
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
        subtitle: item.author?.isNotEmpty ?? false
            ? item.author!
            : isNovel
            ? item.format == 'web_novel'
                  ? t.detail.mangaFormats.web_novel
                  : t.detail.mangaFormats.light_novel
            : t.types.book,
        deferTooltip: widget.props.deferHover,
      ),
    );
  }
}
