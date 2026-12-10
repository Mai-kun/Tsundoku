import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../shared/api/api.dart';
import '../../../shared/api/media_presentation.dart';
import '../../../shared/api/server_connections.dart';
import '../../../shared/i18n/index.dart';
import '../../../shared/theme/tsundoku_tokens.dart';
import '../../../shared/types/dtos.dart';
import '../../../shared/ui/button.dart';
import '../../../shared/ui/toast.dart';
import '../settings_layout.dart';

class CoverBlurSourcesSetting extends ConsumerStatefulWidget {
  const CoverBlurSourcesSetting({super.key});

  @override
  ConsumerState<CoverBlurSourcesSetting> createState() =>
      _CoverBlurSourcesSettingState();
}

class _CoverBlurSourcesSettingState
    extends ConsumerState<CoverBlurSourcesSetting> {
  bool _busy = false;

  Future<void> _editSources(Translations t) async {
    final api = ref.read(apiClientProvider);
    final epoch = ref.read(serverSessionEpochProvider);
    bool current() =>
        mounted &&
        identical(api, ref.read(apiClientProvider)) &&
        epoch == ref.read(serverSessionEpochProvider);
    setState(() => _busy = true);
    try {
      final selected = (await api.getBlurredCoverSources()).toSet();
      final sources = await api.getSources();
      if (!mounted || !current()) return;
      setState(() => _busy = false);
      final next = await showDialog<Set<String>>(
        context: context,
        builder: (context) =>
            _CoverBlurSourcesDialog(t: t, sources: sources, selected: selected),
      );
      if (!current() ||
          next == null ||
          next.length == selected.length && next.containsAll(selected)) {
        return;
      }
      setState(() => _busy = true);
      await ref
          .read(mediaPresentationRevisionProvider.notifier)
          .setBlurredCoverSources(next);
    } catch (error) {
      if (current()) {
        showToast(
          ref,
          ToastOptions(
            title: t.toast.actionFailed,
            description: error is CoverBlurUnavailable
                ? t.errors.coverBlurUnavailable
                : errorMessage(error, t.locale),
            type: ToastType.error,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(tProvider);
    final theme = TsundokuTheme.of(context);
    return SettingsCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 8,
        children: [
          Text(
            t.settingsModal.appearance.blurredCoverSources,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: theme.textPrimary,
            ),
          ),
          Text(
            t.settingsModal.appearance.blurredCoverSourcesDescription,
            style: TextStyle(fontSize: 12, color: theme.textMuted),
          ),
          TsundokuButton(
            size: ButtonSize.sm,
            loading: _busy,
            onPressed: () => _editSources(t),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 6,
              children: [
                const Icon(LucideIcons.eyeOff, size: 14),
                Text(t.settingsModal.appearance.editBlurredCoverSources),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CoverBlurSourcesDialog extends StatefulWidget {
  const _CoverBlurSourcesDialog({
    required this.t,
    required this.sources,
    required this.selected,
  });

  final Translations t;
  final List<SourceInfo> sources;
  final Set<String> selected;

  @override
  State<_CoverBlurSourcesDialog> createState() =>
      _CoverBlurSourcesDialogState();
}

class _CoverBlurSourcesDialogState extends State<_CoverBlurSourcesDialog> {
  static const _libSources = {
    'animelib': 'AnimeLib',
    'hentailib': 'HentaiLib',
    'mangalib': 'MangaLib',
    'ranobelib': 'RanobeLib',
    'slashlib': 'SlashLib',
  };
  static const _adultSources = {'hentailib', 'slashlib'};
  static const _animeMangaTypes = {'anime', 'manga'};
  static const _shortNames = {
    'rawg': 'RAWG',
    'tmdb': 'TMDb',
    'kinopoisk': 'Kinopoisk',
  };
  static const _gap = 8.0;
  static const _padding = EdgeInsets.symmetric(horizontal: 20);

  late final List<({String label, Map<String, String> sources})> _groups;
  late final Set<String> _draft;
  late final Set<String> _hiddenSelections;

  @override
  void initState() {
    super.initState();
    final copy = widget.t.settingsModal.appearance.coverBlurPicker;
    final animeManga = {'anilist': 'AniList'};
    final otherMedia = {'steam': 'Steam'};
    for (final source in widget.sources) {
      final id = source.id;
      if (_libSources.containsKey(id) ||
          animeManga.containsKey(id) ||
          otherMedia.containsKey(id) ||
          id == 'sociallib' ||
          id == 'offline' ||
          id.startsWith('offline:')) {
        continue;
      }
      final types = source.mediaTypes;
      final group =
          types.any(_animeMangaTypes.contains) &&
              types.every(
                (type) => type == 'book' || _animeMangaTypes.contains(type),
              )
          ? animeManga
          : otherMedia;
      group[id] = _shortNames[id] ?? source.name;
    }

    _groups = [
      (label: copy.libPlatforms, sources: _libSources),
      (label: copy.animeManga, sources: animeManga),
      (label: copy.otherMedia, sources: otherMedia),
    ];
    final visible = _groups.expand((group) => group.sources.keys).toSet();
    _draft = widget.selected.intersection(visible);
    // Saving visible choices preserves defaults for providers omitted here.
    _hiddenSelections = widget.selected.difference(visible);
  }

  void _toggle(String id) => setState(() {
    if (!_draft.remove(id)) _draft.add(id);
  });

  @override
  Widget build(BuildContext context) {
    final t = widget.t;
    final appearance = t.settingsModal.appearance;
    final copy = appearance.coverBlurPicker;
    final theme = TsundokuTheme.of(context);
    return Dialog(
      backgroundColor: theme.bgSurface,
      surfaceTintColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      constraints: const BoxConstraints(maxWidth: 520),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: theme.borderSubtle),
      ),
      child: SizedBox(
        key: const ValueKey('cover-blur-source-picker'),
        width: 520,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: _padding.add(const EdgeInsets.only(top: 16, bottom: 8)),
              child: Row(
                spacing: 10,
                children: [
                  Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: theme.accent.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(
                      LucideIcons.eyeOff,
                      size: 16,
                      color: theme.accent,
                    ),
                  ),
                  Expanded(
                    child: Text(
                      appearance.blurredCoverSources,
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w600,
                        color: theme.textPrimary,
                      ),
                    ),
                  ),
                  Tooltip(
                    message: t.common.close,
                    child: TsundokuButton(
                      size: ButtonSize.sm,
                      variant: ButtonVariant.ghost,
                      iconOnly: true,
                      onPressed: () => Navigator.pop(context),
                      child: const Icon(LucideIcons.x, size: 16),
                    ),
                  ),
                ],
              ),
            ),
            Flexible(
              child: SingleChildScrollView(
                padding: _padding.add(const EdgeInsets.only(bottom: 16)),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 12,
                  children: [
                    Text(
                      appearance.blurredCoverSourcesDescription,
                      style: TextStyle(fontSize: 12, color: theme.textMuted),
                    ),
                    Wrap(
                      spacing: _gap,
                      runSpacing: _gap,
                      children: [
                        TsundokuButton(
                          size: ButtonSize.sm,
                          variant: ButtonVariant.outline,
                          onPressed: () =>
                              setState(() => _draft.addAll(_adultSources)),
                          child: Text(copy.selectAdult),
                        ),
                        if (_draft.isNotEmpty)
                          TsundokuButton(
                            size: ButtonSize.sm,
                            variant: ButtonVariant.ghost,
                            onPressed: () => setState(_draft.clear),
                            child: Text(copy.clearAll),
                          ),
                      ],
                    ),
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final width = constraints.maxWidth;
                        final columns = width >= 420
                            ? 3
                            : (width >= 236 ? 2 : 1);
                        final tileWidth =
                            (width - _gap * (columns - 1)) / columns;
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          spacing: 12,
                          children: [
                            for (final group in _groups)
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                spacing: 6,
                                children: [
                                  Text(
                                    group.label,
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: theme.textMuted,
                                    ),
                                  ),
                                  Wrap(
                                    spacing: _gap,
                                    runSpacing: _gap,
                                    children: [
                                      for (final source
                                          in group.sources.entries)
                                        SizedBox(
                                          width: tileWidth,
                                          height: 40,
                                          child: _CoverSourceTile(
                                            key: ValueKey(
                                              'cover-blur-source-${source.key}',
                                            ),
                                            label: source.value,
                                            selected: _draft.contains(
                                              source.key,
                                            ),
                                            onTap: () => _toggle(source.key),
                                          ),
                                        ),
                                    ],
                                  ),
                                ],
                              ),
                          ],
                        );
                      },
                    ),
                  ],
                ),
              ),
            ),
            Divider(height: 1, color: theme.borderSubtle),
            Padding(
              padding: _padding.add(const EdgeInsets.symmetric(vertical: 12)),
              child: Row(
                spacing: _gap,
                children: [
                  Expanded(
                    child: Text(
                      copy.selectedCount(count: _draft.length),
                      style: TextStyle(
                        fontSize: 12,
                        color: theme.textMuted,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                  TsundokuButton(
                    size: ButtonSize.sm,
                    variant: ButtonVariant.ghost,
                    onPressed: () => Navigator.pop(context),
                    child: Text(t.common.cancel),
                  ),
                  TsundokuButton(
                    size: ButtonSize.sm,
                    variant: ButtonVariant.primary,
                    onPressed: () => Navigator.pop(context, {
                      ..._hiddenSelections,
                      ..._draft,
                    }),
                    child: Text(t.common.save),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CoverSourceTile extends StatelessWidget {
  const _CoverSourceTile({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = TsundokuTheme.of(context);
    return Semantics(
      checked: selected,
      child: Material(
        color: selected
            ? theme.accent.withValues(alpha: 0.09)
            : theme.bgElevated,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
          side: BorderSide(
            color: selected
                ? theme.accent.withValues(alpha: 0.56)
                : theme.borderSubtle,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          hoverColor: theme.accent.withValues(alpha: 0.08),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Row(
              spacing: 6,
              children: [
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: theme.textPrimary,
                    ),
                  ),
                ),
                SizedBox(
                  width: 14,
                  child: selected
                      ? Icon(LucideIcons.check, size: 14, color: theme.accent)
                      : null,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
