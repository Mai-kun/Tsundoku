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
  bool _hoveredQuote = false;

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
    await ref.read(apiClientProvider).updateMedia(
      widget.media.id,
      UpdateMediaPayload(quotesJson: json),
    );
  }

  Future<void> _handleSave(
    TextEditingController textController,
    TextEditingController contextController,
  ) async {
    final text = textController.text.trim();
    if (text.isEmpty || _isSaving) return;

    final newQuote = MediaQuote(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      text: text,
      pageOrContext: contextController.text.trim().isEmpty
          ? null
          : contextController.text.trim(),
      createdAt: DateTime.now().toUtc().toIso8601String(),
    );

    final previousJson = widget.media.quotesJson;
    final update = widget.onQuotesJsonChanged;
    final nextQuotes = [newQuote, ..._quotes];
    final nextJson = _encodeQuotes(nextQuotes);

    setState(() {
      _quotes = nextQuotes;
      textController.clear();
      contextController.clear();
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

    if (_quotes.isEmpty && !_isAdding) {
      return MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hoveredQuote = true),
        onExit: (_) => setState(() => _hoveredQuote = false),
        child: GestureDetector(
          onTap: () => setState(() => _isAdding = true),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            curve: Curves.easeOutCubic,
            constraints: const BoxConstraints(minHeight: 140), // min-h-[140px]
            padding: const EdgeInsets.all(20), // p-5
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12), // rounded-xl
              border: Border.all(
                color: _hoveredQuote
                    ? const Color(0x4DFBBF24) // hover:border-amber-400/30
                    : Colors.white.withAlpha(26), // border-white/10
              ),
              color: _hoveredQuote
                  ? th.bgHover
                  : th.bgSurface.withAlpha(128), // panel-line/50
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AnimatedScale(
                  duration: const Duration(milliseconds: 200),
                  curve: Curves.easeOutCubic,
                  scale: _hoveredQuote ? 1.05 : 1.0, // group-hover:scale-105
                  child: Container(
                    width: 40, // size-10
                    height: 40,
                    margin: const EdgeInsets.only(bottom: 12), // mb-3
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(12), // rounded-xl
                      color: const Color(0x1AFBBF24), // bg-amber-400/10
                    ),
                    child: const Icon(
                      LucideIcons.quote,
                      size: 18,
                      color: Color(0xFFFBBF24),
                    ), // text-amber-400
                  ),
                ),
                Text(
                  t.detail.quotesTitle.toUpperCase(),
                  style: const TextStyle(
                    fontSize: 12, // text-xs
                    fontWeight: FontWeight.w700, // font-bold
                    letterSpacing: 0.6, // tracking-wider
                    color: Color(0xFFCBD5E1), // text-slate-300
                  ),
                ),
                const SizedBox(height: 8), // mt-2
                Text(
                  t.detail.quotesEmpty,
                  style: TextStyle(
                    fontSize: 14, // text-sm
                    height: 1.625, // leading-relaxed
                    color: th.textMuted.withAlpha(178), // text-muted/70
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return DetailQuotePanel(
      count: _quotes.length,
      onAdd: () => setState(() => _isAdding = !_isAdding),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_isAdding)
            _AddQuoteForm(
              t: t,
              th: th,
              isSaving: _isSaving,
              onSave: _handleSave,
              onCancel: () => setState(() => _isAdding = false),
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
    required this.onAdd,
  });

  final int count;
  final Widget child;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(tProvider);
    final th = TsundokuTheme.of(context);
    return Container(
      padding: const EdgeInsets.all(20), // p-5
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12), // rounded-xl
        border: Border.all(color: Colors.white.withAlpha(15)), // /[0.06]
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
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                LucideIcons.quote,
                size: 16,
                color: Color(0xFFFBBF24),
              ), // text-amber-400
              const SizedBox(width: 8), // gap-2
              Expanded(
                child: Row(
                  children: [
                    Flexible(
                      child: Text(
                        t.detail.quotesTitle.toUpperCase(),
                        style: const TextStyle(
                          fontSize: 12, // text-xs
                          fontWeight: FontWeight.w700, // font-bold
                          letterSpacing: 0.6, // tracking-wider
                          color: Color(0xFFCBD5E1), // text-slate-300
                        ),
                      ),
                    ),
                    if (count > 0) ...[
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ), // px-2 py-0.5
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(999),
                          color: const Color(0x1AFBBF24), // amber-400/10
                        ),
                        child: Text(
                          '$count',
                          style: const TextStyle(
                            fontFeatures: [FontFeature.tabularFigures()],
                            fontSize: 11, // text-[11px]
                            fontWeight: FontWeight.w600, // font-semibold
                            color: Color(0xFFFBBF24), // text-amber-400
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              _AddQuoteButton(label: t.detail.quotesAdd, th: th, onTap: onAdd),
            ],
          ),
          const SizedBox(height: 14),
          child,
        ],
      ),
    );
  }
}

class _AddQuoteButton extends StatefulWidget {
  final String label;
  final TsundokuTheme th;
  final VoidCallback onTap;

  const _AddQuoteButton({
    required this.label,
    required this.th,
    required this.onTap,
  });

  @override
  State<_AddQuoteButton> createState() => _AddQuoteButtonState();
}

