library;

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../shared/api/api.dart';
import '../../../shared/api/server_session.dart';
import '../../../shared/i18n/index.dart';
import '../../../shared/platform/platform.dart';
import '../../../shared/theme/tsundoku_tokens.dart';
import '../../../shared/types/index.dart';
import '../../../shared/ui/context_menu_controller.dart';
import '../../../shared/ui/popover_menu.dart';
import '../../../shared/ui/text_field.dart';
import '../../../shared/ui/toast.dart';
import '../../../shared/utils/source_url_helper.dart';
import '../../../shared/utils/url_media_parser.dart';
import 'detail_record_panel.dart';

class _SourceOption {
  final String value;
  final String label;
  const _SourceOption({required this.value, required this.label});
}

class LinkedSourcesSection extends ConsumerStatefulWidget {
  final MediaDetail media;
  final String mediaType;
  final bool waitingForDetail;

  /// Refresh the parent detail view after a successful change.
  final void Function()? onChanged;

  final VoidCallback? onOpenRelink;

  const LinkedSourcesSection({
    super.key,
    required this.media,
    required this.mediaType,
    this.waitingForDetail = false,
    this.onChanged,
    this.onOpenRelink,
  });

  @override
  ConsumerState<LinkedSourcesSection> createState() =>
      _LinkedSourcesSectionState();
}

