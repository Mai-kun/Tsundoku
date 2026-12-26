/// Displays a franchise from its live member records.
library;

import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart' show CancelToken;
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../entities/media/model/media_labels.dart';
import '../entities/media/model/progress_rules.dart';
import '../entities/media/model/series_step.dart';
import '../features/franchises/franchise_dialogs.dart';
import '../features/prefetch-details/media_detail_prefetch.dart';
import '../shared/api/api.dart';
import '../shared/api/server_session.dart';
import '../shared/api/franchises.dart';
import '../shared/api/server_connections.dart';
import '../shared/i18n/index.dart';
import '../shared/platform/platform.dart';
import '../shared/theme/tsundoku_tokens.dart';
import '../shared/types/index.dart';
import '../shared/ui/button.dart';
import '../shared/ui/confirm_dialog.dart';
import '../shared/ui/lightbox.dart';
import '../shared/ui/panel.dart';
import '../shared/ui/popover_menu.dart';
import '../shared/ui/selection_tile.dart';
import '../shared/ui/toast.dart';
import '../shared/ui/tsundoku_image.dart';
import '../widgets/media-card/card_title_block.dart' show cardCaptionHeight;
import '../widgets/media-card/card_types.dart';
import '../widgets/media-card/media_card.dart';
import '../widgets/media-detail/completion_ring.dart';
import '../widgets/media-detail/detail_characteristics_panel.dart';
import '../widgets/media-detail/detail_formatters.dart' as detail;
import '../widgets/media-detail/detail_hero_columns.dart';
import '../widgets/media-detail/detail_page_layout.dart';
import '../widgets/media-detail/detail_synopsis_body.dart';
import '../widgets/media-detail/detail_synopsis_tab.dart';
import '../widgets/media-detail/detail_tabs.dart';
import '../widgets/media-detail/detail_types.dart' show SpecRow, SubTab;
import '../widgets/media-detail/sections/media_files_section.dart';
import '../widgets/media-detail/sections/notes_section.dart';
import '../widgets/media-detail/sections/quick_facts_section.dart';
import '../widgets/media-detail/sections/quotes_section.dart';
import '../widgets/media-detail/sections/detail_records_layout.dart';
import '../widgets/media-grid/media_grid.dart' show columnsForWidth;

part '../features/franchises/group_detail_sections.dart';
part '../features/franchises/group_detail_editor.dart';

enum _GroupTab { overview, gallery, related, recommendations }

class FranchiseGroupDetailView extends ConsumerStatefulWidget {
  const FranchiseGroupDetailView({
    super.key,
    required this.franchiseId,
    required this.onOpenMember,
    required this.onBack,
    this.hasShellBack = false,
    required this.onLibraryChanged,
    this.refreshKey = 0,
    this.initialTab = 'overview',
    this.onTabChanged,
    this.onUngrouped,
  });

  final String franchiseId;
  final ValueChanged<String> onOpenMember;
  final VoidCallback onBack;
  final bool hasShellBack;
  final VoidCallback onLibraryChanged;
  final int refreshKey;
  final String initialTab;
  final ValueChanged<String>? onTabChanged;
  final VoidCallback? onUngrouped;

  @override
  ConsumerState<FranchiseGroupDetailView> createState() =>
      _FranchiseGroupDetailViewState();
}

