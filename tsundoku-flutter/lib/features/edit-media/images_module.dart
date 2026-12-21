///
/// New items accept a cover URL in the form. Existing items use server operations and report updated covers to the caller.
library;

import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import 'package:tsundoku_flutter/entities/media/model/cover_url.dart';
import 'package:tsundoku_flutter/features/create-media/form_field.dart';
import 'package:tsundoku_flutter/features/edit-media/module_card.dart';
import 'package:tsundoku_flutter/shared/api/api.dart';
import 'package:tsundoku_flutter/shared/platform/platform.dart';
import 'package:tsundoku_flutter/shared/i18n/index.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_tokens.dart';
import 'package:tsundoku_flutter/shared/types/models.dart';
import 'package:tsundoku_flutter/shared/ui/tsundoku_image.dart';
import 'package:tsundoku_flutter/shared/ui/button.dart';

class ImagesModule extends ConsumerStatefulWidget {
  final bool flat;
  final bool showLabel;

  /// A null media ID means the cover URL will be saved with the new item.
  final String? mediaId;
  final String coverUrl;
  final bool coverBlurred;
  final ValueChanged<String>? onCoverUrlChange;

  final String title;
  final List<MediaCoverItem> covers;
  final void Function(MediaDetail updated)? onCoversChange;

  const ImagesModule({
    super.key,
    this.flat = false,
    this.showLabel = true,
    required this.mediaId,
    required this.coverUrl,
    this.coverBlurred = false,
    required this.onCoverUrlChange,
    required this.title,
    required this.covers,
    required this.onCoversChange,
  });

  @override
  ConsumerState<ImagesModule> createState() => _ImagesModuleState();
}

class _ImagesModuleState extends ConsumerState<ImagesModule> {
  bool _busy = false;
  String? _actionId;
  Object? _error;
  final TextEditingController _urlDraft = TextEditingController();
  bool _setAsActive = true;

  @override
  void initState() {
    super.initState();
    // Listen to the controller so the button updates even when text is set programmatically.
    _urlDraft.addListener(() {
      if (mounted) setState(() {});
    });
  }

  List<String> _splitUrls(String raw) => raw
      .split('\n')
      .map((value) => value.trim())
      .where((value) => value.isNotEmpty)
      .toList();

  int get _urlDraftCount => _splitUrls(_urlDraft.text).length;

