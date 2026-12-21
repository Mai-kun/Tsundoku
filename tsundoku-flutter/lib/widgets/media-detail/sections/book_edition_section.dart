library;

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../shared/i18n/index.dart';
import '../../../shared/platform/platform.dart';
import '../../../shared/theme/tsundoku_tokens.dart';
import '../../../shared/types/index.dart';
import '../../../shared/ui/toast.dart';

class BookEditionSection extends ConsumerStatefulWidget {
  final MediaDetail media;

  const BookEditionSection({super.key, required this.media});

  @override
  ConsumerState<BookEditionSection> createState() => _BookEditionSectionState();
}

class _BookEditionSectionState extends ConsumerState<BookEditionSection> {
  bool _copied = false;
  Timer? _copyTimeout;

  @override
  void dispose() {
    _copyTimeout?.cancel();
    super.dispose();
  }

  void _copyIsbn() {
    final isbn = widget.media.isbn;
    if (isbn == null || isbn.isEmpty) return;
    unawaited(
      platformService.copyText(isbn).then((_) {
        final t = ref.read(tProvider);
        if (!mounted) return;
        setState(() => _copied = true);
        showToast(
          ref,
          ToastOptions(
            title: t.mediaDetailUi.bookEdition.isbnCopied,
            description: t.toast.descCopied,
          ),
        );
        _copyTimeout?.cancel();
        _copyTimeout = Timer(const Duration(milliseconds: 2000), () {
          if (mounted) setState(() => _copied = false);
        });
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final th = TsundokuTheme.of(context);
    final t = ref.watch(tProvider);
    final edition = t.mediaDetailUi.bookEdition;
    final media = widget.media;

    final rows = <({String label, String value})>[
      if (media.studio?.trim().isNotEmpty ?? false)
        (label: edition.publisher, value: media.studio!.trim()),
      if ((media.totalPages ?? 0) > 0)
        (
          label: edition.totalPages,
          value: edition.pageCount(count: media.totalPages!),
        ),
      if (media.releaseYear != null)
        (label: edition.published, value: '${media.releaseYear}'),
      if (media.originalLanguage?.isNotEmpty ?? false)
        (label: edition.language, value: media.originalLanguage!.toUpperCase()),
      (
        label: t.detail.formatLabel,
        value: media.userPlatform?.trim().isNotEmpty ?? false
            ? media.userPlatform!.trim()
            : (media.format != null && media.format != 'book'
                  ? media.format!
                  : edition.defaultFormat),
      ),
    ];

    return Container(
      padding: const EdgeInsets.all(Workspace.inset), // p-5
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12), // rounded-xl
        border: Border.all(color: th.borderSubtle),
        color: th.bgSurface, // panel-line
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                LucideIcons.library,
                size: 16,
                color: th.accentSoft,
              ),
              const SizedBox(width: 8), // gap-2
              Text(
                edition.heading.toUpperCase(),
                style: TextStyle(
                  fontSize: 12, // text-xs
                  fontWeight: FontWeight.w700, // font-bold
                  letterSpacing: 0.6, // tracking-wider
                  color: th.textPrimary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12), // space-y-3
          // grid grid-cols-2 gap-2.
          LayoutBuilder(
            builder: (context, constraints) {
              final colWidth = (constraints.maxWidth - 8) / 2; // gap-2
              return Wrap(
                spacing: 8, // gap-2
                runSpacing: 8,
                children: [
                  for (final row in rows)
                    SizedBox(
                      width: colWidth,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ), // px-3 py-2
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(8), // rounded-lg
                          border: Border.all(
                            color: th.bgHover,
                          ),
                          color: TsundokuTheme.of(context).bgHover, // bg-black/15
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              row.label,
                              style: TextStyle(
                                fontSize: 11, // text-[11px]
                                fontWeight: FontWeight.w500, // font-medium
                                color: th.textMuted, // text-muted
                              ),
                            ),
                            const SizedBox(height: 2), // gap-0.5
                            Text(
                              row.value,
                              style: TextStyle(
                                fontSize: 12, // text-xs
                                fontWeight: FontWeight.w600, // font-semibold
                                color: th.textPrimary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  if (media.isbn?.isNotEmpty ?? false)
                    SizedBox(
                      width: constraints.maxWidth, // col-span-2
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ), // px-3 py-2
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: th.borderSubtle),
                          color: TsundokuTheme.of(context).bgHover,
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    t.searchModal.badgeIsbn,
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w500,
                                      color: th.textMuted,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    media.isbn!,
                                    style: TextStyle(
                                      fontFamily: 'monospace',
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      letterSpacing: 0.6, // tracking-wide
                                      color: th.textPrimary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            _CopyIsbnButton(
                              t: t,
                              copied: _copied,
                              onTap: _copyIsbn,
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _CopyIsbnButton extends StatefulWidget {
  final Translations t;
  final bool copied;
  final VoidCallback onTap;

  const _CopyIsbnButton({
    required this.t,
    required this.copied,
    required this.onTap,
  });

  @override
  State<_CopyIsbnButton> createState() => _CopyIsbnButtonState();
}

class _CopyIsbnButtonState extends State<_CopyIsbnButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: widget.t.mediaDetailUi.bookEdition.copyIsbn,
      child: Semantics(
        button: true,
        label: widget.t.mediaDetailUi.bookEdition.copyIsbn,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          onEnter: (_) => setState(() => _hovered = true),
          onExit: (_) => setState(() => _hovered = false),
          child: GestureDetector(
            onTap: widget.onTap,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 140),
              curve: Curves.easeOutCubic,
              padding: const EdgeInsets.symmetric(
                horizontal: 10,
                vertical: 4,
              ), // px-2.5 py-1
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(Workspace.radius),
                border: Border.all(
                  color: TsundokuTheme.of(context).borderSubtle,
                ),
                color: _hovered
                    ? Theme.of(context).hoverColor
                    : TsundokuTheme.of(context).bgHover,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (widget.copied) ...[
                    Icon(
                      LucideIcons.check,
                      size: 13,
                      color: TsundokuTheme.of(context).success,
                    ),
                    const SizedBox(width: Workspace.related), // gap-1.5
                    Text(
                      widget.t.mediaDetailUi.bookEdition.copied,
                      style: TextStyle(
                        fontSize: 11, // text-[11px]
                        fontWeight: FontWeight.w500, // font-medium
                        color: TsundokuTheme.of(context).success,
                      ),
                    ),
                  ] else ...[
                    Icon(
                      LucideIcons.copy,
                      size: 13,
                      color: TsundokuTheme.of(context).textMuted,
                    ),
                    const SizedBox(width: Workspace.related),
                    Text(
                      widget.t.mediaDetailUi.bookEdition.copy,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                        color: _hovered
                            ? TsundokuTheme.of(context).textPrimary
                            : TsundokuTheme.of(context).textPrimary,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
