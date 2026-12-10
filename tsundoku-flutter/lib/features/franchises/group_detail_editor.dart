part of '../../views/franchise_group_detail_view.dart';

class _GroupRecords extends StatefulWidget {
  const _GroupRecords({
    super.key,
    required this.t,
    required this.group,
    required this.busy,
    required this.onSaveNote,
    required this.onDeleteNote,
    required this.onSaveQuote,
    required this.onDeleteQuote,
  });

  final Translations t;
  final FranchiseDetails group;
  final Set<String> busy;
  final Future<bool> Function(String memberId, String text) onSaveNote;
  final ValueChanged<FranchiseNote> onDeleteNote;
  final Future<bool> Function(_RecordInput input, String? quoteId) onSaveQuote;
  final ValueChanged<FranchiseQuote> onDeleteQuote;

  @override
  State<_GroupRecords> createState() => _GroupRecordsState();
}

class _GroupRecordsState extends State<_GroupRecords> {
  bool _editingQuote = false;
  bool _savingQuote = false;
  FranchiseQuote? _quote;
  String? _memberId;

  void _editQuote([FranchiseQuote? quote]) => setState(() {
    _editingQuote = true;
    _quote = quote;
    _memberId = quote?.mediaId;
  });

  Future<void> _saveQuote(String text, String? position) async {
    final memberId = _memberId;
    if (memberId == null || _savingQuote || widget.busy.contains(memberId)) {
      return;
    }
    setState(() => _savingQuote = true);
    var saved = false;
    try {
      saved = await widget.onSaveQuote(
        _RecordInput(memberId, text, position),
        _quote?.quote.id,
      );
    } finally {
      if (mounted) {
        setState(() {
          _savingQuote = false;
          if (saved) _editingQuote = false;
        });
      }
    }
  }

  Widget _quoteEditor() {
    final t = widget.t;
    final edited = _quote;
    final members = widget.group.members;
    final memberExists = members.any((member) => member.id == _memberId);
    return InlineQuoteEditor(
      quote: edited?.quote,
      member: edited == null
          ? TsundokuSelect<String>(
              id: 'franchise-quote-member',
              label: t.franchise.chooseMember,
              placeholder: t.franchise.chooseMember,
              value: memberExists ? _memberId! : '',
              disabled: _savingQuote,
              options: [
                for (final member in members)
                  PopoverOption(value: member.id, label: member.title),
              ],
              onChange: (id) => setState(() => _memberId = id),
            )
          : Text(
              edited.memberTitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
      saving: _savingQuote,
      saveEnabled: memberExists && !widget.busy.contains(_memberId),
      onSave: _saveQuote,
      onCancel: () => setState(() => _editingQuote = false),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.t;
    final group = widget.group;
    final quotes = group.quotes
        .where((entry) => entry.quote.text.trim().isNotEmpty)
        .toList();
    return DetailRecordsLayout(
      quotes: DetailQuotePanel(
        count: quotes.length,
        onAdd: _editingQuote || group.members.isEmpty ? null : _editQuote,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 8,
          children: [
            if (_editingQuote)
              _quoteEditor()
            else if (quotes.isEmpty)
              DetailNoteText(text: t.detail.quotesEmpty),
            for (final (index, entry) in quotes.indexed)
              if (!_editingQuote ||
                  entry.mediaId != _quote?.mediaId ||
                  entry.quote.id != _quote?.quote.id)
                DetailQuoteCard(
                  key: ValueKey((entry.mediaId, entry.quote.id, index)),
                  quote: entry.quote,
                  memberTitle: entry.memberTitle,
                  onEdit: _editingQuote || entry.quote.id.isEmpty
                      ? null
                      : () => _editQuote(entry),
                  onDelete: _editingQuote || entry.quote.id.isEmpty
                      ? null
                      : () => widget.onDeleteQuote(entry),
                ),
          ],
        ),
      ),
      notes: _GroupNotes(
        t: t,
        group: group,
        busy: widget.busy,
        onSaveNote: widget.onSaveNote,
        onDeleteNote: widget.onDeleteNote,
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
      onAction: member == null && members.isNotEmpty ? _add : null,
      editAction: members.length == 1 && notes.isNotEmpty,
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
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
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
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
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
