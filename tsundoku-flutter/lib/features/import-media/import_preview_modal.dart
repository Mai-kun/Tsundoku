/// Интерактивное модальное окно предпросмотра импорта для всех 9 провайдеров.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import 'package:tsundoku_flutter/shared/api/api.dart';
import 'package:tsundoku_flutter/shared/i18n/index.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_tokens.dart';
import 'package:tsundoku_flutter/shared/types/dtos.dart';
import 'package:tsundoku_flutter/shared/ui/badge.dart';
import 'package:tsundoku_flutter/shared/ui/button.dart';
import 'package:tsundoku_flutter/shared/ui/modal.dart';
import 'package:tsundoku_flutter/shared/ui/text_field.dart';
import 'package:tsundoku_flutter/shared/ui/tsundoku_image.dart';
import 'package:tsundoku_flutter/shared/ui/tsundoku_scroll.dart';

typedef PreviewCommitCallback = Future<void> Function(
  List<ParsedMediaItemDto> selectedItems, {
  int? totalPreviewCount,
  List<ParsedMediaItemDto>? skippedItems,
});

class _PreviewEntry {
  final String key;
  final ParsedMediaItemDto item;

  const _PreviewEntry({required this.key, required this.item});
}

/// Модальное окно «Предпросмотр импорта» (`ModalSize.xl`, Obsidian Dark).
/// Поддерживает фильтрацию по исходным спискам/папкам (`SourceListName`),
/// сайтам (`SourceSiteName`), поиск, массовое выделение и виртуализированный список.
class ImportPreviewModal extends ConsumerStatefulWidget {
  final bool isOpen;
  final ImportPreviewResponseDto? preview;
  final bool initialSkipDuplicates;
  final VoidCallback onClose;
  final PreviewCommitCallback onConfirmCommit;

  const ImportPreviewModal({
    super.key,
    required this.isOpen,
    required this.preview,
    this.initialSkipDuplicates = true,
    required this.onClose,
    required this.onConfirmCommit,
  });

  @override
  ConsumerState<ImportPreviewModal> createState() => _ImportPreviewModalState();
}

class _PreviewGroup {
  final String name;
  final List<_PreviewEntry> entries;
  final int dominantStatus;

  const _PreviewGroup({
    required this.name,
    required this.entries,
    required this.dominantStatus,
  });
}

class _ImportPreviewModalState extends ConsumerState<ImportPreviewModal> {
  final TextEditingController _searchController = TextEditingController();
  final TsundokuSmoothScrollController _scrollController =
      TsundokuSmoothScrollController();