class _FranchiseGroupDetailViewState
    extends ConsumerState<FranchiseGroupDetailView>
    with ServerDataState<FranchiseGroupDetailView> {
  FranchiseDetails? _group;
  Object? _loadError;
  int _loadVersion = 0;
  CancelToken? _loadCancellation;
  _GroupTab _tab = _GroupTab.overview;
  String? _viewedCoverId;
  String? _selectedSynopsisId;
  bool _showAllSynopses = false;
  final _busy = <String>{};

  TsundokuApi get _api => ref.read(apiClientProvider);

  _GroupTab get _initialTab =>
      _GroupTab.values
          .where((tab) => tab.name == widget.initialTab)
          .firstOrNull ??
      _GroupTab.overview;

  bool _isCurrent(String id, TsundokuApi client) =>
      isCurrentServerData &&
      id == widget.franchiseId &&
      identical(client, _api);

  @override
  void initState() {
    super.initState();
    _tab = _initialTab;
    ref.listenManual(
      apiClientProvider,
      (_, _) => unawaited(_load(reset: true)),
    );
    unawaited(_load());
  }

  @override
  void didUpdateWidget(covariant FranchiseGroupDetailView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.franchiseId != oldWidget.franchiseId) {
      unawaited(_load(reset: true));
    } else if (widget.refreshKey != oldWidget.refreshKey) {
      unawaited(_load());
    }
  }

  @override
  void dispose() {
    _loadCancellation?.cancel();
    super.dispose();
  }

  Future<void> _load({bool reset = false}) async {
    final client = _api;
    final id = widget.franchiseId;
    final version = ++_loadVersion;
    _loadCancellation?.cancel();
    final cancellation = CancelToken();
    _loadCancellation = cancellation;
    if (reset) {
      setState(() {
        _group = null;
        _loadError = null;
        _selectedSynopsisId = null;
        _showAllSynopses = false;
        _viewedCoverId = null;
        _tab = _initialTab;
        _busy.clear();
      });
    } else if (_loadError != null) {
      setState(() => _loadError = null);
    }

    try {
      final group = await client.getFranchiseDetails(
        id,
        cancelToken: cancellation,
      );
      if (!isCurrentServerData || version != _loadVersion) return;
      setState(() {
        if (group.customCoverUrl != null &&
            group.customCoverUrl != _group?.customCoverUrl) {
          _viewedCoverId = null;
        }
        _group = group;
        final synopses = _availableSynopses(group);
        if (!_showAllSynopses &&
            !synopses.any((part) => part.mediaId == _selectedSynopsisId)) {
          final withText = synopses.where(
            (part) => part.synopsis?.trim().isNotEmpty ?? false,
          );
          final active = withText.where(
            (part) => group.memberProgress.any(
              (member) =>
                  member.mediaId == part.mediaId &&
                  member.completionStatus == MediaStatus.inProgress,
            ),
          );
          _selectedSynopsisId =
              (active.firstOrNull ??
                      withText.firstOrNull ??
                      synopses.firstOrNull)
                  ?.mediaId;
        }
        final covers = _availableCovers(group);
        if (!covers.any((cover) => cover.mediaId == _viewedCoverId)) {
          _viewedCoverId = null;
        }
      });
    } catch (error) {
      if (!isCurrentServerData || version != _loadVersion) return;
      setState(() => _loadError = error);
    }
  }

  void _reportError(Object error) {
    final t = ref.read(tProvider);
    showToast(
      ref,
      ToastOptions(
        title: t.toast.actionFailed,
        description: errorMessage(error, t.locale),
        type: ToastType.error,
      ),
    );
  }

  Future<void> _write(
    String key,
    Future<void> Function(TsundokuApi client, String franchiseId) action, {
    bool libraryChanged = true,
    VoidCallback? onDone,
  }) async {
    if (!isCurrentServerData || !_busy.add(key)) return;
    final client = _api;
    final id = widget.franchiseId;
    setState(() {});
    try {
      await action(client, id);
      if (!_isCurrent(id, client)) return;
      if (libraryChanged) widget.onLibraryChanged();
      if (!isCurrentServerData) return;
      if (onDone == null) {
        await _load();
      } else {
        onDone();
      }
    } catch (error) {
      if (!_isCurrent(id, client)) return;
      _reportError(error);
      if (onDone == null) await _load();
    } finally {
      if (_isCurrent(id, client)) {
        setState(() => _busy.remove(key));
      }
    }
  }

  Future<void> _editGroup(FranchiseDetails group) async {
    final id = widget.franchiseId;
    final client = _api;
    final changed = await showEditFranchiseDialog(
      context,
      group,
      onUngrouped: () {
        if (!_isCurrent(id, client)) return;
        widget.onLibraryChanged();
        (widget.onUngrouped ?? widget.onBack)();
      },
    );
    if (!changed || !_isCurrent(id, client)) return;
    widget.onLibraryChanged();
    if (isCurrentServerData) await _load();
  }

  Future<void> _ungroup() async {
    final t = ref.read(tProvider);
    final id = widget.franchiseId;
    final client = _api;
    final confirmed = await confirmAction(
      ref,
      ConfirmRequest(
        key: 'ungroup-franchise',
        title: t.franchise.ungroupConfirm,
        description: t.franchise.ungroupHint,
        confirmLabel: t.franchise.ungroup,
        danger: true,
        allowRemember: false,
      ),
    );
    if (!confirmed || !_isCurrent(id, client)) return;
    await _write(
      'group',
      (api, id) => api.deleteFranchise(id),
      onDone: widget.onUngrouped ?? widget.onBack,
    );
  }

  Future<void> _step(
    MediaItem item,
    FranchiseMemberProgress progress,
    int delta,
  ) => _write(item.id, (api, _) async {
    final next = clampProgress(
      progress.currentProgress + delta,
      progress.totalProgress,
    );
    if (next == progress.currentProgress) return;
    switch (item.type) {
      case MediaType.movie:
        await api.updateStatus(
          item.id,
          next > 0 ? MediaStatus.completed : MediaStatus.planned,
          cycleToken: item.cycleToken,
        );
      case MediaType.tvshow:
        final current = await api.getMediaItem(item.id);
        if (current.cycleToken != item.cycleToken) throw ApiError(409);
        for (final step in seriesStepsToTotal(current.seasons ?? [], next)) {
          if (!isCurrentServerData || !identical(api, _api)) return;
          await api.setSeasonProgress(
            step.seasonId,
            step.currentEpisode,
            cycleToken: item.cycleToken,
          );
        }
      case MediaType.book:
        await _writeBookProgress(api, item, next, progress.progressUnit);
      case MediaType.manga:
      case MediaType.game:
        await api.setProgress(item.id, next, cycleToken: item.cycleToken);
    }
    if (isCurrentServerData && identical(api, _api)) {
      ref.read(mediaDetailCacheProvider).invalidate(item.id);
    }
  });

  Future<void> _writeBookProgress(
    TsundokuApi api,
    MediaItem book,
    int next,
    String? progressUnit,
  ) async {
    if (progressUnit == 'pages' ||
        progressUnit == 'chapters' ||
        progressUnit == 'volumes') {
      await api.setFranchiseBookProgress(
        book.id,
        next,
        progressUnit!,
        cycleToken: book.cycleToken,
      );
      return;
    }
    final novel = book.format == 'light_novel' || book.format == 'web_novel';
    final unit = _memberProgressUnit(book);
    if (unit == (novel ? 'chapters' : 'pages')) {
      await api.setProgress(book.id, next, cycleToken: book.cycleToken);
    } else {
      await api.setFranchiseBookProgress(
        book.id,
        next,
        unit,
        cycleToken: book.cycleToken,
      );
    }
  }

  Future<bool> _writeNote(String memberId, String text) async {
    var saved = false;
    await _write(memberId, (api, _) async {
      await api.updateMedia(memberId, UpdateMediaPayload(notes: text));
      if (isCurrentServerData && identical(api, _api)) {
        ref.read(mediaDetailCacheProvider).invalidate(memberId);
        saved = true;
      }
    }, libraryChanged: false);
    return saved;
  }

  Future<bool> _writeQuote(
    String memberId,
    String? quoteId,
    _RecordInput? value,
  ) async {
    var saved = false;
    await _write(memberId, (api, _) async {
      final member = await api.getMediaItem(memberId);
      final raw = member.quotesJson;
      final quotes = raw == null || raw.trim().isEmpty
          ? <Object?>[]
          : List<Object?>.of(jsonDecode(raw) as List);
      final index = quotes.indexWhere(
        (existing) =>
            quoteId != null &&
            existing is Map &&
            (existing['id'] ?? existing['Id']) == quoteId,
      );
      if (quoteId != null && index < 0) return;
      if (value == null) {
        quotes.removeAt(index);
      } else {
        final now = DateTime.now().toUtc();
        final updated = <String, Object?>{
          if (index >= 0)
            if (quotes[index] case final Map<String, dynamic> prior) ...prior,
          'id': quoteId ?? now.microsecondsSinceEpoch.toString(),
          'text': value.text,
          'pageOrContext': value.position,
        };
        updated.putIfAbsent('createdAt', () => now.toIso8601String());
        if (index >= 0) {
          quotes[index] = updated;
        } else {
          quotes.insert(0, updated);
        }
      }
      await api.updateMedia(
        memberId,
        UpdateMediaPayload(quotesJson: jsonEncode(quotes)),
      );
      if (isCurrentServerData && identical(api, _api)) {
        ref.read(mediaDetailCacheProvider).invalidate(memberId);
        saved = true;
      }
    }, libraryChanged: false);
    return saved;
  }

  Future<void> _deleteRecord(String memberId, {String? quoteId}) async {
    final t = ref.read(tProvider);
    final id = widget.franchiseId;
    final client = _api;
    final confirmed = await confirmAction(
      ref,
      ConfirmRequest(
        key: quoteId == null
            ? 'delete-franchise-member-note'
            : 'delete-franchise-member-quote',
        title: quoteId == null
            ? t.franchise.deleteNote
            : t.franchise.deleteQuote,
        confirmLabel: t.common.delete,
        danger: true,
        allowRemember: false,
      ),
    );
    if (!confirmed || !_isCurrent(id, client)) return;
    if (quoteId == null) {
      await _writeNote(memberId, '');
    } else {
      await _writeQuote(memberId, quoteId, null);
    }
  }

  Future<void> _useFile(FranchiseFile entry, {required bool download}) async {
    final api = _api;
    try {
      if (download) {
        final bytes = await api.downloadMediaFile(entry.mediaId, entry.file.id);
        await platformService.saveFile(
          suggestedName: entry.file.fileName,
          bytes: bytes,
        );
      } else {
        await api.openMediaFile(entry.mediaId, entry.file.id);
      }
    } catch (error) {
      if (isCurrentServerData && identical(api, _api)) _reportError(error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(tProvider);
    final group = _group;
    final (sidebar, content) = switch (group) {
      null when _loadError != null => (
        null,
        _GroupLoadState(
          t: t,
          error: _loadError!,
          onRetry: () => unawaited(_load()),
        ),
      ),
      null => (const _GroupSkeletonPoster(), const _GroupSkeletonContent()),
      _ => (_buildSidebar(group, t), _buildContent(group, t)),
    };

    final margin = Workspace.margin(MediaQuery.sizeOf(context).width);
    return DetailPageLayout(
      padding: EdgeInsets.fromLTRB(
        margin,
        Workspace.inset,
        margin,
        Workspace.group,
      ),
      hasShellBack: widget.hasShellBack,
      back: _GroupBack(label: t.detail.backToLibrary, onBack: widget.onBack),
      sidebar: sidebar == null
          ? null
          : KeyedSubtree(
              key: const ValueKey('franchise-detail-sidebar'),
              child: sidebar,
            ),
      content: KeyedSubtree(
        key: const ValueKey('franchise-detail-content'),
        child: content,
      ),
    );
  }

  Widget _buildSidebar(FranchiseDetails group, Translations t) => _GroupSidebar(
    t: t,
    group: group,
    coverId: _viewedCoverId,
    coverBusy: _busy.contains('cover'),
    actionsBusy: _busy.contains('group'),
    onCover: (id) => setState(() => _viewedCoverId = id),
    onPrimaryCover: (id) => unawaited(
      _write(
        'cover',
        (api, groupId) => api.updateFranchise(groupId, {
          'primaryCoverMediaId': id,
          if (group.customCoverUrl != null) 'customCoverUrl': null,
        }),
      ),
    ),
    onEdit: () => unawaited(_editGroup(group)),
    onUngroup: () => unawaited(_ungroup()),
  );

  Widget _buildContent(FranchiseDetails group, Translations t) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (_loadError case final error?)
        _GroupLoadState(t: t, error: error, onRetry: () => unawaited(_load())),
      DetailHeroColumns(
        primary: DetailHeroPanel(
          key: const ValueKey('franchise-hero-primary'),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                group.summary.title,
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: Workspace.tight),
              _GroupQuickFacts(t: t, summary: group.summary),
              const SizedBox(height: Workspace.inset),
              Flexible(
                child: _GroupSynopsisPanel(
                  t: t,
                  synopses: _availableSynopses(group),
                  selectedId: _showAllSynopses ? null : _selectedSynopsisId,
                  onSelect: (id) => setState(() {
                    _showAllSynopses = id == null;
                    _selectedSynopsisId = id;
                  }),
                ),
              ),
            ],
          ),
        ),
        characteristics: KeyedSubtree(
          key: const ValueKey('franchise-hero-characteristics'),
          child: _GroupCharacteristics(t: t, group: group),
        ),
      ),
      const SizedBox(height: Workspace.field),
      DetailTabs(
        active: SubTab.fromWire(_tab.name),
        // The franchise has member progress. Episodes stay on member detail.
        mediaType: '',
        seasonProgress: null,
        relatedCount: group.members.length,
        galleryCount: group.gallery.length,
        onSelect: (selection) {
          final tab = _GroupTab.values.byName(selection.wire);
          if (tab == _tab) return;
          setState(() => _tab = tab);
          widget.onTabChanged?.call(tab.name);
        },
      ),
      const SizedBox(height: Workspace.inset),
      _buildTab(group, t),
    ],
  );

  Widget _buildTab(FranchiseDetails group, Translations t) => switch (_tab) {
    _GroupTab.overview => _buildOverview(group, t),
    _GroupTab.gallery => _GroupGallery(
      t: t,
      gallery: group.gallery,
      onOpen: (url) => ref.read(lightboxProvider.notifier).openLightbox(url),
    ),
    _GroupTab.related => _GroupRelated(
      t: t,
      members: group.members,
      onOpen: widget.onOpenMember,
    ),
    _GroupTab.recommendations => _GroupRecommendations(
      t: t,
      recommendations: group.recommendations,
      busy: _busy,
      onOpen: widget.onOpenMember,
      onAdd: (itemId) => unawaited(
        _write(
          itemId,
          (api, id) => api.updateFranchise(id, {
            'addMemberIds': [itemId],
          }),
        ),
      ),
      onBlacklist: (itemId) => unawaited(
        _write(
          itemId,
          (api, id) => api.blacklistFranchiseRecommendation(id, itemId),
          libraryChanged: false,
        ),
      ),
    ),
  };

  Widget _buildOverview(FranchiseDetails group, Translations t) {
    final memberById = {for (final member in group.members) member.id: member};
    final unitById = {
      for (final member in group.memberProgress)
        member.mediaId:
            member.progressUnit ??
            _memberProgressUnit(memberById[member.mediaId]),
    };
    final units = unitById.values.toSet();
    final localServer = ref.watch(
      serverConnectionsProvider.select((server) => server.isLocalServer),
    );
    return _GroupOverviewColumns(
      main: [
        _GroupProgressPanel(
          t: t,
          progress: group.progress,
          unitLabel: _groupProgressUnitLabel(
            units.length == 1 ? units.single : null,
            t,
          ),
          unitById: unitById,
          mixedUnits: units.length > 1,
          isGame: group.summary.mediaType == 'game',
          members: group.memberProgress,
          busy: _busy,
          onOpen: widget.onOpenMember,
          onStep: (progress, delta) {
            final member = memberById[progress.mediaId];
            if (member != null) unawaited(_step(member, progress, delta));
          },
        ),
        _GroupRecords(
          key: ValueKey(group.summary.franchiseId),
          t: t,
          group: group,
          busy: _busy,
          onSaveNote: _writeNote,
          onDeleteNote: (entry) => unawaited(_deleteRecord(entry.mediaId)),
          onSaveQuote: (input, quoteId) =>
              _writeQuote(input.memberId, quoteId, input),
          onDeleteQuote: (entry) =>
              unawaited(_deleteRecord(entry.mediaId, quoteId: entry.quote.id)),
        ),
        _GroupFiles(
          t: t,
          files: group.files,
          onOpen: localServer
              ? (entry) => unawaited(_useFile(entry, download: false))
              : null,
          onDownload: (entry) => unawaited(_useFile(entry, download: true)),
        ),
      ],
      aside: [
        _GroupRatings(t: t, group: group),
        _GroupPeople(t: t, group: group),
      ],
    );
  }
}
