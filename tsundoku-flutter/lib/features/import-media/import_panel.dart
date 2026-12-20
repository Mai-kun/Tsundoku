/// 1:1 port of `mediatracker-ui/src/features/import-media/ImportPanel.svelte`.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import 'package:tsundoku_flutter/features/import-media/import_preview_modal.dart';
import 'package:tsundoku_flutter/features/import-media/mangalib_auth.dart';
import 'package:tsundoku_flutter/shared/api/api.dart';
import 'package:tsundoku_flutter/shared/api/jobs_client.dart';
import 'package:tsundoku_flutter/shared/api/server_connections.dart';
import 'package:tsundoku_flutter/shared/i18n/index.dart';
import 'package:tsundoku_flutter/shared/platform/platform.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_tokens.dart';
import 'package:tsundoku_flutter/shared/types/dtos.dart';
import 'package:tsundoku_flutter/shared/ui/badge.dart';
import 'package:tsundoku_flutter/shared/ui/button.dart';
import 'package:tsundoku_flutter/shared/ui/context_menu_controller.dart';
import 'package:tsundoku_flutter/shared/ui/modal.dart';
import 'package:tsundoku_flutter/shared/ui/segmented_control.dart';
import 'package:tsundoku_flutter/shared/ui/text_field.dart';
import 'package:tsundoku_flutter/shared/ui/toast.dart';
import 'package:tsundoku_flutter/shared/ui/tsundoku_image.dart';
import 'package:tsundoku_flutter/shared/utils/ui_settings.dart';

enum ImportProvider {
  anilist('anilist', 'AniList', 'AL'),
  mangalib('mangalib', 'MangaLib', 'ML'),
  mal('mal', 'MyAnimeList', 'MAL'),
  shikimori('shikimori', 'Shikimori', 'SH'),
  letterboxd('letterboxd', 'Letterboxd', 'L'),
  goodreads('goodreads', 'Goodreads', 'G'),
  steam('steam', 'Steam', 'S'),
  anixart('anixart', 'Anixart', 'AX'),
  custom('custom', '', '{ }');

  static const visibleProviders = [anilist, mangalib, steam, anixart, custom];
  static const fileFormats = [custom, goodreads, letterboxd, mal, shikimori];

  final String id;
  final String label;
  final String iconText;
  const ImportProvider(this.id, this.label, this.iconText);

  String labelFor(Translations t) =>
      this == custom ? t.importModal.customTitle : label;

  String subtitleFor(Translations t) => switch (this) {
    anilist => t.importModal.subtitleAnilist,
    mangalib => t.importModal.subtitleMangalib,
    mal => 'XML / JSON / GZ',
    shikimori => 'XML / JSON',
    letterboxd || goodreads => 'CSV',
    steam => t.importModal.subtitleSteam,
    anixart => t.importModal.subtitleAnixart,
    custom => t.importModal.subtitleCustom,
  };
}

class ImportPanel extends ConsumerStatefulWidget {
  final VoidCallback? onImportCompleted;
  final ValueChanged<String>? onNavigateToList;
  final ValueChanged<String>? onNavigateToMedia;
  final VoidCallback? onClose;
  final bool showCloseButton;
  final String? initialProviderId;

  const ImportPanel({
    super.key,
    this.onImportCompleted,
    this.onNavigateToList,
    this.onNavigateToMedia,
    this.onClose,
    this.showCloseButton = false,
    this.initialProviderId,
  });

  @override
  ConsumerState<ImportPanel> createState() => ImportPanelState();
}

class ImportPanelState extends ConsumerState<ImportPanel> {
  ImportProvider _provider = ImportProvider.anilist;
  ({String name, Uint8List bytes})? _file;
  bool _dragging = false;

  // AniList
  String _anilistMode = 'profile'; // 'profile' | 'file'
  final TextEditingController _anilistUsernameController =
      TextEditingController();

  // Steam
  String _steamMode = 'profile'; // 'profile' | 'file'
  final TextEditingController _steamProfileController = TextEditingController();
  final TextEditingController _steamApiKeyController = TextEditingController();
  bool _steamKeyConfigured = false;
  bool _steamSkipShortSessions = true;
  bool _steamSyncAchievements = true;
  bool _saveSteamKey = false;

  // MangaLib
  String _mangalibMode = 'collector'; // 'collector' | 'file'
  final TextEditingController _mangalibProfileController =
      TextEditingController();
  final List<int> _mangalibSites = <int>[1, 5, 3, 2, 4];
  static const _socialLibSites = [
    (id: 1, name: 'MangaLib'),
    (id: 5, name: 'AnimeLib'),
    (id: 3, name: 'RanobeLib'),
    (id: 2, name: 'SlashLib / YaoiLib'),
    (id: 4, name: 'HentaiLib'),
  ];
  final _mangalibTokenController = TextEditingController();
  final _mangalibJsonController = TextEditingController();
  bool _mangalibIncludeCustomFolders = true;
  bool _mangalibDetectBusy = false;
  bool _mangalibTokenBusy = false;
  final Map<String, bool> _mangalibFolderLists = {};

  bool _anixartCreateFavorites = true;

  // Common options
  bool _skipDuplicates = true;
  bool _addToList = false;
  String _listMode = 'new'; // 'new' | 'existing'
  String? _targetListId;
  final TextEditingController _newListNameController = TextEditingController();

  // Template state
  bool _showTemplate = false;
  static const _templateJson = '''[
  {
    "title": "Fullmetal Alchemist: Brotherhood",
    "type": "anime",
    "status": "completed",
    "score": 9,
    "progress": 64,
    "totalCount": 64,
    "studio": "Bones",
    "releaseYear": 2009
  },
  {
    "title": "Berserk",
    "type": "manga",
    "status": "reading",
    "score": 10,
    "progress": 350,
    "totalCount": 374,
    "author": "Kentaro Miura",
    "year": 1989
  }
]''';

  static const _templateCsv =
      'title,type,status,score,progress,totalCount,author,releaseYear';

  // State
  List<CustomListSummary> _lists = const <CustomListSummary>[];
  bool _hasSmartLists = false;
  bool _listsLoading = false;
  bool _listsFailed = false;
  DateTime? _listsCheckedAt;
  bool _steamSourceLoading = false;
  DateTime? _steamSourceCheckedAt;
  bool _mangalibStatusRequested = false;
  bool _filePickerOpen = false;
  int _fileSelectionRevision = 0;
  TextEditingController? _profileController;
  String _observedProfileText = '';
  bool _busy = false;
  String? _error;
  ImportPreviewResponseDto? _preview;
  ImportResultDto? _result;
  String? _dumpUrl;
  String? _dumpFileName;
  String? _activeResultTab;
  bool _templateCopied = false;

  /// Debounce preset writes while the user edits a source profile.
  Timer? _presetSaveTimer;
  static const _lookupFreshness = Duration(seconds: 30);

  bool _isFresh(DateTime? checkedAt) =>
      checkedAt != null &&
      DateTime.now().difference(checkedAt) < _lookupFreshness;

