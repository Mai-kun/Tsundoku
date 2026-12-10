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

const _groupSidebarWidth = 288.0;

class _GroupBack extends StatefulWidget {
  const _GroupBack({required this.label, required this.onBack});

  final String label;
  final VoidCallback onBack;

  @override
  State<_GroupBack> createState() => _GroupBackState();
}

class _GroupBackState extends State<_GroupBack> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final foreground = _hovered
        ? Colors.white
        : TsundokuTheme.of(context).textSecondary;
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: InkWell(
        borderRadius: BorderRadius.circular(4),
        splashFactory: NoSplash.splashFactory,
        onTap: widget.onBack,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 6,
          children: [
            Icon(LucideIcons.arrowLeft, size: 16, color: foreground),
            Text(
              widget.label.toUpperCase(),
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                letterSpacing: .72,
                color: foreground,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _GroupDetailColumns extends StatelessWidget {
  const _GroupDetailColumns({required this.sidebar, required this.content});

  final Widget sidebar;
  final Widget content;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final sidebarRegion = KeyedSubtree(
        key: const ValueKey('franchise-detail-sidebar'),
        child: sidebar,
      );
      final contentRegion = KeyedSubtree(
        key: const ValueKey('franchise-detail-content'),
        child: content,
      );
      if (constraints.maxWidth < 1024) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 24,
          children: [sidebarRegion, contentRegion],
        );
      }

      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 24,
        children: [
          SizedBox(width: _groupSidebarWidth, child: sidebarRegion),
          Expanded(child: contentRegion),
        ],
      );
    },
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
            borderRadius: BorderRadius.circular(TsundokuPalette.radiusBox),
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
  const _GroupOverviewColumns({
    required this.facts,
    required this.main,
    required this.aside,
  });

  final Widget facts;
  final List<Widget> main;
  final List<Widget> aside;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 20,
    children: [
      facts,
      LayoutBuilder(
        builder: (context, constraints) {
          final leftColumn = Column(
            key: const ValueKey('franchise-overview-main'),
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 16,
            children: main,
          );
          final rightColumn = Column(
            key: const ValueKey('franchise-overview-aside'),
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 16,
            children: aside,
          );
          if (constraints.maxWidth < 640) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 16,
              children: [leftColumn, rightColumn],
            );
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 16,
            children: [
              Expanded(flex: 62, child: leftColumn),
              Expanded(flex: 38, child: rightColumn),
            ],
          );
        },
      ),
    ],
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
        padding: const EdgeInsets.all(14),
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
    return iconOnly
        ? Tooltip(message: label, child: visual)
        : IntrinsicWidth(child: visual);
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
    child: Text(
      title.toUpperCase(),
      style: const TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w700,
        letterSpacing: .6,
        color: Color(0xFFCBD5E1),
      ),
    ),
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
  final ValueChanged<String> onCover;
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
    final colors = statusBadgeClasses(status);
    final score = group.summary.userRating;
    final ratingLabel = group.userRatingOverride == null
        ? t.franchise.userAverage
        : t.franchise.userOverride;
    return Row(
      spacing: 8,
      children: [
        Expanded(
          child: Container(
            constraints: const BoxConstraints(minHeight: 40),
            alignment: AlignmentDirectional.centerStart,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: colors.border),
              color: colors.background,
            ),
            child: Text(
              statusLabel(status, t),
              style: TextStyle(
                color: colors.text,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
        Tooltip(
          message: ratingLabel,
          child: Container(
            height: 40,
            padding: const EdgeInsets.symmetric(horizontal: 9),
            decoration: BoxDecoration(
              color: theme.bgSurface,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: theme.borderSubtle),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 5,
              children: [
                Icon(
                  LucideIcons.star,
                  size: 14,
                  color: score == null
                      ? theme.textMuted
                      : const Color(0xFFFBBF24),
                ),
                Text(
                  score?.toStringAsFixed(1) ?? '—',
                  style: _numbers.copyWith(fontSize: 13),
                ),
              ],
            ),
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
            width: _groupSidebarWidth,
            height: _groupSidebarWidth * 1.5,
            label: selected?.title ?? group.summary.title,
          ),
        ),
        if (selected != null) ...[
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            spacing: 8,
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
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: _GroupAction(
              label: primary
                  ? t.franchise.primaryCover
                  : t.franchise.markPrimaryCover,
              icon: primary ? LucideIcons.check : LucideIcons.image,
              onPressed: busy || primary
                  ? null
                  : () => onPrimaryCover(selected.mediaId),
            ),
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

String? _groupReleaseLabel(String releaseStatus, Translations t) =>
    switch (releaseStatus.toUpperCase()) {
      'RELEASING' || 'ONGOING' || 'ANNOUNCED' => t.detail.statusOngoing,
      'FINISHED' || 'COMPLETED' => t.detail.statusFinished,
      _ => null,
    };

class _GroupCharacteristics extends StatelessWidget {
  const _GroupCharacteristics({required this.t, required this.summary});

  final Translations t;
  final FranchiseSummary summary;

  @override
  Widget build(BuildContext context) {
    final type = _mediaTypeLabel(summary.mediaType, t);
    final formats = [
      for (final format in summary.formats)
        (t.detail.bookFormats[format] ??
                t['detail.mangaFormats.$format'] as String?) ??
            format,
    ];
    final facts = [
      (
        t.detail.formatLabel,
        [type, ...formats.where((format) => format != type)].join(' · '),
      ),
      (t.franchise.startedAt, detail.formatDate(summary.startedAt, t)),
      (t.franchise.completedAt, detail.formatDate(summary.completedAt, t)),
      (
        t.franchise.releaseStatus,
        _groupReleaseLabel(summary.releaseStatus, t) ?? '—',
      ),
      if (summary.totalEpisodes > 0)
        (t.detail.episodesLabel, '${summary.totalEpisodes}'),
      if (summary.totalChapters > 0)
        (t.detail.chaptersLabel, '${summary.totalChapters}'),
      if (summary.totalPages > 0)
        (t.detail.pagesLabel, '${summary.totalPages}'),
      if (summary.mediaType == 'game' && summary.sumCurrent > 0)
        (t.detail.hoursLabel, _groupHours(summary.sumCurrent, t)),
      if (summary.authors.isNotEmpty)
        (t.franchise.authors, summary.authors.join(' · ')),
    ];
    return DetailCharacteristicsPanel(
      genres: summary.genres,
      rows: [
        for (final (label, value) in facts) SpecRow(label: label, value: value),
      ],
    );
  }
}

class _GroupQuickFacts extends StatelessWidget {
  const _GroupQuickFacts({required this.t, required this.summary});

  final Translations t;
  final FranchiseSummary summary;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: 8,
    children: [
      Text(
        t.detail.quickFacts.toUpperCase(),
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          letterSpacing: 1.68,
          color: TsundokuTheme.of(context).textMuted,
        ),
      ),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          _GroupFactChip(text: _mediaTypeLabel(summary.mediaType, t)),
          if (_groupReleaseLabel(summary.releaseStatus, t) case final status?)
            _GroupFactChip(text: status),
          if (summary.totalEpisodes > 0)
            _GroupFactChip(
              text: t.detail.factsEpisodes(count: summary.totalEpisodes),
            ),
          if (summary.totalChapters > 0)
            _GroupFactChip(
              text: t.detail.factsChapters(count: summary.totalChapters),
            ),
          if (summary.totalPages > 0)
            _GroupFactChip(
              text: t.detail.factsPages(count: summary.totalPages),
            ),
          if (summary.mediaType == 'game' && summary.sumCurrent > 0)
            _GroupFactChip(text: _groupHours(summary.sumCurrent, t)),
        ],
      ),
    ],
  );
}

