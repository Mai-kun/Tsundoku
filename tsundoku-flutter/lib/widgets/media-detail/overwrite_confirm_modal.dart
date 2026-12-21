library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../shared/i18n/index.dart';
import '../../shared/theme/tsundoku_tokens.dart';
import '../../shared/ui/modal.dart';
import '../../shared/ui/button.dart';

class OverwriteConfirmModal extends ConsumerWidget {
  final bool isOpen;
  final bool busy;

  /// Fills missing fields while retaining user edits.
  final VoidCallback onFillMissing;

  /// Replaces existing fields and user edits.
  final VoidCallback onOverwrite;
  final VoidCallback onClose;

  const OverwriteConfirmModal({
    super.key,
    required this.isOpen,
    required this.busy,
    required this.onFillMissing,
    required this.onOverwrite,
    required this.onClose,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(tProvider);
    final th = TsundokuTheme.of(context);

    return TsundokuModal(
      isOpen: isOpen,
      closable: !busy,
      onClose: onClose,
      size: ModalSize.md,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: Text(
                t.detail.overwriteTitle,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            const SizedBox(height: Workspace.related),
            Text(
              t.detail.overwriteHint,
              style: Theme.of(context).textTheme.bodyMedium
                  ?.copyWith(color: th.textMuted),
            ),
            const SizedBox(height: Workspace.group),
            TsundokuButton(
              variant: ButtonVariant.primary,
              disabled: busy,
              onPressed: onFillMissing,
              child: Text(t.detail.overwriteSafe),
            ),
            const SizedBox(height: Workspace.related),
            TsundokuButton(
              variant: ButtonVariant.danger,
              disabled: busy,
              onPressed: onOverwrite,
              child: Text(t.detail.overwriteFull),
            ),
            const SizedBox(height: Workspace.related),
            TextButton(
              onPressed: busy ? null : onClose,
              child: Text(t.detail.overwriteCancel),
            ),
          ],
        ),
      ),
    );
  }
}
