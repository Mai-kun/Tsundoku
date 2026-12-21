library;

import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../shared/api/api.dart';
import '../../../shared/i18n/index.dart';
import '../../../shared/theme/tsundoku_tokens.dart';
import '../../../shared/types/index.dart';
import '../../../shared/ui/text_field.dart';
import '../../../shared/ui/toast.dart';
import 'detail_record_panel.dart';

class QuotesSection extends ConsumerStatefulWidget {
  final MediaDetail media;

  final void Function(String nextJson)? onQuotesJsonChanged;
  final Future<void> Function(String nextJson)? onSaveQuotesJson;

  const QuotesSection({
    super.key,
    required this.media,
    this.onQuotesJsonChanged,
    this.onSaveQuotesJson,
  });

  @override
  ConsumerState<QuotesSection> createState() => _QuotesSectionState();
}

class _QuotesSectionState extends ConsumerState<QuotesSection> {
  List<MediaQuote> _quotes = <MediaQuote>[];
  bool _isAdding = false;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _quotes = _parseQuotes(widget.media.quotesJson);
  }

  @override
  void didUpdateWidget(covariant QuotesSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.media.quotesJson != oldWidget.media.quotesJson) {
      _quotes = _parseQuotes(widget.media.quotesJson);
    }
  }

  List<MediaQuote> _parseQuotes(String? json) {
    if (json == null || json.isEmpty) return [];
    try {
      final parsed = jsonDecode(json);
      if (parsed is! List) return [];
      return parsed
          .whereType<Map<String, dynamic>>()
          .map(MediaQuote.fromJson)
          .toList();
    } catch (_) {
      return [];
    }
  }

  String _encodeQuotes(List<MediaQuote> quotes) => jsonEncode([
    for (final q in quotes)
      {
        'id': q.id,
        'text': q.text,
        if (q.pageOrContext != null) 'pageOrContext': q.pageOrContext,
        'createdAt': q.createdAt,
      },
  ]);

  Future<void> _writeQuotes(String json) async {
    if (widget.onSaveQuotesJson case final save?) {
      await save(json);
      return;
    }
    await ref
        .read(apiClientProvider)
        .updateMedia(
          widget.media.id,
          UpdateMediaPayload(quotesJson: json),
          cycleToken: widget.media.cycleToken,
        );
  }

  Future<void> _handleSave(String text, String? position) async {
    if (text.isEmpty || _isSaving) return;

    final newQuote = MediaQuote(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      text: text,
      pageOrContext: position,
      createdAt: DateTime.now().toUtc().toIso8601String(),
    );

    final previousJson = widget.media.quotesJson;
    final update = widget.onQuotesJsonChanged;
    final nextQuotes = [newQuote, ..._quotes];
    final nextJson = _encodeQuotes(nextQuotes);

    setState(() {
      _quotes = nextQuotes;
      _isAdding = false;
      _isSaving = true;
    });
    update?.call(nextJson);

    try {
      await _writeQuotes(nextJson);
    } catch (error) {
      update?.call(previousJson ?? '');
      if (!mounted) return;
      setState(() => _quotes = _parseQuotes(previousJson));
      _errorToast(error);
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _handleDelete(String id) async {
    if (_isSaving) return;
    final previousJson = widget.media.quotesJson;
    final update = widget.onQuotesJsonChanged;
    final nextQuotes = _quotes.where((q) => q.id != id).toList();
    final nextJson = _encodeQuotes(nextQuotes);

    setState(() {
      _isSaving = true;
      _quotes = nextQuotes;
    });
    update?.call(nextJson);

    try {
      await _writeQuotes(nextJson);
    } catch (error) {
      update?.call(previousJson ?? '');
      if (!mounted) return;
      setState(() => _quotes = _parseQuotes(previousJson));
      _errorToast(error);
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  void _errorToast(Object error) {
    final t = ref.read(tProvider);
    final locale = ref.read(i18nProvider);
    showToast(
      ref,
      ToastOptions(
        title: t.toast.actionFailed,
        description: errorMessage(error, locale),
        type: ToastType.error,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(tProvider);
    final th = TsundokuTheme.of(context);

    final empty = _quotes.isEmpty && !_isAdding;
    void toggleEditor() => setState(() => _isAdding = !_isAdding);
    return DetailQuotePanel(
      count: _quotes.length,
      onAdd: _isAdding || _isSaving ? null : toggleEditor,
      onEmptyTap: empty && !_isSaving ? toggleEditor : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_isAdding)
            InlineQuoteEditor(onSave: _handleSave, onCancel: toggleEditor)
          else if (empty)
            Text(
              t.detail.quotesEmpty,
              style: TextStyle(fontSize: 14, color: th.textMuted),
            ),
          for (final quote in _quotes)
            DetailQuoteCard(
              quote: quote,
              onDelete: () => _handleDelete(quote.id),
            ),
        ],
      ),
    );
  }
}

class DetailQuotePanel extends ConsumerWidget {
  const DetailQuotePanel({
    super.key,
    required this.count,
    required this.child,
    this.onAdd,
    this.onEmptyTap,
  });

  final int count;
  final Widget child;
  final VoidCallback? onAdd;
  final VoidCallback? onEmptyTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(tProvider);
    return DetailRecordPanel(
      title: t.detail.quotesTitle,
      icon: LucideIcons.quote,
      iconColor: TsundokuTheme.of(context).warning,
      count: count,
      onEmptyTap: onEmptyTap,
      action: onAdd == null
          ? null
          : DetailRecordIconButton(
              tooltip: t.detail.quotesAdd,
              icon: LucideIcons.plus,
              backgroundColor: Colors.transparent,
              onPressed: onAdd,
            ),
      child: child,
    );
  }
}

class InlineQuoteEditor extends ConsumerStatefulWidget {
  const InlineQuoteEditor({
    super.key,
    required this.onSave,
    required this.onCancel,
    this.quote,
    this.member,
    this.saving = false,
    this.saveEnabled = true,
  });

  final Future<void> Function(String text, String? position) onSave;
  final VoidCallback onCancel;
  final MediaQuote? quote;
  final Widget? member;
  final bool saving;
  final bool saveEnabled;

  @override
  ConsumerState<InlineQuoteEditor> createState() => _InlineQuoteEditorState();
}

class _InlineQuoteEditorState extends ConsumerState<InlineQuoteEditor> {
  late final _text = TextEditingController(text: widget.quote?.text ?? '');
  late final _position = TextEditingController(
    text: widget.quote?.pageOrContext ?? '',
  );

  @override
  void dispose() {
    _text.dispose();
    _position.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(tProvider);
    final text = _text.text.trim();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        ?widget.member,
        TsundokuTextField(
          controller: _text,
          autofocus: true,
          multiline: true,
          minLines: 3,
          maxLines: 3,
          placeholder: t.detail.quotesPlaceholder,
          enabled: !widget.saving,
          onChanged: (_) => setState(() {}),
        ),
        TsundokuTextField(
          controller: _position,
          height: 32,
          placeholder: t.detail.quotesContextPlaceholder,
          enabled: !widget.saving,
        ),
        DetailRecordEditorActions(
          cancelLabel: t.detail.quotesCancel,
          saveLabel: t.detail.quotesSave,
          onCancel: widget.onCancel,
          saving: widget.saving,
          onSave: text.isEmpty || !widget.saveEnabled
              ? null
              : () {
                  final position = _position.text.trim();
                  widget.onSave(text, position.isEmpty ? null : position);
                },
        ),
      ],
    );
  }
}

