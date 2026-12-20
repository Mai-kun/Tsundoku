library;

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import 'package:tsundoku_flutter/shared/api/api.dart';
import 'package:tsundoku_flutter/shared/i18n/generated/legacy_features.g.dart'
    as legacy;
import 'package:tsundoku_flutter/shared/i18n/index.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_theme.dart';
import 'package:tsundoku_flutter/shared/types/dtos.dart';
import 'package:tsundoku_flutter/shared/types/import_file_report.dart';
import 'package:tsundoku_flutter/shared/ui/modal.dart';
import 'package:tsundoku_flutter/shared/ui/popover_menu.dart';
import 'package:tsundoku_flutter/shared/ui/tsundoku_image.dart';
import 'package:tsundoku_flutter/shared/ui/tsundoku_scroll.dart';

typedef PreviewCommitCallback = Future<void> Function(
  List<ParsedMediaItemDto> selectedItems, {
  int? totalPreviewCount,
  List<ParsedMediaItemDto>? skippedItems,
});

const Color _cBg = Color(0xFF0B0D14);
const Color _cPanel = Color(0xFF121624);
const Color _cPanel2 = Color(0xFF171C2E);
const Color _cLine = Color(0xFF262D45);
const Color _cTx = Color(0xFFEEF0F8);
const Color _cTx2 = Color(0xFFAAB1C8);
const Color _cAc = Color(0xFF6D5EFC);
const Color _cAc2 = Color(0xFF8B7FFF);
const Color _cOk = Color(0xFF4ADE9B);
const Color _cWarn = Color(0xFFFBBF24);
const Color _cBad = Color(0xFFFB7185);
const Color _cInfo = Color(0xFF38BDF8);

enum PreviewMediaKind {
  game,
  video,
  reading,
  mixed;

  static PreviewMediaKind fromItemType(String type) {
    switch (type.trim().toLowerCase()) {
      case 'game':
        return PreviewMediaKind.game;
      case 'anime':
      case 'movie':
      case 'tvshow':
      case 'tv':
        return PreviewMediaKind.video;
      case 'manga':
      case 'book':
      case 'light_novel':
      case 'lightnovel':
      default:
        return PreviewMediaKind.reading;
    }
  }
}

enum TargetStatus {
  reading(1, _cInfo),
  postponed(3, _cWarn),
  planned(0, _cAc2),
  completed(2, _cOk),
  dropped(4, _cBad);

  const TargetStatus(this.statusValue, this.color);
  final int statusValue;
  final Color color;

  String labelFor(PreviewMediaKind kind, Translations t) {
    final s = t.importModal.preview.statuses;
    return switch ((kind, this)) {
      (PreviewMediaKind.game, TargetStatus.reading) => s.game.inProgress,
      (PreviewMediaKind.game, TargetStatus.completed) => s.game.completed,
      (PreviewMediaKind.game, TargetStatus.planned) => s.game.planned,
      (PreviewMediaKind.game, TargetStatus.postponed) => s.game.onHold,
      (PreviewMediaKind.game, TargetStatus.dropped) => s.game.dropped,
      (PreviewMediaKind.video, TargetStatus.reading) => s.video.inProgress,
      (PreviewMediaKind.video, TargetStatus.completed) => s.video.completed,
      (PreviewMediaKind.video, TargetStatus.planned) => s.video.planned,
      (PreviewMediaKind.video, TargetStatus.postponed) => s.video.onHold,
      (PreviewMediaKind.video, TargetStatus.dropped) => s.video.dropped,
      (PreviewMediaKind.reading, TargetStatus.reading) => s.reading.inProgress,
      (PreviewMediaKind.reading, TargetStatus.completed) => s.reading.completed,
      (PreviewMediaKind.reading, TargetStatus.planned) => s.reading.planned,
      (PreviewMediaKind.reading, TargetStatus.postponed) => s.reading.onHold,
      (PreviewMediaKind.reading, TargetStatus.dropped) => s.reading.dropped,
      (PreviewMediaKind.mixed, TargetStatus.reading) => s.mixed.inProgress,
      (PreviewMediaKind.mixed, TargetStatus.completed) => s.mixed.completed,
      (PreviewMediaKind.mixed, TargetStatus.planned) => s.mixed.planned,
      (PreviewMediaKind.mixed, TargetStatus.postponed) => s.mixed.onHold,
      (PreviewMediaKind.mixed, TargetStatus.dropped) => s.mixed.dropped,
    };
  }

  static TargetStatus fromStatusValue(int value) {
    return switch (value) {
      1 => TargetStatus.reading,
      2 => TargetStatus.completed,
      3 => TargetStatus.postponed,
      4 => TargetStatus.dropped,
      _ => TargetStatus.planned,
    };
  }
}

enum _NewFilter { all, onlyNew, inLibrary, needsClarification }

enum _ImportPreset { all, read, none }

enum _ImportSort { byDefault, byTitle, bySite }

String _buildSubtitle(ParsedMediaItemDto item, Translations t) {
  final parts = <String>[];
  final alt = (item.originalTitle ?? item.romajiTitle)?.trim();
  if (alt != null &&
      alt.isNotEmpty &&
      alt.toLowerCase() != item.title.trim().toLowerCase()) {
    parts.add(alt);
  } else if (item.author != null && item.author!.trim().isNotEmpty) {
    parts.add(item.author!.trim());
  }

  final progress = item.currentProgress;
  final total = item.totalCount;
  final type = item.type.toLowerCase();
  final p = t.importModal.preview;
  if (type == 'game') {
    final playtimeMinutes = item.playtimeMinutes;
    if (playtimeMinutes != null && playtimeMinutes > 0) {
      final hours = playtimeMinutes / 60.0;
      parts.add(
        p.hoursShort(
          hours: hours.toStringAsFixed(
            playtimeMinutes >= 600 || playtimeMinutes % 60 == 0 ? 0 : 1,
          ),
        ),
      );
    } else if (progress != null && progress > 0) {
      parts.add(p.hoursShort(hours: progress.toString()));
    } else if (item.status == 0 || item.status == 4) {
      parts.add(p.notStarted);
    }
  } else {
    final unit = (type == 'manga' || type == 'book')
        ? p.chapterPrefix
        : p.episodePrefix;
    if (total != null && total > 0 && progress != null && progress > 0) {
      parts.add(p.progressOfTotal(unit: unit, count: progress, total: total));
    } else if (progress != null && progress > 0) {
      parts.add('$unit $progress');
    } else if (total != null && total > 0) {
      parts.add(p.progressOfTotal(unit: unit, count: 0, total: total));
    } else if (item.status == 0 || item.status == 4) {
      parts.add(p.notStarted);
    }
  }

  if (item.score != null && item.score! > 0) {
    parts.add('★ ${item.score}');
  }
  return parts.join(' · ');
}

class _PreviewEntry {
  final String key;
  final ParsedMediaItemDto item;
  final String groupName;
  final double hue;
  final Color gradStart;
  final Color gradEnd;

  const _PreviewEntry({
    required this.key,
    required this.item,
    required this.groupName,
    required this.hue,
    required this.gradStart,
    required this.gradEnd,
  });

  bool get isExisting =>
      item.isExistingInLibrary || item.duplicateStatus == 'ExactMatch';
}

/// Preview import groups, adjust target statuses, and choose which titles to import.
class ImportPreviewModal extends ConsumerStatefulWidget {
  final bool isOpen;
  final ImportPreviewResponseDto? preview;
  final bool initialSkipDuplicates;
  final VoidCallback onClose;
  final PreviewCommitCallback onConfirmCommit;
  final VoidCallback? onReplaceFile;
  final void Function(String folder, bool create)? onCustomListChanged;

  const ImportPreviewModal({
    super.key,
    required this.isOpen,
    required this.preview,
    this.initialSkipDuplicates = true,
    required this.onClose,
    required this.onConfirmCommit,
    this.onReplaceFile,
    this.onCustomListChanged,
  });

  @override
  ConsumerState<ImportPreviewModal> createState() => _ImportPreviewModalState();
}

class _ImportPreviewModalState extends ConsumerState<ImportPreviewModal> {
  static final Map<String, TargetStatus> _defaultGroupMapping = {
    for (final entry in legacy.importStatusByGroup.entries)
      entry.key: TargetStatus.values.byName(entry.value),
  };

  static const Set<String> _readGroupNamesLower = {
    ...legacy.importCompletedGroups,
  };

  final TextEditingController _searchController = TextEditingController();
  final TsundokuSmoothScrollController _sideScrollController =
      TsundokuSmoothScrollController();
  final TsundokuSmoothScrollController _listScrollController =
      TsundokuSmoothScrollController();
  final OverlayPortalController _lightboxPortal = OverlayPortalController();

