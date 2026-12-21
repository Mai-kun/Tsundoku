library;

import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../shared/api/api.dart';
import '../../../shared/api/server_connections.dart';
import '../../../shared/i18n/index.dart';
import '../../../shared/platform/platform.dart';
import '../../../shared/theme/tsundoku_tokens.dart';
import '../../../shared/types/index.dart';
import '../../../shared/ui/confirm_dialog.dart';
import '../../../shared/ui/toast.dart';

class MediaFilesSection extends ConsumerStatefulWidget {
  final String mediaId;
  final List<MediaAttachment> attachments;

  final void Function()? onChanged;

  const MediaFilesSection({
    super.key,
    required this.mediaId,
    required this.attachments,
    this.onChanged,
  });

  @override
  ConsumerState<MediaFilesSection> createState() => _MediaFilesSectionState();
}

class _MediaFilesSectionState extends ConsumerState<MediaFilesSection> {
  bool _uploading = false;
  String? _busyId;
  bool _isDragging = false;

  Future<void> _upload({String? name, List<int>? bytes}) async {
    if (_uploading) return;
    setState(() => _uploading = true);
    final t = ref.read(tProvider);
    final locale = ref.read(i18nProvider);
    try {
      await ref
          .read(apiClientProvider)
          .attachMediaFile(
            widget.mediaId,
            Uint8List.fromList(bytes ?? []),
            fileName: name ?? 'file',
          );
      showToast(
        ref,
        ToastOptions(
          title: t.detail.filesAttached,
          description: t.toast.descCreated,
        ),
      );
      widget.onChanged?.call();
    } catch (error) {
      showToast(
        ref,
        ToastOptions(
          title: t.detail.filesAttachFailed,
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
    await _upload(name: picked.name, bytes: picked.bytes);
  }

  Future<void> _open(MediaAttachment attachment) async {
    if (_busyId != null) return;
    setState(() => _busyId = attachment.id);
    final t = ref.read(tProvider);
    final locale = ref.read(i18nProvider);
    try {
      await ref
          .read(apiClientProvider)
          .openMediaFile(widget.mediaId, attachment.id);
      showToast(
        ref,
        ToastOptions(
          title: t.detail.filesOpened,
          description: t.toast.descOpened,
        ),
      );
    } catch (error) {
      showToast(
        ref,
        ToastOptions(
          title: t.detail.filesOpenFailed,
          description: errorMessage(error, locale),
          type: ToastType.error,
          durationMs: 5000,
        ),
      );
    } finally {
      if (mounted) setState(() => _busyId = null);
    }
  }

  Future<void> _download(MediaAttachment attachment) async {
    // The attachment already supplies the download name.
    final bytes = await ref
        .read(apiClientProvider)
        .downloadMediaFile(widget.mediaId, attachment.id);
    await platformService.saveFile(
      suggestedName: attachment.fileName,
      bytes: bytes,
    );
  }

  Future<void> _remove(MediaAttachment attachment) async {
    if (_busyId != null) return;
    final t = ref.read(tProvider);
    final locale = ref.read(i18nProvider);
    if (!(await confirmAction(
      ref,
      ConfirmRequest(
        key: 'delete-media-file',
        title: t.detail.filesDeleteConfirm(name: attachment.fileName),
        confirmLabel: ref.read(tProvider).detail.filesDeleteConfirmBtn,
        danger: true,
      ),
    ))) {
      return;
    }
    setState(() => _busyId = attachment.id);
    try {
      await ref
          .read(apiClientProvider)
          .detachMediaFile(widget.mediaId, attachment.id);
      showToast(
        ref,
        ToastOptions(
          title: t.detail.filesDeleted,
          description: t.toast.descDeleted,
        ),
      );
      widget.onChanged?.call();
    } catch (error) {
      showToast(
        ref,
        ToastOptions(
          title: t.detail.filesDeleteFailed,
          description: errorMessage(error, locale),
          type: ToastType.error,
          durationMs: 5000,
        ),
      );
    } finally {
      if (mounted) setState(() => _busyId = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(tProvider);
    final th = TsundokuTheme.of(context);
    final local = ref.watch(serverConnectionsProvider).isLocalServer;
    return PlatformDropZone(
      enabled: !_uploading,
      onHoverChanged: (hovering) => setState(() => _isDragging = hovering),
      onFilesDropped: (files) async {
        for (final file in files) {
          await _upload(name: file.name, bytes: file.bytes);
        }
      },
      child: DetailFilesPanel(
        count: widget.attachments.length,
        dragging: _isDragging,
        action: IconButton(
          tooltip: t.detail.filesAttach,
          onPressed: _uploading ? null : _pickAndUpload,
          icon: _uploading
              ? const SizedBox.square(
                  dimension: Workspace.iconSmall,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(LucideIcons.plus),
        ),
        child: widget.attachments.isEmpty
            ? Text(
                t.detail.filesEmpty,
                style: TextStyle(fontSize: 14, color: th.textMuted),
              )
            : Column(
                children: [
                  for (final attachment in widget.attachments)
                    DetailFileRow(
                      attachment: attachment,
                      busy: _busyId == attachment.id,
                      onOpen: local ? () => _open(attachment) : null,
                      onDownload: () => _download(attachment),
                      onDelete: () => _remove(attachment),
                    ),
                ],
              ),
      ),
    );
  }
}

class DetailFilesPanel extends ConsumerWidget {
  const DetailFilesPanel({
    super.key,
    required this.count,
    required this.child,
    this.action,
    this.dragging = false,
  });

  final int count;
  final Widget child;
  final Widget? action;
  final bool dragging;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(tProvider);
    final th = TsundokuTheme.of(context);
    return Container(
      padding: const EdgeInsets.all(Workspace.inset), // p-5
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12), // rounded-xl
        border: Border.all(color: dragging ? th.accentSoft : th.bgHover),
        color: dragging ? th.bgCard : th.bgSurface, // panel-line
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(LucideIcons.paperclip, size: 16, color: th.accentSoft),
              const SizedBox(width: 8), // gap-2
              Expanded(
                child: Text(
                  t.detail.filesTitle.toUpperCase(),
                  style: TextStyle(
                    fontSize: 12, // text-xs
                    fontWeight: FontWeight.w700, // font-bold
                    letterSpacing: 0.6, // tracking-wider
                    color: th.textPrimary,
                  ),
                ),
              ),
              if (count > 0)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ), // px-2 py-0.5
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(999), // rounded-full
                    color: th.bgHover,
                  ),
                  child: Text(
                    '$count',
                    style: TextStyle(
                      fontFeatures: [FontFeature.tabularFigures()],
                      fontSize: 10, // text-[10px]
                      fontWeight: FontWeight.w700, // font-bold
                      color: th.textPrimary,
                    ),
                  ),
                ),
              if (action case final button?) ...[
                const SizedBox(width: 8),
                button,
              ],
            ],
          ),
          const SizedBox(height: 12), // space-y-3
          child,
        ],
      ),
    );
  }
}

