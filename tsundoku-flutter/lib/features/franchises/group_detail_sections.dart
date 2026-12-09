part of '../../views/franchise_group_detail_view.dart';

const _numbers = TextStyle(
  fontFamily: 'Inter',
  fontFeatures: [FontFeature.tabularFigures()],
);

List<FranchiseCover> _availableCovers(FranchiseDetails group) => group
    .pooledCovers
    .where((cover) => cover.coverUrl?.trim().isNotEmpty ?? false)
    .toList(growable: false);

List<FranchiseSynopsis> _availableSynopses(FranchiseDetails group) =>
    [...group.synopses]..sort((a, b) => a.orderIndex.compareTo(b.orderIndex));

String _groupProgressValue(int current, int total, Translations t) {
  final value = formatNumber(current, t.locale);
  return total > 0
      ? '$value / ${formatNumber(total, t.locale)}'
      : value;
}

String _groupProgressUnitLabel(List<MediaItem> members, Translations t) {
  final labels = members
      .map(
        (item) => switch (item.type) {
          MediaType.tvshow => t.detail.episodesLabel,
          MediaType.manga => t.detail.chaptersLabel,
          MediaType.movie => t.franchise.titles,
          MediaType.game => t.franchise.hours,
          MediaType.book
              when (item.totalPages ?? 0) > 0 || (item.currentPage ?? 0) > 0 =>
            t.detail.pagesLabel,
          MediaType.book
              when (item.totalChapters ?? 0) > 0 ||
                  (item.currentChapter ?? 0) > 0 =>
            t.detail.chaptersLabel,
          MediaType.book
              when (item.totalVolumes ?? 0) > 0 ||
                  (item.currentVolume ?? 0) > 0 =>
            t.detail.volumesLabel,
          MediaType.book =>
            item.format == 'light_novel' || item.format == 'web_novel'
                ? t.detail.chaptersLabel
                : t.detail.pagesLabel,
        },
      )
      .toSet();
  return labels.length == 1 ? labels.single : t.franchise.progressUnits;
}

String _mediaTypeLabel(String type, Translations t) => switch (type) {
  'anime' => t.navigation.anime,
  'book' => t.types.book,
  'game' => t.types.game,
  'manga' => t.types.manga,
  'movie' => t.types.movie,
  'tvshow' => t.types.tvshow,
  _ => type,
};

class _GroupToolbar extends StatelessWidget {
  const _GroupToolbar({
    required this.t,
    required this.group,
    required this.tab,
    required this.busy,
    required this.onBack,
    required this.onEdit,
    required this.onUngroup,
    required this.onTab,
  });

  final Translations t;
  final FranchiseDetails? group;
  final _GroupTab tab;
  final bool busy;
  final VoidCallback onBack;
  final VoidCallback? onEdit;
  final VoidCallback? onUngroup;
  final ValueChanged<_GroupTab> onTab;

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      border: Border(
        bottom: BorderSide(color: TsundokuTheme.of(context).borderSubtle),
      ),
    ),
    padding: const EdgeInsets.fromLTRB(20, 12, 20, 10),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 10,
      children: [
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          runSpacing: 8,
          children: [
            _GroupAction(
              label: t.detail.backToLibrary,
              icon: LucideIcons.arrowLeft,
              onPressed: onBack,
            ),
            if (group != null) ...[
              _GroupAction(
                label: t.franchise.editGrouping,
                icon: LucideIcons.pencil,
                onPressed: busy ? null : onEdit,
              ),
              _GroupAction(
                label: t.franchise.ungroup,
                icon: LucideIcons.unlink,
                onPressed: busy ? null : onUngroup,
              ),
            ],
          ],
        ),
        if (group != null && tab != _GroupTab.overview)
          Text(
            group!.summary.title,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
          ),
        if (group != null)
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final (item, label) in [
                (_GroupTab.overview, t.detail.tabOverview),
                (_GroupTab.gallery, t.detail.tabGallery),
                (_GroupTab.related, t.detail.tabRelatedMedia),
                (_GroupTab.recommendations, t.detail.tabRecommendations),
              ])
                Semantics(
                  selected: tab == item,
                  child: _GroupAction(
                    label: label,
                    variant: tab == item
                        ? ButtonVariant.secondary
                        : ButtonVariant.ghost,
                    onPressed: () => onTab(item),
                  ),
                ),
            ],
          ),
      ],
    ),
  );
}

