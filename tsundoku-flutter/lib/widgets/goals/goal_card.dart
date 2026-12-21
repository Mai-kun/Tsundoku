import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tsundoku_flutter/shared/ui/panel.dart';
import 'package:tsundoku_flutter/features/goals/goal_conditions.dart';
import 'package:tsundoku_flutter/shared/i18n/index.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_tokens.dart';
import 'package:tsundoku_flutter/shared/types/dtos.dart';
import 'package:tsundoku_flutter/shared/types/models.dart';
import 'package:tsundoku_flutter/shared/ui/tsundoku_image.dart';

class GoalCard extends ConsumerWidget {
  final GoalDto goal;
  final ValueChanged<String> onOpenMedia;
  final ValueChanged<GoalDto> onDelete;
  final ValueChanged<GoalDto>? onEdit;

  const GoalCard({
    super.key,
    required this.goal,
    required this.onOpenMedia,
    required this.onDelete,
    this.onEdit,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(tProvider);
    final theme = TsundokuTheme.of(context);

    final percent = goal.targetCount > 0
        ? math.min(
            100,
            ((goal.currentCount / goal.targetCount) * 100)
                .round(),
          )
        : 0;

    final mode = GoalConditions(goal.smartQueryJson).mode;
    return TsundokuPanel(
      child:Column(
        crossAxisAlignment:CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children:[
          Row(children:[
            _buildGoalIcon(goal.icon,theme),
            const SizedBox(width:Workspace.related),
            Expanded(child:Text(goal.title,style:Theme.of(context).textTheme.titleSmall)),
            if (onEdit != null)
              IconButton(
                key:const Key('goal-edit-btn'),
                tooltip:t.goalsFlow.edit,
                onPressed:()=>onEdit!(goal),
                icon:const Icon(LucideIcons.pencil,size:Workspace.iconSmall),
              ),
            IconButton(
              key:const Key('goal-delete-btn'),
              tooltip:t.goals.deleteGoal,
              onPressed:()=>onDelete(goal),
              icon:const Icon(LucideIcons.trash2,size:Workspace.iconSmall),
            ),
          ]),
          if (goal.description?.isNotEmpty == true)
            Text(goal.description!,style:Theme.of(context).textTheme.bodySmall?.copyWith(color:theme.textSecondary)),
                  if (mode != GoalCountMode.current) ...[
                    const SizedBox(height: Workspace.tight),
                    Text(
                      mode.label(t),
                      style: TextStyle(
                        fontSize: 12,
                        color: theme.textSecondary,
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),

                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(width:double.infinity,child:Wrap(
                        alignment: WrapAlignment.spaceBetween,spacing:Workspace.related,
                        children: [
                          Text(
                            '${goal.currentCount} / ${goal.targetCount}',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                              color: theme.textPrimary,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                          Text(
                            '$percent%',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                              color: theme.textSecondary,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ],
                      )),
                      const SizedBox(height: Workspace.tight),
                      LinearProgressIndicator(
                        value:(percent / 100.0).clamp(0.0,1.0),
                        color:theme.roles.progress,
                        backgroundColor:theme.roles.track,
                        minHeight:Workspace.related,
                        borderRadius:BorderRadius.circular(Workspace.tight),
                      ),
                      if (goal.isCompleted) ...[
                        const SizedBox(height: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: theme.roles.subdued,
                            border: Border.all(
                              color: theme.roles.line,
                            ),
                            borderRadius: BorderRadius.circular(
                              6,
                            ),
                          ),
                          child: Text(
                            t.goals.completedBadge,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: theme.roles.success,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 12),

                  if (goal.completedItems.isNotEmpty)
                    Tooltip(
                      message: t.goals.overallProgress,
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            for (
                              int i = 0;
                              i < goal.completedItems.length;
                              i++
                            ) ...[
                              if (i > 0) const SizedBox(width: Workspace.tight),
                              _MediaThumb(
                                item: goal.completedItems[i],
                                onTap: () => onOpenMedia(
                                  goal.completedItems[i].id,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    )
                  else
                    Text(
                      t.goals.noMatches,
                      style: TextStyle(
                        fontSize: 12,
                        color: theme.textSecondary,
                      ),
                    ),
        ],
      ),
    );
  }

  Widget _buildGoalIcon(String iconStr, TsundokuTheme theme) {
    final mapped = _mapLucideIcon(iconStr);
    if (mapped != null) {
      return Icon(
        mapped,
        size: Workspace.iconLarge,
        color: theme.roles.link,
      );
    }
    return Text(
      iconStr,
      style: const TextStyle(fontSize: 20),
    );
  }

  static IconData? _mapLucideIcon(String key) {
    final normalized = key.trim().toLowerCase().replaceAll(
      RegExp(r'[-_\s]'),
      '',
    );
    return switch (normalized) {
      'book' || 'books' || 'bookopen' => LucideIcons.bookOpen,
      'game' || 'games' || 'gamepad' || 'gamepad2' => LucideIcons.gamepad2,
      'tv' || 'tvshow' || 'television' => LucideIcons.tv,
      'film' || 'movie' || 'movies' || 'clapperboard' => LucideIcons.film,
      'trophy' => LucideIcons.trophy,
      'star' => LucideIcons.star,
      'target' => LucideIcons.target,
      'heart' => LucideIcons.heart,
      'flame' || 'fire' => LucideIcons.flame,
      'compass' => LucideIcons.compass,
      'crown' => LucideIcons.crown,
      'clock' => LucideIcons.clock,
      'music' || 'headphones' => LucideIcons.music,
      'bookmark' => LucideIcons.bookmark,
      'library' => LucideIcons.library,
      'check' || 'checkcircle' => LucideIcons.checkCircle,
      'sparkles' => LucideIcons.sparkles,
      _ => null,
    };
  }
}

class _MediaThumb extends StatelessWidget {
  final MediaItem item;
  final VoidCallback onTap;

  const _MediaThumb({required this.item, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final title = item.title;
    final coverUrl = item.coverUrl;
    final id = item.id;

    return Tooltip(
      message: title,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          key: Key('goal-item-$id'),
          borderRadius: BorderRadius.circular(6),
          onTap: onTap,
          child: Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              border: Border.all(
                color: TsundokuTheme.of(context).roles.line,
              ),
              borderRadius: BorderRadius.circular(6),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(5),
              child: coverUrl != null && coverUrl.isNotEmpty
                  ? TsundokuImage(
                      src: coverUrl,
                      blurred: item.isCoverBlurred,
                      width: 48,
                      height: 48,
                      fit: BoxFit.cover,
                      errorBuilder: (context, error, stackTrace) => Container(
                        color: TsundokuTheme.of(context).roles.line,
                        alignment: Alignment.center,
                        child: Text(
                          '?',
                          style: TextStyle(
                            fontSize: 10,
                            color: TsundokuTheme.of(context).roles.muted,
                          ),
                        ),
                      ),
                    )
                  : Container(
                      color: TsundokuTheme.of(context).roles.line,
                      alignment: Alignment.center,
                      child: Text(
                        '?',
                        style: TextStyle(
                          fontSize: 10,
                          color: TsundokuTheme.of(context).roles.muted,
                        ),
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
  }
}