  List<_PreviewEntry> _entries = const <_PreviewEntry>[];
  List<String> _groupNames = const <String>[];
  final Map<String, int> _groupCounts = <String, int>{};
  final Map<String, TargetStatus> _mapping = <String, TargetStatus>{};
  final Map<String, PreviewMediaKind> _groupKinds =
      <String, PreviewMediaKind>{};
  final List<MapEntry<String, int>> _siteCounts = <MapEntry<String, int>>[];
  PreviewMediaKind _previewMediaKind = PreviewMediaKind.reading;

  final Set<String> _selectedKeys = <String>{};
  final Set<String> _foldersWithoutList = {};
  final Map<String, String> _resolutionActions = <String, String>{};

  String _searchQuery = '';
  String? _selectedSite;
  String? _selectedGroup;
  _NewFilter _newFilter = _NewFilter.all;
  _ImportSort _sort = _ImportSort.byDefault;
  bool _hasStandardReadGroup = false;

  String? _lightboxUrl;
  String? _lightboxTitle;

  bool _committing = false;
  bool _showFileReport = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    configureTsundokuImageCache();
    _syncFromPreview();
  }

  @override
  void didUpdateWidget(covariant ImportPreviewModal oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.isOpen && _lightboxPortal.isShowing) {
      _lightboxPortal.hide();
      _lightboxUrl = null;
      _lightboxTitle = null;
    }
    if (!identical(oldWidget.preview, widget.preview) ||
        (!oldWidget.isOpen && widget.isOpen)) {
      _syncFromPreview();
    }
  }

  @override
  void dispose() {
    if (_lightboxPortal.isShowing) {
      _lightboxPortal.hide();
    }
    _searchController.dispose();
    _sideScrollController.dispose();
    _listScrollController.dispose();
    super.dispose();
  }

  void _openCoverLightbox(String url, String title) {
    if (url.trim().isEmpty) return;
    setState(() {
      _lightboxUrl = url;
      _lightboxTitle = title;
    });
    if (!_lightboxPortal.isShowing) {
      _lightboxPortal.show();
    }
  }

  void _closeCoverLightbox() {
    if (_lightboxPortal.isShowing) {
      _lightboxPortal.hide();
    }
    setState(() {
      _lightboxUrl = null;
      _lightboxTitle = null;
    });
  }

  String _groupNameFor(ParsedMediaItemDto item) {
    final folder = item.folderName?.trim();
    if (item.isCustomFolder == true && folder != null && folder.isNotEmpty) {
      return folder;
    }
    final name = item.sourceListName.trim();
    return name.isNotEmpty
        ? name
        : ref.read(tProvider).importModal.preview.unnamedList;
  }

  static bool _isReadGroupName(String groupName) =>
      _readGroupNamesLower.contains(groupName.trim().toLowerCase());

  void _syncFromPreview() {
    final preview = widget.preview;
    final report = preview?.fileReport;
    _showFileReport = report != null &&
        (report.rejectedCount > 0 || preview!.items.isEmpty);
    _searchQuery = '';
    _searchController.clear();
    _selectedSite = null;
    _selectedGroup = null;
    _newFilter = _NewFilter.all;
    _sort = _ImportSort.byDefault;
    _committing = false;
    _error = null;
    _selectedKeys.clear();
    _foldersWithoutList.clear();
    _resolutionActions.clear();
    _groupCounts.clear();
    _mapping.clear();
    _groupKinds.clear();
    _siteCounts.clear();

    if (preview == null) {
      _entries = const <_PreviewEntry>[];
      _groupNames = const <String>[];
      _hasStandardReadGroup = false;
      _previewMediaKind = PreviewMediaKind.reading;
      return;
    }

    final usedKeys = <String>{};
    final nextEntries = <_PreviewEntry>[];
    final byGroup = <String, List<_PreviewEntry>>{};
    final bySite = <String, int>{};

    for (var i = 0; i < preview.items.length; i++) {
      final item = preview.items[i];
      var key = item.previewId.isNotEmpty
          ? item.previewId
          : '${i}_${item.type}_${item.title}';
      if (!usedKeys.add(key)) {
        key = '${key}_$i';
        usedKeys.add(key);
      }
      final groupName = _groupNameFor(item);
      final hue = ((i * 47) % 360).toDouble();
      final entry = _PreviewEntry(
        key: key,
        item: item,
        groupName: groupName,
        hue: hue,
        gradStart: HSLColor.fromAHSL(1, hue, .55, .42).toColor(),
        gradEnd: HSLColor.fromAHSL(1, (hue + 40) % 360, .5, .28).toColor(),
      );
      nextEntries.add(entry);
      byGroup.putIfAbsent(groupName, () => <_PreviewEntry>[]).add(entry);
      _groupCounts[groupName] = (_groupCounts[groupName] ?? 0) + 1;

      final site = (item.sourceSiteName ?? '').trim();
      if (site.isNotEmpty) {
        bySite[site] = (bySite[site] ?? 0) + 1;
      }

      if (item.duplicateStatus == 'ProbableDuplicate') {
        _resolutionActions[key] = item.resolutionAction ?? 'Clarify';
      }
    }

    _entries = nextEntries;
    _groupNames = byGroup.keys.toList();
    _hasStandardReadGroup = _groupNames.any(_isReadGroupName);
    _previewMediaKind = _resolveMediaKind(
      _entries,
      providerFallback: preview.provider,
    );

    for (final g in _groupNames) {
      _groupKinds[g] = _resolveMediaKind(
        byGroup[g]!,
        providerFallback: preview.provider,
      );
      final preset = _defaultGroupMapping[g.trim().toLowerCase()];
      if (preset != null) {
        _mapping[g] = preset;
      } else {
        final statusCounts = <int, int>{};
        for (final e in byGroup[g]!) {
          statusCounts[e.item.status] = (statusCounts[e.item.status] ?? 0) + 1;
        }
        final dominant = statusCounts.entries
            .reduce((a, b) => a.value >= b.value ? a : b)
            .key;
        _mapping[g] = TargetStatus.fromStatusValue(dominant);
      }
    }

    if (preview.countsBySite.isNotEmpty) {
      for (final e in preview.countsBySite.entries) {
        if (e.key.trim().isNotEmpty) _siteCounts.add(e);
      }
    } else {
      final sortedSites = bySite.entries.toList()
        ..sort((a, b) => a.key.compareTo(b.key));
      _siteCounts.addAll(sortedSites);
    }

    _applyPreset(_ImportPreset.read, notify: false);
  }

  static PreviewMediaKind _resolveMediaKind(
    Iterable<_PreviewEntry> entries, {
    String? providerFallback,
  }) {
    final kinds = <PreviewMediaKind>{};
    for (final e in entries) {
      kinds.add(PreviewMediaKind.fromItemType(e.item.type));
      if (kinds.length > 1) return PreviewMediaKind.mixed;
    }
    if (kinds.length == 1) return kinds.first;

    switch ((providerFallback ?? '').trim().toLowerCase()) {
      case 'steam':
        return PreviewMediaKind.game;
      case 'anixart':
      case 'letterboxd':
        return PreviewMediaKind.video;
      default:
        return PreviewMediaKind.reading;
    }
  }

  bool _matchesDefaultRead(_PreviewEntry entry) {
    if (_hasStandardReadGroup) {
      return _isReadGroupName(entry.groupName);
    }
    return entry.item.status == TargetStatus.completed.statusValue;
  }

  void _applyPreset(_ImportPreset preset, {bool notify = true}) {
    void update() {
      _selectedKeys.clear();
      for (final e in _entries) {
        if (widget.initialSkipDuplicates && e.isExisting) continue;
        if (e.item.duplicateStatus == 'ProbableDuplicate' &&
            _resolutionActions[e.key] == 'Skip') {
          continue;
        }
        if (preset == _ImportPreset.all ||
            (preset == _ImportPreset.read && _matchesDefaultRead(e))) {
          _selectedKeys.add(e.key);
        }
      }
    }

    if (notify) {
      setState(update);
    } else {
      update();
    }
  }

  List<_PreviewEntry> _filteredEntries() {
    final query = _searchQuery.trim().toLowerCase();
    final v = _entries.where((entry) {
      final item = entry.item;
      if (_selectedGroup != null && entry.groupName != _selectedGroup) {
        return false;
      }
      if (_selectedSite != null &&
          (item.sourceSiteName ?? '').trim() != _selectedSite) {
        return false;
      }
      if (_newFilter == _NewFilter.onlyNew &&
          (entry.isExisting || item.duplicateStatus == 'ProbableDuplicate')) {
        return false;
      }
      if (_newFilter == _NewFilter.inLibrary && !entry.isExisting) return false;
      if (_newFilter == _NewFilter.needsClarification &&
          item.duplicateStatus != 'ProbableDuplicate') {
        return false;
      }
      if (query.isNotEmpty) {
        final inTitle = item.title.toLowerCase().contains(query);
        final inOrig = (item.originalTitle ?? '').toLowerCase().contains(query);
        final inRomaji = (item.romajiTitle ?? '').toLowerCase().contains(query);
        final inAuthor = (item.author ?? '').toLowerCase().contains(query);
        final inMatched = (item.matchedLibraryTitle ?? '')
            .toLowerCase()
            .contains(query);
        if (!inTitle && !inOrig && !inRomaji && !inAuthor && !inMatched) {
          return false;
        }
      }
      return true;
    }).toList();

    switch (_sort) {
      case _ImportSort.byTitle:
        v.sort(
          (a, b) =>
              a.item.title.toLowerCase().compareTo(b.item.title.toLowerCase()),
        );
      case _ImportSort.bySite:
        v.sort(
          (a, b) => (a.item.sourceSiteName ?? '').compareTo(
            b.item.sourceSiteName ?? '',
          ),
        );
      case _ImportSort.byDefault:
        break;
    }
    return v;
  }

  bool? _stateOf(Iterable<_PreviewEntry> list) {
    if (list.isEmpty) return false;
    var selectedCount = 0;
    var total = 0;
    for (final e in list) {
      total++;
      if (_selectedKeys.contains(e.key)) selectedCount++;
    }
    if (selectedCount == 0) return false;
    return selectedCount == total ? true : null;
  }

  int _groupSelectedCount(String groupName) => _entries
      .where((e) => e.groupName == groupName && _selectedKeys.contains(e.key))
      .length;

  void _toggleGroupSelection(String groupName) {
    final groupEntries = _entries.where((e) => e.groupName == groupName);
    final select = _stateOf(groupEntries) != true;
    setState(() {
      for (final e in groupEntries) {
        if (select) {
          _selectedKeys.add(e.key);
          if (e.item.duplicateStatus == 'ProbableDuplicate' &&
              (_resolutionActions[e.key] == null ||
                  _resolutionActions[e.key] == 'Skip')) {
            _resolutionActions[e.key] = 'Clarify';
          }
        } else {
          _selectedKeys.remove(e.key);
          if (e.item.duplicateStatus == 'ProbableDuplicate') {
            _resolutionActions[e.key] = 'Skip';
          }
        }
      }
    });
  }

  void _toggleVisible(List<_PreviewEntry> visible) {
    final select = _stateOf(visible) != true;
    setState(() {
      for (final e in visible) {
        if (select) {
          _selectedKeys.add(e.key);
          if (e.item.duplicateStatus == 'ProbableDuplicate' &&
              (_resolutionActions[e.key] == null ||
                  _resolutionActions[e.key] == 'Skip')) {
            _resolutionActions[e.key] = 'Clarify';
          }
        } else {
          _selectedKeys.remove(e.key);
          if (e.item.duplicateStatus == 'ProbableDuplicate') {
            _resolutionActions[e.key] = 'Skip';
          }
        }
      }
    });
  }

  void _toggleEntry(String key) {
    setState(() {
      final entry = _entries.where((e) => e.key == key).firstOrNull;
      if (_selectedKeys.contains(key)) {
        _selectedKeys.remove(key);
        if (entry?.item.duplicateStatus == 'ProbableDuplicate') {
          _resolutionActions[key] = 'Skip';
        }
      } else {
        _selectedKeys.add(key);
        if (entry?.item.duplicateStatus == 'ProbableDuplicate' &&
            (_resolutionActions[key] == null ||
                _resolutionActions[key] == 'Skip')) {
          _resolutionActions[key] = 'Clarify';
        }
      }
    });
  }

  void _setResolutionAction(String key, String action) {
    setState(() {
      _resolutionActions[key] = action;
      if (action == 'Skip') {
        _selectedKeys.remove(key);
      } else {
        _selectedKeys.add(key);
      }
    });
  }

  void _applyBulkResolutionAction(List<_PreviewEntry> visible, String action) {
    setState(() {
      for (final e in visible) {
        if (e.item.duplicateStatus != 'ProbableDuplicate') continue;
        _resolutionActions[e.key] = action;
        if (action == 'Skip') {
          _selectedKeys.remove(e.key);
        } else {
          _selectedKeys.add(e.key);
        }
      }
    });
  }

  void _resetFilters() {
    setState(() {
      _searchQuery = '';
      _searchController.clear();
      _selectedSite = null;
      _selectedGroup = null;
      _newFilter = _NewFilter.all;
    });
  }

  Map<String, int> get _selectedBySite {
    final map = <String, int>{};
    for (final e in _entries) {
      if (!_selectedKeys.contains(e.key)) continue;
      final site = (e.item.sourceSiteName ?? '').trim();
      final label = site.isNotEmpty ? site : e.item.sourceProvider;
      if (label.isNotEmpty) {
        map[label] = (map[label] ?? 0) + 1;
      }
    }
    return map;
  }

  Future<void> _handleCommit() async {
    if (_committing || _selectedKeys.isEmpty) return;

    final selected = _entries.where((e) => _selectedKeys.contains(e.key)).map((
      e,
    ) {
      final target = _mapping[e.groupName];
      final action = _resolutionActions[e.key];
      return e.item.copyWith(
        status: target?.statusValue ?? e.item.status,
        resolutionAction: action,
      );
    }).toList();

    final skipped = _entries
        .where(
          (e) =>
              !_selectedKeys.contains(e.key) &&
              (e.isExisting || e.item.duplicateStatus == 'ProbableDuplicate'),
        )
        .map((e) => e.item.copyWith(resolutionAction: 'Skip'))
        .toList();

    setState(() {
      _committing = true;
      _error = null;
    });

    try {
      await widget.onConfirmCommit(
        selected,
        totalPreviewCount: widget.preview?.totalCount,
        skippedItems: skipped,
      );
    } catch (caught) {
      if (mounted) {
        setState(() {
          _error = TsundokuApi.errorMessage(caught, ref.read(i18nProvider));
        });
      }
    } finally {
      if (mounted) {
        setState(() => _committing = false);
      }
    }
  }

  static IconData _iconForType(String type) {
    switch (type.toLowerCase()) {
      case 'game':
        return LucideIcons.gamepad2;
      case 'movie':
        return LucideIcons.film;
      case 'tvshow':
        return LucideIcons.tv;
      case 'manga':
        return LucideIcons.bookMarked;
      case 'book':
      default:
        return LucideIcons.bookOpen;
    }
  }

  String _fileSummary(Translations t, ImportFileReport report) =>
      t.importsFlow.summary(
        total: report.sourceCount,
        accepted: report.acceptedCount,
        rejected: report.rejectedCount,
      );

  Widget _buildFileReport(Translations t, ImportFileReport report) {
    final copy = t.importsFlow;
    final json = report.format == 'json';
    String rowLabel(int position, String code) {
      final reason = switch (code) {
        'invalidRecord' => copy.invalidRecord,
        'missingTitle' => copy.missingTitle,
        'unknownType' => copy.unknownType,
        _ => copy.invalidRow,
      };
      return json
          ? copy.json(position: position, reason: reason)
          : copy.csv(position: position, reason: reason);
    }

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Text(copy.report, style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 8),
        Text(_fileSummary(t, report), style: const TextStyle(color: _cTx)),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            if (_entries.isNotEmpty)
              FilledButton(
                onPressed: () => setState(() => _showFileReport = false),
                child: Text(copy.review),
              ),
            OutlinedButton(
              onPressed: widget.onReplaceFile,
              child: Text(copy.retry),
            ),
            TextButton(
              onPressed: widget.onClose,
              child: Text(t.importModal.close),
            ),
          ],
        ),
        if (report.rejectedCount > 0) ...[
          const Divider(height: 28, color: _cLine),
          Text(json ? copy.jsonHint : copy.csvHint),
          if (report.rejectedRows.length < report.rejectedCount)
            Text(copy.limited(count: report.rejectedRows.length)),
          for (final row in report.rejectedRows)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(rowLabel(row.position, row.reason)),
            ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final preview = widget.preview;
    final t = ref.watch(tProvider);
    final p = t.importModal.preview;
    final vp = MediaQuery.sizeOf(context);
    final wide = vp.width >= 760;
    final modalHeight = math.max(280.0, math.min(820.0, vp.height * 0.86 - 32));
    if (_showFileReport && preview != null) {
      return TsundokuModal(
        isOpen: widget.isOpen,
        size: ModalSize.md,
        onClose: widget.onClose,
        contentPadding: EdgeInsets.zero,
        child: _buildFileReport(t, preview.fileReport!),
      );
    }

    final visible = preview != null
        ? _filteredEntries()
        : const <_PreviewEntry>[];
    final existingCount =
        preview?.existingCount ?? _entries.where((e) => e.isExisting).length;
    final probableCount =
        preview?.probableDuplicateCount ??
        _entries
            .where((e) => e.item.duplicateStatus == 'ProbableDuplicate')
            .length;
    final baseUrl = ref.watch(apiBaseUrlProvider);
    final apiToken = ref.watch(apiTokenProvider);
    final authHeaders = TsundokuApi.authHeadersForToken(apiToken);
    final imageHeaders = authHeaders.isEmpty ? null : authHeaders;

    return OverlayPortal(
      controller: _lightboxPortal,
      overlayChildBuilder: (_) => _CoverLightboxOverlay(
        url: _lightboxUrl,
        title: _lightboxTitle,
        onClose: _closeCoverLightbox,
      ),
      child: TsundokuModal(
        isOpen: widget.isOpen && preview != null,
        size: ModalSize.xl,
        closable: !_committing,
        onClose: widget.onClose,
        contentPadding: EdgeInsets.zero,
        child: preview == null
            ? const SizedBox.shrink()
            : Container(
                constraints: BoxConstraints(
                  maxWidth: 1180,
                  maxHeight: modalHeight,
                ),
                height: modalHeight,
                decoration: BoxDecoration(
                  color: _cPanel,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: _cLine),
                ),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _Header(
                      foundCount: preview.totalCount,
                      selectedCount: _selectedKeys.length,
                      existingCount: existingCount,
                      committing: _committing,
                      onClose: widget.onClose,
                    ),
                    _Toolbar(
                      searchController: _searchController,
                      searchQuery: _searchQuery,
                      totalCount: _entries.length,
                      probableCount: probableCount,
                      siteCounts: _siteCounts,
                      selectedSite: _selectedSite,
                      newFilter: _newFilter,
                      onSearchChanged: (val) =>
                          setState(() => _searchQuery = val),
                      onClearSearch: () {
                        _searchController.clear();
                        setState(() => _searchQuery = '');
                      },
                      onSiteChanged: (val) =>
                          setState(() => _selectedSite = val),
                      onNewFilterChanged: (val) =>
                          setState(() => _newFilter = val),
                    ),
                    const Divider(height: 1, thickness: 1, color: _cLine),
                    Expanded(
                      child: wide
                          ? Row(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                SizedBox(width: 340, child: _buildSidePanel(t)),
                                const VerticalDivider(
                                  width: 1,
                                  thickness: 1,
                                  color: _cLine,
                                ),
                                Expanded(
                                  child: _buildMainPanel(
                                    visible: visible,
                                    wide: true,
                                    translations: t,
                                    previewTranslations: p,
                                    baseUrl: baseUrl,
                                    imageHeaders: imageHeaders,
                                  ),
                                ),
                              ],
                            )
                          : LayoutBuilder(
                              builder: (context, bodyConstraints) => Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  ConstrainedBox(
                                    constraints: BoxConstraints(
                                      maxHeight: math.min(
                                        vp.height * 0.34,
                                        bodyConstraints.maxHeight * 0.42,
                                      ),
                                    ),
                                    child: _buildSidePanel(t),
                                  ),
                                  const Divider(
                                    height: 1,
                                    thickness: 1,
                                    color: _cLine,
                                  ),
                                  Expanded(
                                    child: _buildMainPanel(
                                      visible: visible,
                                      wide: false,
                                      translations: t,
                                      previewTranslations: p,
                                      baseUrl: baseUrl,
                                      imageHeaders: imageHeaders,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                    ),
                    const Divider(height: 1, thickness: 1, color: _cLine),
                    _Footer(
                      selectedCount: _selectedKeys.length,
                      selectedBySite: _selectedBySite,
                      committing: _committing,
                      error: _error,
                      onCancel: widget.onClose,
                      onImport: _handleCommit,
                    ),
                  ],
                ),
              ),
      ),
    );
  }

  Widget _buildSidePanel(Translations t) {
    final p = t.importModal.preview;
    final onlyCompletedLabel = switch (_previewMediaKind) {
      PreviewMediaKind.game => p.presetOnlyCompletedGame,
      PreviewMediaKind.video => p.presetOnlyCompletedVideo,
      PreviewMediaKind.reading => p.presetOnlyCompletedReading,
      PreviewMediaKind.mixed => p.presetOnlyCompletedMixed,
    };
    final onlyCompletedHint = switch (_previewMediaKind) {
      PreviewMediaKind.game => p.hintOnlyCompletedGame,
      PreviewMediaKind.video => p.hintOnlyCompletedVideo,
      PreviewMediaKind.reading => p.hintOnlyCompletedReading,
      PreviewMediaKind.mixed => p.hintOnlyCompletedMixed,
    };

    return ScrollbarTheme(
      data: ScrollbarTheme.of(context).copyWith(
        thickness: const WidgetStatePropertyAll(TsundokuPalette.scrollbarWidth),
        radius: const Radius.circular(999),
      ),
      child: Scrollbar(
        controller: _sideScrollController,
        thumbVisibility: true,
        child: ListView(
          controller: _sideScrollController,
          padding: const EdgeInsets.all(12),
          children: [
            if (widget.preview?.fileReport case final report?) ...[
              Text(_fileSummary(t, report)),
              if (report.rejectedCount > 0)
                TextButton(
                  onPressed: _committing
                      ? null
                      : () => setState(() => _showFileReport = true),
                  child: Text(t.importsFlow.report),
                ),
              const Divider(height: 16, color: _cLine),
            ],
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                _PresetButton(
                  label: p.presetAll,
                  onTap: () => _applyPreset(_ImportPreset.all),
                ),
                _PresetButton(
                  label: onlyCompletedLabel,
                  onTap: () => _applyPreset(_ImportPreset.read),
                ),
                _PresetButton(
                  label: p.presetNone,
                  onTap: () => _applyPreset(_ImportPreset.none),
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Text(
                onlyCompletedHint,
                style: const TextStyle(fontSize: 13, color: _cTx2),
              ),
            ),
            for (final g in _groupNames) ...[
              _GroupCard(
                name: g,
                selectedCount: _groupSelectedCount(g),
                totalCount: _groupCounts[g] ?? 0,
                checkboxState: _stateOf(
                  _entries.where((e) => e.groupName == g),
                ),
                active: _selectedGroup == g,
                targetStatus: _mapping[g] ?? TargetStatus.planned,
                mediaKind: _groupKinds[g] ?? _previewMediaKind,
                translations: t,
                showWarn: g == legacy.importRemovedGroup,
                onTapCard: () => setState(
                  () => _selectedGroup = _selectedGroup == g ? null : g,
                ),
                onToggleCheck: () => _toggleGroupSelection(g),
                onMappingChanged: (val) {
                  if (val != null) {
                    setState(() => _mapping[g] = val);
                  }
                },
              ),
              if (widget.onCustomListChanged != null &&
                  _entries.any(
                    (entry) =>
                        entry.groupName == g &&
                        entry.item.isCustomFolder == true,
                  ))
                CheckboxListTile(
                  dense: true,
                  title: Text(
                    t.importModal.customFoldersCreateListFor(folder: g),
                  ),
                  value: !_foldersWithoutList.contains(g),
                  onChanged: (value) {
                    if (value == null) return;
                    setState(() {
                      if (value) {
                        _foldersWithoutList.remove(g);
                      } else {
                        _foldersWithoutList.add(g);
                      }
                    });
                    widget.onCustomListChanged?.call(g, value);
                  },
                ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildMainPanel({
    required List<_PreviewEntry> visible,
    required bool wide,
    required Translations translations,
    required dynamic previewTranslations,
    required String baseUrl,
    required Map<String, String>? imageHeaders,
  }) {
    final p = translations.importModal.preview;
    final visibleSelectedCount = visible
        .where((e) => _selectedKeys.contains(e.key))
        .length;
    final visibleState = _stateOf(visible);
    final hasClarifyItems = visible.any(
      (e) => e.item.duplicateStatus == 'ProbableDuplicate',
    );
    final hasComparisonBoxes = visible.any(
      (e) =>
          e.item.duplicateStatus == 'ProbableDuplicate' &&
          (e.item.matchedLibraryTitle?.trim().isNotEmpty ?? false),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          decoration: const BoxDecoration(
            border: Border(bottom: BorderSide(color: _cLine)),
          ),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final selectAllControl = InkWell(
                onTap: visible.isEmpty ? null : () => _toggleVisible(visible),
                borderRadius: BorderRadius.circular(6),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _CompactCheckbox(
                        tristate: true,
                        value: visibleState,
                        onChanged: visible.isEmpty
                            ? null
                            : (_) => _toggleVisible(visible),
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          p.selectAllVisible,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: _cTx,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );

              final countText = Text(
                p.visibleSelectionSummary(
                  visible: visible.length,
                  selected: visibleSelectedCount,
                ),
                style: const TextStyle(fontSize: 13, color: _cTx2),
              );

              final chips = <Widget>[
                if (_selectedGroup != null)
                  _FilterChip(
                    label: p.statusFilter(status: _selectedGroup!),
                    onRemove: () => setState(() => _selectedGroup = null),
                  ),
                if (_selectedSite != null)
                  _FilterChip(
                    label: p.siteFilter(site: _selectedSite!),
                    onRemove: () => setState(() => _selectedSite = null),
                  ),
                if (_searchQuery.trim().isNotEmpty)
                  _FilterChip(
                    label: '«${_searchQuery.trim()}»',
                    onRemove: () {
                      _searchController.clear();
                      setState(() => _searchQuery = '');
                    },
                  ),
              ];

              final quickClarifyBtn =
                  _newFilter == _NewFilter.needsClarification && hasClarifyItems
                  ? _QuickClarifyActionsButton(
                      previewTranslations: previewTranslations,
                      onSelectAction: (action) =>
                          _applyBulkResolutionAction(visible, action),
                    )
                  : null;

              final sortDropdown = _CustomSelect<_ImportSort>(
                id: 'import-preview-sort',
                value: _sort,
                height: 36,
                options: [
                  PopoverOption(
                    value: _ImportSort.byDefault,
                    label: p.sortDefault,
                  ),
                  PopoverOption(value: _ImportSort.byTitle, label: p.sortTitle),
                  PopoverOption(value: _ImportSort.bySite, label: p.sortSite),
                ],
                onChanged: (val) => setState(() => _sort = val),
              );

              if (constraints.maxWidth >= 500) {
                return Row(
                  children: [
                    Expanded(
                      child: Wrap(
                        spacing: 10,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          selectAllControl,
                          countText,
                          ...chips,
                          ?quickClarifyBtn,
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    sortDropdown,
                  ],
                );
              }

              return Wrap(
                spacing: 10,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  selectAllControl,
                  countText,
                  ...chips,
                  ?quickClarifyBtn,
                  sortDropdown,
                ],
              );
            },
          ),
        ),
        Expanded(
          child: visible.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 40,
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          p.nothingFound,
                          style: TextStyle(fontSize: 15, color: _cTx2),
                        ),
                        const SizedBox(height: 10),
                        FilledButton(
                          style: FilledButton.styleFrom(
                            backgroundColor: _cAc,
                            foregroundColor: Colors.white,
                            overlayColor: _cAc2,
                            minimumSize: const Size(0, 36),
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(9),
                            ),
                          ),
                          onPressed: _resetFilters,
                          child: Text(p.clearFilters),
                        ),
                      ],
                    ),
                  ),
                )
              : ScrollbarTheme(
                  data: ScrollbarTheme.of(context).copyWith(
                    thickness: const WidgetStatePropertyAll(
                      TsundokuPalette.scrollbarWidth,
                    ),
                    radius: const Radius.circular(999),
                  ),
                  child: Scrollbar(
                    controller: _listScrollController,
                    thumbVisibility: true,
                    child: ListView.builder(
                      controller: _listScrollController,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      itemExtent: hasComparisonBoxes ? null : 84.0,
                      scrollCacheExtent: const ScrollCacheExtent.pixels(600),
                      addAutomaticKeepAlives: false,
                      itemCount: visible.length,
                      itemBuilder: (_, index) {
                        final entry = visible[index];
                        final target =
                            _mapping[entry.groupName] ?? TargetStatus.planned;
                        final rawCover = entry.item.coverUrl?.trim() ?? '';
                        final resolvedCover = rawCover.isEmpty
                            ? ''
                            : resolveTsundokuImageUrl(rawCover, baseUrl);
                        return _ItemRow(
                          entry: entry,
                          checked: _selectedKeys.contains(entry.key),
                          target: target,
                          wide: wide,
                          resolvedCoverUrl: resolvedCover,
                          imageHeaders: imageHeaders,
                          fallbackIcon: _iconForType(entry.item.type),
                          resolutionAction: _resolutionActions[entry.key],
                          translations: translations,
                          previewTranslations: previewTranslations,
                          onToggle: () => _toggleEntry(entry.key),
                          onPreviewCover: resolvedCover.isNotEmpty
                              ? () => _openCoverLightbox(
                                  rawCover,
                                  entry.item.title,
                                )
                              : null,
                          onSelectAction: (action) =>
                              _setResolutionAction(entry.key, action),
                        );
                      },
                    ),
                  ),
                ),
        ),
      ],
    );
  }
}

