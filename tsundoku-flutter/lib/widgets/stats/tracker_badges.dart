library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import 'package:tsundoku_flutter/shared/i18n/index.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_tokens.dart';
import 'package:tsundoku_flutter/shared/types/models.dart';

class TrackerBadges extends ConsumerWidget {
  final AdvancedStats stats;

  const TrackerBadges({super.key, required this.stats});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(tProvider);
    final theme = TsundokuTheme.of(context);

    final hours = [
      stats.gameHours,
      stats.movieHours,
      stats.seriesHours,
      stats.animeHours,
      stats.bookHours,
      stats.mangaHours,
    ];
    final activeMediaTypesCount = hours.where((h) => h > 0).length;

    final badges = [
      (
        id: 'hundred_club',
        translationKey: 'hundredClub',
        icon: LucideIcons.crown,
        target: 100,
        current: stats.completedTitles,
      ),
      (
        id: 'bibliophile',
        translationKey: 'bibliophile',
        icon: LucideIcons.bookOpen,
        target: 1000,
        current: stats.totalPagesRead + stats.totalChaptersRead,
      ),
      (
        id: 'streak_master',
        translationKey: 'streakMaster',
        icon: LucideIcons.flame,
        target: 7,
        current: stats.currentStreakDays,
      ),
      (
        id: 'time_keeper',
        translationKey: 'timeKeeper',
        icon: LucideIcons.clock,
        target: 100,
        current: stats.totalHours.floor(),
      ),
      (
        id: 'perfectionist',
        translationKey: 'perfectionist',
        icon: LucideIcons.star,
        target: 3,
        current: (stats.scoreDistribution[10] ?? 0.0).round(),
      ),
      (
        id: 'cultural_omnivore',
        translationKey: 'omnivore',
        icon: LucideIcons.compass,
        target: 4,
        current: activeMediaTypesCount,
      ),
    ];

    final unlockedCount = badges.where((b) => b.current >= b.target).length;
    final overallPercent = badges.isNotEmpty
        ? ((unlockedCount / badges.length) * 100).round()
        : 0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            final isSm = constraints.maxWidth >= 640;
            return Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      LucideIcons.trophy,
                      size: 20,
                      color: theme.roles.warning,
                    ),
                    const SizedBox(width: Workspace.related),
                    Text(
                      t.stats.achievements,
                      style: TextStyle(
                        fontSize: isSm ? 18 : 16,
                        fontWeight: FontWeight.w600,
                        letterSpacing: -0.4,
                        color: theme.roles.text,
                      ),
                    ),
                  ],
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(Workspace.radius),
                    border: Border.all(
                      color: theme.roles.line,
                    ),
                    color: theme.roles.subdued,
                  ),
                  child: Text(
                    t.stats.unlockedCount(
                      count: unlockedCount,
                      percent: overallPercent,
                    ),
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: theme.roles.warning,
                    ),
                  ),
                ),
              ],
            );
          },
        ),
        const SizedBox(height: 16),

        LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth;
            final cols = width >= 1024
                ? 3
                : width >= 768
                ? 2
                : 1;

            Widget buildBadgeCard(
              ({
                String id,
                String translationKey,
                IconData icon,
                int target,
                int current,
              })
              badge,
            ) {
              final isUnlocked = badge.current >= badge.target;
              final progressPercent =
                  (badge.target > 0
                          ? (badge.current / badge.target) * 100
                          : 0.0)
                      .clamp(0.0, 100.0)
                      .round();

              return Container(
                decoration: BoxDecoration(
                  color: theme.roles.card,
                  border: Border.all(
                    color: theme.roles.line,
                  ),
                  borderRadius: BorderRadius.circular(Workspace.panelRadius),
                ),
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 40, // size-10
                          height: 40,
                          decoration: BoxDecoration(
                            color: isUnlocked
                                ? theme.roles.subdued
                                : theme.roles.subdued,
                            border: Border.all(
                              color: isUnlocked
                                  ? theme.roles.line
                                  : theme.roles.line,
                            ),
                            borderRadius: BorderRadius.circular(
                              8,
                            ),
                          ),
                          alignment: Alignment.center,
                          child: Icon(
                            badge.icon,
                            size: 20,
                            color: isUnlocked
                                ? theme.roles.warning
                                : theme.roles.muted,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                t['stats.badges.${badge.translationKey}.title']
                                    as String,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                  color: theme.roles.text,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                t['stats.badges.${badge.translationKey}.description']
                                    as String,
                                style: TextStyle(
                                  fontSize: 12,
                                  height: 1.375, // leading-snug
                                  color: theme.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    if (isUnlocked)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(
                            color: theme.roles.line,
                          ),
                          color: theme.roles.subdued,
                        ),
                        child: Text(
                          t.stats.unlocked,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: theme.roles.warning,
                          ),
                        ),
                      )
                    else
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(9999),
                            child: Container(
                              height: 6, // h-1.5
                              width: double.infinity,
                              color: theme.roles.track,
                              child: FractionallySizedBox(
                                alignment: Alignment.centerLeft,
                                widthFactor: (progressPercent / 100).clamp(
                                  0.0,
                                  1.0,
                                ),
                                child: Container(
                                  decoration: BoxDecoration(
                                    color: theme.roles.progress,
                                    borderRadius: BorderRadius.all(
                                      Radius.circular(9999),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: Workspace.tight),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                t.stats.progress,
                                style: TextStyle(
                                  fontSize: 11,
                                  color: theme.textSecondary,
                                ),
                              ),
                              Text(
                                '${badge.current} / ${badge.target} ($progressPercent%)',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: theme.textSecondary,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                  ],
                ),
              );
            }

            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var i = 0; i < badges.length; i += cols) ...[
                  if (i > 0) const SizedBox(height: 16),
                  IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (var c = 0; c < cols; c++) ...[
                          if (c > 0) const SizedBox(width: 16),
                          if (i + c < badges.length)
                            Expanded(child: buildBadgeCard(badges[i + c]))
                          else
                            const Expanded(child: SizedBox.shrink()),
                        ],
                      ],
                    ),
                  ),
                ],
              ],
            );
          },
        ),
      ],
    );
  }
}
