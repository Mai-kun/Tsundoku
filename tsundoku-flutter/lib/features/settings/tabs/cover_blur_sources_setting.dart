import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../shared/api/api.dart';
import '../../../shared/api/media_presentation.dart';
import '../../../shared/api/server_connections.dart';
import '../../../shared/i18n/index.dart';
import '../../../shared/theme/tsundoku_tokens.dart';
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
      final names = {
        'hentailib': 'HentaiLib',
        'mangalib': 'MangaLib',
        'slashlib': 'SlashLib',
        'animelib': 'AnimeLib',
        'ranobelib': 'RanobeLib',
        'anilist': 'AniList',
        'steam': 'Steam',
        'offline': t.settingsModal.search.offlineDatabase,
        for (final source in sources)
          if (!source.id.startsWith('offline:')) source.id: source.name,
      };
      final options = [
        for (final entry in names.entries) entry,
        for (final id in selected)
          if (!names.containsKey(id)) MapEntry(id, id),
      ]..sort((a, b) => a.value.toLowerCase().compareTo(b.value.toLowerCase()));
      final draft = {...selected};
      setState(() => _busy = false);
      final next = await showDialog<Set<String>>(
        context: context,
        builder: (context) => StatefulBuilder(
          builder: (context, update) => AlertDialog(
            title: Text(t.settingsModal.appearance.blurredCoverSources),
            content: SizedBox(
              width: 420,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final source in options)
                      CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(source.value),
                        value: draft.contains(source.key),
                        onChanged: (checked) => update(() {
                          if (checked == true) {
                            draft.add(source.key);
                          } else {
                            draft.remove(source.key);
                          }
                        }),
                      ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text(t.common.cancel),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, draft),
                child: Text(t.common.save),
              ),
            ],
          ),
        ),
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
