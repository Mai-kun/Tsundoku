/// Manages active covers, volume covers, and gallery uploads.
library;

import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../entities/media/model/cover_url.dart';
import '../../shared/api/api.dart';
import '../../shared/i18n/index.dart';
import '../../shared/platform/platform.dart';
import '../../shared/theme/tsundoku_tokens.dart';
import '../../shared/types/index.dart';
import '../../shared/ui/button.dart';
import '../../shared/ui/modal.dart';
import '../../shared/ui/text_field.dart';
import '../../shared/ui/toast.dart';
import '../../shared/ui/tsundoku_image.dart';
import '../../shared/ui/tsundoku_scroll.dart';

enum _AddMode { url, file }

class CoverManagerModal extends ConsumerStatefulWidget {
  final bool isOpen;
  final MediaDetail media;
  final VoidCallback onClose;

  final void Function(MediaDetail updated) onUpdate;

  const CoverManagerModal({
    super.key,
    required this.isOpen,
    required this.media,
    required this.onClose,
    required this.onUpdate,
  });

  @override
  ConsumerState<CoverManagerModal> createState() => _CoverManagerModalState();
}

class _CoverManagerModalState extends ConsumerState<CoverManagerModal> {
  _AddMode _addMode = _AddMode.url;
  final TextEditingController _urlController = TextEditingController();
  ({String name, Uint8List bytes})? _selectedFile;
  bool _setAsActive = true;

  bool _busy = false;
  bool _fetchingVolumes = false;
  String? _actionId;
  Object? _error;
  String? _deletingId;

  @override
  void initState() {
    super.initState();
    _urlController.addListener(_onUrlChanged);
  }

