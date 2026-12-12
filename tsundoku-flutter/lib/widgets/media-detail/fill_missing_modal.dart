/// Previews fields that a provider can fill. The caller applies confirmed changes.
library;

import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../entities/media/model/genre_label.dart';
import '../../shared/api/api.dart';
import '../../shared/i18n/index.dart';
import '../../shared/theme/tsundoku_tokens.dart';
import '../../shared/types/index.dart';
import '../../shared/ui/modal.dart';
import '../../shared/ui/popover_menu.dart';
import '../../shared/ui/tsundoku_scroll.dart';

const Color _kEmerald300 = Color(0xFF6EE7B7);
const Color _kEmerald400 = Color(0xFF34D399);
const Color _kSlate300 = Color(0xFFCBD5E1);
const Color _kRose300 = Color(0xFFFDA4AF);
const Color _kAccentSoft = Color(0xFFA5B4FC); // --color-accent-soft

class _EmptyFieldCheck {
  final String id;
  final String label;
  final bool isEmpty;
  final String? Function(ExternalMedia ext) getPreviewValue;

  const _EmptyFieldCheck({
    required this.id,
    required this.label,
    required this.isEmpty,
    required this.getPreviewValue,
  });
}

class FillMissingModal extends ConsumerStatefulWidget {
  final bool isOpen;
  final bool busy;

  /// A null media item disables the preview.
  final MediaDetail? media;

  final String mediaType;
  final String? currentSource;

  /// The caller performs the update.
  final void Function(String source) onFill;
  final VoidCallback onClose;

  const FillMissingModal({
    super.key,
    required this.isOpen,
    required this.busy,
    this.media,
    required this.mediaType,
    this.currentSource,
    required this.onFill,
    required this.onClose,
  });

  @override
  ConsumerState<FillMissingModal> createState() => _FillMissingModalState();
}

class _FillMissingModalState extends ConsumerState<FillMissingModal> {
  List<SourceInfo> _sources = const <SourceInfo>[];
  bool _sourcesLoaded = false;
  String _source = '';
  String? _loadError;

  bool _previewLoading = false;
  ExternalMedia? _previewData;
  CancelToken? _previewToken;
  String _lastPreviewKey = '';

  static const Map<String, List<String>> _sourcesByType =
      <String, List<String>>{
        'game': <String>['rawg', 'steam'],
        'movie': <String>['tmdb', 'kinopoisk', 'simkl'],
        'tvshow': <String>['tmdb', 'kinopoisk', 'simkl'],
        'anime': <String>['anilist', 'shikimori', 'mangadex', 'sociallib'],
        'manga': <String>['anilist', 'mangadex', 'shikimori', 'sociallib'],
        'book': <String>[
          'sociallib',
          'shikimori',
          'anilist',
          'kitsu',
          'openlibrary',
        ],
      };

  static const Map<String, String> _sourceLabels = <String, String>{
    'anilist': 'AniList',
    'shikimori': 'Shikimori',
    'mangadex': 'MangaDex',
    'sociallib': 'SocialLib',
    'tmdb': 'TMDb',
    'simkl': 'Simkl',
    'rawg': 'RAWG',
    'steam': 'Steam',
    'kitsu': 'Kitsu',
    'openlibrary': 'OpenLibrary',
  };