class _AddQuoteButtonState extends State<_AddQuoteButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: widget.label,
      child: Semantics(
        button: true,
        label: widget.label,
        child: MouseRegion(
          onEnter: (_) => setState(() => _hovered = true),
          onExit: (_) => setState(() => _hovered = false),
          child: GestureDetector(
            onTap: widget.onTap,
            child: Container(
              width: 28, // size-7
              height: 28,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(8), // rounded-lg
                border: Border.all(
                  color: _hovered
                      ? const Color(0x66FBBF24) // hover:border-amber-400/40
                      : Colors.white.withAlpha(26), // border-white/10
                ),
                color: _hovered
                    ? const Color(0x1AFBBF24) // hover:bg-amber-400/10
                    : Colors.white.withAlpha(10), // bg-white/[0.04]
              ),
              child: Icon(
                LucideIcons.plus,
                size: 15,
                color: _hovered
                    ? const Color(0xFFFBBF24) // hover:text-amber-400
                    : widget.th.textMuted,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _AddQuoteForm extends StatefulWidget {
  final Translations t;
  final TsundokuTheme th;
  final bool isSaving;
  final Future<void> Function(
    TextEditingController text,
    TextEditingController context,
  )
  onSave;
  final VoidCallback onCancel;

  const _AddQuoteForm({
    required this.t,
    required this.th,
    required this.isSaving,
    required this.onSave,
    required this.onCancel,
  });

  @override
  State<_AddQuoteForm> createState() => _AddQuoteFormState();
}

class _AddQuoteFormState extends State<_AddQuoteForm> {
  final TextEditingController _text = TextEditingController();
  final TextEditingController _context = TextEditingController();

  @override
  void dispose() {
    _text.dispose();
    _context.dispose();
    super.dispose();
  }

  bool get _canSave => _text.text.trim().isNotEmpty && !widget.isSaving;

  @override
  Widget build(BuildContext context) {
    final t = widget.t;
    final th = widget.th;
    final contextField = TsundokuTextField(
      controller: _context,
      height: 32,
      style: TextStyle(fontSize: 12, color: th.textPrimary),
      placeholder: t.detail.quotesContextPlaceholder,
      hintStyle: TextStyle(fontSize: 12, color: th.textMuted.withAlpha(153)),
      backgroundColor: Colors.black.withAlpha(51),
      borderColor: Colors.white.withAlpha(26),
      focusedBorderColor: const Color(0x99FBBF24),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12),
    );
    final actions = Wrap(
      alignment: WrapAlignment.end,
      spacing: 8,
      runSpacing: 4,
      children: [
        _CancelButton(t: t, th: th, onTap: widget.onCancel),
        _SaveButton(
          t: t,
          enabled: _canSave,
          onTap: () => widget.onSave(_text, _context),
        ),
      ],
    );
    return Container(
      margin: const EdgeInsets.only(top: 14), // space-y-3.5
      padding: const EdgeInsets.all(14), // p-3.5
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8), // rounded-lg
        border: Border.all(
          color: const Color(0x33FBBF24),
        ), // border-amber-400/20
        color: Colors.black.withAlpha(64), // bg-black/25
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: _text,
            autofocus: true, // use:focusOnMount
            maxLines: 3,
            minLines: 3,
            onChanged: (_) => setState(() {}),
            style: TextStyle(
              fontSize: 14, // text-sm
              height: 1.625, // leading-relaxed
              color: th.textPrimary, // text-ink
            ),
            decoration: InputDecoration(
              hintText: t.detail.quotesPlaceholder,
              hintStyle: TextStyle(
                color: th.textMuted.withAlpha(153),
              ), // placeholder muted/60
              filled: true,
              fillColor: Colors.black.withAlpha(51), // bg-black/20
              contentPadding: const EdgeInsets.all(12), // p-3
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: BorderSide(
                  color: Colors.white.withAlpha(26),
                ), // /10
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: BorderSide(color: Colors.white.withAlpha(26)),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: const BorderSide(
                  color: Color(0x99FBBF24),
                ), // amber-400/60
              ),
            ),
          ),
          const SizedBox(height: 12), // space-y-3
          LayoutBuilder(
            builder: (context, constraints) => constraints.maxWidth >= 280
                ? Row(
                    spacing: 10,
                    children: [Expanded(child: contextField), actions],
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 8,
                    children: [contextField, actions],
                  ),
          ),
        ],
      ),
    );
  }
}

class _CancelButton extends StatefulWidget {
  final Translations t;
  final TsundokuTheme th;
  final VoidCallback onTap;

  const _CancelButton({required this.t, required this.th, required this.onTap});

  @override
  State<_CancelButton> createState() => _CancelButtonState();
}

class _CancelButtonState extends State<_CancelButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: 12,
            vertical: 6,
          ), // px-3 py-1.5
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            color: _hovered ? Theme.of(context).hoverColor : Colors.transparent,
          ),
          child: Text(
            widget.t.detail.quotesCancel,
            style: TextStyle(
              fontSize: 12, // text-xs
              color: _hovered
                  ? widget
                        .th
                        .textPrimary // hover:text-ink
                  : widget.th.textMuted,
            ),
          ),
        ),
      ),
    );
  }
}

class _SaveButton extends StatelessWidget {
  final Translations t;
  final bool enabled;
  final VoidCallback onTap;

  const _SaveButton({
    required this.t,
    required this.enabled,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: enabled ? onTap : null,
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 6,
        ), // px-3.5 py-1.5
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(8),
          color: enabled
              ? const Color(0xE6FBBF24) // bg-amber-400/90
              : const Color(0x80FBBF24), // disabled:opacity-50
        ),
        child: Text(
          t.detail.quotesSave,
          style: const TextStyle(
            fontSize: 12, // text-xs
            fontWeight: FontWeight.w600, // font-semibold
            color: Colors.black, // text-black
          ),
        ),
      ),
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
