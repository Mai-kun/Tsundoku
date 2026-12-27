/// Card text is not selectable, so the context menu can open from any part of the card.
library;

import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:dio/dio.dart' show Options, ResponseType;
import 'package:material_ui/material_ui.dart';

import '../../entities/media/model/cover_url.dart';
import '../../entities/media/ui/media_poster.dart';
import '../../entities/media/ui/media_score_badge.dart';
import '../../entities/media/ui/media_status_badge.dart';
import '../../features/change-status/status_controller.dart';
import '../../features/franchises/franchise_dialogs.dart';
import '../../features/prefetch-details/media_detail_prefetch.dart';
import '../media-detail/detail_formatters.dart';
import '../../shared/api/api.dart';
import '../../shared/api/server_connections.dart';
import '../../shared/i18n/index.dart';
import '../../shared/platform/platform.dart';
import 'card_title_block.dart';
import '../../shared/theme/tsundoku_tokens.dart';
import '../../shared/types/enums.dart';
import '../../shared/types/models.dart';
import '../../shared/ui/context_menu_controller.dart';
import '../../shared/ui/toast.dart';
import 'card_presentation_actions.dart';
import 'poster_card_surface.dart';
import 'card_types.dart';

const _pngSignature = <int>[0x89, 0x50, 0x4E, 0x47];

class BaseCard extends ConsumerStatefulWidget {
  final MediaCardProps props;

  /// Rendered below the poster: title, progress, type-specific controls.
  final Widget children;
  final ProgressCaption? progress;

  /// Quick actions over the lower edge of the artwork.
  final Widget? hover;

  /// Deferred builder for the hover layer when [MediaCardProps.deferHover] is true.
  final Widget? Function()? hoverBuilder;

  const BaseCard({
    super.key,
    required this.props,
    required this.children,
    this.progress,
    this.hover,
    this.hoverBuilder,
  });

  static void changeStatus(
    BuildContext context,
    MediaCardProps props,
    MediaStatus next,
  ) {
    final status = createCardStatus(
      CardStatusOptions(
        getItem: () => props.item,
        getOnStatusChange: () => props.onStatusChange,
        getOnProgressCommitted: () => props.onProgressCommitted ?? () {},
        ref: ProviderScope.containerOf(context, listen: false),
      ),
    );
    unawaited(status.changeStatus(next));
  }

  @override
  ConsumerState<BaseCard> createState() => _BaseCardState();
}

