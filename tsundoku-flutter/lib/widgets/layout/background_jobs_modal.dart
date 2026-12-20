/// 1:1 port of `mediatracker-ui/src/widgets/layout/BackgroundJobsModal.svelte`.
///
/// Background jobs: the Queue tab shows progress, cancellation and batch ETA.
/// The Review tab lists pending matches and lets you search for candidates,
/// including by direct link, then score, sort, resolve, keep or delete them.
/// It also supports duplicate decisions (merge or keep separate), shortcuts
/// 1–4/S/Space/Delete, and candidate previews in ExternalDetailModal.
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../entities/media/ui/placeholder404.dart';
import '../../shared/api/api.dart';
import '../../shared/api/server_session.dart';
import '../../shared/api/franchise_counting.dart';
import '../../shared/api/franchise_suggestions.dart';
import '../../shared/api/franchises.dart';
import '../../shared/api/jobs_client.dart';
import '../../shared/i18n/generated/legacy_widgets.g.dart' as legacy;
import '../../shared/i18n/index.dart';
import '../../shared/theme/tsundoku_tokens.dart';
import '../../shared/types/index.dart';
import '../../shared/ui/modal.dart';
import '../../shared/ui/tsundoku_scroll.dart';
import '../../shared/ui/toast.dart';
import '../../shared/ui/text_field.dart';
import '../../shared/ui/tsundoku_image.dart';
import '../../shared/utils/url_media_parser.dart';
import '../media-detail/external_detail_modal.dart';

final _franchiseTargetProvider = FutureProvider.autoDispose
    .family<FranchiseDetails?, (String, int)>((ref, target) async {
      final api = ref.watch(apiClientProvider);
      ref.watch(franchiseRevisionProvider);
      try {
        final details = await api.getFranchiseDetails(target.$1);
        return details.summary.franchiseId == target.$1 ? details : null;
      } catch (_) {
        return null;
      }
    });

// Candidate scoring and sorting

final RegExp _cyrillicRe = RegExp(legacy.cyrillicPattern);
final RegExp _latinLetterRe = RegExp('[a-zA-Z]');

/// Anime is a search-only type. Prefer the type label from the hit or row.
String candidateType(ExternalMedia cand, PendingMatchItemDto item) {
  if (cand.type == 'anime' || (item.isAnime ?? false)) return 'anime';
  if (cand.type.isNotEmpty) return cand.type;
  return item.type.isNotEmpty ? item.type : 'manga';
}

const Map<String, List<String>> defaultPriorities = {
  'anime': ['anilist', 'shikimori', 'kitsu', 'simkl', 'sociallib'],
  'manga': [
    'anilist',
    'mangadex',
    'shikimori',
    'mangaupdates',
    'kitsu',
    'sociallib',
  ],
  'movie': ['tmdb', 'kinopoisk', 'imdb', 'simkl'],
  'tvshow': ['tmdb', 'kinopoisk', 'imdb', 'simkl'],
  'book': ['sociallib', 'shikimori', 'anilist', 'kitsu', 'openlibrary'],
  'game': ['steam', 'rawg'],
};

final RegExp _latinParenRe = RegExp(r'\(([^)]*[a-zA-Z]{2,}[^)]*)\)');
final RegExp _russianPrefixRe = RegExp(r'^([^\(]+)\s*\([^)]*[a-zA-Z][^)]*\)');
final RegExp _suffixCleanRe = RegExp(
  legacy.bookTitleSuffixPattern,
  caseSensitive: false,
);
final RegExp _nonAlnumNormRe = RegExp(legacy.titleNonAlphanumericPattern);
final RegExp _token3PlusRe = RegExp(legacy.titleTokenPattern);
final RegExp _stepCountsRe = RegExp(r'\[(\d+)\s*\/\s*(\d+)\]');

String? extractLatin(String title) {
  if (title.isEmpty) return null;
  final match = _latinParenRe.firstMatch(title);
  if (match != null) return match.group(1)!.trim();
  final isLatin =
      !_cyrillicRe.hasMatch(title) && _latinLetterRe.hasMatch(title);
  if (isLatin) return title.trim();
  return null;
}

String extractRussian(String title) {
  if (title.isEmpty) return '';
  final match = _russianPrefixRe.firstMatch(title);
  if (match != null && _cyrillicRe.hasMatch(match.group(1)!)) {
    return match.group(1)!.trim();
  }
  return title.trim();
}

String _cleanSuffix(String? s) =>
    (s ?? '').replaceAll(_suffixCleanRe, '').trim();

String _norm(String? s) =>
    _cleanSuffix(s).toLowerCase().replaceAll(_nonAlnumNormRe, '');

/// Candidate score from 0 to 100 considers exact or partial title matches,
/// year, creator or studio, count, and manhwa/manga mismatches.
int scoreCandidate(PendingMatchItemDto item, ExternalMedia cand) {
  if (cand.matchScore case final score?) return score;

  final targets = <String?>[
    item.title,
    item.romajiTitle,
    item.originalTitle,
    extractRussian(item.title),
    extractLatin(item.title),
    ...(item.altTitles ?? const <String>[]),
  ].map(_norm).where((t) => t.isNotEmpty).toList();

  final candTitles = <String?>[
    cand.title,
    cand.originalTitle,
    cand.romajiTitle,
    ...(cand.synonyms ?? const <String>[]),
  ].map(_norm).where((t) => t.isNotEmpty).toList();

  var best = 0;
  for (final t in targets) {
    for (final c in candTitles) {
      if (t == c) {
        best = math.max(best, 60);
      } else if (t.length >= 5 && (t.contains(c) || c.contains(t))) {
        best = math.max(best, 40);
      }
    }
  }

  final isVideo =
      item.type == 'tvshow' || item.type == 'movie' || item.type == 'anime';
  final primary = [
    cand.title,
    cand.romajiTitle,
  ].map(_norm).where((title) => title.isNotEmpty);
  final relatedTitle =
      isVideo &&
      !primary.any(targets.contains) &&
      targets.any(
        (target) =>
            target.length >= 5 &&
            primary.any(
              (title) =>
                  title.length > target.length && title.startsWith(target),
            ),
      );
  if (relatedTitle) best = 50;

  // Direct search result base score >= 40% (eliminates false 0% for API
  // matches with shared query tokens).
  if (best == 0) {
    final itemTokens = targets
        .expand((t) => _token3PlusRe.allMatches(t).map((m) => m.group(0)!))
        .toList();
    final candTokens = candTitles
        .expand((c) => _token3PlusRe.allMatches(c).map((m) => m.group(0)!))
        .toSet();
    var sharedCount = 0;
    for (final tok in itemTokens) {
      if (candTokens.contains(tok)) sharedCount++;
    }
    if (sharedCount > 0 &&
        sharedCount >=
            0.3 *
                math.min(
                  itemTokens.isEmpty ? 1 : itemTokens.length,
                  candTokens.isEmpty ? 1 : candTokens.length,
                )) {
      best = 40;
    }
  }

  if (best == 0) return 0;

  var total = best;
  var videoCeiling = 100;

  // 1. Release Year
  final yearDifference =
      (item.releaseYear ?? 0) > 0 && (cand.releaseYear ?? 0) > 0
      ? (item.releaseYear! - cand.releaseYear!).abs()
      : null;
  if (yearDifference case final diff?) {
    if (diff <= 1) {
      total += 20;
    } else if (isVideo) {
      videoCeiling -= 25;
    } else {
      total -= 25;
    }
  } else if (best >= 60) {
    total += 20;
  }

  // 2. Author / Studio
  final ia = _norm(item.author);
  final ca = _norm(cand.author).isNotEmpty
      ? _norm(cand.author)
      : _norm(cand.studio);
  if (ia.isNotEmpty && ca.isNotEmpty) {
    if (ia == ca || ia.contains(ca) || ca.contains(ia)) {
      total += 15;
    } else {
      total -= 40;
    }
  } else if (best >= 60) {
    total += 15;
  }

  // 3. Chapter / Page / Episode Counts
  final ic = item.totalCount ?? 0;
  final cc = cand.totalCount ?? cand.chapters ?? 0;
  final countRatio = ic > 0 && cc > 0
      ? math.min(ic, cc) / math.max(ic, cc)
      : null;
  if (ic > 0 && cc > 0) {
    if (countRatio! >= 0.8) {
      total += 10;
    }
  } else if (best >= 60) {
    total += 10;
  }

  final format = cand.format?.trim().toLowerCase();
  final series =
      format == 'tv' || format == 'tv_short' || cand.type == 'tvshow';
  final movie = format == 'movie' || cand.type == 'movie';
  final videoMismatch =
      item.type == 'movie' && series ||
      (item.type == 'tvshow' || item.type == 'anime') &&
          movie &&
          (ic > 1 || item.type == 'tvshow' && item.isAnime == false);
  if ((countRatio ?? 1) < 0.6 || videoMismatch) {
    if (isVideo) {
      videoCeiling -= 30;
    } else {
      total -= 30;
    }
  }

  // 4. Format / Country Mismatch (manhwa vs manga / KR vs JP)
  String? resolveFormat(String? mangaFmt, String? fmt, String? country) {
    final mf = (mangaFmt ?? '').toLowerCase().trim();
    if (mf == 'manhwa' || mf == 'manga' || mf == 'manhua') return mf;
    final f = (fmt ?? '').toLowerCase().trim();
    if (f == 'manhwa' || f == 'manga' || f == 'manhua') return f;
    final c = (country ?? '').toUpperCase().trim();
    if (c == 'KR') return 'manhwa';
    if (c == 'JP') return 'manga';
    if (c == 'CN') return 'manhua';
    return null;
  }

  final itemFmt = resolveFormat(item.mangaFormat, null, item.countryOfOrigin);
  final candFmt = resolveFormat(
    cand.mangaFormat,
    cand.format,
    cand.countryOfOrigin,
  );
  var formatMismatch =
      (itemFmt == 'manhwa' && candFmt == 'manga') ||
      (itemFmt == 'manga' && candFmt == 'manhwa');

  if (!formatMismatch &&
      item.countryOfOrigin != null &&
      cand.countryOfOrigin != null) {
    final icountry = item.countryOfOrigin!.toUpperCase().trim();
    final ccountry = cand.countryOfOrigin!.toUpperCase().trim();
    if ((icountry == 'KR' && ccountry == 'JP') ||
        (icountry == 'JP' && ccountry == 'KR')) {
      formatMismatch = true;
    }
  }

  if (formatMismatch) {
    total -= 20;
  }

  final corroborated =
      yearDifference != null &&
      yearDifference <= 1 &&
      (countRatio != null ? countRatio >= 0.8 : !isVideo);
  final perfect =
      best == 60 && corroborated && !videoMismatch && !formatMismatch;
  final titleCeiling = perfect ? 100 : (relatedTitle ? 65 : 95);
  return total.clamp(0, math.min(videoCeiling, titleCeiling));
}

