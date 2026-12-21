library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import 'package:tsundoku_flutter/entities/media/model/media_labels.dart';
import 'package:tsundoku_flutter/shared/i18n/index.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_tokens.dart';
import 'package:tsundoku_flutter/shared/types/dtos.dart';
import 'package:tsundoku_flutter/shared/types/enums.dart';
import 'package:tsundoku_flutter/shared/ui/segmented_control.dart';
import 'package:tsundoku_flutter/shared/ui/text_field.dart';

class SmartListBuilder extends ConsumerStatefulWidget {
  final SmartListQuery query;
  final ValueChanged<SmartListQuery> onQueryChange;
  final ValueChanged<bool>? onValidityChanged;

  const SmartListBuilder({
    super.key,
    required this.query,
    required this.onQueryChange,
    this.onValidityChanged,
  });

  @override
  ConsumerState<SmartListBuilder> createState() => _SmartListBuilderState();
}

class _SmartListBuilderState extends ConsumerState<SmartListBuilder> {
  late final TextEditingController _creatorController;
  late final TextEditingController _minScoreController;
  late final TextEditingController _minRatingController;
  late final TextEditingController _yearFromController;
  late final TextEditingController _yearToController;
  late final TextEditingController _durationController;
  late final TextEditingController _episodesController;
  late final TextEditingController _pagesController;
  late final TextEditingController _chaptersController;
  late final TextEditingController _limitController;

  @override
  void initState() {
    super.initState();
    _creatorController = TextEditingController(
      text: widget.query.creatorContains ?? '',
    );
    _minScoreController = TextEditingController(
      text: widget.query.minScore?.toString() ?? '',
    );
    _minRatingController = TextEditingController(
      text: widget.query.minExternalRating?.toString() ?? '',
    );
    _yearFromController = TextEditingController(
      text: widget.query.releaseYearFrom?.toString() ?? '',
    );
    _yearToController = TextEditingController(
      text: widget.query.releaseYearTo?.toString() ?? '',
    );
    _durationController = TextEditingController(
      text: widget.query.maxDurationMinutes?.toString() ?? '',
    );
    _episodesController = TextEditingController(
      text: widget.query.maxEpisodes?.toString() ?? '',
    );
    _pagesController = TextEditingController(
      text: widget.query.maxPages?.toString() ?? '',
    );
    _chaptersController = TextEditingController(
      text: widget.query.maxChapters?.toString() ?? '',
    );
    _limitController = TextEditingController(
      text: widget.query.limit?.toString() ?? '',
    );
  }

  @override
  void dispose() {
    _creatorController.dispose();
    _minScoreController.dispose();
    _minRatingController.dispose();
    _yearFromController.dispose();
    _yearToController.dispose();
    _durationController.dispose();
    _episodesController.dispose();
    _pagesController.dispose();
    _chaptersController.dispose();
    _limitController.dispose();
    super.dispose();
  }

  void _report(SmartListQuery query) {
    // A non-number must not silently clear the corresponding rule.
    final integers = [
      _minScoreController,
      _yearFromController,
      _yearToController,
      _durationController,
      _episodesController,
      _pagesController,
      _chaptersController,
      _limitController,
    ];
    final rating = _minRatingController.text.trim();
    final valid =
        integers.every((field) {
          final value = field.text.trim();
          return value.isEmpty || int.tryParse(value) != null;
        }) &&
        (rating.isEmpty || double.tryParse(rating)?.isFinite == true);
    widget.onValidityChanged?.call(valid);
    widget.onQueryChange(query);
  }

  void _toggleCategory(String cat) {
    final current = widget.query.categories ?? const <String>[];
    final next = current.contains(cat)
        ? current.where((c) => c != cat).toList()
        : [...current, cat];
    _report(widget.query.copyWith(categories: next.isNotEmpty ? next : null));
  }

  void _toggleStatus(int status) {
    final current = widget.query.statuses ?? const <int>[];
    final next = current.contains(status)
        ? current.where((s) => s != status).toList()
        : [...current, status];
    _report(widget.query.copyWith(statuses: next.isNotEmpty ? next : null));
  }

