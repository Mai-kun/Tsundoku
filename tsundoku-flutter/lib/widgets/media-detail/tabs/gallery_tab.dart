library;

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../shared/api/api.dart';
import '../../../shared/api/server_connections.dart';
import '../../../shared/api/server_session.dart';
import '../../../shared/i18n/index.dart';
import '../../../shared/platform/platform.dart';
import '../../../shared/theme/tsundoku_tokens.dart';
import '../../../shared/types/index.dart';
import '../../../shared/ui/confirm_dialog.dart';
import '../../../shared/ui/context_menu_controller.dart';
import '../../../shared/ui/lightbox.dart';
import '../../../shared/ui/toast.dart';
import '../../../shared/ui/tsundoku_image.dart';

/// Keep PNG screenshots as-is and convert other image formats before copying.

class GalleryTab extends ConsumerStatefulWidget {
  final String mediaId;
  final List<MediaGalleryItem> gallery;

  final VoidCallback? onChanged;

  const GalleryTab({
    super.key,
    required this.mediaId,
    required this.gallery,
    this.onChanged,
  });

  @override
  ConsumerState<GalleryTab> createState() => _GalleryTabState();
}

class _GalleryTabState extends ConsumerState<GalleryTab>
    with ServerDataState<GalleryTab> {
  bool _uploading = false;
  String? _deletingId;

  @override
  void initState() {
    super.initState();
    FocusManager.instance.addLateKeyEventHandler(_handlePaste);
  }

  @override
  void dispose() {
    FocusManager.instance.removeLateKeyEventHandler(_handlePaste);
    super.dispose();
  }

  KeyEventResult _handlePaste(KeyEvent event) {
    final keyboard = HardwareKeyboard.instance;
    if (event is! KeyDownEvent ||
        event.logicalKey != LogicalKeyboardKey.keyV ||
        (!keyboard.isControlPressed && !keyboard.isMetaPressed) ||
        ref.read(lightboxProvider).isOpen) {
      return KeyEventResult.ignored;
    }
    unawaited(_pasteFromClipboard());
    return KeyEventResult.handled;
  }

  static final RegExp _filenameExtRe = RegExp(
    r'\.[a-z0-9]+$',
    caseSensitive: false,
  );

  Future<void> _upload({
    required String title,
    required Uint8List bytes,
  }) async {
    if (_uploading) return;
    setState(() => _uploading = true);
    final t = ref.read(tProvider);
    final locale = ref.read(i18nProvider);
    try {
      await ref
          .read(apiClientProvider)
          .uploadGalleryImage(widget.mediaId, bytes, title: title);
      showToast(
        ref,
        ToastOptions(
          title: t.detail.galleryScreenshotAdded,
          description: t.toast.descCreated,
        ),
      );
      widget.onChanged?.call();
    } catch (error) {
      showToast(
        ref,
        ToastOptions(
          title: t.detail.galleryUploadFailed,
          description: errorMessage(error, locale),
          type: ToastType.error,
          durationMs: 5000,
        ),
      );
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  Future<void> _pickAndUpload() async {
    final picked = await platformService.pickFile();
    if (picked == null) return;
    await _upload(title: picked.name, bytes: picked.bytes);
  }

  Future<void> _pasteFromClipboard() async {
    if (_uploading) return;
    try {
      final pasted = await platformService.pasteImage();
      if (pasted == null || !mounted) return;
      final now = DateTime.now();
      final ext = pasted.mimeType == 'image/jpeg' ? 'jpg' : 'png';
      final name = 'screenshot_${now.millisecondsSinceEpoch}.$ext';
      await _upload(title: name, bytes: pasted.bytes);
    } catch (error) {
      if (!mounted) return;
      showToast(
        ref,
        ToastOptions(
          title: ref.read(tProvider).detail.galleryUploadFailed,
          description: errorMessage(error, ref.read(i18nProvider)),
          type: ToastType.error,
        ),
      );
    }
  }

  Future<void> _remove(MediaGalleryItem entry) async {
    if (!isCurrentServerData || _deletingId != null) return;
    final mediaId = widget.mediaId;
    final t = ref.read(tProvider);
    if (!(await confirmAction(
      ref,
      ConfirmRequest(
        key: 'delete-gallery-photo',
        title: t.detail.galleryDeleteConfirm,
        confirmLabel: t.detail.galleryDeleteConfirmBtn,
        danger: true,
      ),
    ))) {
      return;
    }
    if (!isCurrentServerData || widget.mediaId != mediaId) return;
    setState(() => _deletingId = entry.id);
    final locale = ref.read(i18nProvider);
    try {
      await ref
          .read(apiClientProvider)
          .deleteGalleryImage(widget.mediaId, entry.id);
      showToast(
        ref,
        ToastOptions(
          title: t.detail.galleryDeleted,
          description: t.toast.descDeleted,
        ),
      );
      widget.onChanged?.call();
    } catch (error) {
      showToast(
        ref,
        ToastOptions(
          title: t.detail.galleryDeleteFailed,
          description: errorMessage(error, locale),
          type: ToastType.error,
          durationMs: 5000,
        ),
      );
    } finally {
      if (mounted) setState(() => _deletingId = null);
    }
  }

  void _handleContextMenu(Offset position, MediaGalleryItem entry) {
    final t = ref.read(tProvider);
    final mediaId = widget.mediaId;
    bool current() => isCurrentServerData && widget.mediaId == mediaId;
    openContextMenu(ref, position.dx, position.dy, [
      MenuItem(
        id: 'view',
        label: t.detail.galleryViewFull,
        icon: 'browser',
        action: () =>
            ref.read(lightboxProvider.notifier).openLightbox(entry.originalUrl),
      ),
      if (ref.read(serverConnectionsProvider).isLocalServer)
        MenuItem(
          id: 'reveal',
          label: t.detail.galleryReveal,
          icon: 'folder',
          action: () => _reveal(entry),
        ),
      MenuItem(
        id: 'copy-image',
        label: t.detail.galleryCopyImage,
        icon: 'copy',
        action: () => _copyImage(entry),
      ),
      MenuItem(
        id: 'copy-url',
        label: t.detail.galleryCopyUrl,
        icon: 'link',
        action: () => _copyUrl(entry),
      ),
      MenuItem(
        id: 'download',
        label: t.detail.galleryDownloadImage,
        icon: 'download',
        action: () => _downloadImage(entry),
      ),
      MenuItem(
        id: 'set-cover',
        label: t.detail.gallerySetCover,
        icon: 'image',
        action: () {
          if (current()) unawaited(_setCover(entry));
        },
      ),
      const MenuItem(id: 'sep', kind: 'separator'),
      MenuItem(
        id: 'delete',
        label: t.detail.galleryDelete,
        icon: 'delete',
        kind: 'danger',
        action: () {
          if (current()) unawaited(_remove(entry));
        },
      ),
    ]);
  }

  Future<void> _reveal(MediaGalleryItem entry) async {
    final t = ref.read(tProvider);
    final locale = ref.read(i18nProvider);
    try {
      await ref
          .read(apiClientProvider)
          .revealInExplorer('media/${widget.mediaId}/gallery/${entry.id}');
    } catch (error) {
      showToast(
        ref,
        ToastOptions(
          title: t.detail.galleryRevealFailed,
          description: errorMessage(error, locale),
          type: ToastType.error,
          durationMs: 5000,
        ),
      );
    }
  }

  Future<void> _copyImage(MediaGalleryItem entry) async {
    final t = ref.read(tProvider);
    final locale = ref.read(i18nProvider);
    try {
      final bytes = await ref
          .read(apiClientProvider)
          .downloadMediaFileBytes(entry.originalUrl);
      await platformService.copyImagePng(bytes);
      showToast(
        ref,
        ToastOptions(
          title: t.detail.galleryImageCopied,
          description: t.toast.descCopied,
        ),
      );
    } catch (error) {
      showToast(
        ref,
        ToastOptions(
          title: t.detail.galleryCopyFailed,
          description: errorMessage(error, locale),
          type: ToastType.error,
          durationMs: 5000,
        ),
      );
    }
  }

  Future<void> _copyUrl(MediaGalleryItem entry) async {
    final t = ref.read(tProvider);
    final locale = ref.read(i18nProvider);
    try {
      await platformService.copyText(entry.originalUrl);
      showToast(
        ref,
        ToastOptions(
          title: t.detail.galleryUrlCopied,
          description: t.toast.descCopied,
        ),
      );
    } catch (error) {
      showToast(
        ref,
        ToastOptions(
          title: t.detail.galleryCopyFailed,
          description: errorMessage(error, locale),
          type: ToastType.error,
          durationMs: 5000,
        ),
      );
    }
  }

  Future<void> _downloadImage(MediaGalleryItem entry) async {
    final name = entry.title != null && _filenameExtRe.hasMatch(entry.title!)
        ? entry.title!
        : '${entry.title ?? 'screenshot'}.webp';
    final bytes = await ref
        .read(apiClientProvider)
        .downloadMediaFileBytes(entry.originalUrl);
    await platformService.saveFile(suggestedName: name, bytes: bytes);
  }

  Future<void> _setCover(MediaGalleryItem entry) async {
    final t = ref.read(tProvider);
    final locale = ref.read(i18nProvider);
    final mediaId = widget.mediaId;
    try {
      await ref.read(apiClientProvider).setGalleryAsCover(mediaId, entry.id);
      if (!isCurrentServerData || widget.mediaId != mediaId) return;
      showToast(
        ref,
        ToastOptions(
          title: t.detail.gallerySetCoverDone,
          description: t.toast.descSaved,
        ),
      );
      // Refresh the poster URL to invalidate the sidebar image cache.
      widget.onChanged?.call();
    } catch (error) {
      if (!isCurrentServerData || widget.mediaId != mediaId) return;
      showToast(
        ref,
        ToastOptions(
          title: t.detail.gallerySetCoverFailed,
          description: errorMessage(error, locale),
          type: ToastType.error,
          durationMs: 5000,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(tProvider);
    final th = TsundokuTheme.of(context);
    final apiBaseUrl = ref.watch(apiBaseUrlProvider);

    return LayoutBuilder(
      builder: (context, constraints) {
        final availableWidth = constraints.maxWidth;
        final columns = availableWidth < 260
            ? 1
            : availableWidth >= 1024
            ? 4
            : availableWidth >= 640
            ? 3
            : 2;
        const gap = 12.0; // gap-3
        final cardWidth = (availableWidth - gap * (columns - 1)) / columns;
        final cardHeight = cardWidth * 9 / 16; // aspect-video

        return PlatformDropZone(
          enabled: !_uploading,
          onFilesDropped: (files) async {
            for (final file in files) {
              await _upload(title: file.name, bytes: file.bytes);
            }
          },
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      t.detail.galleryPasteHint,
                      style: TextStyle(
                        fontSize: 12, // text-xs
                        color: th.textMuted, // text-muted
                      ),
                    ),
                  ),
                  const SizedBox(width: 8), // gap-2
                  _UploadButton(
                    uploading: _uploading,
                    uploadLabel: t.detail.galleryUpload,
                    uploadingLabel: t.detail.galleryUploading,
                    th: th,
                    onTap: _pickAndUpload,
                  ),
                ],
              ),
              const SizedBox(height: 16), // space-y-4
              if (widget.gallery.isEmpty)
                Container(
                  padding: const EdgeInsets.all(40), // p-10
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12), // rounded-xl
                    border: Border.all(
                      color: Colors.white.withAlpha(26),
                    ), // border-dashed white/10
                    color: th.bgSurface, // panel-line
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(LucideIcons.image, size: 28, color: th.textMuted),
                      const SizedBox(height: 8), // gap-2
                      Text(
                        t.detail.galleryEmpty,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 14, // text-sm
                          color: th.textMuted, // text-muted
                        ),
                      ),
                    ],
                  ),
                )
              else
                Wrap(
                  spacing: gap,
                  runSpacing: gap,
                  children: [
                    for (final entry in widget.gallery)
                      _GalleryCard(
                        entry: entry,
                        width: cardWidth,
                        height: cardHeight,
                        deletingId: _deletingId,
                        deleteConfirmLabel: t.detail.galleryDeleteConfirm,
                        actionsLabel: t.detailFlow.galleryActions,
                        th: th,
                        apiBaseUrl: apiBaseUrl,
                        onTap: () => ref
                            .read(lightboxProvider.notifier)
                            .openLightbox(entry.originalUrl),
                        onSecondaryTap: (pos) => _handleContextMenu(pos, entry),
                        onDelete: () => _remove(entry),
                      ),
                  ],
                ),
            ],
          ),
        );
      },
    );
  }
}

