library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../shared/api/api.dart';
import '../../shared/api/offline_mode.dart';
import '../../shared/i18n/index.dart';
import '../../shared/theme/tsundoku_tokens.dart';
import '../../shared/types/index.dart';
import '../../shared/ui/popover_menu.dart';
import 'relation_section.dart';
import 'relation_sources.dart';

class RelationLoadButton extends ConsumerStatefulWidget {
  final MediaItem media;
  final bool loading;
  final bool empty;
  final Object? error;
  final VoidCallback? onRetry;

  final String kind;

  final String? currentSource;

  /// Explicit loads refresh the provider cache.
  final void Function(String source, {bool force}) onLoad;

  const RelationLoadButton({
    super.key,
    required this.media,
    required this.loading,
    this.empty = false,
    this.error,
    this.onRetry,
    required this.kind,
    required this.currentSource,
    required this.onLoad,
  });

  @override
  ConsumerState<RelationLoadButton> createState() => _RelationLoadButtonState();
}

class _RelationLoadButtonState extends ConsumerState<RelationLoadButton> {
  Future<List<RelationSourceOption>>? _sources;
  String? _selected;

  @override
  void didUpdateWidget(covariant RelationLoadButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.media.id != oldWidget.media.id ||
        widget.media.type != oldWidget.media.type ||
        widget.media.isAnime != oldWidget.media.isAnime) {
      _sources = null;
      _selected = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(tProvider);
    final labels = t.mediaDetailUi.relations;
    if (ref.watch(offlineModeProvider).isOffline) {
      return RelationActions(message: labels.offline);
    }
    return FutureBuilder<List<RelationSourceOption>>(
      // The API starts a network activity notification synchronously.
      future: _sources ??= Future<List<RelationSourceOption>>.microtask(() {
        if (!mounted) return const <RelationSourceOption>[];
        return availableRelationSources(
          ref.read(apiClientProvider),
          widget.media,
          reportFailure: true,
        );
      }),
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return RelationActions(message: t.common.loading);
        }
        if (snapshot.hasError) {
          return RelationActions(
            label: t.common.retry,
            onPressed: () => setState(() => _sources = null),
            message: t.recoFlow.sourcesFailed,
            error: true,
          );
        }
        final sources = snapshot.requireData;
        if (sources.isEmpty) {
          return RelationActions(message: labels.unavailable);
        }
        return _controls(context, t, sources);
      },
    );
  }

  Widget _controls(
    BuildContext context,
    Translations t,
    List<RelationSourceOption> sources,
  ) {
    final th = TsundokuTheme.of(context);
    final relations = t.mediaDetailUi.relations;
    final selected = preferredRelationSource(
      sources,
      _selected ?? widget.currentSource,
      widget.media.externalSource,
    );
    final failed = widget.error != null && !widget.loading;
    final label = widget.kind == 'related'
        ? relations.loadRelated
        : relations.loadRecommendations;
    return RelationActions(
      selector: sources.length == 1
          ? Text(
              relations.sourceValue(name: selected.label),
              style: Theme.of(context).textTheme.labelLarge,
            )
          : TsundokuPopoverMenu<String>(
              id: 'relation-source',
              enabled: !widget.loading,
              options: [
                for (final source in sources)
                  PopoverOption(value: source.id, label: source.label),
              ],
              selected: selected.id,
              onSelect: (value) {
                if (value == selected.id) return;
                setState(() => _selected = value);
                widget.onLoad(value, force: true);
              },
              label: relations.relatedSource,
              placement: PopoverPlacement.bottomEnd,
              trigger: (context, ctx) => Container(
                constraints: BoxConstraints(minHeight: th.target(context)),
                padding: const EdgeInsets.symmetric(
                  horizontal: Workspace.field,
                ),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(Workspace.radius),
                  color: ctx.isOpen ? th.roles.selected : th.bgCard,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: Workspace.related,
                  children: [
                    Flexible(
                      child: Text(
                        relations.sourceValue(name: selected.label),
                        style: Theme.of(context).textTheme.labelLarge,
                      ),
                    ),
                    Icon(
                      LucideIcons.chevronDown,
                      size: Workspace.iconSmall,
                      color: th.textMuted,
                    ),
                  ],
                ),
              ),
            ),
      label: widget.loading
          ? t.common.loading
          : failed
          ? relations.retry
          : label,
      loading: widget.loading,
      onPressed: failed
          ? widget.onRetry
          : () => widget.onLoad(selected.id, force: true),
      error: failed,
      message: failed
          ? errorMessage(widget.error!, ref.read(i18nProvider))
          : !widget.loading && widget.empty
          ? relations.empty
          : null,
    );
  }
}
