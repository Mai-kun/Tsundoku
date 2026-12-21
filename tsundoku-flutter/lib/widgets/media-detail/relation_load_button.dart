library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../shared/api/api.dart';
import '../../shared/i18n/index.dart';
import '../../shared/theme/tsundoku_tokens.dart';
import '../../shared/types/index.dart';
import '../../shared/ui/popover_menu.dart';
import 'relation_sources.dart';

class RelationLoadButton extends ConsumerStatefulWidget {
  final MediaItem media;
  final bool loading;

  final String kind;

  final String? currentSource;

  /// Explicit loads refresh the provider cache.
  final void Function(String source, {bool force}) onLoad;

  const RelationLoadButton({
    super.key,
    required this.media,
    required this.loading,
    required this.kind,
    required this.currentSource,
    required this.onLoad,
  });

  @override
  ConsumerState<RelationLoadButton> createState() => _RelationLoadButtonState();
}

class _RelationLoadButtonState extends ConsumerState<RelationLoadButton> {
  List<RelationSourceOption> _sources = <RelationSourceOption>[];
  String _selected = '';
  bool _resolved = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _resolveSources());
  }

  @override
  void didUpdateWidget(covariant RelationLoadButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    final key = '${widget.media.type.wire}:${widget.media.isAnime ?? false}';
    final oldKey =
        '${oldWidget.media.type.wire}:${oldWidget.media.isAnime ?? false}';
    if (key != oldKey) _resolved = false;
    if (!_resolved) _resolveSources();
  }

  Future<void> _resolveSources() async {
    if (_resolved) return;
    _resolved = true;
    try {
      final list = await availableRelationSources(
        ref.read(apiClientProvider),
        widget.media,
      );
      if (!mounted) return;
      setState(() {
        _sources = list;
        _selected =
            list
                .where((source) => _matches(source, widget.currentSource))
                .map((source) => source.id)
                .firstOrNull ??
            list.firstOrNull?.id ??
            '';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _sources = <RelationSourceOption>[]);
    }
  }

  bool _matches(RelationSourceOption source, String? wanted) {
    if (wanted == null || wanted.isEmpty) return false;
    final needle = wanted.toLowerCase();
    return source.id.toLowerCase() == needle ||
        source.label.toLowerCase() == needle;
  }

  String _selectedLabel(Translations t) {
    return _sources
            .where((source) => source.id == _selected)
            .map((source) => source.label)
            .firstOrNull ??
        widget.currentSource ??
        t.mediaDetailUi.relations.chooseSource;
  }

  @override
  Widget build(BuildContext context) {
    final th = TsundokuTheme.of(context);
    final t = ref.watch(tProvider);
    final relations = t.mediaDetailUi.relations;
    final label = widget.kind == 'related'
        ? relations.loadRelated
        : relations.loadRecommendations;

    return Wrap(
      spacing: Workspace.related,
      runSpacing: Workspace.related,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        ExcludeFocus(
          excluding: widget.loading,
          child: AbsorbPointer(
            absorbing: widget.loading,
            child: TsundokuPopoverMenu<String>(
              id: 'relation-source',
              options: [
                for (final source in _sources)
                  PopoverOption(value: source.id, label: source.label),
              ],
              selected: _selected,
              onSelect: (value) {
                // Update the selected label immediately while the new provider is loading.
                if (!widget.loading && value != _selected) {
                  setState(() => _selected = value);
                  widget.onLoad(value, force: true);
                }
              },
              label: relations.relatedSource,
              placement: PopoverPlacement.bottomEnd,
              trigger: (context, ctx) => IgnorePointer(
                child: Container(
                  constraints: BoxConstraints(minHeight: th.target(context)),
                  padding: const EdgeInsets.symmetric(
                    horizontal: Workspace.field,
                  ),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(Workspace.radius),
                    border: Border.all(color: th.roles.input),
                    color: th.bgSurface,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        LucideIcons.link2,
                        size: Workspace.iconSmall,
                        color: th.accentSoft,
                      ),
                      const SizedBox(width: Workspace.related),
                      Flexible(
                        child: Text(
                          relations.sourceValue(name: _selectedLabel(t)),
                          style: Theme.of(context).textTheme.labelLarge,
                        ),
                      ),
                      const SizedBox(width: Workspace.related),
                      Icon(
                        LucideIcons.chevronDown,
                        size: Workspace.iconSmall,
                        color: th.textMuted,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
        OutlinedButton.icon(
          onPressed: widget.loading || _selected.isEmpty
              ? null
              : () => widget.onLoad(_selected, force: true),
          icon: widget.loading
              ? SizedBox.square(
                  dimension: Workspace.iconSmall,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: th.roles.link,
                  ),
                )
              : null,
          label: Text(widget.loading ? t.common.loading : label),
        ),
      ],
    );
  }
}