class _Header extends ConsumerWidget {
  final int foundCount;
  final int selectedCount;
  final int existingCount;
  final bool committing;
  final VoidCallback onClose;

  const _Header({
    required this.foundCount,
    required this.selectedCount,
    required this.existingCount,
    required this.committing,
    required this.onClose,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = ref.watch(tProvider).importModal.preview;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 14, 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  p.title,
                  style: TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.w700,
                    color: _cTx,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  p.importInstructions,
                  style: TextStyle(fontSize: 14, color: _cTx2),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 18,
                  runSpacing: 4,
                  children: [
                    _StatLabel(
                      label: p.foundCaption,
                      value: foundCount,
                      valueColor: _cTx,
                    ),
                    _StatLabel(
                      label: p.selectedCaption,
                      value: selectedCount,
                      valueColor: _cOk,
                    ),
                    _StatLabel(
                      label: p.alreadyInLibrary,
                      value: existingCount,
                      valueColor: _cTx,
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          IconButton(
            tooltip: ref.watch(tProvider).importModal.close,
            onPressed: committing ? null : onClose,
            icon: const Icon(Icons.close, size: 20, color: _cTx2),
            style: IconButton.styleFrom(
              fixedSize: const Size(32, 32),
              minimumSize: const Size(32, 32),
              padding: EdgeInsets.zero,
              hoverColor: _cPanel2,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StatLabel extends StatelessWidget {
  final String label;
  final int value;
  final Color valueColor;

  const _StatLabel({
    required this.label,
    required this.value,
    required this.valueColor,
  });

  @override
  Widget build(BuildContext context) {
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: '$label ',
            style: const TextStyle(fontSize: 14, color: _cTx2),
          ),
          TextSpan(
            text: '$value',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: valueColor,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

class _Toolbar extends ConsumerWidget {
  final TextEditingController searchController;
  final String searchQuery;
  final int totalCount;
  final int probableCount;
  final List<MapEntry<String, int>> siteCounts;
  final String? selectedSite;
  final _NewFilter newFilter;
  final ValueChanged<String> onSearchChanged;
  final VoidCallback onClearSearch;
  final ValueChanged<String?> onSiteChanged;
  final ValueChanged<_NewFilter> onNewFilterChanged;

  const _Toolbar({
    required this.searchController,
    required this.searchQuery,
    required this.totalCount,
    required this.probableCount,
    required this.siteCounts,
    required this.selectedSite,
    required this.newFilter,
    required this.onSearchChanged,
    required this.onClearSearch,
    required this.onSiteChanged,
    required this.onNewFilterChanged,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = ref.watch(tProvider).importModal.preview;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final searchBox = Container(
            height: 38,
            decoration: BoxDecoration(
              color: _cBg,
              borderRadius: BorderRadius.circular(9),
              border: Border.all(color: _cLine),
            ),
            alignment: Alignment.center,
            child: TextField(
              controller: searchController,
              onChanged: onSearchChanged,
              style: const TextStyle(fontSize: 14, color: _cTx),
              decoration: InputDecoration(
                isDense: true,
                border: InputBorder.none,
                hintText: p.searchTitleOrOriginal,
                hintStyle: const TextStyle(fontSize: 14, color: _cTx2),
                prefixIcon: const Icon(Icons.search, size: 18, color: _cTx2),
                prefixIconConstraints: const BoxConstraints(
                  minWidth: 34,
                  minHeight: 36,
                ),
                suffixIcon: searchQuery.isNotEmpty
                    ? IconButton(
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(
                          minWidth: 28,
                          minHeight: 28,
                        ),
                        icon: const Icon(Icons.close, size: 15, color: _cTx2),
                        onPressed: onClearSearch,
                      )
                    : null,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 9,
                ),
              ),
            ),
          );

          final siteDropdown = _CustomSelect<String>(
            id: 'import-preview-site',
            value: selectedSite ?? '',
            height: 38,
            options: [
              PopoverOption(
                value: '',
                label: p.allSitesCount(count: totalCount),
              ),
              for (final s in siteCounts)
                PopoverOption(value: s.key, label: '${s.key} (${s.value})'),
            ],
            onChanged: (val) => onSiteChanged(val.isEmpty ? null : val),
          );

          final filterDropdown = _CustomSelect<_NewFilter>(
            id: 'import-preview-filter',
            value: newFilter,
            height: 38,
            triggerBadge: probableCount > 0
                ? const _ExclamationBadge(size: 15)
                : null,
            options: [
              PopoverOption(value: _NewFilter.all, label: p.filterAll),
              PopoverOption(value: _NewFilter.onlyNew, label: p.filterOnlyNew),
              PopoverOption(
                value: _NewFilter.inLibrary,
                label: p.alreadyInLibrary,
              ),
              PopoverOption(
                value: _NewFilter.needsClarification,
                label: p.filterNeedsReview,
              ),
            ],
            optionTrailingBuilder: (option) =>
                option.value == _NewFilter.needsClarification &&
                    probableCount > 0
                ? const _ExclamationBadge(size: 15)
                : null,
            onChanged: onNewFilterChanged,
          );

          if (constraints.maxWidth >= 700) {
            return Row(
              children: [
                Expanded(child: searchBox),
                const SizedBox(width: 8),
                siteDropdown,
                const SizedBox(width: 8),
                filterDropdown,
              ],
            );
          }

          return Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(width: constraints.maxWidth, child: searchBox),
              siteDropdown,
              filterDropdown,
            ],
          );
        },
      ),
    );
  }
}

class _PresetButton extends StatefulWidget {
  final String label;
  final VoidCallback onTap;

  const _PresetButton({required this.label, required this.onTap});

  @override
  State<_PresetButton> createState() => _PresetButtonState();
}

class _PresetButtonState extends State<_PresetButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: InkWell(
        onTap: widget.onTap,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          height: 30,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: _cPanel2,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: _hovered ? _cAc : _cLine),
          ),
          alignment: Alignment.center,
          child: Text(
            widget.label,
            style: TextStyle(fontSize: 13, color: _hovered ? _cTx : _cTx2),
          ),
        ),
      ),
    );
  }
}