class _BaseCardState extends ConsumerState<BaseCard>
    with CardPresentationActions<BaseCard> {
  @override
  MediaItem get presentationItem => widget.props.item;

  /// A failed delete surfaces as an alert overlay (role="alert").
  Object? _deleteError;

  /// Keep the caption mounted while hover or focus reveals quick actions.
  bool _hovered = false;
  bool _focused = false;
  bool _hoverActivated = false;
  ValueNotifier<bool>? _isScrollingNotifier;
  late HoverPrefetchScheduler _hoverPrefetch;
  VoidCallback? _cancelPrefetch;

  bool get _hoverActive => _hovered || _focused;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _hoverPrefetch = ref.read(hoverPrefetchSchedulerProvider);
    final next = Scrollable.maybeOf(context)?.position.isScrollingNotifier;
    if (identical(next, _isScrollingNotifier)) return;
    _isScrollingNotifier?.removeListener(_handleScrollStateChanged);
    _isScrollingNotifier = next;
    _isScrollingNotifier?.addListener(_handleScrollStateChanged);
    if ((next?.value ?? false) && _hovered) {
      _hovered = false;
    }
  }

  @override
  void dispose() {
    _cancelPrefetch?.call();
    _isScrollingNotifier?.removeListener(_handleScrollStateChanged);
    super.dispose();
  }

  void _handleScrollStateChanged() {
    // Cards sliding past a stationary cursor during wheel scroll must not
    // flash hover overlays or queue detail prefetches mid-flight.
    if (!mounted) return;
    _hoverPrefetch.setScrolling();
    if ((_isScrollingNotifier?.value ?? false) && _hovered) {
      setState(() => _hovered = false);
    }
  }

  void _setPointerHover(bool hovered) {
    if (hovered && (_isScrollingNotifier?.value ?? false)) return;
    if (_hovered != hovered) {
      setState(() {
        _hovered = hovered;
        if (hovered) _hoverActivated = true;
      });
    }
    if (hovered) {
      _schedulePrefetch();
    } else {
      _cancelPrefetch?.call();
      _cancelPrefetch = null;
    }
  }

  KeyEventResult _handleKeydown(FocusNode node, KeyEvent event) {
    final menu = handleMenuKey(node, event);
    if (menu == KeyEventResult.handled) return menu;
    final open = widget.props.onOpen;
    if (open == null ||
        presentationSaving ||
        !node.hasPrimaryFocus ||
        event is! KeyDownEvent ||
        (event.logicalKey != LogicalKeyboardKey.enter &&
            event.logicalKey != LogicalKeyboardKey.space)) {
      return KeyEventResult.ignored;
    }
    open(widget.props.item);
    return KeyEventResult.handled;
  }

  Future<void> _delete(MediaItem item) async {
    final onDelete = widget.props.onDelete;
    if (onDelete == null) return;
    try {
      await onDelete(item);
    } catch (error) {
      if (mounted) setState(() => _deleteError = error);
    }
  }

  @override
  List<MenuItem> buildCardMenuItems() {
    final item = presentationItem;
    final t = ref.read(tProvider);
    final sourceLink = providerLink(item, t);
    final posterDataPath = _localAssetDataPath(item.coverUrl);
    final isLocal = ref.read(serverConnectionsProvider).isLocalServer;

    return [
      MenuItem(
        id: 'edit',
        label: t.detailModal.edit,
        icon: 'edit',
        action: () => widget.props.onEdit != null
            ? widget.props.onEdit!(item)
            : widget.props.onOpen?.call(item),
      ),
      if (item.franchiseId == null && widget.props.onGroupCreated != null)
        MenuItem(
          id: 'group-titles',
          label: t.franchiseNavigation.manualGrouping,
          icon: 'layers',
          action: () async {
            final id = await showManualFranchiseDialog(context, item);
            if (mounted && id != null) widget.props.onGroupCreated?.call(id);
          },
        ),
      MenuItem(
        id: 'status',
        label: t.status.label,
        icon: 'status',
        children: [
          for (final status in const <MediaStatus>[
            MediaStatus.planned,
            MediaStatus.inProgress,
            MediaStatus.completed,
            MediaStatus.dropped,
          ])
            MenuItem(
              id: 'status-${status.name}',
              label: statusLabel(status, t),
              disabled: widget.props.onStatusChange == null,
              action: () {
                if (!mounted ||
                    widget.props.item.id != item.id ||
                    widget.props.onStatusChange == null) {
                  return;
                }
                BaseCard.changeStatus(context, widget.props, status);
              },
            ),
        ],
      ),
      MenuItem(
        id: 'add-to-list',
        label: t.views.listAddTo,
        icon: 'list',
        action: () => openListPicker(ref, item.id),
      ),
      ratingMenu(t),
      MenuItem(
        id: 'copy-title',
        label: t.contextMenu.copyTitle,
        icon: 'copy',
        action: () async {
          try {
            await platformService.copyText(item.title);
          } catch (_) {
            // navigator.clipboard.writeText(...).catch(() => {})
          }
          showToast(
            ref,
            ToastOptions(
              title: t.card.copiedToast,
              description: t.toast.descCopied,
            ),
          );
        },
      ),
      const MenuItem(id: 'separator-poster', kind: 'separator'),
      ...coverBlurMenu(t),
      if (isLocal && posterDataPath != null)
        MenuItem(
          id: 'reveal-poster',
          label: t.contextMenu.revealPoster,
          icon: 'image',
          action: () => unawaited(_revealInExplorer(posterDataPath)),
        ),
      if (item.coverUrl != null) ...[
        MenuItem(
          id: 'save-poster',
          label: t.contextMenu.savePosterAs,
          icon: 'download',
          action: _savePosterAs,
        ),
        MenuItem(
          id: 'copy-image',
          label: t.contextMenu.copyImage,
          icon: 'copy',
          action: () => unawaited(_copyPosterToClipboard()),
        ),
        MenuItem(
          id: 'copy-cover-url',
          label: t.contextMenu.copyCoverUrl,
          icon: 'link',
          action: () async {
            try {
              await platformService.copyText(_absoluteCoverUrl(item.coverUrl));
            } catch (_) {}
            showToast(
              ref,
              ToastOptions(
                title: t.card.copiedToast,
                description: t.toast.descCopied,
              ),
            );
          },
        ),
      ],
      if (sourceLink != null)
        MenuItem(
          id: 'open-on-source',
          label: t.contextMenu.openOnSource(source: sourceLink.name),
          icon: 'browser',
          action: () =>
              unawaited(platformService.openExternalUrl(sourceLink.url)),
        ),
      if (isLocal)
        MenuItem(
          id: 'open-title-folder',
          label: t.contextMenu.openTitleFolder,
          icon: 'folder',
          action: () => unawaited(_revealInExplorer('media/${item.id}')),
        ),
      const MenuItem(id: 'separator1', kind: 'separator'),
      MenuItem(
        id: 'delete',
        label: t.detailModal.delete,
        icon: 'delete',
        kind: 'danger',
        holdToDelete: true,
        // The menu item's 1-second hold is the confirmation; no modal here.
        action: () => _delete(item),
      ),
    ];
  }

  /// Data-directory-relative path behind a locally served asset URL; null for
  /// external hosts.
  String? _localAssetDataPath(String? url) {
    if (url == null ||
        url.startsWith('http://') ||
        url.startsWith('https://')) {
      return null;
    }
    final clean = url.split('?').first.split('#').first.replaceFirst('/', '');
    if (clean.startsWith('media-assets/')) {
      return 'media/${clean.substring('media-assets/'.length)}';
    }
    if (clean.startsWith('covers/')) return clean;
    return null;
  }

  /// The card shows a thumbnail; downloads and clipboard want the original
  /// variant.
  String? _fullSizeCoverUrl(String? url) {
    if (url == null) return null;
    return url.replaceFirst(RegExp(r'thumb\.webp(\?.*)?$'), 'original.webp');
  }

  String _absoluteCoverUrl(String? url) {
    if (url == null) return '';
    return ref.read(apiClientProvider).absoluteUrl(url);
  }

  /// Asks the server to reveal a data-relative path in the OS file manager.
  Future<void> _revealInExplorer(String dataPath) async {
    final t = ref.read(tProvider);
    final locale = ref.read(i18nProvider);
    try {
      await ref.read(apiClientProvider).revealInExplorer(dataPath);
      showToast(
        ref,
        ToastOptions(
          title: t.contextMenu.revealed,
          description: t.toast.descRevealed,
        ),
      );
    } catch (error) {
      showToast(
        ref,
        ToastOptions(
          title: t.toast.actionFailed,
          description: errorMessage(error, locale),
          type: ToastType.error,
        ),
      );
    }
  }

  Future<void> _savePosterAs() async {
    final url =
        _fullSizeCoverUrl(widget.props.item.coverUrl) ??
        widget.props.item.coverUrl;
    if (url == null) return;
    final api = ref.read(apiClientProvider);
    final t = ref.read(tProvider);
    final locale = ref.read(i18nProvider);
    try {
      final response = await api.dio.get<List<int>>(
        url,
        options: Options(responseType: ResponseType.bytes),
      );
      final bytes = Uint8List.fromList(response.data ?? const <int>[]);
      await platformService.saveFile(suggestedName: 'cover.webp', bytes: bytes);
    } catch (error) {
      showToast(
        ref,
        ToastOptions(
          title: t.toast.actionFailed,
          description: errorMessage(error, locale),
          type: ToastType.error,
        ),
      );
    }
  }

  Future<void> _copyPosterToClipboard() async {
    final t = ref.read(tProvider);
    final locale = ref.read(i18nProvider);
    final url =
        _fullSizeCoverUrl(widget.props.item.coverUrl) ??
        widget.props.item.coverUrl;
    if (url == null) return;
    final api = ref.read(apiClientProvider);
    try {
      final response = await api.dio.get<List<int>>(
        url,
        options: Options(responseType: ResponseType.bytes),
      );
      var bytes = Uint8List.fromList(response.data ?? const <int>[]);
      if (!_isPng(bytes)) {
        final codec = await ui.instantiateImageCodec(bytes);
        final frame = await codec.getNextFrame();
        final data = await frame.image.toByteData(
          format: ui.ImageByteFormat.png,
        );
        if (data == null) {
          throw const FormatException('PNG transcode failed');
        }
        bytes = data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
      }
      await platformService.copyImagePng(bytes);
      showToast(
        ref,
        ToastOptions(
          title: t.card.copiedToast,
          description: t.toast.descCopied,
        ),
      );
    } catch (error) {
      showToast(
        ref,
        ToastOptions(
          title: t.toast.actionFailed,
          description: errorMessage(error, locale),
          type: ToastType.error,
        ),
      );
    }
  }

  void _schedulePrefetch() {
    final item = widget.props.item;
    _cancelPrefetch = _hoverPrefetch.schedule(item.id, (id) {
      _cancelPrefetch = null;
      if (!mounted || widget.props.item.id != id) return;
      if (_isScrollingNotifier?.value ?? false) return;
      prefetchMediaDetail(
        ref.read(mediaDetailCacheProvider),
        ref.read(apiClientProvider),
        id,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final props = widget.props;
    final item = props.item;
    final th = TsundokuTheme.of(context);
    final resolvedHover =
        widget.hover ??
        (props.selecting || (props.deferHover && !_hoverActivated)
            ? null
            : widget.hoverBuilder?.call());

    final borderRadius = BorderRadius.circular(Workspace.radius);

    final showControls = resolvedHover != null && _hoverActive;
    final hint = props.showProgress ? props.timeHint : null;
    final caption = widget.progress == null
        ? widget.children
        : Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [widget.children, CardProgressReadout(widget.progress!)],
          );
    final controls = resolvedHover == null
        ? null
        : Positioned(
            left: Workspace.tight,
            right: Workspace.tight,
            bottom: Workspace.tight,
            child: IgnorePointer(
              ignoring: !showControls,
              child: ExcludeSemantics(
                excluding: !showControls,
                child: ExcludeFocus(
                  excluding: widget.hover == null && !showControls,
                  child: AnimatedOpacity(
                    opacity: showControls ? 1 : 0,
                    duration: th.motion(Workspace.quick),
                    curve: Workspace.curve,
                    child: Center(
                      child: Material(
                        color: th.bgCard,
                        borderRadius: borderRadius,
                        child: resolvedHover,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );

    return MouseRegion(
      onEnter: (_) => _setPointerHover(true),
      onHover: (_) {
        if (!_hovered) _setPointerHover(true);
      },
      onExit: (_) => _setPointerHover(false),
      child: Focus(
        onFocusChange: (focused) => setState(() {
          _focused = focused;
          if (focused) _hoverActivated = true;
        }),
        onKeyEvent: _handleKeydown,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: presentationSaving ? null : () => props.onOpen?.call(item),
          onSecondaryTapUp: (details) => showCardMenu(details.globalPosition),
          onLongPress: showCardMenu,
          child: AspectRatio(
            aspectRatio: 2 / 3, // aspect-[2/3]
            child: PosterCardSurface(
              showProgress: widget.progress != null,
              borderRadius: borderRadius,
              focused: _focused,
              hovered: _hovered,
              poster: MediaPoster(
                src: item.coverUrl != null
                    ? proxiedExternalCoverUrl(item.coverUrl!)
                    : null,
                alt: item.title,
                blurred: coverBlurred,
                cacheWidth: 360,
                syncing: item.syncStatus == SyncStatus.syncing,
                needsReview:
                    !props.selecting &&
                    item.syncStatus == SyncStatus.needsReview,
                actions: props.selecting
                    ? null
                    : coverBlurControl(
                        ref.watch(tProvider),
                        hovered: _hovered || _focused,
                      ),
                badges: props.selecting
                    ? null
                    : Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          MediaStatusBadge(
                            id: 'status-${item.id}',
                            status: item.status,
                            onSelect: (next) =>
                                BaseCard.changeStatus(context, props, next),
                          ),
                          MediaScoreBadge(score: cardRating),
                        ],
                      ),
              ),
              footer: caption,
              foreground: _deleteError != null
                  ? Positioned(
                      left: Workspace.related,
                      right: Workspace.related,
                      bottom: Workspace.related,
                      child: Semantics(
                        liveRegion: true,
                        child: Material(
                          color: th.bgOverlay,
                          borderRadius: borderRadius,
                          child: Padding(
                            padding: const EdgeInsets.all(Workspace.related),
                            child: Text(
                              errorMessage(
                                _deleteError!,
                                ref.watch(i18nProvider),
                              ),
                              maxLines: 4,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(color: th.roles.error),
                            ),
                          ),
                        ),
                      ),
                    )
                  : hint == null || showControls
                  ? controls
                  : Positioned(
                      bottom: Workspace.related,
                      left: Workspace.related,
                      right: Workspace.related,
                      child: _TimeHintChip(hint: hint),
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

bool _isPng(Uint8List bytes) {
  if (bytes.length < _pngSignature.length) return false;
  for (var i = 0; i < _pngSignature.length; i++) {
    if (bytes[i] != _pngSignature[i]) return false;
  }
  return true;
}

class _TimeHintChip extends ConsumerWidget {
  final CardTimeHint hint;

  const _TimeHintChip({required this.hint});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final th = TsundokuTheme.of(context);
    final canFinish = hint.canFinishNow;

    return Tooltip(
      message: hint.label,
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: Workspace.related,
          vertical: Workspace.tight,
        ),
        decoration: BoxDecoration(
          color: th.bgCard,
          borderRadius: BorderRadius.circular(Workspace.radius),
        ),
        child: Text(
          hint.label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.labelSmall
              ?.copyWith(color: canFinish ? th.roles.success : th.textPrimary),
        ),
      ),
    );
  }
}