  Future<void> _addUrls() async {
    final urls = _splitUrls(_urlDraft.text).where(isValidCoverUrl).toList();
    final mediaId = widget.mediaId;
    if (mediaId == null || urls.isEmpty || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      MediaDetail? updated;
      for (final url in urls) {
        updated = await ref
            .read(apiClientProvider)
            .addCoverByUrl(
              mediaId,
              url,
              source: null,
              setAsActive: _setAsActive,
            );
      }
      if (updated != null) {
        widget.onCoverUrlChange?.call(updated.coverUrl ?? widget.coverUrl);
        widget.onCoversChange?.call(updated);
      }
      _urlDraft.clear();
    } catch (err) {
      setState(() => _error = err);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  static const _imageExtensions = [
    'jpg',
    'jpeg',
    'png',
    'webp',
    'gif',
    'bmp',
    'avif',
  ];
  bool _unsupportedImage = false;

  Future<void> _uploadFiles(
    Iterable<({String name, Uint8List bytes})> files,
  ) async {
    final mediaId = widget.mediaId;
    if (!mounted || mediaId == null || _busy) return;
    final api = ref.read(apiClientProvider);
    final setAsActive = _setAsActive;
    setState(() {
      _busy = true;
      _error = null;
      _unsupportedImage = false;
    });
    try {
      for (final file in files) {
        final extension = file.name.split('.').last.toLowerCase();
        if (!_imageExtensions.contains(extension)) {
          if (mounted) setState(() => _unsupportedImage = true);
          continue;
        }
        try {
          final updated = await api.addCoverByFile(
            mediaId,
            file.bytes,
            fileName: file.name,
            setAsActive: setAsActive,
          );
          if (!mounted || widget.mediaId != mediaId) return;
          widget.onCoverUrlChange?.call(updated.coverUrl ?? widget.coverUrl);
          widget.onCoversChange?.call(updated);
        } catch (error) {
          if (mounted) setState(() => _error = error);
        }
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pickImages() async {
    try {
      final picked = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: _imageExtensions,
        allowMultiple: true,
        withData: true,
      );
      if (picked == null || !mounted) return;
      await _uploadFiles([
        for (final file in picked.files)
          if (file.bytes case final bytes?) (name: file.name, bytes: bytes),
      ]);
    } catch (error) {
      if (mounted) setState(() => _error = error);
    }
  }

  Future<void> _handleSelect(MediaCoverItem cover) async {
    final mediaId = widget.mediaId;
    if (mediaId == null || _busy) return;
    setState(() {
      _busy = true;
      _actionId = cover.id;
      _error = null;
    });
    try {
      final updated = await ref
          .read(apiClientProvider)
          .selectCover(mediaId, cover.id);
      widget.onCoverUrlChange?.call(updated.coverUrl ?? widget.coverUrl);
      widget.onCoversChange?.call(updated);
    } catch (err) {
      setState(() => _error = err);
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _actionId = null;
        });
      }
    }
  }

  Future<void> _handleDelete(MediaCoverItem cover) async {
    final mediaId = widget.mediaId;
    if (mediaId == null || _busy) return;
    setState(() {
      _busy = true;
      _actionId = cover.id;
      _error = null;
    });
    try {
      final updated = await ref
          .read(apiClientProvider)
          .deleteCover(mediaId, cover.id);
      widget.onCoversChange?.call(updated);
    } catch (err) {
      setState(() => _error = err);
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _actionId = null;
        });
      }
    }
  }

  bool _isActiveCover(MediaCoverItem cover) {
    if (widget.coverUrl.isEmpty) return false;
    String strip(String url) => url.split('?').first;
    return strip(widget.coverUrl) == strip(cover.thumbUrl) ||
        widget.coverUrl.contains(cover.id);
  }

  @override
  void dispose() {
    _urlDraft.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(tProvider);
    final th = TsundokuTheme.of(context);

    return ModuleCard(
      flat: widget.flat,
      showLabel: widget.showLabel,
      title: t.createModal.modules.images,
      count: widget.mediaId != null ? widget.covers.length : null,
      icon: const Icon(LucideIcons.image, size: Workspace.iconSmall),
      child: Column(
        spacing: Workspace.field,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.mediaId == null) ...[
            TsundokuFormField(
              label: t.createModal.fields.coverUrl,
              child: CreateTextField(
                value: widget.coverUrl,
                hint: t.coversModal.urlPlaceholder,
                onChange: (v) => widget.onCoverUrlChange?.call(v),
              ),
            ),
            Text(
              t.createModal.imagesModule.createModeHint,
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: th.textMuted),
            ),
          ] else ...[
            TsundokuFormField(
              label: t.coversModal.addByUrl,
              child: TextField(
                controller: _urlDraft,
                minLines: 2,
                maxLines: 2,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  hintText: t.createModal.imagesModule.multiUrlsPlaceholder,
                ),
              ),
            ),
            Material(
              type: MaterialType.transparency,
              child: CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                title: Text(t.coversModal.setAsActive),
                value: _setAsActive,
                onChanged: _busy
                    ? null
                    : (v) => setState(() => _setAsActive = v ?? false),
              ),
            ),
            TsundokuButton(
              loading: _busy,
              disabled: _urlDraftCount == 0,
              onPressed: _addUrls,
              child: Text(
                _urlDraftCount > 1
                    ? t.coversModal.addCoverWithCount(count: _urlDraftCount)
                    : t.coversModal.addCover,
              ),
            ),
            PlatformDropZone(
              enabled: !_busy,
              onFilesDropped: (files) => _uploadFiles([
                for (final file in files) (name: file.name, bytes: file.bytes),
              ]),
              child: OutlinedButton.icon(
                onPressed: _busy ? null : _pickImages,
                icon: const Icon(LucideIcons.upload),
                label: Text(
                  t.createModal.imagesModule.dropHere,
                  textAlign: TextAlign.center,
                ),
              ),
            ),
            if (_error != null || _unsupportedImage)
              Semantics(
                liveRegion: true,
                child: Text(
                  _error != null
                      ? errorMessage(_error!, ref.read(i18nProvider))
                      : t.importModal.invalidFile,
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: th.dangerText),
                ),
              ),
            if (widget.covers.isNotEmpty) ...[
              LayoutBuilder(
                builder: (context, constraints) {
                  const gap = Workspace.related;
                  final columns =
                      ((constraints.maxWidth + gap) /
                              (MediaQuery.textScalerOf(context).scale(14) * 8 +
                                  gap))
                          .floor()
                          .clamp(1, 4);
                  final tileWidth =
                      (constraints.maxWidth - gap * (columns - 1)) / columns;
                  return Wrap(
                    spacing: gap,
                    runSpacing: gap,
                    children: [
                      for (final cover in widget.covers)
                        _CoverTile(
                          cover: cover,
                          blurred: widget.coverBlurred,
                          title: widget.title,
                          active: _isActiveCover(cover),
                          busy: _busy,
                          actionId: _actionId,
                          width: tileWidth,
                          onSelect: () => _handleSelect(cover),
                          onDelete: () => _handleDelete(cover),
                          t: t,
                        ),
                    ],
                  );
                },
              ),
            ],
          ],
        ],
      ),
    );
  }
}