/// Sort by source priority (server order, then defaults), then by score
/// within each priority.
List<ExternalMedia> sortCandidates(
  List<ExternalMedia> list,
  PendingMatchItemDto item,
  Map<String, List<String>> sourcePriorities,
) {
  final priorities =
      ((sourcePriorities[item.type]?.isNotEmpty ?? false)
              ? sourcePriorities[item.type]!
              : defaultPriorities[item.type] ?? const <String>[])
          .map((s) => s.toLowerCase())
          .toList();

  int getRank(String? source) {
    if (source == null) return 999;
    final idx = priorities.indexOf(source.toLowerCase());
    return idx >= 0 ? idx : 999;
  }

  final decorated = [
    for (final c in list)
      (
        cand: c,
        rank: getRank(c.externalSource),
        score: scoreCandidate(item, c),
      ),
  ];
  decorated.sort((a, b) {
    if (a.rank != b.rank) return a.rank - b.rank;
    return b.score - a.score;
  });
  return [for (final d in decorated) d.cand];
}

/// Batch-import steps include the item index, title and automatic match.
({int current, int total})? stepCounts(String? step) {
  final match = _stepCountsRe.firstMatch(step ?? '');
  if (match == null) return null;
  return (
    current: int.parse(match.group(1)!),
    total: int.parse(match.group(2)!),
  );
}

bool isBatchImport(JobProgress job) {
  return !job.isFranchiseRelations &&
      job.status == JobStatus.running &&
      (job.title.toLowerCase().contains(legacy.importJobKeyword) ||
          stepCounts(job.currentStep) != null);
}

/// The queue walks one title every 2.5 s (the provider rate-limit pause), so
/// the rest is linear.
int? etaMinutes(JobProgress job) {
  final counts = stepCounts(job.currentStep);
  if (counts == null || counts.total <= counts.current) return null;
  return ((counts.total - counts.current) * 2.5 / 60).ceil();
}

String? statusLabelOf(JobProgress job, Translations t) {
  switch (job.status) {
    case JobStatus.queued:
      return t.activity.queued;
    case JobStatus.completed:
      return t.activity.completed;
    case JobStatus.failed:
      return t.activity.failed;
    case JobStatus.unknown:
      return t.activity.unknownOutcome;
    case JobStatus.cancelled:
      return t.activity.cancelled;
    case JobStatus.running:
      return runningJobStep(job, t);
  }
}

bool isCancellableJob(JobProgress job) {
  return job.status == JobStatus.queued || job.status == JobStatus.running;
}

const _priorityMatchThreshold = 85;

String _reviewTypeLabel(Translations t, PendingMatchItemDto item) {
  if (item.isAnime == true || item.type == 'anime') return t.navigation.anime;
  return switch (item.type) {
    'book' => t.types.book,
    'game' => t.types.game,
    'manga' => t.types.manga,
    'movie' => t.types.movie,
    'tvshow' => t.types.tvshow,
    _ => item.type,
  };
}

String _candidateSourceLabel(String source) => switch (source.toLowerCase()) {
  'anilist' => 'AniList',
  'shikimori' => 'Shikimori',
  'mangadex' => 'MangaDex',
  'mangaupdates' => 'MangaUpdates',
  'kitsu' => 'Kitsu',
  'simkl' => 'SIMKL',
  'sociallib' => 'SocialLib',
  'tmdb' => 'TMDB',
  'kinopoisk' => 'Kinopoisk',
  'imdb' => 'IMDb',
  'openlibrary' => 'Open Library',
  'steam' => 'Steam',
  'rawg' => 'RAWG',
  _ => source,
};

ButtonStyle _reviewButtonStyle(TsundokuTheme th, Color foreground) =>
    TextButton.styleFrom(
      foregroundColor: foreground,
      disabledForegroundColor: th.textMuted,
      overlayColor: th.accentSoft,
      minimumSize: const Size(0, 32),
      padding: const EdgeInsets.symmetric(horizontal: 8),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
    );

/// Manual-search panel state per review card. `results` stays null until the
/// user searches.
class ManualSearchData {
  final bool open;
  String query;
  List<ExternalMedia>? results;
  bool loading;

  ManualSearchData({
    required this.open,
    required this.query,
    required this.results,
    required this.loading,
  });
}

/// The app displays the background jobs modal while
/// jobsClient.isModalOpen is true.
class BackgroundJobsModal extends ConsumerStatefulWidget {
  final VoidCallback? onMediaChanged;

  const BackgroundJobsModal({super.key, this.onMediaChanged});

  @override
  ConsumerState<BackgroundJobsModal> createState() =>
      _BackgroundJobsModalState();
}