  String get _effectiveMediaType {
    final type = widget.mediaType.toLowerCase();
    if ((widget.media?.isAnime ?? false) &&
        (type == 'tvshow' || type == 'movie')) {
      return 'anime';
    }
    return type;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _maybeLoadSources();
      _maybeFetchPreview();
    });
  }

  @override
  void didUpdateWidget(covariant FillMissingModal oldWidget) {
    super.didUpdateWidget(oldWidget);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _maybeLoadSources();
      _maybeFetchPreview();
    });
  }

  @override
  void dispose() {
    _previewToken?.cancel();
    super.dispose();
  }

  Future<void> _maybeLoadSources() async {
    if (!widget.isOpen || _sourcesLoaded) return;
    _sourcesLoaded = true;
    try {
      final list = await ref.read(apiClientProvider).getSources();
      if (!mounted) return;
      setState(() => _sources = list.where((s) => s.isEnabled).toList());
      // Refresh the preview once the source list determines a selection.
      await _maybeFetchPreview();
    } catch (_) {
      if (mounted) setState(() => _loadError = 'failed');
    }
  }

  List<({String value, String label})> get _options {
    if (_loadError != null) return const [];
    final allowed = _sourcesByType[_effectiveMediaType] ?? const <String>[];
    final matched = _sources
        .where(
          (entry) =>
              entry.isEnabled && allowed.contains(entry.id.toLowerCase()),
        )
        .map((entry) => (value: entry.id, label: entry.name))
        .toList();
    if (matched.isNotEmpty) return matched;
    if (_sources.isEmpty) {
      final t = ref.read(tProvider);
      return [
        for (final id in allowed)
          (
            value: id,
            label: id == 'kinopoisk'
                ? t.detail.linkedSourcesKinopoisk
                : _sourceLabels[id] ?? id,
          ),
      ];
    }
    return const [];
  }

  String get _selectedValue {
    final options = _options;
    for (final o in options) {
      if (o.value.toLowerCase() == _source.toLowerCase()) return o.value;
    }
    for (final o in options) {
      final cs = (widget.currentSource ?? '').toLowerCase();
      if (o.value.toLowerCase() == cs || o.label.toLowerCase() == cs) {
        return o.value;
      }
    }
    return options.isEmpty ? '' : options.first.value;
  }

  List<_EmptyFieldCheck> get _candidateFields {
    final media = widget.media;
    if (media == null) return const <_EmptyFieldCheck>[];
    final type = media.type.wire.toLowerCase();
    final t = ref.read(tProvider);
    final labels = t.mediaDetailUi.fillMissing;
    final list = <_EmptyFieldCheck>[
      _EmptyFieldCheck(
        id: 'cover',
        label: labels.cover,
        isEmpty: media.coverUrl == null || media.coverUrl!.isEmpty,
        getPreviewValue: (ext) => ext.coverUrl != null ? labels.found : null,
      ),
      _EmptyFieldCheck(
        id: 'description',
        label: t.detail.synopsisTitle,
        isEmpty: media.description?.trim().isEmpty ?? true,
        getPreviewValue: (ext) =>
            (ext.description?.trim().isNotEmpty ?? false) ? labels.found : null,
      ),
      _EmptyFieldCheck(
        id: 'genres',
        label: t.detail.genresLabel,
        isEmpty: media.genres == null || media.genres!.isEmpty,
        getPreviewValue: (ext) {
          final genres = ext.genres;
          if (genres != null && genres.isNotEmpty) {
            final locale = ref.read(i18nProvider);
            return formatGenresList(genres, t, locale).take(3).join(', ');
          }
          return null;
        },
      ),
    ];

    // Studio / Author / Director.
    if (type == 'game') {
      list.add(
        _EmptyFieldCheck(
          id: 'studio',
          label: t.creator.developer,
          isEmpty: media.studio?.trim().isEmpty ?? true,
          getPreviewValue: (ext) => ext.studio?.trim().isNotEmpty ?? false
              ? ext.studio!.trim()
              : null,
        ),
      );
    } else if (type == 'book' || type == 'manga') {
      list.add(
        _EmptyFieldCheck(
          id: 'author',
          label: t.creator.author,
          isEmpty: media.author?.trim().isEmpty ?? true,
          getPreviewValue: (ext) => ext.author?.trim().isNotEmpty ?? false
              ? ext.author!.trim()
              : null,
        ),
      );
    } else {
      list.add(
        _EmptyFieldCheck(
          id: 'studio',
          label: t.creator.studio,
          isEmpty: media.studio?.trim().isEmpty ?? true,
          getPreviewValue: (ext) => ext.studio?.trim().isNotEmpty ?? false
              ? ext.studio!.trim()
              : null,
        ),
      );
      if (type == 'movie') {
        list.add(
          _EmptyFieldCheck(
            id: 'director',
            label: t.creator.director,
            isEmpty: media.director?.trim().isEmpty ?? true,
            // The provider returns the director in its author field.
            getPreviewValue: (ext) => ext.author?.trim().isNotEmpty ?? false
                ? ext.author!.trim()
                : null,
          ),
        );
      }
    }

    // Release Date.
    list.add(
      _EmptyFieldCheck(
        id: 'releaseDate',
        label: labels.release,
        isEmpty: media.releaseDate == null && media.releaseYear == null,
        getPreviewValue: (ext) =>
            ext.releaseDate ?? (ext.releaseYear?.toString()),
      ),
    );

    // End Date.
    if (type == 'tvshow' ||
        type == 'manga' ||
        (type == 'movie' && (media.isAnime ?? false))) {
      list.add(
        _EmptyFieldCheck(
          id: 'endDate',
          label: labels.end,
          isEmpty: media.endDate == null,
          getPreviewValue: (ext) => ext.endDate,
        ),
      );
    }

    // Duration / Count.
    if (type == 'movie') {
      list.add(
        _EmptyFieldCheck(
          id: 'duration',
          label: labels.duration,
          isEmpty: media.durationMinutes == null || media.durationMinutes! <= 0,
          getPreviewValue: (ext) =>
              ext.runtimeMinutes != null || ext.totalCount != null
              ? labels.minutes(minutes: (ext.runtimeMinutes ?? ext.totalCount)!)
              : null,
        ),
      );
    } else if (type == 'book') {
      list.add(
        _EmptyFieldCheck(
          id: 'totalPages',
          label: labels.pageCount,
          isEmpty: media.totalPages == null || media.totalPages! <= 0,
          getPreviewValue: (ext) => ext.totalCount != null
              ? labels.pages(count: ext.totalCount!)
              : null,
        ),
      );
    } else if (type == 'manga') {
      list.add(
        _EmptyFieldCheck(
          id: 'totalChapters',
          label: labels.chapterCount,
          isEmpty: media.totalChapters == null || media.totalChapters! <= 0,
          getPreviewValue: (ext) =>
              ext.chapters != null || ext.totalCount != null
              ? labels.chapters(count: (ext.chapters ?? ext.totalCount)!)
              : null,
        ),
      );
    }

    // Trailer.
    list.add(
      _EmptyFieldCheck(
        id: 'trailer',
        label: t.detail.trailerTitle,
        isEmpty: media.trailerVideoId?.trim().isEmpty ?? true,
        getPreviewValue: (ext) =>
            (ext.trailerVideoId?.trim().isNotEmpty ?? false)
            ? labels.found
            : null,
      ),
    );

    // Cast.
    if (type == 'movie' || type == 'tvshow') {
      list.add(
        _EmptyFieldCheck(
          id: 'cast',
          label: labels.cast,
          isEmpty: media.cast == null || media.cast!.isEmpty,
          getPreviewValue: (ext) => null,
        ),
      );
    }

    return list;
  }

  /// Cancel the previous preview request when the provider changes.
  Future<void> _maybeFetchPreview() async {
    final media = widget.media;
    final selectedValue = _selectedValue;
    final key =
        '${widget.isOpen}|${media?.id ?? ''}|${media?.type.wire ?? ''}|$selectedValue';
    if (key == _lastPreviewKey) return;
    _lastPreviewKey = key;

    _previewToken?.cancel();
    if (!widget.isOpen || media == null || selectedValue.isEmpty) {
      if (mounted) {
        setState(() {
          _previewData = null;
          _previewLoading = false;
        });
      }
      return;
    }

    final token = CancelToken();
    _previewToken = token;
    if (mounted) setState(() => _previewLoading = true);

    final data = await ref
        .read(apiClientProvider)
        .getExternalDetails(
          media.type.wire,
          media.externalId ?? '',
          media.title,
          source: selectedValue,
          cancelToken: token,
        );

    if (token.isCancelled || !mounted) return;
    setState(() {
      _previewData = data;
      _previewLoading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(tProvider);
    final th = TsundokuTheme.of(context);
    final options = _options;
    final selectedValue = _selectedValue;

    return TsundokuModal(
      isOpen: widget.isOpen,
      onClose: widget.onClose,
      size: ModalSize.md,
      contentPadding: EdgeInsets.zero,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ---- Header ----
          Padding(
            padding: const EdgeInsets.all(20), // p-5
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(LucideIcons.sparkles, size: 16, color: _kAccentSoft),
                    const SizedBox(width: 8), // gap-2
                    Text(
                      t.detail.fillMissingTitle,
                      style: const TextStyle(
                        fontSize: 16, // text-base
                        fontWeight: FontWeight.w600, // font-semibold
                        color: Colors.white,
                      ),
                    ),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.only(top: 6), // mt-1.5
                  child: Text(
                    t.detail.fillMissingHint,
                    style: TextStyle(
                      fontSize: 14, // text-sm
                      color: th.textMuted, // text-muted
                    ),
                  ),
                ),
              ],
            ),
          ),

          // ---- Source picker ----
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(20), // p-5
            decoration: const BoxDecoration(
              border: Border(
                top: BorderSide(color: Color(0x14FFFFFF)),
              ), // /[0.08]
            ),
            child: Row(
              children: [
                Text(
                  t.detail.fillMissingSource,
                  style: TextStyle(
                    fontSize: 12, // text-xs
                    fontWeight: FontWeight.w500, // font-medium
                    color: th.textMuted, // text-muted
                  ),
                ),
                const Spacer(),
                SizedBox(
                  width: 220,
                  child: TsundokuSelect<String>(
                    id: 'fill-missing-${widget.mediaType}',
                    options: [
                      for (final o in options)
                        PopoverOption(value: o.value, label: o.label),
                    ],
                    value: selectedValue,
                    onChange: (value) {
                      setState(() => _source = value);
                      unawaited(_maybeFetchPreview());
                    },
                    disabled: options.isEmpty,
                    placeholder: '—',
                    label: t.detail.fillMissingSource,
                    height: 36,
                  ),
                ),
              ],
            ),
          ),

          // ---- Preview ----
          _buildPreview(t, th),

          // ---- Sources load error ----
          if (_loadError != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 12), // px-5 pb-3
              child: Text(
                t.detail.fillMissingSourcesFailed,
                style: const TextStyle(
                  fontSize: 12,
                  color: _kRose300,
                ), // text-xs text-rose-300
              ),
            ),

          // ---- Footer ----
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(20), // p-5
            decoration: const BoxDecoration(
              border: Border(
                top: BorderSide(color: Color(0x14FFFFFF)),
              ), // /[0.08]
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                _Hover(
                  builder: (context, hovered) => MouseRegion(
                    cursor: widget.busy
                        ? SystemMouseCursors.wait
                        : SystemMouseCursors.click,
                    child: GestureDetector(
                      onTap: widget.busy ? null : widget.onClose,
                      child: Opacity(
                        opacity: widget.busy ? 0.6 : 1,
                        child: Container(
                          height: 38,
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: hovered && !widget.busy
                                  ? th.borderHover
                                  : th.borderStrong,
                            ),
                            color: hovered && !widget.busy
                                ? th.bgHover
                                : th.bgSurface,
                          ),
                          child: Text(
                            t.detail.fillMissingCancel,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                              color: hovered && !widget.busy
                                  ? Colors.white
                                  : th.textSecondary,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                _Hover(
                  builder: (context, hovered) {
                    final disabled = widget.busy || options.isEmpty;
                    return MouseRegion(
                      cursor: disabled
                          ? SystemMouseCursors
                                .wait // disabled:cursor-wait
                          : SystemMouseCursors.click,
                      child: GestureDetector(
                        onTap: disabled
                            ? null
                            : () => widget.onFill(selectedValue),
                        child: Opacity(
                          opacity: disabled ? 0.6 : 1, // disabled:opacity-60
                          child: Container(
                            height: 38,
                            padding: const EdgeInsets.symmetric(horizontal: 18),
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(
                                8,
                              ), // rounded-lg
                              color: hovered && !disabled
                                  ? th
                                        .accentHover // hover:bg-accent-hover
                                  : th.accent, // bg-accent
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (widget.busy) ...[
                                  const SizedBox(
                                    width: 14,
                                    height: 14,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  ),
                                  const SizedBox(width: 8), // gap-2
                                ],
                                Text(
                                  widget.busy
                                      ? t.detail.fillMissingRunning
                                      : t.detail.fillMissing,
                                  style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color: Colors.white,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPreview(Translations t, TsundokuTheme th) {
    final emptyFields = _candidateFields.where((f) => f.isEmpty).toList();
    final skeletonRows = (emptyFields.isEmpty ? 3 : emptyFields.length) < 4
        ? (emptyFields.isEmpty ? 3 : emptyFields.length)
        : 4;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20), // p-5
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: Color(0x14FFFFFF))), // /[0.08]
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                t.mediaDetailUi.fillMissing.preview.toUpperCase(),
                style: const TextStyle(
                  fontSize: 12, // text-xs
                  fontWeight: FontWeight.w700, // font-bold
                  letterSpacing: 0.6, // tracking-wider
                  color: _kSlate300, // text-slate-300
                ),
              ),
              if (_previewLoading)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const SizedBox(
                      width: 13,
                      height: 13,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: _kAccentSoft,
                      ),
                    ),
                    const SizedBox(width: 6), // gap-1.5
                    Text(
                      t.mediaDetailUi.fillMissing.checking,
                      style: TextStyle(
                        fontSize: 12,
                        color: th.textMuted,
                      ), // text-muted
                    ),
                  ],
                ),
            ],
          ),

          if (_previewLoading) ...[
            const SizedBox(height: 12), // space-y-3
            for (var i = 0; i < skeletonRows; i++)
              Padding(
                padding: const EdgeInsets.only(top: 8), // space-y-2
                child: Container(
                  height: 28, // h-7
                  decoration: BoxDecoration(
                    color: Colors.white.withAlpha(10), // bg-white/[0.04]
                    borderRadius: BorderRadius.circular(8), // rounded-lg
                  ),
                ),
              ),
          ] else if (emptyFields.isEmpty)
            Container(
              margin: const EdgeInsets.only(top: 12),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(8), // rounded-lg
                border: Border.all(
                  color: _kEmerald400.withAlpha(51),
                ), // border-emerald-500/20
                color: _kEmerald400.withAlpha(26), // bg-emerald-500/10
              ),
              child: Text(
                t.mediaDetailUi.fillMissing.allFilled,
                style: const TextStyle(
                  fontSize: 12,
                  color: _kEmerald300,
                ), // text-emerald-300
              ),
            )
          else ...[
            const SizedBox(height: 12), // space-y-3
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 208), // max-h-52
              child: TsundokuSmoothScrollView(
                child: Column(
                  children: [
                    for (final field in emptyFields)
                      Padding(
                        padding: const EdgeInsets.only(top: 6), // space-y-1.5
                        child: _PreviewRow(
                          field: field,
                          value: _previewData != null
                              ? field.getPreviewValue(_previewData!)
                              : null,
                          t: t,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _PreviewRow extends StatelessWidget {
  final _EmptyFieldCheck field;
  final String? value;
  final Translations t;

  const _PreviewRow({
    required this.field,
    required this.value,
    required this.t,
  });

  @override
  Widget build(BuildContext context) {
    final hasValue = value != null;
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 10,
        vertical: 6,
      ), // px-2.5 py-1.5
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8), // rounded-lg
        border: Border.all(
          color: hasValue
              ? _kEmerald400.withAlpha(64) // border-emerald-500/25
              : Colors.white.withAlpha(10), // border-white/[0.04]
        ),
        color: hasValue
            ? _kEmerald400.withAlpha(26) // bg-emerald-500/10
            : Colors.white.withAlpha(5), // bg-white/[0.02]
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Row(
              children: [
                if (hasValue) ...[
                  const Text(
                    '✓',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: _kEmerald400,
                    ), // text-emerald-400
                  ),
                  const SizedBox(width: 8), // gap-2
                  Flexible(
                    child: Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: field.label,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600, // font-semibold
                              color: Colors.white,
                            ),
                          ),
                          TextSpan(
                            text: ' — $value',
                            style: TextStyle(
                              fontSize: 12,
                              color: _kEmerald300.withAlpha(
                                204,
                              ), // text-emerald-300/80
                            ),
                          ),
                        ],
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ] else ...[
                  Text(
                    '—',
                    style: TextStyle(
                      fontSize: 12,
                      color: TsundokuTheme.of(context).textMuted,
                    ),
                  ),
                  const SizedBox(width: 8), // gap-2
                  Flexible(
                    child: Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: field.label,
                            style: const TextStyle(
                              fontSize: 12,
                              color: _kSlate300, // text-slate-300
                            ),
                          ),
                          TextSpan(
                            text:
                                ' — ${t.mediaDetailUi.fillMissing.noSourceData}',
                            style: TextStyle(
                              fontSize: 11, // text-[11px]
                              color: TsundokuTheme.of(context)
                                  .textMuted, // text-muted
                            ),
                          ),
                        ],
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (hasValue) ...[
            const SizedBox(width: 8), // gap-2
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: 6,
                vertical: 2,
              ), // px-1.5 py-0.5
              decoration: BoxDecoration(
                border: Border.all(
                  color: _kEmerald400.withAlpha(77),
                ), // border-emerald-500/30
                color: _kEmerald400.withAlpha(51), // bg-emerald-500/20
                borderRadius: BorderRadius.circular(4), // rounded
              ),
              child: Text(
                t.mediaDetailUi.fillMissing.willFill,
                style: const TextStyle(
                  fontSize: 10, // text-[10px]
                  fontWeight: FontWeight.w700, // font-bold
                  color: _kEmerald300,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _Hover extends StatefulWidget {
  final Widget Function(BuildContext context, bool hovered) builder;

  const _Hover({required this.builder});

  @override
  State<_Hover> createState() => _HoverState();
}

class _HoverState extends State<_Hover> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: widget.builder(context, _hovered),
    );
  }
}
