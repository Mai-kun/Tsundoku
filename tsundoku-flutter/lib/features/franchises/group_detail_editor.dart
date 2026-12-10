part of '../../views/franchise_group_detail_view.dart';

class _GroupRecords extends StatelessWidget {
  const _GroupRecords({
    required this.t,
    required this.group,
    required this.busy,
    required this.onSaveNote,
    required this.onDeleteNote,
    required this.onAddQuote,
    required this.onEditQuote,
    required this.onDeleteQuote,
  });

  final Translations t;
  final FranchiseDetails group;
  final Set<String> busy;
  final Future<bool> Function(String memberId, String text) onSaveNote;
  final ValueChanged<FranchiseNote> onDeleteNote;
  final VoidCallback onAddQuote;
  final ValueChanged<FranchiseQuote> onEditQuote;
  final ValueChanged<FranchiseQuote> onDeleteQuote;

  @override
  Widget build(BuildContext context) {
    final quotes = group.quotes
        .where((entry) => entry.quote.text.trim().isNotEmpty)
        .toList();
    return DetailRecordsLayout(
      quotes: DetailQuotePanel(
        count: quotes.length,
        onAdd: onAddQuote,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 8,
          children: [
            if (quotes.isEmpty) DetailNoteText(text: t.detail.quotesEmpty),
            for (final (index, entry) in quotes.indexed)
              DetailQuoteCard(
                key: ValueKey((entry.mediaId, entry.quote.id, index)),
                quote: entry.quote,
                memberTitle: entry.memberTitle,
                onEdit: entry.quote.id.isEmpty
                    ? null
                    : () => onEditQuote(entry),
                onDelete: entry.quote.id.isEmpty
                    ? null
                    : () => onDeleteQuote(entry),
              ),
          ],
        ),
      ),
      notes: _GroupNotes(
        t: t,
        group: group,
        busy: busy,
        onSaveNote: onSaveNote,
        onDeleteNote: onDeleteNote,
      ),
    );
  }
}

class _GroupNotes extends StatefulWidget {
  const _GroupNotes({
    required this.t,
    required this.group,
    required this.busy,
    required this.onSaveNote,
    required this.onDeleteNote,
  });

  final Translations t;
  final FranchiseDetails group;
  final Set<String> busy;
  final Future<bool> Function(String memberId, String text) onSaveNote;
  final ValueChanged<FranchiseNote> onDeleteNote;

  @override
  State<_GroupNotes> createState() => _GroupNotesState();
}

class _GroupNotesState extends State<_GroupNotes> {
  String? _memberId;
  bool _chooseMember = false;

  void _edit(String memberId, {bool chooseMember = false}) => setState(() {
    _memberId = memberId;
    _chooseMember = chooseMember;
  });

  void _add() {
    final notedMembers = widget.group.notes.map((note) => note.mediaId).toSet();
    final members = widget.group.members;
    final member =
        members
            .where((member) => !notedMembers.contains(member.id))
            .firstOrNull ??
        members.first;
    _edit(member.id, chooseMember: members.length > 1);
  }

  Widget _editor(String memberId, String initialText) => InlineNoteEditor(
    key: ValueKey(memberId),
    initialText: initialText,
    onSave: (text) async {
      final saved = await widget.onSaveNote(memberId, text);
      if (saved && mounted) _close(memberId);
      return saved;
    },
    onClose: () => _close(memberId),
  );

  void _close(String memberId) {
    if (_memberId == memberId) setState(() => _memberId = null);
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.t;
    final members = widget.group.members;
    final notes = widget.group.notes;
    final member = members
        .where((member) => member.id == _memberId)
        .firstOrNull;
    final existing = notes
        .where((note) => note.mediaId == member?.id)
        .firstOrNull;
    final adding = member != null && (_chooseMember || existing == null);
    return DetailNotesPanel(
      onAdd: member == null && members.isNotEmpty ? _add : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          if (adding) ...[
            if (_chooseMember)
              TsundokuSelect<String>(
                id: 'franchise-note-member',
                label: t.franchise.chooseMember,
                value: member.id,
                disabled: widget.busy.contains(member.id),
                options: [
                  for (final part in members)
                    PopoverOption(value: part.id, label: part.title),
                ],
                onChange: (id) => _edit(id, chooseMember: true),
              ),
            _editor(member.id, existing?.notes ?? ''),
          ],
          if (notes.isEmpty && !adding)
            DetailNoteText(
              text: t.detail.notesHint,
              onTap: members.isNotEmpty ? _add : null,
            ),
          for (final note in notes)
            if (note.mediaId != member?.id)
              _GroupNote(
                title: note.memberTitle,
                text: note.notes,
                editLabel: t.franchise.editNote,
                deleteLabel: t.common.delete,
                onEdit: () => _edit(note.mediaId),
                onDelete: () => widget.onDeleteNote(note),
              )
            else if (!adding) ...[
              Text(
                note.memberTitle,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              _editor(note.mediaId, note.notes),
            ],
        ],
      ),
    );
  }
}