  void _onUrlChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _urlController.dispose();
    super.dispose();
  }

  // Compare cover URLs without their query string, or match the cover ID.
  bool _isActiveCover(MediaCoverItem cover) {
    final coverUrl = widget.media.coverUrl;
    if (coverUrl == null || coverUrl.isEmpty) return false;
    final cleanMedia = coverUrl.split('?')[0];
    final cleanCover = cover.thumbUrl.split('?')[0];
    return cleanMedia == cleanCover || cleanMedia.contains(cover.id);
  }

  Future<void> _addByUrl() async {
    final trimmed = _urlController.text.trim();
    if (trimmed.isEmpty || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final t = ref.read(tProvider);
    try {
      final updated = await ref
          .read(apiClientProvider)
          .addCoverByUrl(widget.media.id, trimmed, setAsActive: _setAsActive);
      _urlController.clear();
      widget.onUpdate(updated);
      showToast(
        ref,
        ToastOptions(
          title: t.coversModal.coverAdded,
          description: t.toast.descCreated,
        ),
      );
    } catch (err) {
      if (mounted) setState(() => _error = err);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _addByFile() async {
    final file = _selectedFile;
    if (file == null || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final t = ref.read(tProvider);
    try {
      final updated = await ref
          .read(apiClientProvider)
          .addCoverByFile(
            widget.media.id,
            file.bytes,
            fileName: file.name,
            setAsActive: _setAsActive,
          );
      setState(() => _selectedFile = null);
      widget.onUpdate(updated);
      showToast(
        ref,
        ToastOptions(
          title: t.coversModal.coverUploaded,
          description: t.toast.descCreated,
        ),
      );
    } catch (err) {
      if (mounted) setState(() => _error = err);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _select(String coverId) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _actionId = coverId;
      _error = null;
    });
    final t = ref.read(tProvider);
    try {
      final updated = await ref
          .read(apiClientProvider)
          .selectCover(widget.media.id, coverId);
      widget.onUpdate(updated);
      showToast(
        ref,
        ToastOptions(
          title: t.coversModal.coverSelected,
          description: t.toast.descSaved,
        ),
      );
    } catch (err) {
      if (mounted) setState(() => _error = err);
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _actionId = null;
        });
      }
    }
  }

  Future<void> _delete(String coverId) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _actionId = coverId;
      _error = null;
    });
    final t = ref.read(tProvider);
    try {
      final updated = await ref
          .read(apiClientProvider)
          .deleteCover(widget.media.id, coverId);
      setState(() => _deletingId = null);
      widget.onUpdate(updated);
      showToast(
        ref,
        ToastOptions(
          title: t.coversModal.coverDeleted,
          description: t.toast.descDeleted,
        ),
      );
    } catch (err) {
      if (mounted) setState(() => _error = err);
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _actionId = null;
        });
      }
    }
  }

  Future<void> _fetchVolumes() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _fetchingVolumes = true;
      _error = null;
    });
    final t = ref.read(tProvider);
    try {
      final updated = await ref
          .read(apiClientProvider)
          .fetchVolumeCovers(widget.media.id);
      widget.onUpdate(updated);
      showToast(
        ref,
        ToastOptions(
          title: t.coversModal.volumesLoaded,
          description: t.toast.descCreated,
        ),
      );
    } catch (err) {
      if (mounted) setState(() => _error = err);
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _fetchingVolumes = false;
        });
      }
    }
  }

  String _resolveImage(String src) {
    final baseUrl = ref.watch(apiBaseUrlProvider);
    return src.startsWith('/') ? '$baseUrl$src' : src;
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(tProvider);
    final th = TsundokuTheme.of(context);
    final covers = widget.media.covers ?? const <MediaCoverItem>[];

    return TsundokuModal(
      isOpen: widget.isOpen,
      onClose: widget.onClose,
      size: ModalSize.lg,
      contentPadding: EdgeInsets.zero,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.85,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildHeader(t, th, covers),
            Flexible(
              child: TsundokuSmoothScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [_buildAddSection(t, th), _buildGallery(t, covers)],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ---- Header ----

  Widget _buildHeader(
    Translations t,
    TsundokuTheme th,
    List<MediaCoverItem> covers,
  ) {
    return Container(
      padding: const EdgeInsetsDirectional.fromSTEB(16, 8, 8, 8),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: th.borderSubtle)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              header: true,
              child: Text(
                t.coversModal.title,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
          ),
          if (covers.isNotEmpty)
            Text(
              covers.length.toString(),
              style: Theme.of(context).textTheme.labelLarge,
            ),
          const SizedBox(width: Workspace.related),
          IconButton(
            onPressed: widget.onClose,
            tooltip: t.coversModal.close,
            icon: const Icon(LucideIcons.x),
          ),
        ],
      ),
    );
  }

  Widget _buildAddSection(Translations t, TsundokuTheme th) {
    final labels = t.coversModal;
    final byUrl = _addMode == _AddMode.url;
    final saving = _busy && _actionId == null && !_fetchingVolumes;
    return Padding(
      padding: const EdgeInsets.all(Workspace.inset),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: Workspace.related,
            runSpacing: Workspace.related,
            children: [
              for (final mode in _AddMode.values)
                ChoiceChip(
                  label: Text(
                    mode == _AddMode.url ? labels.addByUrl : labels.uploadFile,
                  ),
                  selected: _addMode == mode,
                  onSelected: _busy
                      ? null
                      : (_) => setState(() => _addMode = mode),
                ),
              if (widget.media.type == MediaType.manga)
                OutlinedButton(
                  onPressed: _busy || _fetchingVolumes
                      ? null
                      : () => unawaited(_fetchVolumes()),
                  child: Text(
                    _fetchingVolumes
                        ? labels.fetchingVolumes
                        : labels.fetchVolumes,
                  ),
                ),
            ],
          ),
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            value: _setAsActive,
            title: Text(labels.setAsActive),
            onChanged: _busy
                ? null
                : (value) => setState(() => _setAsActive = value ?? false),
          ),
          Flex(
            direction:
                MediaQuery.textScalerOf(context).scale(16) > 20 ||
                    MediaQuery.sizeOf(context).width < 600
                ? Axis.vertical
                : Axis.horizontal,
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                fit: FlexFit.loose,
                child: byUrl
                    ? TsundokuTextField(
                        controller: _urlController,
                        enabled: !_busy,
                        onSubmitted: (_) => unawaited(_addByUrl()),
                        placeholder: labels.urlPlaceholder,
                      )
                    : PlatformDropZone(
                        enabled: !_busy,
                        onFilesDropped: (files) {
                          if (files.isEmpty || !mounted) return;
                          setState(
                            () => _selectedFile = (
                              name: files.first.name,
                              bytes: files.first.bytes,
                            ),
                          );
                          unawaited(_addByFile());
                        },
                        child: OutlinedButton(
                          onPressed: _busy
                              ? null
                              : () async {
                                  final picked = await platformService
                                      .pickFile();
                                  if (picked != null && mounted) {
                                    setState(() => _selectedFile = picked);
                                  }
                                },
                          child: Text(_selectedFile?.name ?? labels.chooseFile),
                        ),
                      ),
              ),
              const SizedBox(
                width: Workspace.related,
                height: Workspace.related,
              ),
              TsundokuButton(
                variant: ButtonVariant.primary,
                disabled:
                    _busy ||
                    (byUrl
                        ? _urlController.text.trim().isEmpty
                        : _selectedFile == null),
                onPressed: () => unawaited(byUrl ? _addByUrl() : _addByFile()),
                child: Text(
                  saving
                      ? (byUrl ? labels.downloading : labels.uploading)
                      : labels.addAction,
                ),
              ),
            ],
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: Workspace.related),
              child: Semantics(
                liveRegion: true,
                child: Text(
                  errorMessage(_error!, ref.read(i18nProvider)),
                  style: TextStyle(color: th.danger),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildGallery(Translations t, List<MediaCoverItem> covers) {
    final coverUrl = widget.media.coverUrl;
    if (covers.isEmpty && (coverUrl == null || coverUrl.isEmpty)) {
      return Padding(
        padding: const EdgeInsets.all(Workspace.inset),
        child: Text(t.coversModal.noCovers, textAlign: TextAlign.center),
      );
    }

    final tiles = <Widget>[
      if (covers.isEmpty && coverUrl != null && coverUrl.isNotEmpty)
        // Show the current cover even when there are no gallery records.
        _CoverTile(
          imageUrl: _resolveImage(fullSizeCoverUrl(coverUrl)),
          alt: widget.media.title,
          blurred: widget.media.isCoverBlurred,
          active: true,
          busy: _busy,
          actionId: null,
          deleting: false,
          selectLabel: t.coversModal.select,
          deleteLabel: t.coversModal.delete,
          activeBadgeLabel: t.coversModal.activeBadge,
          deleteConfirmLabel: t.coversModal.deleteShortConfirm,
          deleteButtonLabel: t.coversModal.deleteConfirmBtn,
          cancelButtonLabel: t.coversModal.cancel,
          onSelect: null,
          onRequestDelete:
              null, // The active cover fallback is not a gallery entry.
          onCancelDelete: () {},
          onDelete: () {},
        )
      else
        ...covers.map((cover) {
          final active = _isActiveCover(cover);
          return _CoverTile(
            key: ValueKey(cover.id), // keyed each (cover.id)
            imageUrl: _resolveImage(cover.thumbUrl),
            alt: cover.source ?? widget.media.title,
            blurred: widget.media.isCoverBlurred,
            active: active,
            busy: _busy,
            actionId: _actionId,
            deleting: _deletingId == cover.id,
            selectLabel: t.coversModal.select,
            deleteLabel: t.coversModal.delete,
            activeBadgeLabel: t.coversModal.activeBadge,
            deleteConfirmLabel: t.coversModal.deleteShortConfirm,
            deleteButtonLabel: t.coversModal.deleteConfirmBtn,
            cancelButtonLabel: t.coversModal.cancel,
            source: cover.source,
            onSelect: active ? null : () => unawaited(_select(cover.id)),
            onRequestDelete: () => setState(() => _deletingId = cover.id),
            onCancelDelete: () => setState(() => _deletingId = null),
            onDelete: () => unawaited(_delete(cover.id)),
          );
        }),
    ];

    return Padding(
      padding: const EdgeInsets.all(Workspace.inset),
      child: LayoutBuilder(
        builder: (context, constraints) {
          // Keep at least two buttons and the active label reachable at large scales.
          final minTileWidth = MediaQuery.textScalerOf(context).scale(156);
          final columns =
              ((constraints.maxWidth + Workspace.inset) /
                      (minTileWidth + Workspace.inset))
                  .floor()
                  .clamp(1, 4);
          final tileWidth =
              (constraints.maxWidth - Workspace.inset * (columns - 1)) /
              columns;
          return Wrap(
            spacing: Workspace.inset,
            runSpacing: Workspace.inset,
            children: [
              for (final tile in tiles) SizedBox(width: tileWidth, child: tile),
            ],
          );
        },
      ),
    );
  }
}

class _CoverTile extends StatelessWidget {
  final String imageUrl;
  final String alt;
  final bool active;
  final bool blurred;
  final bool busy;
  final String? actionId;
  final bool deleting;
  final String selectLabel;
  final String deleteLabel;
  final String activeBadgeLabel;
  final String deleteConfirmLabel;
  final String deleteButtonLabel;
  final String cancelButtonLabel;
  final String? source;
  final VoidCallback? onSelect;
  final VoidCallback? onRequestDelete;
  final VoidCallback onCancelDelete;
  final VoidCallback onDelete;

  const _CoverTile({
    super.key,
    required this.imageUrl,
    required this.alt,
    required this.active,
    required this.blurred,
    required this.busy,
    required this.actionId,
    required this.deleting,
    required this.selectLabel,
    required this.deleteLabel,
    required this.activeBadgeLabel,
    required this.deleteConfirmLabel,
    required this.deleteButtonLabel,
    required this.cancelButtonLabel,
    this.source,
    required this.onSelect,
    required this.onRequestDelete,
    required this.onCancelDelete,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final th = TsundokuTheme.of(context);
    return AspectRatio(
      aspectRatio: 2 / 3,
      child: Material(
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          side: BorderSide(
            color: active ? th.success : th.borderSubtle,
            width: active ? 2 : 1,
          ),
          borderRadius: BorderRadius.circular(Workspace.radius),
        ),
        child: Stack(
          fit: StackFit.expand,
          children: [
            TsundokuImage(
              blurred: blurred,
              imageUrl: imageUrl,
              fit: BoxFit.cover,
              semanticLabel: alt,
            ),
            if (!active)
              Positioned.fill(
                child: Semantics(
                  button: true,
                  label: selectLabel,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: busy ? null : onSelect,
                    child: const SizedBox.expand(),
                  ),
                ),
              ),
            Align(
              alignment: Alignment.topCenter,
              child: Material(
                color: th.bgSurface,
                child: Row(
                  children: [
                    if (active) ...[
                      const SizedBox(width: Workspace.related),
                      Icon(
                        LucideIcons.check,
                        size: Workspace.iconSmall,
                        color: th.success,
                      ),
                      const SizedBox(width: Workspace.tight),
                      Expanded(
                        child: Text(
                          activeBadgeLabel,
                          style: Theme.of(context).textTheme.labelMedium,
                        ),
                      ),
                    ] else ...[
                      IconButton(
                        tooltip: selectLabel,
                        onPressed: busy ? null : onSelect,
                        icon: const Icon(LucideIcons.check),
                      ),
                      const Spacer(),
                    ],
                    if (onRequestDelete != null)
                      IconButton(
                        tooltip: deleteLabel,
                        onPressed: busy ? null : onRequestDelete,
                        icon: const Icon(LucideIcons.trash2),
                      ),
                  ],
                ),
              ),
            ),
            if (source != null)
              Align(
                alignment: Alignment.bottomCenter,
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(Workspace.tight),
                  color: th.bgSurface,
                  child: Text(
                    source!,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.labelMedium,
                  ),
                ),
              ),
            if (deleting)
              ColoredBox(
                color: th.bgOverlay,
                child: Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(Workspace.related),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          deleteConfirmLabel,
                          style: Theme.of(context).textTheme.labelLarge,
                        ),
                        const SizedBox(height: Workspace.related),
                        TsundokuButton(
                          variant: ButtonVariant.danger,
                          disabled: busy,
                          loading: busy && actionId != null,
                          onPressed: onDelete,
                          child: Text(deleteButtonLabel),
                        ),
                        TextButton(
                          onPressed: busy ? null : onCancelDelete,
                          child: Text(cancelButtonLabel),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
