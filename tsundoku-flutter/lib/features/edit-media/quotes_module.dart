///
/// The caller owns the quote list and serializes it as quotesJson when saving.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import 'package:tsundoku_flutter/features/edit-media/module_card.dart';
import 'package:tsundoku_flutter/features/edit-media/module_types.dart';
import 'package:tsundoku_flutter/shared/types/models.dart';
import 'package:tsundoku_flutter/shared/i18n/index.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_tokens.dart';
import 'package:tsundoku_flutter/shared/ui/text_field.dart';

class QuotesModule extends ConsumerStatefulWidget {
  final bool flat;
  final bool showLabel;
  final List<QuoteDraft> quotes;

  final ValueChanged<List<QuoteDraft>>? onChange;

  const QuotesModule({
    super.key,
    this.flat = false,
    this.showLabel = true,
    required this.quotes,
    required this.onChange,
  });

  @override
  ConsumerState<QuotesModule> createState() => _QuotesModuleState();
}

class _QuotesModuleState extends ConsumerState<QuotesModule> {
  bool _isAdding = false;
  final TextEditingController _newText = TextEditingController();
  final TextEditingController _newContext = TextEditingController();
  String? _editingId;
  final TextEditingController _editText = TextEditingController();
  final TextEditingController _editContext = TextEditingController();

  void _commit(List<QuoteDraft> next) => widget.onChange?.call(next);

  void _addQuote() {
    final text = _newText.text.trim();
    if (text.isEmpty) return;
    _commit([
      ...widget.quotes,
      MediaQuote(
        id:
            DateTime.now().microsecondsSinceEpoch.toRadixString(36) +
            (widget.quotes.length.toString()),
        text: text,
        pageOrContext: _newContext.text.trim().isEmpty
            ? null
            : _newContext.text.trim(),
        createdAt: DateTime.now().toUtc().toIso8601String(),
      ),
    ]);
    setState(() {
      _newText.clear();
      _newContext.clear();
      _isAdding = false;
    });
  }

  void _startEditing(MediaQuote quote) {
    setState(() {
      _editingId = quote.id;
      _editText.text = quote.text;
      _editContext.text = quote.pageOrContext ?? '';
    });
  }

  void _commitEditing() {
    if (_editingId == null) return;
    final text = _editText.text.trim();
    if (text.isEmpty) return;
    _commit(
      widget.quotes
          .map(
            (quote) => quote.id == _editingId
                ? MediaQuote(
                    id: quote.id,
                    text: text,
                    pageOrContext: _editContext.text.trim().isEmpty
                        ? null
                        : _editContext.text.trim(),
                    createdAt: quote.createdAt,
                  )
                : quote,
          )
          .toList(),
    );
    setState(() => _editingId = null);
  }

  void _cancelEditing() {
    setState(() {
      _editingId = null;
      _editText.clear();
      _editContext.clear();
    });
  }

  void _removeQuote(String id) {
    _commit(
      List<QuoteDraft>.from(widget.quotes)..removeWhere((q) => q.id == id),
    );
    if (_editingId == id) _cancelEditing();
  }

  @override
  void dispose() {
    _newText.dispose();
    _newContext.dispose();
    _editText.dispose();
    _editContext.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(tProvider);
    final th = TsundokuTheme.of(context);
    final type = Theme.of(context).textTheme;
    final muted = type.bodySmall?.copyWith(color: th.textMuted);

    Widget fields({required bool editing}) {
      final text = editing ? _editText : _newText;
      final note = editing ? _editContext : _newContext;
      return Column(
        spacing: Workspace.related,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: text,
            onChanged: (_) => setState(() {}),
            minLines: editing ? 3 : 4,
            maxLines: editing ? 3 : 4,
            decoration: InputDecoration(hintText: t.detail.quotesPlaceholder),
          ),
          TsundokuTextField(
            controller: note,
            placeholder: t.detail.quotesContextPlaceholder,
          ),
          Wrap(
            alignment: WrapAlignment.end,
            spacing: Workspace.related,
            runSpacing: Workspace.related,
            children: [
              if (editing) ...[
                IconButton(
                  tooltip: t.detail.quotesCancel,
                  icon: const Icon(LucideIcons.x),
                  onPressed: _cancelEditing,
                ),
                IconButton(
                  tooltip: t.detail.quotesSave,
                  icon: const Icon(LucideIcons.check),
                  onPressed: text.text.trim().isEmpty ? null : _commitEditing,
                ),
              ] else ...[
                TextButton(
                  onPressed: () => setState(() {
                    _isAdding = false;
                    _newText.clear();
                    _newContext.clear();
                  }),
                  child: Text(t.detail.quotesCancel),
                ),
                FilledButton(
                  onPressed: text.text.trim().isEmpty ? null : _addQuote,
                  child: Text(t.detail.quotesSave),
                ),
              ],
            ],
          ),
        ],
      );
    }

    return ModuleCard(
      flat: widget.flat,
      showLabel: widget.showLabel,
      title: t.createModal.modules.quotes,
      count: widget.quotes.length,
      icon: const Icon(LucideIcons.quote, size: Workspace.iconSmall),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: th.gap,
        children: [
          if (_isAdding)
            fields(editing: false)
          else
            OutlinedButton.icon(
              onPressed: () => setState(() => _isAdding = true),
              icon: const Icon(LucideIcons.plus),
              label: Text(t.detail.quotesAdd),
            ),
          if (widget.quotes.isEmpty) Text(t.detail.quotesEmpty, style: muted),
          for (final quote in widget.quotes)
            if (_editingId == quote.id)
              fields(editing: true)
            else
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text.rich(
                    TextSpan(
                      children: [
                        const TextSpan(text: '“'),
                        TextSpan(text: quote.text),
                        const TextSpan(text: '”'),
                      ],
                    ),
                    style: type.bodyMedium?.copyWith(
                      fontStyle: FontStyle.italic,
                    ),
                  ),
                  Row(
                    spacing: Workspace.related,
                    children: [
                      Expanded(
                        child: quote.pageOrContext == null
                            ? const SizedBox.shrink()
                            : Text('— ${quote.pageOrContext}', style: muted),
                      ),
                      IconButton(
                        tooltip: t.detailModal.edit,
                        onPressed: () => _startEditing(quote),
                        icon: const Icon(LucideIcons.pencil),
                      ),
                      IconButton(
                        tooltip: t.detail.quotesDelete,
                        onPressed: () => _removeQuote(quote.id),
                        icon: Icon(LucideIcons.trash2, color: th.dangerText),
                      ),
                    ],
                  ),
                ],
              ),
        ],
      ),
    );
  }
}