class _GroupNote extends StatelessWidget {
  const _GroupNote({
    required this.title,
    required this.text,
    required this.editLabel,
    required this.deleteLabel,
    required this.onEdit,
    required this.onDelete,
  });

  final String title;
  final String text;
  final String editLabel;
  final String deleteLabel;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      border: Border(
        top: BorderSide(color: TsundokuTheme.of(context).borderSubtle),
      ),
    ),
    padding: const EdgeInsets.only(top: 6),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 6,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 4,
            children: [
              Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
              DetailNoteText(text: text, onTap: onEdit),
            ],
          ),
        ),
        _GroupAction(
          label: editLabel,
          icon: LucideIcons.pencil,
          iconOnly: true,
          onPressed: onEdit,
        ),
        _GroupAction(
          label: deleteLabel,
          icon: LucideIcons.trash2,
          iconOnly: true,
          onPressed: onDelete,
        ),
      ],
    ),
  );
}

class _RecordInput {
  const _RecordInput(this.memberId, this.text, this.position);

  final String memberId;
  final String text;
  final String? position;
}

class _GroupQuoteEditor extends StatefulWidget {
  const _GroupQuoteEditor({
    super.key,
    required this.group,
    required this.t,
    required this.quote,
  });

  final FranchiseDetails group;
  final Translations t;
  final FranchiseQuote? quote;

  @override
  State<_GroupQuoteEditor> createState() => _GroupQuoteEditorState();
}

class _GroupQuoteEditorState extends State<_GroupQuoteEditor> {
  final _text = TextEditingController();
  final _position = TextEditingController();
  String? _memberId;

  String? get _fixedMember => widget.quote?.mediaId;

  @override
  void initState() {
    super.initState();
    _memberId = _fixedMember;
    _text.text = widget.quote?.quote.text ?? '';
    _position.text = widget.quote?.quote.pageOrContext ?? '';
  }

  @override
  void dispose() {
    _position.dispose();
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.t;
    final title = widget.quote == null
        ? t.detail.quotesAdd
        : t.franchise.editQuote;
    final position = _position.text.trim();
    return AlertDialog(
      title: Text(title),
      scrollable: true,
      content: SizedBox(
        width: 440,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          spacing: 10,
          children: [
            if (_fixedMember == null)
              DropdownButton<String>(
                key: const ValueKey('franchise-record-member'),
                hint: Text(t.franchise.chooseMember),
                value: _memberId,
                isExpanded: true,
                items: [
                  for (final member in widget.group.members)
                    DropdownMenuItem(
                      value: member.id,
                      child: Text(
                        member.title,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: (id) => setState(() => _memberId = id),
              )
            else
              Text(widget.quote?.memberTitle ?? ''),
            TsundokuTextField(
              controller: _text,
              onChanged: (_) => setState(() {}),
              placeholder: t.detail.quotesPlaceholder,
              minLines: 3,
              maxLines: 7,
            ),
            TsundokuTextField(
              controller: _position,
              onChanged: (_) => setState(() {}),
              placeholder: t.detail.quotesContextPlaceholder,
            ),
          ],
        ),
      ),
      actions: [
        _GroupAction(
          label: t.common.cancel,
          onPressed: () => Navigator.pop(context),
        ),
        _GroupAction(
          label: t.common.save,
          variant: ButtonVariant.primary,
          onPressed: _memberId == null || _text.text.trim().isEmpty
              ? null
              : () => Navigator.pop(
                  context,
                  _RecordInput(
                    _memberId!,
                    _text.text.trim(),
                    position.isEmpty ? null : position,
                  ),
                ),
        ),
      ],
    );
  }
}
