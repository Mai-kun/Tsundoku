/// 1:1 port of `mediatracker-ui/src/entities/media/model/timeBudget.ts`.
library;

import '../../../shared/i18n/index.dart';
import '../../../shared/types/enums.dart';
import '../../../shared/types/models.dart';
import 'progress_rules.dart' show usesNovelChapters;

/// `TimeBudgetMinutes = number | null`.
typedef TimeBudgetMinutes = int?;

class TimeFitResult {
  /// Whether the title fits the selected time slot.
  final bool fits;

  /// Visible for consideration, but excluded from the count of known fits.
  final bool unknownPace;

  /// Whether the title can be finished in the selected time slot.
  final bool canFinishNow;

  /// Total minutes remaining to finish the title.
  final int? remainingMinutes;

  /// Short label for the badge.
  final String sessionLabel;

  const TimeFitResult({
    required this.fits,
    this.unknownPace = false,
    required this.canFinishNow,
    required this.remainingMinutes,
    required this.sessionLabel,
  });

  @override
  bool operator ==(Object other) =>
      other is TimeFitResult &&
      other.fits == fits &&
      other.unknownPace == unknownPace &&
      other.canFinishNow == canFinishNow &&
      other.remainingMinutes == remainingMinutes &&
      other.sessionLabel == sessionLabel;

  @override
  int get hashCode => Object.hash(
    fits,
    unknownPace,
    canFinishNow,
    remainingMinutes,
    sessionLabel,
  );

  @override
  String toString() =>
      'TimeFitResult(fits=$fits, canFinishNow=$canFinishNow, '
      'remainingMinutes=$remainingMinutes, sessionLabel=$sessionLabel)';
}

/// Formats a chosen time budget in minutes for display on compact trigger
/// chips.
String formatTimeBudgetChip(int minutes, {required Translations t}) {
  if (minutes < 60) {
    return t.timeBudget.chipMinutes(minutes: minutes);
  }
  if (minutes % 60 == 0 || minutes % 30 == 0) {
    final hours = minutes / 60;
    return t.timeBudget.chipHours(hours: _fmtHours(hours));
  }
  final h = minutes ~/ 60;
  final m = minutes % 60;
  return t.timeBudget.chipHoursMinutes(hours: h, minutes: m);
}

String _fmtHours(double hours) =>
    hours == hours.roundToDouble() ? '${hours.toInt()}' : '$hours';

int _min(int a, int b) => a < b ? a : b;
int _max(int a, int b) => a > b ? a : b;