class _GroupCard extends StatelessWidget {
  final String name;
  final int selectedCount;
  final int totalCount;
  final bool? checkboxState;
  final bool active;
  final TargetStatus targetStatus;
  final PreviewMediaKind mediaKind;
  final Translations translations;
  final bool showWarn;
  final VoidCallback onTapCard;
  final VoidCallback onToggleCheck;
  final ValueChanged<TargetStatus?> onMappingChanged;

  const _GroupCard({
    required this.name,
    required this.selectedCount,
    required this.totalCount,
    required this.checkboxState,
    required this.active,
    required this.targetStatus,
    required this.mediaKind,
    required this.translations,
    required this.showWarn,
    required this.onTapCard,
    required this.onToggleCheck,
    required this.onMappingChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 4),
      decoration: BoxDecoration(
        color: active ? _cPanel2 : Colors.transparent,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: active ? _cAc : Colors.transparent),
      ),
      child: InkWell(
        onTap: onTapCard,
        hoverColor: _cPanel2,
        borderRadius: BorderRadius.circular(10),
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  _CompactCheckbox(
                    tristate: true,
                    value: checkboxState,
                    onChanged: (_) => onToggleCheck(),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: _cTx,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '$selectedCount / $totalCount',
                    style: const TextStyle(
                      fontSize: 13,
                      color: _cTx2,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.only(left: 28, top: 6),
                child: Row(
                  children: [
                    const Text(
                      '→ ',
                      style: TextStyle(fontSize: 13, color: _cTx2),
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: _CustomSelect<TargetStatus>(
                        id: 'import-preview-group-$name',
                        value: targetStatus,
                        height: 30,
                        fontSize: 13,
                        isExpanded: true,
                        options: [
                          for (final s in TargetStatus.values)
                            PopoverOption(
                              value: s,
                              label: s.labelFor(mediaKind, translations),
                            ),
                        ],
                        onChanged: onMappingChanged,
                      ),
                    ),
                  ],
                ),
              ),
              if (showWarn)
                Padding(
                  padding: const EdgeInsets.only(left: 28, top: 4),
                  child: Text(
                    translations.importModal.preview.removedWarning(
                      status: targetStatus.labelFor(mediaKind, translations),
                    ),
                    style: const TextStyle(fontSize: 12.5, color: _cWarn),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FilterChip extends StatelessWidget {
  final String label;
  final VoidCallback onRemove;

  const _FilterChip({required this.label, required this.onRemove});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 2, 4, 2),
      decoration: BoxDecoration(
        color: _cPanel2,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: _cLine),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(label, style: const TextStyle(fontSize: 12.5, color: _cTx)),
          const SizedBox(width: 2),
          InkWell(
            onTap: onRemove,
            borderRadius: BorderRadius.circular(999),
            child: const SizedBox(
              width: 22,
              height: 22,
              child: Icon(Icons.close, size: 13, color: _cTx2),
            ),
          ),
        ],
      ),
    );
  }
}

