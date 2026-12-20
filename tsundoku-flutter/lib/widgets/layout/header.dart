library;

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../shared/api/jobs_client.dart';
import '../../shared/api/network_activity.dart';
import '../../shared/api/offline_mode.dart';
import '../../shared/i18n/index.dart';
import '../../shared/theme/tsundoku_theme.dart';
import '../../shared/theme/tsundoku_tokens.dart';
import '../../shared/ui/button.dart';
import '../../shared/ui/popover_menu.dart';
import 'activity_dropdown.dart';

class Header extends ConsumerWidget {
  final String title;
  final VoidCallback onSearch;
  final VoidCallback? onBack;
  final VoidCallback? onForward;
  final VoidCallback? onExitClick;
  final bool showSearchShortcut;

  const Header({
    super.key,
    required this.title,
    required this.onSearch,
    this.onBack,
    this.onForward,
    this.onExitClick,
    this.showSearchShortcut = true,
  });

  static Widget _activityFade(Widget child, Animation<double> animation) =>
      FadeTransition(opacity: animation, child: child);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(tProvider);
    final th = TsundokuTheme.of(context);
    final locale = ref.watch(i18nProvider);
    final isOffline = ref.watch(offlineModeProvider).isOffline;
    final isUpdating =
        ref.watch(networkActivityLoadingProvider) ||
        ref.watch(jobsClientProvider.select((s) => s.jobs.any(isActiveJob)));

    final localeOptions = <PopoverOption<Locale>>[
      for (final l in Locale.values)
        PopoverOption(value: l, label: l.wire.toUpperCase()),
    ];

    final vpWidth = MediaQuery.sizeOf(context).width;
    final padH = vpWidth >= 1024
        ? 32.0
        : (vpWidth >= 640
              ? 24.0
              : vpWidth < 400
              ? 8.0
              : 16.0);

    return Padding(
      padding: EdgeInsets.symmetric(horizontal: padH),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          final scaled = MediaQuery.textScalerOf(context).scale(12) > 16;
          final compact = width < 440 || scaled;
          // Keep the search centered and reserve space for the title.
          final showHistory =
              vpWidth >= 1024 &&
              width >= 720 &&
              (onBack != null || onForward != null);
          // Allow space on both sides for the title and trailing buttons.
          final searchWidth = (width - 448 - 46 - (isOffline ? 128 : 0))
              .clamp(0.0, vpWidth >= 1024 ? 512.0 : 448.0)
              .toDouble();
          final centered = !scaled && searchWidth >= 224;
          final trailing = Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 180),
                switchInCurve: Curves.easeOutCubic,
                switchOutCurve: Curves.easeInCubic,
                // Leave transition keys to AnimatedSwitcher so each fade is unique.
                transitionBuilder: _activityFade,
                child: isUpdating
                    ? Tooltip(
                        key: const ValueKey('updating'),
                        message: t.header.updatingData,
                        child: SizedBox(
                          width: compact ? 22 : 36,
                          height: 36,
                          child: Center(
                            child: SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: th.accentSoft,
                              ),
                            ),
                          ),
                        ),
                      )
                    : const SizedBox.shrink(key: ValueKey('idle')),
              ),
              SizedBox(width: compact ? 4 : 10),
              TsundokuPopoverMenu<Locale>(
                id: 'language-select',
                options: localeOptions,
                selected: locale,
                onSelect: (next) {
                  unawaited(ref.read(i18nProvider.notifier).setLocale(next));
                },
                label: t.header.language,
                placement: PopoverPlacement.bottomEnd,
                trigger: (context, ctx) => compact
                    ? Tooltip(
                        message: t.header.language,
                        child: SizedBox.square(
                          dimension: 36,
                          child: Icon(
                            LucideIcons.languages,
                            size: 15,
                            color: th.textPrimary,
                          ),
                        ),
                      )
                    : _LanguageTrigger(
                        code: locale.wire.toUpperCase(),
                        isOpen: ctx.isOpen,
                        th: th,
                      ),
              ),
              if (onExitClick != null) ...[
                SizedBox(width: compact ? 4 : 10),
                Tooltip(
                  message: t.header.exit,
                  child: TsundokuButton(
                    variant: ButtonVariant.secondary,
                    size: ButtonSize.icon,
                    iconOnly: true,
                    onPressed: onExitClick,
                    child: Icon(
                      LucideIcons.power,
                      size: 16,
                      color: th.textMuted,
                    ),
                  ),
                ),
              ],
            ],
          );
          final heading = Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Text(
              title,
              semanticsLabel: title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                letterSpacing: -0.4,
                color: th.textPrimary,
              ),
            ),
          );
          return Row(
            children: [
              Expanded(
                child: showHistory
                    ? Row(
                        children: [
                          IconButton(
                            tooltip: t.arrowsFlow.back,
                            icon: const Icon(LucideIcons.arrowLeft, size: 18),
                            color: th.textPrimary,
                            disabledColor: th.textMuted.withValues(alpha: 0.5),
                            visualDensity: VisualDensity.compact,
                            onPressed: onBack,
                          ),
                          IconButton(
                            tooltip: t.arrowsFlow.forward,
                            icon: const Icon(LucideIcons.arrowRight, size: 18),
                            color: th.textPrimary,
                            disabledColor: th.textMuted.withValues(alpha: 0.5),
                            visualDensity: VisualDensity.compact,
                            onPressed: onForward,
                          ),
                          const SizedBox(width: 8),
                          Expanded(child: heading),
                        ],
                      )
                    : heading,
              ),
              _CenteredSearch(
                t: t,
                th: th,
                isOffline: isOffline,
                onSearch: onSearch,
                showSearchShortcut: showSearchShortcut,
                searchWidth: centered ? searchWidth : null,
                compact: compact,
              ),
              if (centered)
                Expanded(
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: trailing,
                  ),
                )
              else
                trailing,
            ],
          );
        },
      ),
    );
  }
}