class _BackgroundJobsModalState extends ConsumerState<BackgroundJobsModal>
    with ServerDataState<BackgroundJobsModal> {
  final Map<String, ManualSearchData> _manualSearches = {};
  bool _dismissingAll = false;
  bool _resolvingAll = false;
  bool _showFranchiseSuggestions = false;
  final Set<String> _submittingFranchiseSuggestions = {};

  /// A candidate cover that failed once shows the 404-tan instead of a broken image icon.
  final Map<String, bool> _candidateImgErrors = {};
  ({ExternalMedia item, PendingMatchItemDto parentItem})? _previewCandidate;
  final Map<String, bool> _resolvingCandidates = {};

  /// Duplicate-conflict rows currently being merged into their existing titles.
  final Map<String, bool> _mergingDuplicates = {};

  /// Master-detail: the row picked in the left list, or null while the list settles.
  String? _selectedMatchId;
  final TextEditingController _pendingQueryController = TextEditingController();
  Map<String, List<String>> _sourcePriorities = {};
  final Set<String> _autoSearchScheduled = <String>{};

  /// One controller per review row. Both search fields in the header and body
  /// share the same search query.
  final Map<String, TextEditingController> _queryControllers = {};

  TextEditingController _queryControllerFor(String id, String initial) {
    return _queryControllers.putIfAbsent(
      id,
      () => TextEditingController(text: initial),
    );
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!isCurrentServerData) return;
      ref
          .read(apiClientProvider)
          .getSourcePriority()
          .then((p) {
            if (isCurrentServerData && p.isNotEmpty) {
              setState(() => _sourcePriorities = p);
            }
          })
          .catchError((Object _) {});
    });
  }

  @override
  void dispose() {
    _pendingQueryController.dispose();
    for (final controller in _queryControllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  TsundokuApi get _api => ref.read(apiClientProvider);

  Translations get _t => ref.read(tProvider);

  Locale get _locale => ref.read(i18nProvider);

  void _errorToast(Object error) {
    showToast(
      ref,
      ToastOptions(
        title: _t.toast.actionFailed,
        description: errorMessage(error, _locale),
        type: ToastType.error,
      ),
    );
  }

  int get _pendingCount => ref.read(pendingMatchesCountProvider);

  bool _isShowingFranchiseSuggestions(JobsState jobs) =>
      jobs.franchiseSuggestions.isNotEmpty &&
      (_showFranchiseSuggestions || jobs.pendingMatches.isEmpty);

  List<PendingMatchItemDto> get _visiblePending {
    final jobs = ref.read(jobsClientProvider);
    final query = _pendingQueryController.text.trim().toLowerCase();
    if (query.isEmpty) return jobs.pendingMatches;
    return jobs.pendingMatches
        .where(
          (item) => [
            item.title,
            item.romajiTitle,
            item.originalTitle,
          ].any((title) => title?.toLowerCase().contains(query) ?? false),
        )
        .toList();
  }

  PendingMatchItemDto? get _selectedItem {
    final visible = _visiblePending;
    return visible.where((item) => item.id == _selectedMatchId).firstOrNull ??
        visible.firstOrNull;
  }

  int get _selectedIndex {
    final item = _selectedItem;
    if (item == null) return -1;
    return _visiblePending.indexWhere((it) => it.id == item.id);
  }

  String _preferredSearchQuery(PendingMatchItemDto item) {
    return (item.romajiTitle?.isNotEmpty ?? false)
        ? item.romajiTitle!
        : item.title;
  }

  ManualSearchData _emptySearch(PendingMatchItemDto item) {
    return ManualSearchData(
      open: true,
      query: _preferredSearchQuery(item),
      results: null,
      loading: false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(tProvider);
    final th = TsundokuTheme.of(context);
    final jobs = ref.watch(jobsClientProvider);
    final pendingCount = ref.watch(clarificationCountProvider);
    final activeCount = ref.watch(activeJobsCountProvider);

    // The review tab only exists while there is something to review; a list
    // emptied elsewhere (job finished, all resolved) must not strand the
    // modal on an empty tab.
    if (jobs.modalTab == JobsModalTab.review && pendingCount == 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!isCurrentServerData) return;
        if (ref.read(clarificationCountProvider) == 0 &&
            ref.read(jobsClientProvider).modalTab == JobsModalTab.review) {
          ref.read(jobsClientProvider.notifier).setModalTab(JobsModalTab.jobs);
        }
      });
    }

    final visible = _visiblePending;
    final selectedItem = _selectedItem;
    final selectedIndex = _selectedIndex;

    // Every selected row gets its own search draft; a row with no candidates
    // searches itself once. Duplicate-conflict rows have no candidate list at
    // all — their verdict is merge or keep.
    if (!_isShowingFranchiseSuggestions(jobs) &&
        selectedItem != null &&
        !_manualSearches.containsKey(selectedItem.id)) {
      final item = selectedItem;
      if (_autoSearchScheduled.add(item.id)) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!isCurrentServerData) return;
          setState(() {
            _manualSearches[item.id] = _emptySearch(item);
            _queryControllerFor(item.id, _manualSearches[item.id]!.query);
          });
          final duplicate = item.duplicate;
          if (duplicate == null && (item.candidates.isEmpty)) {
            unawaited(_runSearch(item));
          }
        });
      }
    }

    return Focus(
      autofocus: true,
      onKeyEvent: _handleHotkey,
      child: Stack(
        children: [
          TsundokuModal(
            isOpen: true,
            onClose: () => ref.read(jobsClientProvider.notifier).closeModal(),
            size: ModalSize.jobs,
            contentPadding: EdgeInsets.zero,
            child: Column(
              children: [
                _buildHeader(t, th, jobs, pendingCount, activeCount),
                Expanded(
                  child: jobs.modalTab == JobsModalTab.jobs
                      ? _buildJobsTab(t, th, jobs, pendingCount)
                      : _buildReviewTab(
                          t,
                          th,
                          jobs,
                          visible,
                          selectedItem,
                          selectedIndex,
                        ),
                ),
              ],
            ),
          ),
          // Candidate previews appear above the background jobs modal.
          // _handleHotkey ignores shortcuts while a preview is open.
          if (_previewCandidate != null)
            ExternalDetailModal(
              item: _previewCandidate!.item,
              type: candidateType(
                _previewCandidate!.item,
                _previewCandidate!.parentItem,
              ),
              onClose: () => setState(() => _previewCandidate = null),
              actions: _previewActions(_previewCandidate!),
            ),
        ],
      ),
    );
  }

  // Header and tabs

  Widget _buildHeader(
    Translations t,
    TsundokuTheme th,
    JobsState jobs,
    int pendingCount,
    int activeCount,
  ) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: Color(0x14FFFFFF))),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              // Header icon uses the accent token.
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: th.accentBright.withAlpha(51), // /20
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(
                  LucideIcons.activity,
                  size: 19,
                  color: Color(0xFF8F7FFF),
                ),
              ),
              const SizedBox(width: 12),
              Text(
                t.activity.label,
                style: TextStyle(
                  fontSize: 16, // text-base
                  fontWeight: FontWeight.w700, // font-bold
                  color: th.textPrimary, // text-ink
                ),
              ),
              const Spacer(),
              _HeaderCloseButton(
                semanticLabel: t.backgroundJobs.close,
                onClose: () {
                  ref.read(jobsClientProvider.notifier).closeModal();
                },
              ),
            ],
          ),
          const SizedBox(height: 12), // gap-3
          // role=tablist: bg-black/25 rounded-lg p-1.
          Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: Colors.black.withAlpha(64), // bg-black/25
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _JobsTabButton(
                  label: t.backgroundJobs.tabQueue,
                  count: activeCount > 0 ? activeCount : null,
                  active: jobs.modalTab == JobsModalTab.jobs,
                  activeBackground: th.accentBright,
                  activeForeground: Colors.white,
                  th: th,
                  onTap: () => ref
                      .read(jobsClientProvider.notifier)
                      .setModalTab(JobsModalTab.jobs),
                ),
                if (pendingCount > 0)
                  _JobsTabButton(
                    label: t.backgroundJobs.tabReview,
                    count: pendingCount,
                    active: jobs.modalTab == JobsModalTab.review,
                    activeBackground: const Color(
                      0xE6F59E0B,
                    ), // bg-amber-500/90
                    activeForeground: Colors.black,
                    th: th,
                    onTap: () => ref
                        .read(jobsClientProvider.notifier)
                        .setModalTab(JobsModalTab.review),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // Queue tab

  Widget _buildJobsTab(
    Translations t,
    TsundokuTheme th,
    JobsState jobs,
    int pendingCount,
  ) {
    return TsundokuSmoothScrollView(
      key: const ValueKey('jobs-queue-scroll'),
      padding: const EdgeInsets.all(20), // p-5
      child: Column(
        children: [
          if (pendingCount > 0) ...[
            // Banner: border-amber-500/40 bg-amber-500/10.
            Container(
              margin: const EdgeInsets.only(bottom: 16), // mb-4
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12), // rounded-xl
                border: Border.all(
                  color: const Color(0x66F59E0B),
                ), // border-amber-500/40
                color: const Color(0x1AF59E0B), // bg-amber-500/10
              ),
              child: Row(
                children: [
                  const Icon(
                    LucideIcons.triangleAlert,
                    size: 18,
                    color: Color(0xFFFBBF24),
                  ), // text-amber-400
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      jobs.franchiseSuggestions.isEmpty
                          ? t.backgroundJobs.banner(count: pendingCount)
                          : t.backgroundJobs.pendingCount(count: pendingCount),
                      style: const TextStyle(
                        fontSize: 14, // text-sm
                        fontWeight: FontWeight.w500,
                        color: Color(0xFFFDE68A), // text-amber-200
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  GestureDetector(
                    onTap: () => ref
                        .read(jobsClientProvider.notifier)
                        .setModalTab(JobsModalTab.review),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 6,
                      ), // px-3.5 py-1.5
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(8),
                        color: const Color(0xE6F59E0B), // bg-amber-500/90
                      ),
                      child: Text(
                        t.backgroundJobs.gotoReview,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700, // font-bold
                          color: Colors.black,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (jobs.jobs.isEmpty)
            _emptyState(t, th)
          else
            Column(
              children: [
                for (final job in jobs.jobs)
                  _JobCard(
                    job: job,
                    th: th,
                    t: t,
                    onCancel: () => unawaited(
                      ref.read(jobsClientProvider.notifier).cancel(job.jobId),
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _emptyState(Translations t, TsundokuTheme th, {bool amber = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 64),
      child: Column(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: amber
                  ? const Color(0x1AF59E0B) // bg-amber-500/10
                  : Colors.white.withAlpha(10), // bg-white/[0.04]
            ),
            child: Icon(
              amber ? LucideIcons.triangleAlert : LucideIcons.activity,
              size: 24,
              color: amber ? const Color(0xFFFBBF24) : th.textMuted,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            t.activity.empty,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600, // font-semibold
              color: th.textPrimary, // text-ink
            ),
          ),
          const SizedBox(height: 8),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 384), // max-w-sm
            child: Text(
              t.activity.emptyHint,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12,
                color: th.textMuted, // text-muted
              ),
            ),
          ),
        ],
      ),
    );
  }

  // Review tab

  Widget _buildReviewTab(
    Translations t,
    TsundokuTheme th,
    JobsState jobs,
    List<PendingMatchItemDto> visible,
    PendingMatchItemDto? selectedItem,
    int selectedIndex,
  ) {
    if (jobs.franchiseSuggestions.isEmpty) {
      return _buildMetadataReview(
        t,
        th,
        jobs,
        visible,
        selectedItem,
        selectedIndex,
      );
    }

    final showingGroups = _isShowingFranchiseSuggestions(jobs);
    return Column(
      children: [
        if (jobs.pendingMatches.isNotEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            child: Wrap(
              spacing: 8,
              children: [
                ChoiceChip(
                  label: Text(t.backgroundJobs.metadataMatches),
                  selected: !showingGroups,
                  onSelected: (_) =>
                      setState(() => _showFranchiseSuggestions = false),
                ),
                ChoiceChip(
                  label: Text(t.backgroundJobs.franchiseSuggestions),
                  selected: showingGroups,
                  onSelected: (_) =>
                      setState(() => _showFranchiseSuggestions = true),
                ),
              ],
            ),
          ),
        Expanded(
          child: showingGroups
              ? _buildFranchiseReview(t, th, jobs.franchiseSuggestions)
              : _buildMetadataReview(
                  t,
                  th,
                  jobs,
                  visible,
                  selectedItem,
                  selectedIndex,
                ),
        ),
      ],
    );
  }

  Widget _buildFranchiseReview(
    Translations t,
    TsundokuTheme th,
    List<FranchiseSuggestion> suggestions,
  ) {
    return ListView.separated(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      itemCount: suggestions.length,
      separatorBuilder: (_, _) =>
          Divider(height: 1, thickness: 1, color: th.borderSubtle),
      itemBuilder: (_, index) {
        final suggestion = suggestions[index];
        final submitting = _submittingFranchiseSuggestions.contains(
          suggestion.id,
        );
        final targetId = suggestion.targetFranchiseId;
        final canAccept =
            suggestion.memberTitles.length >= (targetId == null ? 2 : 1);
        final headingStyle = TextStyle(
          color: th.textPrimary,
          fontWeight: FontWeight.w600,
        );
        return Padding(
          key: ValueKey(suggestion.id),
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (targetId == null) ...[
                Text(t.backgroundJobs.proposedFranchise, style: headingStyle),
                const SizedBox(height: 4),
                for (final title in suggestion.memberTitles)
                  Text(title, style: TextStyle(color: th.textPrimary)),
              ] else
                Consumer(
                  builder: (context, ref, _) {
                    final revision = ref.watch(serverDataRevisionProvider);
                    final target = ref.watch(
                      _franchiseTargetProvider((targetId, revision)),
                    );
                    final details = target.isLoading ? null : target.value;
                    final title = details?.summary.title;
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title == null || title.isEmpty
                              ? t.backgroundJobs.existingFranchise
                              : t.backgroundJobs.franchiseTarget(title: title),
                          style: headingStyle,
                        ),
                        const SizedBox(height: 4),
                        ..._proposalMembers(t, th, suggestion, details),
                      ],
                    );
                  },
                ),
              const SizedBox(height: 4),
              Text(
                '${suggestion.evidenceSummary} · ${t.backgroundJobs.matchScore(score: suggestion.matchConfidence)}',
                style: TextStyle(
                  color: th.textSecondary,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              Wrap(
                spacing: 8,
                children: [
                  TextButton.icon(
                    style: _reviewButtonStyle(th, th.accentSoft),
                    onPressed: submitting || !canAccept
                        ? null
                        : () => unawaited(
                            _submitFranchiseSuggestion(
                              suggestion.id,
                              accept: true,
                            ),
                          ),
                    icon: const Icon(LucideIcons.link2, size: 14),
                    label: Text(t.backgroundJobs.combineFranchise),
                  ),
                  TextButton.icon(
                    style: _reviewButtonStyle(th, th.textSecondary),
                    onPressed: submitting
                        ? null
                        : () => unawaited(
                            _submitFranchiseSuggestion(
                              suggestion.id,
                              accept: false,
                            ),
                          ),
                    icon: const Icon(LucideIcons.unlink, size: 14),
                    label: Text(t.backgroundJobs.doNotCombineFranchise),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  List<Widget> _proposalMembers(
    Translations t,
    TsundokuTheme th,
    FranchiseSuggestion suggestion,
    FranchiseDetails? details,
  ) {
    final ids = suggestion.memberItemIds;
    final titles = suggestion.memberTitles;
    final current = details?.members ?? const <MediaItem>[];
    final count = details?.summary.memberCount ?? 0;
    final existing = current.map((item) => item.id).toSet();
    final style = TextStyle(color: th.textPrimary);
    if (existing.isEmpty ||
        existing.length != current.length ||
        (count > 0 && count != current.length) ||
        ids.length != titles.length ||
        ids.toSet().length != ids.length ||
        ids.every(existing.contains)) {
      return [for (final title in titles) Text(title, style: style)];
    }
    return [
      Text(t.jobsFlow.additions, style: TextStyle(color: th.textSecondary)),
      for (var i = 0; i < ids.length; i++)
        if (!existing.contains(ids[i])) Text(titles[i], style: style),
      ExpansionTile(
        tilePadding: EdgeInsets.zero,
        expandedCrossAxisAlignment: CrossAxisAlignment.start,
        expandedAlignment: AlignmentDirectional.centerStart,
        title: Text(t.jobsFlow.existing),
        children: [
          for (final member in current) Text(member.title, style: style),
        ],
      ),
    ];
  }

  Future<void> _submitFranchiseSuggestion(
    String id, {
    required bool accept,
  }) async {
    if (!_submittingFranchiseSuggestions.add(id)) return;
    setState(() {});
    try {
      await ref
          .read(jobsClientProvider.notifier)
          .resolveFranchiseSuggestion(id, accept: accept);
    } catch (error) {
      if (isCurrentServerData) _errorToast(error);
    } finally {
      _submittingFranchiseSuggestions.remove(id);
      if (isCurrentServerData) setState(() {});
    }
  }

  Widget _buildMetadataReview(
    Translations t,
    TsundokuTheme th,
    JobsState jobs,
    List<PendingMatchItemDto> visible,
    PendingMatchItemDto? selectedItem,
    int selectedIndex,
  ) {
    if (jobs.pendingMatches.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(20), // p-4 sm:p-5
        child: _emptyState(t, th, amber: true),
      );
    }

    final isDesktop = MediaQuery.sizeOf(context).width >= 768;
    final bulkActionInProgress = _resolvingAll || _dismissingAll;
    final bulkActionsEnabled = !bulkActionInProgress;
    final master = _masterList(
      t,
      th,
      visible,
      selectedItem,
      selectedIndex,
      showHotkeys: isDesktop,
    );
    final detail = _detailPane(t, th, selectedItem);

    return Column(
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: th.borderSubtle)),
          ),
          child: Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              Tooltip(
                message: t.backgroundJobs.resolveAllPriorityHelp(
                  score: _priorityMatchThreshold,
                ),
                child: TextButton.icon(
                  onPressed: bulkActionsEnabled
                      ? () => unawaited(_resolveAllByPriority())
                      : null,
                  style: _reviewButtonStyle(th, th.accentSoft),
                  icon: _resolvingAll
                      ? _ReviewProgress(color: th.accentSoft)
                      : const Icon(LucideIcons.zap, size: 14),
                  label: Text(t.backgroundJobs.resolveAllPriority),
                ),
              ),
              Tooltip(
                message: t.backgroundJobs.keepAllHelp,
                child: TextButton.icon(
                  onPressed: bulkActionsEnabled
                      ? () => unawaited(_keepAll())
                      : null,
                  style: _reviewButtonStyle(th, th.textSecondary),
                  icon: _dismissingAll
                      ? _ReviewProgress(color: th.textMuted)
                      : const Icon(LucideIcons.listChecks, size: 14),
                  label: Text(t.backgroundJobs.keepAll),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: isDesktop
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(width: 300, child: master),
                    VerticalDivider(
                      width: 1,
                      thickness: 1,
                      color: th.borderSubtle,
                    ),
                    Expanded(child: detail),
                  ],
                )
              : Column(
                  children: [
                    Expanded(flex: 2, child: master),
                    Divider(height: 1, thickness: 1, color: th.borderSubtle),
                    Expanded(flex: 3, child: detail),
                  ],
                ),
        ),
      ],
    );
  }

  /// Master list: every unresolved title, filterable and keyboard-driven.
  Widget _masterList(
    Translations t,
    TsundokuTheme th,
    List<PendingMatchItemDto> visible,
    PendingMatchItemDto? selectedItem,
    int selectedIndex, {
    required bool showHotkeys,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TsundokuTextField(
                controller: _pendingQueryController,
                onChanged: (_) => setState(() {}),
                backgroundColor: th.bgSurface,
                borderColor: th.borderStrong,
                contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                prefixIcon: Icon(
                  LucideIcons.search,
                  size: 14,
                  color: th.textMuted,
                ),
                placeholder: t.backgroundJobs.listSearchPlaceholder,
                hintStyle: TextStyle(color: th.textMuted, fontSize: 12),
                style: TextStyle(fontSize: 12, color: th.textPrimary),
              ),
              const SizedBox(height: 8),
              Text(
                '${selectedIndex + 1} / ${visible.length}',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                  color: th.textMuted,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: visible.isEmpty
              ? Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(
                    t.backgroundJobs.noListResults,
                    style: TextStyle(fontSize: 12, color: th.textMuted),
                  ),
                )
              : TsundokuSmoothScrollView(
                  key: const ValueKey('jobs-pending-list'),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final item in visible)
                        _PendingRow(
                          title: item.title,
                          typeLabel: _reviewTypeLabel(t, item),
                          matchLabel: switch (item.duplicate?.matchPercentage) {
                            final percentage? => '$percentage%',
                            null => t.backgroundJobs.candidateCount(
                              count: _candidateCount(item),
                            ),
                          },
                          selected: item.id == selectedItem?.id,
                          th: th,
                          onTap: () =>
                              setState(() => _selectedMatchId = item.id),
                        ),
                    ],
                  ),
                ),
        ),
        DecoratedBox(
          decoration: BoxDecoration(
            border: Border(top: BorderSide(color: th.borderSubtle)),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (showHotkeys)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      t.backgroundJobs.hotkeysHint,
                      style: TextStyle(fontSize: 11, color: th.textMuted),
                    ),
                  ),
                TextButton.icon(
                  onPressed: selectedItem == null ? null : _skipCurrent,
                  style: _reviewButtonStyle(th, th.textSecondary),
                  icon: const Icon(LucideIcons.chevronRight, size: 14),
                  label: Text(t.backgroundJobs.skipNext),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  /// Detail: the selected title and its candidates.
  Widget _detailPane(
    Translations t,
    TsundokuTheme th,
    PendingMatchItemDto? selectedItem,
  ) {
    if (selectedItem == null) return const SizedBox.shrink();
    final item = selectedItem;
    final search = _manualSearches[item.id] ?? _emptySearch(item);
    final candidates = _candidatesFor(item);
    final duplicate = item.duplicate;
    final progressText =
        '${item.currentProgress}${item.totalCount != null ? ' / ${item.totalCount}' : ''}';
    final progressUnit = switch (item.type) {
      'game' => t.stats.hoursShort,
      'tvshow' || 'anime' => t.stats.episodesShort,
      _ =>
        (item.isAnime ?? false) ? t.stats.episodesShort : t.stats.chaptersShort,
    };

    return Column(
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: th.borderSubtle)),
          ),
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text.rich(
                      TextSpan(
                        text: item.title,
                        style: TextStyle(
                          fontSize: 14, // text-sm
                          fontWeight: FontWeight.w700, // font-bold
                          color: th.textPrimary,
                        ),
                        children: [
                          if (item.originalTitle != null ||
                              (item.romajiTitle != null &&
                                  item.romajiTitle != item.title)) ...[
                            const WidgetSpan(child: SizedBox(width: 4)),
                            TextSpan(
                              text:
                                  '(${item.originalTitle ?? item.romajiTitle})',
                              style: TextStyle(
                                fontSize: 12, // text-xs
                                fontWeight: FontWeight.w400, // font-normal
                                color: th.textMuted,
                              ),
                            ),
                          ],
                        ],
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (item.currentProgress != null) ...[
                    const SizedBox(width: 8),
                    Text(
                      '$progressText $progressUnit',
                      style: TextStyle(
                        fontSize: 11,
                        color: th.textMuted,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                  const SizedBox(width: 12),
                  _IconActionButton(
                    icon: LucideIcons.x,
                    size: 15,
                    tooltip: t.backgroundJobs.keepWithoutLink,
                    semanticLabel: t.backgroundJobs.keepAsIs,
                    th: th,
                    onTap: () => unawaited(_keep(item)),
                  ),
                  const SizedBox(width: 6), // gap-1.5
                  _DeleteActionButton(
                    semanticLabel: t.backgroundJobs.delete,
                    tooltip: t.backgroundJobs.deleteFromLibrary,
                    onTap: () => _deleteItem(item.id),
                  ),
                ],
              ),
              if (duplicate == null) ...[
                const SizedBox(height: 8), // mt-2
                Row(
                  children: [
                    Expanded(
                      child: TsundokuTextField(
                        controller: _queryControllerFor(item.id, search.query),
                        backgroundColor: th.bgSurface,
                        borderColor: Colors.white.withAlpha(26),
                        contentPadding: const EdgeInsets.only(
                          left: 12,
                          right: 8,
                        ),
                        onSubmitted: (_) => unawaited(_runSearch(item)),
                        onChanged: (value) {
                          search.query = value;
                          setState(
                            () {},
                          ); // Refresh the active RU/EN language state.
                        },
                        placeholder: t.backgroundJobs.searchPlaceholder,
                        hintStyle: TextStyle(
                          color: Colors.white.withAlpha(115),
                          fontSize: 14,
                        ), // placeholder:text-zinc-500
                        style: TextStyle(fontSize: 14, color: th.textPrimary),
                        suffix: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            // RU/EN language controls inside the field.
                            _LanguageToggle(
                              label: 'RU',
                              tooltip: t.backgroundJobs.searchRussianTitle,
                              active:
                                  search.query == extractRussian(item.title),
                              th: th,
                              onTap: () {
                                search.query = extractRussian(item.title);
                                _queryControllerFor(
                                  item.id,
                                  search.query,
                                ).text = search.query;
                                setState(() {});
                                unawaited(_runSearch(item));
                              },
                            ),
                            _LanguageToggle(
                              label: 'EN',
                              tooltip: t.backgroundJobs.searchRomajiTitle,
                              active:
                                  search.query == _preferredSearchQuery(item),
                              th: th,
                              onTap: () {
                                search.query = _preferredSearchQuery(item);
                                _queryControllerFor(
                                  item.id,
                                  search.query,
                                ).text = search.query;
                                setState(() {});
                                unawaited(_runSearch(item));
                              },
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 8), // gap-2
                    _SearchRunButton(
                      th: th,
                      loading: search.loading,
                      semanticLabel: t.backgroundJobs.findManually,
                      onTap: () => unawaited(_runSearch(item)),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
        Expanded(
          child: TsundokuSmoothScrollView(
            key: ValueKey('jobs-pending-detail-${item.id}'),
            child: duplicate != null || candidates.isEmpty
                ? Padding(
                    padding: const EdgeInsets.all(16),
                    child: duplicate != null
                        ? _duplicateCard(t, th, item, duplicate)
                        : Text(
                            t.backgroundJobs.noCandidates,
                            style: TextStyle(
                              fontSize: 12,
                              height: 1.625,
                              color: th.textMuted,
                            ),
                          ),
                  )
                : Column(
                    children: [
                      for (final candidate in candidates)
                        _candidateRow(t, th, item, candidate),
                    ],
                  ),
          ),
        ),
      ],
    );
  }

  Widget _duplicateCard(
    Translations t,
    TsundokuTheme th,
    PendingMatchItemDto item,
    DuplicateConflictDto duplicate,
  ) {
    final merging = _mergingDuplicates[item.id] ?? false;
    final matchPct = duplicate.matchPercentage;
    final countUnit =
        (item.isAnime ?? false) || item.type == 'tvshow' || item.type == 'anime'
        ? t.backgroundJobs.episodeAbbreviation
        : t.backgroundJobs.chapterAbbreviation;

    String? formatMeta(
      String? source,
      String? author,
      int? year,
      int? count,
      int? score,
    ) {
      final parts = <String>[];
      if (source != null && source.trim().isNotEmpty) parts.add(source.trim());
      if (author != null && author.trim().isNotEmpty) parts.add(author.trim());
      if (year != null && year > 0) parts.add('$year');
      if (count != null && count > 0) parts.add('$count $countUnit');
      if (score != null && score > 0) parts.add('★ $score');
      return parts.isEmpty ? null : parts.join(' · ');
    }

    Widget sideCard({
      required String label,
      required String title,
      required String? originalTitle,
      required String? coverUrl,
      required String? meta,
      required Color accentColor,
    }) {
      final cover = coverUrl?.trim() ?? '';
      return Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          color: Colors.black.withValues(alpha: 0.25),
          border: Border.all(color: accentColor.withValues(alpha: 0.30)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w700,
                color: accentColor,
              ),
            ),
            const SizedBox(height: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (cover.isNotEmpty)
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: TsundokuImage(
                      imageUrl: cover,
                      width: 48,
                      height: 68,
                      fit: BoxFit.cover,
                      cacheWidth: 96,
                    ),
                  )
                else
                  Container(
                    width: 48,
                    height: 68,
                    decoration: BoxDecoration(
                      color: const Color(0xFF181E2C),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    alignment: Alignment.center,
                    child: Icon(
                      LucideIcons.bookOpen,
                      size: 16,
                      color: th.textMuted,
                    ),
                  ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                      if (originalTitle != null &&
                          originalTitle.trim().isNotEmpty &&
                          originalTitle.trim().toLowerCase() !=
                              title.trim().toLowerCase()) ...[
                        const SizedBox(height: 2),
                        Text(
                          originalTitle.trim(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 11, color: th.textMuted),
                        ),
                      ],
                      if (meta != null) ...[
                        const SizedBox(height: 6),
                        Text(
                          meta,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 11, color: th.textMuted),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(16), // p-4
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16), // rounded-2xl
        border: Border.all(
          color: const Color(0x4DF59E0B),
        ), // border-amber-500/30
        color: const Color(0x12F59E0B), // bg-amber-500/[0.07]
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (matchPct != null) ...[
            _MatchBadge(
              score: matchPct,
              label: t.backgroundJobs.matchScore(score: matchPct),
              th: th,
            ),
            const SizedBox(height: 8),
          ],
          Text(
            t.backgroundJobs.duplicateIntro(
              incoming: duplicate.incomingTitle ?? item.title,
              existing: duplicate.existingTitle,
            ),
            style: const TextStyle(
              fontSize: 14, // text-sm
              height: 1.625, // leading-relaxed
              color: Color(0xFFFDE68A), // text-amber-200
            ),
          ),
          const SizedBox(height: 12),
          LayoutBuilder(
            builder: (context, constraints) {
              final incomingCard = sideCard(
                label: t.importModal.preview.importSideLabel.replaceAll(
                  ':',
                  '',
                ),
                title: duplicate.incomingTitle ?? item.title,
                originalTitle:
                    duplicate.incomingOriginalTitle ?? item.originalTitle,
                coverUrl: duplicate.incomingCoverUrl,
                meta: formatMeta(
                  duplicate.incomingSource,
                  duplicate.incomingAuthor ?? item.author,
                  duplicate.incomingReleaseYear ?? item.releaseYear,
                  duplicate.incomingTotalCount ?? item.totalCount,
                  null,
                ),
                accentColor: const Color(0xFFFBBF24),
              );
              final existingCard = sideCard(
                label: t.importModal.preview.librarySideLabel.replaceAll(
                  ':',
                  '',
                ),
                title: duplicate.existingTitle,
                originalTitle: duplicate.existingOriginalTitle,
                coverUrl: duplicate.existingCoverUrl,
                meta: formatMeta(
                  null,
                  duplicate.existingAuthor,
                  duplicate.existingReleaseYear,
                  duplicate.existingTotalCount,
                  duplicate.existingScore,
                ),
                accentColor: const Color(0xFF34D399),
              );
              if (constraints.maxWidth >= 560) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: incomingCard),
                    const SizedBox(width: 12),
                    Expanded(child: existingCard),
                  ],
                );
              }
              return Column(
                children: [
                  incomingCard,
                  const SizedBox(height: 10),
                  existingCard,
                ],
              );
            },
          ),
          const SizedBox(height: 16), // mt-4
          Wrap(
            spacing: 8, // gap-2
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              GestureDetector(
                onTap: merging ? null : () => unawaited(_mergeDuplicate(item)),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ), // px-4 py-2
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(8),
                    color: th.accent, // bg-accent
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (merging)
                        const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      else
                        const Icon(
                          LucideIcons.check,
                          size: 14,
                          color: Colors.white,
                        ), // stroke-width 2.5 (#26)
                      const SizedBox(width: 6), // gap-1.5
                      Text(
                        t.backgroundJobs.duplicateMerge,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700, // font-bold
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              GestureDetector(
                onTap: () => unawaited(_keepSeparate(item)),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(8),
                    color: th.bgSurface, // bg-field
                    border: Border.all(
                      color: Colors.white.withAlpha(26),
                    ), // white/10
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        LucideIcons.x,
                        size: 14,
                        color: Color(0xFFCBD5E1),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        t.backgroundJobs.duplicateKeep,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w500, // font-medium
                          color: Color(0xFFCBD5E1), // text-slate-300
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _candidateRow(
    Translations t,
    TsundokuTheme th,
    PendingMatchItemDto item,
    ExternalMedia candidate,
  ) {
    final candidateKey = '${candidate.externalSource}:${candidate.externalId}';
    final isResolving =
        _resolvingCandidates['${item.id}:$candidateKey'] ?? false;
    final match = scoreCandidate(item, candidate);
    final directLink = candidate.isDirectUrl == true;
    final source = candidate.externalSource?.trim();
    final count = candidate.totalCount ?? candidate.chapters;
    final units = t.searchModal.countUnits;
    final unit = switch (candidateType(candidate, item)) {
      'anime' || 'tvshow' => units.tvshow,
      'book' => units.book,
      'game' => units.game,
      'movie' => units.movie,
      _ => units.manga,
    };
    final studio = candidate.studio?.trim();
    final author = candidate.author?.trim();
    final credit = studio != null && studio.isNotEmpty ? studio : author;
    final metadata = [
      if (source != null && source.isNotEmpty) _candidateSourceLabel(source),
      if (candidate.releaseYear case final year?) '$year',
      if (count != null) '$count $unit',
      if (credit != null && credit.isNotEmpty) credit,
      if (directLink) t.searchModal.foundViaDirectLink,
    ].join(' · ');
    final alternateTitle = candidate.originalTitle ?? candidate.romajiTitle;
    void openPreview() =>
        setState(() => _previewCandidate = (item: candidate, parentItem: item));

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: th.borderSubtle)),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final inlineActions = constraints.maxWidth >= 540;
          final buttons = Wrap(
            alignment: WrapAlignment.end,
            children: [
              TextButton.icon(
                onPressed: isResolving ? null : () => _resolve(item, candidate),
                style: _reviewButtonStyle(th, th.accentSoft),
                icon: isResolving
                    ? _ReviewProgress(color: th.accentSoft)
                    : const Icon(LucideIcons.check, size: 14),
                label: Text(t.backgroundJobs.choose),
              ),
              TextButton.icon(
                onPressed: openPreview,
                style: _reviewButtonStyle(th, th.textSecondary),
                icon: const Icon(LucideIcons.eye, size: 14),
                label: Text(t.backgroundJobs.details),
              ),
            ],
          );
          final actions = Wrap(
            alignment: WrapAlignment.end,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 6,
            children: [
              if (!directLink)
                _MatchBadge(
                  score: match,
                  label: t.backgroundJobs.matchScore(score: match),
                  th: th,
                ),
              buttons,
            ],
          );
          final identity = Row(
            children: [
              _CandidatePoster(
                candidate: candidate,
                imgError: _candidateImgErrors[candidateKey] ?? false,
                viewLabel: t.backgroundJobs.candidateDetailsHint,
                onPreview: openPreview,
                onImgError: () {
                  if (isCurrentServerData) {
                    setState(() => _candidateImgErrors[candidateKey] = true);
                  }
                },
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text.rich(
                      TextSpan(
                        text: candidate.title,
                        children: [
                          if (alternateTitle != null &&
                              alternateTitle.isNotEmpty &&
                              alternateTitle != candidate.title)
                            TextSpan(
                              text: ' ($alternateTitle)',
                              style: TextStyle(
                                color: th.textMuted,
                                fontSize: 12,
                                fontWeight: FontWeight.w400,
                              ),
                            ),
                        ],
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: th.textPrimary,
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (metadata.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        metadata,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: th.textMuted,
                          fontSize: 12,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          );

          return inlineActions
              ? Row(
                  children: [
                    Expanded(child: identity),
                    const SizedBox(width: 8),
                    ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: constraints.maxWidth * 0.6,
                      ),
                      child: actions,
                    ),
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [identity, actions],
                );
        },
      ),
    );
  }

  /// The Select action closes the preview and resolves the candidate.
  Widget _previewActions(
    ({ExternalMedia item, PendingMatchItemDto parentItem}) preview,
  ) {
    final t = ref.watch(tProvider);
    return _PreviewChooseButton(
      label: t.backgroundJobs.choose,
      onTap: () {
        setState(() => _previewCandidate = null);
        _resolve(preview.parentItem, preview.item);
      },
    );
  }

  // Search and candidate actions

  List<ExternalMedia> _candidatesFor(PendingMatchItemDto item) {
    final search = _manualSearches[item.id];
    final raw = search?.results ?? item.candidates;
    return sortCandidates(raw, item, _sourcePriorities);
  }

  int _candidateCount(PendingMatchItemDto item) {
    return (_manualSearches[item.id]?.results ?? item.candidates).length;
  }

  /// Auto-advance: keep the cursor on the row after the removed one, falling
  /// back to the previous row at the end of the list.
  void _advanceSelection(String itemId) {
    final list = _visiblePending;
    final index = list.indexWhere((item) => item.id == itemId);
    final next =
        (index + 1 < list.length ? list[index + 1] : null) ??
        (index - 1 >= 0 ? list[index - 1] : null);
    _selectedMatchId = (next != null && next.id != itemId) ? next.id : null;
  }

  void _skipCurrent() {
    final visible = _visiblePending;
    if (visible.isEmpty) return;
    final index = visible.indexWhere((item) => item.id == _selectedItem?.id);
    _selectedMatchId = visible[(index + 1) % visible.length].id;
    setState(() {});
  }

  /// Build a new read-only details DTO from the parsed URL with source,
  /// external ID, type, and the direct URL flag.
  ExternalMedia _pinDirect(ExternalMedia d, ParsedMediaUrl p) {
    return ExternalMedia(
      externalId: d.externalId.isNotEmpty ? d.externalId : p.id,
      externalSource: (d.externalSource?.isNotEmpty ?? false)
          ? d.externalSource
          : p.source,
      title: d.title,
      originalTitle: d.originalTitle,
      romajiTitle: d.romajiTitle,
      coverUrl: d.coverUrl,
      description: d.description,
      trailerVideoId: d.trailerVideoId,
      releaseYear: d.releaseYear,
      releaseDate: d.releaseDate,
      endDate: d.endDate,
      releaseStatus: d.releaseStatus,
      format: d.format,
      runtimeMinutes: d.runtimeMinutes,
      type: d.type.isNotEmpty ? d.type : p.type,
      author: d.author,
      studio: d.studio,
      isbn: d.isbn,
      covers: d.covers,
      totalCount: d.totalCount,
      chapters: d.chapters,
      volumes: d.volumes,
      mangaFormat: d.mangaFormat,
      countryOfOrigin: d.countryOfOrigin,
      platform: d.platform,
      rating: d.rating,
      ratingVotes: d.ratingVotes,
      ratings: d.ratings,
      episodes: d.episodes,
      genres: d.genres,
      tags: d.tags,
      synonyms: d.synonyms,
      isDirectUrl: true,
    );
  }

  /// Look up allowed direct URLs by external ID and reject other HTTP URLs.
  /// Otherwise query the three highest-priority sources using language overrides.
  Future<void> _runSearch(PendingMatchItemDto item) async {
    if (item.duplicate != null) return;
    final search = _manualSearches[item.id];
    if (search == null || search.query.trim().isEmpty || search.loading) return;

    search.loading = true;
    setState(() {});
    final t = _t;
    try {
      // A pasted direct link skips the text search entirely.
      final parsedUrl = parseMediaUrl(search.query.trim());
      if (parsedUrl != null) {
        final details = await _api.getExternalDetails(
          parsedUrl.type,
          parsedUrl.id,
          '',
          source: parsedUrl.source,
        );
        if (details != null) {
          search.results = [_pinDirect(details, parsedUrl)];
        } else {
          search.results = [];
          showToast(
            ref,
            ToastOptions(
              title: t.searchModal.directLinkError,
              description: t.toast.descRetry,
              type: ToastType.error,
            ),
          );
        }
        return;
      }

      final trimmedQuery = search.query.trim();
      if (trimmedQuery.startsWith('http://') ||
          trimmedQuery.startsWith('https://')) {
        search.results = [];
        showToast(
          ref,
          ToastOptions(
            title: t.searchModal.unsupportedLinkError,
            description: t.toast.descValidation,
            type: ToastType.error,
          ),
        );
        return;
      }

      final priorities = (_sourcePriorities[item.type]?.isNotEmpty ?? false)
          ? _sourcePriorities[item.type]!
          : defaultPriorities[item.type] ?? const <String>[];

      final activeSources = priorities.take(3).toList();
      final latin = extractLatin(search.query);
      final russian = extractRussian(search.query);

      if (activeSources.isNotEmpty) {
        final perSourceResults = await Future.wait(
          activeSources.map((source) {
            var q = search.query;
            if ((source == 'anilist' || source == 'mangadex') &&
                (latin != null || (item.romajiTitle?.isNotEmpty ?? false))) {
              q = latin ?? item.romajiTitle ?? search.query;
            } else if ((source == 'shikimori' || source == 'kinopoisk') &&
                (russian.isNotEmpty || item.title.isNotEmpty)) {
              q = russian.isNotEmpty ? russian : item.title;
            }
            return _api
                .searchExternal(item.type, q, source: source)
                .catchError((Object _) => <ExternalMedia>[]);
          }),
        );
        final collected = <ExternalMedia>[];
        final seen = <String>{};
        for (final list in perSourceResults) {
          for (final cand in list.take(4)) {
            final key = '${cand.externalSource}:${cand.externalId}';
            if (!seen.contains(key)) {
              seen.add(key);
              collected.add(cand);
            }
          }
        }
        search.results = sortCandidates(collected, item, _sourcePriorities);
      } else {
        final results = await _api.searchExternal(item.type, search.query);
        search.results = sortCandidates(
          results.take(4).toList(),
          item,
          _sourcePriorities,
        );
      }
    } catch (error) {
      showToast(
        ref,
        ToastOptions(
          title: t.toast.actionFailed,
          description: errorMessage(error, _locale),
          type: ToastType.error,
        ),
      );
    } finally {
      search.loading = false;
      if (isCurrentServerData) setState(() {});
    }
  }

  void _resolve(PendingMatchItemDto item, ExternalMedia candidate) {
    final candKey =
        '${item.id}:${candidate.externalSource}:${candidate.externalId}';
    _resolvingCandidates[candKey] = true;
    _advanceSelection(item.id);

    final t = _t;
    showToast(
      ref,
      ToastOptions(
        title: t.backgroundJobs.resolvedAsyncToast,
        description: t.toast.descResolved,
      ),
    );
    unawaited(() async {
      try {
        await _api.resolvePendingMatch(
          item.id,
          externalId: candidate.externalId,
          source: candidate.externalSource ?? '',
          type: candidate.type.isNotEmpty ? candidate.type : item.type,
          title: candidate.title,
        );
      } catch (error) {
        if (!isCurrentServerData) return;
        _errorToast(error);
      } finally {
        _resolvingCandidates.remove(candKey);
        if (isCurrentServerData) {
          setState(() {});
          widget.onMediaChanged?.call();
        }
      }
    }());

    // The server already queued the highest-priority enrichment, so the row
    // can leave the list now.
    ref.read(jobsClientProvider.notifier).dropPendingMatch(item.id);
    setState(() {});
  }

  Future<void> _keep(PendingMatchItemDto item) async {
    try {
      await _api.dismissPendingMatch(item.id);
      if (!isCurrentServerData) return;
      _advanceSelection(item.id);
      ref.read(jobsClientProvider.notifier).dropPendingMatch(item.id);
      if (isCurrentServerData) {
        setState(() {});
        widget.onMediaChanged?.call();
      }
    } catch (error) {
      if (!isCurrentServerData) return;
      _errorToast(error);
    }
  }

  /// Duplicate verdict "leave as separate": the phantom row goes back to a
  /// normal library card.
  Future<void> _keepSeparate(PendingMatchItemDto item) async {
    await _keep(item);
    if (!isCurrentServerData) return;
    showToast(
      ref,
      ToastOptions(
        title: _t.backgroundJobs.duplicateKeepToast,
        description: _t.toast.descResolved,
      ),
    );
  }

  /// Duplicate verdict "merge": the row's sources and ratings join the
  /// existing title and the duplicate is deleted.
  Future<void> _mergeDuplicate(PendingMatchItemDto item) async {
    final duplicate = item.duplicate;
    if (duplicate == null || (_mergingDuplicates[item.id] ?? false)) return;
    _mergingDuplicates[item.id] = true;
    _advanceSelection(item.id);
    setState(() {});
    try {
      await _api.mergeDuplicateSources(duplicate.existingMediaId, item.id);
      if (!isCurrentServerData) return;
      ref.read(jobsClientProvider.notifier).dropPendingMatch(item.id);
      showToast(
        ref,
        ToastOptions(
          title: _t.backgroundJobs.duplicateMergeToast,
          description: _t.toast.descResolved,
        ),
      );
    } catch (error) {
      if (!isCurrentServerData) return;
      _errorToast(error);
    } finally {
      _mergingDuplicates.remove(item.id);
      if (isCurrentServerData) {
        setState(() {});
        widget.onMediaChanged?.call();
      }
    }
  }

  Future<void> _keepAll() async {
    if (_dismissingAll) return;
    _dismissingAll = true;
    setState(() {});
    final count = _pendingCount;
    final t = _t;
    try {
      await _api.dismissAllPendingMatches();
      if (!isCurrentServerData) return;
      ref.read(jobsClientProvider.notifier).clearPendingMatches();
      if (count > 0 && isCurrentServerData) {
        showToast(
          ref,
          ToastOptions(
            title: t.backgroundJobs.keptToast(count: count),
            description: t.toast.descResolved,
          ),
        );
      }
      widget.onMediaChanged?.call();
    } catch (error) {
      if (!isCurrentServerData) return;
      _errorToast(error);
    } finally {
      _dismissingAll = false;
      if (isCurrentServerData) setState(() {});
    }
  }

  Future<void> _resolveAllByPriority() async {
    if (_pendingCount == 0 || _resolvingAll) return;
    _resolvingAll = true;
    setState(() {});
    final t = _t;
    try {
      final result = await _api.resolveAllPendingMatchesByPriority();
      if (!isCurrentServerData) return;
      showToast(
        ref,
        ToastOptions(
          title: t.backgroundJobs.resolvedByPriorityToast(
            applied: result.resolvedCount,
            skipped: result.skippedCount,
          ),
          description: t.toast.descResolved,
        ),
      );
      // Weak rows stay in review on purpose: reread so they appear back in
      // the list.
      await ref.read(jobsClientProvider.notifier).refreshPendingMatches();
      if (!isCurrentServerData) return;
      if (ref.read(clarificationCountProvider) == 0) {
        ref.read(jobsClientProvider.notifier).setModalTab(JobsModalTab.jobs);
      }
    } catch (error) {
      if (!isCurrentServerData) return;
      _errorToast(error);
    } finally {
      _resolvingAll = false;
      if (isCurrentServerData) {
        setState(() {});
        widget.onMediaChanged?.call();
      }
    }
  }

  /// The row is a junk import, no candidates or a manual search will save it:
  /// remove it entirely.
  void _deleteItem(String id) {
    _advanceSelection(id);
    ref.read(jobsClientProvider.notifier).dropPendingMatch(id);
    final t = _t;
    unawaited(() async {
      try {
        await _api.deleteMedia(id);
        if (!isCurrentServerData) return;
        showToast(
          ref,
          ToastOptions(
            title: t.backgroundJobs.deletedToast,
            description: t.toast.descDeleted,
          ),
        );
      } catch (error) {
        if (!isCurrentServerData) return;
        _errorToast(error);
      } finally {
        if (isCurrentServerData) widget.onMediaChanged?.call();
      }
    }());
    setState(() {});
  }

  /// 1–4 pick a candidate, S/Space skips, Delete removes — never while the
  /// user is typing.
  KeyEventResult _handleHotkey(FocusNode node, KeyEvent event) {
    if (!isCurrentServerData || event is! KeyDownEvent) {
      return KeyEventResult.ignored;
    }
    final jobs = ref.read(jobsClientProvider);
    final hw = HardwareKeyboard.instance;
    if (jobs.modalTab != JobsModalTab.review ||
        _isShowingFranchiseSuggestions(jobs) ||
        _previewCandidate != null ||
        hw.isControlPressed ||
        hw.isMetaPressed ||
        hw.isAltPressed ||
        _isTextEntryFocused() ||
        _selectedItem == null) {
      return KeyEventResult.ignored;
    }

    final character = event.character;
    final selectedItem = _selectedItem!;
    if (character != null &&
        character.length == 1 &&
        character.codeUnitAt(0) >= '1'.codeUnitAt(0) &&
        character.codeUnitAt(0) <= '4'.codeUnitAt(0)) {
      final index = int.parse(character) - 1;
      final candidates = _candidatesFor(selectedItem);
      if (index >= candidates.length) return KeyEventResult.ignored;
      _resolve(selectedItem, candidates[index]);
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.keyS ||
        event.logicalKey == LogicalKeyboardKey.space) {
      // Let focused rows and buttons handle Space as their activation key.
      if (event.logicalKey == LogicalKeyboardKey.space &&
          FocusManager.instance.primaryFocus?.context
                  ?.findAncestorWidgetOfExactType<InkWell>() !=
              null) {
        return KeyEventResult.ignored;
      }
      _skipCurrent();
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.delete) {
      _deleteItem(selectedItem.id);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  /// True when primary focus is inside an EditableText, such as a TextField.
  bool _isTextEntryFocused() {
    final ctx = FocusManager.instance.primaryFocus?.context;
    if (ctx == null) return false;
    if (ctx.widget is EditableText) return true;
    var found = false;
    ctx.visitAncestorElements((element) {
      if (element.widget is EditableText) {
        found = true;
        return false;
      }
      return true;
    });
    return found;
  }
}

// Modal widgets

/// Close button in the header.
class _HeaderCloseButton extends StatefulWidget {
  final VoidCallback onClose;
  final String semanticLabel;
  const _HeaderCloseButton({
    required this.onClose,
    required this.semanticLabel,
  });

  @override
  State<_HeaderCloseButton> createState() => _HeaderCloseButtonState();
}

class _HeaderCloseButtonState extends State<_HeaderCloseButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final th = TsundokuTheme.of(context);
    return Semantics(
      button: true,
      label: widget.semanticLabel, // aria-label common.close
      child: MouseRegion(
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          onTap: widget.onClose,
          child: Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(8),
              color: _hovered
                  ? Theme.of(context).hoverColor
                  : Colors.transparent,
            ),
            child: Icon(
              LucideIcons.x,
              size: 18,
              color: _hovered
                  ? Colors
                        .white // hover:text-white
                  : th.textMuted, // text-muted
            ),
          ),
        ),
      ),
    );
  }
}

/// Tab button.
class _JobsTabButton extends StatelessWidget {
  final String label;
  final int? count;
  final bool active;
  final Color activeBackground;
  final Color activeForeground;
  final TsundokuTheme th;
  final VoidCallback onTap;

  const _JobsTabButton({
    required this.label,
    required this.count,
    required this.active,
    required this.activeBackground,
    required this.activeForeground,
    required this.th,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: active, // aria-selected
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(6), // rounded-md
            color: active ? activeBackground : Colors.transparent,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: TextStyle(
                  fontSize: 12, // text-xs
                  fontWeight: FontWeight.w600, // font-semibold
                  color: active ? activeForeground : th.textMuted, // Hover does not change the tab status color.
                ),
              ),
              if (count != null) ...[
                const SizedBox(width: 8), // gap-2
                Container(
                  constraints: const BoxConstraints(minWidth: 16), // min-w-4
                  padding: const EdgeInsets.symmetric(horizontal: 4), // px-1
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(999), // rounded-full
                    color: active
                        ? Colors.white.withAlpha(51) // bg-white/20
                        : const Color(0xE6F59E0B), // bg-amber-500/90
                  ),
                  child: Text(
                    '$count',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 10, // text-[10px]
                      height: 1.0, // leading-4
                      fontWeight: FontWeight.w700, // font-bold
                      color: active
                          ? activeForeground
                          : Colors.black, // text-black
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Queue job card with title, percentage, cancellation and progress.
/// Batch imports also show a notice and ETA, plus a step or error.
class _JobCard extends StatelessWidget {
  final JobProgress job;
  final TsundokuTheme th;
  final Translations t;
  final VoidCallback onCancel;

  const _JobCard({
    required this.job,
    required this.th,
    required this.t,
    required this.onCancel,
  });

  /// Omit trailing zeroes: 45.0 displays as 45 and 45.5 stays 45.5.
  String get _percentText {
    final v = job.progressPercent;
    return v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toString();
  }

  @override
  Widget build(BuildContext context) {
    final failed = job.status == JobStatus.failed;
    final cancellable = isCancellableJob(job);
    final batch = isBatchImport(job);
    final eta = etaMinutes(job);
    final counts = stepCounts(job.currentStep);

    return Container(
      margin: const EdgeInsets.only(bottom: 12), // space-y-3
      padding: const EdgeInsets.all(16), // p-4
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12), // rounded-xl
        border: Border.all(color: Colors.white.withAlpha(15)), // /[0.06]
        color: Colors.white.withAlpha(8), // bg-white/[0.03]
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  jobDisplayTitle(job, t),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14, // text-sm
                    fontWeight: FontWeight.w600, // font-semibold
                    color: th.textPrimary, // text-ink
                  ),
                ),
              ),
              const SizedBox(width: 12), // gap-3
              Text(
                failed
                    ? t.backgroundJobs.progressPercentFailed(
                        percent: _percentText,
                      )
                    : '$_percentText%',
                style: const TextStyle(
                  fontSize: 12, // text-xs
                  fontWeight: FontWeight.w500, // font-medium
                  color: Color(0xFF94A3B8), // text-slate-400
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
              if (cancellable) ...[
                const SizedBox(width: 12),
                Tooltip(
                  message: t.activity.cancel,
                  child: GestureDetector(
                    onTap: onCancel,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ), // px-2.5 py-1
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: Colors.white.withAlpha(21),
                        ), // /[0.08]
                        color: th.bgSurface, // bg-field
                      ),
                      child: Text(
                        t.activity.cancel,
                        style: const TextStyle(
                          fontSize: 11, // text-[11px]
                          fontWeight: FontWeight.w500,
                          color: Color(0xFF94A3B8), // text-muted
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 12), // mt-3
          // role=progressbar: h-2 rounded-full bg-white/[0.08]; fill
          // scaleX(progress) — transition 500ms ease-out.
          Semantics(
            button: false,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: Container(
                height: 8,
                color: Colors.white.withAlpha(21),
                child: TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: job.progressPercent / 100),
                  duration: const Duration(milliseconds: 500),
                  curve: Curves.easeOut,
                  builder: (context, value, _) => FractionallySizedBox(
                    alignment: Alignment.centerLeft,
                    widthFactor: value.clamp(0, 1),
                    child: Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(999),
                        color: failed
                            ? const Color(0xE6F43F5E) // bg-rose-500/90
                            : job.status == JobStatus.completed
                            ? const Color(0xE610B981) // bg-emerald-500/90
                            : th.accentBright, // bg-accent-bright
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          if (batch) ...[
            const SizedBox(height: 8), // mt-2
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(8),
                color: th.accentBright.withAlpha(26), // bg-accent-bright/10
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      t.backgroundJobs.throttleNotice,
                      style: const TextStyle(
                        fontSize: 11, // text-[11px]
                        height: 1.625, // leading-relaxed
                        color: Color(0xFFA99CFF), // text-[#a99cff]
                      ),
                    ),
                  ),
                  if (eta != null && counts != null) ...[
                    const SizedBox(width: 8), // gap-2
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ), // px-2 py-0.5
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(6), // rounded-md
                        color: th.accentBright, // bg-accent-bright
                      ),
                      child: Text(
                        t.backgroundJobs.remainingMin(min: eta),
                        style: const TextStyle(
                          fontSize: 10, // text-[10px]
                          fontWeight: FontWeight.w700, // font-bold
                          color: Colors.white,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
          const SizedBox(height: 8), // mt-2
          Text(
            job.errorMessage ?? statusLabelOf(job, t) ?? '',
            maxLines: job.status == JobStatus.unknown ? 3 : 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12, // text-xs
              color: failed
                  ? const Color(0xFFFDA4AF) // text-rose-300
                  : th.textMuted, // text-muted
            ),
          ),
        ],
      ),
    );
  }
}

class _MatchBadge extends StatelessWidget {
  const _MatchBadge({
    required this.score,
    required this.label,
    required this.th,
  });

  final int score;
  final String label;
  final TsundokuTheme th;

  @override
  Widget build(BuildContext context) {
    final strongMatch = score >= _priorityMatchThreshold;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(4),
        color: strongMatch ? th.success.withAlpha(40) : th.bgElevated,
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: strongMatch
              ? Color.lerp(th.success, th.textPrimary, 0.45)
              : th.textMuted,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    );
  }
}

class _ReviewProgress extends StatelessWidget {
  const _ReviewProgress({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: 14,
    child: CircularProgressIndicator(strokeWidth: 2, color: color),
  );
}

class _PendingRow extends StatelessWidget {
  const _PendingRow({
    required this.title,
    required this.typeLabel,
    required this.matchLabel,
    required this.selected,
    required this.th,
    required this.onTap,
  });

  final String title;
  final String typeLabel;
  final String matchLabel;
  final bool selected;
  final TsundokuTheme th;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? th.bgActive : Colors.transparent,
        child: InkWell(
          onTap: onTap,
          hoverColor: th.bgHover,
          focusColor: th.bgActive,
          child: DecoratedBox(
            decoration: BoxDecoration(
              border: BorderDirectional(
                start: BorderSide(
                  width: 2,
                  color: selected ? th.accentBright : Colors.transparent,
                ),
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: th.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '$typeLabel · $matchLabel',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      color: th.textMuted,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Compact keep (X) or delete (Trash2) button.
class _IconActionButton extends StatefulWidget {
  final IconData icon;
  final double size;
  final String tooltip;
  final String semanticLabel;
  final TsundokuTheme th;
  final VoidCallback onTap;

  const _IconActionButton({
    required this.icon,
    required this.size,
    required this.tooltip,
    required this.semanticLabel,
    required this.th,
    required this.onTap,
  });

  @override
  State<_IconActionButton> createState() => _IconActionButtonState();
}

class _IconActionButtonState extends State<_IconActionButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: widget.tooltip,
      child: Semantics(
        button: true,
        label: widget.semanticLabel, // aria-label
        child: MouseRegion(
          onEnter: (_) => setState(() => _hovered = true),
          onExit: (_) => setState(() => _hovered = false),
          child: GestureDetector(
            onTap: widget.onTap,
            child: Container(
              width: 32, // size-8
              height: 32,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: Colors.white.withAlpha(26),
                ), // border-white/10
                color: _hovered
                    ? TsundokuTheme.of(context)
                          .bgElevated // hover:bg-elevated
                    : TsundokuTheme.of(context).bgSurface, // bg-field
              ),
              child: Icon(
                widget.icon,
                size: widget.size,
                color: _hovered
                    ? Colors
                          .white // hover:text-white
                    : const Color(0xFFCBD5E1), // text-slate-300
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DeleteActionButton extends StatefulWidget {
  final String semanticLabel;
  final String tooltip;
  final VoidCallback onTap;

  const _DeleteActionButton({
    required this.semanticLabel,
    required this.tooltip,
    required this.onTap,
  });

  @override
  State<_DeleteActionButton> createState() => _DeleteActionButtonState();
}

class _DeleteActionButtonState extends State<_DeleteActionButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: widget.tooltip,
      child: Semantics(
        button: true,
        label: widget.semanticLabel,
        child: MouseRegion(
          onEnter: (_) => setState(() => _hovered = true),
          onExit: (_) => setState(() => _hovered = false),
          child: GestureDetector(
            onTap: widget.onTap,
            child: Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: _hovered
                      ? const Color(0x66F43F5E) // hover:border-rose-500/40
                      : const Color(0x33F43F5E), // border-rose-500/20
                ),
                color: _hovered
                    ? const Color(0x33F43F5E) // hover:bg-rose-500/20
                    : const Color(0x1AF43F5E), // bg-rose-500/10
              ),
              child: const Icon(
                LucideIcons.trash2,
                size: 15,
                color: Color(0xFFF87171), // text-rose-400
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// RU/EN language switch in the search field.
class _LanguageToggle extends StatefulWidget {
  final String label;
  final String tooltip;
  final bool active;
  final TsundokuTheme th;
  final VoidCallback onTap;

  const _LanguageToggle({
    required this.label,
    required this.tooltip,
    required this.active,
    required this.th,
    required this.onTap,
  });

  @override
  State<_LanguageToggle> createState() => _LanguageToggleState();
}

class _LanguageToggleState extends State<_LanguageToggle> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: widget.tooltip,
      child: MouseRegion(
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          onTap: widget.onTap,
          child: Container(
            margin: const EdgeInsets.symmetric(vertical: 4),
            padding: const EdgeInsets.symmetric(
              horizontal: 6,
              vertical: 2,
            ), // px-1.5 py-0.5
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(6), // rounded-md
              border: Border.all(
                color: widget.active
                    ? widget
                          .th
                          .accent // border-accent
                    : Colors.white.withAlpha(26), // border-white/10
              ),
              color: widget.active
                  ? widget
                        .th
                        .accent // bg-accent
                  : Colors.white.withAlpha(10), // bg-white/[0.04]
            ),
            child: Text(
              widget.label,
              style: TextStyle(
                fontSize: 10, // text-[10px]
                fontWeight: FontWeight.w700, // font-bold
                color: widget.active
                    ? Colors.white
                    : (_hovered
                          ? Colors
                                .white // hover:text-white
                          : TsundokuTheme.of(context).textMuted),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Search button with a spinner while loading.
class _SearchRunButton extends StatelessWidget {
  final TsundokuTheme th;
  final bool loading;
  final String semanticLabel;
  final VoidCallback onTap;

  const _SearchRunButton({
    required this.th,
    required this.loading,
    required this.semanticLabel,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: semanticLabel,
      child: Semantics(
        button: true,
        label: semanticLabel,
        child: GestureDetector(
          onTap: loading ? null : onTap,
          child: Container(
            width: 36, // size-9
            height: 36,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(8),
              color: th.accent, // bg-accent
            ),
            child: Center(
              child: loading
                  ? const SizedBox(
                      width: 15,
                      height: 15,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(
                      LucideIcons.search,
                      size: 15,
                      color: Colors.white,
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Select action in the preview.
/// (hover:bg-emerald-500/90).
class _PreviewChooseButton extends StatefulWidget {
  final String label;
  final VoidCallback onTap;

  const _PreviewChooseButton({required this.label, required this.onTap});

  @override
  State<_PreviewChooseButton> createState() => _PreviewChooseButtonState();
}

class _PreviewChooseButtonState extends State<_PreviewChooseButton> {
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
            horizontal: 16,
            vertical: 10,
          ), // px-4 py-2.5
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12), // rounded-xl
            color: _hovered
                ? const Color(0xE610B981) // hover:bg-emerald-500/90
                : const Color(0xE6059669), // bg-emerald-600/90
            boxShadow: const [
              // shadow-md
              BoxShadow(
                color: Color(0x1A000000),
                offset: Offset(0, 4),
                blurRadius: 6,
                spreadRadius: -1,
              ),
              BoxShadow(
                color: Color(0x1A000000),
                offset: Offset(0, 2),
                blurRadius: 4,
                spreadRadius: -2,
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                LucideIcons.check,
                size: 16,
                color: Colors.white,
              ), // stroke-width 2.5 (#26)
              const SizedBox(width: 8), // gap-2
              Text(
                widget.label,
                style: const TextStyle(
                  fontSize: 12, // text-xs
                  fontWeight: FontWeight.w700, // font-bold
                  color: Colors.white,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CandidatePoster extends StatelessWidget {
  const _CandidatePoster({
    required this.candidate,
    required this.imgError,
    required this.viewLabel,
    required this.onPreview,
    required this.onImgError,
  });

  final ExternalMedia candidate;
  final bool imgError;
  final String viewLabel;
  final VoidCallback onPreview;
  final VoidCallback onImgError;

  @override
  Widget build(BuildContext context) {
    final hasCover = candidate.coverUrl?.isNotEmpty ?? false;
    return Tooltip(
      message: viewLabel,
      child: SizedBox(
        width: 40,
        height: 60,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(5),
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (hasCover && !imgError)
                TsundokuImage(
                  imageUrl: candidate.coverUrl,
                  fit: BoxFit.cover,
                  errorWidget: Builder(
                    builder: (context) {
                      WidgetsBinding.instance.addPostFrameCallback((_) {
                        onImgError();
                      });
                      return const Placeholder404();
                    },
                  ),
                )
              else
                const Placeholder404(),
              Material(
                type: MaterialType.transparency,
                child: InkWell(onTap: onPreview),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
