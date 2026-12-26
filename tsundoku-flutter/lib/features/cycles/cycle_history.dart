import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../entities/media/model/media_labels.dart' show statusLabel;
import '../../shared/api/api.dart';
import '../../shared/api/server_session.dart';
import '../../shared/i18n/index.dart';
import '../../shared/theme/tsundoku_tokens.dart';
import '../../shared/types/enums.dart';
import '../../shared/ui/button.dart';
import '../../shared/ui/disclosure_button.dart';
import '../../shared/ui/segmented_control.dart';
import '../../shared/utils/history_formatters.dart' show formatHistoryDate;

typedef _Json = Map<String, dynamic>;

/// Keep the entire wire snapshot, including child identities, original time
/// precision and provider totals. Only explicitly edited counters change.
class _Cycle {
  final String id;
  final int ordinal;
  final MediaStatus status;
  final String? start;
  final String? end;
  final _Json progress;

  _Cycle(_Json json)
    : id = json['id'] as String,
      ordinal = json['ordinal'] as int,
      status = MediaStatus.fromValue(json['status'] as int),
      start = json['startedAt'] as String?,
      end = json['finishedAt'] as String?,
      progress = json['progress'] as _Json;
}

class _Page {
  final _Cycle current;
  final List<_Cycle> past;
  final int completed;
  final int revision;
  final int total;

  _Page(_Json json)
    : current = _Cycle(json['current'] as _Json),
      past = (json['history'] as List).cast<_Json>().map(_Cycle.new).toList(),
      completed = json['completedCount'] as int,
      revision = json['revision'] as int,
      total = json['total'] as int;

  _Json get guard => {'currentId': current.id, 'revision': revision};
}

// Cycle dates are calendar days. Never convert the timestamp to another
// time zone or compare localized display strings when validating a draft.
String? _day(String? date) => date?.split('T').first;

String _displayDate(String? date, Translations t) {
  final day = _day(date);
  if (day == null || DateTime.tryParse(day) == null) return t.cycles.unknown;
  return formatHistoryDate(day, t.locale);
}

String _iso(DateTime date) => date.toIso8601String().split('T').first;

enum _Mode { history, start, edit, remove }

class CycleHistoryDialog extends ConsumerStatefulWidget {
  final String mediaId;
  final String title;
  final MediaType type;
  final String? cycleToken;
  final VoidCallback onChanged;

  const CycleHistoryDialog({
    super.key,
    required this.mediaId,
    required this.title,
    required this.type,
    this.cycleToken,
    required this.onChanged,
  });

  @override
  ConsumerState<CycleHistoryDialog> createState() => _CycleHistoryDialogState();
}