class _GroupLoadState extends StatelessWidget {
  const _GroupLoadState({
    required this.t,
    required this.error,
    required this.onRetry,
  });

  final Translations t;
  final Object? error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final error = this.error;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: error == null
            ? Text(t.common.loading)
            : Column(
                mainAxisSize: MainAxisSize.min,
                spacing: 8,
                children: [
                  Text(t.franchise.loadingFailed),
                  Text(
                    errorMessage(error, t.locale),
                    textAlign: TextAlign.center,
                  ),
                  _GroupAction(label: t.common.retry, onPressed: onRetry),
                ],
              ),
      ),
    );
  }
}

class _GroupAction extends StatelessWidget {
  const _GroupAction({
    required this.label,
    this.icon,
    this.onPressed,
    this.iconOnly = false,
    this.variant = ButtonVariant.outline,
  });

  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final bool iconOnly;
  final ButtonVariant variant;

  @override
  Widget build(BuildContext context) {
    final visual = TsundokuButton(
      size: ButtonSize.sm,
      variant: variant,
      disabled: onPressed == null,
      onPressed: onPressed,
      iconOnly: iconOnly,
      child: iconOnly
          ? Icon(icon, size: 15)
          : Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 6,
              children: [
                if (icon != null) Icon(icon, size: 15),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
    );
    return iconOnly ? Tooltip(message: label, child: visual) : visual;
  }
}

class _GroupSection extends StatelessWidget {
  const _GroupSection({
    required this.title,
    required this.children,
    this.actions = const [],
  });

  final String title;
  final List<Widget> children;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final theme = TsundokuTheme.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: theme.bgSurface,
        border: Border.all(color: theme.borderSubtle),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 12,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 6,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    title,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                if (actions.isNotEmpty)
                  Wrap(spacing: 6, runSpacing: 6, children: actions),
              ],
            ),
            ...children,
          ],
        ),
      ),
    );
  }
}

class _GroupOverviewHeader extends StatelessWidget {
  const _GroupOverviewHeader({
    required this.t,
    required this.group,
    required this.coverId,
    required this.coverBusy,
    required this.onCover,
    required this.onPrimaryCover,
  });

  final Translations t;
  final FranchiseDetails group;
  final String? coverId;
  final bool coverBusy;
  final ValueChanged<String> onCover;
  final ValueChanged<String> onPrimaryCover;

  @override
  Widget build(BuildContext context) {
    final summary = group.summary;
    final theme = TsundokuTheme.of(context);
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        Text(
          summary.title,
          style: const TextStyle(
            fontSize: 30,
            height: 1.15,
            fontWeight: FontWeight.w700,
          ),
        ),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: DecoratedBox(
            decoration: BoxDecoration(
              border: Border.all(color: theme.borderStrong),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              child: Text(statusLabel(summary.completionStatus, t)),
            ),
          ),
        ),
        _GroupCharacteristics(t: t, summary: summary),
        _GroupRatings(t: t, group: group),
      ],
    );
    final cover = _GroupCoverViewer(
      t: t,
      group: group,
      coverId: coverId,
      busy: coverBusy,
      onCover: onCover,
      onPrimaryCover: onPrimaryCover,
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 630) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 14,
            children: [
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: SizedBox(width: 210, child: cover),
              ),
              content,
            ],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 20,
          children: [
            SizedBox(width: 206, child: cover),
            Expanded(child: content),
          ],
        );
      },
    );
  }
}

class _GroupCoverViewer extends StatelessWidget {
  const _GroupCoverViewer({
    required this.t,
    required this.group,
    required this.coverId,
    required this.busy,
    required this.onCover,
    required this.onPrimaryCover,
  });

  final Translations t;
  final FranchiseDetails group;
  final String? coverId;
  final bool busy;
  final ValueChanged<String> onCover;
  final ValueChanged<String> onPrimaryCover;

