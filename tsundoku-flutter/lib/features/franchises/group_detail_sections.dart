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
      const bottomPadding = EdgeInsets.only(bottom: 24);
      if (constraints.maxWidth < 1024) {
        return TsundokuSmoothScrollView(
          padding: bottomPadding,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 24,
            children: [sidebarRegion, contentRegion],
          ),
        );
      }

      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 24,
        children: [
          SizedBox(
            width: _groupSidebarWidth,
            child: TsundokuSmoothScrollView(
              padding: bottomPadding,
              child: sidebarRegion,
            ),
          ),
          Expanded(
            child: TsundokuSmoothScrollView(
              padding: bottomPadding,
              child: contentRegion,
            ),
          ),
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
              Expanded(child: leftColumn),
              SizedBox(
                width: (constraints.maxWidth / 2).clamp(320, 400),
                child: rightColumn,
              ),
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
    this.foreground,
  });

  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final bool iconOnly;
  final ButtonVariant variant;
  final Color? foreground;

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
                if (icon != null) Icon(icon, size: 15, color: foreground),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: foreground == null
                        ? null
                        : TextStyle(color: foreground),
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
  const _GroupSection({
    super.key,
    required this.title,
    required this.children,
    this.actions = const [],
    this.icon,
  });

  final String title;
  final List<Widget> children;
  final List<Widget> actions;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => TsundokuPanel(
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
            _GroupSectionLabel(title: title, icon: icon),
            if (actions.isNotEmpty)
              Wrap(spacing: 6, runSpacing: 6, children: actions),
          ],
        ),
        ...children,
      ],
    ),
  );
}

class _GroupSectionLabel extends StatelessWidget {
  const _GroupSectionLabel({required this.title, this.icon});

  final String title;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 8,
      children: [
        if (icon != null)
          Icon(icon, size: 16, color: TsundokuTheme.of(context).textMuted),
        Flexible(
          child: Text(
            title.toUpperCase(),
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              letterSpacing: .6,
              color: Color(0xFFCBD5E1),
            ),
          ),
        ),
      ],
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
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 4,
            children: [
              _GroupAction(
                label: t.franchise.editGrouping,
                icon: LucideIcons.pencil,
                variant: ButtonVariant.ghost,
                foreground: theme.textPrimary,
                onPressed: actionsBusy ? null : onEdit,
              ),
              _GroupAction(
                label: t.franchise.ungroup,
                icon: LucideIcons.unlink,
                variant: ButtonVariant.ghost,
                foreground: theme.danger,
                onPressed: actionsBusy ? null : onUngroup,
              ),
            ],
          ),
        ),
        _GroupCharacteristics(t: t, summary: summary),
      ],
    );
  }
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
    final theme = TsundokuTheme.of(context);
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
    return _GroupSidebarPanel(
      title: t.franchise.characteristics,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (genres.isNotEmpty) ...[
            Text(
              t.detail.genresLabel,
              style: TextStyle(fontSize: 12, color: theme.textMuted),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final genre in genres) _GroupFactChip(text: genre),
              ],
            ),
            Divider(height: 22, thickness: 1, color: theme.borderSubtle),
          ],
          _GroupFactList(facts: facts),
        ],
      ),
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
    required this.isGame,
    required this.members,
    required this.busy,
    required this.onOpen,
    required this.onStep,
  });

  final Translations t;
  final FranchiseProgress progress;
  final String unitLabel;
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

  @override
  Widget build(BuildContext context) {
    final theme = TsundokuTheme.of(context);
    final ratio = progress.sumTotal > 0
        ? (progress.sumCurrent / progress.sumTotal).clamp(0.0, 1.0)
        : progress.totalMembers > 0
        ? (progress.completedMembers / progress.totalMembers).clamp(0.0, 1.0)
        : 0.0;
    final minutes = progress.totalTimeMinutes.round();
    final totalLabel = [
      if (isGame)
        _groupHours(progress.sumCurrent, t)
      else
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
                    flex: member.totalProgress.clamp(1, 100000),
                    child: Tooltip(
                      key: ValueKey(
                        'franchise-progress-segment-${member.mediaId}',
                      ),
                      message:
                          '${member.title} · ${_groupProgressValue(member.currentProgress, member.totalProgress, t)}',
                      child: LinearProgressIndicator(
                        borderRadius: BorderRadius.circular(3),
                        minHeight: 10,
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
      ),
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
    key: const ValueKey('franchise-related-members'),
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
  Widget build(BuildContext context) => _GroupSection(
    title: t.detail.filesTitle,
    icon: LucideIcons.paperclip,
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
