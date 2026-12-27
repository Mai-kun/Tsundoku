library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../entities/media/model/media_labels.dart' show statusLabel;
import '../../../shared/i18n/index.dart';
import '../../../shared/theme/tsundoku_tokens.dart';
import '../../../shared/types/index.dart';
import '../../../shared/utils/ui_settings.dart';
import '../detail_page_layout.dart';
import '../detail_types.dart';
import '../progress_stepper.dart';
import '../sections/book_edition_section.dart';
import '../sections/book_progress_section.dart';
import '../sections/cast_section.dart';
import '../sections/creator_section.dart';
import '../sections/detail_records_layout.dart';
import '../sections/game_detail_section.dart';
import '../sections/linked_sources_section.dart';
import '../sections/manga_progress_section.dart';
import '../sections/media_files_section.dart';
import '../sections/movie_status_section.dart';
import '../sections/notes_section.dart';
import '../sections/quotes_section.dart';
import '../sections/tv_show_progress_section.dart';
import '../sections/trailer_section.dart';

/// One counter for the work, next to its status on a stacked page and
/// at the start of the overview column on desktop.
Widget? overviewProgress({
  required Translations t,
  required MediaDetail media,
  required ProgressInfo? support,
  required int progressValue,
  required double progressPercent,
  required Object? progressError,
  required ValueChanged<int> onStep,
  required ValueChanged<int> onCounterChange,
  required VoidCallback onEdit,
  required ValueChanged<MediaStatus>? onChangeStatus,
}) {
  if (media.type == MediaType.game) {
    return gamePlaytime(
      t: t,
      progressLabel: support?.label ?? t.detail.hoursLabel,
      progressValue: progressValue,
      progressError: progressError,
      onCounterChange: onCounterChange,
    );
  }
  if (media.type == MediaType.book && support != null) {
    return BookProgressSection(
      totalPages: media.totalPages ?? 0,
      currentPage: media.currentPage ?? 0,
      format: media.format,
      totalChapters: media.totalChapters,
      currentChapter: media.currentChapter,
      finishedAt: media.finishedAt,
      progress: support,
      value: progressValue,
      percent: progressPercent,
      error: progressError,
      onStep: onStep,
      onCounterChange: onCounterChange,
    );
  }
  if (media.type == MediaType.manga && support != null) {
    return MangaProgressSection(
      media: media,
      totalChapters: media.totalChapters ?? 0,
      currentChapter: media.currentChapter ?? 0,
      progress: support,
      value: progressValue,
      percent: progressPercent,
      error: progressError,
      onStep: onStep,
      onCounterChange: onCounterChange,
    );
  }
  if (media.type == MediaType.tvshow && support != null) {
    return TvShowProgressSection(
      media: media,
      totalEpisodes: media.totalEpisodesCount ?? 0,
      watchedEpisodes: progressValue,
      progress: support,
      value: progressValue,
      percent: progressPercent,
      error: progressError,
      onStep: onStep,
      onCounterChange: onCounterChange,
    );
  }
  if (media.type == MediaType.movie) {
    return MovieStatusSection(
      media: media,
      statusLabel: statusLabel(media.status, t),
      onEdit: onEdit,
      onChangeStatus: onChangeStatus,
    );
  }
  if (support != null && support.editable) {
    return ProgressStepper(
      progress: support,
      value: progressValue,
      percent: progressPercent,
      error: progressError,
      onStep: onStep,
      onCounterChange: onCounterChange,
    );
  }
  // The sidebar already shows the current status. In particular, a series
  // with no loaded seasons has no editable episode counter.
  return null;
}

class OverviewTab extends ConsumerWidget {
  final MediaDetail media;
  final bool waitingForDetail;

  final Widget? progress;
  final List<GameAchievementItem> achievements;
  final int achievementsTotal;
  final bool achievementsLoading;
  final bool achievementsBusy;
  final bool achievementsTruncated;
  final Map<String, String> unlockedAchievementNames;
  final Future<void> Function(String name) onToggleAchievement;
  final Future<void> Function() onToggleAllAchievements;
  final Future<void> Function()? onSyncAchievements;
  final bool achievementsSyncing;
  final void Function(MediaItem item) onOpenMedia;
  final void Function(String query) onSearch;
  final Future<bool> Function(String) onSaveNotes;

  final VoidCallback? onOpenRelink;

  final VoidCallback? onChanged;
  final ValueChanged<String>? onQuotesJsonChanged;
  final Future<void> Function(String)? onSaveQuotesJson;

  const OverviewTab({
    super.key,
    required this.media,
    this.waitingForDetail = false,
    required this.progress,
    required this.achievements,
    required this.achievementsTotal,
    required this.achievementsLoading,
    required this.achievementsBusy,
    required this.achievementsTruncated,
    required this.unlockedAchievementNames,
    required this.onToggleAchievement,
    required this.onToggleAllAchievements,
    this.onSyncAchievements,
    this.achievementsSyncing = false,
    required this.onOpenMedia,
    required this.onSearch,
    required this.onSaveNotes,
    this.onOpenRelink,
    this.onChanged,
    this.onQuotesJsonChanged,
    this.onSaveQuotesJson,
  });