class _ItemRow extends StatelessWidget {
  final _PreviewEntry entry;
  final bool checked;
  final TargetStatus target;
  final bool wide;
  final String resolvedCoverUrl;
  final Map<String, String>? imageHeaders;
  final IconData fallbackIcon;
  final String? resolutionAction;
  final Translations translations;
  final dynamic previewTranslations;
  final VoidCallback onToggle;
  final VoidCallback? onPreviewCover;
  final ValueChanged<String> onSelectAction;

  const _ItemRow({
    required this.entry,
    required this.checked,
    required this.target,
    required this.wide,
    required this.resolvedCoverUrl,
    required this.imageHeaders,
    required this.fallbackIcon,
    required this.resolutionAction,
    required this.translations,
    required this.previewTranslations,
    required this.onToggle,
    required this.onPreviewCover,
    required this.onSelectAction,
  });

  String _formatSideDetails({
    String? author,
    int? year,
    int? count,
    String type = 'manga',
    int? score,
    String Function({required num count})? ratingLabel,
  }) {
    final parts = <String>[];
    if (author != null && author.trim().isNotEmpty) {
      parts.add(author.trim());
    }
    if (year != null && year > 0) {
      parts.add('$year');
    }
    if (count != null && count > 0) {
      final t = type.toLowerCase();
      final unit = (t == 'manga' || t == 'book')
          ? translations.importModal.preview.chapterUnit
          : translations.importModal.preview.episodeUnit;
      parts.add('$count $unit');
    }
    if (score != null && score > 0 && ratingLabel != null) {
      parts.add(ratingLabel(count: score));
    }
    return parts.join(', ');
  }

