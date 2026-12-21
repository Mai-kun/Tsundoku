import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tsundoku_flutter/shared/ui/panel.dart';
import 'package:tsundoku_flutter/shared/api/api.dart';
import 'package:tsundoku_flutter/shared/api/server_session.dart';
import 'package:tsundoku_flutter/shared/i18n/index.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_tokens.dart';
import 'package:tsundoku_flutter/shared/types/models.dart';
import 'package:tsundoku_flutter/shared/ui/segmented_control.dart';
import 'package:tsundoku_flutter/shared/utils/swr_cache.dart';
import 'package:tsundoku_flutter/shared/utils/ui_settings.dart';
import 'package:tsundoku_flutter/widgets/stats/activity_heatmap.dart';
import 'package:tsundoku_flutter/widgets/stats/backlog_health.dart';
import 'package:tsundoku_flutter/widgets/stats/cycle_stats_panel.dart';
import 'package:tsundoku_flutter/widgets/stats/monthly_activity_chart.dart';
import 'package:tsundoku_flutter/widgets/stats/rating_psychology.dart';
import 'package:tsundoku_flutter/widgets/stats/stats_hero_banner.dart';
import 'package:tsundoku_flutter/widgets/stats/taste-profile/critical_divergence_card.dart';
import 'package:tsundoku_flutter/widgets/stats/taste-profile/drop_analytics_card.dart';
import 'package:tsundoku_flutter/widgets/stats/taste-profile/era_affinity_card.dart';
import 'package:tsundoku_flutter/widgets/stats/taste-profile/genre_paradox_card.dart';
import 'package:tsundoku_flutter/widgets/stats/taste-profile/genre_radar_chart.dart';
import 'package:tsundoku_flutter/widgets/stats/taste-profile/sunk_cost_card.dart';
import 'package:tsundoku_flutter/widgets/stats/taste-profile/taste_persona_card.dart';
import 'package:tsundoku_flutter/widgets/stats/time_distribution_donut.dart';
import 'package:tsundoku_flutter/widgets/stats/top_genres_bar.dart';
import 'package:tsundoku_flutter/widgets/stats/tracker_badges.dart';

enum _StatsTab { summary, taste }

final _statsSwrProvider = serverSwrCacheProvider<AdvancedStats>();
final _tasteProfileSwrProvider = serverSwrCacheProvider<TasteProfile>();

/// Displays the library summary and taste profile.
class StatsView extends ConsumerStatefulWidget {
  final int refreshKey;
  final ValueChanged<String>? onOpenMedia;
  final VoidCallback? onOpenStaleBacklog;

  const StatsView({
    super.key,
    this.refreshKey = 0,
    this.onOpenMedia,
    this.onOpenStaleBacklog,
  });

  @override
  ConsumerState<StatsView> createState() => _StatsViewState();
}

