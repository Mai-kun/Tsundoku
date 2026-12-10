library;

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../entities/media/model/genre_label.dart';
import '../../shared/i18n/index.dart';
import '../../shared/platform/platform.dart';
import '../../shared/theme/tsundoku_tokens.dart';
import '../../shared/ui/badge.dart';
import '../../shared/ui/context_menu_controller.dart';
import '../../shared/ui/panel.dart';
import 'detail_types.dart';

const _kSlate200 = Color(0xFFE2E8F0);
const _kZinc400 = Color(0xFFA1A1AA);
const _kAccentSoft = Color(0xFFA5B4FC);

/// Characteristics shared by individual titles and franchise groups.
class DetailCharacteristicsPanel extends ConsumerStatefulWidget {
  const DetailCharacteristicsPanel({
    super.key,
    required this.rows,
    this.genres = const [],
    this.alternateTitles = const [],
    this.primaryTitle,
  });

  final List<SpecRow> rows;
  final List<String> genres;
  final List<String> alternateTitles;
  final String? primaryTitle;

  @override
  ConsumerState<DetailCharacteristicsPanel> createState() =>
      _DetailCharacteristicsPanelState();
}

class _DetailCharacteristicsPanelState
    extends ConsumerState<DetailCharacteristicsPanel> {
  bool _showAllAltTitles = false;
  bool _showAllGenres = false;

  List<String> get _splitAltTitles {
    final seen = <String>{};
    final titleKey = (widget.primaryTitle ?? '').trim().toLowerCase();
    final result = <String>[];
    for (final raw in widget.alternateTitles) {
      for (final part in raw.split(RegExp(r'\s*[/,]\s*'))) {
        final value = part.trim();
        final key = value.toLowerCase();
        if (value.isEmpty || key == titleKey || seen.contains(key)) continue;
        seen.add(key);
        result.add(value);
      }
    }
    return result;
  }

  List<SpecRow> _filterRows(Translations t, List<String> altTitles) {
    return widget.rows.where((row) {
      if (row.label == t.detail.genresLabel) return false;
      if (row.label != t.detail.romajiTitle) return true;
      final value = row.value.trim().toLowerCase();
      if (value.isEmpty || value == (widget.primaryTitle ?? '').trim().toLowerCase()) {
        return false;
      }
      return !altTitles.any((alt) => alt.toLowerCase() == value);
    }).toList();
  }

  List<String> get _genreChips {
    final seen = <String>{};
    final result = <String>[];
    for (final part in widget.genres) {
      final value = part.trim();
      final key = value.toLowerCase();
      if (isMediaTypeGenre(value) || seen.contains(key)) continue;
      seen.add(key);
      result.add(value);
    }
    return result;
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(tProvider);
    final th = TsundokuTheme.of(context);
    final altTitles = _splitAltTitles;
    final genreChips = _genreChips;
    final specRows = _filterRows(t, altTitles);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text(
            t.detail.detailsTitle.toUpperCase(),
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.6,
              color: _kSlate200,
            ),
          ),
        ),
        TsundokuPanel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (altTitles.isNotEmpty) ...[
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      t.detail.altTitlesLabel,
                      style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: th.textMuted),
                    ),
                    const SizedBox(height: 8), // mt-2
                    for (final alt in altTitles.take(2))
                      Padding(
                        padding: const EdgeInsets.only(top: 4), // space-y-1
                        child: Text(
                          '• $alt',
                          style: TextStyle(
                            fontSize: 12, // text-xs
                            height: 20 / 12, // leading-5
                            color: Colors.white.withAlpha(217), // white/85
                          ),
                        ),
                      ),
                    if (altTitles.length > 2)
                      AnimatedSize(
                        duration: const Duration(milliseconds: 180),
                        curve: Curves.easeOutCubic,
                        alignment: Alignment.topCenter,
                        child: AnimatedOpacity(
                          duration: const Duration(milliseconds: 160),
                          curve: Curves.easeOutCubic,
                          opacity: _showAllAltTitles ? 1.0 : 0.0,
                          child: _showAllAltTitles
                              ? Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    for (final alt in altTitles.skip(2))
                                      Padding(
                                        padding: const EdgeInsets.only(top: 4),
                                        child: Text('• $alt',
                                            style: TextStyle(
                                              fontSize: 12,
                                              height: 20 / 12,
                                              color: Colors.white.withAlpha(217),
                                            )),
                                      ),
                                  ],
                                )
                              : const SizedBox.shrink(),
                        ),
                      ),
                    if (altTitles.length > 2) ...[
                      const SizedBox(height: 8),
                      _FoldToggle(
                        th: th,
                        expanded: _showAllAltTitles,
                        label: _showAllAltTitles
                            ? t.detail.altTitlesLess
                            : t.detail.altTitlesMore(count: altTitles.length - 2),
                        onPressed: () => setState(
                            () => _showAllAltTitles = !_showAllAltTitles),
                      ),
                    ],
                  ],
                ),
                if (genreChips.isNotEmpty || specRows.isNotEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 12),
                    child: Divider(
                      height: 1,
                      thickness: 1,
                      color: Color(0x0DFFFFFF),
                    ),
                  ),
              ],
              if (genreChips.isNotEmpty) ...[
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      t.detail.genresLabel,
                      style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: th.textMuted),
                    ),
                    const SizedBox(height: 8), // pt-2
                    Wrap(
                      spacing: 6, // gap-1.5
                      runSpacing: 6,
                      children: [
                        for (final genre in genreChips.take(6))
                          TsundokuBadge(
                            tone: BadgeTone.neutral,
                            size: BadgeSize.sm,
                            child: Text(genreLabel(
                                genre, t, ref.read(i18nProvider))),
                          ),
                      ],
                    ),
                    if (genreChips.length > 6)
                      AnimatedSize(
                        duration: const Duration(milliseconds: 180),
                        curve: Curves.easeOutCubic,
                        alignment: Alignment.topCenter,
                        child: AnimatedOpacity(
                          duration: const Duration(milliseconds: 160),
                          curve: Curves.easeOutCubic,
                          opacity: _showAllGenres ? 1.0 : 0.0,
                          child: _showAllGenres
                              ? Padding(
                                  padding: const EdgeInsets.only(top: 6), // mt-1.5
                                  child: Wrap(
                                    spacing: 6,
                                    runSpacing: 6,
                                    children: [
                                      for (final genre in genreChips.skip(6))
                                        TsundokuBadge(
                                          tone: BadgeTone.neutral,
                                          size: BadgeSize.sm,
                                          child: Text(genreLabel(
                                              genre, t, ref.read(i18nProvider))),
                                        ),
                                    ],
                                  ),
                                )
                              : const SizedBox.shrink(),
                        ),
                      ),
                    if (genreChips.length > 6) ...[
                      const SizedBox(height: 8),
                      _FoldToggle(
                        th: th,
                        expanded: _showAllGenres,
                        label: _showAllGenres
                            ? t.detail.altTitlesLess
                            : t.detail.genresMore(count: genreChips.length - 6),
                        onPressed: () => setState(
                            () => _showAllGenres = !_showAllGenres),
                      ),
                    ],
                  ],
                ),
                if (specRows.isNotEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 12),
                    child: Divider(
                      height: 1,
                      thickness: 1,
                      color: Color(0x0DFFFFFF),
                    ),
                  ),
              ],
              if (specRows.isNotEmpty)
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (var idx = 0; idx < specRows.length; idx++)
                      _SpecDlRow(
                        row: specRows[idx],
                        th: th,
                        first: idx == 0,
                        last: idx == specRows.length - 1,
                      ),
                  ],
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _FoldToggle extends StatelessWidget {
  final TsundokuTheme th;
  final bool expanded;
  final String label;
  final VoidCallback onPressed;

  const _FoldToggle({
    required this.th,
    required this.expanded,
    required this.label,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: label,
      child: GestureDetector(
        onTap: onPressed,
        behavior: HitTestBehavior.opaque,
        child: Semantics(
          button: true,
          label: label,
          child: SizedBox(
            height: 16,
            width: 24,
            child: Center(
              child: AnimatedRotation(
                turns: expanded ? 0.5 : 0.0,
                duration: const Duration(milliseconds: 180),
                curve: Curves.easeOutCubic,
                child: Icon(LucideIcons.chevronDown,
                    size: 14, color: th.textMuted),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SpecDlRow extends StatelessWidget {
  final SpecRow row;
  final TsundokuTheme th;
  final bool first;
  final bool last;

  const _SpecDlRow({
    required this.row,
    required this.th,
    required this.first,
    required this.last,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.only(top: first ? 0 : 10, bottom: last ? 0 : 10),
      decoration: (first && last)
          ? null
          : (last
              ? const BoxDecoration()
              : const BoxDecoration(
                  border: Border(
                      bottom: BorderSide(color: Color(0x0DFFFFFF))), // /5
                )),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            row.label,
            style: TextStyle(
              fontSize: 12, // text-xs
              fontWeight: FontWeight.w500,
              color: th.textMuted, // text-muted
            ),
          ),
          const SizedBox(width: 12), // gap-3
          Expanded(
            child: _SpecValue(row: row, th: th),
          ),
        ],
      ),
    );
  }
}

class _SpecValue extends StatelessWidget {
  final SpecRow row;
  final TsundokuTheme th;

  const _SpecValue({required this.row, required this.th});

  @override
  Widget build(BuildContext context) {
    if (row.href != null) {
      return Align(
        alignment: Alignment.centerRight,
        child: LinkContextArea(
          url: row.href,
          child: MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
              onTap: () =>
                  unawaited(platformService.openExternalUrl(row.href!)),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  if (row.importSource != null)
                    Text(
                      '${row.importSource} · ',
                      style: const TextStyle(
                          fontSize: 12, color: _kZinc400), // text-zinc-400
                    ),
                  Flexible(
                    child: Text(
                      row.value,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: _kAccentSoft, // text-accent-soft
                      ),
                    ),
                  ),
                  const SizedBox(width: 4), // gap-1
                  Icon(LucideIcons.externalLink,
                      size: 11, color: _kAccentSoft),
                ],
              ),
            ),
          ),
        ),
      );
    }
    if (row.badges != null && row.badges!.isNotEmpty) {
      return Align(
        alignment: Alignment.centerRight,
        child: Wrap(
          spacing: 4, // gap-1
          runSpacing: 4,
          alignment: WrapAlignment.end,
          children: [
            for (final badge in row.badges!)
              Container(
                padding: const EdgeInsets.symmetric(
                    horizontal: 6, vertical: 2), // px-1.5 py-0.5
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(4), // rounded
                  border: Border.all(
                      color: Colors.white.withAlpha(26)), // white/10
                  color: Colors.white.withAlpha(13), // bg-white/5
                ),
                child: Text(
                  badge,
                  style: const TextStyle(
                      fontSize: 12, color: _kZinc300), // text-zinc-300
                ),
              ),
          ],
        ),
      );
    }
    return Text.rich(
      TextSpan(
        children: [
          if (row.importSource != null)
            TextSpan(
              text: '${row.importSource} · ',
              style: const TextStyle(
                  fontSize: 12, color: _kZinc400), // text-zinc-400
            ),
          TextSpan(
            text: row.value,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: Colors.white,
            ),
          ),
        ],
      ),
      textAlign: TextAlign.right,
    );
  }
}

const Color _kZinc300 = Color(0xFFD4D4D8);
