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

  static bool _scaled(BuildContext context) =>
      MediaQuery.textScalerOf(context).scale(12) > 16;

  /// The shell can wrap at large text sizes, leaving only the title and actions.
  static bool hasRoomForHistory(
    BuildContext context,
    double innerWidth, {
    bool allowWrap = true,
  }) =>
      MediaQuery.sizeOf(context).width >= Workspace.desktop &&
      innerWidth >= 720 &&
      !(allowWrap && _scaled(context));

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
    final target = th.target(context);
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: Workspace.margin(vpWidth)),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          final scaled = _scaled(context);
          final compact = width < 440 || scaled;
          // Keep the search centered and reserve space for the title.
          final showHistory =
              (onBack != null || onForward != null) &&
              hasRoomForHistory(
                context,
                width,
                allowWrap: !constraints.hasBoundedHeight,
              );
          // Allow space on both sides for the title and trailing buttons.
          final searchWidth = (width - 448 - 46 - (isOffline ? 128 : 0))
              .clamp(0.0, vpWidth >= Workspace.desktop ? 512.0 : 448.0)
              .toDouble();
          final centered = !scaled && searchWidth >= 224;
          final trailing = Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedSwitcher(
                duration: th.motion(Workspace.settle),
                switchInCurve: Curves.easeOutCubic,
                switchOutCurve: Curves.easeInCubic,
                // Leave transition keys to AnimatedSwitcher so each fade is unique.
                transitionBuilder: _activityFade,
                child: isUpdating
                    ? Tooltip(
                        key: const ValueKey('updating'),
                        message: t.header.updatingData,
                        child: SizedBox(
                          width: compact ? Workspace.icon : target,
                          height: target,
                          child: Center(
                            child: SizedBox(
                              width: 16,
                              height: 16,
                              child: th.reducedMotion
                                  ? Icon(
                                      LucideIcons.activity,
                                      size: Workspace.iconSmall,
                                      color: th.roles.progress,
                                    )
                                  : CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: th.roles.progress,
                                    ),
                            ),
                          ),
                        ),
                      )
                    : SizedBox(
                        key: const ValueKey('idle'),
                        width: compact ? Workspace.icon : 0,
                      ),
              ),
              const SizedBox(width: Workspace.related),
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
                          dimension: target,
                          child: Icon(
                            LucideIcons.languages,
                            size: Workspace.icon,
                            color: ctx.isOpen ? th.roles.link : th.textMuted,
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
                const SizedBox(width: Workspace.related),
                Tooltip(
                  message: t.header.exit,
                  child: TsundokuButton(
                    variant: ButtonVariant.ghost,
                    size: ButtonSize.icon,
                    iconOnly: true,
                    onPressed: onExitClick,
                    child: Icon(
                      LucideIcons.power,
                      size: Workspace.icon,
                      color: th.textMuted,
                    ),
                  ),
                ),
              ],
            ],
          );
          final search = _CenteredSearch(
            t: t,
            th: th,
            isOffline: isOffline,
            onSearch: onSearch,
            showSearchShortcut: showSearchShortcut,
            searchWidth: centered ? searchWidth : null,
            compact: compact,
          );
          // AppShell allows the header to grow. Reserve space for transient
          // activity so a background refresh never pushes the title to a new row.
          final canWrap = compact && !constraints.hasBoundedHeight;
          final heading = Padding(
            padding: EdgeInsets.only(
              right: Workspace.related,
              top: canWrap ? Workspace.tight : 0,
              bottom: canWrap ? Workspace.tight : 0,
            ),
            child: Text(
              title,
              semanticsLabel: title,
              maxLines: canWrap ? 2 : 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.titleMedium
                  ?.copyWith(color: th.textPrimary),
            ),
          );
          if (canWrap) {
            return OverflowBar(
              alignment: MainAxisAlignment.spaceBetween,
              overflowAlignment: OverflowBarAlignment.start,
              children: [
                heading,
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [search, trailing],
                ),
              ],
            );
          }
          return Row(
            children: [
              Expanded(
                child: showHistory
                    ? Row(
                        children: [
                          IconButton(
                            tooltip: t.arrowsFlow.back,
                            icon: const Icon(
                              LucideIcons.arrowLeft,
                              size: Workspace.icon,
                            ),
                            onPressed: onBack,
                          ),
                          IconButton(
                            tooltip: t.arrowsFlow.forward,
                            icon: const Icon(
                              LucideIcons.arrowRight,
                              size: Workspace.icon,
                            ),
                            onPressed: onForward,
                          ),
                          const SizedBox(width: 8),
                          Expanded(child: heading),
                        ],
                      )
                    : heading,
              ),
              search,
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
            padding: const EdgeInsets.only(right: Workspace.related),
            child: Tooltip(
              message: t.header.offlineBadgeTooltip,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: Workspace.related,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: th.bgCard,
                  borderRadius: BorderRadius.circular(Workspace.radius),
                  border: Border.all(color: th.warning),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      LucideIcons.cloudOff,
                      size: Workspace.iconSmall,
                      color: th.warning,
                    ),
                    if (!compact) ...[
                      const SizedBox(width: Workspace.tight),
                      Text(
                        t.header.offlineBadgeText,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: th.warning,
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
                  variant: ButtonVariant.ghost,
                  size: ButtonSize.icon,
                  iconOnly: true,
                  onPressed: onSearch,
                  child: Icon(
                    LucideIcons.search,
                    size: Workspace.icon,
                    color: compact ? th.textPrimary : th.textMuted,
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
                        LucideIcons.search,
                        size: Workspace.iconField,
                        color: th.textMuted,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Align(
                          heightFactor: 1,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            t.header.searchButton,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: th.textMuted,
                              fontWeight: FontWeight.w400,
                              fontSize: 14,
                            ),
                          ),
                        ),
                      ),
                      if (showSearchShortcut)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: Workspace.related,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: th.bgCanvas,
                            borderRadius: BorderRadius.circular(
                              Workspace.tight,
                            ),
                          ),
                          child: Text(
                            t.common.searchShortcut,
                            style: TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                              color: th.textMuted,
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
          padding: const EdgeInsets.only(left: Workspace.related),
          child: ActivityDropdown(compact: compact),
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
        duration: th.motion(Workspace.quick),
        curve: Curves.easeOutCubic,
        constraints: BoxConstraints(minHeight: th.target(context)),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(Workspace.radius),
          color: widget.isOpen
              ? th.roles.selected
              : _hovered
              ? th.bgHover
              : Colors.transparent,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(width: Workspace.related),
            Icon(
              LucideIcons.languages,
              size: Workspace.icon,
              color: _hovered || widget.isOpen ? th.textPrimary : th.textMuted,
            ),
            const SizedBox(width: Workspace.tight),
            Text(
              widget.code,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: th.textPrimary,
              ),
            ),
            const SizedBox(width: Workspace.tight),
            AnimatedRotation(
              turns: widget.isOpen ? 0.5 : 0.0,
              duration: th.motion(Workspace.quick),
              curve: Curves.easeOutCubic,
              child: Icon(
                LucideIcons.chevronDown,
                size: Workspace.iconSmall,
                color: _hovered || widget.isOpen
                    ? th.textPrimary
                    : th.textMuted,
              ),
            ),
            const SizedBox(width: Workspace.related),
          ],
        ),
      ),
    );
  }
}