  @override
  Widget build(BuildContext context) {
    final item = entry.item;
    final subtitle = _buildSubtitle(item, translations);
    final isExact = entry.isExisting;
    final isProbable = item.duplicateStatus == 'ProbableDuplicate';
    final matchedTitle = item.matchedLibraryTitle?.trim() ?? '';
    final showNamedMatch =
        isExact &&
        matchedTitle.isNotEmpty &&
        matchedTitle.toLowerCase() != item.title.trim().toLowerCase();

    final gradientPlaceholder = Container(
      width: 44,
      height: 60,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(7),
        gradient: LinearGradient(
          colors: [entry.gradStart, entry.gradEnd],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: item.title.isNotEmpty
          ? Text(
              item.title[0],
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w700,
                fontSize: 18,
              ),
            )
          : Icon(fallbackIcon, size: 19, color: Colors.white),
    );

    final Widget coverWidget = resolvedCoverUrl.isNotEmpty
        ? MouseRegion(
            cursor: SystemMouseCursors.zoomIn,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onPreviewCover,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(7),
                child: _FastCoverThumbnail(
                  url: resolvedCoverUrl,
                  headers: imageHeaders,
                  placeholder: gradientPlaceholder,
                ),
              ),
            ),
          )
        : gradientPlaceholder;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onToggle,
      child: Stack(
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(10, 10, isProbable ? 28 : 10, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    _CompactCheckbox(
                      value: checked,
                      onChanged: (_) => onToggle(),
                    ),
                    const SizedBox(width: 14),
                    coverWidget,
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 16.5,
                              fontWeight: FontWeight.w600,
                              color: _cTx,
                            ),
                          ),
                          if (subtitle.isNotEmpty)
                            Text(
                              subtitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 14,
                                color: _cTx2,
                              ),
                            ),
                          if (isExact)
                            Text(
                              showNamedMatch
                                  ? previewTranslations.alreadyInLibraryNamed(
                                      title: matchedTitle,
                                    ) as String
                                  : previewTranslations.alreadyInLibrary
                                        as String,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 12.5,
                                color: _cOk,
                              ),
                            ),
                          if (isProbable)
                            Text(
                              item.duplicateConfidence != null
                                  ? '${previewTranslations.probableDuplicateBadge as String} (${previewTranslations.matchPercentBadge(percent: item.duplicateConfidence!) as String})'
                                  : previewTranslations.probableDuplicateBadge
                                        as String,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 12.5,
                                color: _cWarn,
                              ),
                            ),
                        ],
                      ),
                    ),
                    if (item.sourceSiteName != null &&
                        item.sourceSiteName!.trim().isNotEmpty) ...[
                      const SizedBox(width: 10),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: _cLine),
                        ),
                        child: Text(
                          item.sourceSiteName!,
                          style: const TextStyle(fontSize: 13, color: _cTx2),
                        ),
                      ),
                    ],
                    if (wide) ...[
                      const SizedBox(width: 10),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: target.color),
                        ),
                        child: Text(
                          target.labelFor(
                            PreviewMediaKind.fromItemType(item.type),
                            translations,
                          ),
                          style: TextStyle(fontSize: 13, color: target.color),
                        ),
                      ),
                    ],
                  ],
                ),
                if (isProbable && matchedTitle.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Container(
                    width: double.infinity,
                    margin: const EdgeInsets.only(left: 34),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: const Color(0x1AF59E0B),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: const Color(0x40FBBF24)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _ComparisonLine(
                          label: previewTranslations.importSideLabel as String,
                          title: item.title,
                          details: _formatSideDetails(
                            author: item.author ?? item.studio,
                            year: item.releaseYear,
                            count: item.totalCount,
                            type: item.type,
                          ),
                          titleColor: _cTx,
                        ),
                        const SizedBox(height: 4),
                        _ComparisonLine(
                          label: previewTranslations.librarySideLabel as String,
                          title: matchedTitle,
                          details: _formatSideDetails(
                            author: item.matchedLibraryAuthor,
                            year: item.matchedLibraryReleaseYear,
                            count: item.matchedLibraryTotalCount,
                            type: item.type,
                            score: item.matchedLibraryScore,
                            ratingLabel: ({required num count}) =>
                                previewTranslations.ratingLabel(score: count)
                                    as String,
                          ),
                          titleColor: _cOk,
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            _ResolutionActionChip(
                              label:
                                  previewTranslations.actionClarify as String,
                              active:
                                  (resolutionAction ?? 'Clarify') == 'Clarify',
                              activeColor: _cWarn,
                              onTap: () => onSelectAction('Clarify'),
                            ),
                            _ResolutionActionChip(
                              label: previewTranslations.actionMerge as String,
                              active: resolutionAction == 'Merge',
                              activeColor: _cOk,
                              onTap: () => onSelectAction('Merge'),
                            ),
                            _ResolutionActionChip(
                              label:
                                  previewTranslations.actionCreateNew as String,
                              active: resolutionAction == 'CreateNew',
                              activeColor: _cInfo,
                              onTap: () => onSelectAction('CreateNew'),
                            ),
                            _ResolutionActionChip(
                              label: previewTranslations.actionSkip as String,
                              active: resolutionAction == 'Skip',
                              activeColor: _cBad,
                              onTap: () => onSelectAction('Skip'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (isProbable)
            Positioned(
              top: 6,
              right: 6,
              child: Tooltip(
                message: translations.importModal.preview.filterNeedsReview,
                child: const _ExclamationBadge(size: 16),
              ),
            ),
        ],
      ),
    );
  }
}

