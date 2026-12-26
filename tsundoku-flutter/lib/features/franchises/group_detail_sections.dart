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

ScrollBehavior _groupStripScrollBehavior(BuildContext context) {
  final behavior = ScrollConfiguration.of(context);
  return behavior.copyWith(
    scrollbars: false,
    dragDevices: {...behavior.dragDevices, PointerDeviceKind.mouse},
  );
}

String _groupProgressValue(int current, int total, Translations t) {
  final value = formatNumber(current, t.locale);
  return total > 0 ? '$value / ${formatNumber(total, t.locale)}' : value;
}

String _groupHours(int hours, Translations t) => t.detail.factsHours(
  count: hours,
  displayCount: formatNumber(hours, t.locale),
);

String _groupMinutes(int minutes, Translations t) => t.detail
    .factsMinutes(minutes: minutes)
    .replaceFirst('$minutes', formatNumber(minutes, t.locale));

String _memberProgressUnit(MediaItem? item) {
  if (item == null) return 'items';
  return switch (item.type) {
    MediaType.tvshow => 'episodes',
    MediaType.manga => 'chapters',
    MediaType.movie => 'movies',
    MediaType.game => 'hours',
    MediaType.book
        when (item.totalPages ?? 0) > 0 || (item.currentPage ?? 0) > 0 =>
      'pages',
    MediaType.book
        when (item.totalChapters ?? 0) > 0 || (item.currentChapter ?? 0) > 0 =>
      'chapters',
    MediaType.book
        when (item.totalVolumes ?? 0) > 0 || (item.currentVolume ?? 0) > 0 =>
      'volumes',
    MediaType.book =>
      item.format == 'light_novel' || item.format == 'web_novel'
          ? 'chapters'
          : 'pages',
  };
}

String _groupProgressUnitLabel(
  String? unit,
  Translations t, {
  bool compact = false,
}) => switch (unit) {
  'pages' => compact ? t.progress.unitShortPg : t.detail.pagesLabel,
  'chapters' => compact ? t.progress.unitShortCh : t.detail.chaptersLabel,
  'volumes' => t.detail.volumesLabel.toLowerCase(),
  'episodes' => compact ? t.progress.unitShortEp : t.detail.episodesLabel,
  'movies' || 'items' => t.franchise.titles.toLowerCase(),
  'hours' => compact ? t.progress.unitShortH : t.franchise.hours,
  _ => t.franchise.progressUnits,
};

String _mediaTypeLabel(String type, Translations t) => switch (type) {
  'anime' => t.navigation.anime,
  'book' => t.types.book,
  'game' => t.types.game,
  'manga' => t.types.manga,
  'movie' => t.types.movie,
  'tvshow' => t.types.tvshow,
  _ => type,
};

const _groupSidebarWidth = DetailPageLayout.sidebarWidth;

class _GroupBack extends StatelessWidget {
  const _GroupBack({required this.label, required this.onBack});

  final String label;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) => TextButton.icon(
    onPressed: onBack,
    icon: const Icon(LucideIcons.arrowLeft),
    label: Text(label),
  );
}

class _GroupSkeletonPoster extends StatelessWidget {
  const _GroupSkeletonPoster();

  @override
  Widget build(BuildContext context) => Align(
    alignment: AlignmentDirectional.centerStart,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: _groupSidebarWidth),
      child: AspectRatio(
        aspectRatio: 2 / 3,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: TsundokuTheme.of(context).bgCard,
            borderRadius: BorderRadius.circular(Workspace.panelRadius),
          ),
        ),
      ),
    ),
  );
}

class _GroupSkeletonContent extends StatelessWidget {
  const _GroupSkeletonContent();

  @override
  Widget build(BuildContext context) {
    final theme = TsundokuTheme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 16,
      children: [
        for (final (height, radius) in [
          (36.0, 4.0),
          (16.0, 4.0),
          (160.0, 12.0),
        ])
          Container(
            height: height,
            decoration: BoxDecoration(
              color: theme.bgCard,
              borderRadius: BorderRadius.circular(radius),
            ),
          ),
      ],
    );
  }
}

class _GroupOverviewColumns extends StatelessWidget {
  const _GroupOverviewColumns({required this.main, required this.aside});

