/// 1:1 port of `mediatracker-ui/src/features/update-progress/statusPromotionToast.svelte.ts`.
///
/// The 0 → 1 promotion toast (rule 1 of the status contract). Progress just
/// moved from 0 to 1 and the status was auto-flipped to InProgress, so the
/// user gets one interactive notice with three persisted outcomes: OK
/// (accept), Undo (full revert) and Keep status (progress stays).
///
/// Inject the presenter so callers can use a toast or a test callback.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart' show WidgetRef;

import '../../shared/i18n/index.dart';
import '../../shared/types/enums.dart';
import '../../shared/types/models.dart';
import '../../shared/ui/toast.dart';

class StatusPromotionHandlers {
  /// Undo: progress back to 0 AND status back to the previous one — both
  /// persisted.
  final void Function() undo;

  /// Keep-status: progress stays, the previous status is restored — persisted.
  final void Function() keepStatus;

  const StatusPromotionHandlers({required this.undo, required this.keepStatus});
}

/// Presentation and actions for the status promotion toast.
class StatusPromotionToastSpec {
  final String title;
  final String description;
  final String type;
  final int durationMs;
  final bool showOk;
  final void Function() undo;
  final List<StatusPromotionToastAction> actions;

  const StatusPromotionToastSpec({
    required this.title,
    required this.description,
    required this.type,
    required this.durationMs,
    required this.showOk,
    required this.undo,
    required this.actions,
  });
}

class StatusPromotionToastAction {
  final String id;
  final String label;
  final void Function() onClick;

  const StatusPromotionToastAction({
    required this.id,
    required this.label,
    required this.onClick,
  });
}

typedef StatusPromotionToastShower = void Function(
  StatusPromotionToastSpec spec,
);

/// Build and show the toast with the supplied presenter.
void notifyAutoInProgress(
  MediaItem item,
  MediaStatus previousStatus, {
  required StatusPromotionHandlers handlers,
  required StatusPromotionToastShower show,
  Translations? t,
  Locale locale = Locale.ru,
}) {
  final dict = t ?? translationsFor(locale);
  show(
    StatusPromotionToastSpec(
      title: dict.toast.statusAutoChangedTitle,
      description: dict.toast.statusAutoChangedDesc(
        title: item.title.trim().isEmpty ? item.type.wire : item.title.trim(),
      ),
      type: 'info',
      durationMs: 8000,
      showOk: true,
      undo: handlers.undo,
      actions: [
        StatusPromotionToastAction(
          id: 'keepStatus',
          label: dict.toast.keepStatus,
          onClick: handlers.keepStatus,
        ),
      ],
    ),
  );
}

/// Default presenter backed by the application's toast store.
void showStatusPromotionToast(WidgetRef ref, StatusPromotionToastSpec spec) {
  showToast(ref, statusPromotionOptions(spec));
}

ToastOptions statusPromotionOptions(StatusPromotionToastSpec spec) =>
    ToastOptions(
      title: spec.title,
      description: spec.description,
      type: ToastType.tryFromWire(spec.type),
      durationMs: spec.durationMs,
      showOk: spec.showOk,
      undo: spec.undo,
      actions: [
        for (final action in spec.actions)
          ToastAction(
            id: action.id,
            label: action.label,
            onClick: action.onClick,
          ),
      ],
    );