class _ComparisonLine extends StatelessWidget {
  final String label;
  final String title;
  final String details;
  final Color titleColor;

  const _ComparisonLine({
    required this.label,
    required this.title,
    required this.details,
    required this.titleColor,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '$label ',
          style: const TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
            color: _cTx2,
          ),
        ),
        Expanded(
          child: Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: title,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: titleColor,
                  ),
                ),
                if (details.isNotEmpty)
                  TextSpan(
                    text: ' ($details)',
                    style: const TextStyle(fontSize: 11.5, color: _cTx2),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _ResolutionActionChip extends StatelessWidget {
  final String label;
  final bool active;
  final Color activeColor;
  final VoidCallback onTap;

  const _ResolutionActionChip({
    required this.label,
    required this.active,
    required this.activeColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: active
              ? activeColor.withValues(alpha: 0.20)
              : Colors.white.withValues(alpha: 0.05),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
            color: active
                ? activeColor.withValues(alpha: 0.70)
                : Colors.white.withValues(alpha: 0.14),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: active ? FontWeight.w600 : FontWeight.w500,
            color: active ? Colors.white : _cTx2,
          ),
        ),
      ),
    );
  }
}

class _Footer extends ConsumerWidget {
  final int selectedCount;
  final Map<String, int> selectedBySite;
  final bool committing;
  final String? error;
  final VoidCallback onCancel;
  final VoidCallback onImport;

  const _Footer({
    required this.selectedCount,
    required this.selectedBySite,
    required this.committing,
    required this.error,
    required this.onCancel,
    required this.onImport,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = ref.watch(tProvider).importModal.preview;
    final breakdown = selectedBySite.entries
        .map((e) => '${e.key} ${e.value}')
        .join(', ');

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      child: committing
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  p.importingCount(count: selectedCount),
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: _cTx,
                  ),
                ),
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: const LinearProgressIndicator(
                    minHeight: 8,
                    backgroundColor: _cPanel2,
                    color: _cAc,
                  ),
                ),
              ],
            )
          : LayoutBuilder(
              builder: (context, constraints) {
                final summary = Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      selectedCount == 0
                          ? p.nothingSelected
                          : p.willImportCount(count: selectedCount),
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: _cTx,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      error ??
                          (breakdown.isEmpty
                              ? p.selectGroupsOrTitles
                              : breakdown),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        color: error != null ? _cBad : _cTx2,
                      ),
                    ),
                  ],
                );

                final cancelBtn = OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 40),
                    padding: const EdgeInsets.symmetric(horizontal: 18),
                    foregroundColor: _cTx,
                    overlayColor: _cAc2,
                    side: const BorderSide(color: _cLine),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  onPressed: onCancel,
                  child: Text(p.cancel),
                );

                final importBtn = FilledButton(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(170, 40),
                    padding: const EdgeInsets.symmetric(horizontal: 18),
                    backgroundColor: _cAc,
                    disabledBackgroundColor: _cAc.withValues(alpha: 0.4),
                    foregroundColor: Colors.white,
                    overlayColor: _cAc2,
                    disabledForegroundColor: Colors.white.withValues(
                      alpha: 0.55,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  onPressed: selectedCount == 0 ? null : onImport,
                  child: Text(
                    p.importCountButton(count: selectedCount),
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                );

                if (constraints.maxWidth >= 560) {
                  return Row(
                    children: [
                      Expanded(child: summary),
                      const SizedBox(width: 12),
                      cancelBtn,
                      const SizedBox(width: 12),
                      importBtn,
                    ],
                  );
                }

                return Wrap(
                  spacing: 12,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    SizedBox(width: constraints.maxWidth, child: summary),
                    cancelBtn,
                    importBtn,
                  ],
                );
              },
            ),
    );
  }
}

class _ExclamationBadge extends StatelessWidget {
  final double size;

  const _ExclamationBadge({this.size = 16});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: const BoxDecoration(color: _cWarn, shape: BoxShape.circle),
      alignment: Alignment.center,
      child: Text(
        '!',
        style: TextStyle(
          color: _cBg,
          fontSize: size * 0.72,
          fontWeight: FontWeight.w800,
          height: 1.0,
        ),
      ),
    );
  }
}

class _CustomSelect<T> extends StatelessWidget {
  final String id;
  final T value;
  final List<PopoverOption<T>> options;
  final ValueChanged<T> onChanged;
  final double height;
  final double fontSize;
  final bool isExpanded;
  final Widget? triggerBadge;
  final Widget? Function(PopoverOption<T> option)? optionTrailingBuilder;

