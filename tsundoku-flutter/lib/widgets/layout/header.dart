/// 1:1 port of `mediatracker-ui/src/widgets/layout/Header.svelte`.
///
/// Шапка: фиксированный заголовок (w-56 truncate), строго центрированный
/// поиск (Button secondary w-[28rem]/sm:w-[32rem] + kbd Ctrl K) с офлайн-
/// бейджем и ActivityDropdown справа от поиска; правый кластер — спиннер
/// обновления (networkActivity || activeJobs), селектор языка (PopoverMenu,
/// bottom-end), Power-кнопка.
///
/// Absolute-центрирование через Stack; hover-border accent-line и focus-ring
/// — стили Tailwind-классов, покрываются базовым secondary-вариантом Button.
library;

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../shared/api/jobs_client.dart';
import '../../shared/api/network_activity.dart';
import '../../shared/api/offline_mode.dart';
import '../../shared/i18n/index.dart';
import '../../shared/theme/tsundoku_tokens.dart';
import '../../shared/ui/button.dart';
import '../../shared/ui/popover_menu.dart';
import 'activity_dropdown.dart';

class Header extends ConsumerWidget {
  final String title;
  final VoidCallback onSearch;
  final VoidCallback? onExitClick;
  final bool showSearchShortcut;

  const Header({
    super.key,
    required this.title,
    required this.onSearch,
    this.onExitClick,
    this.showSearchShortcut = true,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(tProvider);
    final th = TsundokuTheme.of(context);
    final locale = ref.watch(i18nProvider);
    final isOffline = ref.watch(offlineModeProvider).isOffline;
    final isUpdating = ref.watch(networkActivityLoadingProvider) ||
        ref.watch(jobsClientProvider).jobs.where(isActiveJob).isNotEmpty;

    final localeOptions = <PopoverOption<Locale>>[
      for (final l in Locale.values)
        PopoverOption(value: l, label: l.wire.toUpperCase()),
    ];

    final vpWidth = MediaQuery.sizeOf(context).width;
    final padH = vpWidth >= 1024 ? 32.0 : (vpWidth >= 640 ? 24.0 : 16.0); // px-4 sm:px-6 lg:px-8

    return Padding(
      padding: EdgeInsets.symmetric(horizontal: padH),
      child: SizedBox(
        height: double.infinity,
        child: Stack(
          alignment: Alignment.center,
          children: [
          Row(
            children: [
              // Заголовок: w-56 min-w-0 shrink-0 truncate.
              SizedBox(
                width: 224, // w-56
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis, // truncate
                  style: TextStyle(
                    fontSize: 16, // text-base
                    fontWeight: FontWeight.w600, // font-semibold
                    letterSpacing: -0.4, // tracking-tight @ 16px
                    color: th.textPrimary, // text-ink
                  ),
                ),
              ),
              const Spacer(),
              // Правый кластер: [спиннер] -> [язык] -> [power].
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 180),
                    switchInCurve: Curves.easeOutCubic,
                    switchOutCurve: Curves.easeInCubic,
                    child: isUpdating
                        ? Tooltip(
                            key: const ValueKey('updating'),
                            message: t.header.updatingData,
                            child: const SizedBox(
                              width: 36, // size-9
                              height: 36,
                              child: Center(
                                child: SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Color(0xFF818CF8),
                                  ),
                                ),
                              ),
                            ),
                          )
                        : const SizedBox.shrink(key: ValueKey('idle')),
                  ),
                  const SizedBox(width: 10), // gap-2.5
                  TsundokuPopoverMenu<Locale>(
                    id: 'language-select',
                    options: localeOptions,
                    selected: locale,
                    onSelect: (next) {
                      unawaited(
                          ref.read(i18nProvider.notifier).setLocale(next));
                    },
                    label: t.header.language,
                    placement: PopoverPlacement.bottomEnd,
                    trigger: (context, ctx) => _LanguageTrigger(
                      code: locale.wire.toUpperCase(),
                      isOpen: ctx.isOpen,
                      th: th,
                    ),
                  ),
                  if (onExitClick != null) ...[
                    const SizedBox(width: 10), // gap-2.5
                    Tooltip(
                      message: t.header.exit,
                      child: TsundokuButton(
                        variant: ButtonVariant.secondary,
                        size: ButtonSize.icon,
                        iconOnly: true,
                        onPressed: onExitClick,
                        child: Icon(
                          LucideIcons.power, // Power size={16}
                          size: 16,
                          color: th.textMuted,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),

          // Строго центрированный поиск (absolute left-1/2 -translate-x-1/2).
          _CenteredSearch(
            t: t,
            th: th,
            isOffline: isOffline,
            onSearch: onSearch,
            showSearchShortcut: showSearchShortcut,
          ),
        ],
      ),
    ),
  );
}
}

/// Центральный поиск: офлайн-бейдж + Button secondary 28rem/32rem + kbd
/// Ctrl K; ActivityDropdown прижат справа (absolute left-full ml-2.5).
class _CenteredSearch extends ConsumerWidget {
  final Translations t;
  final TsundokuTheme th;
  final bool isOffline;
  final VoidCallback onSearch;
  final bool showSearchShortcut;

