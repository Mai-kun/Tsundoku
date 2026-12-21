import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../entities/media/model/media_labels.dart' show statusLabel;
import '../../shared/api/api.dart';
import '../../shared/api/server_session.dart';
import '../../shared/i18n/index.dart';
import '../../shared/theme/tsundoku_tokens.dart';
import '../../shared/types/enums.dart';
import '../../shared/ui/button.dart';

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

String _day(String? date, Translations t) =>
    date == null ? t.cycles.unknown : date.split('T').first;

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

  @override
  void dispose() {
    _returnFocus.dispose();
    super.dispose();
  }

  // This action survives transitions, including removal of the originating row.
  void _focusHeader() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_busy && _returnFocus.context != null) {
        _returnFocus.requestFocus();
      }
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
      if (isCurrentServerData) setState(() => _busy = false);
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
    _focusHeader();
  }

  Future<void> _submit() async {
    if (!isCurrentServerData ||
        _busy ||
        _reloadRequired ||
        _mode == _Mode.history) {
      return;
    }
    if (_form.currentState?.validate() == false) return;
    if (_start != null &&
        _end != null &&
        _day(_start, _t).compareTo(_day(_end, _t)) > 0) {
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
      _focusHeader();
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
      initialDate: DateTime.tryParse(_day(value, _t)) ?? DateTime.now(),
    );
    if (date != null && isCurrentServerData) setState(() => write(_iso(date)));
  }

  Widget _date(
    String label,
    String? value,
    ValueChanged<String?> write, {
    bool canClear = true,
  }) {
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        OutlinedButton(
          onPressed: () => _pickDate(value, write),
          child: Text('$label · ${_day(value, _t)}'),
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

  List<Widget> _history(Translations t, _Page page) {
    final c = t.cycles;
    final current = page.current;
    final canStart =
        current.status == MediaStatus.completed ||
        current.status == MediaStatus.dropped && page.completed > 0;
    final canRemove =
        _offset == 0 && current.ordinal > 1 && page.past.isNotEmpty;
    return [
      Text(
        c.count(count: page.completed),
        style: Theme.of(context).textTheme.titleMedium,
      ),
      _summary(t, current, current: true),
      if (canStart)
        FilledButton(
          onPressed: () => _open(_Mode.start),
          child: Text(_repeatLabel(t)),
        )
      else
        Text(c.continueHint),
      if (canRemove)
        TextButton(
          onPressed: () => _open(_Mode.remove),
          child: Text(_canUndo ? c.undo : c.remove),
        ),
      if (page.total > 0)
        Semantics(
          header: true,
          child: Text(
            c.earlier,
            style: Theme.of(context).textTheme.titleMedium,
          ),
        ),
      // Mutation responses can include more rows than the dialog requests.
      for (final cycle in page.past.take(_limit))
        _summary(t, cycle, editable: true),
      if (page.total > _limit || _offset > 0)
        Wrap(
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
    final title = current
        ? cycle.ordinal == 1
              ? c.first
              : c.current(number: cycle.ordinal)
        : c.past(number: cycle.ordinal);
    final counters = _counters(
      p,
      t,
    ).map((field) => '${field.label} · ${field.value}').toList();
    final dates = [
      if (!_movie || cycle.start != null)
        '${c.start} · ${_day(cycle.start, t)}',
      '${c.finish} · ${_day(cycle.end, t)}',
    ];
    final th = TsundokuTheme.of(context);
    final type = Theme.of(context).textTheme;
    final (icon, ink) = switch (cycle.status) {
      MediaStatus.completed => (Icons.check_circle_outline, th.success),
      MediaStatus.dropped => (Icons.stop_circle_outlined, th.warning),
      MediaStatus.inProgress => (Icons.play_circle_outline, th.roles.info),
      MediaStatus.onHold => (Icons.pause_circle_outline, th.textMuted),
      MediaStatus.planned => (Icons.schedule, th.textMuted),
    };

    return Container(
      padding: EdgeInsets.symmetric(vertical: th.gap),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: th.borderSubtle)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            header: true,
            child: Row(
              children: [
                Icon(icon, size: Workspace.icon, color: ink),
                const SizedBox(width: Workspace.related),
                Expanded(
                  child: Text(
                    '$title · ${statusLabel(cycle.status, t)}',
                    style: current ? type.titleMedium : type.titleSmall,
                  ),
                ),
              ],
            ),
          ),
          if (current &&
              cycle.status != MediaStatus.completed &&
              _page!.completed > 0)
            Text(c.previous),
          const SizedBox(height: 8),
          Text(
            dates.join('\n'),
            style: type.bodySmall?.copyWith(color: th.textMuted),
          ),
          if (counters.isNotEmpty)
            Text(counters.join('\n'), style: type.bodyMedium),
          if (counters.isEmpty && !_movie) Text(c.noData),
          if (p['watchedOn'] case final String platform) Text(platform),
          if (p['dropNotes'] case final String notes) Text(notes),
          if (editable)
            TextButton(
              onPressed: () => _open(_Mode.edit, cycle),
              child: Text(c.correct(number: cycle.ordinal)),
            ),
        ],
      ),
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
          if (_movie && _start == _day(page.current.end, t)) Text(c.sameDay),
        ];
      case _Mode.edit:
        return [
          Text(c.editHint),
          Wrap(
            spacing: 8,
            children: [
              for (final status in [MediaStatus.completed, MediaStatus.dropped])
                ChoiceChip(
                  label: Text(statusLabel(status, t)),
                  selected: _status == status,
                  onSelected: (_) => setState(() => _status = status),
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
    return PopScope<void>(
      canPop: list && !_busy,
      onPopInvokedWithResult: (popped, _) {
        if (!popped && !_busy && !list) _open(_Mode.history);
      },
      child: Dialog(
        backgroundColor: th.bgOverlay,
        insetPadding: const EdgeInsets.all(12),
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
                          style: Theme.of(context).textTheme.titleMedium,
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
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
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
                            Text(
                              widget.title,
                              style: TextStyle(color: th.textMuted),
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
                            if (!list && !_reloadRequired)
                              if (_mode == _Mode.remove)
                                TsundokuButton(
                                  variant: ButtonVariant.danger,
                                  onPressed: _busy ? null : _submit,
                                  child: Text(caption),
                                )
                              else
                                FilledButton(
                                  onPressed: _busy ? null : _submit,
                                  child: Text(
                                    _mode == _Mode.edit
                                        ? t.common.save
                                        : caption,
                                  ),
                                ),
                            if (!list)
                              TextButton(
                                onPressed: () => _open(_Mode.history),
                                child: Text(t.common.cancel),
                              ),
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
