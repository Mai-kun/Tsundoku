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
import 'package:tsundoku_flutter/shared/theme/tsundoku_tokens.dart';
import 'package:tsundoku_flutter/shared/types/dtos.dart';
import 'package:tsundoku_flutter/shared/types/import_file_report.dart';
import 'package:tsundoku_flutter/shared/ui/modal.dart';
import 'package:tsundoku_flutter/shared/ui/popover_menu.dart';
import 'package:tsundoku_flutter/shared/ui/selection_tile.dart';
import 'package:tsundoku_flutter/shared/ui/tsundoku_image.dart';
import 'package:tsundoku_flutter/shared/ui/tsundoku_scroll.dart';

typedef PreviewCommitCallback = Future<void> Function(
  List<ParsedMediaItemDto> selectedItems, {
  int? totalPreviewCount,
  List<ParsedMediaItemDto>? skippedItems,
});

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
  reading(1),
  postponed(3),
  planned(0),
  completed(2),
  dropped(4);

  const TargetStatus(this.statusValue);
  final int statusValue;

  Color color(TsundokuTheme th) => switch (this) {
    TargetStatus.reading => th.roles.info,
    TargetStatus.postponed => th.warning,
    TargetStatus.planned => th.accentSoft,
    TargetStatus.completed => th.success,
    TargetStatus.dropped => th.danger,
  };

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

  const _PreviewEntry({
    required this.key,
    required this.item,
    required this.groupName,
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
    _showFileReport =
        report != null && (report.rejectedCount > 0 || preview!.items.isEmpty);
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

      final entry = _PreviewEntry(key: key, item: item, groupName: groupName);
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
    final th = TsundokuTheme.of(context);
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
      padding: const EdgeInsets.all(Workspace.inset),
      children: [
        Text(copy.report, style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 8),
        Text(_fileSummary(t, report), style: TextStyle(color: th.textPrimary)),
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
          Divider(height: 28, color: th.borderSubtle),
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
    final th = TsundokuTheme.of(context);
    final preview = widget.preview;
    final t = ref.watch(tProvider);
    final p = t.importModal.preview;
    final vp = MediaQuery.sizeOf(context);
    // Stack the controls and keep both lazy lists bounded on short or scaled displays.
    final wide =
        vp.width >= Workspace.desktop &&
        vp.height >= 720 &&
        MediaQuery.textScalerOf(context).scale(14) <= 15;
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

    if (preview == null) return const SizedBox.shrink();
    final visible = _filteredEntries();
    final existingCount = preview.existingCount;
    final probableCount = preview.probableDuplicateCount;
    final baseUrl = ref.watch(apiBaseUrlProvider);
    final apiToken = ref.watch(apiTokenProvider);
    final authHeaders = TsundokuApi.authHeadersForToken(apiToken);
    final imageHeaders = authHeaders.isEmpty ? null : authHeaders;

    final items = _buildMainPanel(
      visible: visible,
      wide: wide,
      translations: t,
      previewTranslations: p,
      baseUrl: baseUrl,
      imageHeaders: imageHeaders,
    );
    final groups = ColoredBox(
      color: th.roles.subtle,
      child: _buildSidePanel(t),
    );
    final layout = Column(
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
          onSearchChanged: (val) => setState(() => _searchQuery = val),
          onClearSearch: () {
            _searchController.clear();
            setState(() => _searchQuery = '');
          },
          onSiteChanged: (val) => setState(() => _selectedSite = val),
          onNewFilterChanged: (val) => setState(() => _newFilter = val),
        ),
        if (wide)
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(width: 320, child: groups),
                Expanded(child: items),
              ],
            ),
          )
        else ...[
          SizedBox(height: modalHeight * .42, child: groups),
          items,
        ],
        Divider(height: 1, thickness: 1, color: th.borderSubtle),
        _Footer(
          selectedCount: _selectedKeys.length,
          selectedBySite: _selectedBySite,
          committing: _committing,
          error: _error,
          onCancel: widget.onClose,
          onImport: _handleCommit,
        ),
      ],
    );
    return OverlayPortal(
      controller: _lightboxPortal,
      overlayChildBuilder: (_) => _CoverLightboxOverlay(
        url: _lightboxUrl,
        title: _lightboxTitle,
        onClose: _closeCoverLightbox,
      ),
      child: TsundokuModal(
        isOpen: widget.isOpen,
        size: ModalSize.xl,
        closable: !_committing,
        onClose: widget.onClose,
        contentPadding: EdgeInsets.zero,
        child: Material(
          color: th.bgSurface,
          borderRadius: BorderRadius.circular(Workspace.panelRadius),
          clipBehavior: Clip.antiAlias,
          child: SizedBox(
            width: 1180,
            height: modalHeight,
            // Freeze the submitted selection, mapping, and totals together
            // until the request succeeds or the user can retry it.
            child: ExcludeFocus(
              excluding: _committing,
              child: AbsorbPointer(
                absorbing: _committing,
                child: wide ? layout : SingleChildScrollView(child: layout),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSidePanel(Translations t) {
    final th = TsundokuTheme.of(context);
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
              Divider(height: 16, color: th.borderSubtle),
            ],
            Wrap(
              spacing: Workspace.related,
              runSpacing: Workspace.related,
              children: [
                OutlinedButton(
                  onPressed: () => _applyPreset(_ImportPreset.all),
                  child: Text(p.presetAll),
                ),
                OutlinedButton(
                  onPressed: () => _applyPreset(_ImportPreset.read),
                  child: Text(onlyCompletedLabel),
                ),
                OutlinedButton(
                  onPressed: () => _applyPreset(_ImportPreset.none),
                  child: Text(p.presetNone),
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: Workspace.related),
              child: Text(
                onlyCompletedHint,
                style: TextStyle(fontSize: 13, color: th.textMuted),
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
                SelectionTile(
                  title: t.importModal.customFoldersCreateListFor(folder: g),
                  multiple: true,
                  selected: !_foldersWithoutList.contains(g),
                  onTap: () {
                    final value = _foldersWithoutList.contains(g);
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
    final th = TsundokuTheme.of(context);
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
    final results = visible.isEmpty
        ? Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: Workspace.inset,
                vertical: Workspace.related,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    p.nothingFound,
                    style: TextStyle(fontSize: 15, color: th.textMuted),
                  ),
                  const SizedBox(height: Workspace.related),
                  FilledButton(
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
                  horizontal: Workspace.related,
                  vertical: Workspace.related,
                ),
                itemExtent: hasComparisonBoxes || !wide ? null : 76.0,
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
                        ? () => _openCoverLightbox(rawCover, entry.item.title)
                        : null,
                    onSelectAction: (action) =>
                        _setResolutionAction(entry.key, action),
                  );
                },
              ),
            ),
          );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: Workspace.related,
          ),
          color: th.roles.card,
          child: LayoutBuilder(
            builder: (context, constraints) {
              // Preserve the natural width in the Wrap. As in CheckboxListTile,
              // expose one focus target for both the label and the indicator.
              final selectAllControl = MergeSemantics(
                child: InkWell(
                  onTap: visible.isEmpty ? null : () => _toggleVisible(visible),
                  borderRadius: BorderRadius.circular(Workspace.radius),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ExcludeFocus(
                        child: Checkbox(
                          tristate: true,
                          value: visibleState,
                          onChanged: visible.isEmpty
                              ? null
                              : (_) => _toggleVisible(visible),
                        ),
                      ),
                      const SizedBox(width: Workspace.related),
                      Flexible(
                        child: Text(
                          p.selectAllVisible,
                          style: Theme.of(context).textTheme.titleSmall
                              ?.copyWith(
                                color: visible.isEmpty
                                    ? th.roles.disabled
                                    : th.textPrimary,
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
                style: Theme.of(context).textTheme.labelLarge?.copyWith(
                  color: th.textPrimary,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              );

              final chips = <Widget>[
                if (_selectedGroup != null)
                  InputChip(
                    label: Text(p.statusFilter(status: _selectedGroup!)),
                    onDeleted: () => setState(() => _selectedGroup = null),
                  ),
                if (_selectedSite != null)
                  InputChip(
                    label: Text(p.siteFilter(site: _selectedSite!)),
                    onDeleted: () => setState(() => _selectedSite = null),
                  ),
                if (_searchQuery.trim().isNotEmpty)
                  InputChip(
                    label: Text('«${_searchQuery.trim()}»'),
                    onDeleted: () {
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
                        spacing: Workspace.related,
                        runSpacing: Workspace.related,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          selectAllControl,
                          countText,
                          ...chips,
                          ?quickClarifyBtn,
                        ],
                      ),
                    ),
                    const SizedBox(width: Workspace.related),
                    sortDropdown,
                  ],
                );
              }

              return Wrap(
                spacing: Workspace.related,
                runSpacing: Workspace.related,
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
        if (wide)
          Expanded(child: results)
        else
          SizedBox(
            height: math.max(320.0, MediaQuery.sizeOf(context).height * .55),
            child: results,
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
    final th = TsundokuTheme.of(context);
    final p = ref.watch(tProvider).importModal.preview;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    p.title,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  p.importInstructions,
                  style: TextStyle(fontSize: 14, color: th.textMuted),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: Workspace.inset,
                  runSpacing: 4,
                  children: [
                    _StatLabel(
                      label: p.foundCaption,
                      value: foundCount,
                      valueColor: th.textPrimary,
                    ),
                    _StatLabel(
                      label: p.selectedCaption,
                      value: selectedCount,
                      valueColor: th.success,
                    ),
                    _StatLabel(
                      label: p.alreadyInLibrary,
                      value: existingCount,
                      valueColor: th.textPrimary,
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
            icon: Icon(Icons.close, size: 20, color: th.textMuted),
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
    final th = TsundokuTheme.of(context);
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: '$label ',
            style: Theme.of(context).textTheme.bodyMedium
                ?.copyWith(color: th.textMuted),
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
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final searchBox = TextField(
            controller: searchController,
            onChanged: onSearchChanged,
            decoration: InputDecoration(
              hintText: p.searchTitleOrOriginal,
              prefixIcon: const Icon(Icons.search),
              suffixIcon: searchQuery.isNotEmpty
                  ? IconButton(
                      tooltip: MaterialLocalizations.of(context)
                          .deleteButtonTooltip,
                      icon: const Icon(Icons.close),
                      onPressed: onClearSearch,
                    )
                  : null,
            ),
          );

          final siteDropdown = _CustomSelect<String>(
            id: 'import-preview-site',
            value: selectedSite ?? '',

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

            triggerBadge: probableCount > 0
                ? const _ExclamationBadge(size: Workspace.iconSmall)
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
                ? const _ExclamationBadge(size: Workspace.iconSmall)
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
    final th = TsundokuTheme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: Workspace.tight),
      child: SelectionSurface(
        selected: active,
        onTap: onTapCard,
        outlined: false,
        background: th.roles.card,
        child: Padding(
          padding: const EdgeInsets.all(Workspace.related),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Checkbox(
                    tristate: true,
                    value: checkboxState,
                    onChanged: (_) => onToggleCheck(),
                  ),
                  const SizedBox(width: Workspace.related),
                  Expanded(
                    child: Semantics(
                      selected: active,
                      child: Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: th.textPrimary,
                        ),
                      ),
                    ),
                  ),
                  Icon(
                    active ? LucideIcons.listFilter : null,
                    size: Workspace.iconSmall,
                    color: th.roles.link,
                  ),
                  const SizedBox(width: Workspace.related),
                  Text(
                    '$selectedCount / $totalCount',
                    style: TextStyle(
                      fontSize: 13,
                      color: th.textMuted,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.only(
                  left: Workspace.section,
                  top: Workspace.related,
                ),
                child: Row(
                  children: [
                    Text(
                      '→ ',
                      style: TextStyle(fontSize: 13, color: th.textMuted),
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: _CustomSelect<TargetStatus>(
                        id: 'import-preview-group-$name',
                        value: targetStatus,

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
                    style: TextStyle(fontSize: 12, color: th.warningText),
                  ),
                ),
            ],
          ),
        ),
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
    final th = TsundokuTheme.of(context);
    final item = entry.item;
    final subtitle = _buildSubtitle(item, translations);
    final isExact = entry.isExisting;
    final isProbable = item.duplicateStatus == 'ProbableDuplicate';
    final matchedTitle = item.matchedLibraryTitle?.trim() ?? '';
    final showNamedMatch =
        isExact &&
        matchedTitle.isNotEmpty &&
        matchedTitle.toLowerCase() != item.title.trim().toLowerCase();

    final source = item.sourceSiteName?.trim();
    final sourceName = source == null || source.isEmpty
        ? item.sourceProvider
        : source;
    final status = target.labelFor(
      PreviewMediaKind.fromItemType(item.type),
      translations,
    );
    final type = Theme.of(context).textTheme;
    final coverPlaceholder = Container(
      width: 44,
      height: 60,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(Workspace.radius),
        color: th.bgHover,
      ),
      child: Icon(fallbackIcon, size: Workspace.icon, color: th.textMuted),
    );

    final Widget coverWidget = resolvedCoverUrl.isNotEmpty
        ? MouseRegion(
            cursor: SystemMouseCursors.zoomIn,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onPreviewCover,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(Workspace.radius),
                child: _FastCoverThumbnail(
                  url: resolvedCoverUrl,
                  headers: imageHeaders,
                  placeholder: coverPlaceholder,
                ),
              ),
            ),
          )
        : coverPlaceholder;

    return InkWell(
      onTap: onToggle,
      canRequestFocus: false, // The labeled checkbox is the keyboard target.
      excludeFromSemantics: true,
      borderRadius: BorderRadius.circular(Workspace.radius),
      child: Stack(
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(
              Workspace.related,
              Workspace.related,
              Workspace.group,
              Workspace.related,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Checkbox(
                      value: checked,
                      semanticLabel: item.title,
                      onChanged: (_) => onToggle(),
                    ),
                    const SizedBox(width: Workspace.related),
                    coverWidget,
                    const SizedBox(width: Workspace.related),
                    Expanded(
                      flex: 4,
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Tooltip(
                            message: item.title,
                            child: Text(
                              item.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: type.titleSmall,
                            ),
                          ),
                          if (subtitle.isNotEmpty)
                            Text(
                              subtitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: type.bodySmall?.copyWith(
                                color: th.textMuted,
                              ),
                            ),
                          if (!wide)
                            Text(
                              [
                                if (sourceName.isNotEmpty) sourceName,
                                status,
                              ].join(' · '),
                              style: type.labelMedium?.copyWith(
                                color: target.color(th),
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
                              style: TextStyle(fontSize: 12, color: th.success),
                            ),
                          if (isProbable)
                            Text(
                              item.duplicateConfidence != null
                                  ? '${previewTranslations.probableDuplicateBadge as String} (${previewTranslations.matchPercentBadge(percent: item.duplicateConfidence!) as String})'
                                  : previewTranslations.probableDuplicateBadge
                                        as String,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                color: th.warningText,
                              ),
                            ),
                        ],
                      ),
                    ),
                    if (wide) ...[
                      const SizedBox(width: Workspace.related),
                      Expanded(
                        flex: 2,
                        child: Text(
                          sourceName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: type.bodySmall?.copyWith(color: th.textMuted),
                        ),
                      ),
                      const SizedBox(width: Workspace.related),
                      Expanded(
                        flex: 2,
                        child: Text(
                          status,
                          maxLines: 2,
                          textAlign: TextAlign.end,
                          overflow: TextOverflow.ellipsis,
                          style: type.labelMedium?.copyWith(
                            color: target.color(th),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                if (isProbable && matchedTitle.isNotEmpty) ...[
                  const SizedBox(height: Workspace.related),
                  Container(
                    width: double.infinity,
                    padding: EdgeInsets.only(left: th.target(context)),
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
                          titleColor: th.textPrimary,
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
                          titleColor: th.success,
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: Workspace.related,
                          runSpacing: Workspace.related,
                          children: [
                            for (final (action, label) in [
                              (
                                'Clarify',
                                previewTranslations.actionClarify as String,
                              ),
                              (
                                'Merge',
                                previewTranslations.actionMerge as String,
                              ),
                              (
                                'CreateNew',
                                previewTranslations.actionCreateNew as String,
                              ),
                              (
                                'Skip',
                                previewTranslations.actionSkip as String,
                              ),
                            ])
                              ChoiceChip(
                                label: Text(label),
                                selected:
                                    (resolutionAction ?? 'Clarify') == action,
                                onSelected: (_) => onSelectAction(action),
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
    final th = TsundokuTheme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '$label ',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: th.textMuted,
          ),
        ),
        Text.rich(
          TextSpan(
            children: [
              TextSpan(
                text: title,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: titleColor,
                ),
              ),
              if (details.isNotEmpty)
                TextSpan(
                  text: ' ($details)',
                  style: TextStyle(fontSize: 12, color: th.textMuted),
                ),
            ],
          ),
        ),
      ],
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
    final th = TsundokuTheme.of(context);
    final p = ref.watch(tProvider).importModal.preview;
    final breakdown = selectedBySite.entries
        .map((e) => '${e.key} ${e.value}')
        .join(', ');

    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: Workspace.inset,
        vertical: 12,
      ),
      child: committing
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  p.importingCount(count: selectedCount),
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: th.textPrimary,
                  ),
                ),
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(Workspace.radius),
                  child: LinearProgressIndicator(
                    minHeight: 8,
                    backgroundColor: th.roles.track,
                    color: th.roles.progress,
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
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: th.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      error ??
                          (breakdown.isEmpty
                              ? p.selectGroupsOrTitles
                              : breakdown),
                      maxLines: error == null ? 2 : null,
                      overflow: error == null
                          ? TextOverflow.ellipsis
                          : TextOverflow.visible,
                      style: TextStyle(
                        fontSize: 13,
                        color: error != null ? th.danger : th.textMuted,
                      ),
                    ),
                  ],
                );

                final cancelBtn = OutlinedButton(
                  onPressed: onCancel,
                  child: Text(p.cancel),
                );

                final importBtn = FilledButton(
                  onPressed: selectedCount == 0 ? null : onImport,
                  child: Text(
                    p.importCountButton(count: selectedCount),
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                );

                if (constraints.maxWidth >= 560 &&
                    MediaQuery.textScalerOf(context).scale(14) <= 18) {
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
    final th = TsundokuTheme.of(context);
    return Icon(Icons.error_outline, size: size, color: th.warningText);
  }
}

class _CustomSelect<T> extends StatelessWidget {
  final String id;
  final T value;
  final List<PopoverOption<T>> options;
  final ValueChanged<T> onChanged;

  final double fontSize;
  final bool isExpanded;
  final Widget? triggerBadge;
  final Widget? Function(PopoverOption<T> option)? optionTrailingBuilder;

  const _CustomSelect({
    required this.id,
    required this.value,
    required this.options,
    required this.onChanged,

    this.fontSize = 14,
    this.isExpanded = false,
    this.triggerBadge,
    this.optionTrailingBuilder,
  });

  @override
  Widget build(BuildContext context) {
    final th = TsundokuTheme.of(context);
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
                  color: ctx.selected ? th.accentSoft : th.textPrimary,
                ),
              ),
            ),
            if (trailing != null) ...[
              const SizedBox(width: Workspace.related),
              trailing,
            ],
            if (ctx.selected) ...[
              const SizedBox(width: Workspace.related),
              Icon(
                Icons.check,
                size: Workspace.iconSmall,
                color: th.accentSoft,
              ),
            ],
          ],
        );
      },
      trigger: (context, ctx) => Container(
        constraints: BoxConstraints(minHeight: th.target(context)),
        padding: const EdgeInsets.symmetric(horizontal: Workspace.related),
        decoration: BoxDecoration(
          color: ctx.isOpen ? th.roles.selected : th.roles.subtle,
          borderRadius: BorderRadius.circular(Workspace.radius),
        ),
        child: Row(
          mainAxisSize: isExpanded ? MainAxisSize.max : MainAxisSize.min,
          children: [
            Flexible(
              fit: isExpanded ? FlexFit.tight : FlexFit.loose,
              child: Text(
                selectedLabel,
                maxLines: isExpanded ? 2 : 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: fontSize, color: th.textPrimary),
              ),
            ),
            if (triggerBadge != null) ...[
              const SizedBox(width: Workspace.related),
              triggerBadge!,
            ],
            const SizedBox(width: Workspace.related),
            Icon(
              ctx.isOpen ? Icons.expand_less : Icons.expand_more,
              size: 16,
              color: th.textMuted,
            ),
          ],
        ),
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
    final th = TsundokuTheme.of(context);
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
        constraints: BoxConstraints(minHeight: th.target(context)),
        padding: const EdgeInsets.symmetric(horizontal: Workspace.related),
        decoration: BoxDecoration(
          color: ctx.isOpen ? th.roles.selected : th.roles.subtle,
          borderRadius: BorderRadius.circular(Workspace.radius),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const _ExclamationBadge(size: Workspace.iconSmall),
            const SizedBox(width: Workspace.related),
            Text(
              p.quickActions,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: th.textPrimary,
              ),
            ),
            const SizedBox(width: 4),
            Icon(
              ctx.isOpen ? Icons.expand_less : Icons.expand_more,
              size: Workspace.iconSmall,
              color: th.warningText,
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
                                borderRadius: BorderRadius.circular(
                                  Workspace.radius,
                                ),
                                border: Border.all(
                                  color: Colors.white.withAlpha(51),
                                ),
                              ),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(
                                  Workspace.radius,
                                ),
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
                                        color: Colors.white,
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
                                  color: Colors.white,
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