  List<_PreviewEntry> _entries = const <_PreviewEntry>[];
  final Set<String> _selectedKeys = <String>{};
  final Map<String, String> _resolutionActions = <String, String>{};
  final Set<String> _expandedGroups = <String>{};
  String? _selectedList;
  String? _selectedSite;
  String? _selectedDuplicateFilter;
  String _searchQuery = '';
  bool _committing = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _syncFromPreview();
  }

  @override
  void didUpdateWidget(covariant ImportPreviewModal oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.preview, widget.preview) ||
        (!oldWidget.isOpen && widget.isOpen)) {
      _syncFromPreview();
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _syncFromPreview() {
    final preview = widget.preview;
    _selectedList = null;
    _selectedSite = null;
    _selectedDuplicateFilter = null;
    _searchQuery = '';
    _searchController.clear();
    _committing = false;
    _error = null;
    _selectedKeys.clear();
    _resolutionActions.clear();
    _expandedGroups.clear();

    if (preview == null) {
      _entries = const <_PreviewEntry>[];
      return;
    }

    final usedKeys = <String>{};
    final nextEntries = <_PreviewEntry>[];
    final groupNames = <String>{};
    for (var i = 0; i < preview.items.length; i++) {
      final item = preview.items[i];
      var key = item.previewId.isNotEmpty
          ? item.previewId
          : '${i}_${item.type}_${item.title}';
      if (!usedKeys.add(key)) {
        key = '${key}_$i';
        usedKeys.add(key);
      }
      nextEntries.add(_PreviewEntry(key: key, item: item));
      groupNames.add(_groupNameFor(item));
      if (item.duplicateStatus == 'ProbableDuplicate') {
        final action = item.resolutionAction ?? 'Clarify';
        _resolutionActions[key] = action;
        if (action != 'Skip') {
          _selectedKeys.add(key);
        }
      } else if (!widget.initialSkipDuplicates || !item.isExistingInLibrary) {
        _selectedKeys.add(key);
      }
    }
    _entries = nextEntries;
    if (groupNames.length == 1) {
      _expandedGroups.add(groupNames.first);
    }
  }

  static String _groupNameFor(ParsedMediaItemDto item) {
    final name = item.sourceListName.trim();
    return name.isNotEmpty ? name : 'Список';
  }

  List<_PreviewGroup> _buildGroups(List<_PreviewEntry> visible) {
    final map = <String, List<_PreviewEntry>>{};
    for (final entry in visible) {
      final name = _groupNameFor(entry.item);
      map.putIfAbsent(name, () => <_PreviewEntry>[]).add(entry);
    }
    return map.entries.map((e) {
      final statusCounts = <int, int>{};
      for (final entry in e.value) {
        statusCounts[entry.item.status] =
            (statusCounts[entry.item.status] ?? 0) + 1;
      }
      final dominant = statusCounts.entries
          .reduce((a, b) => a.value >= b.value ? a : b)
          .key;
      return _PreviewGroup(
        name: e.key,
        entries: e.value,
        dominantStatus: dominant,
      );
    }).toList();
  }

  void _toggleGroupSelection(_PreviewGroup group) {
    final allSelected =
        group.entries.every((e) => _selectedKeys.contains(e.key));
    setState(() {
      if (allSelected) {
        for (final e in group.entries) {
          _selectedKeys.remove(e.key);
        }
      } else {
        for (final e in group.entries) {
          _selectedKeys.add(e.key);
        }
      }
    });
  }

  void _toggleGroupExpanded(String groupName) {
    setState(() {
      if (_expandedGroups.contains(groupName)) {
        _expandedGroups.remove(groupName);
      } else {
        _expandedGroups.add(groupName);
      }
    });
  }

  static ({String label, Color color, Color bg, Color border}) _statusBadge(
    int status,
    Translations t,
  ) {
    return switch (status) {
      1 => (
          label: t.importModal.readingWatching,
          color: const Color(0xFF38BDF8),
          bg: const Color(0x1A0EA5E9),
          border: const Color(0x4038BDF8),
        ),
      2 => (
          label: t.importModal.completed,
          color: const Color(0xFF6EE7B7),
          bg: const Color(0x1A10B981),
          border: const Color(0x4034D399),
        ),
      3 => (
          label: t.importModal.onHoldWaiting,
          color: const Color(0xFFFCD34D),
          bg: const Color(0x1AF59E0B),
          border: const Color(0x40FBBF24),
        ),
      4 => (
          label: t.importModal.dropped,
          color: const Color(0xFFFB7185),
          bg: const Color(0x1AF43F5E),
          border: const Color(0x40FB7185),
        ),
      _ => (
          label: t.importModal.planned,
          color: const Color(0xFFA78BFA),
          bg: const Color(0x1A8B5CF6),
          border: const Color(0x40A78BFA),
        ),
    };
  }

  List<MapEntry<String, int>> _buildListCounts(ImportPreviewResponseDto preview) {
    if (preview.countsByList.isNotEmpty) {
      return preview.countsByList.entries
          .where((e) => e.key.trim().isNotEmpty)
          .toList();
    }
    final counts = <String, int>{};
    for (final entry in _entries) {
      final list = entry.item.sourceListName.trim();
      if (list.isNotEmpty) {
        counts[list] = (counts[list] ?? 0) + 1;
      }
    }
    return counts.entries.toList();
  }

  List<MapEntry<String, int>> _buildSiteCounts(ImportPreviewResponseDto preview) {
    if (preview.countsBySite.isNotEmpty) {
      return preview.countsBySite.entries
          .where((e) => e.key.trim().isNotEmpty)
          .toList();
    }
    final counts = <String, int>{};
    for (final entry in _entries) {
      final site = (entry.item.sourceSiteName ?? '').trim();
      if (site.isNotEmpty) {
        counts[site] = (counts[site] ?? 0) + 1;
      }
    }
    return counts.entries.toList();
  }

  List<_PreviewEntry> _filteredEntries() {
    final query = _searchQuery.trim().toLowerCase();
    return _entries.where((entry) {
      final item = entry.item;
      if (_selectedList != null && item.sourceListName != _selectedList) {
        return false;
      }
      if (_selectedSite != null && item.sourceSiteName != _selectedSite) {
        return false;
      }
      if (_selectedDuplicateFilter != null) {
        final isExact =
            item.duplicateStatus == 'ExactMatch' || item.isExistingInLibrary;
        final isProbable = item.duplicateStatus == 'ProbableDuplicate';
        if (_selectedDuplicateFilter == 'ExactMatch' && !isExact) return false;
        if (_selectedDuplicateFilter == 'ProbableDuplicate' && !isProbable) {
          return false;
        }
        if (_selectedDuplicateFilter == 'NoMatch' && (isExact || isProbable)) {
          return false;
        }
      }
      if (query.isNotEmpty) {
        final inTitle = item.title.toLowerCase().contains(query);
        final inOrig =
            (item.originalTitle ?? '').toLowerCase().contains(query);
        final inRomaji =
            (item.romajiTitle ?? '').toLowerCase().contains(query);
        final inAuthor = (item.author ?? '').toLowerCase().contains(query);
        final inMatched =
            (item.matchedLibraryTitle ?? '').toLowerCase().contains(query);
        if (!inTitle && !inOrig && !inRomaji && !inAuthor && !inMatched) {
          return false;
        }
      }
      return true;
    }).toList();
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

  void _selectAllVisible(List<_PreviewEntry> visible) {
    setState(() {
      for (final entry in visible) {
        _selectedKeys.add(entry.key);
      }
    });
  }

  void _deselectAllVisible(List<_PreviewEntry> visible) {
    setState(() {
      for (final entry in visible) {
        _selectedKeys.remove(entry.key);
      }
    });
  }

  void _uncheckExisting() {
    setState(() {
      for (final entry in _entries) {
        if (entry.item.isExistingInLibrary) {
          _selectedKeys.remove(entry.key);
        }
      }
    });
  }

  Future<void> _handleCommit() async {
    if (_committing) return;
    final selected = _entries
        .where((e) => _selectedKeys.contains(e.key))
        .map((e) {
          final action = _resolutionActions[e.key];
          return action != null ? e.item.copyWith(resolutionAction: action) : e.item;
        })
        .toList();
    final skipped = _entries
        .where((e) =>
            !_selectedKeys.contains(e.key) &&
            (e.item.isExistingInLibrary ||
                e.item.duplicateStatus == 'ExactMatch' ||
                e.item.duplicateStatus == 'ProbableDuplicate'))
        .map((e) => e.item.copyWith(resolutionAction: 'Skip'))
        .toList();
    if (selected.isEmpty && skipped.isEmpty) return;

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

  static String? _buildSubtitle(ParsedMediaItemDto item) {
    final parts = <String>[];
    final alt = (item.originalTitle ?? item.romajiTitle)?.trim();
    if (alt != null &&
        alt.isNotEmpty &&
        alt.toLowerCase() != item.title.trim().toLowerCase()) {
      parts.add(alt);
    }
    if (item.author != null && item.author!.trim().isNotEmpty) {
      parts.add(item.author!.trim());
    }
    if (item.releaseYear != null && item.releaseYear! > 0) {
      parts.add('${item.releaseYear}');
    }
    if (parts.isEmpty) return null;
    return parts.join(' · ');
  }

  static String? _buildMetricsLabel(ParsedMediaItemDto item) {
    final parts = <String>[];
    final progress = item.currentProgress;
    final total = item.totalCount;
    if ((progress != null && progress > 0) || (total != null && total > 0)) {
      final t = item.type.toLowerCase();
      final p = progress ?? 0;
      if (t == 'game') {
        if (p > 0) parts.add('${(p / 60).toStringAsFixed(p >= 60 ? 0 : 1)} ч.');
      } else {
        final unit = (t == 'manga' || t == 'book') ? 'гл.' : 'эп.';
        if (total != null && total > 0) {
          parts.add('$p/$total $unit');
        } else {
          parts.add('$p $unit');
        }
      }
    }
    if (item.score != null && item.score! > 0) {
      parts.add('★ ${item.score}');
    }
    if (parts.isEmpty) return null;
    return parts.join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final preview = widget.preview;
    final t = ref.watch(tProvider);
    final p = t.importModal.preview;
    final theme = TsundokuTheme.of(context);

    final listCounts =
        preview != null ? _buildListCounts(preview) : const <MapEntry<String, int>>[];
    final siteCounts =
        preview != null ? _buildSiteCounts(preview) : const <MapEntry<String, int>>[];
    final visible =
        preview != null ? _filteredEntries() : const <_PreviewEntry>[];
    final groups = _buildGroups(visible);
    final selectedCount = _selectedKeys.length;
    final existingCount = preview?.existingCount ??
        _entries.where((e) => e.item.isExistingInLibrary).length;
    final probableCount = preview?.probableDuplicateCount ??
        _entries
            .where((e) => e.item.duplicateStatus == 'ProbableDuplicate')
            .length;
    final newCount = preview?.newCount ??
        (_entries.length - existingCount - probableCount).clamp(0, _entries.length);
    final selectedExistingCount = _entries
        .where((e) => e.item.isExistingInLibrary && _selectedKeys.contains(e.key))
        .length;

    return TsundokuModal(
      isOpen: widget.isOpen && preview != null,
      size: ModalSize.xl,
      closable: !_committing,
      onClose: widget.onClose,
      contentPadding: const EdgeInsets.all(20),
      child: preview == null
          ? const SizedBox.shrink()
          : Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Header
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            p.title,
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w600,
                              color: Colors.white,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            p.subtitle,
                            style: TextStyle(
                              fontSize: 13,
                              color: theme.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    TsundokuButton(
                      variant: ButtonVariant.ghost,
                      size: ButtonSize.sm,
                      iconOnly: true,
                      onPressed: _committing ? null : widget.onClose,
                      child: const Icon(LucideIcons.x, size: 18),
                    ),
                  ],
                ),
                const SizedBox(height: 14),

                // Summary bar + quick actions
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0x99181E2C),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: Colors.white.withAlpha(20)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 12,
                        runSpacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          _SummaryPill(
                            label: p.foundLabel(count: preview.totalCount),
                            color: theme.textPrimary,
                            bg: Colors.white.withValues(alpha: 0.06),
                            border: Colors.white.withValues(alpha: 0.12),
                          ),
                          _SummaryPill(
                            label: p.selectedLabel(count: selectedCount),
                            color: const Color(0xFF6EE7B7),
                            bg: const Color(0x1A10B981),
                            border: const Color(0x4034D399),
                          ),
                          _SummaryPill(
                            label: p.existingLabel(count: existingCount),
                            color: const Color(0xFF6EE7B7),
                            bg: const Color(0x1A10B981),
                            border: const Color(0x4034D399),
                          ),
                          if (probableCount > 0)
                            _SummaryPill(
                              label: p.clarifyFilterChip(count: probableCount),
                              color: const Color(0xFFFCD34D),
                              bg: const Color(0x1AF59E0B),
                              border: const Color(0x40FBBF24),
                            ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      // Quick duplicate-status filters: Новые (X) · Уже в библиотеке (Y) · Требуют уточнения (Z)
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          _FilterChipButton(
                            label: p.newFilterChip(count: newCount),
                            active: _selectedDuplicateFilter == 'NoMatch',
                            accent: const Color(0xFF6EE7B7),
                            onTap: () => setState(() {
                              _selectedDuplicateFilter =
                                  _selectedDuplicateFilter == 'NoMatch'
                                      ? null
                                      : 'NoMatch';
                            }),
                          ),
                          _FilterChipButton(
                            label: p.existingFilterChip(count: existingCount),
                            active: _selectedDuplicateFilter == 'ExactMatch',
                            accent: const Color(0xFF38BDF8),
                            onTap: () => setState(() {
                              _selectedDuplicateFilter =
                                  _selectedDuplicateFilter == 'ExactMatch'
                                      ? null
                                      : 'ExactMatch';
                            }),
                          ),
                          if (probableCount > 0)
                            _FilterChipButton(
                              label: p.clarifyFilterChip(count: probableCount),
                              active: _selectedDuplicateFilter ==
                                  'ProbableDuplicate',
                              accent: const Color(0xFFF59E0B),
                              onTap: () => setState(() {
                                _selectedDuplicateFilter =
                                    _selectedDuplicateFilter ==
                                            'ProbableDuplicate'
                                        ? null
                                        : 'ProbableDuplicate';
                              }),
                            ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      // Search + quick action buttons
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          SizedBox(
                            width: 300,
                            child: TsundokuTextField(
                              controller: _searchController,
                              placeholder: p.searchPlaceholder,
                              prefixIcon: const Icon(LucideIcons.search, size: 14),
                              suffix: _searchQuery.isNotEmpty
                                  ? InkWell(
                                      onTap: () {
                                        _searchController.clear();
                                        setState(() => _searchQuery = '');
                                      },
                                      child: const Icon(LucideIcons.x, size: 14),
                                    )
                                  : null,
                              onChanged: (val) =>
                                  setState(() => _searchQuery = val),
                            ),
                          ),
                          TsundokuButton(
                            variant: ButtonVariant.secondary,
                            size: ButtonSize.sm,
                            onPressed: visible.isEmpty
                                ? null
                                : () => _selectAllVisible(visible),
                            child: Text(p.selectAllVisible),
                          ),
                          TsundokuButton(
                            variant: ButtonVariant.ghost,
                            size: ButtonSize.sm,
                            onPressed: visible.isEmpty
                                ? null
                                : () => _deselectAllVisible(visible),
                            child: Text(p.deselectAllVisible),
                          ),
                          if (existingCount > 0)
                            TsundokuButton(
                              variant: ButtonVariant.outline,
                              size: ButtonSize.sm,
                              onPressed: selectedExistingCount > 0
                                  ? _uncheckExisting
                                  : null,
                              child: Text(p.uncheckExisting),
                            ),
                        ],
                      ),

                      // Filter chips by SourceListName
                      if (listCounts.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: [
                              _FilterChipButton(
                                label: p.allChip(count: preview.totalCount),
                                active: _selectedList == null,
                                accent: theme.accent,
                                onTap: () =>
                                    setState(() => _selectedList = null),
                              ),
                              for (final entry in listCounts) ...[
                                const SizedBox(width: 6),
                                _FilterChipButton(
                                  label: '${entry.key} (${entry.value})',
                                  active: _selectedList == entry.key,
                                  accent: theme.accent,
                                  onTap: () => setState(() {
                                    _selectedList = _selectedList == entry.key
                                        ? null
                                        : entry.key;
                                  }),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],

                      // Filter chips by SourceSiteName (if > 1 site)
                      if (siteCounts.length > 1) ...[
                        const SizedBox(height: 8),
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: [
                              _FilterChipButton(
                                label: p.allSitesChip,
                                active: _selectedSite == null,
                                accent: const Color(0xFF38BDF8),
                                onTap: () =>
                                    setState(() => _selectedSite = null),
                              ),
                              for (final entry in siteCounts) ...[
                                const SizedBox(width: 6),
                                _FilterChipButton(
                                  label: '${entry.key} (${entry.value})',
                                  active: _selectedSite == entry.key,
                                  accent: const Color(0xFF38BDF8),
                                  onTap: () => setState(() {
                                    _selectedSite = _selectedSite == entry.key
                                        ? null
                                        : entry.key;
                                  }),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 12),

                // Virtualized candidate list
                Flexible(
                  child: Container(
                    decoration: BoxDecoration(
                      color: const Color(0xFF0F1219),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: Colors.white.withAlpha(20)),
                    ),
                    child: visible.isEmpty
                        ? Center(
                            child: Padding(
                              padding: const EdgeInsets.all(32),
                              child: Text(
                                p.emptyFilter,
                                style: TextStyle(
                                  fontSize: 13,
                                  color: theme.textMuted,
                                ),
                              ),
                            ),
                          )
                        : Scrollbar(
                            controller: _scrollController,
                            thumbVisibility: true,
                            child: ListView.separated(
                              controller: _scrollController,
                              padding: const EdgeInsets.all(8),
                              itemCount: groups.length,
                              separatorBuilder: (_, _) =>
                                  const SizedBox(height: 8),
                              itemBuilder: (context, index) {
                                final group = groups[index];
                                final expanded =
                                    groups.length == 1 ||
                                    _expandedGroups.contains(group.name) ||
                                        _searchQuery.trim().isNotEmpty ||
                                        _selectedList != null ||
                                        _selectedDuplicateFilter != null;
                                final selectedInGroup = group.entries
                                    .where((e) => _selectedKeys.contains(e.key))
                                    .length;
                                final statusInfo =
                                    _statusBadge(group.dominantStatus, t);
                                return _PreviewGroupAccordion(
                                  group: group,
                                  expanded: expanded,
                                  selectedInGroup: selectedInGroup,
                                  statusLabel: statusInfo.label,
                                  statusColor: statusInfo.color,
                                  statusBg: statusInfo.bg,
                                  statusBorder: statusInfo.border,
                                  accent: theme.accent,
                                  accentSoft: theme.accentSoft,
                                  textMuted: theme.textMuted,
                                  previewTranslations: p,
                                  selectedKeys: _selectedKeys,
                                  resolutionActions: _resolutionActions,
                                  onToggleGroupSelection: () =>
                                      _toggleGroupSelection(group),
                                  onToggleExpanded: () =>
                                      _toggleGroupExpanded(group.name),
                                  onToggleEntry: _toggleEntry,
                                  onSetResolutionAction: _setResolutionAction,
                                  buildSubtitle: _buildSubtitle,
                                  buildMetrics: _buildMetricsLabel,
                                  iconForType: _iconForType,
                                );
                              },
                            ),
                          ),
                  ),
                ),

                // Error banner
                if (_error != null) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0x1AF43F5E),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: const Color(0x40F43F5E)),
                    ),
                    child: Row(
                      children: [
                        const Icon(LucideIcons.alertCircle,
                            size: 16, color: Color(0xFFFB7185)),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            _error!,
                            style: const TextStyle(
                                fontSize: 12, color: Color(0xFFFECDD3)),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],

                const SizedBox(height: 14),

                // Footer
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TsundokuButton(
                      variant: ButtonVariant.ghost,
                      size: ButtonSize.md,
                      onPressed: _committing ? null : widget.onClose,
                      child: Text(p.cancel),
                    ),
                    const SizedBox(width: 10),
                    TsundokuButton(
                      variant: ButtonVariant.primary,
                      size: ButtonSize.md,
                      loading: _committing,
                      onPressed: (_committing ||
                              (selectedCount == 0 &&
                                  !_entries.any((e) =>
                                      e.item.isExistingInLibrary ||
                                      e.item.duplicateStatus == 'ExactMatch')))
                          ? null
                          : _handleCommit,
                      child: Text(
                        _committing
                            ? p.committing
                            : p.commitButton(count: selectedCount),
                        style: const TextStyle(
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
    );
  }
}

class _SummaryPill extends StatelessWidget {
  final String label;
  final Color color;
  final Color bg;
  final Color border;

  const _SummaryPill({
    required this.label,
    required this.color,
    required this.bg,
    required this.border,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: border),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
    );
  }
}

class _FilterChipButton extends StatelessWidget {
  final String label;
  final bool active;
  final Color accent;
  final VoidCallback onTap;

  const _FilterChipButton({
    required this.label,
    required this.active,
    required this.accent,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(999),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: active
              ? accent.withValues(alpha: 0.20)
              : Colors.white.withValues(alpha: 0.04),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: active
                ? accent.withValues(alpha: 0.65)
                : Colors.white.withValues(alpha: 0.10),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: active ? FontWeight.w600 : FontWeight.w500,
            color: active ? Colors.white : const Color(0xFF94A3B8),
          ),
        ),
      ),
    );
  }
}

class _PreviewRow extends StatelessWidget {
  final ParsedMediaItemDto item;
  final bool checked;
  final dynamic previewTranslations;
  final String? resolutionAction;
  final Color accent;
  final Color accentSoft;
  final Color textMuted;
  final String? subtitle;
  final String? metrics;
  final IconData fallbackIcon;
  final VoidCallback onToggle;
  final ValueChanged<String>? onSelectAction;

  const _PreviewRow({
    required this.item,
    required this.checked,
    required this.previewTranslations,
    required this.resolutionAction,
    required this.accent,
    required this.accentSoft,
    required this.textMuted,
    required this.subtitle,
    required this.metrics,
    required this.fallbackIcon,
    required this.onToggle,
    this.onSelectAction,
  });

  static String _formatSideDetails({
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
      final unit = (t == 'manga' || t == 'book') ? 'гл.' : 'эп.';
      parts.add('$count $unit');
    }
    if (score != null && score > 0 && ratingLabel != null) {
      parts.add(ratingLabel(count: score));
    }
    return parts.join(', ');
  }

  @override
  Widget build(BuildContext context) {
    final coverUrl = item.coverUrl?.trim() ?? '';
    final isExact =
        item.duplicateStatus == 'ExactMatch' || item.isExistingInLibrary;
    final isProbable = item.duplicateStatus == 'ProbableDuplicate';
    final matchedTitle = item.matchedLibraryTitle?.trim() ?? '';
    final showNamedMatch = isExact &&
        matchedTitle.isNotEmpty &&
        matchedTitle.toLowerCase() != item.title.trim().toLowerCase();

    final placeholder = Container(
      width: 40,
      height: 54,
      decoration: BoxDecoration(
        color: const Color(0xFF181E2C),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: Colors.white.withAlpha(20)),
      ),
      alignment: Alignment.center,
      child: Icon(fallbackIcon, size: 18, color: textMuted),
    );

    return InkWell(
      onTap: onToggle,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: checked
              ? Colors.white.withValues(alpha: 0.05)
              : const Color(0xFF131824),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: isProbable
                ? const Color(0x66F59E0B)
                : checked
                    ? accent.withValues(alpha: 0.35)
                    : Colors.white.withAlpha(15),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 18,
                  height: 18,
                  decoration: BoxDecoration(
                    color: checked
                        ? accent.withValues(alpha: 0.25)
                        : Colors.black26,
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(
                      color: checked
                          ? accent.withValues(alpha: 0.70)
                          : Colors.white24,
                    ),
                  ),
                  alignment: Alignment.center,
                  child: checked
                      ? Icon(LucideIcons.check, size: 13, color: accentSoft)
                      : null,
                ),
                const SizedBox(width: 12),
                if (coverUrl.isNotEmpty)
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: TsundokuImage(
                      imageUrl: coverUrl,
                      width: 40,
                      height: 54,
                      fit: BoxFit.cover,
                      cacheWidth: 96,
                      placeholder: placeholder,
                      errorWidget: placeholder,
                    ),
                  )
                else
                  placeholder,
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: Colors.white,
                        ),
                      ),
                      if (subtitle != null) ...[
                        const SizedBox(height: 2),
                        Text(
                          subtitle!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 11, color: textMuted),
                        ),
                      ],
                      const SizedBox(height: 5),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          if (item.sourceListName.trim().isNotEmpty)
                            TsundokuBadge(
                              tone: BadgeTone.accent,
                              size: BadgeSize.xs,
                              child: Text(item.sourceListName),
                            ),
                          if (item.sourceSiteName != null &&
                              item.sourceSiteName!.trim().isNotEmpty)
                            TsundokuBadge(
                              tone: BadgeTone.info,
                              size: BadgeSize.xs,
                              child: Text(item.sourceSiteName!),
                            ),
                          if (isExact)
                            TsundokuBadge(
                              tone: BadgeTone.success,
                              size: BadgeSize.xs,
                              child: Text(
                                showNamedMatch
                                    ? previewTranslations.alreadyInLibraryNamed(
                                        title: matchedTitle,
                                      ) as String
                                    : previewTranslations.alreadyInLibrary
                                        as String,
                              ),
                            ),
                          if (isProbable)
                            TsundokuBadge(
                              tone: BadgeTone.warning,
                              size: BadgeSize.xs,
                              child: Text(
                                item.duplicateConfidence != null
                                    ? '${previewTranslations.probableDuplicateBadge as String} (${previewTranslations.matchPercentBadge(percent: item.duplicateConfidence!) as String})'
                                    : previewTranslations.probableDuplicateBadge
                                        as String,
                              ),
                            ),
                          if (metrics != null)
                            Text(
                              metrics!,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w500,
                                color: textMuted,
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (isProbable && matchedTitle.isNotEmpty) ...[
              const SizedBox(height: 8),
              Container(
                width: double.infinity,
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
                      titleColor: Colors.white,
                      mutedColor: textMuted,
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
                      titleColor: const Color(0xFF6EE7B7),
                      mutedColor: textMuted,
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        _ResolutionActionChip(
                          label: previewTranslations.actionClarify as String,
                          active: (resolutionAction ?? 'Clarify') == 'Clarify',
                          activeColor: const Color(0xFFF59E0B),
                          onTap: () => onSelectAction?.call('Clarify'),
                        ),
                        _ResolutionActionChip(
                          label: previewTranslations.actionMerge as String,
                          active: resolutionAction == 'Merge',
                          activeColor: const Color(0xFF10B981),
                          onTap: () => onSelectAction?.call('Merge'),
                        ),
                        _ResolutionActionChip(
                          label: previewTranslations.actionCreateNew as String,
                          active: resolutionAction == 'CreateNew',
                          activeColor: const Color(0xFF38BDF8),
                          onTap: () => onSelectAction?.call('CreateNew'),
                        ),
                        _ResolutionActionChip(
                          label: previewTranslations.actionSkip as String,
                          active: resolutionAction == 'Skip',
                          activeColor: const Color(0xFFF43F5E),
                          onTap: () => onSelectAction?.call('Skip'),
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
    );
  }
}

class _ComparisonLine extends StatelessWidget {
  final String label;
  final String title;
  final String details;
  final Color titleColor;
  final Color mutedColor;

  const _ComparisonLine({
    required this.label,
    required this.title,
    required this.details,
    required this.titleColor,
    required this.mutedColor,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '$label ',
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: mutedColor,
          ),
        ),
        Expanded(
          child: Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: title,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: titleColor,
                  ),
                ),
                if (details.isNotEmpty)
                  TextSpan(
                    text: ' ($details)',
                    style: TextStyle(fontSize: 11, color: mutedColor),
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
            fontSize: 11,
            fontWeight: active ? FontWeight.w600 : FontWeight.w500,
            color: active ? Colors.white : const Color(0xFF94A3B8),
          ),
        ),
      ),
    );
  }
}

