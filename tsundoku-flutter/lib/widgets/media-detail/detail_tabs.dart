library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../shared/i18n/index.dart';
import '../../shared/theme/tsundoku_tokens.dart';
import 'detail_types.dart';

class DetailTabs extends ConsumerStatefulWidget {
  final SubTab active;
  final String mediaType;

  final ({int current, int? total})? seasonProgress;
  final int relatedCount;

  final int galleryCount;
  final void Function(SubTab tab) onSelect;

  const DetailTabs({
    super.key,
    required this.active,
    required this.mediaType,
    required this.seasonProgress,
    this.relatedCount = 0,
    this.galleryCount = 0,
    required this.onSelect,
  });

  @override
  ConsumerState<DetailTabs> createState() => _DetailTabsState();
}

class _DetailTabsState extends ConsumerState<DetailTabs>
    with SingleTickerProviderStateMixin {
  late final TabController _controller = TabController(
    length: _tabs.length,
    vsync: this,
    initialIndex: _tabs.indexOf(widget.active).clamp(0, _tabs.length - 1),
  );

  List<SubTab> get _tabs {
    final tabs = <SubTab>[SubTab.overview];
    if (widget.mediaType == 'tvshow') tabs.add(SubTab.episodes);
    tabs.add(SubTab.gallery);
    tabs.add(SubTab.related);
    tabs.add(SubTab.recommendations);
    return tabs;
  }

  @override
  void didUpdateWidget(covariant DetailTabs oldWidget) {
    super.didUpdateWidget(oldWidget);
    final index = _tabs.indexOf(widget.active).clamp(0, _tabs.length - 1);
    if (_controller.index != index) {
      _controller.animateTo(index);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(tProvider);
    final th = TsundokuTheme.of(context);

    return Semantics(
      label: t.mediaDetailUi.sections,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TabBar(
            controller: _controller,
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            onTap: (index) => widget.onSelect(_tabs[index]),
            dividerColor: th.borderSubtle,
            indicatorSize: TabBarIndicatorSize.label,
            indicatorColor: th.roles.link,
            labelColor: th.textPrimary,
            unselectedLabelColor: th.textMuted,
            labelStyle: Theme.of(context).textTheme.labelLarge,
            labelPadding: const EdgeInsets.symmetric(
              horizontal: Workspace.field,
            ),
            tabs: [
              for (final tab in _tabs)
                Tab(
                  height: MediaQuery.textScalerOf(context)
                      .scale(Workspace.touch)
                      .clamp(Workspace.touch, double.infinity)
                      .toDouble(),
                  child: _tabContent(t, th, tab),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _tabContent(Translations t, TsundokuTheme th, SubTab tab) {
    final badge = switch (tab) {
      SubTab.episodes when widget.seasonProgress != null => _badge(
        '${widget.seasonProgress!.current}/${widget.seasonProgress!.total ?? '—'}',
        color: th.accentSoft, // text-[var(--color-accent-soft)]
      ),
      SubTab.gallery when widget.galleryCount > 0 => _badge(
        '${widget.galleryCount}',
        color: th.textMuted,
      ),
      SubTab.related when widget.relatedCount > 0 => _badge(
        '${widget.relatedCount}',
        color: th.textMuted,
      ),
      _ => null,
    };

    final label = switch (tab) {
      SubTab.overview => t.detail.tabOverview,
      SubTab.episodes => t.detail.tabEpisodes,
      SubTab.gallery => t.detail.tabGallery,
      SubTab.related => t.detail.tabRelatedMedia,
      SubTab.recommendations => t.detail.tabRecommendations,
    };

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(child: Text(label, overflow: TextOverflow.ellipsis)),
        if (badge != null) ...[
          const SizedBox(width: 8), // gap-2
          badge,
        ],
      ],
    );
  }

  Widget _badge(String text, {required Color color}) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 8,
        vertical: 2,
      ), // px-2 py-0.5
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(Workspace.radius),
        color: TsundokuTheme.of(context).bgHover,
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 12, // text-xs
          color: color,
        ),
      ),
    );
  }
}