class DetailQuoteCard extends ConsumerStatefulWidget {
  final MediaQuote quote;
  final String? memberTitle;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;

  const DetailQuoteCard({
    super.key,
    required this.quote,
    this.memberTitle,
    this.onEdit,
    this.onDelete,
  });

  @override
  ConsumerState<DetailQuoteCard> createState() => _QuoteCardState();
}

class _QuoteCardState extends ConsumerState<DetailQuoteCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(tProvider);
    final th = TsundokuTheme.of(context);
    return Container(
      margin: const EdgeInsets.only(top: 10), // space-y-2.5
      padding: const EdgeInsets.all(14), // p-3.5
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8), // rounded-lg
        border: Border.all(
          color: _hovered
              ? th.borderStrong
              : Colors.white.withValues(alpha: 0.07),
        ),
        color: _hovered ? th.bgHover : Colors.white.withValues(alpha: 0.02),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (widget.memberTitle case final title?)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12, color: th.textMuted),
                    ),
                  ),
                Text.rich(
                  TextSpan(
                    children: [
                      const TextSpan(
                        text: '“',
                        style: TextStyle(
                          fontSize: 16, // text-base
                          height: 1.0, // leading-none
                          color: Color(0x66FBBF24), // amber-400/40
                        ),
                      ),
                      TextSpan(
                        text: ' ${widget.quote.text} ',
                        style: TextStyle(
                          fontSize: 14, // text-sm
                          height: 1.625, // leading-relaxed
                          fontStyle: FontStyle.italic, // italic
                          color: const Color(0xFFE2E8F0), // text-slate-200
                        ),
                      ),
                      const TextSpan(
                        text: '”',
                        style: TextStyle(
                          fontSize: 16,
                          height: 1.0,
                          color: Color(0x66FBBF24),
                        ),
                      ),
                    ],
                  ),
                ),
                if (widget.quote.pageOrContext != null &&
                    widget.quote.pageOrContext!.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 6), // space-y-1.5
                    child: Text(
                      '— ${widget.quote.pageOrContext}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12, // text-xs
                        fontWeight: FontWeight.w500, // font-medium
                        color: Color(0xFFFCD34D), // text-amber-300
                      ),
                    ),
                  ),
              ],
            ),
          ),
          if (widget.onEdit case final edit?)
            IconButton(
              tooltip: t.detailModal.edit,
              visualDensity: VisualDensity.compact,
              icon: Icon(LucideIcons.pencil, size: 15, color: th.textMuted),
              onPressed: edit,
            ),
          if (widget.onDelete case final delete?)
            MouseRegion(
              onEnter: (_) => setState(() => _hovered = true),
              onExit: (_) => setState(() => _hovered = false),
              child: IconButton(
                tooltip: t.detail.quotesDeleteConfirmBtn,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints.tightFor(
                  width: 32,
                  height: 32,
                ),
                icon: Icon(
                  LucideIcons.trash2,
                  size: 15,
                  color: _hovered ? th.danger : th.textMuted,
                ),
                onPressed: delete,
              ),
            ),
        ],
      ),
    );
  }
}