class _CenteredSearch extends ConsumerWidget {
  final Translations t;
  final TsundokuTheme th;
  final bool isOffline;
  final VoidCallback onSearch;
  final bool showSearchShortcut;
  final double? searchWidth;
  final bool compact;

  const _CenteredSearch({
    required this.t,
    required this.th,
    required this.isOffline,
    required this.onSearch,
    required this.showSearchShortcut,
    required this.searchWidth,
    required this.compact,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final searchTooltip = showSearchShortcut
        ? t.header.searchTooltip
        : t.header.searchButton;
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
                  horizontal: 10,
                  vertical: 4,
                ), // px-2.5 py-1
                decoration: BoxDecoration(
                  color: const Color(0x26F59E0B), // bg-amber-500/15
                  borderRadius: BorderRadius.circular(8), // rounded-lg
                  border: Border.all(
                    color: const Color(0x4DF59E0B),
                  ), // border-amber-500/30
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      LucideIcons.cloudOff, // CloudOff size={15}
                      size: 15,
                      color: Color(0xFFFBBF24), // text-amber-400
                    ),
                    if (!compact) ...[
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
                  ],
                ),
              ),
            ),
          ),
        Builder(
          builder: (context) {
            if (searchWidth == null) {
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
            return Tooltip(
              message: searchTooltip,
              child: SizedBox(
                width: searchWidth,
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
                      if (showSearchShortcut)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ), // px-1.5 py-0.5
                          decoration: BoxDecoration(
                            color: th.bgCanvas, // bg-canvas
                            borderRadius: BorderRadius.circular(4), // rounded
                            border: Border.all(
                              color: Colors.white.withAlpha(20),
                            ), // white/[0.08]
                          ),
                          child: Text(
                            t.common.searchShortcut,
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
          color: _hovered
              ? th.bgHover
              : widget.isOpen
              ? TsundokuPalette.subtleSurface
              : Colors.transparent,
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
                color: _hovered || widget.isOpen
                    ? th.textPrimary
                    : th.textMuted,
              ),
            ),
            const SizedBox(width: 10),
          ],
        ),
      ),
    );
  }
}