class _StatsViewState extends ConsumerState<StatsView>
    with ServerDataState<StatsView> {
  _StatsTab _activeTab = _StatsTab.summary;
  bool _tasteMounted = false;
  final Map<String, AdvancedStats> _statsByScope = {};
  final Map<String, TasteProfile> _profileByScope = {};
  final Set<String> _loadedStatsKeys = <String>{};
  final Set<String> _loadedProfileKeys = <String>{};
  AdvancedStats? _stats;
  TasteProfile? _profile;
  bool _loadingStats = true;
  bool _loadingProfile = true;
  Object? _loadError;
  Object? _profileError;
  int _requestSequence = 0;

  @override
  void initState() {
    super.initState();
    final scope = ref.read(uiSettingsProvider).statsScope;
    _loadStats(++_requestSequence, scope);
  }

  @override
  void didUpdateWidget(covariant StatsView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.refreshKey != oldWidget.refreshKey) {
      _loadedStatsKeys.clear();
      _loadedProfileKeys.clear();
      final scope = ref.read(uiSettingsProvider).statsScope;
      _loadStats(++_requestSequence, scope, forceRefresh: true);
    }
  }

  Future<void> _loadStats(
    int sequence,
    String scope, {
    bool forceRefresh = false,
  }) async {
    final statsCache = ref.read(_statsSwrProvider);
    final profileCache = ref.read(_tasteProfileSwrProvider);
    final cachedStats = _statsByScope[scope] ?? statsCache.peek(scope);
    final cachedProfile = _profileByScope[scope] ?? profileCache.peek(scope);
    final freshKey = '$scope|${widget.refreshKey}';
    final skipStatsFetch =
        !forceRefresh &&
        cachedStats != null &&
        _loadedStatsKeys.contains(freshKey);
    final skipProfileFetch =
        !forceRefresh &&
        cachedProfile != null &&
        _loadedProfileKeys.contains(freshKey);

    setState(() {
      if (cachedStats != null) _stats = cachedStats;
      if (cachedProfile != null) _profile = cachedProfile;
      _loadingStats = cachedStats == null && !skipStatsFetch;
      _loadingProfile = cachedProfile == null && !skipProfileFetch;
      _loadError = null;
      _profileError = null;
    });

    if (skipStatsFetch && skipProfileFetch) return;

    final api = ref.read(apiClientProvider);

    final futures = <Future<void>>[];
    if (!skipStatsFetch) {
      futures.add(
        api
            .getAdvancedStats(scope: scope)
            .then(
              (v) {
                if (sequence != _requestSequence || !isCurrentServerData) {
                  return;
                }
                _statsByScope[scope] = v;
                _loadedStatsKeys.add(freshKey);
                statsCache.set(scope, v);
                setState(() {
                  _stats = v;
                  _loadError = null;
                  _loadingStats = false;
                });
              },
              onError: (Object e) {
                if (sequence != _requestSequence || !isCurrentServerData) {
                  return;
                }
                setState(() {
                  if (_stats == null) _loadError = e;
                  _loadingStats = false;
                });
              },
            ),
      );
    }

    if (!skipProfileFetch) {
      futures.add(
        api
            .getTasteProfile(scope: scope)
            .then(
              (v) {
                if (sequence != _requestSequence || !isCurrentServerData) {
                  return;
                }
                _profileByScope[scope] = v;
                _loadedProfileKeys.add(freshKey);
                profileCache.set(scope, v);
                setState(() {
                  _profile = v;
                  _profileError = null;
                  _loadingProfile = false;
                });
              },
              onError: (Object e) {
                if (sequence != _requestSequence || !isCurrentServerData) {
                  return;
                }
                setState(() {
                  if (_profile == null) _profileError = e;
                  _loadingProfile = false;
                });
              },
            ),
      );
    }

    await Future.wait(futures);
  }

  void _retry() {
    final scope = ref.read(uiSettingsProvider).statsScope;
    _loadStats(++_requestSequence, scope, forceRefresh: true);
  }

  void _setScope(String scope) {
    final currentScope = ref.read(uiSettingsProvider).statsScope;
    if (currentScope == scope) return;
    ref.read(uiSettingsProvider.notifier).setStatsScope(scope);
    _loadStats(++_requestSequence, scope);
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(tProvider);
    final locale = ref.watch(i18nProvider);
    final theme = TsundokuTheme.of(context);
    final currentScope = ref.watch(
      uiSettingsProvider.select((s) => s.statsScope),
    );

    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1152), // max-w-6xl
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            LayoutBuilder(
              builder: (context, constraints) {
                final isSm = constraints.maxWidth >= 640; // sm:flex-row

                final tabList = TsundokuSegmentedControl<_StatsTab>(
                  value: _activeTab,
                  adaptive: true,
                  equalWidth: true,
                  expand: !isSm,
                  itemHeight: theme.target(context),
                  options: [
                    SegmentedOption(
                      value: _StatsTab.summary,
                      label: t.stats.tabSummary,
                      icon: LucideIcons.barChart3,
                    ),
                    SegmentedOption(
                      value: _StatsTab.taste,
                      label: t.stats.tabTaste,
                      icon: LucideIcons.sparkles,
                    ),
                  ],
                  onChanged: (val) => setState(() {
                    _activeTab = val;
                    if (val == _StatsTab.taste) _tasteMounted = true;
                  }),
                );

                final scopeRadios = TsundokuSegmentedControl<String>(
                  value: currentScope,
                  adaptive: true,
                  showCheckmark: true,
                  equalWidth: true,
                  expand: !isSm,
                  itemHeight: theme.target(context),
                  options: [
                    SegmentedOption(
                      value: 'completed',
                      label: t.stats.scopeCompleted,
                    ),
                    SegmentedOption(value: 'all', label: t.stats.scopeAll),
                  ],
                  onChanged: (val) => _setScope(val),
                );

                if (isSm) {
                  return Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    spacing: 12,
                    runSpacing: 12,
                    children: [tabList, scopeRadios],
                  );
                } else {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      tabList,
                      const SizedBox(height: 12),
                      scopeRadios,
                    ],
                  );
                }
              },
            ),
            const SizedBox(height: 16),
            SizedBox(
              height: 8,
              child: Align(
                alignment: Alignment.topCenter,
                child:
                    (_activeTab == _StatsTab.summary
                        ? (_loadingStats && _stats != null)
                        : (_loadingProfile && _profile != null))
                    ? ClipRRect(
                        borderRadius: BorderRadius.circular(999),
                        child: LinearProgressIndicator(
                          minHeight: 2,
                          color: theme.roles.progress,
                          backgroundColor: theme.roles.track,
                        ),
                      )
                    : const SizedBox.shrink(),
              ),
            ),

            // Mount the taste profile on its first visit and retain it offstage for instant tab switching.
            TickerMode(
              enabled: _activeTab == _StatsTab.summary,
              child: Offstage(
                offstage: _activeTab != _StatsTab.summary,
                child: RepaintBoundary(
                  child: _buildSummaryBody(t, locale, theme),
                ),
              ),
            ),
            if (_tasteMounted || _activeTab == _StatsTab.taste)
              TickerMode(
                enabled: _activeTab == _StatsTab.taste,
                child: Offstage(
                  offstage: _activeTab != _StatsTab.taste,
                  child: RepaintBoundary(
                    child: _buildTasteBody(t, locale, theme),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildSummaryBody(Translations t, Locale locale, TsundokuTheme theme) {
    if (_loadingStats && _stats == null) {
      return const _StatsSkeleton();
    }
    if (_loadError != null && _stats == null) {
      return _ErrorBox(
        errorText: errorMessage(_loadError!, locale),
        retryLabel: t.common.retry,
        onRetry: _retry,
      );
    }
    if (_stats == null) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StatsHeroBanner(stats: _stats!),
        const SizedBox(height: Workspace.group),
        CycleStatsPanel(refreshKey: widget.refreshKey),
        const SizedBox(height: 24),
        LayoutBuilder(
          builder: (context, constraints) {
            final isLg =
                constraints.maxWidth >= Workspace.desktop &&
                MediaQuery.textScalerOf(context).scale(14) <= 18;
            final time = TsundokuPanel(
              child: Center(
                child: TimeDistributionDonut(
                  stats: _stats!,
                  isSmLayout: isLg ? true : null,
                ),
              ),
            );
            final rating = TsundokuPanel(
              child: RatingPsychology(stats: _stats!),
            );
            if (!isLg) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  time,
                  const SizedBox(height: Workspace.group),
                  rating,
                ],
              );
            }
            return IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(flex: 7, child: time),
                  const SizedBox(width: Workspace.group),
                  Expanded(flex: 5, child: rating),
                ],
              ),
            );
          },
        ),
        const SizedBox(height: Workspace.group),
        RepaintBoundary(
          child: MonthlyActivityChart(completions: _stats!.monthlyCompletions),
        ),
        const SizedBox(height: 24),
        RepaintBoundary(
          child: ActivityHeatmap(dailyActivity: _stats!.dailyActivity),
        ),
        const SizedBox(height: 24),
        RepaintBoundary(
          child: TopGenresBar(
            genres: _stats!.topGenres,
            genresByType: _stats!.topGenresByType,
          ),
        ),
        const SizedBox(height: 24),
        BacklogHealth(
          stats: _stats!,
          onMediaChanged: () {
            final scope = ref.read(uiSettingsProvider).statsScope;
            _loadStats(++_requestSequence, scope, forceRefresh: true);
          },
          onOpenStaleBacklog: widget.onOpenStaleBacklog,
        ),
        const SizedBox(height: 24),
        TrackerBadges(stats: _stats!),
      ],
    );
  }

  Widget _buildTasteBody(Translations t, Locale locale, TsundokuTheme theme) {
    if (_loadingProfile && _profile == null) {
      return const _StatsSkeleton();
    }
    if (_profileError != null && _profile == null) {
      return _ErrorBox(
        errorText: errorMessage(_profileError!, locale),
        retryLabel: t.common.retry,
        onRetry: _retry,
      );
    }
    if (_profile == null) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TastePersonaCard(persona: _profile!.persona),
        const SizedBox(height: 24),
        LayoutBuilder(
          builder: (context, constraints) {
            final isLg = constraints.maxWidth >= 1024; // lg:grid-cols-2
            if (isLg) {
              return IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: GenreRadarChart(axes: _profile!.genreRadar),
                    ),
                    const SizedBox(width: 24),
                    Expanded(
                      child: EraAffinityCard(eras: _profile!.eraAffinity),
                    ),
                  ],
                ),
              );
            } else {
              return Column(
                children: [
                  GenreRadarChart(axes: _profile!.genreRadar),
                  const SizedBox(height: 24),
                  EraAffinityCard(eras: _profile!.eraAffinity),
                ],
              );
            }
          },
        ),
        const SizedBox(height: 24),
        SunkCostCard(sunkCost: _profile!.sunkCost),
        if (_profile!.dropAnalytics != null) ...[
          const SizedBox(height: 24),
          DropAnalyticsCard(analytics: _profile!.dropAnalytics!),
        ],
        const SizedBox(height: 24),
        CriticalDivergenceCard(
          divergence: _profile!.divergence,
          onOpenMedia: widget.onOpenMedia,
        ),
        const SizedBox(height: 24),
        GenreParadoxCard(paradox: _profile!.genreParadox),
      ],
    );
  }
}

