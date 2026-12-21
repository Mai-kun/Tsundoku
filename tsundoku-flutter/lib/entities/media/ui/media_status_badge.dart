/// Displays the status badge and menu for changing media status.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../model/media_labels.dart';
import '../../../shared/i18n/index.dart';
import '../../../shared/theme/tsundoku_tokens.dart';
import '../../../shared/types/enums.dart';
import '../../../shared/ui/popover_menu.dart';

const List<MediaStatus> _statusOptions = <MediaStatus>[
  MediaStatus.planned,
  MediaStatus.inProgress,
  MediaStatus.completed,
  MediaStatus.onHold,
  MediaStatus.dropped,
];

(IconData, Color) mediaStatusMark(MediaStatus status, TsundokuTheme theme) {
  final roles = theme.roles;
  return switch (status) {
    MediaStatus.planned => (LucideIcons.bookmark, roles.text),
    MediaStatus.inProgress => (LucideIcons.play, roles.info),
    MediaStatus.completed => (LucideIcons.check, roles.success),
    MediaStatus.onHold => (LucideIcons.pause, roles.warning),
    MediaStatus.dropped => (LucideIcons.x, roles.error),
  };
}

class MediaStatusBadge extends ConsumerStatefulWidget {
  final String id;
  final MediaStatus status;
  final void Function(MediaStatus status) onSelect;

  const MediaStatusBadge({
    super.key,
    required this.id,
    required this.status,
    required this.onSelect,
  });

  @override
  ConsumerState<MediaStatusBadge> createState() => _MediaStatusBadgeState();
}

class _MediaStatusBadgeState extends ConsumerState<MediaStatusBadge> {
  // Defer TsundokuPopoverMenu (OverlayPortal + GlobalKey + AnimationController)
  // until the badge is tapped so scrolling grids stay lightweight.
  bool _menuActivated = false;

  @override
  Widget build(BuildContext context) {
    if (!_menuActivated) {
      return Semantics(
        label: statusLabel(widget.status, ref.watch(tProvider)),
        button: true,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: () => setState(() => _menuActivated = true),
            borderRadius: BorderRadius.circular(Workspace.radius),
            child: _StatusTrigger(status: widget.status, isOpen: false),
          ),
        ),
      );
    }
    return _MediaStatusPopover(
      id: widget.id,
      status: widget.status,
      onSelect: widget.onSelect,
    );
  }
}

class _MediaStatusPopover extends ConsumerWidget {
  final String id;
  final MediaStatus status;
  final void Function(MediaStatus status) onSelect;

  const _MediaStatusPopover({
    required this.id,
    required this.status,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(tProvider);

    return TsundokuPopoverMenu<MediaStatus>(
      id: '$id-status-badge',
      options: <PopoverOption<MediaStatus>>[
        for (final value in _statusOptions)
          PopoverOption(value: value, label: statusLabel(value, t)),
      ],
      selected: status,
      onSelect: onSelect,
      label: statusLabel(status, t),
      initiallyOpen: true,
      trigger: (context, ctx) =>
          _StatusTrigger(status: status, isOpen: ctx.isOpen),
    );
  }
}

class _StatusTrigger extends StatefulWidget {
  final MediaStatus status;
  final bool isOpen;

  const _StatusTrigger({required this.status, required this.isOpen});

  @override
  State<_StatusTrigger> createState() => _StatusTriggerState();
}

class _StatusTriggerState extends State<_StatusTrigger> {
  bool _hovered = false;
  ValueNotifier<bool>? _isScrollingNotifier;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final next = Scrollable.maybeOf(context)?.position.isScrollingNotifier;
    if (identical(next, _isScrollingNotifier)) return;
    _isScrollingNotifier?.removeListener(_onScrollStateChanged);
    _isScrollingNotifier = next;
    _isScrollingNotifier?.addListener(_onScrollStateChanged);
    if ((next?.value ?? false) && _hovered) {
      _hovered = false;
    }
  }

  @override
  void dispose() {
    _isScrollingNotifier?.removeListener(_onScrollStateChanged);
    super.dispose();
  }

  void _onScrollStateChanged() {
    if ((_isScrollingNotifier?.value ?? false) && _hovered && mounted) {
      setState(() => _hovered = false);
    }
  }

  void _setHovered(bool hovered) {
    if (hovered && (_isScrollingNotifier?.value ?? false)) return;
    if (_hovered != hovered) setState(() => _hovered = hovered);
  }

  @override
  Widget build(BuildContext context) {
    final th = TsundokuTheme.of(context);
    final roles = th.roles;
    final (icon, ink) = mediaStatusMark(widget.status, th);

    return MouseRegion(
      onEnter: (_) => _setHovered(true),
      onHover: (_) {
        if (!_hovered) _setHovered(true);
      },
      onExit: (_) => _setHovered(false),
      child: SizedBox.square(
        dimension: th.target(context),
        child: Center(
          child: Container(
            width: Workspace.section,
            height: Workspace.section,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: _hovered || widget.isOpen ? roles.selected : roles.card,
              borderRadius: BorderRadius.circular(Workspace.radius),
              border:
                  widget.isOpen || (Focus.maybeOf(context)?.hasFocus ?? false)
                  ? Border.all(color: roles.ring, width: Workspace.focusWidth)
                  : Border.all(color: roles.input),
            ),
            child: Icon(icon, size: Workspace.icon, color: ink),
          ),
        ),
      ),
    );
  }
}