class _GalleryCard extends StatefulWidget {
  final MediaGalleryItem entry;
  final double width;
  final double height;
  final String? deletingId;
  final String deleteConfirmLabel;
  final String actionsLabel;
  final TsundokuTheme th;
  final String apiBaseUrl;
  final VoidCallback onTap;
  final void Function(Offset position) onSecondaryTap;
  final VoidCallback onDelete;

  const _GalleryCard({
    required this.entry,
    required this.width,
    required this.height,
    required this.deletingId,
    required this.deleteConfirmLabel,
    required this.actionsLabel,
    required this.th,
    required this.apiBaseUrl,
    required this.onTap,
    required this.onSecondaryTap,
    required this.onDelete,
  });

  @override
  State<_GalleryCard> createState() => _GalleryCardState();
}

class _GalleryCardState extends State<_GalleryCard> {
  bool _cardHovered = false;

  @override
  Widget build(BuildContext context) {
    final entry = widget.entry;
    return MouseRegion(
      onEnter: (_) => setState(() => _cardHovered = true),
      onExit: (_) => setState(() => _cardHovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        onSecondaryTapUp: (details) =>
            widget.onSecondaryTap(details.globalPosition),
        child: Container(
          width: widget.width,
          height: widget.height,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12), // rounded-xl
            border: Border.all(
              color: Colors.white.withAlpha(15),
            ), // border-white/[0.06]
            color: Colors.black.withAlpha(51), // bg-black/20
          ),
          clipBehavior: Clip.antiAlias,
          child: Stack(
            fit: StackFit.expand,
            children: [
              TsundokuImage(
                imageUrl: entry.thumbUrl,
                fit: BoxFit.cover,
                errorWidget: Container(color: Colors.black.withAlpha(51)),
              ),
              Positioned(
                top: 4,
                right: 4,
                child: Builder(
                  builder: (context) => IconButton(
                    tooltip: widget.actionsLabel,
                    style: IconButton.styleFrom(
                      fixedSize: const Size.square(48),
                      backgroundColor: widget.th.bgElevated,
                      foregroundColor: widget.th.textPrimary,
                    ),
                    icon: const Icon(LucideIcons.ellipsis, size: 20),
                    onPressed: widget.deletingId == entry.id
                        ? null
                        : () {
                            final box =
                                context.findRenderObject()! as RenderBox;
                            widget.onSecondaryTap(
                              box.localToGlobal(
                                box.size.bottomLeft(Offset.zero),
                              ),
                            );
                          },
                  ),
                ),
              ),
              if (_cardHovered || widget.deletingId == entry.id)
                Positioned(
                  top: 8,
                  left: 8,
                  child: _DeleteOverlayButton(
                    entryId: entry.id,
                    deletingId: widget.deletingId,
                    deleteConfirmLabel: widget.deleteConfirmLabel,
                    cardHovered: _cardHovered,
                    th: widget.th,
                    onTap: widget.onDelete,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _UploadButton extends StatefulWidget {
  final bool uploading;
  final String uploadLabel;
  final String uploadingLabel;
  final TsundokuTheme th;
  final VoidCallback onTap;

  const _UploadButton({
    required this.uploading,
    required this.uploadLabel,
    required this.uploadingLabel,
    required this.th,
    required this.onTap,
  });

  @override
  State<_UploadButton> createState() => _UploadButtonState();
}

class _UploadButtonState extends State<_UploadButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.uploading ? null : widget.onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: 10,
            vertical: 4,
          ), // px-2.5 py-1
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8), // rounded-lg
            border: Border.all(
              color: _hovered
                  ? const Color(0x806366F1) // hover:border-indigo-500/40
                  : Colors.white.withAlpha(26), // border-white/10
            ),
            color: Colors.white.withAlpha(10), // bg-white/[0.04]
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (widget.uploading)
                const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Color(0xFFCBD5E1),
                  ),
                )
              else
                const Icon(
                  LucideIcons.upload,
                  size: 14,
                  color: Color(0xFFCBD5E1),
                ), // text-slate-300
              const SizedBox(width: 6), // gap-1.5
              Text(
                widget.uploading ? widget.uploadingLabel : widget.uploadLabel,
                style: TextStyle(
                  fontSize: 12, // text-xs
                  fontWeight: FontWeight.w500, // font-medium
                  color: _hovered
                      ? Colors
                            .white // hover:text-white
                      : const Color(0xFFCBD5E1), // text-slate-300
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DeleteOverlayButton extends StatefulWidget {
  final String entryId;
  final String? deletingId;
  final String deleteConfirmLabel;
  final bool cardHovered;
  final TsundokuTheme th;
  final VoidCallback onTap;

  const _DeleteOverlayButton({
    required this.entryId,
    required this.deletingId,
    required this.deleteConfirmLabel,
    required this.cardHovered,
    required this.th,
    required this.onTap,
  });

  @override
  State<_DeleteOverlayButton> createState() => _DeleteOverlayButtonState();
}

class _DeleteOverlayButtonState extends State<_DeleteOverlayButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final busy = widget.deletingId == widget.entryId;
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedOpacity(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOutCubic,
          opacity: (widget.cardHovered || _hovered || busy)
              ? 1.0
              : 0.0, // group-hover
          child: Container(
            padding: const EdgeInsets.all(6), // p-1.5
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(8), // rounded-lg
              border: Border.all(
                color: _hovered
                    ? const Color(0x80EF4444) // hover:border-red-500/50
                    : Colors.white.withAlpha(26), // border-white/10
              ),
              color: Colors.black.withAlpha(179), // bg-black/70
            ),
            child: busy
                ? const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Color(0xFFE2E8F0),
                    ),
                  )
                : Icon(
                    LucideIcons.trash2,
                    size: 14,
                    color: _hovered
                        ? const Color(0xFFF87171) // hover:text-red-400
                        : const Color(0xFFE2E8F0), // text-slate-200
                  ),
          ),
        ),
      ),
    );
  }
}
