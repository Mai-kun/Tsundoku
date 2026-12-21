/// Delegate type-specific fields to the category forms. Existing seasons are read-only here because the update API does not write season records.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import 'package:tsundoku_flutter/features/create-media/book_form_fields.dart';
import 'package:tsundoku_flutter/features/create-media/game_form_fields.dart';
import 'package:tsundoku_flutter/features/create-media/manga_form_fields.dart';
import 'package:tsundoku_flutter/features/create-media/movie_form_fields.dart';
import 'package:tsundoku_flutter/features/create-media/tvshow_form_fields.dart';
import 'package:tsundoku_flutter/features/edit-media/module_card.dart';
import 'package:tsundoku_flutter/features/edit-media/module_types.dart';
import 'package:tsundoku_flutter/shared/i18n/index.dart';

class CategoryFieldsModule extends ConsumerWidget {
  final bool flat;
  final String type; // MediaType wire
  final CategoryDraft category;

  /// The caller assembles a new category draft from field changes.
  final void Function(CategoryDraft next)? onCategoryChange;

  /// True when editing an existing item, whose season records are read-only here.
  final bool isEditing;

  const CategoryFieldsModule({
    super.key,
    this.flat = false,
    required this.type,
    required this.category,
    required this.onCategoryChange,
    this.isEditing = false,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(tProvider);
    final on = onCategoryChange;

    return ModuleCard(
      flat: flat,
      title: t.createModal.modules.category,
      count: null,
      icon: const Icon(LucideIcons.clapperboard, size: 15),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (type == 'game')
            GameFormFields(
              platform: category.platform,
              hoursPlayed: category.hoursPlayed,
              onPlatformChange: (v) => on?.call(category.copyWith(platform: v)),
              onHoursPlayedChange: (v) =>
                  on?.call(category.copyWith(hoursPlayed: v)),
            )
          else if (type == 'book')
            BookFormFields(
              author: category.author,
              totalPages: category.totalPages,
              format: category.bookFormat,
              totalChapters: category.totalChapters,
              totalVolumes: category.bookTotalVolumes,
              onAuthorChange: (v) => on?.call(category.copyWith(author: v)),
              onTotalPagesChange: (v) =>
                  on?.call(category.copyWith(totalPages: v)),
              onFormatChange: (v) => on?.call(category.copyWith(bookFormat: v)),
              onTotalChaptersChange: (v) =>
                  on?.call(category.copyWith(totalChapters: v)),
              onTotalVolumesChange: (v) =>
                  on?.call(category.copyWith(bookTotalVolumes: v)),
            )
          else if (type == 'manga')
            MangaFormFields(
              author: category.author,
              totalChapters: category.totalChapters,
              currentVolume: category.currentVolume,
              totalVolumes: category.totalPages,
              onAuthorChange: (v) => on?.call(category.copyWith(author: v)),
              onTotalChaptersChange: (v) =>
                  on?.call(category.copyWith(totalChapters: v)),
              onCurrentVolumeChange: (v) =>
                  on?.call(category.copyWith(currentVolume: v)),
              onTotalVolumesChange: (v) =>
                  on?.call(category.copyWith(totalPages: v)),
            )
          else if (type == 'movie')
            MovieFormFields(
              durationMinutes: category.durationMinutes,
              studio: category.studio,
              isAnime: category.isAnime,
              onDurationMinutesChange: (v) =>
                  on?.call(category.copyWith(durationMinutes: v)),
              onStudioChange: (v) => on?.call(category.copyWith(studio: v)),
              onIsAnimeChange: (v) => on?.call(category.copyWith(isAnime: v)),
            )
          else
            TvShowFormFields(
              studio: category.studio,
              network: category.network,
              isAnime: category.isAnime,
              seasons: category.seasons,
              readOnlySeasons: type == 'tvshow' && isEditing,
              onStudioChange: (v) => on?.call(category.copyWith(studio: v)),
              onNetworkChange: (v) => on?.call(category.copyWith(network: v)),
              onIsAnimeChange: (v) => on?.call(category.copyWith(isAnime: v)),
              onSeasonsChange: (v) => on?.call(category.copyWith(seasons: v)),
            ),
        ],
      ),
    );
  }
}
