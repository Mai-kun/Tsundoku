import 'package:material_ui/material_ui.dart';

import '../../shared/theme/tsundoku_tokens.dart';
import '../../shared/types/models.dart';

typedef MediaGridSection = ({Key? key, Widget? heading, List<MediaItem> items});

/// One virtualized layout gives each card a stable key even when its section
/// moves or the grouping changes.
class AnimatedMediaGrid extends StatefulWidget {
  const AnimatedMediaGrid({
    super.key,
    required this.sections,
    required this.columns,
    required this.width,
    required this.captionHeight,
    required this.headingHeight,
    required this.gap,
    required this.windowStart,
    required this.windowEnd,
    required this.cardBuilder,
  });

  final List<MediaGridSection> sections;
  final int columns;
  final double width;
  final double captionHeight;
  final double headingHeight;
  final double gap;
  final double windowStart;
  final double windowEnd;
  final Widget Function(MediaItem) cardBuilder;

  @override
  State<AnimatedMediaGrid> createState() => _AnimatedMediaGridState();
}

class _AnimatedMediaGridState extends State<AnimatedMediaGrid>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: Workspace.settle,
    value: 1,
  );
  late _GridLayout _layout = _GridLayout(widget);
  _GridLayout? _previous;
  Map<Key, _GridTile> _interrupted = const {};
  double _previousHeight = 0;

  double get _progress => Workspace.curve.transform(_controller.value);

  @override
  void initState() {
    super.initState();
    _controller.addStatusListener((status) {
      if (status == AnimationStatus.completed) {
        setState(() {
          _previous = null;
          _interrupted = const {};
        });
      }
    });
  }

  @override
  void didUpdateWidget(AnimatedMediaGrid oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.columns != oldWidget.columns ||
        widget.width != oldWidget.width ||
        widget.captionHeight != oldWidget.captionHeight ||
        widget.headingHeight != oldWidget.headingHeight ||
        widget.gap != oldWidget.gap) {
      _layout = _GridLayout(widget);
      _previous = null;
      _interrupted = const {};
      _controller.value = 1;
    } else if (!identical(widget.sections, oldWidget.sections)) {
      final next = _GridLayout(widget);
      if (_layout.hasSamePositions(next)) {
        _layout = next;
        return;
      }
      if (MediaQuery.disableAnimationsOf(context) || _layout.tiles.isEmpty) {
        _controller.value = 1;
      } else {
        final progress = _progress;
        _interrupted = _controller.isAnimating
            ? {
                for (final tile in _visibleTiles())
                  tile.key: tile.at(
                    _bounds(tile.key, progress),
                    _opacity(tile.key, progress),
                  ),
              }
            : const {};
        _previousHeight = _height(progress);
        _previous = _layout;
        _controller.forward(from: 0);
      }
      _layout = next;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  _GridTile? _origin(Key key) => _interrupted[key] ?? _previous?.byKey[key];

  Rect _bounds(Key key, double progress) {
    final old = _origin(key)?.bounds;
    final target = _layout.byKey[key]?.bounds;
    return Rect.lerp(old ?? target, target ?? old, progress)!;
  }

  double _opacity(Key key, double progress) {
    final oldOpacity = _origin(key)?.opacity ?? 0;
    final targetOpacity = _layout.byKey.containsKey(key) ? 1 : 0;
    return oldOpacity + (targetOpacity - oldOpacity) * progress;
  }

  double _height(double progress) =>
      _previousHeight + (_layout.height - _previousHeight) * progress;

  Iterable<_GridTile> _visibleTiles() {
    final start = widget.windowStart;
    final end = widget.windowEnd;
    final current = _layout.inWindow(start, end);
    if (_controller.isCompleted) return current;
    return <Key, _GridTile>{
      for (final tile in _interrupted.values) tile.key: tile,
      for (final tile in _previous!.inWindow(start, end))
        tile.key: _layout.byKey[tile.key] ?? tile,
      for (final tile in current) tile.key: tile,
    }.values;
  }

  @override
  Widget build(BuildContext context) => SliverToBoxAdapter(
    child: AnimatedBuilder(
      animation: _controller,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          for (final tile in _visibleTiles())
            AnimatedBuilder(
              key: tile.key,
              animation: _controller,
              child: RepaintBoundary(
                child: tile.item == null
                    ? tile.heading!
                    : _WindowCard(
                        item: tile.item!,
                        builder: widget.cardBuilder,
                      ),
              ),
              builder: (context, child) {
                if (_controller.isCompleted &&
                    !_layout.byKey.containsKey(tile.key)) {
                  return const SizedBox.shrink();
                }
                final bounds = _controller.isCompleted
                    ? _layout.byKey[tile.key]!.bounds
                    : _bounds(tile.key, _progress);
                final opacity = _controller.isCompleted
                    ? 1.0
                    : _opacity(tile.key, _progress);
                final leaving = !_layout.byKey.containsKey(tile.key);
                return Positioned.fromRect(
                  rect: bounds,
                  child: IgnorePointer(
                    ignoring: leaving,
                    child: ExcludeSemantics(
                      excluding: leaving,
                      child: Opacity(opacity: opacity, child: child),
                    ),
                  ),
                );
              },
            ),
        ],
      ),
      builder: (context, child) => SizedBox(
        height: _height(_progress),
        child: ClipRect(child: child),
      ),
    ),
  );
}

