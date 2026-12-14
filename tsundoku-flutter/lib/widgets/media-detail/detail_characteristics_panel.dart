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

/// Characteristics shared by individual titles and franchise groups.
class DetailCharacteristicsPanel extends ConsumerStatefulWidget {
  const DetailCharacteristicsPanel({
    super.key,
    required this.rows,
    this.genres = const [],
  });

  /// Cells in reading order. Null reserves a column for a missing fact.
  final List<SpecRow?> rows;
  final List<String> genres;

  @override
  ConsumerState<DetailCharacteristicsPanel> createState() =>
      _DetailCharacteristicsPanelState();
}

class _DetailCharacteristicsPanelState
    extends ConsumerState<DetailCharacteristicsPanel> {
  static const _genrePreviewLimit = 12;

  bool _showAllGenres = false;

  List<String> get _genreChips {
    final seen = <String>{};
    final result = <String>[];
    for (final part in widget.genres) {
      final value = part.trim();
      final key = value.toLowerCase();
      if (value.isEmpty || isMediaTypeGenre(value) || !seen.add(key)) continue;
      result.add(value);
    }
    return result;
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(tProvider);
    final th = TsundokuTheme.of(context);
    final genreChips = _genreChips;
    final hiddenGenreCount = genreChips.length - _genrePreviewLimit;
    final locale = ref.watch(i18nProvider);
    final specRows = widget.rows
        .where((row) => row?.label != t.detail.genresLabel)
        .toList();

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text(
            t.detail.detailsTitle.toUpperCase(),
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.6,
              color: th.textSecondary,
            ),
          ),
        ),
        Flexible(
          child: TsundokuPanel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (genreChips.isNotEmpty) ...[
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        spacing: 4,
                        children: [
                          Text(
                            t.detail.genresLabel,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                              color: th.textMuted,
                            ),
                          ),
                          if (hiddenGenreCount > 0)
                            IconButton(
                              tooltip: _showAllGenres
                                  ? t.detail.collapse
                                  : t.detail.genresMore(
                                      count: hiddenGenreCount,
                                    ),
                              onPressed: () => setState(
                                () => _showAllGenres = !_showAllGenres,
                              ),
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(
                                minWidth: 24,
                                minHeight: 24,
                              ),
                              icon: AnimatedRotation(
                                turns: _showAllGenres ? 0.5 : 0,
                                duration: const Duration(milliseconds: 180),
                                curve: Curves.easeOutCubic,
                                child: Icon(
                                  LucideIcons.chevronDown,
                                  size: 14,
                                  color: th.textMuted,
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final genre
                              in _showAllGenres
                                  ? genreChips
                                  : genreChips.take(_genrePreviewLimit))
                            TsundokuBadge(
                              tone: BadgeTone.neutral,
                              size: BadgeSize.sm,
                              filled: false,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                              child: Text(genreLabel(genre, t, locale)),
                            ),
                        ],
                      ),
                    ],
                  ),
                  if (specRows.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      child: Divider(height: 1, color: th.borderSubtle),
                    ),
                ],
                Column(
                  spacing: 10,
                  children: [
                    for (var index = 0; index < specRows.length; index += 2)
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 12,
                        children: [
                          for (final row in [
                            specRows[index],
                            if (index + 1 < specRows.length)
                              specRows[index + 1]
                            else
                              null,
                          ])
                            Expanded(
                              child: row == null
                                  ? const SizedBox.shrink()
                                  : _SpecCell(row: row, th: th),
                            ),
                        ],
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _SpecCell extends StatelessWidget {
  final SpecRow row;
  final TsundokuTheme th;

  const _SpecCell({required this.row, required this.th});

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: 3,
    children: [
      Text(
        row.label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w500,
          color: th.textMuted,
        ),
      ),
      _SpecValue(row: row, th: th),
    ],
  );
}

class _SpecValue extends StatelessWidget {
  final SpecRow row;
  final TsundokuTheme th;

  const _SpecValue({required this.row, required this.th});

  @override
  Widget build(BuildContext context) {
    if (row.badges case final badges? when badges.isNotEmpty) {
      return Wrap(
        spacing: 4,
        runSpacing: 4,
        children: [
          for (final badge in badges)
            TsundokuBadge(tone: BadgeTone.neutral, child: Text(badge)),
        ],
      );
    }
    final href = row.href;
    final prefix = row.importSource == null ? '' : '${row.importSource} · ';
    final style = TextStyle(
      fontSize: 12,
      fontWeight: FontWeight.w600,
      fontFeatures: const [FontFeature.tabularFigures()],
      color: href == null ? th.textPrimary : th.accentSoft,
    );
    final value = prefix.isEmpty
        ? Text(
            row.value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: style,
          )
        : Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: prefix,
                  style: TextStyle(color: th.textMuted),
                ),
                TextSpan(text: row.value),
              ],
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: style,
          );
    return Tooltip(
      message: '$prefix${row.value}',
      excludeFromSemantics: true,
      child: href == null
          ? value
          : LinkContextArea(
              url: href,
              child: Semantics(
                link: true,
                child: InkWell(
                  mouseCursor: SystemMouseCursors.click,
                  onTap: () => unawaited(platformService.openExternalUrl(href)),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    spacing: 4,
                    children: [
                      Flexible(child: value),
                      Icon(
                        LucideIcons.externalLink,
                        size: 11,
                        color: th.accentSoft,
                      ),
                    ],
                  ),
                ),
              ),
            ),
    );
  }
}