class _ErrorBox extends StatelessWidget {
  final String errorText;
  final String retryLabel;
  final VoidCallback onRetry;

  const _ErrorBox({
    required this.errorText,
    required this.retryLabel,
    required this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Workspace.group),
      child: Column(
        children: [
          Text(
            errorText,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyMedium
                ?.copyWith(color: TsundokuTheme.of(context).dangerText),
          ),
          const SizedBox(height: Workspace.field),
          FilledButton.icon(
            onPressed: onRetry,
            icon: const Icon(LucideIcons.refreshCw),
            label: Text(retryLabel),
          ),
        ],
      ),
    );
  }
}

class _StatsSkeleton extends StatelessWidget {
  const _StatsSkeleton();

  @override
  Widget build(BuildContext context) {
    final ink = TsundokuTheme.of(context).roles;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Hero skeleton
        Container(
          height: 120,
          decoration: BoxDecoration(
            color: ink.line,
            borderRadius: BorderRadius.circular(Workspace.panelRadius),
          ),
        ),
        const SizedBox(height: 24),

        // Donut & Psychology skeleton
        Row(
          children: [
            Expanded(
              child: Container(
                height: 256,
                decoration: BoxDecoration(
                  color: ink.card,
                  border: Border.all(color: ink.line),
                  borderRadius: BorderRadius.circular(Workspace.panelRadius),
                ),
              ),
            ),
            const SizedBox(width: 24),
            Expanded(
              child: Container(
                height: 256,
                decoration: BoxDecoration(
                  color: ink.card,
                  border: Border.all(color: ink.line),
                  borderRadius: BorderRadius.circular(Workspace.panelRadius),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 24),

        // Monthly chart & heatmap skeleton
        Container(
          height: 200,
          decoration: BoxDecoration(
            color: ink.card,
            border: Border.all(color: ink.line),
            borderRadius: BorderRadius.circular(Workspace.panelRadius),
          ),
        ),
        const SizedBox(height: 24),
        Container(
          height: 160,
          decoration: BoxDecoration(
            color: ink.card,
            border: Border.all(color: ink.line),
            borderRadius: BorderRadius.circular(Workspace.panelRadius),
          ),
        ),
      ],
    );
  }
}