  void _applyPreset(SmartListQuery presetQuery) {
    _creatorController.text = presetQuery.creatorContains ?? '';
    _minScoreController.text = presetQuery.minScore?.toString() ?? '';
    _minRatingController.text = presetQuery.minExternalRating?.toString() ?? '';
    _yearFromController.text = presetQuery.releaseYearFrom?.toString() ?? '';
    _yearToController.text = presetQuery.releaseYearTo?.toString() ?? '';
    _durationController.text = presetQuery.maxDurationMinutes?.toString() ?? '';
    _episodesController.text = presetQuery.maxEpisodes?.toString() ?? '';
    _pagesController.text = presetQuery.maxPages?.toString() ?? '';
    _chaptersController.text = presetQuery.maxChapters?.toString() ?? '';
    _limitController.text = presetQuery.limit?.toString() ?? '';
    _report(presetQuery);
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(tProvider);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        // 1. Presets
        _buildSection(
          title: t.views.smartPresets,
          showDivider: false,
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _buildPresetChip(
                icon: LucideIcons.trophy,
                label: t.views.smartPresetMasterpieces,
                onTap: () => _applyPreset(
                  const SmartListQuery(
                    minScore: 9,
                    sortBy: 'score',
                    sortOrder: 'desc',
                  ),
                ),
              ),
              _buildPresetChip(
                icon: LucideIcons.film,
                label: t.views.smartPresetMovieNight,
                onTap: () => _applyPreset(
                  const SmartListQuery(
                    categories: ['movie'],
                    statuses: [0],
                    maxDurationMinutes: 100,
                  ),
                ),
              ),
              _buildPresetChip(
                icon: LucideIcons.zap,
                label: t.views.smartPresetShortAnime,
                onTap: () => _applyPreset(
                  const SmartListQuery(
                    categories: ['anime'],
                    statuses: [0],
                    maxEpisodes: 13,
                  ),
                ),
              ),
              _buildPresetChip(
                icon: LucideIcons.gem,
                label: t.views.smartPresetHighRated,
                onTap: () => _applyPreset(
                  const SmartListQuery(
                    statuses: [0],
                    minExternalRating: 8.0,
                    sortBy: 'externalRating',
                    sortOrder: 'desc',
                  ),
                ),
              ),
              _buildPresetChip(
                icon: LucideIcons.bookOpen,
                label: t.views.smartPresetShortBooks,
                onTap: () => _applyPreset(
                  const SmartListQuery(
                    categories: ['book'],
                    statuses: [0],
                    maxPages: 250,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // 2. Scope: categories + statuses + releaseStatus
        _buildSection(
          title: t.views.smartSectionScope,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Categories
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children:
                    [
                      ('game', t.views.smartCategoryGame),
                      ('anime', t.views.smartCategoryAnime),
                      ('manga', t.views.smartCategoryManga),
                      ('movie', t.views.smartCategoryMovie),
                      ('tvshow', t.views.smartCategoryTvShow),
                      ('book', t.views.smartCategoryBook),
                    ].map((item) {
                      final active = (widget.query.categories ?? const [])
                          .contains(item.$1);
                      return FilterChip(
                        label: Text(item.$2),
                        selected: active,
                        onSelected: (_) => _toggleCategory(item.$1),
                      );
                    }).toList(),
              ),
              const SizedBox(height: 12),

              // Statuses
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children:
                    [
                      (0, statusLabel(MediaStatus.planned, t)),
                      (1, statusLabel(MediaStatus.inProgress, t)),
                      (2, statusLabel(MediaStatus.completed, t)),
                      (3, statusLabel(MediaStatus.onHold, t)),
                      (4, statusLabel(MediaStatus.dropped, t)),
                    ].map((item) {
                      final active = (widget.query.statuses ?? const [])
                          .contains(item.$1);
                      return FilterChip(
                        label: Text(item.$2),
                        selected: active,
                        onSelected: (_) => _toggleStatus(item.$1),
                      );
                    }).toList(),
              ),
              const SizedBox(height: 12),

              // Release Status
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 256),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      t.views.smartReleaseStatusLabel,
                      style: Theme.of(context).textTheme.labelLarge,
                    ),
                    const SizedBox(height: Workspace.related),
                    DropdownButtonFormField<String>(
                      isExpanded: true,
                      key: ValueKey(widget.query.releaseStatus ?? ''),
                      initialValue: widget.query.releaseStatus ?? '',
                      itemHeight: null,
                      items:
                          [
                            ('', t.views.smartReleaseStatusAny),
                            ('FINISHED', t.views.smartReleaseStatusFinished),
                            ('RELEASING', t.views.smartReleaseStatusReleasing),
                            (
                              'NOT_YET_RELEASED',
                              t.views.smartReleaseStatusAnnounced,
                            ),
                          ].map((opt) {
                            return DropdownMenuItem<String>(
                              value: opt.$1,
                              child: Text(
                                opt.$2,
                                overflow: TextOverflow.ellipsis,
                              ),
                            );
                          }).toList(),
                      onChanged: (val) {
                        _report(
                          widget.query.copyWith(
                            releaseStatus: val != null && val.isNotEmpty
                                ? val
                                : null,
                          ),
                        );
                      },
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // 3. Quality & Score
        _buildSection(
          title: t.views.smartSectionQuality,
          child: Wrap(
            crossAxisAlignment: WrapCrossAlignment.end,
            spacing: 12,
            runSpacing: 8,
            children: [
              // Min Score
              SizedBox(
                width: 140,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      t.views.smartMinScore,
                      style: Theme.of(context).textTheme.labelLarge,
                    ),
                    const SizedBox(height: Workspace.related),
                    TsundokuTextField(
                      controller: _minScoreController,
                      keyboardType: TextInputType.number,
                      placeholder: '1–10',
                      prefixIcon: const Icon(LucideIcons.star, size: 14),
                      onChanged: (val) {
                        final parsed = int.tryParse(val.trim());
                        _report(widget.query.copyWith(minScore: parsed));
                      },
                    ),
                  ],
                ),
              ),

              // Min External Rating
              SizedBox(
                width: 140,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      t.views.smartMinExternalRating,
                      style: Theme.of(context).textTheme.labelLarge,
                    ),
                    const SizedBox(height: Workspace.related),
                    TsundokuTextField(
                      controller: _minRatingController,
                      keyboardType: TextInputType.number,
                      placeholder: '0–10',
                      prefixIcon: const Icon(LucideIcons.star, size: 14),
                      onChanged: (val) {
                        final parsed = double.tryParse(val.trim());
                        _report(
                          widget.query.copyWith(minExternalRating: parsed),
                        );
                      },
                    ),
                  ],
                ),
              ),