  final List<Widget> main;
  final List<Widget> aside;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final leftColumn = Column(
        key: const ValueKey('franchise-overview-main'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: Workspace.inset,
        children: main,
      );
      final rightColumn = Column(
        key: const ValueKey('franchise-overview-aside'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: Workspace.inset,
        children: aside,
      );
      if (constraints.maxWidth < 640) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: Workspace.inset,
          children: [leftColumn, rightColumn],
        );
      }
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: Workspace.inset,
        children: [
          Expanded(flex: 62, child: leftColumn),
          Expanded(flex: 38, child: rightColumn),
        ],
      );
    },
  );
}

class _GroupLoadState extends StatelessWidget {
  const _GroupLoadState({
    required this.t,
    required this.error,
    required this.onRetry,
  });

  final Translations t;
  final Object error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(Workspace.inset),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: 8,
          children: [
            Text(t.franchise.loadingFailed),
            Text(errorMessage(error, t.locale), textAlign: TextAlign.center),
            _GroupAction(label: t.common.retry, onPressed: onRetry),
          ],
        ),
      ),
    );
  }
}

class _GroupAction extends StatelessWidget {
  const _GroupAction({required this.label, this.icon, this.onPressed});

  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final visual = TsundokuButton(
      size: ButtonSize.sm,
      variant: ButtonVariant.secondary,
      disabled: onPressed == null,
      onPressed: onPressed,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: Workspace.related,
        children: [
          if (icon != null) Icon(icon, size: Workspace.iconField),
          Flexible(child: Text(label)),
        ],
      ),
    );
    return IntrinsicWidth(child: visual);
  }
}

class _GroupSection extends StatelessWidget {
  const _GroupSection({super.key, required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => TsundokuPanel(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        _GroupSectionLabel(title: title),
        ...children,
      ],
    ),
  );
}

class _GroupSectionLabel extends StatelessWidget {
  const _GroupSectionLabel({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: Text(title, style: Theme.of(context).textTheme.titleSmall),
  );
}

class _GroupSidebar extends StatelessWidget {
  const _GroupSidebar({
    required this.t,
    required this.group,
    required this.coverId,
    required this.coverBusy,
    required this.actionsBusy,
    required this.onCover,
    required this.onPrimaryCover,
    required this.onEdit,
    required this.onUngroup,
  });

  final Translations t;
  final FranchiseDetails group;
  final String? coverId;
  final bool coverBusy;
  final bool actionsBusy;
  final ValueChanged<String?> onCover;
  final ValueChanged<String> onPrimaryCover;
  final VoidCallback onEdit;
  final VoidCallback onUngroup;