class _GroupFactChip extends StatelessWidget {
  const _GroupFactChip({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = TsundokuTheme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: theme.bgSurface.withAlpha(153),
        border: Border.all(color: theme.borderSubtle),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        text,
        style: _numbers.copyWith(color: theme.textMuted, fontSize: 12),
      ),
    );
  }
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
          const Divider(height: 12),
          _GroupSectionLabel(title: t.franchise.memberRatings),
          for (final member in group.memberProgress)
            Column(
              key: ValueKey('franchise-member-ratings-${member.mediaId}'),
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 4,
              children: [
                Text(
                  member.title,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                Text(
                  [
                    for (final rating in member.externalRatings)
                      '${rating.source} ${rating.rating.toStringAsFixed(1)}',
                    '${t.detail.userScoreLabel} ${member.userRating ?? '—'}',
                  ].join(' · '),
                  style: _numbers.copyWith(
                    color: theme.textSecondary,
                    fontSize: 12,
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

  static const _colors = [
    Color(0xFF818CF8),
    Color(0xFF38BDF8),
    Color(0xFF34D399),
    Color(0xFFFBBF24),
    Color(0xFFF472B6),
    Color(0xFFC084FC),
  ];

  double _memberRatio(FranchiseMemberProgress member) =>
      member.totalProgress > 0
      ? (member.currentProgress / member.totalProgress).clamp(0.0, 1.0)
      : member.completionStatus == MediaStatus.completed
      ? 1
      : 0;

  @override
  Widget build(BuildContext context) {
    final theme = TsundokuTheme.of(context);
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
      if (isGame)
        _groupHours(progress.sumCurrent, t)
      else if (!mixedUnits)
        '$unitLabel · ${_groupProgressValue(progress.sumCurrent, progress.sumTotal, t)}',
      if (minutes > 0) _groupMinutes(minutes, t),
    ].join(' · ');
    return TsundokuPanel(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 16,
        children: [
          Row(
            spacing: 16,
            children: [
              SizedBox.square(
                dimension: 104,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Positioned.fill(
                      child: CircularProgressIndicator(
                        value: ratio,
                        strokeWidth: 5,
                        strokeCap: StrokeCap.round,
                        color: theme.accent,
                        backgroundColor: theme.borderSubtle,
                      ),
                    ),
                    Text(
                      '${(ratio * 100).round()}%',
                      style: _numbers.copyWith(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 4,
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
                        message: t.franchise.timeSpent,
                        child: Text(totalLabel, style: _numbers),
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
                        borderRadius: BorderRadius.circular(3),
                        minHeight: 10,
                        color: _colors[index % _colors.length],
                        backgroundColor: _colors[index % _colors.length]
                            .withValues(alpha: .28),
                        value: _memberRatio(member),
                      ),
                    ),
                  ),
              ],
            ),
          for (final (index, member) in members.indexed)
            _GroupMemberProgressRow(
              t: t,
              progress: member,
              unitLabel: unit(member),
              color: _colors[index % _colors.length],
              busy: busy.contains(member.mediaId),
              onOpen: () => onOpen(member.mediaId),
              onStep: (delta) => onStep(member, delta),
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
          '${_groupProgressValue(progress.currentProgress, progress.totalProgress, t)} $unitLabel',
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
    required this.selectedId,
    required this.onSelect,
  });

  final Translations t;
  final List<FranchiseSynopsis> synopses;
  final String? selectedId;
  final ValueChanged<String?> onSelect;

  @override
  Widget build(BuildContext context) {
    final visible = selectedId == null
        ? synopses
        : synopses.where((part) => part.mediaId == selectedId);
    const duration = Duration(milliseconds: 180);
    return _GroupSection(
      title: t.detail.synopsisTitle,
      children: [
        if (synopses.length > 1)
          Wrap(
            key: const ValueKey('franchise-synopsis-parts'),
            spacing: 6,
            runSpacing: 4,
            children: [
              for (final part in synopses)
                _pill(part.mediaId, '${part.orderIndex}. ${part.title}'),
              _pill(null, t.franchise.allParts),
            ],
          ),
        AnimatedSize(
          duration: duration,
          curve: Curves.easeInOut,
          alignment: Alignment.topCenter,
          child: AnimatedSwitcher(
            duration: duration,
            layoutBuilder: (current, previous) => Stack(
              alignment: Alignment.topLeft,
              children: [
                for (final child in previous)
                  Positioned(top: 0, left: 0, right: 0, child: child),
                ?current,
              ],
            ),
            child: Column(
              key: ValueKey(selectedId),
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 10,
              children: [
                if (visible.isEmpty) Text(t.detail.previewModal.noDescription),
                for (final part in visible) ...[
                  if (selectedId == null && synopses.length > 1)
                    Text(
                      '${part.orderIndex}. ${part.title}',
                      style: _numbers.copyWith(fontWeight: FontWeight.w600),
                    ),
                  Text(
                    part.synopsis?.trim().isNotEmpty == true
                        ? part.synopsis!
                        : t.detail.previewModal.noDescription,
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _pill(String? id, String label) => ChoiceChip(
    key: ValueKey('franchise-synopsis-${id ?? 'all'}'),
    label: Text(label, overflow: TextOverflow.ellipsis, style: _numbers),
    selected: selectedId == id,
    showCheckmark: false,
    visualDensity: VisualDensity.compact,
    onSelected: (selected) {
      if (selected) onSelect(id);
    },
  );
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
      const gap = 12.0;
      final columns = columnsForWidth(constraints.maxWidth);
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
              child: AspectRatio(
                aspectRatio: 2 / 3,
                child: MediaCard(
                  key: ValueKey(member.id),
                  props: MediaCardProps(
                    item: member,
                    showProgress: false,
                    onOpen: (item) => onOpen(item.id),
                  ),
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
  Widget build(BuildContext context) => DetailFilesPanel(
    count: files.length,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (files.isEmpty)
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(t.franchise.noFiles),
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
            final width = constraints.maxWidth < 260
                ? constraints.maxWidth
                : (constraints.maxWidth - 10) / 2;
            return Wrap(
              key: const ValueKey('franchise-staff-grid'),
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
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              Text(
                                roles.join(' · '),
                                style: TextStyle(
                                  fontSize: 12,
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