class DetailFileRow extends ConsumerWidget {
  const DetailFileRow({
    super.key,
    required this.attachment,
    this.memberTitle,
    this.busy = false,
    this.onOpen,
    required this.onDownload,
    this.onDelete,
  });

  final MediaAttachment attachment;
  final String? memberTitle;
  final bool busy;
  final VoidCallback? onOpen;
  final VoidCallback onDownload;
  final VoidCallback? onDelete;

  static final RegExp _bookFileRe = RegExp(
    r'\.(epub|fb2|fb2\.zip|mobi|azw3?|djvu?)$',
    caseSensitive: false,
  );
  static final RegExp _archiveRe = RegExp(
    r'\.(zip|rar|7z|cbz|cbr|tar|gz)$',
    caseSensitive: false,
  );
  static final RegExp _documentRe = RegExp(
    r'\.(pdf|docx?|odt|rtf|txt)$',
    caseSensitive: false,
  );

  IconData _iconFor(String name) {
    if (_bookFileRe.hasMatch(name)) return LucideIcons.bookOpen;
    if (_archiveRe.hasMatch(name)) return LucideIcons.archive;
    if (_documentRe.hasMatch(name)) return LucideIcons.fileText;
    return LucideIcons.paperclip;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final th = TsundokuTheme.of(context);
    final t = ref.watch(tProvider);
    final size = formatLocalizedFileSize(t, attachment.fileSizeBytes);
    final subtitle = [?memberTitle, size].join(' · ');

    final text = Theme.of(context).textTheme;
    final metadata = Row(
      children: [
        Icon(
          _iconFor(attachment.fileName),
          size: Workspace.icon,
          color: th.roles.link,
        ),
        const SizedBox(width: Workspace.field),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                attachment.fileName,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: text.labelLarge,
              ),
              Text(
                subtitle,
                style: text.bodySmall?.copyWith(color: th.textMuted),
              ),
            ],
          ),
        ),
      ],
    );
    final actions = Wrap(
      spacing: Workspace.related,
      runSpacing: Workspace.related,
      children: [
        if (onOpen != null)
          IconButton(
            tooltip: t.detail.filesOpen,
            onPressed: busy ? null : onOpen,
            icon: busy
                ? const SizedBox.square(
                    dimension: Workspace.iconSmall,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(LucideIcons.eye),
          ),
        IconButton(
          tooltip: t.detail.filesDownload,
          onPressed: onDownload,
          icon: const Icon(LucideIcons.download),
        ),
        if (onDelete != null)
          IconButton(
            tooltip: t.detail.filesDelete,
            onPressed: busy ? null : onDelete,
            icon: Icon(
              LucideIcons.trash2,
              semanticLabel: t.detail.filesDelete,
              color: busy ? null : th.danger,
            ),
          ),
      ],
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Workspace.related),
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (constraints.maxWidth < 360 ||
              MediaQuery.textScalerOf(context).scale(16) > 20) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: Workspace.related,
              children: [metadata, actions],
            );
          }
          return Row(
            children: [
              Expanded(child: metadata),
              const SizedBox(width: Workspace.field),
              actions,
            ],
          );
        },
      ),
    );
  }
}