  @override
  Widget build(BuildContext context) {
    final summary = group.summary;
    final theme = TsundokuTheme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 24,
      children: [
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: _groupSidebarWidth),
            child: _GroupCoverViewer(
              t: t,
              group: group,
              coverId: coverId,
              busy: coverBusy,
              onCover: onCover,
              onPrimaryCover: onPrimaryCover,
            ),
          ),
        ),
        _GroupSidebarStatus(t: t, group: group),
        _GroupSidebarPanel(
          title: t.detail.historyTitle,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: _GroupFactList(
            facts: [
              (t.detail.startedLabel, detail.formatDate(summary.startedAt, t)),
              (t.detail.endedLabel, detail.formatDate(summary.completedAt, t)),
            ],
          ),
        ),
        _GroupSidebarPanel(
          title: t.detail.actionsTitle,
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          child: Column(
            key: const ValueKey('franchise-group-actions'),
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 4,
            children: [
              _GroupSidebarAction(
                label: t.franchise.editGrouping,
                icon: LucideIcons.pencil,
                foreground: theme.textPrimary,
                onPressed: actionsBusy ? null : onEdit,
              ),
              _GroupSidebarAction(
                label: t.franchise.ungroup,
                icon: LucideIcons.unlink,
                foreground: theme.danger,
                onPressed: actionsBusy ? null : onUngroup,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _GroupSidebarAction extends StatelessWidget {
  const _GroupSidebarAction({
    required this.label,
    required this.icon,
    required this.foreground,
    required this.onPressed,
  });

  final String label;
  final IconData icon;
  final Color foreground;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => TsundokuButton(
    variant: ButtonVariant.ghost,
    size: ButtonSize.sm,
    disabled: onPressed == null,
    onPressed: onPressed,
    child: Row(
      spacing: 8,
      children: [
        Icon(icon, size: 15, color: foreground),
        Expanded(
          child: Text(label, style: TextStyle(color: foreground)),
        ),
      ],
    ),
  );
}

class _GroupSidebarPanel extends StatelessWidget {
  const _GroupSidebarPanel({
    required this.title,
    required this.child,
    this.padding = const EdgeInsets.all(16),
  });

  final String title;
  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 8,
    children: [
      _GroupSectionLabel(title: title),
      TsundokuPanel(padding: padding, child: child),
    ],
  );
}

class _GroupSidebarStatus extends StatelessWidget {
  const _GroupSidebarStatus({required this.t, required this.group});

  final Translations t;
  final FranchiseDetails group;

  @override
  Widget build(BuildContext context) {
    final theme = TsundokuTheme.of(context);
    final status = group.summary.completionStatus;
    final foreground = switch (status) {
      MediaStatus.completed => theme.success,
      MediaStatus.inProgress => theme.roles.info,
      MediaStatus.planned => theme.textSecondary,
      MediaStatus.onHold => theme.warning,
      MediaStatus.dropped => theme.dangerText,
    };
    final score = group.summary.userRating;
    final ratingLabel = group.userRatingOverride == null
        ? t.franchise.userAverage
        : t.franchise.userOverride;
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: Workspace.related,
      runSpacing: Workspace.tight,
      children: [
        Text(
          statusLabel(status, t),
          style: Theme.of(context).textTheme.labelLarge
              ?.copyWith(color: foreground),
        ),
        Tooltip(
          message: ratingLabel,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: Workspace.tight,
            children: [
              Icon(
                LucideIcons.star,
                size: Workspace.iconSmall,
                color: score == null ? theme.textMuted : theme.warning,
              ),
              Text(score?.toStringAsFixed(1) ?? '\u2014', style: _numbers),
            ],
          ),
        ),
      ],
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
  final ValueChanged<String?> onCover;
  final ValueChanged<String> onPrimaryCover;

  @override
  Widget build(BuildContext context) {
    final covers = _availableCovers(group);
    final customCover = group.customCoverUrl;
    final primaryMemberId =
        group.summary.coverMediaId ?? group.summary.primaryCoverMediaId;
    final activeMember = customCover == null
        ? covers
                  .where((cover) => cover.mediaId == primaryMemberId)
                  .firstOrNull ??
              covers.firstOrNull
        : null;
    final selected =
        covers.where((cover) => cover.mediaId == coverId).firstOrNull ??
        activeMember;
    final primary = selected?.mediaId == activeMember?.mediaId;
    final theme = TsundokuTheme.of(context);
    final heroUrl = selected?.coverUrl ?? customCover ?? group.summary.coverUrl;
    final heroBlurred =
        selected?.isCoverBlurred ?? group.summary.isCoverBlurred;
    final thumbnails = [
      if (customCover != null)
        (
          id: null,
          title: t.franchise.primaryCover,
          url: customCover,
          blurred: group.summary.isCoverBlurred,
        ),
      for (final cover in covers)
        (
          id: cover.mediaId,
          title: cover.title,
          url: cover.coverUrl,
          blurred: cover.isCoverBlurred,
        ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        AspectRatio(
          key: const ValueKey('franchise-cover-poster'),
          aspectRatio: 2 / 3,
          child: Stack(
            fit: StackFit.expand,
            children: [
              _GroupImage(
                url: heroUrl,
                width: _groupSidebarWidth,
                height: _groupSidebarWidth * 1.5,
                label: selected?.title ?? group.summary.title,
                blurred: heroBlurred,
              ),
              if (selected != null || customCover != null)
                PositionedDirectional(
                  start: 8,
                  end: 8,
                  bottom: 8,
                  child: Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: _GroupPosterCoverAction(
                      label: primary
                          ? t.franchise.primaryCover
                          : t.franchise.markPrimaryCover,
                      primary: primary,
                      onPressed: busy || primary || selected == null
                          ? null
                          : () => onPrimaryCover(selected.mediaId),
                    ),
                  ),
                ),
            ],
          ),
        ),
        if (thumbnails.isNotEmpty)
          SizedBox(
            key: const ValueKey('franchise-cover-strip'),
            height: 44,
            child: ScrollConfiguration(
              behavior: _groupStripScrollBehavior(context),
              child: ListView.separated(
                primary: false,
                scrollDirection: Axis.horizontal,
                itemCount: thumbnails.length,
                separatorBuilder: (_, _) => const SizedBox(width: 6),
                itemBuilder: (_, index) {
                  final cover = thumbnails[index];
                  final isSelected = cover.id == selected?.mediaId;
                  return Tooltip(
                    message: cover.title,
                    child: Semantics(
                      selected: isSelected,
                      button: true,
                      child: SelectionSurface(
                        selected: isSelected,
                        onTap: () => onCover(cover.id),
                        outlined: false,
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            SizedBox(
                              width: 32,
                              child: Center(
                                child: _GroupImage(
                                  url: cover.url,
                                  width: 26,
                                  height: 38,
                                  label: cover.title,
                                  blurred: cover.blurred,
                                ),
                              ),
                            ),
                            if (isSelected)
                              PositionedDirectional(
                                end: Workspace.tight,
                                bottom: Workspace.tight,
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    color: theme.roles.selected,
                                    shape: BoxShape.circle,
                                  ),
                                  child: Icon(
                                    LucideIcons.check,
                                    size: Workspace.iconSmall,
                                    color: theme.roles.text,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
      ],
    );
  }
}

class _GroupPosterCoverAction extends StatelessWidget {
  const _GroupPosterCoverAction({
    required this.label,
    required this.primary,
    required this.onPressed,
  });
  final String label;
  final bool primary;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final theme = TsundokuTheme.of(context);
    if (!primary) {
      return OutlinedButton.icon(
        onPressed: onPressed,
        icon: const Icon(LucideIcons.image),
        label: Text(label),
      );
    }
    return DecoratedBox(
      decoration: BoxDecoration(
        color: theme.bgCanvas,
        borderRadius: BorderRadius.circular(Workspace.radius),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: Workspace.related,
          vertical: Workspace.tight,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: Workspace.tight,
          children: [
            Icon(
              LucideIcons.check,
              size: Workspace.iconSmall,
              color: theme.textSecondary,
            ),
            Flexible(
              child: Text(label, style: Theme.of(context).textTheme.bodySmall),
            ),
          ],
        ),
      ),
    );
  }
}

class _GroupImage extends StatelessWidget {
  const _GroupImage({
    required this.url,
    required this.width,
    required this.height,
    required this.label,
    this.blurred = false,
  });

  final String? url;
  final double width;
  final double height;
  final String label;
  final bool blurred;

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
              blurred: blurred,
              placeholder: placeholder,
              errorWidget: placeholder,
            ),
    );
  }
}

String? _groupReleaseLabel(String releaseStatus, Translations t) =>
    switch (releaseStatus.toUpperCase()) {
      'RELEASING' || 'ONGOING' || 'ANNOUNCED' => t.detail.statusOngoing,
      'FINISHED' || 'COMPLETED' => t.detail.statusFinished,
      _ => null,
    };

class _GroupCharacteristics extends StatelessWidget {
  const _GroupCharacteristics({required this.t, required this.group});

  final Translations t;
  final FranchiseDetails group;

  @override
  Widget build(BuildContext context) {
    final summary = group.summary;
    final type = _mediaTypeLabel(summary.mediaType, t);
    final formats = [
      for (final format in summary.formats)
        (t.detail.bookFormats[format] ??
                t['detail.mangaFormats.$format'] as String?) ??
            format,
    ];
    var volumeTotal = 0;
    final sources = <String, String>{};
    for (final member in group.members) {
      if (member.totalVolumes case final total? when total > 0) {
        volumeTotal += total;
      }
      final source = member.externalSource?.trim();
      if (source != null && source.isNotEmpty) {
        sources.putIfAbsent(
          source.toLowerCase(),
          () => detail.providerLink(member, t)?.name ?? source,
        );
      }
    }
    SpecRow? count(String label, int value) =>
        value > 0 ? SpecRow(label: label, value: '$value') : null;

    final volumes = count(t.detail.volumesLabel, volumeTotal);
    final chapters = count(t.detail.chaptersLabel, summary.totalChapters);
    final episodes = count(t.detail.episodesLabel, summary.totalEpisodes);
    final pages = count(t.detail.pagesLabel, summary.totalPages);
    final author = summary.authors.isEmpty
        ? null
        : SpecRow(
            label: t.franchise.authors,
            value: summary.authors.join(' · '),
          );
    final source = sources.isEmpty
        ? null
        : SpecRow(label: t.detail.source, value: sources.values.join(' · '));
    return DetailCharacteristicsPanel(
      genres: summary.genres,
      rows: [
        SpecRow(
          label: t.detail.formatLabel,
          value: [
            type,
            ...formats.where((format) => format != type),
          ].join(' · '),
        ),
        SpecRow(
          label: t.franchise.releaseStatus,
          value: _groupReleaseLabel(summary.releaseStatus, t) ?? '—',
        ),
        SpecRow(
          label: t.franchise.startedAt,
          value: detail.formatDate(summary.startedAt, t),
        ),
        SpecRow(
          label: t.franchise.completedAt,
          value: detail.formatDate(summary.completedAt, t),
        ),
        if (volumes != null || chapters != null) ...[volumes, chapters],
        if (episodes != null || pages != null) ...[
          episodes ?? pages,
          if (episodes != null) pages else null,
        ],
        if (summary.mediaType == 'game' && summary.sumCurrent > 0) ...[
          SpecRow(
            label: t.detail.hoursLabel,
            value: _groupHours(summary.sumCurrent, t),
          ),
          null,
        ],
        if (author != null || source != null) ...[author, source],
      ],
    );
  }
}

class _GroupQuickFacts extends StatelessWidget {
  const _GroupQuickFacts({required this.t, required this.summary});

  final Translations t;
  final FranchiseSummary summary;

  @override
  Widget build(BuildContext context) => DetailQuickFacts(
    label: t.detail.quickFacts,
    facts: [
      t.franchise.partCount(count: summary.memberCount),
      _mediaTypeLabel(summary.mediaType, t),
      ?_groupReleaseLabel(summary.releaseStatus, t),
      if (summary.totalEpisodes > 0)
        t.detail.factsEpisodes(count: summary.totalEpisodes),
      if (summary.totalChapters > 0)
        t.detail.factsChapters(count: summary.totalChapters),
      if (summary.totalPages > 0)
        t.detail.factsPages(count: summary.totalPages),
    ],
  );
}

class _GroupFactList extends StatelessWidget {
  const _GroupFactList({required this.facts});

  final List<(String, String)> facts;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      for (final (index, (label, value)) in facts.indexed) ...[
        if (index > 0)
          Divider(
            height: 1,
            thickness: 1,
            color: TsundokuTheme.of(context).borderSubtle,
          ),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 9),
          child: _GroupFact(label: label, value: value),
        ),
      ],
    ],
  );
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
          style: TextStyle(
            fontSize: 12,
            color: TsundokuTheme.of(context).textMuted,
          ),
        ),
      ),
      Expanded(
        flex: 3,
        child: Text(
          value,
          textAlign: TextAlign.end,
          style: _numbers.copyWith(fontSize: 12, fontWeight: FontWeight.w500),
        ),
      ),
    ],
  );
}

