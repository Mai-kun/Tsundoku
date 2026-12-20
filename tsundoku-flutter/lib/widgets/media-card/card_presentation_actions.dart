import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../shared/api/api.dart' show errorMessage;
import '../../shared/api/media_presentation.dart';
import '../../shared/api/server_session.dart';
import '../../shared/i18n/index.dart';
import '../../shared/theme/tsundoku_tokens.dart';
import '../../shared/types/models.dart';
import '../../shared/ui/context_menu_controller.dart';
import '../../shared/ui/toast.dart';

mixin CardPresentationActions<T extends ConsumerStatefulWidget>
    on ConsumerState<T> {
  MediaItem get presentationItem;
  List<MenuItem> buildCardMenuItems();

  void showCardMenu([Offset? position]) {
    final box = context.findRenderObject()! as RenderBox;
    final anchor =
        position ?? box.localToGlobal(box.size.bottomLeft(Offset.zero));
    openContextMenu(ref, anchor.dx, anchor.dy, buildCardMenuItems());
  }

  KeyEventResult handleMenuKey(FocusNode card, KeyEvent event) {
    if (!card.hasPrimaryFocus || event is! KeyDownEvent) {
      return KeyEventResult.ignored;
    }
    final keyboard = HardwareKeyboard.instance;
    if (const SingleActivator(LogicalKeyboardKey.contextMenu)
            .accepts(event, keyboard) ||
        const SingleActivator(
          LogicalKeyboardKey.f10,
          shift: true,
        ).accepts(event, keyboard)) {
      showCardMenu();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  (MediaItem, bool)? _cover;
  (MediaItem, int?)? _rating;
  bool _savingPresentation = false;
  bool get presentationSaving => _savingPresentation;

  String? _coverTarget(MediaItem item) =>
      item.isGroup ? item.coverMediaId : item.id;

  bool get coverBlurred => switch (_cover) {
    (final item, final blurred) when identical(item, presentationItem) =>
      blurred,
    _ => presentationItem.isCoverBlurred,
  };

  num? get cardRating => switch (_rating) {
    (final item, final score) when identical(item, presentationItem) => score,
    _ =>
      presentationItem.isGroup
          ? presentationItem.userRating
          : presentationItem.score,
  };

  bool get _hasRatingToClear => switch (_rating) {
    (final item, final score) when identical(item, presentationItem) =>
      score != null,
    _ =>
      (presentationItem.isGroup
              ? presentationItem.userRatingOverride
              : presentationItem.score) !=
          null,
  };

  MenuItem ratingMenu(Translations t) => MenuItem(
    id: 'rating',
    label: t.contextMenu.rating,
    icon: 'star',
    disabled: _savingPresentation,
    children: [
      for (var score = 1; score <= 10; score++)
        MenuItem(
          id: 'rating-$score',
          label: '$score',
          kind: 'choice',
          selected: cardRating == score,
          action: () => unawaited(_setRating(score)),
        ),
      const MenuItem.separator(),
      MenuItem(
        id: 'clear-rating',
        label: t.detail.clearRating,
        disabled: !_hasRatingToClear,
        action: () => unawaited(_setRating(null)),
      ),
    ],
  );

  List<MenuItem> coverBlurMenu(Translations t) {
    final item = presentationItem;
    final targetId = _coverTarget(item);
    if (targetId == null || targetId.isEmpty) return const [];
    final blur = !coverBlurred;
    return [
      MenuItem(
        id: 'cover-blur',
        label: blur ? t.contextMenu.hideCover : t.contextMenu.showCover,
        icon: blur ? 'eye-off' : 'eye',
        disabled: _savingPresentation,
        action: () => unawaited(_setCoverBlur(item, targetId, blur)),
      ),
      MenuItem(
        id: 'cover-blur-inherit',
        label: t.controlsFlow.inheritCoverBlur,
        icon: 'refresh',
        disabled: _savingPresentation,
        action: () => unawaited(_setCoverBlur(item, targetId, null)),
      ),
    ];
  }

  Widget? coverBlurControl(Translations t, {required bool hovered}) {
    final item = presentationItem;
    final targetId = _coverTarget(item);
    if (!coverBlurred || targetId == null || targetId.isEmpty) return null;

    final theme = TsundokuTheme.of(context);
    return IgnorePointer(
      ignoring: !hovered,
      child: ExcludeFocus(
        excluding: !hovered,
        child: ExcludeSemantics(
          excluding: !hovered,
          child: AnimatedOpacity(
            opacity: hovered ? 1 : 0,
            duration: const Duration(milliseconds: 150),
            curve: Curves.easeOutCubic,
            child: IconButton(
              tooltip: t.contextMenu.showCover,
              icon: const Icon(LucideIcons.eyeOff, size: 15),
              style: IconButton.styleFrom(
                fixedSize: const Size.square(28),
                minimumSize: Size.zero,
                padding: EdgeInsets.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                backgroundColor: theme.bgCanvas.withValues(alpha: .78),
                foregroundColor: theme.textPrimary,
                splashFactory: NoSplash.splashFactory,
              ),
              onPressed: _savingPresentation
                  ? null
                  : () => unawaited(_setCoverBlur(item, targetId, false)),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _setCoverBlur(MediaItem item, String targetId, bool? blurred) {
    if (!mounted || !identical(presentationItem, item)) return Future.value();
    final previous = _cover;
    return _save(
      optimistic: () {
        // Only the server knows whether this source is currently blurred.
        if (blurred != null) _cover = (item, blurred);
      },
      rollback: () => _cover = previous,
      write: (revision) async {
        final effective = await revision.setCoverBlur(targetId, blurred);
        if (!mounted || !identical(presentationItem, item)) return;
        _cover = effective == null ? previous : (item, effective);
      },
    );
  }

  Future<void> _setRating(int? score) {
    final item = presentationItem;
    final previous = _rating;
    return _save(
      optimistic: () => _rating = (item, score),
      rollback: () => _rating = previous,
      write: (revision) => revision.setRating(item, score),
    );
  }

  Future<void> _save({
    required VoidCallback optimistic,
    required VoidCallback rollback,
    required Future<void> Function(MediaPresentationRevision) write,
  }) async {
    if (!mounted || _savingPresentation) return;
    final epoch = ref.read(serverSessionEpochProvider);
    final revision = ref.read(mediaPresentationRevisionProvider.notifier);
    setState(() {
      _savingPresentation = true;
      optimistic();
    });
    try {
      await write(revision);
    } catch (error) {
      if (!mounted) return;
      setState(rollback);
      if (epoch != ref.read(serverSessionEpochProvider)) return;
      final t = ref.read(tProvider);
      showToast(
        ref,
        ToastOptions(
          title: t.toast.actionFailed,
          description: error is CoverBlurUnavailable
              ? t.errors.coverBlurUnavailable
              : errorMessage(error, t.locale),
          type: ToastType.error,
        ),
      );
    } finally {
      if (mounted) setState(() => _savingPresentation = false);
    }
  }
}