class _PreviewGroupAccordion extends StatelessWidget {
  final _PreviewGroup group;
  final bool expanded;
  final int selectedInGroup;
  final String statusLabel;
  final Color statusColor;
  final Color statusBg;
  final Color statusBorder;
  final Color accent;
  final Color accentSoft;
  final Color textMuted;
  final dynamic previewTranslations;
  final Set<String> selectedKeys;
  final Map<String, String> resolutionActions;
  final VoidCallback onToggleGroupSelection;
  final VoidCallback onToggleExpanded;
  final ValueChanged<String> onToggleEntry;
  final void Function(String key, String action) onSetResolutionAction;
  final String? Function(ParsedMediaItemDto) buildSubtitle;
  final String? Function(ParsedMediaItemDto) buildMetrics;
  final IconData Function(String) iconForType;

  const _PreviewGroupAccordion({
    required this.group,
    required this.expanded,
    required this.selectedInGroup,
    required this.statusLabel,
    required this.statusColor,
    required this.statusBg,
    required this.statusBorder,
    required this.accent,
    required this.accentSoft,
    required this.textMuted,
    required this.previewTranslations,
    required this.selectedKeys,
    required this.resolutionActions,
    required this.onToggleGroupSelection,
    required this.onToggleExpanded,
    required this.onToggleEntry,
    required this.onSetResolutionAction,
    required this.buildSubtitle,
    required this.buildMetrics,
    required this.iconForType,
  });

