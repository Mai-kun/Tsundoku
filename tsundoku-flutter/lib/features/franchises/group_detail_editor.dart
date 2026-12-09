part of '../../views/franchise_group_detail_view.dart';

class _GroupRecords extends StatelessWidget {
  const _GroupRecords({
    required this.t,
    required this.group,
    required this.onAddNote,
    required this.onEditNote,
    required this.onDeleteNote,
    required this.onAddQuote,
    required this.onEditQuote,
    required this.onDeleteQuote,
  });

  final Translations t;
  final FranchiseDetails group;
  final VoidCallback onAddNote;
  final ValueChanged<FranchiseNote> onEditNote;
  final ValueChanged<FranchiseNote> onDeleteNote;
  final VoidCallback onAddQuote;
  final ValueChanged<FranchiseQuote> onEditQuote;
  final ValueChanged<FranchiseQuote> onDeleteQuote;

  @override
  Widget build(BuildContext context) {
    final theme = TsundokuTheme.of(context);
    final quotes = <String, List<FranchiseQuote>>{};
    for (final entry in group.quotes) {
      if (entry.quote.text.trim().isNotEmpty) {
        (quotes[entry.mediaId] ??= []).add(entry);
      }
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 16,
      children: [
        _GroupSection(
          title: t.detail.quotesTitle,
          icon: LucideIcons.quote,
          actions: [
            _GroupAction(
              label: t.detail.quotesAdd,
              icon: LucideIcons.plus,
              onPressed: onAddQuote,
            ),
          ],
          children: [
            if (quotes.isEmpty) Text(t.detail.quotesEmpty),
            for (final entries in quotes.values)
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 8,
                children: [
                  Text(
                    entries.first.memberTitle,
                    style: TextStyle(
                      color: theme.textPrimary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  for (final entry in entries)
                    _GroupRecord(
                      title: entry.quote.pageOrContext,
                      text: entry.quote.text,
                      editLabel: t.franchise.editQuote,
                      deleteLabel: t.detail.quotesDelete,
                      onEdit: entry.quote.id.isEmpty
                          ? null
                          : () => onEditQuote(entry),
                      onDelete: entry.quote.id.isEmpty
                          ? null
                          : () => onDeleteQuote(entry),
                    ),
                ],
              ),
          ],
        ),
        _GroupSection(
          title: t.detail.yourNotes,
          icon: LucideIcons.bookOpen,
          actions: [
            _GroupAction(
              label: t.franchise.addNote,
              icon: LucideIcons.plus,
              onPressed: onAddNote,
            ),
          ],
          children: [
            if (group.notes.isEmpty) Text(t.detail.notesHint),
            for (final note in group.notes)
              _GroupRecord(
                title: note.memberTitle,
                text: note.notes,
                editLabel: t.franchise.editNote,
                deleteLabel: t.common.delete,
                onEdit: () => onEditNote(note),
                onDelete: () => onDeleteNote(note),
              ),
          ],
        ),
      ],
    );
  }
}

class _GroupRecord extends StatelessWidget {
  const _GroupRecord({
    required this.title,
    required this.text,
    required this.editLabel,
    required this.deleteLabel,
    required this.onEdit,
    required this.onDelete,
  });

  final String? title;
  final String text;
  final String editLabel;
  final String deleteLabel;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;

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
              if (title?.trim().isNotEmpty ?? false)
                Text(
                  title!,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              SelectableText(text),
            ],
          ),
        ),
        if (onEdit != null)
          _GroupAction(
            label: editLabel,
            icon: LucideIcons.pencil,
            iconOnly: true,
            onPressed: onEdit,
          ),
        if (onDelete != null)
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

class _GroupRecordEditor extends StatefulWidget {
  const _GroupRecordEditor({
    super.key,
    required this.group,
    required this.t,
    required this.note,
    required this.quote,
    required this.isQuote,
  });

  final FranchiseDetails group;
  final Translations t;
  final FranchiseNote? note;
  final FranchiseQuote? quote;
  final bool isQuote;

  @override
  State<_GroupRecordEditor> createState() => _GroupRecordEditorState();
}

class _GroupRecordEditorState extends State<_GroupRecordEditor> {
  final _text = TextEditingController();
  final _position = TextEditingController();
  String? _memberId;

  String? get _fixedMember => widget.note?.mediaId ?? widget.quote?.mediaId;

  @override
  void initState() {
    super.initState();
    _memberId = _fixedMember;
    _text.text = widget.note?.notes ?? widget.quote?.quote.text ?? '';
    _position.text = widget.quote?.quote.pageOrContext ?? '';
  }

  @override
  void dispose() {
    _position.dispose();
    _text.dispose();
    super.dispose();
  }

  void _selectMember(String? memberId) => setState(() {
    _memberId = memberId;
    if (!widget.isQuote) {
      _text.text =
          widget.group.notes
              .where((note) => note.mediaId == memberId)
              .firstOrNull
              ?.notes ??
          '';
    }
  });

  @override
  Widget build(BuildContext context) {
    final t = widget.t;
    final title = widget.isQuote
        ? (widget.quote == null ? t.detail.quotesAdd : t.franchise.editQuote)
        : (widget.note == null ? t.franchise.addNote : t.franchise.editNote);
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
                onChanged: _selectMember,
              )
            else
              Text(widget.note?.memberTitle ?? widget.quote?.memberTitle ?? ''),
            TsundokuTextField(
              controller: _text,
              onChanged: (_) => setState(() {}),
              placeholder: widget.isQuote
                  ? t.detail.quotesPlaceholder
                  : t.detail.notesHint,
              minLines: 3,
              maxLines: 7,
            ),
            if (widget.isQuote)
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