  @override
  void initState() {
    super.initState();
    // Restore the default source's saved settings before the first build.
    _provider = ImportProvider.values.firstWhere(
      (provider) => provider.id == widget.initialProviderId,
      orElse: () => ImportProvider.anilist,
    );
    _applyPresetToFields(_provider);
    _observeProfileText();
    if (_provider == ImportProvider.steam ||
        _provider == ImportProvider.mangalib) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _loadProviderDetails();
      });
    }
    if (_addToList && _listMode == 'existing') {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_ensureLists());
      });
    }
  }

  void _syncMangalibProfileFromAuth(Object? authUserId) {
    final validId = normalizePositiveUserId(authUserId);
    if (validId == null) return;
    if (_sanitizeProfileInput(_mangalibProfileController.text) == null) {
      _mangalibProfileController.text = validId;
    }
  }

  @override
  void dispose() {
    _presetSaveTimer?.cancel();
    _profileController?.removeListener(_onTextFieldChanged);
    _anilistUsernameController.dispose();
    _steamProfileController.dispose();
    _steamApiKeyController.dispose();
    _mangalibProfileController.dispose();
    _mangalibTokenController.dispose();
    _mangalibJsonController.dispose();
    _newListNameController.dispose();
    super.dispose();
  }

  // ------------------------------------------------------------------
  // ------------------------------------------------------------------

  void _observeProfileText() {
    _profileController?.removeListener(_onTextFieldChanged);
    _profileController = switch (_provider) {
      ImportProvider.anilist => _anilistUsernameController,
      ImportProvider.mangalib => _mangalibProfileController,
      ImportProvider.steam => _steamProfileController,
      _ => null,
    };
    _observedProfileText = _profileController?.text.trim() ?? '';
    _profileController?.addListener(_onTextFieldChanged);
  }

  void _onTextFieldChanged() {
    final text = _profileController?.text.trim() ?? '';
    if (text == _observedProfileText) return;
    _observedProfileText = text;
    if (_error != null && !_busy) setState(() => _error = null);
    // Debounce writes while typing instead of updating the file on every keystroke.
    _presetSaveTimer?.cancel();
    _presetSaveTimer = Timer(const Duration(milliseconds: 500), () {
      if (mounted) _persistPreset();
    });
  }

  /// Save the selected source's fields in its import preset.
  void _persistPreset() {
    _presetSaveTimer?.cancel();
    final notifier = ref.read(uiSettingsProvider.notifier);
    final existing = notifier.getImportPreset(_provider.id);
    final targetListId = _addToList && _listMode == 'existing'
        ? _targetListId
        : null;

    ImportPreset next;
    switch (_provider) {
      case ImportProvider.anilist:
        next = existing.copyWith(
          mode: _anilistMode == 'profile' ? 'profile' : 'file',
          lastUsername: _anilistUsernameController.text.trim(),
          skipDuplicates: _skipDuplicates,
          addToList: _addToList,
          targetListId: targetListId,
          clearTargetList: targetListId == null,
          clearLastUsername: _anilistUsernameController.text.trim().isEmpty,
        );
      case ImportProvider.mangalib:
        final mangalibInput = _sanitizeProfileInput(
          _mangalibProfileController.text,
        );
        next = existing.copyWith(
          mode: _mangalibMode == 'collector' ? 'collector' : 'file',
          lastUsername: mangalibInput,
          selectedSites: _mangalibSites.map((id) => '$id').toList()..sort(),
          skipDuplicates: _skipDuplicates,
          addToList: _addToList,
          targetListId: targetListId,
          clearTargetList: targetListId == null,
          clearLastUsername: mangalibInput == null,
          includeCustomFolders: _mangalibIncludeCustomFolders,
        );
      case ImportProvider.steam:
        next = existing.copyWith(
          mode: _steamMode == 'profile' ? 'profile' : 'file',
          lastUsername: _steamProfileController.text.trim(),
          skipDuplicates: _skipDuplicates,
          addToList: _addToList,
          targetListId: targetListId,
          clearTargetList: targetListId == null,
          clearLastUsername: _steamProfileController.text.trim().isEmpty,
          skipShortSessions: _steamSkipShortSessions,
          syncAchievements: _steamSyncAchievements,
        );
      case ImportProvider.mal:
      case ImportProvider.shikimori:
      case ImportProvider.letterboxd:
      case ImportProvider.goodreads:
      case ImportProvider.anixart:
      case ImportProvider.custom:
        next = existing.copyWith(
          mode: 'file',
          skipDuplicates: _skipDuplicates,
          addToList: _addToList,
          targetListId: targetListId,
          clearTargetList: targetListId == null,
        );
    }
    unawaited(notifier.setImportPreset(_provider.id, next));
  }

  /// Restore saved fields for a source, or keep the widget defaults if it has no preset.
  void _applyPresetToFields(ImportProvider provider) {
    final presets = ref.read(uiSettingsProvider).importPresets;
    final preset = presets[provider.id];
    _skipDuplicates = preset?.skipDuplicates ?? true;
    _addToList = preset?.addToList ?? false;
    _targetListId = preset?.targetListId;
    _listMode = _targetListId == null ? 'new' : 'existing';
    if (preset == null) return;

    switch (provider) {
      case ImportProvider.anilist:
        _anilistMode = 'profile';
        final username = preset.lastUsername;
        if (username != null) {
          _anilistUsernameController.text = username;
        }
      case ImportProvider.mangalib:
        _mangalibMode = preset.mode == 'file' ? 'file' : 'collector';
        _mangalibIncludeCustomFolders = preset.includeCustomFolders ?? true;
        final profile = _sanitizeProfileInput(preset.lastUsername);
        if (profile != null) {
          _mangalibProfileController.text = profile;
        } else if (_mangalibProfileController.text.trim() == '0') {
          _mangalibProfileController.clear();
        }
        if (preset.selectedSites.isNotEmpty) {
          final sites = preset.selectedSites
              .map((s) => int.tryParse(s))
              .whereType<int>()
              .where((id) => _socialLibSites.any((site) => site.id == id))
              .toSet();
          if (sites.isNotEmpty) {
            _mangalibSites
              ..clear()
              ..addAll(sites);
          }
        }
      case ImportProvider.steam:
        _steamMode = preset.mode == 'file' ? 'file' : 'profile';
        final profile = preset.lastUsername;
        if (profile != null) {
          _steamProfileController.text = profile;
        }
        final skipShort = preset.skipShortSessions;
        if (skipShort != null) {
          _steamSkipShortSessions = skipShort;
        }
        final syncAchievements = preset.syncAchievements;
        if (syncAchievements != null) {
          _steamSyncAchievements = syncAchievements;
        }
      case ImportProvider.mal:
      case ImportProvider.shikimori:
      case ImportProvider.letterboxd:
      case ImportProvider.goodreads:
      case ImportProvider.anixart:
      case ImportProvider.custom:
        break;
    }
  }

  // A stored destination may have been deleted or converted to a smart list.
  bool get _invalidListTarget =>
      _addToList &&
      _listMode == 'existing' &&
      (_listsLoading ||
          _listsFailed ||
          !_lists.any((list) => list.id == _targetListId));

  Future<void> _ensureLists() async {
    if (_listsLoading || _isFresh(_listsCheckedAt)) return;
    final api = ref.read(apiClientProvider);
    setState(() {
      _listsLoading = true;
      _listsFailed = false;
    });
    try {
      final lists = await api.getLists();
      if (!mounted || !identical(api, ref.read(apiClientProvider))) return;
      setState(() {
        _lists = lists.where((list) => !list.isSmart).toList();
        _hasSmartLists = lists.length != _lists.length;
        _listsCheckedAt = DateTime.now();
        if (!_lists.any((list) => list.id == _targetListId)) {
          _targetListId = null;
        }
      });
    } catch (_) {
      if (mounted && identical(api, ref.read(apiClientProvider))) {
        setState(() => _listsFailed = true);
      }
    } finally {
      if (mounted && identical(api, ref.read(apiClientProvider))) {
        setState(() => _listsLoading = false);
      }
    }
  }

  Future<void> _ensureSteamSource() async {
    if (_steamSourceLoading || _isFresh(_steamSourceCheckedAt)) return;
    final api = ref.read(apiClientProvider);
    _steamSourceLoading = true;
    try {
      final status = await api.getSourceKeyStatus('steam');
      if (!mounted || !identical(api, ref.read(apiClientProvider))) return;
      _steamSourceCheckedAt = DateTime.now();
      if (_steamKeyConfigured != status.hasKey) {
        setState(() => _steamKeyConfigured = status.hasKey);
      }
    } catch (_) {
      // A manual key remains available if settings cannot be fetched.
    } finally {
      if (mounted && identical(api, ref.read(apiClientProvider))) {
        _steamSourceLoading = false;
      }
    }
  }

  void _loadProviderDetails() {
    if (_provider == ImportProvider.steam && _steamMode == 'profile') {
      unawaited(_ensureSteamSource());
    }
    if (_provider == ImportProvider.mangalib &&
        _mangalibMode == 'collector' &&
        !_mangalibStatusRequested) {
      _mangalibStatusRequested = true;
      unawaited(
        ref
            .read(mangalibAuthProvider.notifier)
            .readMangalibStatus(
              autoDetectIfMissing: ref
                  .read(serverConnectionsProvider)
                  .isLocalServer,
            ),
      );
    }
  }

  List<String> get _allowedExtensions {
    switch (_provider) {
      case ImportProvider.mangalib:
      case ImportProvider.steam:
        return const ['json'];
      case ImportProvider.mal:
        return const ['xml', 'json', 'gz'];
      case ImportProvider.shikimori:
        return const ['xml', 'json'];
      case ImportProvider.letterboxd:
      case ImportProvider.goodreads:
      case ImportProvider.anixart:
        return const ['csv'];
      case ImportProvider.custom:
      case ImportProvider.anilist:
        return const ['json', 'csv'];
    }
  }

  String get _fileAccept => _allowedExtensions.map((ext) => '.$ext').join(', ');

  String _getHelpText(Translations t) {
    switch (_provider) {
      case ImportProvider.anilist:
        return t.importModal.helpAnilist;
      case ImportProvider.mangalib:
        return t.importModal.helpMangalib;
      case ImportProvider.mal:
        return t.importModal.helpMal;
      case ImportProvider.shikimori:
        return t.importModal.helpShikimori;
      case ImportProvider.letterboxd:
        return '${t.importModal.helpLetterboxd}\n${t.importsFlow.letterboxdWarning}';
      case ImportProvider.goodreads:
        return t.importModal.helpGoodreads;
      case ImportProvider.steam:
        return _steamMode == 'file'
            ? t.importsFlow.steamFile
            : t.importModal.helpSteam;
      case ImportProvider.anixart:
        return t.importModal.helpAnixart;
      case ImportProvider.custom:
        return t.importModal.helpCustom;
    }
  }

  Future<void> _pickFile() async {
    if (_filePickerOpen || _busy) return;
    final revision = _fileSelectionRevision;
    setState(() => _filePickerOpen = true);
    try {
      final picked = await platformService.pickFile(
        allowedExtensions: _allowedExtensions,
      );
      if (picked != null && mounted && revision == _fileSelectionRevision) {
        setState(() => _preview = null);
        _acceptFile(picked);
      }
    } catch (error) {
      if (mounted && revision == _fileSelectionRevision) {
        setState(() {
          _preview = null;
          _error = TsundokuApi.errorMessage(error, ref.read(i18nProvider));
        });
      }
    } finally {
      if (mounted) setState(() => _filePickerOpen = false);
    }
  }

  void _acceptFile(({String name, Uint8List bytes}) file) {
    if (_busy) return;
    setState(() {
      _dragging = false;
      _fileSelectionRevision++;
      if (!_acceptsFilename(file.name)) {
        _file = null;
        _error = ref.read(tProvider).importModal.invalidFile;
        return;
      }
      if (_provider == ImportProvider.letterboxd &&
          file.name.toLowerCase().contains('watchlist')) {
        _file = null;
        _error = ref.read(tProvider).importsFlow.letterboxdWatchlist;
        return;
      }
      _file = file;
      _error = null;
    });
  }

  bool _acceptsFilename(String name) {
    final lower = name.toLowerCase();
    return _allowedExtensions.any((ext) => lower.endsWith('.$ext'));
  }

  Future<void> _copyTemplate(String content) async {
    await platformService.copyText(content);
    if (mounted) {
      setState(() => _templateCopied = true);
      Future.delayed(const Duration(seconds: 2), () {
        if (mounted) setState(() => _templateCopied = false);
      });
    }
  }

  String? _sanitizeProfileInput(String? raw) {
    final trimmed = raw?.trim() ?? '';
    if (trimmed.isEmpty) return null;
    final parsed = int.tryParse(trimmed);
    if (parsed != null && parsed <= 0) return null;
    return trimmed;
  }

  Future<void> _detectMangalibBrowser() async {
    if (!ref.read(serverConnectionsProvider).isLocalServer) return;
    setState(() {
      _mangalibDetectBusy = true;
      _error = null;
    });
    try {
      final res = await ref
          .read(apiClientProvider)
          .detectMangalibBrowserSession();
      if (res != null && res.success && mounted) {
        await ref
            .read(mangalibAuthProvider.notifier)
            .adoptBrowserSession(res.userId);
        if (_sanitizeProfileInput(_mangalibProfileController.text) == null &&
            _mangalibProfileController.text.isNotEmpty) {
          _mangalibProfileController.clear();
        }
        _syncMangalibProfileFromAuth(
          res.userId ?? ref.read(mangalibAuthProvider).userId,
        );
      } else if (mounted) {
        final t = ref.read(tProvider);
        setState(() {
          _error = res?.message ?? t.importModal.mangalibAuth.detectNotFound;
        });
      }
    } catch (caught) {
      if (mounted) {
        setState(() {
          _error = TsundokuApi.errorMessage(caught, ref.read(i18nProvider));
        });
      }
    } finally {
      if (mounted) setState(() => _mangalibDetectBusy = false);
    }
  }

  Future<void> _saveMangalibToken() async {
    setState(() => _mangalibTokenBusy = true);
    try {
      final saved = await ref
          .read(mangalibAuthProvider.notifier)
          .saveMangalibToken(_mangalibTokenController.text);
      if (mounted && saved) _mangalibTokenController.clear();
    } finally {
      if (mounted) setState(() => _mangalibTokenBusy = false);
    }
  }

  Future<void> _disconnectMangalib() async {
    setState(() => _mangalibTokenBusy = true);
    try {
      final disconnected = await ref
          .read(mangalibAuthProvider.notifier)
          .disconnectMangalib();
      if (mounted && disconnected) _mangalibProfileController.clear();
    } finally {
      if (mounted) setState(() => _mangalibTokenBusy = false);
    }
  }

  Future<void> _importPastedMangalibJson(Translations t) async {
    final raw = _mangalibJsonController.text.trim();
    try {
      final json = jsonDecode(raw);
      if (json is! Map && json is! List) throw const FormatException();
    } on FormatException {
      setState(() => _error = t.importModal.invalidFile);
      return;
    }

    setState(() {
      _file = (
        name: 'tsundoku-sociallib.json',
        bytes: Uint8List.fromList(utf8.encode(raw)),
      );
    });
    await _runImport();
  }

  Future<void> _downloadDump(Translations t) async {
    try {
      final name = _dumpFileName ?? _file?.name ?? 'tsundoku-sociallib.json';
      final bytes = _dumpFileName == null
          ? _file?.bytes
          : (await ref
                    .read(apiClientProvider)
                    .dio
                    .get<List<int>>(
                      '/api/media/import/dump/${Uri.encodeComponent(name)}',
                      options: Options(responseType: ResponseType.bytes),
                    ))
                .data;
      if (bytes != null) {
        await platformService.saveFile(
          suggestedName: name,
          bytes: Uint8List.fromList(bytes),
        );
      }
    } catch (error) {
      if (mounted) {
        showToast(
          ref,
          ToastOptions(
            title: t.toast.actionFailed,
            description: errorMessage(error, t.locale),
            type: ToastType.error,
          ),
        );
      }
    }
  }

  void _toggleMangalibSite(int id) {
    setState(() {
      if (_mangalibSites.contains(id)) {
        if (_mangalibSites.length > 1) {
          _mangalibSites.remove(id);
        }
      } else {
        _mangalibSites.add(id);
      }
    });
    _persistPreset();
  }

  Future<void> _runImport() async {
    if (_busy || _preview != null || _filePickerOpen) return;
    final t = ref.read(tProvider);

    final anilistProfile =
        _provider == ImportProvider.anilist && _anilistMode == 'profile';
    final steamProfile =
        _provider == ImportProvider.steam && _steamMode == 'profile';
    final mangalibCollector =
        _provider == ImportProvider.mangalib && _mangalibMode == 'collector';

    if (anilistProfile) {
      if (_anilistUsernameController.text.trim().isEmpty) {
        setState(() => _error = t.importModal.anilistUsernameError);
        return;
      }
    } else if (steamProfile) {
      if (_steamProfileController.text.trim().isEmpty) {
        setState(() => _error = t.importModal.steamRequired);
        return;
      }
    } else if (mangalibCollector) {
      final auth = ref.read(mangalibAuthProvider);
      final manualInput = _sanitizeProfileInput(
        _mangalibProfileController.text,
      );
      final authId = normalizePositiveUserId(auth.userId);
      final idOrUrl = manualInput ?? authId ?? '';
      if (!auth.hasActiveSession && idOrUrl.isEmpty) {
        setState(() {
          _error = t.importModal.mangalibAuth.userIdRequired;
        });
        return;
      }
    } else {
      if (_file == null) {
        setState(() => _error = t.importModal.selectFileError);
        return;
      }
      if (!_acceptsFilename(_file!.name)) {
        setState(() => _error = t.importModal.invalidFile);
        return;
      }
    }

    if (_invalidListTarget) {
      setState(() => _error = t.importModal.chooseListError);
      return;
    }
    if (_addToList &&
        _listMode == 'new' &&
        _newListNameController.text.trim().isEmpty) {
      _newListNameController.text = t.importModal.defaultList(
        provider: _provider.labelFor(t),
      );
    }

    _persistPreset();
    final api = ref.read(apiClientProvider);
    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      ImportPreviewResponseDto preview;
      if (anilistProfile) {
        preview = await api.previewImportProfile(
          ImportPreviewRequest(
            provider: 'anilist',
            username: _anilistUsernameController.text.trim(),
          ),
        );
      } else if (steamProfile) {
        final val = _steamProfileController.text.trim();
        final isNumeric = RegExp(r'^\d+$').hasMatch(val);
        final apiKey = _steamApiKeyController.text.trim();
        final saveKey = _saveSteamKey && apiKey.isNotEmpty;
        preview = await api.previewImportProfile(
          ImportPreviewRequest(
            provider: 'steam',
            steamId: isNumeric ? val : null,
            profileUrl: isNumeric ? null : val,
            steamApiKey: apiKey.isNotEmpty ? apiKey : null,
            minPlaytimeMinutes: _steamSkipShortSessions ? 120 : null,
          ),
        );

        if (saveKey && mounted && identical(api, ref.read(apiClientProvider))) {
          unawaited(_storeSteamKey(api, apiKey));
        }
      } else if (mangalibCollector) {
        final auth = ref.read(mangalibAuthProvider);
        final manualInput = _sanitizeProfileInput(
          _mangalibProfileController.text,
        );
        final authId = normalizePositiveUserId(auth.userId);
        final idOrUrl = manualInput ?? authId ?? '';
        preview = await api.previewImportProfile(
          ImportPreviewRequest(
            provider: 'mangalib',
            profileUrlOrId: idOrUrl,
            siteIds: List<int>.of(_mangalibSites),
            includeCustomFolders: _mangalibIncludeCustomFolders,
            saveDump: true,
          ),
        );
      } else {
        final formData = FormData.fromMap(<String, dynamic>{
          'file': MultipartFile.fromBytes(_file!.bytes, filename: _file!.name),
          'provider': _provider.id,
          if (_provider == ImportProvider.anixart) ...{
            'customFolderStatus': 'planned',
            'createCustomLists': '$_anixartCreateFavorites',
          },
        });
        preview = await api.previewImportFile(formData);
        if (preview.items.isEmpty &&
            preview.fileReport == null &&
            mounted &&
            identical(api, ref.read(apiClientProvider))) {
          setState(() => _error = ref.read(tProvider).importsFlow.emptyFile);
          return;
        }
      }

      if (mounted && identical(api, ref.read(apiClientProvider))) {
        setState(() {
          _preview = preview;
          _mangalibFolderLists.clear();
        });
      }
    } catch (caught) {
      if (mounted && identical(api, ref.read(apiClientProvider))) {
        final msg = TsundokuApi.errorMessage(caught, ref.read(i18nProvider));
        setState(() {
          _error = msg;
        });
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _storeSteamKey(TsundokuApi api, String key) async {
    try {
      final status = await api.saveSourceKey('steam', key);
      if (mounted && identical(api, ref.read(apiClientProvider))) {
        setState(() {
          _steamSourceCheckedAt = DateTime.now();
          _steamKeyConfigured = status.hasKey;
        });
      }
    } catch (error) {
      if (!mounted || !identical(api, ref.read(apiClientProvider))) return;
      final t = ref.read(tProvider);
      ref
          .read(toastStoreProvider.notifier)
          .show(
            ToastOptions(
              title: t.toast.actionFailed,
              description: TsundokuApi.errorMessage(
                error,
                ref.read(i18nProvider),
              ),
              type: ToastType.error,
            ),
          );
    }
  }

  Future<void> _commitPreviewSelection(
    List<ParsedMediaItemDto> selectedItems, {
    int? totalPreviewCount,
    List<ParsedMediaItemDto>? skippedItems,
  }) async {
    final api = ref.read(apiClientProvider);
    if (_invalidListTarget) {
      throw Exception(ref.read(tProvider).importModal.chooseListError);
    }
    final steamId64 = _preview?.steamId64;
    final steamApiKey = steamId64 == null
        ? ''
        : _steamApiKeyController.text.trim();
    final targetListId = _addToList && _listMode == 'existing'
        ? _targetListId
        : null;
    final newListName = _addToList && _listMode == 'new'
        ? _newListNameController.text.trim()
        : null;

    final customFolders = <String, Map<String, Object>>{};
    if (_provider == ImportProvider.mangalib) {
      for (final item in selectedItems) {
        final folder = item.folderName?.trim();
        if (item.isCustomFolder == true &&
            folder != null &&
            folder.isNotEmpty) {
          customFolders[folder] = {
            'status': item.status.toString(),
            'createList': _mangalibFolderLists[folder] ?? true,
          };
        }
      }
    }
    final res = await api.commitImport(
      ImportCommitRequest(
        items: selectedItems,
        skipDuplicates: _skipDuplicates,
        targetListId: targetListId,
        newListName: newListName,
        totalPreviewCount: totalPreviewCount,
        skippedItems: skippedItems,
        steamId64: steamId64,
        steamApiKey: steamApiKey.isEmpty ? null : steamApiKey,
        syncSteamPlayer: steamId64 == null || _steamSyncAchievements,
        createCustomLists: _provider == ImportProvider.anixart
            ? _anixartCreateFavorites
            : _provider == ImportProvider.mangalib,
        customFolderConfigs: customFolders.isEmpty
            ? null
            : jsonEncode(customFolders),
      ),
    );

    if (mounted && identical(api, ref.read(apiClientProvider))) {
      setState(() {
        _dumpUrl = _preview?.dumpUrl ?? res.dumpUrl;
        _dumpFileName = _preview?.dumpFileName ?? res.dumpFileName;
        _preview = null;
        _result = res;
        _activeResultTab = res.clarificationCount > 0 ? 'clarification' : null;
      });
      final jobsNotifier = ref.read(jobsClientProvider.notifier);
      jobsNotifier.startActivePolling();
      unawaited(jobsNotifier.refreshPendingMatches());
      widget.onImportCompleted?.call();
      _listsCheckedAt = null;
    }
  }

  void _resetResult() {
    setState(() {
      _preview = null;
      _result = null;
      _file = null;
      _dumpUrl = null;
      _dumpFileName = null;
      _error = null;
      _activeResultTab = null;
    });
    if (_addToList && _listMode == 'existing') unawaited(_ensureLists());
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(tProvider);
    final theme = TsundokuTheme.of(context);
    ref.listen<MangalibAuthState>(mangalibAuthProvider, (_, next) {
      _syncMangalibProfileFromAuth(next.userId);
    });
    ref.listen(apiClientProvider, (_, _) {
      setState(() {
        _lists = const [];
        _hasSmartLists = false;
        _listsCheckedAt = null;
        _steamSourceCheckedAt = null;
        _listsLoading = _listsFailed = false;
        _steamSourceLoading = _steamKeyConfigured = false;
        _mangalibStatusRequested = false;
        _targetListId = null;
        _fileSelectionRevision++;
        _file = null;
        _preview = null;
      });
      _loadProviderDetails();
      if (_addToList && _listMode == 'existing') unawaited(_ensureLists());
    });

    return Stack(
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            // Section Header (space-y-6 = 24px)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        t.importModal.title,
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w600,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 4), // mt-1 = 4
                      Text(
                        t.importModal.description,
                        style: TextStyle(fontSize: 13, color: theme.textMuted),
                      ),
                    ],
                  ),
                ),
                if (widget.showCloseButton && widget.onClose != null) ...[
                  const SizedBox(width: 8),
                  TsundokuButton(
                    variant: ButtonVariant.ghost,
                    size: ButtonSize.sm,
                    iconOnly: true,
                    onPressed: widget.onClose,
                    child: const Icon(LucideIcons.x, size: 18),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 24), // space-y-6 = 24px
            // Success result banner
            if (_result != null) ...[_buildResultBanner(t, theme)],

            if (_result == null) ...[
              // Block 1: Provider Selection Rail
              _buildProviderSelector(theme, t),
              const SizedBox(height: 24),

              // Block 2: Provider Specific Settings
              _buildProviderBody(t, theme),
              const SizedBox(height: 24),
              const Divider(color: Color(0x14FFFFFF), height: 1),
              const SizedBox(height: 20),

              // Block 3: Common Options (Duplicates + Destination List)
              _buildCommonOptions(t, theme),
              const SizedBox(height: 24),

              // Error alert
              if (_error != null) ...[
                Container(
                  padding: const EdgeInsets.all(14), // p-3.5 = 14
                  decoration: BoxDecoration(
                    color: const Color(0x1AF43F5E), // rose-500/10
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: const Color(0x40F43F5E),
                    ), // rose-400/25
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        LucideIcons.alertCircle,
                        size: 16,
                        color: Color(0xFFFB7185), // rose-400
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          _error!,
                          style: const TextStyle(
                            fontSize: 12,
                            color: Color(0xFFFECDD3), // rose-200
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
              ],

              // Block 4: Footer action button
              _buildSubmitButton(t, theme),
            ],
          ],
        ),
        TsundokuOverlayModal(
          isOpen: _preview != null,
          modal: ImportPreviewModal(
            isOpen: _preview != null,
            preview: _preview,
            initialSkipDuplicates: _skipDuplicates,
            onCustomListChanged: _provider == ImportProvider.mangalib
                ? (name, create) => _mangalibFolderLists[name] = create
                : null,
            onClose: () => setState(() {
              _fileSelectionRevision++;
              _preview = null;
            }),
            onReplaceFile: _filePickerOpen ? null : _pickFile,
            onConfirmCommit: _commitPreviewSelection,
          ),
        ),
      ],
    );
  }

  Widget _buildResultBanner(Translations t, TsundokuTheme theme) {
    final res = _result!;
    final metrics = [
      _buildMetricCard(
        label: t.importModal.total,
        value: '${res.totalFound}',
        valueColor: const Color(0xFFF1F5F9),
        bgColor: const Color(0x99181E2C),
        borderColor: Colors.white.withAlpha(25),
        tab: 'all',
      ),
      _buildMetricCard(
        label: t.importModal.imported,
        value: '${res.importedCount}',
        valueColor: const Color(0xFFA7F3D0),
        bgColor: const Color(0x0D10B981),
        borderColor: const Color(0x3334D399),
        tab: 'imported',
      ),
      _buildMetricCard(
        label: t.importModal.skipped,
        value: '${res.skippedDuplicates + res.mergedCount}',
        valueColor: const Color(0xFFF1F5F9),
        bgColor: const Color(0x99181E2C),
        borderColor: Colors.white.withAlpha(25),
        tab: 'skipped',
      ),
      if (res.clarificationCount > 0)
        _buildMetricCard(
          label: t.importModal.clarificationCard,
          value: '${res.clarificationCount}',
          valueColor: const Color(0xFFFCD34D),
          bgColor: const Color(0x1AF59E0B),
          borderColor: const Color(0x4DFBBF24),
          tab: 'clarification',
        ),
    ];

    return Container(
      padding: const EdgeInsets.all(24), // p-6 = 24
      decoration: BoxDecoration(
        color: const Color(0x1A10B981), // emerald-500/10
        borderRadius: BorderRadius.circular(12), // rounded-xl
        border: Border.all(color: const Color(0x4034D399)), // emerald-400/25
        boxShadow: const [
          BoxShadow(
            color: Color(0x33000000),
            blurRadius: 16,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  color: Color(0x3334D399), // emerald-400/20
                ),
                alignment: Alignment.center,
                child: const Icon(
                  LucideIcons.checkCircle2,
                  size: 24,
                  color: Color(0xFF6EE7B7), // emerald-300
                ),
              ),
              const SizedBox(width: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    t.importModal.success,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFFA7F3D0), // emerald-200
                    ),
                  ),
                  Text(
                    _provider.labelFor(t),
                    style: const TextStyle(
                      fontSize: 12,
                      color: Color(0xCC6EE7B7), // emerald-300/80
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 20), // mt-5 = 20
          LayoutBuilder(
            builder: (context, constraints) {
              const gap = 12.0;
              const preferredCardWidth = 184.0;
              final width = constraints.maxWidth;
              final fittingColumns =
                  ((width + gap) / (preferredCardWidth + gap)).floor();
              final columns = fittingColumns >= metrics.length
                  ? metrics.length
                  : fittingColumns >= 2
                  ? 2
                  : 1;
              final cardWidth = (width - gap * (columns - 1)) / columns;
              return Wrap(
                spacing: gap,
                runSpacing: gap,
                children: [
                  for (final metric in metrics)
                    SizedBox(width: cardWidth, child: metric),
                ],
              );
            },
          ),
          if (_activeResultTab != null) ...[
            const SizedBox(height: 12),
            _buildResultDetailList(res, _activeResultTab!, t, theme),
          ] else if (res.skippedTitles != null &&
              res.skippedTitles!.isNotEmpty) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0x66181E2C),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.white.withAlpha(25)),
              ),
              child: InkWell(
                onTap: () => setState(() => _activeResultTab = 'skipped'),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      t.importModal.skippedDuplicatesWithCount(
                        count: res.skippedTitles!.length,
                      ),
                      style: TextStyle(fontSize: 12, color: theme.textMuted),
                    ),
                    Icon(
                      LucideIcons.chevronDown,
                      size: 14,
                      color: theme.textMuted,
                    ),
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(height: 24), // mt-6 = 24
          Wrap(
            spacing: 12, // gap-3 = 12
            runSpacing: 12,
            children: [
              if (res.targetListId != null)
                TsundokuButton(
                  variant: ButtonVariant.primary,
                  size: ButtonSize.md,
                  onPressed: () =>
                      widget.onNavigateToList?.call(res.targetListId!),
                  child: Text(t.importModal.openList),
                ),
              if (res.clarificationCount > 0)
                TsundokuButton(
                  variant: ButtonVariant.secondary,
                  size: ButtonSize.md,
                  onPressed: () => ref
                      .read(jobsClientProvider.notifier)
                      .openModal(JobsModalTab.review),
                  child: Text(t.importModal.openClarify),
                ),
              if (res.importedCount > 0 || res.mergedCount > 0)
                TsundokuButton(
                  variant: ButtonVariant.secondary,
                  size: ButtonSize.md,
                  onPressed: () => ref
                      .read(jobsClientProvider.notifier)
                      .openModal(JobsModalTab.jobs),
                  child: Text(t.importModal.openJobs),
                ),
              if (_provider == ImportProvider.mangalib &&
                  (_dumpUrl != null || _file != null))
                TsundokuButton(
                  variant: ButtonVariant.secondary,
                  size: ButtonSize.md,
                  onPressed: () => _downloadDump(t),
                  child: Text(t.importModal.downloadBookmarksDump),
                ),
              TsundokuButton(
                variant: ButtonVariant.secondary,
                size: ButtonSize.lg,
                onPressed: _resetResult,
                child: Text(t.importModal.importAnother),
              ),
              if (widget.showCloseButton && widget.onClose != null)
                TsundokuButton(
                  variant: ButtonVariant.ghost,
                  size: ButtonSize.lg,
                  onPressed: widget.onClose,
                  child: Text(t.importModal.close),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildResultDetailList(
    ImportResultDto res,
    String tab,
    Translations t,
    TsundokuTheme theme,
  ) {
    final allItems = res.items ?? const <ImportResultItemDto>[];
    final List<ImportResultItemDto> filtered;
    if (allItems.isNotEmpty) {
      filtered = switch (tab) {
        'imported' =>
          allItems.where((i) => i.resultKind == 'Imported').toList(),
        'skipped' =>
          allItems
              .where(
                (i) =>
                    i.resultKind == 'SkippedDuplicate' ||
                    i.resultKind == 'MergedDuplicate',
              )
              .toList(),
        'clarification' =>
          allItems.where((i) => i.resultKind == 'NeedsClarification').toList(),
        _ => allItems,
      };
    } else if (tab == 'skipped' && res.skippedTitles != null) {
      filtered = res.skippedTitles!
          .map(
            (title) => ImportResultItemDto(
              title: title,
              type: 'manga',
              resultKind: 'SkippedDuplicate',
            ),
          )
          .toList();
    } else {
      filtered = const <ImportResultItemDto>[];
    }

    return Container(
      constraints: const BoxConstraints(maxHeight: 320),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: const Color(0x990F1219),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.white.withAlpha(25)),
      ),
      child: filtered.isEmpty
          ? Padding(
              padding: const EdgeInsets.all(16),
              child: Center(
                child: Text(
                  t.importModal.emptyCategoryList,
                  style: TextStyle(fontSize: 12, color: theme.textMuted),
                ),
              ),
            )
          : ListView.separated(
              shrinkWrap: true,
              itemCount: filtered.length,
              separatorBuilder: (_, _) => const SizedBox(height: 6),
              itemBuilder: (context, index) =>
                  _buildResultItemRow(filtered[index], t, theme),
            ),
    );
  }

  Widget _buildResultItemRow(
    ImportResultItemDto item,
    Translations t,
    TsundokuTheme theme,
  ) {
    final isSkipped = item.resultKind == 'SkippedDuplicate';
    final isMerged = item.resultKind == 'MergedDuplicate';
    final isClarify = item.resultKind == 'NeedsClarification';
    final cover = item.coverUrl?.trim() ?? '';
    final targetId = (isSkipped || isMerged)
        ? (item.matchedLibraryItemId ?? item.mediaItemId)
        : item.mediaItemId;

    final badgeTone = isClarify
        ? BadgeTone.warning
        : (isSkipped || isMerged)
        ? BadgeTone.info
        : BadgeTone.success;
    final badgeLabel = isClarify
        ? t.importModal.badgeClarification
        : isMerged
        ? t.importModal.badgeMerged
        : isSkipped
        ? t.importModal.badgeSkipped
        : t.importModal.badgeImported;

    String? relationText;
    if ((isSkipped || isMerged) &&
        item.matchedLibraryTitle != null &&
        item.matchedLibraryTitle!.isNotEmpty) {
      relationText = item.matchPercentage != null
          ? '→ ${t.importModal.alreadyInLibraryPercent(title: item.matchedLibraryTitle!, percent: item.matchPercentage!)}'
          : '→ ${t.importModal.alreadyInLibrarySimple(title: item.matchedLibraryTitle!)}';
    } else if (isClarify &&
        item.matchedLibraryTitle != null &&
        item.matchedLibraryTitle!.isNotEmpty) {
      relationText =
          '→ ${t.importModal.similarToPercent(title: item.matchedLibraryTitle!, percent: item.matchPercentage ?? 50)}';
    }

    final statusLabel = TargetStatus.fromStatusValue(item.status)
        .labelFor(PreviewMediaKind.fromItemType(item.type), t);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFF151A26),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.white.withAlpha(16)),
      ),
      child: Row(
        children: [
          if (cover.isNotEmpty)
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: TsundokuImage(
                imageUrl: cover,
                width: 32,
                height: 44,
                fit: BoxFit.cover,
                cacheWidth: 64,
              ),
            )
          else
            Container(
              width: 32,
              height: 44,
              decoration: BoxDecoration(
                color: const Color(0xFF1D2434),
                borderRadius: BorderRadius.circular(4),
              ),
              alignment: Alignment.center,
              child: Icon(
                LucideIcons.bookOpen,
                size: 14,
                color: theme.textMuted,
              ),
            ),
          const SizedBox(width: 10),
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
                if (relationText != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    relationText,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      color: isClarify
                          ? const Color(0xFFFCD34D)
                          : const Color(0xFF94A3B8),
                    ),
                  ),
                ],
                const SizedBox(height: 4),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    TsundokuBadge(
                      tone: badgeTone,
                      size: BadgeSize.xs,
                      child: Text(badgeLabel),
                    ),
                    if (item.sourceListName != null &&
                        item.sourceListName!.trim().isNotEmpty)
                      TsundokuBadge(
                        tone: BadgeTone.accent,
                        size: BadgeSize.xs,
                        child: Text(item.sourceListName!),
                      ),
                    if (!isSkipped)
                      Text(
                        statusLabel,
                        style: TextStyle(fontSize: 11, color: theme.textMuted),
                      ),
                    if (item.author != null && item.author!.trim().isNotEmpty)
                      Text(
                        item.author!,
                        style: TextStyle(fontSize: 11, color: theme.textMuted),
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          if (isClarify)
            TsundokuButton(
              variant: ButtonVariant.outline,
              size: ButtonSize.sm,
              onPressed: () => ref
                  .read(jobsClientProvider.notifier)
                  .openModal(JobsModalTab.review),
              child: Text(t.importModal.openClarify),
            )
          else if (targetId != null && widget.onNavigateToMedia != null)
            TsundokuButton(
              variant: ButtonVariant.ghost,
              size: ButtonSize.sm,
              onPressed: () {
                widget.onClose?.call();
                widget.onNavigateToMedia?.call(targetId);
              },
              child: Text(t.importModal.openCard),
            ),
        ],
      ),
    );
  }

  Widget _buildMetricCard({
    required String label,
    required String value,
    required Color valueColor,
    required Color bgColor,
    required Color borderColor,
    required String tab,
  }) {
    final active = _activeResultTab == tab;
    return InkWell(
      onTap: () => setState(() => _activeResultTab = active ? null : tab),
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.all(14), // p-3.5 = 14
        decoration: BoxDecoration(
          color: active ? valueColor.withValues(alpha: 0.12) : bgColor,
          borderRadius: BorderRadius.circular(8), // rounded-lg
          border: Border.all(
            color: active ? valueColor.withValues(alpha: 0.75) : borderColor,
            width: active ? 1.5 : 1.0,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: const TextStyle(fontSize: 12, color: Color(0xFF94A3B8)),
            ),
            const SizedBox(height: 4),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  value,
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: valueColor,
                  ),
                ),
                Icon(
                  active ? LucideIcons.chevronUp : LucideIcons.chevronDown,
                  size: 13,
                  color: const Color(0xFF94A3B8),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSectionHeader({
    required String title,
    String? subtitle,
    required Color dotColor,
  }) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          title,
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: Color(0xFFE2E8F0),
          ),
        ),
        if (subtitle != null)
          Text(
            subtitle,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: dotColor,
            ),
          ),
      ],
    );
  }

  void _selectImportProvider(ImportProvider provider, Translations t) {
    if (provider == _provider || _busy || _preview != null) return;
    if (_presetSaveTimer?.isActive == true) {
      _persistPreset();
    }
    final oldDefault = t.importModal.defaultList(
      provider: _provider.labelFor(t),
    );
    _profileController?.removeListener(_onTextFieldChanged);
    setState(() {
      _provider = provider;
      _fileSelectionRevision++;
      _file = null;
      _error = null;
      if (_newListNameController.text.isEmpty ||
          _newListNameController.text == oldDefault) {
        _newListNameController.text = t.importModal.defaultList(
          provider: provider.labelFor(t),
        );
      }
      _applyPresetToFields(provider);
    });
    _observeProfileText();
    _loadProviderDetails();
    if (_addToList && _listMode == 'existing') unawaited(_ensureLists());
  }

  Widget _buildProviderSelector(TsundokuTheme theme, Translations t) {
    final curTheme = theme.sourceTheme(_provider.id);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildSectionHeader(
          title: t.importModal.source,
          dotColor: curTheme.accent,
        ),
        const SizedBox(height: 10),
        LayoutBuilder(
          builder: (context, constraints) {
            final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
            final cols = constraints.maxWidth >= 640 * scale
                ? 3
                : (constraints.maxWidth >= 420 * scale ? 2 : 1);

            return GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: ImportProvider.visibleProviders.length,
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: cols,
                crossAxisSpacing: 10,
                mainAxisSpacing: 10,
                mainAxisExtent: scale > 1 ? 82 * scale : 82,
              ),
              itemBuilder: (context, index) {
                final p = ImportProvider.visibleProviders[index];
                final isSelected = _provider == p;
                final pTheme = theme.sourceTheme(p.id);

                bool hovered = false;
                final card = StatefulBuilder(
                  builder: (context, setCardState) => MouseRegion(
                    cursor: SystemMouseCursors.click,
                    onEnter: (_) => setCardState(() => hovered = true),
                    onExit: (_) => setCardState(() => hovered = false),
                    child: InkWell(
                      onTap: () => _selectImportProvider(p, t),
                      splashFactory: NoSplash.splashFactory,
                      overlayColor: const WidgetStatePropertyAll(
                        Colors.transparent,
                      ),
                      borderRadius: BorderRadius.circular(12),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 180),
                        curve: Curves.easeOutCubic,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: isSelected
                              ? pTheme.accent.withValues(alpha: 0.08)
                              : hovered
                              ? const Color(0xE61E2638)
                              : const Color(0xCC181E2C),
                          borderRadius: BorderRadius.circular(12), // rounded-xl
                          border: Border.all(
                            color: isSelected
                                ? pTheme.accent.withValues(alpha: 0.40)
                                : hovered
                                ? pTheme.accent.withAlpha(102)
                                : Colors.white.withAlpha(25),
                            width: 1.0,
                          ),
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 40,
                              height: 40,
                              decoration: BoxDecoration(
                                color: isSelected
                                    ? pTheme.accent.withValues(alpha: 0.10)
                                    : Colors.white.withValues(alpha: 0.04),
                                borderRadius: BorderRadius.circular(
                                  8,
                                ), // rounded-lg
                                border: Border.all(
                                  color: isSelected
                                      ? pTheme.accent.withValues(alpha: 0.25)
                                      : Colors.white.withAlpha(20),
                                ),
                              ),
                              alignment: Alignment.center,
                              child: Text(
                                p.iconText,
                                style: TextStyle(
                                  fontSize: p.iconText.length > 2 ? 11 : 13,
                                  fontWeight: FontWeight.w800,
                                  color: pTheme.text,
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Text(
                                    p.labelFor(t),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w600,
                                      color: Colors.white,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    p.subtitleFor(t),
                                    maxLines: 2,
                                    softWrap: true,
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      height: 1.25,
                                      color: theme.textMuted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (isSelected)
                              Icon(
                                LucideIcons.check,
                                size: 16,
                                color: pTheme.accent,
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
                if (p != ImportProvider.custom) return card;
                return Tooltip(
                  message: ImportProvider.fileFormats
                      .map((format) => format.labelFor(t))
                      .join(' · '),
                  child: card,
                );
              },
            );
          },
        ),
      ],
    );
  }

  Widget _buildProviderBody(Translations t, TsundokuTheme theme) {
    switch (_provider) {
      case ImportProvider.anilist:
        return _buildAniListBody(t, theme);
      case ImportProvider.mangalib:
        return _buildMangaLibBody(t, theme);
      case ImportProvider.steam:
        return _buildSteamBody(t, theme);
      case ImportProvider.mal:
      case ImportProvider.shikimori:
      case ImportProvider.letterboxd:
      case ImportProvider.goodreads:
      case ImportProvider.anixart:
      case ImportProvider.custom:
        return _buildFilePickerBody(t, theme);
    }
  }

  Widget _buildAniListBody(Translations t, TsundokuTheme theme) {
    final st = theme.sourceTheme('anilist');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildSectionHeader(
          title: t.importModal.anilistProfileTab,
          dotColor: st.accent,
        ),
        const SizedBox(height: 10),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              t.importModal.anilistUsername,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: theme.textSecondary,
              ),
            ),
            const SizedBox(height: 6),
            TsundokuTextField(
              controller: _anilistUsernameController,
              onSubmitted: (_) => _runImport(),
              placeholder: t.importModal.anilistUsernamePlaceholder,
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          _getHelpText(t),
          style: TextStyle(fontSize: 12, color: theme.textMuted, height: 1.5),
        ),
      ],
    );
  }

  Widget _buildSteamBody(Translations t, TsundokuTheme theme) {
    final st = theme.sourceTheme('steam');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildSectionHeader(
          title: t.importModal.fileLabel,
          dotColor: st.accent,
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: _buildTabPill(
                label: t.importModal.steamProfileTab,
                active: _steamMode == 'profile',
                onTap: () {
                  if (_steamMode == 'profile' || _busy) return;
                  setState(() {
                    _steamMode = 'profile';
                    _fileSelectionRevision++;
                  });
                  _loadProviderDetails();
                  _persistPreset();
                },
                st: st,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _buildTabPill(
                label: t.importModal.steamFileTab,
                active: _steamMode == 'file',
                onTap: () {
                  if (_steamMode == 'file' || _busy) return;
                  setState(() {
                    _steamMode = 'file';
                    _fileSelectionRevision++;
                  });
                  _persistPreset();
                },
                st: st,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (_steamMode == 'profile') ...[
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                t.importModal.steamProfile,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: theme.textSecondary,
                ),
              ),
              const SizedBox(height: 6),
              TsundokuTextField(
                controller: _steamProfileController,
                placeholder: t.importModal.steamProfilePlaceholder,
              ),
              const SizedBox(height: 14),
              Text(
                t.importModal.steamApiKey,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: theme.textSecondary,
                ),
              ),
              const SizedBox(height: 6),
              TsundokuTextField(
                controller: _steamApiKeyController,
                obscureText: true,
                placeholder: _steamKeyConfigured
                    ? t.importModal.steamKeyConfigured
                    : '••••••••••••••••••••••••••••••••',
              ),
              const SizedBox(height: 6),
              Align(
                alignment: Alignment.centerLeft,
                child: LinkContextArea(
                  url: 'https://steamcommunity.com/dev/apikey',
                  child: MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: InkWell(
                      onTap: () => platformService.openExternalUrl(
                        'https://steamcommunity.com/dev/apikey',
                      ),
                      borderRadius: BorderRadius.circular(6),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 2),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              LucideIcons.externalLink,
                              size: 13,
                              color: st.text,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              t.importModal.steamApiKeyLinkLabel,
                              style: TextStyle(
                                fontSize: 12,
                                color: st.text,
                                decoration: TextDecoration.underline,
                                decorationColor: st.text.withValues(alpha: 0.6),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              if (_steamKeyConfigured) ...[
                const SizedBox(height: 6),
                Row(
                  children: [
                    const Icon(
                      LucideIcons.check,
                      size: 14,
                      color: Color(0xFF6EE7B7),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      t.importModal.steamKeyConfigured,
                      style: const TextStyle(
                        fontSize: 12,
                        color: Color(0xFF6EE7B7),
                      ),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 12),
              _buildCheckboxRow(
                label: t.importModal.saveSteamKey,
                value: _saveSteamKey,
                accentColor: st.accent,
                onChanged: (v) => setState(() => _saveSteamKey = v ?? false),
              ),
              const SizedBox(height: 10),
              Divider(color: Colors.white.withAlpha(15), height: 1),
              const SizedBox(height: 10),
              _buildCheckboxRow(
                label: t.importModal.steamSkipShortSessions,
                value: _steamSkipShortSessions,
                accentColor: st.accent,
                onChanged: (v) {
                  setState(() => _steamSkipShortSessions = v ?? true);
                  _persistPreset();
                },
              ),
              _buildCheckboxRow(
                label: t.importModal.steamSyncAchievements,
                value: _steamSyncAchievements,
                accentColor: st.accent,
                onChanged: (v) {
                  setState(() => _steamSyncAchievements = v ?? true);
                  _persistPreset();
                },
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            _getHelpText(t),
            style: TextStyle(fontSize: 12, color: theme.textMuted, height: 1.5),
          ),
        ] else ...[
          _buildFileDropArea(
            hint: t.importModal.formats(formats: _fileAccept),
            st: st,
          ),
          const SizedBox(height: 8),
          Text(
            _getHelpText(t),
            style: TextStyle(fontSize: 12, color: theme.textMuted, height: 1.5),
          ),
        ],
      ],
    );
  }

  Widget _buildMangaLibBody(Translations t, TsundokuTheme theme) {
    final mangalibAuth = ref.watch(mangalibAuthProvider);
    final st = theme.sourceTheme('mangalib');
    final siteTags = {
      1: t.importModal.mangaLibSub,
      5: t.importModal.animeLibSub,
      3: t.importModal.ranobeLibSub,
      2: t.importModal.slashLibSub,
      4: t.importModal.hentaiLibSub,
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildSectionHeader(
          title: t.importModal.fileLabel,
          dotColor: st.accent,
        ),
        const SizedBox(height: 10),

        // 1. Mode switcher: Collector vs File
        TsundokuSegmentedControl<String>(
          animateSelection: false,
          value: _mangalibMode,
          options: [
            SegmentedOption(
              value: 'collector',
              label: t.importModal.instantCollector,
            ),
            SegmentedOption(value: 'file', label: t.importModal.jsonFile),
          ],
          onChanged: (val) {
            if (_mangalibMode == val || _busy) return;
            setState(() {
              _mangalibMode = val;
              _fileSelectionRevision++;
            });
            _loadProviderDetails();
            _persistPreset();
          },
        ),
        const SizedBox(height: 12),

        // 2. Active session / profile / file card
        if (_mangalibMode == 'collector') ...[
          _buildMangaLibCollectorCard(mangalibAuth, t, theme),
        ] else ...[
          _buildFileDropArea(hint: t.importModal.supportsMangaLibFiles, st: st),
          ExpansionTile(
            title: Text(t.importModal.pasteBookmarks),
            children: [
              TsundokuTextField(
                controller: _mangalibJsonController,
                multiline: true,
                maxLines: 5,
                placeholder: t.importModal.pasteBookmarksHint,
              ),
              const SizedBox(height: 8),
              TsundokuButton(
                variant: ButtonVariant.secondary,
                size: ButtonSize.sm,
                onPressed: _busy ? null : () => _importPastedMangalibJson(t),
                child: Text(t.importModal.start),
              ),
            ],
          ),
        ],
        const SizedBox(height: 16),

        // 3. Sites selection
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  t.importModal.socialLibSites,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFFE2E8F0),
                  ),
                ),
                Text(
                  t.importModal.selectedOf(
                    selected: _mangalibSites.length,
                    total: _socialLibSites.length,
                  ),
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                    color: st.text,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            LayoutBuilder(
              builder: (context, constraints) {
                final cols = constraints.maxWidth >= 540 ? 3 : 2;
                return GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: _socialLibSites.length,
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: cols,
                    crossAxisSpacing: 8,
                    mainAxisSpacing: 8,
                    mainAxisExtent: 52,
                  ),
                  itemBuilder: (context, index) {
                    final site = _socialLibSites[index];
                    final isChecked = _mangalibSites.contains(site.id);

                    return InkWell(
                      onTap: () => _toggleMangalibSite(site.id),
                      borderRadius: BorderRadius.circular(10),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: isChecked
                              ? Colors.white.withValues(alpha: 0.06)
                              : const Color(0x05FFFFFF),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.08),
                          ),
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 16,
                              height: 16,
                              decoration: BoxDecoration(
                                color: isChecked
                                    ? theme.accent.withValues(alpha: 0.25)
                                    : Colors.black26,
                                borderRadius: BorderRadius.circular(4),
                                border: Border.all(
                                  color: isChecked
                                      ? theme.accent.withValues(alpha: 0.65)
                                      : Colors.white24,
                                ),
                              ),
                              alignment: Alignment.center,
                              child: isChecked
                                  ? Icon(
                                      LucideIcons.check,
                                      size: 12,
                                      color: theme.accentSoft,
                                    )
                                  : null,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Text(
                                    site.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w500,
                                      color: isChecked
                                          ? Colors.white
                                          : const Color(0xFF94A3B8),
                                    ),
                                  ),
                                  Text(
                                    siteTags[site.id]!,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 10,
                                      color: theme.textMuted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ],
        ),
        if (_mangalibMode == 'collector')
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: _buildCheckboxRow(
              label: t.importModal.customFolders,
              value: _mangalibIncludeCustomFolders,
              accentColor: st.accent,
              onChanged: (value) {
                setState(() => _mangalibIncludeCustomFolders = value ?? true);
                _persistPreset();
              },
            ),
          ),
      ],
    );
  }

  Widget _buildMangaLibCollectorCard(
    MangalibAuthState mangalibAuth,
    Translations t,
    TsundokuTheme theme,
  ) {
    final validUserId = normalizePositiveUserId(mangalibAuth.userId);
    final authCopy = t.importModal.mangalibAuth;
    final isLocalServer = ref.watch(serverConnectionsProvider).isLocalServer;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (mangalibAuth.connected) ...[
          LayoutBuilder(
            builder: (context, constraints) {
              final statusBlock = Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      const Icon(
                        LucideIcons.check,
                        size: 14,
                        color: Color(0xFF34D399),
                      ),
                      Text(
                        authCopy.sessionActive,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF34D399),
                        ),
                      ),
                      if (validUserId != null)
                        Text(
                          '· ${t.importModal.linkedAccountId(id: validUserId.toString())}',
                          style: const TextStyle(
                            fontSize: 12,
                            fontFamily: 'monospace',
                            color: Color(0xFF6EE7B7),
                          ),
                        )
                      else if (mangalibAuth.maskedKey != null &&
                          mangalibAuth.maskedKey!.isNotEmpty)
                        Text(
                          '· ${mangalibAuth.maskedKey!}',
                          style: const TextStyle(
                            fontSize: 11,
                            fontFamily: 'monospace',
                            color: Colors.white,
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    authCopy.sessionReadyHint,
                    style: TextStyle(
                      fontSize: 12,
                      color: theme.textMuted,
                      height: 1.4,
                    ),
                  ),
                ],
              );

              final refreshAction = Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (isLocalServer)
                    TsundokuButton(
                      variant: ButtonVariant.secondary,
                      size: ButtonSize.sm,
                      onPressed: _mangalibDetectBusy
                          ? null
                          : _detectMangalibBrowser,
                      loading: _mangalibDetectBusy,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(LucideIcons.refreshCw, size: 13),
                          const SizedBox(width: 6),
                          Text(authCopy.refreshSession),
                        ],
                      ),
                    ),
                  TsundokuButton(
                    variant: ButtonVariant.secondary,
                    size: ButtonSize.sm,
                    onPressed: _mangalibTokenBusy ? null : _disconnectMangalib,
                    loading: _mangalibTokenBusy,
                    child: Text(authCopy.logout),
                  ),
                ],
              );

              if (constraints.maxWidth >= 560) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(child: statusBlock),
                    const SizedBox(width: 12),
                    refreshAction,
                  ],
                );
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  statusBlock,
                  const SizedBox(height: 12),
                  refreshAction,
                ],
              );
            },
          ),
          const SizedBox(height: 12),
          Divider(color: Colors.white.withAlpha(15), height: 1),
          const SizedBox(height: 12),
          Text(
            authCopy.profileInputLabel,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: theme.textSecondary,
            ),
          ),
          const SizedBox(height: 6),
          TsundokuTextField(
            controller: _mangalibProfileController,
            onSubmitted: (_) => _runImport(),
            placeholder: authCopy.profileInputPlaceholder,
          ),
        ] else ...[
          Text(
            authCopy.profileInputLabel,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: theme.textSecondary,
            ),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: TsundokuTextField(
                  controller: _mangalibProfileController,
                  onSubmitted: (_) => _runImport(),
                  placeholder: authCopy.profileInputPlaceholder,
                ),
              ),
              if (isLocalServer) const SizedBox(width: 8),
              if (isLocalServer)
                TsundokuButton(
                  variant: ButtonVariant.secondary,
                  size: ButtonSize.md,
                  onPressed: _mangalibDetectBusy
                      ? null
                      : _detectMangalibBrowser,
                  loading: _mangalibDetectBusy,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(LucideIcons.refreshCw, size: 14),
                      const SizedBox(width: 6),
                      Text(authCopy.detectFromBrowser),
                    ],
                  ),
                ),
            ],
          ),
        ],
        if (!mangalibAuth.connected) ...[
          const SizedBox(height: 8),
          TextButton(
            onPressed: () => platformService.openExternalUrl(
              'https://auth.lib.social/auth/login',
            ),
            child: Text(authCopy.openLoginPage),
          ),
          ExpansionTile(
            title: Text(authCopy.manualTokenTitle),
            children: [
              TsundokuTextField(
                controller: _mangalibTokenController,
                obscureText: true,
                placeholder: authCopy.manualTokenPlaceholder,
              ),
              const SizedBox(height: 8),
              TsundokuButton(
                variant: ButtonVariant.secondary,
                size: ButtonSize.sm,
                loading: _mangalibTokenBusy,
                onPressed: _mangalibTokenBusy ? null : _saveMangalibToken,
                child: Text(authCopy.manualTokenSave),
              ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _buildFilePickerBody(Translations t, TsundokuTheme theme) {
    final st = theme.sourceTheme(_provider.id);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (ImportProvider.fileFormats.contains(_provider)) ...[
          Text(t.importsFlow.fileFormat),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final format in ImportProvider.fileFormats)
                ChoiceChip(
                  label: Text(
                    format == ImportProvider.custom
                        ? t.importModal.subtitleCustom
                        : format.labelFor(t),
                  ),
                  selected: format == _provider,
                  onSelected: _busy
                      ? null
                      : (_) => _selectImportProvider(format, t),
                ),
            ],
          ),
          const SizedBox(height: 12),
        ],
        _buildSectionHeader(
          title: t.importModal.fileLabel,
          dotColor: st.accent,
        ),
        const SizedBox(height: 10),
        _buildFileDropArea(
          hint: t.importModal.formats(formats: _fileAccept),
          st: st,
        ),
        const SizedBox(height: 8),
        Text(
          _getHelpText(t),
          style: TextStyle(fontSize: 12, color: theme.textMuted, height: 1.5),
        ),
        if (_provider == ImportProvider.anixart) ...[
          const SizedBox(height: 12),
          _buildCheckboxRow(
            label: t.importModal.anixartFavoritesCheckbox,
            value: _anixartCreateFavorites,
            accentColor: st.accent,
            onChanged: (value) =>
                setState(() => _anixartCreateFavorites = value ?? true),
          ),
        ],
        if (_provider == ImportProvider.custom) ...[
          const SizedBox(height: 12),
          Container(
            decoration: BoxDecoration(
              color: const Color(0x99181E2C), // bg-card/60
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.white.withAlpha(20)),
            ),
            child: Column(
              children: [
                InkWell(
                  onTap: () => setState(() => _showTemplate = !_showTemplate),
                  borderRadius: BorderRadius.circular(12),
                  child: Padding(
                    padding: const EdgeInsets.all(14), // p-3.5
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            Icon(
                              LucideIcons.fileText,
                              size: 16,
                              color: st.accent,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              _showTemplate
                                  ? t.importModal.hideTemplate
                                  : t.importModal.showTemplate,
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                                color: Colors.white,
                              ),
                            ),
                          ],
                        ),
                        Icon(
                          _showTemplate
                              ? LucideIcons.chevronUp
                              : LucideIcons.chevronDown,
                          size: 16,
                          color: theme.textMuted,
                        ),
                      ],
                    ),
                  ),
                ),
                if (_showTemplate) ...[
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.black.withAlpha(50),
                      border: Border(
                        top: BorderSide(color: Colors.white.withAlpha(20)),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              t.importModal.templateJsonLabel.toUpperCase(),
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                letterSpacing: 0.8,
                                color: theme.textMuted,
                              ),
                            ),
                            TsundokuButton(
                              variant: ButtonVariant.secondary,
                              size: ButtonSize.xs,
                              onPressed: () => _copyTemplate(_templateJson),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    _templateCopied
                                        ? LucideIcons.check
                                        : LucideIcons.copy,
                                    size: 12,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    _templateCopied
                                        ? t.importModal.templateCopied
                                        : t.importModal.copyTemplate,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: Colors.black.withAlpha(100),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: Colors.white.withAlpha(25),
                            ),
                          ),
                          child: const Text(
                            _templateJson,
                            style: TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 11,
                              color: Color(0xFF6EE7B7),
                              height: 1.4,
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              t.importModal.templateCsvLabel.toUpperCase(),
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                letterSpacing: 0.8,
                                color: theme.textMuted,
                              ),
                            ),
                            TsundokuButton(
                              variant: ButtonVariant.secondary,
                              size: ButtonSize.xs,
                              onPressed: () => _copyTemplate(_templateCsv),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(LucideIcons.copy, size: 12),
                                  const SizedBox(width: 4),
                                  Text(t.importModal.copyTemplate),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: Colors.black.withAlpha(100),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: Colors.white.withAlpha(25),
                            ),
                          ),
                          child: const Text(
                            _templateCsv,
                            style: TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 11,
                              color: Color(0xFF6EE7B7),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildFileDropArea({
    required String hint,
    required ImportSourceTheme st,
  }) {
    final t = ref.watch(tProvider);
    final theme = TsundokuTheme.of(context);
    final hasFile = _file != null;
    final revision = _fileSelectionRevision;

    final borderColor = _dragging
        ? st.accent
        : (hasFile
              ? const Color(0x6610B981) // emerald-500/40
              : Colors.white.withAlpha(38)); // white/15

    final bgColor = _dragging
        ? st.surface
        : (hasFile
              ? const Color(0x0D10B981) // emerald-500/5
              : const Color(0x99181E2C)); // card/60

    return PlatformDropZone(
      onHoverChanged: (hovering) {
        if (mounted && _dragging != hovering) {
          setState(() => _dragging = hovering);
        }
      },
      onFilesDropped: (files) {
        if (files.isNotEmpty &&
            mounted &&
            revision == _fileSelectionRevision &&
            _preview == null) {
          _acceptFile((name: files.first.name, bytes: files.first.bytes));
        }
      },
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: _filePickerOpen || _busy ? null : _pickFile,
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(24), // p-6 = 24
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: borderColor, width: 2),
          ),
          child: _filePickerOpen
              ? const Center(
                  child: SizedBox.square(
                    dimension: 24,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                )
              : hasFile
              ? Column(
                  children: [
                    Container(
                      width: 48,
                      height: 48,
                      decoration: const BoxDecoration(
                        shape: BoxShape.circle,
                        color: Color(0x3310B981), // emerald-500/20
                      ),
                      alignment: Alignment.center,
                      child: const Icon(
                        LucideIcons.fileText,
                        size: 24,
                        color: Color(0xFF34D399),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      _file!.name,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      t.detail.filesSizeKb(
                        size: (_file!.bytes.length / 1024).toStringAsFixed(1),
                      ),
                      style: TextStyle(fontSize: 12, color: theme.textMuted),
                    ),
                    const SizedBox(height: 12),
                    TsundokuButton(
                      variant: ButtonVariant.secondary,
                      size: ButtonSize.sm,
                      onPressed: _busy ? null : _pickFile,
                      child: Text(t.importModal.changeFile),
                    ),
                  ],
                )
              : Column(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: const BoxDecoration(
                        shape: BoxShape.circle,
                        color: Color(0x14FFFFFF), // bg-field
                      ),
                      alignment: Alignment.center,
                      child: Icon(
                        LucideIcons.upload,
                        size: 20,
                        color: theme.textMuted,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      t.importModal.dropFile,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      hint,
                      style: TextStyle(fontSize: 12, color: theme.textMuted),
                    ),
                  ],
                ),
        ),
      ),
    );
  }

  Widget _buildCommonOptions(Translations t, TsundokuTheme theme) {
    final st = theme.sourceTheme(_provider.id);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          t.importModal.optionsTitle.toUpperCase(),
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.8,
            color: theme.textMuted,
          ),
        ),
        const SizedBox(height: 12),
        _buildCheckboxRow(
          label: t.importModal.skipDuplicates,
          value: _skipDuplicates,
          accentColor: st.accent,
          onChanged: (v) {
            setState(() => _skipDuplicates = v ?? true);
            _persistPreset();
          },
        ),
        _buildCheckboxRow(
          label: t.importModal.addToList,
          value: _addToList,
          accentColor: st.accent,
          onChanged: (v) {
            setState(() => _addToList = v ?? false);
            if (_addToList && _newListNameController.text.isEmpty) {
              _newListNameController.text = t.importModal.defaultList(
                provider: _provider.labelFor(t),
              );
            }
            if (_addToList && _listMode == 'existing') {
              unawaited(_ensureLists());
            }
            _persistPreset();
          },
        ),
        if (_addToList) ...[
          const SizedBox(height: 8),
          Container(
            margin: const EdgeInsets.only(left: 24),
            padding: const EdgeInsets.only(left: 16, top: 4),
            decoration: BoxDecoration(
              border: Border(
                left: BorderSide(color: Colors.white.withAlpha(25), width: 2),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    _buildTabPill(
                      label: t.importModal.newList,
                      active: _listMode == 'new',
                      onTap: () {
                        if (_listMode == 'new') return;
                        setState(() => _listMode = 'new');
                        _persistPreset();
                      },
                      st: st,
                    ),
                    const SizedBox(width: 8),
                    _buildTabPill(
                      label: t.importModal.existingList,
                      active: _listMode == 'existing',
                      onTap: () {
                        if (_listMode == 'existing') return;
                        setState(() => _listMode = 'existing');
                        unawaited(_ensureLists());
                        _persistPreset();
                      },
                      st: st,
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                if (_listMode == 'new') ...[
                  Text(
                    t.importModal.newListName,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: theme.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 6),
                  TsundokuTextField(
                    controller: _newListNameController,
                    placeholder: t.importModal.defaultList(
                      provider: _provider.labelFor(t),
                    ),
                  ),
                ] else ...[
                  Text(
                    t.importModal.selectList,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: theme.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 6),
                  if (_hasSmartLists)
                    Text(
                      t.views.smartMembershipHint,
                      style: TextStyle(
                        fontSize: 12,
                        color: theme.textSecondary,
                      ),
                    ),
                  if (_listsLoading)
                    const LinearProgressIndicator(minHeight: 2),
                  if (_listsFailed)
                    TextButton(
                      onPressed: _ensureLists,
                      child: Text(t.common.retry),
                    ),
                  DropdownButtonFormField<String>(
                    key: ValueKey((_provider, _listsCheckedAt, _targetListId)),
                    initialValue: _lists.any((list) => list.id == _targetListId)
                        ? _targetListId
                        : null,
                    dropdownColor: const Color(0xFF1E2230),
                    style: const TextStyle(fontSize: 13, color: Colors.white),
                    decoration: InputDecoration(
                      constraints: const BoxConstraints(
                        minHeight: 36,
                        maxHeight: 36,
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      filled: true,
                      fillColor: const Color(0xFF0F1219),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                        borderSide: const BorderSide(color: Color(0x1AFFFFFF)),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                        borderSide: const BorderSide(color: Color(0x1AFFFFFF)),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                        borderSide: BorderSide(
                          color: theme.accent.withAlpha(153),
                        ),
                      ),
                    ),
                    items: _lists.map((l) {
                      return DropdownMenuItem<String>(
                        value: l.id,
                        child: Text(l.name),
                      );
                    }).toList(),
                    onTap: _ensureLists,
                    onChanged: _lists.isEmpty
                        ? null
                        : (val) {
                            setState(() => _targetListId = val);
                            _persistPreset();
                          },
                  ),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildSubmitButton(Translations t, TsundokuTheme theme) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        IntrinsicWidth(
          child: TsundokuButton(
            variant: ButtonVariant.primary,
            size: ButtonSize.md,
            loading: _busy,
            onPressed: _busy ? null : _runImport,
            child: Text(_busy ? t.importModal.importing : t.importModal.start),
          ),
        ),
      ],
    );
  }

  Widget _buildTabPill({
    required String label,
    required bool active,
    required VoidCallback onTap,
    ImportSourceTheme? st,
    IconData? icon,
  }) {
    final activeBg = st?.surface ?? const Color(0x266366F1);
    final activeBorder = st?.border ?? const Color(0x666366F1);
    final activeText = st?.text ?? Colors.white;

    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 8,
        ), // px-3.5 py-2
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: active ? activeBg : const Color(0x99181E2C), // bg-card/60
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: active
                ? activeBorder
                : Colors.white.withAlpha(25), // border-white/10
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (icon != null) ...[
              Icon(
                icon,
                size: 14,
                color: active
                    ? (st?.accent ?? Colors.white)
                    : const Color(0xFF94A3B8),
              ),
              const SizedBox(width: 6),
            ],
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: active ? FontWeight.w600 : FontWeight.w500,
                color: active ? activeText : const Color(0xFF94A3B8),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCheckboxRow({
    required String label,
    required bool value,
    required ValueChanged<bool?> onChanged,
    Color? accentColor,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(6),
      hoverColor: Colors.transparent,
      onTap: () => onChanged(!value),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            SizedBox(
              height: 24,
              width: 24,
              child: Checkbox(
                value: value,
                overlayColor: WidgetStateProperty.resolveWith(
                  (states) => states.contains(WidgetState.hovered)
                      ? Colors.transparent
                      : null,
                ),
                activeColor: accentColor ?? const Color(0xFF6366F1),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(4),
                ),
                onChanged: onChanged,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                label,
                style: const TextStyle(fontSize: 13, color: Color(0xFFCBD5E1)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