  @override
  Widget build(BuildContext context) {
    final total = group.entries.length;
    final allSelected = selectedInGroup == total && total > 0;
    final someSelected = selectedInGroup > 0 && selectedInGroup < total;

    return Container(
      decoration: BoxDecoration(
        color: const Color(0xCC141925),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: selectedInGroup > 0
              ? accent.withValues(alpha: 0.25)
              : Colors.white.withAlpha(18),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: onToggleExpanded,
            borderRadius: BorderRadius.circular(10),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Row(
                children: [
                  GestureDetector(
                    onTap: onToggleGroupSelection,
                    behavior: HitTestBehavior.opaque,
                    child: Padding(
                      padding: const EdgeInsets.only(right: 10),
                      child: Container(
                        width: 18,
                        height: 18,
                        decoration: BoxDecoration(
                          color: (allSelected || someSelected)
                              ? accent.withValues(alpha: 0.25)
                              : Colors.black26,
                          borderRadius: BorderRadius.circular(4),
                          border: Border.all(
                            color: (allSelected || someSelected)
                                ? accent.withValues(alpha: 0.75)
                                : Colors.white24,
                          ),
                        ),
                        alignment: Alignment.center,
                        child: allSelected
                            ? Icon(LucideIcons.check, size: 12, color: accentSoft)
                            : someSelected
                                ? Icon(LucideIcons.minus,
                                    size: 12, color: accentSoft)
                                : null,
                      ),
                    ),
                  ),
                  Expanded(
                    child: Row(
                      children: [
                        Flexible(
                          child: Text(
                            group.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: Colors.white,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          '($selectedInGroup/$total)',
                          style: TextStyle(
                            fontSize: 12,
                            color: textMuted,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: statusBg,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: statusBorder),
                    ),
                    child: Text(
                      statusLabel,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: statusColor,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Icon(
                    expanded
                        ? LucideIcons.chevronDown
                        : LucideIcons.chevronRight,
                    size: 16,
                    color: textMuted,
                  ),
                ],
              ),
            ),
          ),
          if (expanded) ...[
            Divider(color: Colors.white.withAlpha(14), height: 1),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
              child: Column(
                children: [
                  for (var i = 0; i < group.entries.length; i++) ...[
                    if (i > 0) const SizedBox(height: 6),
                    _PreviewRow(
                      item: group.entries[i].item,
                      checked: selectedKeys.contains(group.entries[i].key),
                      previewTranslations: previewTranslations,
                      resolutionAction: resolutionActions[group.entries[i].key],
                      accent: accent,
                      accentSoft: accentSoft,
                      textMuted: textMuted,
                      subtitle: buildSubtitle(group.entries[i].item),
                      metrics: buildMetrics(group.entries[i].item),
                      fallbackIcon: iconForType(group.entries[i].item.type),
                      onToggle: () => onToggleEntry(group.entries[i].key),
                      onSelectAction: (action) =>
                          onSetResolutionAction(group.entries[i].key, action),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
