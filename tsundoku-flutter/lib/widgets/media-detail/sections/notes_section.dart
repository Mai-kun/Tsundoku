library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../shared/api/api.dart' show errorMessage;
import '../../../shared/i18n/index.dart';
import '../../../shared/theme/tsundoku_tokens.dart';
import '../../../shared/ui/text_field.dart';
import '../../../shared/ui/toast.dart';
import 'detail_record_panel.dart';

class NotesSection extends ConsumerStatefulWidget {
  final String? notes;
  final Future<bool> Function(String) onSave;

  const NotesSection({super.key, required this.notes, required this.onSave});

  @override
  ConsumerState<NotesSection> createState() => _NotesSectionState();
}

class _NotesSectionState extends ConsumerState<NotesSection> {
  bool _editing = false;

  void _startEdit() => setState(() => _editing = true);

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(tProvider);
    final hasNotes = widget.notes?.trim().isNotEmpty ?? false;
    return DetailNotesPanel(
      onAction: _editing ? null : _startEdit,
      onEmptyTap: _editing || hasNotes ? null : _startEdit,
      editAction: hasNotes,
      child: _editing
          ? InlineNoteEditor(
              initialText: widget.notes ?? '',
              onSave: widget.onSave,
              onClose: () => setState(() => _editing = false),
            )
          : DetailNoteText(
              text: hasNotes ? widget.notes! : t.detail.notesPlaceholder,
              placeholder: !hasNotes,
              onTap: hasNotes ? _startEdit : null,
            ),
    );
  }
}

class DetailNotesPanel extends ConsumerWidget {
  const DetailNotesPanel({
    super.key,
    required this.child,
    this.onAction,
    this.onEmptyTap,
    this.editAction = false,
  });

  final Widget child;
  final VoidCallback? onAction;
  final VoidCallback? onEmptyTap;
  final bool editAction;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(tProvider);
    return DetailRecordPanel(
      title: t.detail.yourNotes,
      icon: LucideIcons.bookOpen,
      onEmptyTap: onEmptyTap,
      action: onAction == null
          ? null
          : DetailRecordIconButton(
              tooltip: editAction ? t.detailModal.edit : t.common.add,
              icon: editAction ? LucideIcons.pencil : LucideIcons.plus,
              onPressed: onAction,
            ),
      child: child,
    );
  }
}

class DetailNoteText extends StatelessWidget {
  const DetailNoteText({
    super.key,
    required this.text,
    this.onTap,
    this.placeholder = false,
  });

  final String text;
  final VoidCallback? onTap;
  final bool placeholder;

  @override
  Widget build(BuildContext context) {
    final theme = TsundokuTheme.of(context);
    final label = Text(
      text,
      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
        height: 1.5,
        color: placeholder ? theme.textMuted : theme.textPrimary,
      ),
    );
    if (onTap == null) return label;
    return InkWell(
      onTap: onTap,
      splashFactory: NoSplash.splashFactory,
      borderRadius: BorderRadius.circular(Workspace.tight),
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
      spacing: Workspace.related,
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
        DetailRecordEditorActions(
          cancelLabel: t.common.cancel,
          saveLabel: t.common.save,
          saving: _saving,
          onCancel: widget.onClose,
          onSave: changed ? _save : null,
        ),
      ],
    );
  }
}