  const _CustomSelect({
    required this.id,
    required this.value,
    required this.options,
    required this.onChanged,
    this.height = 38,
    this.fontSize = 14,
    this.isExpanded = false,
    this.triggerBadge,
    this.optionTrailingBuilder,
  });

  @override
  Widget build(BuildContext context) {
    final selectedLabel =
        options
            .where((o) => o.value == value)
            .map((o) => o.label)
            .firstOrNull ??
        '';

    return TsundokuPopoverMenu<T>(
      id: id,
      options: options,
      selected: value,
      onSelect: onChanged,
      label: selectedLabel,
      placement: PopoverPlacement.bottomStart,
      matchTriggerWidth: isExpanded,
      optionBuilder: (context, ctx) {
        final trailing = optionTrailingBuilder?.call(ctx.option);
        return Row(
          children: [
            Expanded(
              child: Text(
                ctx.option.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: ctx.selected ? FontWeight.w600 : FontWeight.w400,
                  color: ctx.selected ? _cAc2 : _cTx,
                ),
              ),
            ),
            if (trailing != null) ...[const SizedBox(width: 6), trailing],
            if (ctx.selected) ...[
              const SizedBox(width: 6),
              const Icon(Icons.check, size: 14, color: _cAc2),
            ],
          ],
        );
      },
      trigger: (context, ctx) => Container(
        height: height,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          color: _cBg,
          borderRadius: BorderRadius.circular(9),
          border: Border.all(color: ctx.isOpen ? _cAc : _cLine),
        ),
        child: Row(
          mainAxisSize: isExpanded ? MainAxisSize.max : MainAxisSize.min,
          children: [
            if (isExpanded)
              Expanded(
                child: Text(
                  selectedLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: fontSize, color: _cTx),
                ),
              )
            else
              Text(
                selectedLabel,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: fontSize, color: _cTx),
              ),
            if (triggerBadge != null) ...[
              const SizedBox(width: 6),
              triggerBadge!,
            ],
            const SizedBox(width: 6),
            Icon(
              ctx.isOpen ? Icons.expand_less : Icons.expand_more,
              size: 16,
              color: _cTx2,
            ),
          ],
        ),
      ),
    );
  }
}

class _CompactCheckbox extends StatelessWidget {
  final bool? value;
  final bool tristate;
  final ValueChanged<bool?>? onChanged;

  const _CompactCheckbox({
    required this.value,
    this.tristate = false,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 20,
      height: 20,
      child: Checkbox(
        tristate: tristate,
        value: value,
        onChanged: onChanged,
        activeColor: _cAc,
        checkColor: Colors.white,
        side: const BorderSide(color: _cTx2, width: 1.5),
        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
        visualDensity: VisualDensity.compact,
      ),
    );
  }
}

class _FastCoverThumbnail extends StatefulWidget {
  final String url;
  final Map<String, String>? headers;
  final Widget placeholder;

  const _FastCoverThumbnail({
    required this.url,
    required this.headers,
    required this.placeholder,
  });

  @override
  State<_FastCoverThumbnail> createState() => _FastCoverThumbnailState();
}

class _FastCoverThumbnailState extends State<_FastCoverThumbnail> {
  static const List<Duration> _retryDelays = [
    Duration(milliseconds: 1200),
    Duration(milliseconds: 2500),
  ];

  Timer? _retryTimer;
  int _retryAttempt = 0;

  @override
  void didUpdateWidget(covariant _FastCoverThumbnail oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url) {
      _retryTimer?.cancel();
      _retryTimer = null;
      _retryAttempt = 0;
    }
  }

  @override
  void dispose() {
    _retryTimer?.cancel();
    super.dispose();
  }

  void _scheduleRetry(String requestUrl) {
    if (!isRetryableTsundokuImageUrl(widget.url) ||
        _retryAttempt >= _retryDelays.length ||
        _retryTimer != null) {
      return;
    }
    _retryTimer = Timer(_retryDelays[_retryAttempt], () {
      _retryTimer = null;
      if (!mounted) return;
      evictTsundokuImageCache(
        widget.url,
        cacheWidth: 88,
        headers: widget.headers,
      );
      evictTsundokuImageCache(
        requestUrl,
        cacheWidth: 88,
        headers: widget.headers,
      );
      setState(() => _retryAttempt++);
    });
  }

  @override
  Widget build(BuildContext context) {
    final requestUrl = buildCacheBustedImageUrl(
      widget.url,
      retryAttempt: _retryAttempt,
    );
    return Image.network(
      requestUrl,
      headers: widget.headers,
      width: 44,
      height: 60,
      cacheWidth: 88,
      fit: BoxFit.cover,
      filterQuality: FilterQuality.low,
      gaplessPlayback: true,
      frameBuilder: (_, child, frame, wasSynchronouslyLoaded) {
        if (wasSynchronouslyLoaded || frame != null) return child;
        return widget.placeholder;
      },
      errorBuilder: (_, _, _) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _scheduleRetry(requestUrl);
        });
        return widget.placeholder;
      },
    );
  }
}

class _QuickClarifyActionsButton extends ConsumerWidget {
  final dynamic previewTranslations;
  final ValueChanged<String> onSelectAction;

  const _QuickClarifyActionsButton({
    required this.previewTranslations,
    required this.onSelectAction,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = ref.watch(tProvider).importModal.preview;
    final options = <PopoverOption<String>>[
      PopoverOption(
        value: 'Clarify',
        label: previewTranslations.actionClarify as String,
      ),
      PopoverOption(
        value: 'Merge',
        label: previewTranslations.actionMerge as String,
      ),
      PopoverOption(
        value: 'CreateNew',
        label: previewTranslations.actionCreateNew as String,
      ),
      PopoverOption(
        value: 'Skip',
        label: previewTranslations.actionSkip as String,
      ),
    ];

    return TsundokuPopoverMenu<String>(
      id: 'import-preview-quick-clarify',
      options: options,
      selected: '',
      onSelect: onSelectAction,
      label: p.quickActions,
      placement: PopoverPlacement.bottomStart,
      trigger: (_, ctx) => Container(
        height: 32,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          color: const Color(0x1AF59E0B),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: ctx.isOpen ? _cWarn : const Color(0x66FBBF24),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const _ExclamationBadge(size: 14),
            const SizedBox(width: 6),
            Text(
              p.quickActions,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: _cTx,
              ),
            ),
            const SizedBox(width: 4),
            Icon(
              ctx.isOpen ? Icons.expand_less : Icons.expand_more,
              size: 15,
              color: _cWarn,
            ),
          ],
        ),
      ),
    );
  }
}

class _CoverLightboxOverlay extends ConsumerWidget {
  final String? url;
  final String? title;
  final VoidCallback onClose;

  const _CoverLightboxOverlay({
    required this.url,
    required this.title,
    required this.onClose,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = ref.watch(tProvider).importModal;
    final targetUrl = url;
    if (targetUrl == null || targetUrl.isEmpty) {
      return const SizedBox.shrink();
    }
    final vp = MediaQuery.sizeOf(context);

    return CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        const SingleActivator(LogicalKeyboardKey.escape): onClose,
      },
      child: Focus(
        autofocus: true,
        child: Material(
          color: const Color(0xD9000000),
          child: GestureDetector(
            onTap: onClose,
            behavior: HitTestBehavior.opaque,
            child: Stack(
              children: [
                Center(
                  child: GestureDetector(
                    onTap: () {},
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        maxHeight: vp.height * 0.85,
                        maxWidth: vp.width * 0.85,
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Flexible(
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: Colors.white.withAlpha(51),
                                ),
                                boxShadow: const [
                                  BoxShadow(
                                    color: Color(0x80000000),
                                    blurRadius: 48,
                                    offset: Offset(0, 20),
                                  ),
                                ],
                              ),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(10),
                                child: TsundokuImage(
                                  imageUrl: targetUrl,
                                  fit: BoxFit.contain,
                                  fullSize: true,
                                  errorWidget: const SizedBox(
                                    width: 220,
                                    height: 300,
                                    child: Center(
                                      child: Icon(
                                        Icons.broken_image_outlined,
                                        color: _cTx2,
                                        size: 40,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          if (title != null && title!.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(top: 12),
                              child: Text(
                                title!,
                                textAlign: TextAlign.center,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w500,
                                  color: _cTx,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
                Positioned(
                  top: 20,
                  right: 20,
                  child: IconButton(
                    tooltip: p.close,
                    onPressed: onClose,
                    icon: const Icon(
                      Icons.close,
                      size: 22,
                      color: Colors.white,
                    ),
                    style: IconButton.styleFrom(
                      backgroundColor: const Color(0x26FFFFFF),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
