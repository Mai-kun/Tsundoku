///
/// TV show metadata and a season editor for creating a title.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import 'package:tsundoku_flutter/features/create-media/form_field.dart';
import 'package:tsundoku_flutter/features/edit-media/module_types.dart';
import 'package:tsundoku_flutter/shared/i18n/index.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_tokens.dart';

class TvShowFormFields extends ConsumerStatefulWidget {
  final String studio;
  final String network;
  final bool isAnime;
  final List<SeasonDraft> seasons;
  final bool readOnlySeasons;
  final ValueChanged<String>? onStudioChange;
  final ValueChanged<String>? onNetworkChange;
  final ValueChanged<bool>? onIsAnimeChange;
  final ValueChanged<List<SeasonDraft>>? onSeasonsChange;

  const TvShowFormFields({
    super.key,
    required this.studio,
    required this.network,
    required this.isAnime,
    required this.seasons,
    this.readOnlySeasons = false,
    required this.onStudioChange,
    required this.onNetworkChange,
    required this.onIsAnimeChange,
    required this.onSeasonsChange,
  });

  @override
  ConsumerState<TvShowFormFields> createState() => _TvShowFormFieldsState();
}

class _TvShowFormFieldsState extends ConsumerState<TvShowFormFields> {
  void _addSeason() {
    widget.onSeasonsChange?.call([
      ...widget.seasons,
      SeasonDraft(
        seasonNumber: '${widget.seasons.length + 1}',
        title: '',
        totalEpisodes: '',
      ),
    ]);
  }

  void _removeSeason(int index) {
    widget.onSeasonsChange?.call(
      List<SeasonDraft>.from(widget.seasons)..removeAt(index),
    );
  }

  void _updateSeason(int index, SeasonDraft season) {
    widget.onSeasonsChange?.call(
      List<SeasonDraft>.from(widget.seasons)..[index] = season,
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(tProvider);
    final th = TsundokuTheme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        MediaFieldPair(
          TsundokuFormField(
            label: t.createModal.fields.studio,
            child: CreateTextField(
              value: widget.studio,
              hint: t.createModal.placeholders.studio,
              onChange: (v) => widget.onStudioChange?.call(v),
            ),
          ),
          TsundokuFormField(
            label: t.createModal.fields.network,
            child: CreateTextField(
              value: widget.network,
              hint: t.createModal.placeholders.network,
              onChange: (v) => widget.onNetworkChange?.call(v),
            ),
          ),
        ),
        const SizedBox(height: 12),
        Material(
          type: MaterialType.transparency,
          child: CheckboxListTile(
            title: Text(t.createModal.fields.isAnime),
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            value: widget.isAnime,
            onChanged: (value) => widget.onIsAnimeChange?.call(value ?? false),
          ),
        ),
        if (!widget.readOnlySeasons || widget.seasons.isNotEmpty) ...[
          SizedBox(height: th.gap),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: Workspace.related,
            children: [
              Text(
                t.navigation.seasons,
                style: Theme.of(context).textTheme.titleSmall,
              ),
              if (!widget.readOnlySeasons)
                TextButton.icon(
                  onPressed: _addSeason,
                  icon: const Icon(LucideIcons.plus),
                  label: Text(t.createModal.addSeason),
                ),
            ],
          ),
          if (widget.readOnlySeasons) ...[
            for (final season in widget.seasons)
              Padding(
                padding: const EdgeInsets.only(top: Workspace.tight),
                child: Wrap(
                  spacing: Workspace.field,
                  children: [
                    Text(
                      season.title.isEmpty
                          ? t.createModal.seasonNumber(
                              number:
                                  int.tryParse(season.seasonNumber.trim()) ?? 0,
                            )
                          : t.createModal.seasonNumberWithTitle(
                              number:
                                  int.tryParse(season.seasonNumber.trim()) ?? 0,
                              title: season.title,
                            ),
                    ),
                    Text(
                      t.createModal.episodesCountLabel(
                        count: int.tryParse(season.totalEpisodes.trim()) ?? 0,
                      ),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: Workspace.related),
            Text(
              t.createModal.seasonsReadonly,
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: th.textMuted),
            ),
          ] else
            for (var i = 0; i < widget.seasons.length; i++)
              Padding(
                padding: const EdgeInsets.only(top: Workspace.related),
                child: LayoutBuilder(
                  builder: (context, bounds) {
                    final wide =
                        bounds.maxWidth >=
                        24 * MediaQuery.textScalerOf(context).scale(14);
                    final available =
                        bounds.maxWidth -
                        th.target(context) -
                        Workspace.related;
                    final season = widget.seasons[i];
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: Workspace.related,
                      children: [
                        Expanded(
                          child: Wrap(
                            spacing: Workspace.related,
                            runSpacing: Workspace.related,
                            children: [
                              SizedBox(
                                width: wide ? available * .2 : available,
                                child: Semantics(
                                  label: t.createModal.fields.season,
                                  child: CreateTextField(
                                    value: season.seasonNumber,
                                    number: true,
                                    onChange: (v) => _updateSeason(
                                      i,
                                      widget.seasons[i].copyWith(
                                        seasonNumber: v,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              SizedBox(
                                width: wide
                                    ? available * .5 - 2 * Workspace.related
                                    : available,
                                child: CreateTextField(
                                  value: season.title,
                                  hint: t.createModal.placeholders.season,
                                  onChange: (v) => _updateSeason(
                                    i,
                                    widget.seasons[i].copyWith(title: v),
                                  ),
                                ),
                              ),
                              SizedBox(
                                width: wide ? available * .3 : available,
                                child: CreateTextField(
                                  value: season.totalEpisodes,
                                  number: true,
                                  hint: t.createModal.fields.episodes,
                                  onChange: (v) => _updateSeason(
                                    i,
                                    widget.seasons[i].copyWith(
                                      totalEpisodes: v,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          onPressed: () => _removeSeason(i),
                          icon: const Icon(LucideIcons.minus),
                          tooltip: t.createModal.removeSeason,
                        ),
                      ],
                    );
                  },
                ),
              ),
        ],
      ],
    );
  }
}
