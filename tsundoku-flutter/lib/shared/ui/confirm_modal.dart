/// Confirmation modal for destructive or warning actions. It supports
/// mutually exclusive remember options, keyboard shortcuts, and retains the
/// active question while the user moves focus between choices.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../i18n/index.dart';
import '../theme/tsundoku_tokens.dart';
import 'button.dart';
import 'confirm_dialog.dart';
import 'modal.dart';

/// Chooses the destructive or warning icon and palette.
class _ConfirmStyle {
  final Color border;
  final Color background;
  final Color text;
  final IconData icon;

  const _ConfirmStyle({
    required this.border,
    required this.background,
    required this.text,
    required this.icon,
  });

  static _ConfirmStyle of(bool danger, TsundokuTheme th) {
    if (danger) {
      return _ConfirmStyle(
        border: th.danger.withAlpha(77), // border-danger/30
        background: th.dangerSoft, // bg-danger-soft
        text: th.dangerText, // text-danger-text
        icon: LucideIcons.trash2, // Trash2 size={19}
      );
    }
    // Warning colors used by this dialog.
    return _ConfirmStyle(
      border: th.warning,
      background: th.bgCard,
      text: th.warningText, // text-warning-text
      icon: LucideIcons.triangleAlert, // AlertTriangle size={19}
    );
  }
}

class ConfirmModal extends ConsumerStatefulWidget {
  const ConfirmModal({super.key});

  @override
  ConsumerState<ConfirmModal> createState() => _ConfirmModalState();
}

class _ConfirmModalState extends ConsumerState<ConfirmModal> {
  PendingConfirm? _pending;

  /// The two memory checkboxes are mutually exclusive: ticking one unticks
  /// the other, and re-ticking the active one clears both.
  ConfirmRemember _remember = ConfirmRemember.none;

  void _toggleRemember(ConfirmRemember which) {
    setState(() {
      _remember = _remember == which ? ConfirmRemember.none : which;
    });
  }

  void _choose(bool confirmed) {
    if (ref.read(confirmDialogProvider).current != _pending) return;
    ref.read(confirmDialogProvider.notifier).settle(confirmed, _remember);
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(tProvider);
    final pending = ref.watch(confirmDialogProvider).current;

    if (_pending != pending) {
      _pending = pending;
      _remember = ConfirmRemember.none;
    }

    return TsundokuModal(
      isOpen: pending != null,
      onClose: () => ref.read(confirmDialogProvider.notifier).cancel(),
      size: ModalSize.md,
      contentPadding: EdgeInsets.zero,
      child: pending == null
          ? const SizedBox.shrink()
          : _ConfirmBody(
              key: ObjectKey(pending),
              request: pending.request,
              remember: _remember,
              t: t,
              onToggleRemember: _toggleRemember,
              onChoose: _choose,
            ),
    );
  }
}

class _ConfirmBody extends ConsumerWidget {
  final ConfirmRequest request;
  final ConfirmRemember remember;
  final Translations t;
  final void Function(ConfirmRemember which) onToggleRemember;
  final void Function(bool confirmed) onChoose;

  const _ConfirmBody({
    required this.request,
    required this.remember,
    required this.t,
    required this.onToggleRemember,
    required this.onChoose,
    super.key,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final th = TsundokuTheme.of(context);
    final style = _ConfirmStyle.of(request.danger, th);

    return Container(
      padding: const EdgeInsets.all(24), // p-6
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 40, // size-10
                height: 40,
                decoration: BoxDecoration(
                  color: style.background,
                  borderRadius: BorderRadius.circular(12), // rounded-xl
                  border: Border.all(color: style.border),
                ),
                child: Icon(style.icon, size: 19, color: style.text),
              ),
              const SizedBox(width: Workspace.field),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(top: 2), // pt-0.5
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        request.title,
                        style: TextStyle(
                          fontSize: 16, // text-base
                          fontWeight: FontWeight.w700, // font-bold
                          letterSpacing: -0.4, // tracking-tight
                          color: th.textPrimary, // text-ink
                        ),
                      ),
                      const SizedBox(height: Workspace.tight),
                      Text(
                        request.description ??
                            (request.danger
                                ? t.confirmDialog.irreversible
                                : ''),
                        style: TextStyle(
                          fontSize: 14, // text-sm
                          height: 1.625, // leading-relaxed
                          color: th.textMuted, // text-muted
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),

          // Memory choices: strictly one at a time, none pre-ticked.
          if (request.allowRemember)
            Padding(
              padding: const EdgeInsets.only(top: Workspace.inset),
              child: Column(
                children: [
                  _RememberRow(
                    label: t.confirmDialog.rememberForever,
                    checked: remember == ConfirmRemember.forever,
                    th: th,
                    onToggle: () => onToggleRemember(ConfirmRemember.forever),
                  ),
                  _RememberRow(
                    label: t.confirmDialog.rememberHour,
                    checked: remember == ConfirmRemember.hour,
                    th: th,
                    onToggle: () => onToggleRemember(ConfirmRemember.hour),
                  ),
                ],
              ),
            ),

          Container(
            margin: const EdgeInsets.only(top: Workspace.group),
            padding: const EdgeInsets.only(top: Workspace.inset),
            decoration: BoxDecoration(
              border: Border(top: BorderSide(color: th.borderSubtle)),
            ),
            child: Wrap(
              alignment: WrapAlignment.end,
              spacing: Workspace.related,
              runSpacing: Workspace.related,
              children: [
                TsundokuButton(
                  autofocus: request.danger,
                  variant: ButtonVariant.secondary,
                  onPressed: () => onChoose(false),
                  child: Text(request.cancelLabel ?? t.confirmDialog.cancel),
                ),
                TsundokuButton(
                  autofocus: !request.danger,
                  variant: request.danger
                      ? ButtonVariant.danger
                      : ButtonVariant.primary,
                  onPressed: () => onChoose(true),
                  child: Text(request.confirmLabel ?? t.confirmDialog.confirm),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _RememberRow extends StatelessWidget {
  final String label;
  final bool checked;
  final TsundokuTheme th;
  final VoidCallback onToggle;

  const _RememberRow({
    required this.label,
    required this.checked,
    required this.th,
    required this.onToggle,
  });

  @override
  Widget build(BuildContext context) {
    return CheckboxListTile(
      value: checked,
      onChanged: (_) => onToggle(),
      controlAffinity: ListTileControlAffinity.leading,
      contentPadding: const EdgeInsets.symmetric(horizontal: Workspace.related),
      title: Text(
        label,
        style: Theme.of(context).textTheme.bodyMedium
            ?.copyWith(color: th.textSecondary),
      ),
    );
  }
}