class _CycleHistoryDialogState extends ConsumerState<CycleHistoryDialog>
    with ServerDataState<CycleHistoryDialog> {
  static const _limit = 10;
  _Mode _mode = _Mode.history;
  _Page? _page;
  int _offset = 0;
  bool _busy = false;
  bool _reloadRequired = false;
  String? _notice;
  String? _error;
  bool _canUndo = false;
  _Cycle? _editing;
  _Json? _draft;
  MediaStatus? _status;
  String? _start;
  String? _end;
  final _form = GlobalKey<FormState>();
  final _returnFocus = FocusNode();
  final _cancelFocus = FocusNode();

  @override
  void dispose() {
    _returnFocus.dispose();
    _cancelFocus.dispose();
    super.dispose();
  }

  void _focusAfterTransition() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _busy) return;
      final target = _mode == _Mode.remove ? _cancelFocus : _returnFocus;
      if (target.context != null) target.requestFocus();
    });
  }

  String get _path =>
      '/api/media/${Uri.encodeComponent(widget.mediaId)}/cycles';
  Translations get _t => ref.read(tProvider);
  bool get _movie => widget.type == MediaType.movie;

  @override
  void initState() {
    super.initState();
    _load(0);
  }

  Future<void> _load(int offset) async {
    if (!isCurrentServerData || _busy) return;
    setState(() {
      _busy = true;
      _error = _notice = null;
    });
    try {
      final result = await ref
          .read(apiClientProvider)
          .requestJson<_Json>(
            _path,
            query: {'offset': offset, 'limit': _limit},
          );
      if (!isCurrentServerData) return;
      final page = _Page(result);
      final stale = _page == null
          ? result['token'] != widget.cycleToken
          : page.revision != _page!.revision;
      setState(() {
        _page = page;
        _offset = offset;
        _mode = _Mode.history;
        _reloadRequired = false;
        _canUndo = false;
      });
      if (stale) widget.onChanged();
    } catch (error) {
      if (!isCurrentServerData) return;
      setState(() => _error = _message(error, writing: false));
    } finally {
      if (isCurrentServerData) {
        setState(() => _busy = false);
        _focusAfterTransition();
      }
    }
  }

  String _message(Object error, {required bool writing}) {
    final t = _t.cycles;
    return switch (error) {
      ApiError(status: 401 || 403) => t.denied,
      ApiError(status: 404 || 405) => t.unavailable,
      ApiError(status: 409) => t.stale,
      ApiError(status: 400 || 422) => t.invalid,
      _ => writing ? t.unknownWrite : t.loadFailed,
    };
  }

  void _open(_Mode mode, [_Cycle? cycle]) {
    setState(() {
      _mode = mode;
      _notice = null;
      if (!_reloadRequired) _error = null;
      _editing = cycle;
      _draft = cycle == null
          ? null
          : jsonDecode(jsonEncode(cycle.progress)) as _Json;
      _status = cycle?.status;
      _start = mode == _Mode.start ? _iso(DateTime.now()) : cycle?.start;
      _end = cycle?.end;
    });
    _focusAfterTransition();
  }

  Future<void> _submit() async {
    if (!isCurrentServerData ||
        _busy ||
        _reloadRequired ||
        _mode == _Mode.history) {
      return;
    }
    if (_form.currentState?.validate() == false) return;
    final start = _day(_start);
    final end = _day(_end);
    if (start != null && end != null && start.compareTo(end) > 0) {
      setState(() => _error = _t.cycles.invalid);
      return;
    }
    _form.currentState?.save();
    final page = _page!;
    final mode = _mode;
    final path = switch (mode) {
      _Mode.start => _path,
      _Mode.edit => '$_path/${Uri.encodeComponent(_editing!.id)}',
      _Mode.remove => '$_path/${Uri.encodeComponent(page.current.id)}/remove',
      _Mode.history => throw StateError('No cycle action selected'),
    };
    final body = {
      ...page.guard,
      if (mode == _Mode.start) ...{'startedAt': _start, 'complete': _movie},
      if (mode == _Mode.edit) ...{
        'status': _status!.value,
        'startedAt': _start,
        'finishedAt': _end,
        'progress': _draft,
      },
    };
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = await ref
          .read(apiClientProvider)
          .requestJson<_Json>(
            path,
            method: mode == _Mode.edit ? 'PATCH' : 'POST',
            contentType: 'application/json',
            body: body,
          );
      if (!isCurrentServerData) return;
      final next = _Page(result);
      setState(() {
        _page = next;
        _offset = 0;
        _mode = _Mode.history;
        _editing = null;
        _draft = null;
        _canUndo = mode == _Mode.start;
        _notice = mode == _Mode.remove ? _t.cycles.removed : _t.cycles.saved;
      });
      _focusAfterTransition();
      widget.onChanged();
    } catch (error) {
      if (!isCurrentServerData) return;
      setState(() {
        _error = _message(error, writing: true);
        _reloadRequired =
            error is! ApiError || !{400, 422}.contains(error.status);
      });
      if (_reloadRequired) widget.onChanged();
    } finally {
      if (isCurrentServerData) setState(() => _busy = false);
    }
  }

  Future<void> _pickDate(String? value, ValueChanged<String?> write) async {
    final oldest = DateTime(1);
    final latest = DateTime(9999, 12, 31);
    final date = await showDatePicker(
      context: context,
      firstDate: oldest,
      lastDate: latest,
      initialDate: DateTime.tryParse(_day(value) ?? '') ?? DateTime.now(),
    );
    if (date != null && isCurrentServerData) setState(() => write(_iso(date)));
  }

  Widget _date(
    String label,
    String? value,
    ValueChanged<String?> write, {
    bool canClear = true,
  }) {
    return Row(
      spacing: Workspace.related,
      children: [
        Flexible(
          child: OutlinedButton(
            onPressed: () => _pickDate(value, write),
            child: Text('$label · ${_displayDate(value, _t)}'),
          ),
        ),
        if (canClear && value != null)
          IconButton(
            tooltip: _t.cycles.clear(label: label),
            icon: const Icon(Icons.clear),
            onPressed: () => setState(() => write(null)),
          ),
      ],
    );
  }

  String _repeatLabel(Translations t) => switch (widget.type) {
    MediaType.book || MediaType.manga => t.cycles.read,
    MediaType.game => t.cycles.play,
    MediaType.movie => t.cycles.watched,
    MediaType.tvshow => t.cycles.watch,
  };

  String _completionSummary(Translations t, int count) {
    final c = t.cycles;
    final summary = switch (widget.type) {
      MediaType.book || MediaType.manga => c.readCount(count: count),
      MediaType.tvshow || MediaType.movie => c.watchCount(count: count),
      MediaType.game => c.playCount(count: count),
    };
    return count > 1 ? c.includingRepeats(summary: summary) : summary;
  }

  List<Widget> _history(Translations t, _Page page) {
    final c = t.cycles;
    final th = TsundokuTheme.of(context);
    final current = page.current;
    final canStart =
        current.status == MediaStatus.completed ||
        current.status == MediaStatus.dropped && page.completed > 0;
    final canRemove =
        _offset == 0 && current.ordinal > 1 && page.past.isNotEmpty;
    final divider = Divider(height: Workspace.hairline, color: th.borderSubtle);
    return [
      divider,
      _summary(t, current, current: true),
      if (!canStart)
        Text(
          c.continueHint,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: th.textMuted,
          ),
        ),
      if (canStart || canRemove)
        Wrap(
          alignment: WrapAlignment.end,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: Workspace.related,
          runSpacing: Workspace.related,
          children: [
            if (canRemove)
              TsundokuButton(
                variant: ButtonVariant.ghost,
                onPressed: () => _open(_Mode.remove),
                child: Text(_canUndo ? c.undo : c.remove),
              ),
            if (canStart)
              FilledButton(
                onPressed: () => _open(_Mode.start),
                child: Text(_repeatLabel(t)),
              ),
          ],
        ),
      if (page.total > 0) ...[
        divider,
        TsundokuSectionHeader(c.earlier),
      ],
      // The server returns the most recent attempts first. Mutation replies
      // can include more rows than the dialog requests.
      for (final (index, cycle) in page.past.take(_limit).indexed) ...[
        if (index > 0) divider,
        _summary(t, cycle, editable: true),
      ],
      if (page.total > _limit || _offset > 0)
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          spacing: Workspace.related,
          runSpacing: Workspace.related,
          children: [
            if (_offset > 0)
              TextButton(
                onPressed: () => _load(_offset - _limit),
                child: Text(c.newer),
              ),
            if (_offset + _limit < page.total)
              TextButton(
                onPressed: () => _load(_offset + _limit),
                child: Text(c.older),
              ),
          ],
        ),
    ];
  }

  Widget _summary(
    Translations t,
    _Cycle cycle, {
    bool current = false,
    bool editable = false,
  }) {
    final c = t.cycles;
    final p = cycle.progress;
    final closed =
        cycle.status == MediaStatus.completed ||
        cycle.status == MediaStatus.dropped;
    final title = !current
        ? c.past(number: cycle.ordinal)
        : closed
        ? c.latest(number: cycle.ordinal)
        : c.current(number: cycle.ordinal);
    final dates = [
      if (!_movie || cycle.start != null)
        '${c.start} · ${_displayDate(cycle.start, t)}',
      if (_movie || closed || cycle.end != null)
        '${c.finish} · ${_displayDate(cycle.end, t)}',
    ];
    final th = TsundokuTheme.of(context);
    final type = Theme.of(context).textTheme;
    final muted = type.bodySmall?.copyWith(color: th.textMuted);
    final (icon, ink) = switch (cycle.status) {
      MediaStatus.completed => (Icons.check_circle_outline, th.success),
      MediaStatus.dropped => (Icons.stop_circle_outlined, th.warning),
      MediaStatus.inProgress => (Icons.play_circle_outline, th.roles.info),
      MediaStatus.onHold => (Icons.pause_circle_outline, th.textMuted),
      MediaStatus.planned => (Icons.schedule, th.textMuted),
    };

    return Column(
      key: ValueKey(cycle.id),
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: Workspace.tight,
      children: [
        Row(
          spacing: Workspace.related,
          children: [
            Expanded(
              child: Semantics(
                header: true,
                child: Wrap(
                  spacing: Workspace.field,
                  runSpacing: Workspace.tight,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      title,
                      style: current ? type.titleMedium : type.titleSmall,
                    ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      spacing: Workspace.tight,
                      children: [
                        Icon(icon, size: Workspace.iconSmall, color: ink),
                        Flexible(
                          child: Text(
                            statusLabel(cycle.status, t),
                            style: type.bodyMedium,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            if (editable)
              IconButton(
                tooltip: c.correct(number: cycle.ordinal),
                onPressed: () => _open(_Mode.edit, cycle),
                icon: const Icon(Icons.edit_outlined),
              ),
          ],
        ),
        Wrap(
          spacing: Workspace.inset,
          runSpacing: Workspace.tight,
          children: [for (final date in dates) Text(date, style: muted)],
        ),
        _CycleProgress(
          counters: _counters(p, t).toList(),
          fallback: _movie ? null : c.noData,
          details: t.stats.progress,
        ),
        if (p['watchedOn'] case final String platform)
          Text(platform, style: muted),
        if (p['dropNotes'] case final String notes) Text(notes),
      ],
    );
  }

  List<Widget> _actions(Translations t, _Page page) {
    final c = t.cycles;
    switch (_mode) {
      case _Mode.history:
        return _history(t, page);
      case _Mode.remove:
        return [
          Text(c.removeHint),
          _summary(t, page.current, current: true),
          Text(c.restore),
          _summary(t, page.past.first),
        ];
      case _Mode.start:
        return [
          _summary(t, page.current, current: true),
          Text(_movie ? c.filmHint : c.startHint),
          _date(
            _movie ? c.finish : c.start,
            _start,
            (date) => _start = date,
            canClear: false,
          ),
          if (_movie && _start == _day(page.current.end)) Text(c.sameDay),
        ];
      case _Mode.edit:
        return [
          Text(c.editHint),
          TsundokuSegmentedControl<MediaStatus>(
            expand: true,
            adaptive: true,
            showCheckmark: true,
            value: _status!,
            onChanged: (status) => setState(() => _status = status),
            options: [
              for (final status in [MediaStatus.completed, MediaStatus.dropped])
                SegmentedOption(
                  label: statusLabel(status, t),
                  value: status,
                ),
            ],
          ),
          _date(c.start, _start, (date) => _start = date),
          _date(c.finish, _end, (date) => _end = date),
          for (final field in _counters(_draft!, t))
            if (field.readOnly)
              Text('${field.label} · ${field.value}')
            else ...[
              Text(field.label),
              Semantics(
                label: field.label,
                child: TextFormField(
                  initialValue: field.data[field.key].toString(),
                  decoration: InputDecoration(
                    suffixText: field.total == null ? null : '/ ${field.total}',
                  ),
                  keyboardType: TextInputType.number,
                  autovalidateMode: AutovalidateMode.onUserInteraction,
                  validator: (raw) {
                    final n = int.tryParse(raw?.trim() ?? '');
                    if (n == field.original) return null;
                    if (n == null || n < 0 || n > (field.total ?? 2147483647)) {
                      return c.bounds;
                    }
                    return null;
                  },
                  onSaved: (value) =>
                      field.data[field.key] = int.parse(value!.trim()),
                ),
              ),
            ],
        ];
    }
  }

  Widget _confirmationActions(Translations t, String caption) {
    return Wrap(
      alignment: WrapAlignment.end,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: Workspace.related,
      runSpacing: Workspace.related,
      children: [
        TextButton(
          focusNode: _cancelFocus,
          onPressed: () => _open(_Mode.history),
          child: Text(t.common.cancel),
        ),
        if (!_reloadRequired)
          if (_mode == _Mode.remove)
            TsundokuButton(
              variant: ButtonVariant.danger,
              onPressed: _busy ? null : _submit,
              child: Text(caption),
            )
          else
            FilledButton(
              onPressed: _busy ? null : _submit,
              child: Text(_mode == _Mode.edit ? t.common.save : caption),
            ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(tProvider);
    final c = t.cycles;
    final th = TsundokuTheme.of(context);
    ref.watch(serverDataRevisionProvider);
    if (!isCurrentServerData) {
      return AlertDialog(
        content: Text(c.unavailable),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(t.common.close),
          ),
        ],
      );
    }
    final list = _mode == _Mode.history;
    final caption = switch (_mode) {
      _Mode.start => _repeatLabel(t),
      _Mode.remove => c.remove,
      _Mode.edit => c.editing(number: _editing!.ordinal),
      _Mode.history => c.heading,
    };
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): () {
          if (!_busy) Navigator.of(context).maybePop();
        },
      },
      child: _dialog(t, th, caption, list),
    );
  }

  Widget _dialog(Translations t, TsundokuTheme th, String caption, bool list) {
    final c = t.cycles;
    final type = Theme.of(context).textTheme;
    return PopScope<void>(
      canPop: list && !_busy,
      onPopInvokedWithResult: (popped, _) {
        if (!popped && !_busy && !list) _open(_Mode.history);
      },
      child: Dialog(
        backgroundColor: th.bgOverlay,
        insetPadding: const EdgeInsets.all(Workspace.field),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520, maxHeight: 680),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(
                  Workspace.inset,
                  Workspace.related,
                  Workspace.related,
                  Workspace.tight,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Semantics(
                        header: true,
                        child: Text(
                          caption,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: type.titleLarge,
                        ),
                      ),
                    ),
                    IconButton(
                      focusNode: _returnFocus,
                      tooltip: list ? t.common.close : t.common.back,
                      onPressed: _busy
                          ? null
                          : () => Navigator.of(context).maybePop(),
                      icon: Icon(list ? Icons.close : Icons.arrow_back),
                    ),
                  ],
                ),
              ),
              if (_busy)
                LinearProgressIndicator(semanticsLabel: t.common.loading),
              Flexible(
                child: SingleChildScrollView(
                  key: ValueKey((_mode, _offset)),
                  padding: const EdgeInsets.fromLTRB(
                    Workspace.inset,
                    Workspace.related,
                    Workspace.inset,
                    Workspace.inset,
                  ),
                  child: AbsorbPointer(
                    absorbing: _busy,
                    child: ExcludeFocus(
                      excluding: _busy,
                      child: Form(
                        key: _form,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          spacing: Workspace.field,
                          children: [
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              spacing: Workspace.tight,
                              children: [
                                Tooltip(
                                  message: widget.title,
                                  excludeFromSemantics: true,
                                  child: Text(
                                    widget.title,
                                    style: type.titleSmall,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                if (list && !_reloadRequired && _page != null)
                                  Text(
                                    _completionSummary(t, _page!.completed),
                                    style: type.bodyMedium?.copyWith(
                                      color: th.textMuted,
                                    ),
                                  ),
                              ],
                            ),
                            if (_notice != null)
                              Semantics(
                                liveRegion: true,
                                child: Text(_notice!),
                              ),
                            if (!_reloadRequired && _page != null)
                              ..._actions(t, _page!),
                            if (_error != null) ...[
                              Semantics(liveRegion: true, child: Text(_error!)),
                              if (_reloadRequired || list)
                                OutlinedButton(
                                  onPressed: () => _load(0),
                                  child: Text(
                                    _mode == _Mode.edit
                                        ? c.dismissDraft
                                        : _reloadRequired
                                        ? c.reload
                                        : t.common.retry,
                                  ),
                                ),
                            ],
                            if (!list) _confirmationActions(t, caption),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// A long season or volume breakdown should not push the next action dozens
// of rows below the fold. Editing always shows the complete snapshot.
class _CycleProgress extends StatefulWidget {
  const _CycleProgress({
    required this.counters,
    required this.fallback,
    required this.details,
  });

  final List<_Counter> counters;
  final String? fallback;
  final String details;

  @override
  State<_CycleProgress> createState() => _CycleProgressState();
}

class _CycleProgressState extends State<_CycleProgress> {
  static const _preview = 3;
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final counters = widget.counters;
    if (counters.isEmpty) {
      return widget.fallback == null
          ? const SizedBox.shrink()
          : Text(widget.fallback!);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: Workspace.related,
      children: [
        Wrap(
          spacing: Workspace.inset,
          runSpacing: Workspace.tight,
          children: [
            for (final field in _expanded ? counters : counters.take(_preview))
              Text(
                '${field.label} · ${field.value}',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
          ],
        ),
        if (counters.length > _preview)
          DisclosureButton(
            label: widget.details,
            expanded: _expanded,
            onPressed: () => setState(() => _expanded = !_expanded),
          ),
      ],
    );
  }
}

class _Counter {
  final _Json data;
  final String key;
  final String label;
  final int? total;
  final int original;
  final bool readOnly;
  _Counter(
    this.data,
    this.key,
    this.label,
    this.original, {
    this.total,
    this.readOnly = false,
  });

  String get value => total == null ? '$original' : '$original / $total';
}

Iterable<_Counter> _counters(_Json progress, Translations t) sync* {
  final c = t.cycles;
  final descriptions = <String, (String, String?)>{
    'currentPage': (c.pages, 'totalPages'),
    'currentChapter': (c.chapters, 'totalChapters'),
    'currentVolume': (c.volumes, 'totalVolumes'),
    'currentEpisode': (c.episodes, 'totalEpisodes'),
    'hoursPlayed': (
      progress['cumulativeHours'] == true ? c.steam : c.hours,
      null,
    ),
    'durationMinutes': (c.duration, null),
    'episodeDurationMinutes': (c.episodeLength, null),
  };
  Iterable<_Counter> counters(_Json values, String prefix) sync* {
    for (final entry in descriptions.entries) {
      final number = values[entry.key];
      if (number is! int) continue;
      final (label, totalKey) = entry.value;
      final total = values[totalKey] as int?;
      yield _Counter(
        values,
        entry.key,
        '$prefix$label',
        number,
        total: total != null && total > 0 ? total : null,
        readOnly:
            entry.key.endsWith('Minutes') ||
            entry.key == 'hoursPlayed' && values['cumulativeHours'] == true,
      );
    }
  }

  yield* counters(progress, '');
  for (final season
      in (progress['seasons'] as List? ?? const []).cast<_Json>()) {
    yield* counters(season, '${c.season(number: season['number'] as int)} · ');
  }
  for (final volume
      in (progress['volumes'] as List? ?? const []).cast<_Json>()) {
    yield* counters(volume, '${c.volume(number: volume['number'] as int)} · ');
  }
}