  const _CenteredSearch({
    required this.t,
    required this.th,
    required this.isOffline,
    required this.onSearch,
    required this.showSearchShortcut,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final searchTooltip =
        showSearchShortcut ? t.header.searchTooltip : t.header.searchButton;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (isOffline)
          Padding(
            padding: const EdgeInsets.only(right: 10), // mr-2.5
            child: Tooltip(
              message: t.header.offlineBadgeTooltip,
              child: Container(
                padding: const EdgeInsets.symmetric(
                    horizontal: 10, vertical: 4), // px-2.5 py-1
                decoration: BoxDecoration(
                  color: const Color(0x26F59E0B), // bg-amber-500/15
                  borderRadius: BorderRadius.circular(8), // rounded-lg
                  border: Border.all(
                      color: const Color(0x4DF59E0B)), // border-amber-500/30
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      LucideIcons.cloudOff, // CloudOff size={15}
                      size: 15,
                      color: Color(0xFFFBBF24), // text-amber-400
                    ),
                    const SizedBox(width: 6), // gap-1.5
                    Text(
                      t.header.offlineBadgeText,
                      style: const TextStyle(
                        fontSize: 11, // text-[11px]
                        fontWeight: FontWeight.w600, // font-semibold
                        color: Color(0xFFFBBF24), // text-amber-400
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        // Кнопка поиска: hidden sm:flex w-[28rem] sm:w-[32rem]; на <640 — icon-only.
        Builder(
          builder: (context) {
            final compact = MediaQuery.sizeOf(context).width < 640; // sm:
            if (compact) {
              return Tooltip(
                message: searchTooltip,
                child: TsundokuButton(
                  variant: ButtonVariant.secondary,
                  size: ButtonSize.icon,
                  iconOnly: true,
                  onPressed: onSearch,
                  child: Icon(
                    LucideIcons.search, // Search size={17}
                    size: 17,
                    color: th.textMuted,
                  ),
                ),
              );
            }
            final width = MediaQuery.sizeOf(context).width >= 1024
                ? 512.0 // sm:w-[32rem] (lg ≥1024)
                : 448.0; // w-[28rem]
            return Tooltip(
              message: searchTooltip,
              child: SizedBox(
                width: width,
                child: TsundokuButton(
                  variant: ButtonVariant.secondary,
                  size: ButtonSize.md,
                  onPressed: onSearch,
                  child: Row(
                    children: [
                      Icon(
                        LucideIcons.search, // Search size={16}
                        size: 16,
                        color: th.textMuted, // text-muted
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: Text(
                            t.header.searchButton,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis, // truncate
                            style: const TextStyle(
                              color: Color(0xFFA1A1AA), // text-zinc-400
                              fontWeight: FontWeight.w400, // font-normal
                              fontSize: 14,
                            ),
                          ),
                        ),
                      ),
                      if (showSearchShortcut) Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 2), // px-1.5 py-0.5
                        decoration: BoxDecoration(
                          color: th.bgCanvas, // bg-canvas
                          borderRadius: BorderRadius.circular(4), // rounded
                          border: Border.all(
                              color: Colors.white.withAlpha(20)), // white/[0.08]
                        ),
                        child: Text(
                          'Ctrl K',
                          style: TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 10, // text-[10px]
                            fontWeight: FontWeight.w500, // font-medium
                            color: th.textMuted, // text-muted
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
        // ActivityDropdown справа от поиска (absolute left-full ml-2.5).
        Padding(
          padding: const EdgeInsets.only(left: 10), // ml-2.5
          child: const ActivityDropdown(),
        ),
      ],
    );
  }
}

class _LanguageTrigger extends StatefulWidget {
  final String code;
  final bool isOpen;
  final TsundokuTheme th;

  const _LanguageTrigger({
    required this.code,
    required this.isOpen,
    required this.th,
  });

  @override
  State<_LanguageTrigger> createState() => _LanguageTriggerState();
}

class _LanguageTriggerState extends State<_LanguageTrigger> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final th = widget.th;
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        curve: Curves.easeOutCubic,
        width: 88, // w-[88px]
        height: 40, // Button h-10 (md)
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(8),
          color: _hovered || widget.isOpen ? th.bgHover : Colors.transparent,
        ),
        child: Row(
          children: [
            const SizedBox(width: 10), // px-2.5
            Icon(
              LucideIcons.languages, // Languages size={15}
              size: 15,
              color: _hovered || widget.isOpen ? th.textPrimary : th.textMuted,
            ),
            const Spacer(), // justify-between
            Text(
              widget.code,
              style: const TextStyle(
                fontSize: 12, // text-xs
                fontWeight: FontWeight.w600, // font-semibold
                color: Colors.white,
              ),
            ),
            const Spacer(),
            AnimatedRotation(
              turns: widget.isOpen ? 0.5 : 0.0,
              duration: const Duration(milliseconds: 150),
              curve: Curves.easeOutCubic,
              child: Icon(
                LucideIcons.chevronDown, // ChevronDown size={14}
                size: 14,
                color: _hovered || widget.isOpen ? th.textPrimary : th.textMuted,
              ),
            ),
            const SizedBox(width: 10),
          ],
        ),
      ),
    );
  }
}