/// Keep only the cards mounted by the current window and its transition.
/// Descendant state and inherited dependencies still rebuild independently.
class _WindowCard extends StatefulWidget {
  const _WindowCard({required this.item, required this.builder});

  final MediaItem item;
  final Widget Function(MediaItem) builder;

  @override
  State<_WindowCard> createState() => _WindowCardState();
}

class _WindowCardState extends State<_WindowCard> {
  late Widget _card = widget.builder(widget.item);

  @override
  void didUpdateWidget(_WindowCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(widget.item, oldWidget.item) ||
        !identical(widget.builder, oldWidget.builder)) {
      _card = widget.builder(widget.item);
    }
  }

  @override
  Widget build(BuildContext context) => _card;
}

class _GridTile {
  const _GridTile(
    this.key,
    this.bounds, {
    this.item,
    this.heading,
    this.opacity = 1,
  });

  final Key key;
  final Rect bounds;
  final MediaItem? item;
  final Widget? heading;
  final double opacity;

  _GridTile at(Rect bounds, double opacity) =>
      _GridTile(key, bounds, item: item, heading: heading, opacity: opacity);
}

class _GridLayout {
  _GridLayout(AnimatedMediaGrid grid) {
    final width = grid.width;
    final columns = grid.columns;
    final rowGap = grid.gap;
    final cardWidth = (width - (columns - 1) * rowGap) / columns;
    final cardHeight = cardWidth * 1.5 + grid.captionHeight;

    for (final section in grid.sections) {
      if (section.items.isEmpty) continue;
      if (height > 0) height += Workspace.section;
      if (section.heading case final heading?) {
        tiles.add(
          _GridTile(
            section.key!,
            Rect.fromLTWH(0, height, width, grid.headingHeight),
            heading: heading,
          ),
        );
        height += grid.headingHeight + rowGap;
      }
      for (var i = 0; i < section.items.length; i++) {
        final item = section.items[i];
        tiles.add(
          _GridTile(
            ValueKey(item.id),
            Rect.fromLTWH(
              (i % columns) * (cardWidth + rowGap),
              height + (i ~/ columns) * (cardHeight + rowGap),
              cardWidth,
              cardHeight,
            ),
            item: item,
          ),
        );
      }
      height = tiles.last.bounds.bottom;
    }
  }

  final tiles = <_GridTile>[];
  late final byKey = {for (final tile in tiles) tile.key: tile};
  double height = 0;

  bool hasSamePositions(_GridLayout other) {
    if (tiles.length != other.tiles.length) return false;
    for (var i = 0; i < tiles.length; i++) {
      if (tiles[i].key != other.tiles[i].key ||
          tiles[i].bounds != other.tiles[i].bounds) {
        return false;
      }
    }
    return true;
  }

  Iterable<_GridTile> inWindow(double start, double end) sync* {
    var low = 0;
    var high = tiles.length;
    while (low < high) {
      final mid = (low + high) ~/ 2;
      if (tiles[mid].bounds.bottom < start) {
        low = mid + 1;
      } else {
        high = mid;
      }
    }
    for (var i = low; i < tiles.length && tiles[i].bounds.top <= end; i++) {
      yield tiles[i];
    }
  }
}
