import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../shared/i18n/index.dart';
import '../../../shared/theme/tsundoku_tokens.dart';
import '../../../shared/ui/popover_menu.dart';
import '../../../shared/ui/segmented_control.dart';
import '../../../shared/ui/selection_tile.dart';
import '../../../shared/ui/tsundoku_image.dart';
import '../../../shared/utils/ui_settings.dart';
import '../settings_layout.dart';
import 'appearance_controls.dart';
import 'cover_blur_sources_setting.dart';

class AppearanceTab extends ConsumerWidget {
  const AppearanceTab({super.key, this.embedded = false});

  final bool embedded;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(tProvider);
    final text = Theme.of(context).textTheme;
    final theme = TsundokuTheme.of(context);
    final appIcon = ref.watch(uiSettingsProvider.select((s) => s.appIcon));
    final quotesNotesSideBySide = ref.watch(
      uiSettingsProvider.select((s) => s.quotesNotesSideBySide),
    );
    final currentLocale = ref.watch(i18nProvider);
    final isAndroid = Theme.of(context).platform == TargetPlatform.android;

    return SettingsTabLayout(
      embedded: embedded,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (embedded) ...[
            const AppearanceControls(),
            const Divider(height: Workspace.section),
          ] else ...[
            // Title & Description
            Text(t.settingsModal.appearance.title, style: text.titleMedium),
            const SizedBox(height: Workspace.tight),
            Text(
              t.settingsModal.appearance.description,
              style: text.bodySmall?.copyWith(color: theme.textMuted),
            ),
            const SizedBox(height: Workspace.group),
          ],
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                t.settingsModal.appearance.languageTitle,
                style: text.titleSmall,
              ),
              const SizedBox(height: Workspace.tight),
              Text(
                t.settingsModal.appearance.languageDescription,
                style: text.bodySmall?.copyWith(color: theme.textMuted),
              ),
              const SizedBox(height: Workspace.inset),
              TsundokuSegmentedControl<Locale>(
                value: currentLocale,
                adaptive: true,
                animateSelection: false,
                itemHeight: theme.target(context),
                options: [
                  for (final (locale, label) in [
                    (Locale.ru, t.settingsModal.appearance.russianLanguageName),
                    (Locale.en, t.settingsModal.appearance.englishLanguageName),
                  ])
                    SegmentedOption(
                      value: locale,
                      label: label,
                      icon: currentLocale == locale
                          ? LucideIcons.check
                          : LucideIcons.globe,
                    ),
                ],
                onChanged: ref.read(i18nProvider.notifier).setLocale,
              ),
            ],
          ),
          const SizedBox(height: Workspace.inset),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                isAndroid
                    ? t.iconFlow.desktopIconTitle
                    : t.settingsModal.appearance.appIconTitle,
                style: text.titleSmall,
              ),
              const SizedBox(height: Workspace.tight),
              Text(
                isAndroid
                    ? t.iconFlow.desktopIconDescription
                    : t.settingsModal.appearance.appIconDescription,
                style: text.bodySmall?.copyWith(color: theme.textMuted),
              ),
              const SizedBox(height: Workspace.inset),
              SelectionTileGroup(
                children: [
                  SelectionTile(
                    leading: _icon('default', theme),
                    title: t.settingsModal.appearance.iconDefaultTitle,
                    description:
                        t.settingsModal.appearance.iconDefaultDescription,
                    selected: appIcon == 'default',
                    onTap: () => ref
                        .read(uiSettingsProvider.notifier)
                        .setAppIcon('default'),
                  ),
                  SelectionTile(
                    leading: _icon('alt', theme),
                    title: t.settingsModal.appearance.iconAltTitle,
                    description: t.settingsModal.appearance.iconAltDescription,
                    selected: appIcon == 'alt',
                    onTap: () =>
                        ref.read(uiSettingsProvider.notifier).setAppIcon('alt'),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: Workspace.inset),
          const CoverBlurSourcesSetting(),
          const SizedBox(height: Workspace.inset),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: theme.gap,
            children: [
              Text(
                t.settingsModal.appearance.quotesNotesTitle,
                style: text.titleSmall,
              ),
              TsundokuSelect<bool>(
                id: 'quotes-notes-layout',
                label: t.settingsModal.appearance.quotesNotesTitle,
                value: quotesNotesSideBySide,
                options: [
                  PopoverOption(
                    value: false,
                    label: t.settingsModal.appearance.quotesNotesStacked,
                  ),
                  PopoverOption(
                    value: true,
                    label: t.settingsModal.appearance.quotesNotesSideBySide,
                  ),
                ],
                onChange: ref
                    .read(uiSettingsProvider.notifier)
                    .setQuotesNotesSideBySide,
              ),
            ],
          ),
          if (!embedded) ...[
            const Divider(height: Workspace.section),
            const AppearanceControls(embedded: false),
          ],
        ],
      ),
    );
  }

  Widget _icon(String iconId, TsundokuTheme theme) => ClipRRect(
    borderRadius: BorderRadius.circular(Workspace.radius),
    child: Image.asset(
      iconId == 'default'
          ? 'assets/images/default.png'
          : 'assets/images/alt.png',
      excludeFromSemantics: true,
      width: Workspace.touch,
      height: Workspace.touch,
      fit: BoxFit.cover,
      errorBuilder: (_, _, _) => TsundokuImage(
        imageUrl: iconId == 'default'
            ? '/icons/default.png'
            : '/icons/alt.png',
        width: Workspace.touch,
        height: Workspace.touch,
        fit: BoxFit.cover,
        errorWidget: Icon(
          iconId == 'default'
              ? LucideIcons.box
              : LucideIcons.sparkles,
          color: theme.roles.link,
        ),
      ),
    ),
  );
}