class _LinkedSourcesSectionState extends ConsumerState<LinkedSourcesSection>
    with ServerDataState<LinkedSourcesSection> {
  int _readSequence = 0;
  List<LinkedSource> _sources = <LinkedSource>[];
  bool _loading = true;
  Object? _loadError;
  String _busy = '';
  bool _addOpen = false;
  String _addSource = '';
  String _addId = '';
  List<_SourceOption> _sourceOptions = <_SourceOption>[];
  Map<String, bool> _expandedFields = <String, bool>{};
  final TextEditingController _addIdController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _syncSources();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (isCurrentServerData) unawaited(_loadSourceOptions());
    });
  }

  @override
  void dispose() {
    _addIdController.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant LinkedSourcesSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.waitingForDetail != widget.waitingForDetail ||
        !identical(oldWidget.media.linkedSources, widget.media.linkedSources) ||
        (widget.media.linkedSources == null &&
            !identical(oldWidget.media, widget.media))) {
      _syncSources();
    }
  }

  void _syncSources() {
    final sequence = ++_readSequence;
    final sources = widget.media.linkedSources;
    _loadError = null;
    _loading = sources == null;
    if (sources != null) {
      _sources = sources;
    } else if (!widget.waitingForDetail) {
      // Only a completed detail response can indicate a legacy server.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (isCurrentServerData && sequence == _readSequence) {
          unawaited(_loadLegacySources(sequence));
        }
      });
    }
  }

  void _toggleFields(String source) {
    setState(() {
      _expandedFields = {
        ..._expandedFields,
        source: !(_expandedFields[source] ?? false),
      };
    });
  }

  List<_SourceOption> _fallbackOptions() {
    final t = ref.read(tProvider);
    final kinopoisk = _SourceOption(
      value: 'kinopoisk',
      label: t.detail.linkedSourcesKinopoisk,
    );
    return switch (widget.mediaType) {
      'anime' => const [
        _SourceOption(value: 'anilist', label: 'AniList'),
        _SourceOption(value: 'shikimori', label: 'Shikimori'),
        _SourceOption(value: 'animelib', label: 'AnimeLib'),
        _SourceOption(value: 'kitsu', label: 'Kitsu'),
      ],
      'manga' => const [
        _SourceOption(value: 'mangalib', label: 'MangaLib'),
        _SourceOption(value: 'mangadex', label: 'MangaDex'),
        _SourceOption(value: 'shikimori', label: 'Shikimori'),
        _SourceOption(value: 'anilist', label: 'AniList'),
      ],
      'book' => const [
        _SourceOption(value: 'ranobelib', label: 'RanobeLib'),
        _SourceOption(value: 'openlibrary', label: 'OpenLibrary'),
      ],
      'movie' => [
        const _SourceOption(value: 'tmdb', label: 'TMDb'),
        kinopoisk,
        const _SourceOption(value: 'imdb', label: 'IMDb'),
      ],
      'tvshow' => [
        const _SourceOption(value: 'tmdb', label: 'TMDb'),
        kinopoisk,
        const _SourceOption(value: 'imdb', label: 'IMDb'),
        const _SourceOption(value: 'tvdb', label: 'TVDB'),
      ],
      'game' => const [
        _SourceOption(value: 'steam', label: 'Steam'),
        _SourceOption(value: 'rawg', label: 'RAWG'),
      ],
      _ => const [],
    };
  }

  /// Offer the concrete AnimeLib, MangaLib, or RanobeLib site instead of SocialLib.
  _SourceOption? _toOption(SourceInfo info) {
    if (!info.isEnabled || !info.mediaTypes.contains(widget.mediaType)) {
      return null;
    }
    final id = info.id.toLowerCase();
    if (id == 'sociallib') {
      if (widget.mediaType == 'anime') {
        return const _SourceOption(value: 'animelib', label: 'AnimeLib');
      }
      if (widget.mediaType == 'manga') {
        return const _SourceOption(value: 'mangalib', label: 'MangaLib');
      }
      if (widget.mediaType == 'book') {
        return const _SourceOption(value: 'ranobelib', label: 'RanobeLib');
      }
      return null;
    }
    return _SourceOption(value: id, label: info.name);
  }

  List<_SourceOption> get _availableOptions {
    final linked = _sources.map((s) => s.source.trim().toLowerCase()).toSet();
    return _sourceOptions
        .where((option) => !linked.contains(option.value))
        .toList();
  }

  Future<void> _loadLegacySources(int sequence) async {
    try {
      final sources = await ref
          .read(apiClientProvider)
          .getLinkedSources(widget.media.id);
      if (!isCurrentServerData || sequence != _readSequence) return;
      setState(() {
        _sources = sources;
        _loading = false;
      });
    } catch (error) {
      if (!isCurrentServerData || sequence != _readSequence) return;
      setState(() {
        _loadError = error;
        _loading = false;
      });
    }
  }

  Future<void> _loadSourceOptions() async {
    try {
      final infos = await ref.read(apiClientProvider).getSources();
      if (!isCurrentServerData) return;
      final options = infos.map(_toOption).whereType<_SourceOption>().toList();
      setState(() => _sourceOptions = options);
    } catch (_) {
      if (!isCurrentServerData) return;
      setState(() => _sourceOptions = _fallbackOptions());
    }
    if (!_sourceOptions.any((option) => option.value == _addSource)) {
      setState(() => _addSource = _sourceOptions.firstOrNull?.value ?? '');
    }
  }

  Future<void> _mutate(
    Future<List<LinkedSource>> Function() action,
    String successMessage,
  ) async {
    final t = ref.read(tProvider);
    final locale = ref.read(i18nProvider);
    try {
      final response = await action();
      if (!isCurrentServerData) return;
      setState(() {
        ++_readSequence;
        _sources = response;
        _loading = false;
        _loadError = null;
      });
      showToast(
        ref,
        ToastOptions(title: successMessage, description: t.toast.descUpdated),
      );
      widget.onChanged?.call();
    } catch (error) {
      if (!isCurrentServerData) return;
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

  Future<void> _add() async {
    final raw = _addId.trim();
    final options = _availableOptions;
    final activeSource = options.any((o) => o.value == _addSource)
        ? _addSource
        : (options.firstOrNull?.value ?? '');
    if (raw.isEmpty || activeSource.isEmpty || _busy.isNotEmpty) return;

    // Extract the external ID and provider from a pasted URL.
    var externalId = raw;
    var sourceKey = activeSource;
    final parsed = RegExp('^https?://', caseSensitive: false).hasMatch(raw)
        ? parseMediaUrl(raw)
        : null;
    if (parsed != null) {
      externalId = parsed.id;
      final linkIsAddable =
          !_sources.any(
            (s) => s.source.trim().toLowerCase() == parsed.source,
          ) &&
          _sourceOptions.any((o) => o.value == parsed.source);
      if (linkIsAddable) sourceKey = parsed.source;
    }

    setState(() => _busy = 'add');
    final t = ref.read(tProvider);
    await _mutate(
      () => ref
          .read(apiClientProvider)
          .addLinkedSource(widget.media.id, sourceKey, externalId),
      t.detail.linkedSourcesAdded,
    );
    if (!isCurrentServerData) return;
    setState(() {
      _busy = '';
      _addOpen = false;
      _addId = '';
      _addIdController.clear();
    });
  }

  Future<void> _makePrimary(LinkedSource source) async {
    if (_busy.isNotEmpty) return;
    setState(() => _busy = 'primary:${source.source}');
    final t = ref.read(tProvider);
    await _mutate(
      () => ref
          .read(apiClientProvider)
          .makeLinkedSourcePrimary(widget.media.id, source.source),
      t.detail.linkedSourcesUpdated,
    );
    if (isCurrentServerData) setState(() => _busy = '');
  }

  Future<void> _remove(LinkedSource source) async {
    if (_busy.isNotEmpty) return;
    setState(() => _busy = 'remove:${source.source}');
    final t = ref.read(tProvider);
    await _mutate(
      () => ref
          .read(apiClientProvider)
          .removeLinkedSource(widget.media.id, source.source),
      t.detail.linkedSourcesUpdated,
    );
    if (isCurrentServerData) setState(() => _busy = '');
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(tProvider);
    final th = TsundokuTheme.of(context);
    final addable = _availableOptions;

    return Container(
      padding: const EdgeInsets.all(Workspace.inset), // p-5
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12), // rounded-xl
        border: Border.all(color: th.borderSubtle),
        color: th.bgSurface, // panel-line
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(LucideIcons.link2, size: 16, color: th.accentSoft),
              const SizedBox(width: 8), // gap-2
              Expanded(
                child: Row(
                  children: [
                    Flexible(
                      child: Text(
                        t.detail.linkedSourcesTitle,
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                    ),
                    if (_sources.isNotEmpty) ...[
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ), // px-2 py-0.5
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(999),
                          color: th.bgHover,
                        ),
                        child: Text(
                          '${_sources.length}',
                          style: TextStyle(
                            fontSize: 10, // text-[10px]
                            fontWeight: FontWeight.w700, // font-bold
                            color: th.textPrimary,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              DetailRecordIconButton(
                icon: LucideIcons.plus,
                tooltip: t.detail.linkedSourcesAdd,
                onPressed: () => setState(() => _addOpen = !_addOpen),
              ),
            ],
          ),
          if (_addOpen)
            _AddSourceForm(
              t: t,
              options: addable,
              addSource: _addSource,
              onSourceChanged: (value) => setState(() => _addSource = value),
              idController: _addIdController,
              onIdChanged: (value) => setState(() => _addId = value),
              canSubmit:
                  _addId.trim().isNotEmpty &&
                  addable.isNotEmpty &&
                  _busy != 'add',
              onSubmit: _add,
            ),
          const SizedBox(height: 12), // space-y-3
          if (_loading)
            Container(
              height: 64, // h-16
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12), // rounded-xl
                color: th.bgHover,
              ),
            )
          else if (_loadError != null)
            Text(
              t.detail.linkedSourcesLoadError,
              style: TextStyle(fontSize: 12, color: th.textMuted),
            )
          else if (_sources.isEmpty)
            Text(
              t.detail.linkedSourcesEmpty,
              style: TextStyle(fontSize: 12, color: th.textMuted),
            )
          else
            Column(
              children: [
                for (final item in _sources)
                  _LinkedSourceRow(
                    item: item,
                    th: th,
                    t: t,
                    busy: _busy,
                    expanded: _expandedFields[item.source] ?? false,
                    mediaType: widget.mediaType,
                    onToggleFields: () => _toggleFields(item.source),
                    onMakePrimary: () => _makePrimary(item),
                    onRemove: () => _remove(item),
                    onRelink: widget.onOpenRelink,
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

class _AddSourceForm extends StatelessWidget {
  final Translations t;
  final List<_SourceOption> options;
  final String addSource;
  final void Function(String) onSourceChanged;
  final TextEditingController idController;
  final void Function(String) onIdChanged;
  final bool canSubmit;
  final VoidCallback onSubmit;

  const _AddSourceForm({
    required this.t,
    required this.options,
    required this.addSource,
    required this.onSourceChanged,
    required this.idController,
    required this.onIdChanged,
    required this.canSubmit,
    required this.onSubmit,
  });

  @override
  Widget build(BuildContext context) {
    final label = Theme.of(context).textTheme.labelMedium;
    final source = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: Workspace.tight,
      children: [
        Text(t.detail.linkedSourcesSourceLabel, style: label),
        TsundokuSelect<_SourceOption>(
          id: 'linked-source-select',
          options: [
            for (final option in options)
              PopoverOption(value: option, label: option.label),
          ],
          value:
              options.where((o) => o.value == addSource).firstOrNull ??
              (options.isNotEmpty
                  ? options.first
                  : const _SourceOption(value: '', label: '—')),
          onChange: (option) => onSourceChanged(option.value),
          disabled: options.isEmpty, // availableOptions == [] → disabled
          placeholder: options.isEmpty ? '—' : '',
          label: t.detail.linkedSourcesSourceLabel,
        ),
      ],
    );
    final identifier = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: Workspace.tight,
      children: [
        Text(t.detail.linkedSourcesIdLabel, style: label),
        TsundokuTextField(
          controller: idController,
          onChanged: onIdChanged,
          placeholder: t.mediaDetailUi.linkedSourceIdExample,
        ),
      ],
    );
    final submit = FilledButton(
      onPressed: canSubmit ? onSubmit : null,
      child: Text(t.detail.linkedSourcesLink),
    );
    return Padding(
      padding: const EdgeInsets.only(top: Workspace.field),
      child: LayoutBuilder(
        builder: (context, bounds) {
          // In the metadata column the translated labels need their own lines.
          if (bounds.maxWidth <
              36 * MediaQuery.textScalerOf(context).scale(14)) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: Workspace.field,
              children: [source, identifier, submit],
            );
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            spacing: Workspace.related,
            children: [
              Expanded(child: source),
              Expanded(flex: 2, child: identifier),
              submit,
            ],
          );
        },
      ),
    );
  }
}

class _LinkedSourceRow extends StatelessWidget {
  final LinkedSource item;
  final TsundokuTheme th;
  final Translations t;
  final String busy;
  final bool expanded;
  final String mediaType;
  final VoidCallback onToggleFields;
  final VoidCallback onMakePrimary;
  final VoidCallback onRemove;
  final VoidCallback? onRelink;

  const _LinkedSourceRow({
    required this.item,
    required this.th,
    required this.t,
    required this.busy,
    required this.expanded,
    required this.mediaType,
    required this.onToggleFields,
    required this.onMakePrimary,
    required this.onRemove,
    required this.onRelink,
  });

  @override
  Widget build(BuildContext context) {
    final caption =
        item.title ??
        (item.externalId.isNotEmpty ? item.externalId : item.source);
    final hasFields =
        item.providedFields != null && item.providedFields!.isNotEmpty;
    final String? siteUrl = (item.url != null && item.url!.isNotEmpty)
        ? item.url
        : buildSourceUrl(item.source, item.externalId, mediaType: mediaType);

    final fieldCount = item.providedFields?.length ?? 0;
    final fieldsLabel = t.detail.linkedSourcesFieldsCount(count: fieldCount);
    final label = Text(
      item.source,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: Theme.of(context).textTheme.titleSmall,
    );
    final summary = Row(
      children: [
        Expanded(child: label),
        if (hasFields)
          SizedBox(
            width: 6 * MediaQuery.textScalerOf(context).scale(14),
            child: Semantics(
            expanded: expanded,
            child: Tooltip(
              message: fieldsLabel,
              excludeFromSemantics: true,
              child: TextButton.icon(
                onPressed: onToggleFields,
                icon: AnimatedRotation(
                  duration: th.motion(Workspace.settle),
                  curve: Workspace.curve,
                  turns: expanded ? 0.5 : 0,
                  child: const Icon(
                    LucideIcons.chevronDown,
                    size: Workspace.iconSmall,
                  ),
                ),
                label: Text('$fieldCount', semanticsLabel: fieldsLabel),
              ),
            ),
          ))
        else
          Flexible(
            child: siteUrl != null
                ? _SourceLink(text: caption, url: siteUrl, th: th)
                : Text(
                    caption,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(color: th.textMuted),
                  ),
          ),
      ],
    );
    final actions = Wrap(
      spacing: Workspace.related,
      runSpacing: Workspace.related,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (siteUrl != null)
          LinkContextArea(
            url: siteUrl,
            child: DetailRecordIconButton(
              icon: LucideIcons.externalLink,
              tooltip: t.detail.linkedSourcesOpen,
              onPressed: () => platformService.openExternalUrl(siteUrl),
            ),
          ),
        if (siteUrl == null) SizedBox.square(dimension: th.target(context)),
        if (item.isPrimary)
          Tooltip(
            message: t.detail.linkedSourcesPrimarySource,
            child: SizedBox.square(
              dimension: th.target(context),
              child: Icon(
                LucideIcons.crown,
                size: Workspace.iconSmall,
                color: th.warning,
              ),
            ),
          )
        else
          DetailRecordIconButton(
            tooltip: t.detail.linkedSourcesMakePrimary,
            icon: LucideIcons.crown,
            onPressed: busy.isEmpty ? onMakePrimary : null,
          ),
        DetailRecordIconButton(
          tooltip: t.detail.linkedSourcesRelink,
          icon: LucideIcons.pencil,
          onPressed: busy.isEmpty ? onRelink : null,
        ),
        if (item.isPrimary)
          SizedBox.square(dimension: th.target(context))
        else
          SizedBox.square(
            dimension: th.target(context),
            child: IconButton(
              tooltip: t.detail.linkedSourcesRemove,
              icon: Icon(
                LucideIcons.trash2,
                size: Workspace.iconSmall,
                color: busy.isEmpty ? th.dangerText : null,
              ),
              onPressed: busy.isEmpty ? onRemove : null,
            ),
          ),
      ],
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Workspace.tight),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LayoutBuilder(
            builder: (context, bounds) {
              final actionWidth =
                  4 * th.target(context) + 3 * Workspace.related;
              if (bounds.maxWidth <
                  actionWidth +
                      18 * MediaQuery.textScalerOf(context).scale(14)) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: Workspace.tight,
                  children: [summary, actions],
                );
              }
              return Row(
                spacing: Workspace.related,
                children: [
                  Expanded(child: summary),
                  actions,
                ],
              );
            },
          ),
          if (hasFields)
            AnimatedSize(
              duration: TsundokuTheme.of(context).motion(Workspace.settle),
              curve: Curves.easeOutCubic,
              alignment: Alignment.topCenter,
              child: AnimatedOpacity(
                duration: TsundokuTheme.of(context).motion(Workspace.settle),
                curve: Curves.easeOutCubic,
                opacity: expanded ? 1.0 : 0.0,
                child: expanded
                    ? Padding(
                        padding: const EdgeInsets.only(top: 8), // pt-2
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Text(
                                  '${item.source}:',
                                  style: TextStyle(
                                    fontSize: 12, // text-xs
                                    color: th.textMuted, // text-muted
                                  ),
                                ),
                                const SizedBox(width: 8), // gap-2
                                if (siteUrl != null)
                                  Flexible(
                                    child: _SourceLink(
                                      text: caption,
                                      url: siteUrl,
                                      th: th,
                                    ),
                                  )
                                else
                                  Flexible(
                                    child: Text(
                                      caption,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: th.textMuted,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(
                              height: Workspace.related,
                            ), // space-y-1.5
                            Wrap(
                              spacing: 4, // gap-1
                              runSpacing: 4,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Padding(
                                  padding: const EdgeInsets.only(
                                    right: 4,
                                  ), // mr-1
                                  child: Text(
                                    t.detail.linkedSourcesTakenLabel,
                                    style: TextStyle(
                                      fontSize: 11, // text-[11px]
                                      color: TsundokuTheme.of(context)
                                          .textMuted,
                                    ),
                                  ),
                                ),
                                for (final field in item.providedFields!)
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 2,
                                    ), // px-1.5 py-0.5
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(
                                        4,
                                      ), // rounded
                                      border: Border.all(
                                        color: TsundokuTheme.of(context)
                                            .bgHover,
                                      ),
                                      color: TsundokuTheme.of(context).bgHover,
                                    ),
                                    child: Text(
                                      field,
                                      style: TextStyle(
                                        fontSize: 10, // text-[10px]
                                        color: TsundokuTheme.of(context)
                                            .textPrimary,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      )
                    : const SizedBox.shrink(),
              ),
            ),
        ],
      ),
    );
  }
}

class _SourceLink extends StatelessWidget {
  final String text;
  final String url;
  final TsundokuTheme th;

  const _SourceLink({required this.text, required this.url, required this.th});

  @override
  Widget build(BuildContext context) {
    return LinkContextArea(
      url: url,
      child: InkWell(
        onTap: () => platformService.openExternalUrl(url),
        child: Text(
          text,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 12, // text-xs
            fontWeight: FontWeight.w500, // font-medium
            color: th.accentSoft,
          ),
        ),
      ),
    );
  }
}
