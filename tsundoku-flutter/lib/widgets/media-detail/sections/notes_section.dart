library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../shared/api/api.dart' show errorMessage;
import '../../../shared/i18n/index.dart';
import '../../../shared/theme/tsundoku_tokens.dart';
import '../../../shared/ui/button.dart';
import '../../../shared/ui/text_field.dart';
import '../../../shared/ui/toast.dart';

class NotesSection extends ConsumerStatefulWidget {
  final String? notes;
  final Future<bool> Function(String) onSave;

  const NotesSection({super.key, required this.notes, required this.onSave});

  @override
  ConsumerState<NotesSection> createState() => _NotesSectionState();
}

class _NotesSectionState extends ConsumerState<NotesSection> {
  bool _hovered = false;
  bool _editing = false;

  void _startEdit() => setState(() => _editing = true);

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(tProvider);
    final th = TsundokuTheme.of(context);

    final hasNotes = widget.notes?.trim().isNotEmpty ?? false;
    final title = t.detail.yourNotes;
    final placeholder = t.detail.notesPlaceholder;

    if (_editing) {
      return DetailNotesPanel(
        child: InlineNoteEditor(
          initialText: widget.notes ?? '',
          onSave: widget.onSave,
          onClose: () => setState(() => _editing = false),
        ),
      );
    }

    if (hasNotes) {
      return DetailNotesPanel(
        onAdd: _startEdit,
        addAction: false,
        child: DetailNoteText(text: widget.notes!, onTap: _startEdit),
      );
    }

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: _startEdit,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          curve: Curves.easeOutCubic,
          constraints: const BoxConstraints(minHeight: 140), // min-h-[140px]
          padding: const EdgeInsets.all(20), // p-5
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12), // rounded-xl
            border: Border.all(
              color: _hovered
                  ? TsundokuTheme.of(context).borderHover
                  : Colors.white.withAlpha(26),
            ),
            color: th.bgSurface.withAlpha(128), // panel-line/50
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 40, // size-10
                height: 40,
                margin: const EdgeInsets.only(bottom: 12), // mb-3
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12), // rounded-xl
                  color: Colors.white.withAlpha(13), // bg-white/[0.05]
                ),
                child: Icon(LucideIcons.pencil, size: 18, color: th.textMuted),
              ),
              Text(
                title,
                style: TextStyle(
                  fontSize: 14, // text-sm
                  fontWeight: FontWeight.w600, // font-semibold
                  color: th.textPrimary, // text-ink
                ),
              ),
              const SizedBox(height: 8), // mt-2
              Text(
                placeholder,
                style: TextStyle(
                  fontSize: 14, // text-sm
                  height: 1.625, // leading-relaxed
                  color: th.textMuted.withAlpha(204), // text-muted/80
                ),
              ),
              const SizedBox(height: 8),
              _EditNotesButton(
                label: t.common.add,
                icon: LucideIcons.plus,
                onTap: _startEdit,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class DetailNotesPanel extends ConsumerWidget {
  const DetailNotesPanel({
    super.key,
    required this.child,
    this.onAdd,
    this.addAction = true,
  });

  final Widget child;
  final VoidCallback? onAdd;
  final bool addAction;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(tProvider);
    final th = TsundokuTheme.of(context);
    return Container(
      padding: const EdgeInsets.all(20), // p-5
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12), // rounded-xl
        border: Border.all(color: Colors.white.withAlpha(15)),
        color: th.bgSurface, // panel-line
        boxShadow: const [
          BoxShadow(
            color: Color(0x0D000000),
            offset: Offset(0, 1),
            blurRadius: 2,
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 4,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(LucideIcons.bookOpen, size: 16, color: th.textMuted),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      t.detail.yourNotes,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: th.textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
              if (onAdd case final action?)
                _EditNotesButton(
                  label: addAction ? t.common.add : t.detailModal.edit,
                  icon: addAction ? LucideIcons.plus : LucideIcons.pencil,
                  onTap: action,
                ),
            ],
          ),
          const SizedBox(height: 8), // space-y-2
          child,
        ],
      ),
    );
  }
}

class DetailNoteText extends StatelessWidget {
  const DetailNoteText({super.key, required this.text, this.onTap});

  final String text;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final label = Text(
      text,
      style: TextStyle(
        fontSize: 14,
        height: 1.625,
        color: TsundokuTheme.of(context).textSecondary,
      ),
    );
    if (onTap == null) return label;
    return InkWell(
      onTap: onTap,
      splashFactory: NoSplash.splashFactory,
      borderRadius: BorderRadius.circular(4),
      child: SizedBox(width: double.infinity, child: label),
    );
  }
}

class InlineNoteEditor extends ConsumerStatefulWidget {
  const InlineNoteEditor({
    super.key,
    required this.initialText,
    required this.onSave,
    required this.onClose,
  });

  final String initialText;
  final Future<bool> Function(String) onSave;
  final VoidCallback onClose;

  @override
  ConsumerState<InlineNoteEditor> createState() => _InlineNoteEditorState();
}

class _InlineNoteEditorState extends ConsumerState<InlineNoteEditor> {
  late final _draft = TextEditingController(text: widget.initialText);
  bool _saving = false;

  @override
  void dispose() {
    _draft.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      final saved = await widget.onSave(_draft.text.trim());
      if (saved && mounted) widget.onClose();
    } catch (error) {
      if (!mounted) return;
      final t = ref.read(tProvider);
      showToast(
        ref,
        ToastOptions(
          title: t.toast.actionFailed,
          description: errorMessage(error, t.locale),
          type: ToastType.error,
        ),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(tProvider);
    final changed = _draft.text.trim() != widget.initialText.trim();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        TsundokuTextField(
          controller: _draft,
          autofocus: true,
          multiline: true,
          minLines: 3,
          maxLines: 8,
          placeholder: t.detail.notesHint,
          enabled: !_saving,
          onChanged: (_) => setState(() {}),
        ),
        Wrap(
          alignment: WrapAlignment.end,
          spacing: 6,
          runSpacing: 4,
          children: [
            TsundokuButton(
              size: ButtonSize.sm,
              onPressed: _saving ? null : widget.onClose,
              child: Text(t.common.cancel),
            ),
            TsundokuButton(
              size: ButtonSize.sm,
              variant: ButtonVariant.primary,
              loading: _saving,
              onPressed: changed ? _save : null,
              child: Text(t.common.save),
            ),
          ],
        ),
      ],
    );
  }
}

class _EditNotesButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final VoidCallback onTap;

  const _EditNotesButton({
    required this.label,
    required this.icon,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final th = TsundokuTheme.of(context);
    return TextButton.icon(
      style: TextButton.styleFrom(
        foregroundColor: th.textMuted,
        padding: const EdgeInsets.symmetric(horizontal: 6),
        minimumSize: const Size(0, 30),
        splashFactory: NoSplash.splashFactory,
        textStyle: const TextStyle(fontSize: 12),
      ),
      onPressed: onTap,
      icon: Icon(icon, size: 13),
      label: Text(label),
    );
  }
}