/// Calculates whether a media item fits the user's available time budget and
/// how much progress can be achieved in a single session.
TimeFitResult evaluateTimeFit(
  MediaItem item,
  int budgetMinutes,
  double bookPageMin,
  double mangaChapterMin, {
  required Translations t,
}) {
  if (budgetMinutes <= 0) {
    return const TimeFitResult(
      fits: false,
      canFinishNow: false,
      remainingMinutes: null,
      sessionLabel: '',
    );
  }

  if (item.type == MediaType.movie) {
    final dur = (item.durationMinutes != null && item.durationMinutes! > 0)
        ? item.durationMinutes!
        : 90;
    final fits = dur <= budgetMinutes;
    return TimeFitResult(
      fits: fits,
      canFinishNow: fits,
      remainingMinutes: dur,
      sessionLabel: t.timeBudget.movieEntire(minutes: dur),
    );
  }

  if (item.type == MediaType.tvshow) {
    final rawEpDur = (item.durationMinutes != null && item.durationMinutes! > 0)
        ? item.durationMinutes
        : (item.episodeDurationMinutes != null &&
              item.episodeDurationMinutes! > 0)
        ? item.episodeDurationMinutes
        : null;
    final epDur = rawEpDur ?? (item.isAnime == true ? 24 : 45);
    final fits = epDur <= budgetMinutes;
    final possibleEps = fits ? budgetMinutes ~/ epDur : 0;
    final leftEps = (item.totalEpisodesCount ?? 0) > 0
        ? _max(0, item.totalEpisodesCount! - (item.totalEpisodesWatched ?? 0))
        : null;
    final remainingMinutes = leftEps != null ? leftEps * epDur : null;

    if (fits &&
        leftEps != null &&
        leftEps > 0 &&
        leftEps * epDur <= budgetMinutes) {
      return TimeFitResult(
        fits: fits,
        canFinishNow: true,
        remainingMinutes: remainingMinutes,
        sessionLabel: t.timeBudget.episodesFinish(
          count: leftEps,
          minutes: leftEps * epDur,
        ),
      );
    }

    final epsToWatch = leftEps != null
        ? _min(possibleEps, leftEps)
        : possibleEps;
    final sessionLabel = fits
        ? t.timeBudget.episodesSession(
            count: epsToWatch,
            minutes: epsToWatch * epDur,
          )
        : t.timeBudget.oneEpisode(minutes: epDur);
    return TimeFitResult(
      fits: fits,
      canFinishNow: false,
      remainingMinutes: remainingMinutes,
      sessionLabel: sessionLabel,
    );
  }

  if (item.type == MediaType.book) {
    if (usesNovelChapters(item)) {
      return TimeFitResult(
        fits: false,
        unknownPace: true,
        canFinishNow: false,
        remainingMinutes: null,
        sessionLabel: t.gridFlow.chapterPaceUnknown,
      );
    }
    final pageMin = bookPageMin > 0 ? bookPageMin : 1.5;
    final pagesInSlot = _max(1, (budgetMinutes / pageMin).round());
    final leftPages = (item.totalPages ?? 0) > 0
        ? _max(0, item.totalPages! - (item.currentPage ?? 0))
        : null;
    final fits = pagesInSlot >= 5;
    final remainingMinutes = leftPages != null
        ? (leftPages * pageMin).round()
        : null;

    if (fits &&
        leftPages != null &&
        leftPages > 0 &&
        leftPages * pageMin <= budgetMinutes) {
      return TimeFitResult(
        fits: fits,
        canFinishNow: true,
        remainingMinutes: remainingMinutes,
        sessionLabel: t.timeBudget.pagesFinish(
          count: leftPages,
          minutes: (leftPages * pageMin).round(),
        ),
      );
    }

    final sessionLabel = t.timeBudget.pagesSession(count: pagesInSlot);
    return TimeFitResult(
      fits: fits,
      canFinishNow: false,
      remainingMinutes: remainingMinutes,
      sessionLabel: sessionLabel,
    );
  }

  if (item.type == MediaType.manga) {
    final chMin = mangaChapterMin > 0 ? mangaChapterMin : 6.0;
    final chaptersInSlot = budgetMinutes ~/ chMin;
    final fits = chaptersInSlot >= 1;
    final leftChapters = (item.totalChapters ?? 0) > 0
        ? _max(0, item.totalChapters! - (item.currentChapter ?? 0))
        : null;
    final remainingMinutes = leftChapters != null
        ? (leftChapters * chMin).round()
        : null;

    if (fits &&
        leftChapters != null &&
        leftChapters > 0 &&
        leftChapters * chMin <= budgetMinutes) {
      return TimeFitResult(
        fits: fits,
        canFinishNow: true,
        remainingMinutes: remainingMinutes,
        sessionLabel: t.timeBudget.chaptersFinish(
          count: leftChapters,
          minutes: (leftChapters * chMin).round(),
        ),
      );
    }

    final sessionLabel = fits
        ? t.timeBudget.chaptersSession(count: chaptersInSlot)
        : t.timeBudget.oneChapter(minutes: chMin.round());
    return TimeFitResult(
      fits: fits,
      canFinishNow: false,
      remainingMinutes: remainingMinutes,
      sessionLabel: sessionLabel,
    );
  }

  if (item.type == MediaType.game) {
    final fits = budgetMinutes >= 30;
    return TimeFitResult(
      fits: fits,
      canFinishNow: false,
      remainingMinutes: null,
      sessionLabel: t.timeBudget.gameSession(minutes: budgetMinutes),
    );
  }

  return const TimeFitResult(
    fits: false,
    canFinishNow: false,
    remainingMinutes: null,
    sessionLabel: '',
  );
}