              SizedBox(
                width: 240,
                child: CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  value: widget.query.onlyUnrated ?? false,
                  title: Text(t.views.smartOnlyUnrated),
                  onChanged: (val) => _report(
                    widget.query.copyWith(
                      onlyUnrated: val == true ? true : null,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // 4. Volumes (2x2 grid)
        _buildSection(
          title: t.views.smartSectionVolumes,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final minWidth = MediaQuery.textScalerOf(context).scale(14) * 14;
              final width =
                  constraints.maxWidth < 2 * minWidth + Workspace.field
                  ? constraints.maxWidth
                  : (constraints.maxWidth - Workspace.field) / 2;
              return Wrap(
                spacing: Workspace.field,
                runSpacing: Workspace.field,
                children: [
                  SizedBox(
                    width: width,
                    child: _buildVolumeField(
                      label: t.views.smartMaxDuration,
                      hint: t.views.smartMaxDurationPlaceholder,
                      unit: t.views.smartUnitMinutes,
                      controller: _durationController,
                      onChanged: (val) {
                        _report(
                          widget.query.copyWith(
                            maxDurationMinutes: int.tryParse(val.trim()),
                          ),
                        );
                      },
                    ),
                  ),
                  SizedBox(
                    width: width,
                    child: _buildVolumeField(
                      label: t.views.smartMaxEpisodes,
                      hint: t.views.smartMaxEpisodesPlaceholder,
                      unit: t.views.smartUnitEpisodes,
                      controller: _episodesController,
                      onChanged: (val) {
                        _report(
                          widget.query.copyWith(
                            maxEpisodes: int.tryParse(val.trim()),
                          ),
                        );
                      },
                    ),
                  ),
                  SizedBox(
                    width: width,
                    child: _buildVolumeField(
                      label: t.views.smartMaxPages,
                      hint: t.views.smartMaxPagesPlaceholder,
                      unit: t.views.smartUnitPages,
                      controller: _pagesController,
                      onChanged: (val) {
                        _report(
                          widget.query.copyWith(
                            maxPages: int.tryParse(val.trim()),
                          ),
                        );
                      },
                    ),
                  ),
                  SizedBox(
                    width: width,
                    child: _buildVolumeField(
                      label: t.views.smartMaxChapters,
                      hint: t.views.smartMaxChaptersPlaceholder,
                      unit: t.views.smartUnitChapters,
                      controller: _chaptersController,
                      onChanged: (val) {
                        _report(
                          widget.query.copyWith(
                            maxChapters: int.tryParse(val.trim()),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              );
            },
          ),
        ),
        const SizedBox(height: 16),

        // 5. Period and authorship
        _buildSection(
          title: t.views.smartSectionPeriod,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Flexible(
                    child: SizedBox(
                      width: 112,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            t.views.smartYearFrom,
                            style: Theme.of(context).textTheme.labelLarge,
                          ),
                          const SizedBox(height: Workspace.related),
                          TsundokuTextField(
                            controller: _yearFromController,
                            keyboardType: TextInputType.number,
                            placeholder: '2000',
                            onChanged: (val) {
                              _report(
                                widget.query.copyWith(
                                  releaseYearFrom: int.tryParse(val.trim()),
                                ),
                              );
                            },
                          ),
                        ],
                      ),
                    ),
                  ),
                  const Padding(
                    padding: EdgeInsets.fromLTRB(8, 0, 8, 8),
                    child: Text('—'),
                  ),
                  Flexible(
                    child: SizedBox(
                      width: 112,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            t.views.smartYearTo,
                            style: Theme.of(context).textTheme.labelLarge,
                          ),
                          const SizedBox(height: Workspace.related),
                          TsundokuTextField(
                            controller: _yearToController,
                            keyboardType: TextInputType.number,
                            placeholder: '2024',
                            onChanged: (val) {
                              _report(
                                widget.query.copyWith(
                                  releaseYearTo: int.tryParse(val.trim()),
                                ),
                              );
                            },
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    t.views.smartCreator,
                    style: Theme.of(context).textTheme.labelLarge,
                  ),
                  const SizedBox(height: Workspace.related),
                  TsundokuTextField(
                    controller: _creatorController,
                    placeholder: t.views.smartCreatorPlaceholder,
                    prefixIcon: const Icon(LucideIcons.search, size: 14),
                    onChanged: (val) {
                      _report(
                        widget.query.copyWith(
                          creatorContains: val.trim().isNotEmpty
                              ? val.trim()
                              : null,
                        ),
                      );
                    },
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // 6. Sort and Limit
        _buildSection(
          title: t.views.smartSectionSort,
          child: Wrap(
            crossAxisAlignment: WrapCrossAlignment.end,
            spacing: 8,
            runSpacing: 8,
            children: [
              SizedBox(
                width: 192,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      t.views.smartSortBy,
                      style: Theme.of(context).textTheme.labelLarge,
                    ),
                    const SizedBox(height: Workspace.related),
                    DropdownButtonFormField<String>(
                      isExpanded: true,
                      key: ValueKey(widget.query.sortBy ?? 'createdAt'),
                      initialValue: widget.query.sortBy ?? 'createdAt',
                      itemHeight: null,
                      items:
                          [
                            ('createdAt', t.views.smartSortCreatedAt),
                            ('score', t.views.smartSortScore),
                            ('externalRating', t.views.smartSortExternalRating),
                            ('releaseYear', t.views.smartSortReleaseYear),
                            ('title', t.views.smartSortTitle),
                          ].map((opt) {
                            return DropdownMenuItem<String>(
                              value: opt.$1,
                              child: Text(
                                opt.$2,
                                overflow: TextOverflow.ellipsis,
                              ),
                            );
                          }).toList(),
                      onChanged: (val) {
                        _report(
                          widget.query.copyWith(sortBy: val ?? 'createdAt'),
                        );
                      },
                    ),
                  ],
                ),
              ),
              SizedBox(
                width: 192,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      t.views.smartSortOrder,
                      style: Theme.of(context).textTheme.labelLarge,
                    ),
                    const SizedBox(height: Workspace.related),
                    DropdownButtonFormField<String>(
                      isExpanded: true,
                      key: ValueKey(widget.query.sortOrder ?? 'desc'),
                      initialValue: widget.query.sortOrder ?? 'desc',
                      itemHeight: null,
                      items:
                          [
                            ('desc', t.views.smartSortDesc),
                            ('asc', t.views.smartSortAsc),
                          ].map((opt) {
                            return DropdownMenuItem<String>(
                              value: opt.$1,
                              child: Text(
                                opt.$2,
                                overflow: TextOverflow.ellipsis,
                              ),
                            );
                          }).toList(),
                      onChanged: (val) {
                        _report(
                          widget.query.copyWith(sortOrder: val ?? 'desc'),
                        );
                      },
                    ),
                  ],
                ),
              ),
              SizedBox(
                width: 90,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      t.views.smartLimit,
                      style: Theme.of(context).textTheme.labelLarge,
                    ),
                    const SizedBox(height: Workspace.related),
                    TsundokuTextField(
                      controller: _limitController,
                      keyboardType: TextInputType.number,
                      placeholder: '50',
                      onChanged: (val) {
                        _report(
                          widget.query.copyWith(
                            limit: int.tryParse(val.trim()),
                          ),
                        );
                      },
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildSection({
    required String title,
    required Widget child,
    bool showDivider = true,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (showDivider) ...[
          const Divider(height: Workspace.hairline),
          const SizedBox(height: 16),
        ],
        TsundokuSectionHeader(title),
        const SizedBox(height: 12),
        child,
      ],
    );
  }

  Widget _buildPresetChip({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) => OutlinedButton.icon(
    onPressed: onTap,
    icon: Icon(icon),
    label: Text(label),
  );

  Widget _buildVolumeField({
    required String label,
    required String hint,
    required String unit,
    required TextEditingController controller,
    required ValueChanged<String> onChanged,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: Theme.of(context).textTheme.labelLarge),
        const SizedBox(height: Workspace.related),
        TsundokuTextField(
          controller: controller,
          keyboardType: TextInputType.number,
          placeholder: hint,
          suffix: Text(unit, style: Theme.of(context).textTheme.bodySmall),
          onChanged: onChanged,
        ),
      ],
    );
  }
}