  ({String name, CreatorRole role, String label})? _creator(Translations t) {
    final media = this.media;
    final typeWire = media.type.wire;
    if (typeWire == 'movie') {
      final isAnime = (media.isAnime ?? false) || typeWire == 'anime';
      if (isAnime && (media.studio?.trim().isNotEmpty ?? false)) {
        return (
          name: media.studio!.trim(),
          role: CreatorRole.studio,
          label: t.creator.studio,
        );
      }
      if (media.director?.trim().isNotEmpty ?? false) {
        return (
          name: media.director!.trim(),
          role: CreatorRole.director,
          label: t.creator.director,
        );
      }
      if (media.studio?.trim().isNotEmpty ?? false) {
        return (
          name: media.studio!.trim(),
          role: CreatorRole.studio,
          label: t.creator.studio,
        );
      }
    } else if (typeWire == 'tvshow') {
      if (media.studio?.trim().isNotEmpty ?? false) {
        return (
          name: media.studio!.trim(),
          role: CreatorRole.studio,
          label: t.creator.studio,
        );
      }
      if (media.network?.trim().isNotEmpty ?? false) {
        return (
          name: media.network!.trim(),
          role: CreatorRole.studio,
          label: t.creator.network,
        );
      }
    } else if (typeWire == 'book' || typeWire == 'manga') {
      if (media.author?.trim().isNotEmpty ?? false) {
        return (
          name: media.author!.trim(),
          role: CreatorRole.author,
          label: typeWire == 'manga' ? t.creator.mangaka : t.creator.author,
        );
      }
    } else if (typeWire == 'game' &&
        (media.studio?.trim().isNotEmpty ?? false)) {
      return (
        name: media.studio!.trim(),
        role: CreatorRole.studio,
        label: t.creator.developer,
      );
    }
    return null;
  }

  String get _categoryKey =>
      (media.type == MediaType.tvshow || media.type == MediaType.movie) &&
          (media.isAnime ?? false)
      ? 'anime'
      : media.type.wire;

  bool get _hasCast =>
      (media.type == MediaType.movie ||
          media.type == MediaType.tvshow ||
          media.type == MediaType.manga) &&
      (media.cast?.isNotEmpty ?? false);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(tProvider);
    final th = TsundokuTheme.of(context);

    final isBook = media.type == MediaType.book;
    final isManga = media.type == MediaType.manga;
    final hasQuotes = media.quotesJson != null && media.quotesJson != '[]';
    final showQuotes =
        isBook ||
        isManga ||
        hasQuotes ||
        ref.watch(uiSettingsProvider.select((s) => s.quotesNotesSideBySide));
    final creator = _creator(t);
    final staff = media.staff ?? const <StaffMember>[];
    final stacked = DetailPageLayout.isStacked(context);

    Widget creatorBlock() {
      if (creator != null || staff.isNotEmpty) {
        return CreatorSection(
          creatorName: creator?.name ?? '',
          role: creator?.role ?? CreatorRole.author,
          mediaType: media.type.wire,
          label: creator?.label,
          imageUrl: media.creatorImageUrl,
          staff: staff,
          category: _categoryKey,
          currentMediaId: media.id,
          onOpenMedia: onOpenMedia,
          onSearch: onSearch,
        );
      }
      return Text(
        t.creator.noCreator,
        style: Theme.of(context).textTheme.bodyMedium
            ?.copyWith(color: th.textMuted),
      );
    }

    final notes = NotesSection(
      key: ValueKey(('notes', media.id)),
      notes: media.notes,
      onSave: onSaveNotes,
    );
    final records = DetailRecordsLayout(
      quotes: showQuotes
          ? QuotesSection(
              key: ValueKey(('quotes', media.id)),
              media: media,
              onQuotesJsonChanged: onQuotesJsonChanged,
              onSaveQuotesJson: onSaveQuotesJson,
            )
          : null,
      notes: notes,
    );

    final linkedSources = LinkedSourcesSection(
      key: ValueKey((media.id, _categoryKey)),
      media: media,
      mediaType: _categoryKey,
      waitingForDetail: waitingForDetail,
      onOpenRelink: onOpenRelink,
      onChanged: onChanged,
    );
    final primary = <Widget>[
      ?progress,
      if (media.type == MediaType.game)
        GameDetailSection(
          key: ValueKey(media.id),
          achievements: achievements,
          achievementsTotal: achievementsTotal,
          achievementsLoading: achievementsLoading,
          achievementsBusy: achievementsBusy,
          achievementsTruncated: achievementsTruncated,
          unlockedNames: unlockedAchievementNames.keys.toSet(),
          onToggleAchievement: onToggleAchievement,
          onToggleAllAchievements: onToggleAllAchievements,
          onSyncAchievements: onSyncAchievements,
          achievementsSyncing: achievementsSyncing,
          achievementsStored: media.achievementsJson?.isNotEmpty ?? false,
        ),
      records,
      if ((media.trailerVideoId?.trim().isNotEmpty ?? false) ||
          (!waitingForDetail &&
              (media.type == MediaType.movie ||
                  media.type == MediaType.tvshow ||
                  media.type == MediaType.game)))
        TrailerSection(
          trailerVideoId: media.trailerVideoId,
          title: media.title,
        ),
    ];
    final secondary = <Widget>[
      if (_hasCast) CastSection(media: media),
      if (creator != null || staff.isNotEmpty) creatorBlock(),
      if (isBook) BookEditionSection(media: media),
      linkedSources,
      MediaFilesSection(
        mediaId: media.id,
        attachments: media.attachments ?? const <MediaAttachment>[],
        onChanged: onChanged,
      ),
      if (creator == null && staff.isEmpty) creatorBlock(),
    ];

    Widget column(List<Widget> children) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: Workspace.inset,
      children: children,
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        // Align both columns with the synopsis and facts above. Reserve
        // enough width for the two-pane notes editor and the source picker.
        if (stacked || constraints.maxWidth < 720) {
          return column([...primary, ...secondary]);
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: Workspace.group,
          children: [
            Expanded(flex: 3, child: column(primary)),
            Expanded(flex: 2, child: column(secondary)),
          ],
        );
      },
    );
  }
}