class _GroupRatings extends StatelessWidget {
  const _GroupRatings({required this.t, required this.group});

  final Translations t;
  final FranchiseDetails group;

  @override
  Widget build(BuildContext context) {
    final theme = TsundokuTheme.of(context);
    final type = Theme.of(context).textTheme;
    final ratings = group.memberProgress
        .map((member) => member.userRating)
        .whereType<int>()
        .toList();
    final average = ratings.isNotEmpty
        ? ratings.reduce((a, b) => a + b) / ratings.length
        : group.userRatingOverride == null
        ? group.summary.userRating
        : null;
    return _GroupSection(
      title: t.franchise.ratings,
      children: [
        _GroupSectionLabel(title: t.franchise.averageRatings),
        _GroupFact(
          label: t.franchise.userAverage,
          value: average?.toStringAsFixed(1) ?? '—',
        ),
        if (group.userRatingOverride case final override?)
          _GroupFact(
            label: t.franchise.userOverride,
            value: override.toStringAsFixed(1),
          ),
        for (final rating in group.externalRatings)
          _GroupFact(
            label: rating.source,
            value: rating.rating.toStringAsFixed(1),
          ),
        if (group.memberProgress.isNotEmpty) ...[
          const Divider(height: Workspace.field),
          _GroupSectionLabel(title: t.franchise.memberRatings),
          for (final member in group.memberProgress)
            Column(
              key: ValueKey('franchise-member-ratings-${member.mediaId}'),
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: Workspace.tight,
              children: [
                Text(member.title, style: type.titleSmall),
                Text(
                  [
                    for (final rating in member.externalRatings)
                      '${rating.source} ${rating.rating.toStringAsFixed(1)}',
                    '${t.detail.userScoreLabel} ${member.userRating ?? '—'}',
                  ].join(' · '),
                  style: type.bodySmall?.copyWith(
                    color: theme.textSecondary,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
        ],
      ],
    );
  }
}

class _GroupProgressPanel extends StatelessWidget {
  const _GroupProgressPanel({
    required this.t,
    required this.progress,
    required this.unitLabel,
    required this.unitById,
    required this.mixedUnits,
    required this.isGame,
    required this.members,
    required this.busy,
    required this.onOpen,
    required this.onStep,
  });

  final Translations t;
  final FranchiseProgress progress;
  final String unitLabel;
  final Map<String, String> unitById;
  final bool mixedUnits;
  final bool isGame;
  final List<FranchiseMemberProgress> members;
  final Set<String> busy;
  final ValueChanged<String> onOpen;
  final void Function(FranchiseMemberProgress, int) onStep;

  double _memberRatio(FranchiseMemberProgress member) =>
      member.totalProgress > 0
      ? (member.currentProgress / member.totalProgress).clamp(0.0, 1.0)
      : member.completionStatus == MediaStatus.completed
      ? 1
      : 0;

  @override
  Widget build(BuildContext context) {
    final theme = TsundokuTheme.of(context);
    final roles = theme.roles;
    final colors = [roles.c0, roles.c1, roles.c2, roles.c3, roles.c4];
    final ratio = mixedUnits && members.isNotEmpty
        ? members.fold(0.0, (total, member) => total + _memberRatio(member)) /
              members.length
        : progress.sumTotal > 0
        ? (progress.sumCurrent / progress.sumTotal).clamp(0.0, 1.0)
        : progress.totalMembers > 0
        ? (progress.completedMembers / progress.totalMembers).clamp(0.0, 1.0)
        : 0.0;
    final minutes = progress.totalTimeMinutes.round();
    String unit(FranchiseMemberProgress member) =>
        _groupProgressUnitLabel(unitById[member.mediaId], t, compact: true);
    final totalLabel = [
      if (isGame && !mixedUnits)
        _groupHours(progress.sumCurrent, t)
      else if (!mixedUnits)
        '$unitLabel · ${_groupProgressValue(progress.sumCurrent, progress.sumTotal, t)}',
      if (minutes > 0 && (!isGame || mixedUnits)) _groupMinutes(minutes, t),
    ].join(' · ');
    final ring = Padding(
      padding: const EdgeInsets.all(Workspace.tight),
      child: CompletionRing(percent: ratio * 100, color: roles.progress),
    );
    final stats = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: Workspace.tight,
      children: [
        _GroupSectionLabel(title: t.franchise.progressTitle),
        Text(
          t.franchise.membersCompleted(
            current: progress.completedMembers,
            total: progress.totalMembers,
          ),
        ),
        if (totalLabel.isNotEmpty)
          Tooltip(
            message: minutes == 0
                ? ''
                : isGame && !mixedUnits
                ? '${t.franchise.timeSpent} · ${_groupMinutes(minutes, t)}'
                : t.franchise.timeSpent,
            child: Text(
              totalLabel,
              style: _numbers.copyWith(color: theme.textSecondary),
            ),
          ),
      ],
    );
    return TsundokuPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: Workspace.inset,
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              // Keep a readable measure beside the scaled ring.
              final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
              if (constraints.maxWidth < 240 * scale) {
                return Column(
                  spacing: Workspace.related,
                  children: [ring, stats],
                );
              }
              return Row(
                spacing: Workspace.field,
                children: [
                  ring,
                  Expanded(child: stats),
                ],
              );
            },
          ),
          if (members.length > 1)
            LayoutBuilder(
              builder: (context, constraints) => Row(
                // Long franchises must leave room for actual segment fills.
                spacing: (constraints.maxWidth / (2 * members.length))
                    .clamp(0.0, Workspace.tight)
                    .toDouble(),
                children: [
                  for (final (index, member) in members.indexed)
                    Expanded(
                      flex: mixedUnits
                          ? 1
                          : member.totalProgress.clamp(1, 100000),
                      child: Tooltip(
                        key: ValueKey(
                          'franchise-progress-segment-${member.mediaId}',
                        ),
                        message:
                            '${member.title} · ${_groupProgressValue(member.currentProgress, member.totalProgress, t)} ${unit(member)}',
                        child: LinearProgressIndicator(
                          borderRadius: BorderRadius.circular(Workspace.tight),
                          minHeight: Workspace.related,
                          color: colors[index % colors.length],
                          backgroundColor: roles.track,
                          value: _memberRatio(member),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          if (members.isNotEmpty)
            Column(
              children: [
                for (final (index, member) in members.indexed) ...[
                  if (index > 0)
                    Divider(height: Workspace.field, color: theme.borderSubtle),
                  _GroupMemberProgressRow(
                    t: t,
                    progress: member,
                    unitLabel: unit(member),
                    color: members.length > 1
                        ? colors[index % colors.length]
                        : null,
                    busy: busy.contains(member.mediaId),
                    onOpen: () => onOpen(member.mediaId),
                    onStep: (delta) => onStep(member, delta),
                  ),
                ],
              ],
            ),
        ],
      ),
    );
  }
}

class _GroupMemberProgressRow extends StatelessWidget {
  const _GroupMemberProgressRow({
    required this.t,
    required this.progress,
    required this.unitLabel,
    required this.color,
    required this.busy,
    required this.onOpen,
    required this.onStep,
  });

  final Translations t;
  final FranchiseMemberProgress progress;
  final String unitLabel;
  final Color? color;
  final bool busy;
  final VoidCallback onOpen;
  final ValueChanged<int> onStep;

  @override
  Widget build(BuildContext context) {
    final theme = TsundokuTheme.of(context);
    final type = Theme.of(context).textTheme;
    final title = Semantics(
      link: true,
      child: TextButton(
        isSemanticButton: false,
        onPressed: onOpen,
        child: Row(
          spacing: Workspace.related,
          children: [
            if (color case final marker?)
              Container(
                width: Workspace.related,
                height: Workspace.related,
                decoration: BoxDecoration(
                  color: marker,
                  shape: BoxShape.circle,
                ),
              ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: Workspace.tight,
                children: [
                  Text(progress.title, style: type.titleSmall),
                  Text(
                    statusLabel(progress.completionStatus, t),
                    style: type.bodySmall?.copyWith(color: theme.textMuted),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
    final count = Text(
      '${_groupProgressValue(progress.currentProgress, progress.totalProgress, t)} $unitLabel',
      textAlign: TextAlign.end,
      style: _numbers,
    );
    final steps = Row(
      mainAxisSize: MainAxisSize.min,
      spacing: Workspace.related,
      children: [
        IconButton(
          tooltip: t.franchise.decreaseProgress(title: progress.title),
          icon: const Icon(LucideIcons.minus, size: Workspace.icon),
          onPressed: busy || progress.currentProgress <= 0
              ? null
              : () => onStep(-1),
        ),
        IconButton(
          tooltip: t.franchise.increaseProgress(title: progress.title),
          icon: const Icon(LucideIcons.plus, size: Workspace.icon),
          onPressed:
              busy ||
                  (progress.totalProgress > 0 &&
                      progress.currentProgress >= progress.totalProgress)
              ? null
              : () => onStep(1),
        ),
      ],
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
        if (constraints.maxWidth < 400 * scale) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: Workspace.tight,
            children: [
              title,
              Row(
                spacing: Workspace.related,
                children: [
                  Expanded(child: count),
                  steps,
                ],
              ),
            ],
          );
        }
        return Row(
          spacing: Workspace.related,
          children: [
            Expanded(child: title),
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: constraints.maxWidth * .4),
              child: count,
            ),
            steps,
          ],
        );
      },
    );
  }
}

class _GroupSynopsisPanel extends StatelessWidget {
  const _GroupSynopsisPanel({
    required this.t,
    required this.synopses,
    required this.selectedId,
    required this.onSelect,
  });

  final Translations t;
  final List<FranchiseSynopsis> synopses;
  final String? selectedId;
  final ValueChanged<String?> onSelect;

  @override
  Widget build(BuildContext context) {
    final theme = TsundokuTheme.of(context);
    final hasParts = synopses.length > 1;
    final all = selectedId == null;
    final visible = all
        ? synopses
        : synopses.where((part) => part.mediaId == selectedId);
    final bodyStyle = TextStyle(
      fontSize: 14,
      height: 1.5,
      color: theme.textSecondary,
    );
    Widget partSection(FranchiseSynopsis part, {bool preview = false}) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 4,
        children: [
          if (all && hasParts)
            DecoratedBox(
              decoration: BoxDecoration(
                color: theme.bgElevated,
                border: BorderDirectional(
                  start: BorderSide(color: theme.accentSoft),
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                child: Text(
                  '${part.orderIndex}. ${part.title}',
                  maxLines: preview ? 1 : null,
                  overflow: preview ? TextOverflow.ellipsis : null,
                  style: _numbers.copyWith(
                    fontSize: 12,
                    color: theme.textPrimary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          Text(
            part.synopsis?.trim().isNotEmpty == true
                ? part.synopsis!
                : t.detail.previewModal.noDescription,
            maxLines: preview ? 3 : null,
            overflow: preview ? TextOverflow.ellipsis : null,
            style: bodyStyle,
          ),
        ],
      );
    }

    return DetailSynopsisBody(
      t: t,
      expandLabel: t.common.expand,
      selection: selectedId,
      expandOnSelect: all && hasParts,
      previewHeight: MediaQuery.textScalerOf(context).scale(14) * 7.5,
      overflowPreview: all && hasParts
          ? partSection(synopses.first, preview: true)
          : null,
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          if (visible.isEmpty)
            Text(t.detail.previewModal.noDescription, style: bodyStyle),
          for (final part in visible) partSection(part),
        ],
      ),
      builder: (body, toggle) => DetailSynopsisPanel(
        header: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 8,
          children: [
            ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 24),
              child: Row(
                spacing: 8,
                children: [
                  Expanded(
                    child: _GroupSectionLabel(title: t.detail.synopsisTitle),
                  ),
                  ?toggle,
                ],
              ),
            ),
            if (hasParts)
              DetailSynopsisTabs(
                key: const ValueKey('franchise-synopsis-parts'),
                selectedIndex: all
                    ? synopses.length
                    : synopses.indexWhere((part) => part.mediaId == selectedId),
                onSelect: (index) {
                  final id = index == synopses.length
                      ? null
                      : synopses[index].mediaId;
                  if (id != selectedId) onSelect(id);
                },
                tabs: [
                  for (final part in synopses)
                    (
                      key: ValueKey('franchise-synopsis-${part.mediaId}'),
                      label: '${part.orderIndex}. ${part.title}',
                    ),
                  (
                    key: const ValueKey('franchise-synopsis-all'),
                    label: t.franchise.allParts,
                  ),
                ],
              ),
          ],
        ),
        body: body,
      ),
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
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final gap = TsundokuTheme.of(context).padding;
      final caption = cardCaptionHeight(context, progress: false);
      final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
      final minimum =
          (Workspace.touch * 3 - Workspace.related) *
          scale.clamp(1.0, double.infinity);
      final columns = ((constraints.maxWidth + gap) / (minimum + gap))
          .floor()
          .clamp(1, columnsForWidth(constraints.maxWidth));
      final width = (constraints.maxWidth - (columns - 1) * gap) / columns;
      return Wrap(
        key: const ValueKey('franchise-related-members'),
        spacing: gap,
        runSpacing: gap,
        children: [
          if (members.isEmpty) Text(t.detail.relatedEmpty),
          for (final member in members)
            SizedBox(
              width: width,
              height: width * 1.5 + caption,
              child: MediaCard(
                key: ValueKey(member.id),
                props: MediaCardProps(
                  item: member,
                  showProgress: false,
                  onOpen: (item) => onOpen(item.id),
                ),
              ),
            ),
        ],
      );
    },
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
    key: const ValueKey('franchise-recommendation-items'),
    title: t.detail.tabRecommendations,
    children: [
      if (recommendations.isEmpty) Text(t.detail.noRecommendations),
      for (final item in recommendations)
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: Workspace.related,
          children: [
            _GroupImage(
              url: item.coverUrl,
              width: 45,
              height: 64,
              label: item.title,
              blurred: item.isCoverBlurred,
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: Workspace.related,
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
                    spacing: Workspace.related,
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
        spacing: Workspace.related,
        runSpacing: Workspace.related,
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
  Widget build(BuildContext context) => DetailFilesPanel(
    count: files.length,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (files.isEmpty)
          Text(
            t.franchise.noFiles,
            style: Theme.of(context).textTheme.bodyMedium
                ?.copyWith(color: TsundokuTheme.of(context).textMuted),
          ),
        for (final entry in files)
          DetailFileRow(
            attachment: entry.file,
            memberTitle: entry.memberTitle,
            onOpen: onOpen == null ? null : () => onOpen!(entry),
            onDownload: () => onDownload(entry),
          ),
      ],
    ),
  );
}

class _GroupPeople extends StatelessWidget {
  const _GroupPeople({required this.t, required this.group});

  final Translations t;
  final FranchiseDetails group;

  @override
  Widget build(BuildContext context) {
    final type = Theme.of(context).textTheme;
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
            final width =
                constraints.maxWidth <
                    260 * MediaQuery.textScalerOf(context).scale(14) / 14
                ? constraints.maxWidth
                : (constraints.maxWidth - Workspace.related) / 2;
            return Wrap(
              key: const ValueKey('franchise-staff-grid'),
              spacing: Workspace.related,
              runSpacing: Workspace.related,
              children: [
                for (final (name, roles, image) in people.values)
                  SizedBox(
                    width: width,
                    child: Row(
                      spacing: Workspace.related,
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
                              Text(name, style: type.titleSmall),
                              Text(
                                roles.join(' · '),
                                style: type.bodySmall?.copyWith(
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