  @override
  Widget build(BuildContext context) {
    final covers = _availableCovers(group);
    final index = covers.indexWhere((cover) => cover.mediaId == coverId);
    final selected = index < 0 ? covers.firstOrNull : covers[index];
    final shown = index < 0 ? 0 : index;
    final primary = selected?.mediaId == group.summary.primaryCoverMediaId;
    final theme = TsundokuTheme.of(context);
    final heroUrl = primary
        ? group.customCoverUrl ?? selected?.coverUrl
        : selected?.coverUrl ?? group.summary.coverUrl;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        AspectRatio(
          aspectRatio: 2 / 3,
          child: _GroupImage(
            url: heroUrl,
            width: 206,
            height: 309,
            label: selected?.title ?? group.summary.title,
          ),
        ),
        if (selected != null) ...[
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _GroupAction(
                label: t.franchise.previousCover,
                icon: LucideIcons.chevronLeft,
                iconOnly: true,
                onPressed: shown == 0
                    ? null
                    : () => onCover(covers[shown - 1].mediaId),
              ),
              Text('${shown + 1} / ${covers.length}', style: _numbers),
              _GroupAction(
                label: t.franchise.nextCover,
                icon: LucideIcons.chevronRight,
                iconOnly: true,
                onPressed: shown == covers.length - 1
                    ? null
                    : () => onCover(covers[shown + 1].mediaId),
              ),
            ],
          ),
          SizedBox(
            height: 49,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: covers.length,
              separatorBuilder: (_, _) => const SizedBox(width: 6),
              itemBuilder: (_, index) {
                final cover = covers[index];
                final isSelected = index == shown;
                return Tooltip(
                  message: cover.title,
                  child: Semantics(
                    selected: isSelected,
                    button: true,
                    child: InkWell(
                      splashFactory: NoSplash.splashFactory,
                      borderRadius: BorderRadius.circular(7),
                      onTap: () => onCover(cover.mediaId),
                      child: Container(
                        padding: const EdgeInsets.all(2),
                        decoration: BoxDecoration(
                          border: Border.all(
                            color: isSelected
                                ? theme.accent
                                : theme.borderSubtle,
                          ),
                          borderRadius: BorderRadius.circular(7),
                        ),
                        child: _GroupImage(
                          url: cover.coverUrl,
                          width: 29,
                          height: 43,
                          label: cover.title,
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          _GroupAction(
            label: primary
                ? t.franchise.primaryCover
                : t.franchise.markPrimaryCover,
            icon: primary ? LucideIcons.check : LucideIcons.image,
            onPressed: busy || primary
                ? null
                : () => onPrimaryCover(selected.mediaId),
          ),
        ],
      ],
    );
  }
}

class _GroupImage extends StatelessWidget {
  const _GroupImage({
    required this.url,
    required this.width,
    required this.height,
    required this.label,
  });

  final String? url;
  final double width;
  final double height;
  final String label;

  @override
  Widget build(BuildContext context) {
    final th = TsundokuTheme.of(context);
    final placeholder = ColoredBox(
      color: th.bgElevated,
      child: SizedBox(
        width: width,
        height: height,
        child: Icon(
          LucideIcons.image,
          color: th.textMuted,
          size: width < 50 ? 13 : 26,
        ),
      ),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(width > 100 ? 10 : 4),
      child: url == null || url!.isEmpty
          ? placeholder
          : TsundokuImage(
              src: url,
              width: width,
              height: height,
              semanticLabel: label,
              placeholder: placeholder,
              errorWidget: placeholder,
            ),
    );
  }
}

class _GroupCharacteristics extends StatelessWidget {
  const _GroupCharacteristics({required this.t, required this.summary});

  final Translations t;
  final FranchiseSummary summary;

  @override
  Widget build(BuildContext context) {
    final genres = [
      for (final genre in summary.genres.map(resolveGenreSlug).toSet())
        ?t.genres.genres[genre],
    ];
    final type = _mediaTypeLabel(summary.mediaType, t);
    final formats = [
      for (final format in summary.formats)
        (t.detail.bookFormats[format] ??
                t['detail.mangaFormats.$format'] as String?) ??
            format,
    ];
    final release = switch (summary.releaseStatus.toUpperCase()) {
      'RELEASING' ||
      'ONGOING' ||
      'ANNOUNCED' => t.detail.releaseStatuses.releasing,
      'FINISHED' || 'COMPLETED' => t.detail.releaseStatuses.finished,
      _ => '—',
    };
    final facts = [
      (
        t.detail.formatLabel,
        [type, ...formats.where((format) => format != type)].join(' · '),
      ),
      (t.franchise.startedAt, detail.formatDate(summary.startedAt, t)),
      (t.franchise.completedAt, detail.formatDate(summary.completedAt, t)),
      (t.franchise.releaseStatus, release),
      if (summary.totalEpisodes > 0)
        (t.detail.episodesLabel, '${summary.totalEpisodes}'),
      if (summary.totalChapters > 0)
        (t.detail.chaptersLabel, '${summary.totalChapters}'),
      if (summary.totalPages > 0)
        (t.detail.pagesLabel, '${summary.totalPages}'),
      if (summary.authors.isNotEmpty)
        (t.franchise.authors, summary.authors.join(' · ')),
      if (genres.isNotEmpty) (t.detail.genresLabel, genres.join(' · ')),
    ];
    return _GroupSection(
      title: t.franchise.characteristics,
      children: [
        for (final (label, value) in facts)
          _GroupFact(label: label, value: value),
      ],
    );
  }
}

class _GroupFact extends StatelessWidget {
  const _GroupFact({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: 12,
    children: [
      Expanded(
        flex: 2,
        child: Text(
          label,
          style: TextStyle(color: TsundokuTheme.of(context).textSecondary),
        ),
      ),
      Expanded(flex: 3, child: Text(value, style: _numbers)),
    ],
  );
}

class _GroupRatings extends StatelessWidget {
  const _GroupRatings({required this.t, required this.group});

  final Translations t;
  final FranchiseDetails group;

  @override
  Widget build(BuildContext context) => _GroupSection(
    title: t.franchise.ratings,
    children: [
      _GroupFact(
        label: group.userRatingOverride == null
            ? t.franchise.userAverage
            : t.franchise.userOverride,
        value: group.summary.userRating?.toStringAsFixed(1) ?? '—',
      ),
      for (final rating in group.externalRatings)
        _GroupFact(
          label: rating.source,
          value: rating.rating.toStringAsFixed(1),
        ),
    ],
  );
}

class _GroupProgressPanel extends StatelessWidget {
  const _GroupProgressPanel({
    required this.t,
    required this.progress,
    required this.unitLabel,
    required this.members,
    required this.busy,
    required this.onOpen,
    required this.onStep,
  });

  final Translations t;
  final FranchiseProgress progress;
  final String unitLabel;
  final List<FranchiseMemberProgress> members;
  final Set<String> busy;
  final ValueChanged<String> onOpen;
  final void Function(FranchiseMemberProgress, int) onStep;

  static const _colors = [
    Color(0xFF818CF8),
    Color(0xFF38BDF8),
    Color(0xFF34D399),
    Color(0xFFFBBF24),
    Color(0xFFF472B6),
    Color(0xFFC084FC),
  ];

  @override
  Widget build(BuildContext context) {
    final ratio = progress.sumTotal > 0
        ? (progress.sumCurrent / progress.sumTotal).clamp(0.0, 1.0)
        : progress.totalMembers > 0
        ? (progress.completedMembers / progress.totalMembers).clamp(0.0, 1.0)
        : 0.0;
    return _GroupSection(
      title: t.franchise.progressTitle,
      children: [
        Row(
          spacing: 16,
          children: [
            SizedBox.square(
              dimension: 54,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Positioned.fill(
                    child: CircularProgressIndicator(
                      value: ratio,
                      strokeWidth: 4,
                    ),
                  ),
                  Text(
                    '${(ratio * 100).round()}%',
                    style: _numbers.copyWith(fontSize: 11),
                  ),
                ],
              ),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 4,
                children: [
                  Text(
                    t.franchise.membersCompleted(
                      current: progress.completedMembers,
                      total: progress.totalMembers,
                    ),
                  ),
                  Wrap(
                    spacing: 12,
                    runSpacing: 4,
                    children: [
                      Text(
                        '$unitLabel · ${_groupProgressValue(progress.sumCurrent, progress.sumTotal, t)}',
                        style: _numbers,
                      ),
                      Tooltip(
                        message: t.franchise.timeSpent,
                        child: Text(
                          t.detail.factsMinutes(
                            minutes: progress.totalTimeMinutes.round(),
                          ),
                          style: _numbers,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
        if (members.isNotEmpty)
          Row(
            spacing: 3,
            children: [
              for (final (index, member) in members.indexed)
                Expanded(
                  flex: member.totalProgress.clamp(1, 100000),
                  child: Tooltip(
                    key: ValueKey(
                      'franchise-progress-segment-${member.mediaId}',
                    ),
                    message:
                        '${member.title} · ${_groupProgressValue(member.currentProgress, member.totalProgress, t)}',
                    child: LinearProgressIndicator(
                      borderRadius: BorderRadius.circular(3),
                      minHeight: 8,
                      color: _colors[index % _colors.length],
                      backgroundColor: _colors[index % _colors.length]
                          .withValues(alpha: .28),
                      value: member.totalProgress > 0
                          ? (member.currentProgress / member.totalProgress)
                                .clamp(0.0, 1.0)
                          : member.completionStatus == MediaStatus.completed
                          ? 1
                          : 0,
                    ),
                  ),
                ),
            ],
          ),
        for (final (index, member) in members.indexed)
          _GroupMemberProgressRow(
            t: t,
            progress: member,
            color: _colors[index % _colors.length],
            busy: busy.contains(member.mediaId),
            onOpen: () => onOpen(member.mediaId),
            onStep: (delta) => onStep(member, delta),
          ),
      ],
    );
  }
}

class _GroupMemberProgressRow extends StatelessWidget {
  const _GroupMemberProgressRow({
    required this.t,
    required this.progress,
    required this.color,
    required this.busy,
    required this.onOpen,
    required this.onStep,
  });

  final Translations t;
  final FranchiseMemberProgress progress;
  final Color color;
  final bool busy;
  final VoidCallback onOpen;
  final ValueChanged<int> onStep;

  @override
  Widget build(BuildContext context) {
    final theme = TsundokuTheme.of(context);
    return Row(
      spacing: 8,
      children: [
        Container(
          width: 4,
          height: 30,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _GroupLink(title: progress.title, onOpen: onOpen),
              Text(
                statusLabel(progress.completionStatus, t),
                style: TextStyle(color: theme.textSecondary, fontSize: 12),
              ),
            ],
          ),
        ),
        _GroupAction(
          label: t.franchise.decreaseProgress(title: progress.title),
          icon: LucideIcons.minus,
          iconOnly: true,
          onPressed: busy || progress.currentProgress <= 0
              ? null
              : () => onStep(-1),
        ),
        Text(
          _groupProgressValue(
            progress.currentProgress,
            progress.totalProgress,
            t,
          ),
          style: _numbers,
        ),
        _GroupAction(
          label: t.franchise.increaseProgress(title: progress.title),
          icon: LucideIcons.plus,
          iconOnly: true,
          onPressed:
              busy ||
                  (progress.totalProgress > 0 &&
                      progress.currentProgress >= progress.totalProgress)
              ? null
              : () => onStep(1),
        ),
      ],
    );
  }
}

class _GroupSynopsisPanel extends StatelessWidget {
  const _GroupSynopsisPanel({
    required this.t,
    required this.synopses,
    required this.expanded,
    required this.onToggle,
    required this.onToggleAll,
  });

  final Translations t;
  final List<FranchiseSynopsis> synopses;
  final Set<String> expanded;
  final ValueChanged<String> onToggle;
  final ValueChanged<bool> onToggleAll;

  @override
  Widget build(BuildContext context) {
    final theme = TsundokuTheme.of(context);
    final allExpanded =
        synopses.isNotEmpty &&
        synopses.every((item) => expanded.contains(item.mediaId));
    return _GroupSection(
      title: t.detail.synopsisTitle,
      actions: [
        if (synopses.length > 1)
          _GroupAction(
            label: allExpanded
                ? t.franchise.collapseAll
                : t.franchise.expandAll,
            onPressed: () => onToggleAll(!allExpanded),
          ),
      ],
      children: [
        if (synopses.isEmpty) Text(t.detail.previewModal.noDescription),
        for (final item in synopses)
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                expanded: expanded.contains(item.mediaId),
                child: InkWell(
                  splashFactory: NoSplash.splashFactory,
                  onTap: () => onToggle(item.mediaId),
                  child: Container(
                    decoration: BoxDecoration(
                      border: Border(
                        bottom: BorderSide(color: theme.borderSubtle),
                      ),
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 9),
                    child: Row(
                      spacing: 8,
                      children: [
                        Text(
                          '${item.orderIndex}.',
                          style: _numbers.copyWith(color: theme.textSecondary),
                        ),
                        Expanded(
                          child: Text(
                            item.title,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ),
                        Icon(
                          expanded.contains(item.mediaId)
                              ? LucideIcons.chevronUp
                              : LucideIcons.chevronDown,
                          size: 16,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              if (expanded.contains(item.mediaId))
                Padding(
                  padding: const EdgeInsets.fromLTRB(0, 10, 4, 4),
                  child: Text(
                    item.synopsis?.trim().isNotEmpty == true
                        ? item.synopsis!
                        : t.detail.previewModal.noDescription,
                  ),
                ),
            ],
          ),
      ],
    );
  }
}

class _GroupLink extends StatelessWidget {
  const _GroupLink({required this.title, required this.onOpen});

  final String title;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) => Semantics(
    link: true,
    child: InkWell(
      splashFactory: NoSplash.splashFactory,
      onTap: onOpen,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Text(
          title,
          style: TextStyle(
            color: TsundokuTheme.of(context).accentSoft,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    ),
  );
}

class _GroupRelated extends StatelessWidget {
  const _GroupRelated({
    required this.t,
    required this.members,
    required this.onOpen,
  });

  final Translations t;
  final List<MediaItem> members;
  final ValueChanged<String> onOpen;

  @override
  Widget build(BuildContext context) => _GroupSection(
    title: t.detail.tabRelatedMedia,
    children: [
      for (final member in members)
        Row(
          spacing: 10,
          children: [
            _GroupImage(
              url: member.coverUrl,
              width: 42,
              height: 58,
              label: member.title,
            ),
            Expanded(
              child: _GroupLink(
                title: member.title,
                onOpen: () => onOpen(member.id),
              ),
            ),
          ],
        ),
      if (members.isEmpty) Text(t.detail.relatedEmpty),
    ],
  );
}

class _GroupRecommendations extends StatelessWidget {
  const _GroupRecommendations({
    required this.t,
    required this.recommendations,
    required this.busy,
    required this.onOpen,
    required this.onAdd,
    required this.onBlacklist,
  });

  final Translations t;
  final List<FranchiseRecommendation> recommendations;
  final Set<String> busy;
  final ValueChanged<String> onOpen;
  final ValueChanged<String> onAdd;
  final ValueChanged<String> onBlacklist;

  @override
  Widget build(BuildContext context) => _GroupSection(
    title: t.detail.tabRecommendations,
    children: [
      if (recommendations.isEmpty) Text(t.detail.noRecommendations),
      for (final item in recommendations)
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 10,
          children: [
            _GroupImage(
              url: item.coverUrl,
              width: 45,
              height: 64,
              label: item.title,
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 6,
                children: [
                  _GroupLink(
                    title: item.title,
                    onOpen: () => onOpen(item.mediaId),
                  ),
                  if (item.evidenceSummary.isNotEmpty)
                    Text(
                      '${item.evidenceSummary} · ${t.backgroundJobs.matchScore(score: item.matchConfidence)}',
                    ),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      _GroupAction(
                        label: t.franchise.addRecommendation,
                        icon: LucideIcons.plus,
                        onPressed: busy.contains(item.mediaId)
                            ? null
                            : () => onAdd(item.mediaId),
                      ),
                      _GroupAction(
                        label: t.franchise.blacklistRecommendation,
                        icon: LucideIcons.ban,
                        onPressed: busy.contains(item.mediaId)
                            ? null
                            : () => onBlacklist(item.mediaId),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
    ],
  );
}

class _GroupGallery extends StatelessWidget {
  const _GroupGallery({
    required this.t,
    required this.gallery,
    required this.onOpen,
  });

  final Translations t;
  final List<FranchiseGallery> gallery;
  final ValueChanged<String> onOpen;

  @override
  Widget build(BuildContext context) => _GroupSection(
    title: t.detail.tabGallery,
    children: [
      if (gallery.isEmpty) Text(t.franchise.noGallery),
      Wrap(
        spacing: 10,
        runSpacing: 10,
        children: [
          for (final entry in gallery)
            SizedBox(
              width: 150,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 5,
                children: [
                  InkWell(
                    splashFactory: NoSplash.splashFactory,
                    onTap: () => onOpen(entry.image.originalUrl),
                    child: _GroupImage(
                      label: entry.image.title ?? entry.memberTitle,
                      url: entry.image.thumbUrl,
                      width: 150,
                      height: 110,
                    ),
                  ),
                  Text(
                    entry.memberTitle,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
        ],
      ),
    ],
  );
}

class _GroupFiles extends StatelessWidget {
  const _GroupFiles({
    required this.t,
    required this.files,
    required this.onOpen,
    required this.onDownload,
  });

  final Translations t;
  final List<FranchiseFile> files;
  final ValueChanged<FranchiseFile>? onOpen;
  final ValueChanged<FranchiseFile> onDownload;

  @override
  Widget build(BuildContext context) => _GroupSection(
    title: t.detail.filesTitle,
    children: [
      if (files.isEmpty) Text(t.franchise.noFiles),
      for (final entry in files)
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 4,
          children: [
            Text(
              entry.file.fileName,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            Text(
              '${entry.memberTitle} · ${formatLocalizedFileSize(t, entry.file.fileSizeBytes)}',
            ),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                if (onOpen != null)
                  _GroupAction(
                    label: t.detail.filesOpen,
                    icon: LucideIcons.externalLink,
                    onPressed: () => onOpen!(entry),
                  ),
                _GroupAction(
                  label: t.detail.filesDownload,
                  icon: LucideIcons.download,
                  onPressed: () => onDownload(entry),
                ),
              ],
            ),
          ],
        ),
    ],
  );
}

class _GroupPeople extends StatelessWidget {
  const _GroupPeople({required this.t, required this.group});

  final Translations t;
  final FranchiseDetails group;

  @override
  Widget build(BuildContext context) {
    final people = <String, (String, Set<String>, String?)>{};
    for (final (rawName, role, image) in [
      for (final author in group.summary.authors)
        (author, t.franchise.authors, null as String?),
      for (final staff in group.staff)
        (staff.name, staff.role ?? t.franchise.staff, staff.imageUrl),
      for (final cast in group.cast)
        (cast.name, cast.character ?? t.franchise.cast, cast.photoUrl),
    ]) {
      final name = rawName.trim();
      if (name.isEmpty) continue;
      final key = name.toLowerCase();
      final prior = people[key];
      final roles = prior?.$2 ?? <String>{};
      roles.add(role);
      final photo = image?.toLowerCase().contains('default.jpg') == true
          ? null
          : image;
      people[key] = (prior?.$1 ?? name, roles, prior?.$3 ?? photo);
    }
    if (people.isEmpty) return const SizedBox.shrink();
    return _GroupSection(
      title: t.franchise.people,
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth < 400
                ? constraints.maxWidth
                : (constraints.maxWidth - 10) / 2;
            return Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                for (final (name, roles, image) in people.values)
                  SizedBox(
                    width: width,
                    child: Row(
                      spacing: 8,
                      children: [
                        if (image != null)
                          _GroupImage(
                            url: image,
                            width: 35,
                            height: 43,
                            label: name,
                          ),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                name,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              Text(
                                roles.join(' · '),
                                style: TextStyle(
                                  color: TsundokuTheme.of(context)
                                      .textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}
