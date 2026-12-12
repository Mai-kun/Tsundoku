/// Shows media type, release status, language, country, and size.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../shared/i18n/index.dart';
import '../../../shared/theme/tsundoku_tokens.dart';
import '../../../shared/types/index.dart';

const Map<String, String> _languageFlags = {
  'en': '🇺🇸',
  'ja': '🇯🇵',
  'ko': '🇰🇷',
  'zh': '🇨🇳',
  'ru': '🇷🇺',
  'fr': '🇫🇷',
  'es': '🇪🇸',
  'de': '🇩🇪',
  'it': '🇮🇹',
  'pt': '🇵🇹',
};

/// Build a flag from the two regional indicator symbols for a country code.
String _flagFromCode(String code) {
  if (code.length != 2) return '';
  return String.fromCharCodes(code.codeUnits.map((c) => 127397 + c));
}

class QuickFactsSection extends ConsumerWidget {
  final MediaDetail media;

  const QuickFactsSection({super.key, required this.media});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(tProvider);
    final th = TsundokuTheme.of(context);

    final typeWire = media.type.wire;
    String typeLabel;
    if (typeWire == 'game') {
      typeLabel = t.detail.formatGame;
    } else if (typeWire == 'book') {
      typeLabel = t.detail.formatBook;
    } else if (typeWire == 'manga') {
      typeLabel = t.detail.formatManga;
    } else if ((typeWire == 'movie' || typeWire == 'tvshow') &&
        (media.isAnime ?? false)) {
      typeLabel = t.detail.formatAnime;
    } else {
      typeLabel = typeWire == 'movie'
          ? t.detail.formatMovie
          : t.detail.formatSeries;
    }

    String? statusLabel;
    final status = media.releaseStatus
        ?.replaceAll('_', ' ')
        .trim()
        .toLowerCase();
    if (status != null && status.isNotEmpty) {
      if (status == 'releasing' ||
          status == 'returning series' ||
          status == 'ongoing') {
        statusLabel = t.detail.statusOngoing;
      } else if (status == 'finished' ||
          status == 'ended' ||
          status == 'released') {
        statusLabel = t.detail.statusFinished;
      } else if (status == 'not yet released' ||
          status == 'planned' ||
          status == 'announced' ||
          status == 'upcoming') {
        statusLabel = t.detail.statusAnnounced;
      } else {
        statusLabel = media.releaseStatus;
      }
    }

    String? measure;
    if (typeWire == 'movie' && (media.durationMinutes ?? 0) > 0) {
      measure = t.detail.factsMinutes(minutes: media.durationMinutes!);
    } else if (typeWire == 'tvshow' &&
        media.durationMinutes != null &&
        media.durationMinutes! > 0) {
      measure = t.detail.factsMinPerEp(minutes: media.durationMinutes!);
    } else if (typeWire == 'book' && (media.totalPages ?? 0) > 0) {
      measure = t.detail.factsPages(count: media.totalPages!);
    } else if (typeWire == 'manga') {
      final parts = <String>[
        if (media.totalVolumes != null && media.totalVolumes! > 0)
          t.detail.factsVolumes(count: media.totalVolumes!),
        if (media.totalChapters != null && media.totalChapters! > 0)
          t.detail.factsChapters(count: media.totalChapters!),
      ];
      measure = parts.isNotEmpty ? parts.join(' · ') : null;
    } else if (typeWire == 'tvshow' &&
        media.totalEpisodesCount != null &&
        media.totalEpisodesCount! > 0) {
      measure = t.detail.factsEpisodes(count: media.totalEpisodesCount!);
    }

    // Display the raw language code when there is no label.
    String? language;
    final langValue = media.originalLanguage?.trim();
    if (langValue != null && langValue.isNotEmpty) {
      final code = langValue.toLowerCase();
      final name = t.mediaDetailUi.languageNames[code] ?? langValue;
      final flag = _languageFlags[code];
      language = flag != null ? '$flag $name' : name;
    }

    // Display the raw country code when there is no localized country name.
    String? country;
    final countryValue = media.countryOfOrigin?.trim().toUpperCase();
    if (countryValue != null && countryValue.isNotEmpty) {
      final name = t.mediaDetailUi.countryNames[countryValue] ?? countryValue;
      final flag = _flagFromCode(countryValue);
      country = flag.isNotEmpty ? '$flag $name' : name;
    }

    final chips = <String>[
      typeLabel,
      ?language,
      ?country,
      ?statusLabel,
      ?measure,
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          t.detail.quickFacts.toUpperCase(),
          style: TextStyle(
            fontSize: 12, // text-xs
            fontWeight: FontWeight.w600, // font-semibold
            letterSpacing: 1.68, // tracking-[0.14em]
            color: th.textMuted, // text-muted
          ),
        ),
        const SizedBox(height: 8), // space-y-2
        Wrap(
          spacing: 8, // gap-2
          runSpacing: 8,
          children: [
            for (final chip in chips)
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ), // px-3 py-1.5
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(8), // rounded-lg
                  border: Border.all(
                    color: Colors.white.withAlpha(13),
                  ), // border-white/5
                  color: th.bgSurface.withAlpha(153), // bg-surface/60
                ),
                child: Text(
                  chip,
                  style: TextStyle(
                    fontSize: 12, // text-xs
                    color: th.textMuted, // text-muted
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}