class _CoverTile extends StatelessWidget {
  final MediaCoverItem cover;
  final bool blurred;
  final String title;
  final bool active;
  final bool busy;
  final String? actionId;
  final double width;
  final VoidCallback onSelect;
  final VoidCallback onDelete;
  final Translations t;

  const _CoverTile({
    required this.cover,
    required this.blurred,
    required this.title,
    required this.active,
    required this.busy,
    required this.actionId,
    required this.width,
    required this.onSelect,
    required this.onDelete,
    required this.t,
  });

  @override
  Widget build(BuildContext context) {
    final th = TsundokuTheme.of(context);
    return Semantics(
      label: title,
      selected: active,
      child: SizedBox(
        width: width,
        child: AspectRatio(
          aspectRatio: 2 / 3,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(Workspace.radius),
            child: Stack(
              fit: StackFit.expand,
              children: [
                TsundokuImage(
                  imageUrl: cover.thumbUrl,
                  blurred: blurred,
                  fit: BoxFit.cover,
                  errorWidget: ColoredBox(color: th.bgSurface),
                ),
                if (active)
                  Align(
                    alignment: Alignment.bottomCenter,
                    child: ColoredBox(
                      color: th.bgElevated,
                      child: Padding(
                        padding: const EdgeInsets.all(Workspace.tight),
                        child: Row(
                          spacing: Workspace.tight,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              LucideIcons.check,
                              size: Workspace.iconSmall,
                              color: th.success,
                            ),
                            Flexible(
                              child: Text(
                                t.coversModal.activeBadge,
                                style: Theme.of(context).textTheme.labelSmall,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  )
                else
                  Tooltip(
                    message: t.coversModal.select,
                    child: Material(
                      type: MaterialType.transparency,
                      child: InkWell(
                        onTap: busy ? null : onSelect,
                        focusColor: th.roles.ring.withValues(alpha: .28),
                        child: busy && actionId == cover.id
                            ? Center(
                                child: ColoredBox(
                                  color: th.bgElevated,
                                  child: const CircularProgressIndicator(),
                                ),
                              )
                            : null,
                      ),
                    ),
                  ),
                Positioned(
                  top: Workspace.tight,
                  right: Workspace.tight,
                  child: Material(
                    color: th.bgElevated,
                    borderRadius: BorderRadius.circular(Workspace.radius),
                    child: IconButton(
                      tooltip: t.coversModal.delete,
                      onPressed: busy ? null : onDelete,
                      icon: Icon(
                        LucideIcons.trash2,
                        color: busy ? null : th.dangerText,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
