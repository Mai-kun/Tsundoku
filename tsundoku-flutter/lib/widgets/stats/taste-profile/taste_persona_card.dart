import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tsundoku_flutter/shared/i18n/index.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_tokens.dart';
import 'package:tsundoku_flutter/shared/types/models.dart';

/// 1:1 порт `mediatracker-ui/src/widgets/stats/taste-profile/TastePersonaCard.svelte`.
///
/// Карточка «Архетип вкуса»:
/// - Градиентный фон с атмосферными размытыми свечениями
/// - Большая иконка архетипа в полупрозрачном контейнере
/// - Название и подробное описание архетипа (с локализацией)
/// - Чипы ключевых черт характера
class TastePersonaCard extends ConsumerWidget {
  final TastePersona persona;

  const TastePersonaCard({
    super.key,
    required this.persona,
  });

  static IconData _getPersonaIcon(String icon) {
    switch (icon) {
      case 'critic':
        return LucideIcons.scale;
      case 'enthusiast':
        return LucideIcons.sparkles;
      case 'perfectionist':
        return LucideIcons.listChecks;
      case 'tsundoku_master':
        return LucideIcons.boxes;
      case 'manga_reader':
        return LucideIcons.bookOpen;
      case 'otaku':
        return LucideIcons.tv;
      case 'gamer':
        return LucideIcons.gamepad2;
      case 'bookworm':
        return LucideIcons.bookmark;
      case 'cinephile':
        return LucideIcons.film;
      case 'serial_binger':
        return LucideIcons.clapperboard;
      case 'dark_philosopher':
        return LucideIcons.compass;
      case 'cozy_hedonist':
        return LucideIcons.heart;
      case 'action_junkie':
        return LucideIcons.flame;
      case 'visionary':
        return LucideIcons.compass;
      case 'omnivore':
        return LucideIcons.layers;
      case 'archivist':
        return LucideIcons.archive;
      default:
        return LucideIcons.sparkles;
    }
  }

  static const _knownPersonas = {
    'action_junkie',
    'archivist',
    'bookworm',
    'cinephile',
    'cozy_hedonist',
    'critic',
    'dark_philosopher',
    'enthusiast',
    'gamer',
    'manga_reader',
    'omnivore',
    'otaku',
    'perfectionist',
    'serial_binger',
    'tsundoku_master',
    'visionary',
  };

  static String _traitLabel(Translations t, String trait) {
    final found = t['stats.taste.traits.$trait'];
    return found is String ? found : trait;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(tProvider);
    final theme =
        Theme.of(context).extension<TsundokuTheme>() ?? TsundokuTheme.obsidian;

    final isKnown = _knownPersonas.contains(persona.icon);
    final title = isKnown
        ? t['stats.taste.personas.${persona.icon}.title'] as String
        : persona.title;
    final description = isKnown
        ? t['stats.taste.personas.${persona.icon}.description'] as String
        : persona.description;
    final traits = isKnown
        ? flatStringList(t, 'stats.taste.personas.${persona.icon}.traits')
        : persona.traits.map((trait) => _traitLabel(t, trait)).toList();

    final iconData = _getPersonaIcon(persona.icon);

    return Container(
      decoration: BoxDecoration(
        color: theme.bgSurface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: theme.borderSubtle),
      ),
      padding: const EdgeInsets.all(20),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isSm = constraints.maxWidth >= 640;

          final iconBox = Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: theme.bgElevated,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: theme.borderSubtle),
            ),
            alignment: Alignment.center,
            child: Icon(
              iconData,
              size: 20,
              color: theme.accentSoft,
            ),
          );

          final details = Column(
            crossAxisAlignment:
                isSm ? CrossAxisAlignment.start : CrossAxisAlignment.center,
            children: [
              Text(
                t.stats.taste.personaBadge.toUpperCase(),
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 1.2,
                  color: theme.accentSoft,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                title,
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                  letterSpacing: -0.5,
                  color: theme.textPrimary,
                ),
              ),
              const SizedBox(height: 6),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 672),
                child: Text(
                  description,
                  textAlign: isSm ? TextAlign.left : TextAlign.center,
                  style: TextStyle(
                    fontSize: 14,
                    height: 1.5,
                    color: theme.textSecondary,
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: isSm ? WrapAlignment.start : WrapAlignment.center,
                children: [
                  for (final trait in traits)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withAlpha(13),
                        border: Border.all(
                          color: Colors.white.withAlpha(26),
                        ),
                        borderRadius: BorderRadius.circular(9999),
                      ),
                      child: Text(
                        trait,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: Color(0xFFE2E8F0),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          );

          if (isSm) {
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                iconBox,
                const SizedBox(width: 16),
                Expanded(child: details),
              ],
            );
          } else {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                iconBox,
                const SizedBox(height: 16),
                details,
              ],
            );
          }
        },
      ),
    );
  }
}
