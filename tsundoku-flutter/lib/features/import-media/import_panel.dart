/// 1:1 port of `mediatracker-ui/src/features/import-media/ImportPanel.svelte`.
library;

import 'dart:async';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import 'package:tsundoku_flutter/features/import-media/import_preview_modal.dart';
import 'package:tsundoku_flutter/features/import-media/mangalib_auth.dart';
import 'package:tsundoku_flutter/shared/api/api.dart';
import 'package:tsundoku_flutter/shared/api/jobs_client.dart';
import 'package:tsundoku_flutter/shared/i18n/index.dart';
import 'package:tsundoku_flutter/shared/platform/platform.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_tokens.dart';
import 'package:tsundoku_flutter/shared/types/dtos.dart';
import 'package:tsundoku_flutter/shared/ui/button.dart';
import 'package:tsundoku_flutter/shared/ui/modal.dart';
import 'package:tsundoku_flutter/shared/ui/segmented_control.dart';
import 'package:tsundoku_flutter/shared/ui/text_field.dart';
import 'package:tsundoku_flutter/shared/utils/ui_settings.dart';

enum ImportProvider {
  anilist('anilist', 'AniList', 'AL', 'JSON или профиль пользователя'),
  mangalib('mangalib', 'MangaLib', 'ML', 'MangaLib / AnimeLib / RanobeLib'),
  mal('mal', 'MyAnimeList', 'MAL', 'XML / JSON'),
  shikimori('shikimori', 'Shikimori', 'SH', 'XML / JSON'),
  letterboxd('letterboxd', 'Letterboxd', 'L', 'Movie CSV'),
  goodreads('goodreads', 'Goodreads', 'G', 'Book CSV'),
  steam('steam', 'Steam', 'S', 'Games / Profile'),
  anixart('anixart', 'Anixart', 'AX', 'Экспорт аниме в CSV'),
  custom('custom', 'Свой файл', '{ }', 'Универсальный JSON / CSV');

  final String id;
  final String label;
  final String iconText;
  final String subtitle;

  const ImportProvider(this.id, this.label, this.iconText, this.subtitle);
}

class ImportPanel extends ConsumerStatefulWidget {
  final VoidCallback? onImportCompleted;
  final ValueChanged<String>? onNavigateToList;
  final VoidCallback? onClose;
  final bool showCloseButton;

  const ImportPanel({
    super.key,
    this.onImportCompleted,
    this.onNavigateToList,
    this.onClose,
    this.showCloseButton = false,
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
  final TextEditingController _steamProfileController =
      TextEditingController();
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
    (id: 1, name: 'MangaLib', tag: 'Манга', type: 'manga'),
    (id: 5, name: 'AnimeLib', tag: 'Аниме', type: 'anime'),
    (id: 3, name: 'RanobeLib', tag: 'Ранобэ', type: 'book'),
    (id: 2, name: 'SlashLib / YaoiLib', tag: 'Слэш', type: 'manga'),
    (id: 4, name: 'HentaiLib', tag: '18+', type: 'manga'),
  ];
  final bool _mangalibIncludeCustomFolders = true;
  bool _mangalibDetectBusy = false;

  // Common options
  bool _skipDuplicates = true;
  bool _addToList = false;
  String _listMode = 'new'; // 'new' | 'existing'
  String? _targetListId;
  final TextEditingController _newListNameController = TextEditingController();
  final Set<int> _selectedStatuses = <int>{1, 2, 4, 6, 5};
  static const _folderOptions = [
    (id: 1, label: 'Читаю / Смотрю'),
    (id: 2, label: 'В планах'),
    (id: 4, label: 'Прочитано'),
    (id: 6, label: 'Отложено / Жду'),
    (id: 3, label: 'Брошено / Удалено'),
    (id: 5, label: 'Любимые'),
  ];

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
  bool _busy = false;
  String? _error;
  ImportPreviewResponseDto? _preview;
  ImportResultDto? _result;
  bool _showSkippedTitles = false;
  bool _templateCopied = false;

  /// Дебаунс сохранения пресета при вводе никнейма/профиля.
  Timer? _presetSaveTimer;

  @override
  void initState() {
    super.initState();
    // Восстановление пресета провайдера по умолчанию (до первого build —
    // без setState): настройки каждого провайдера живут в settings.importPresets.
    _applyPresetToFields(ImportProvider.anilist);
    _anilistUsernameController.addListener(_onTextFieldChanged);
    _mangalibProfileController.addListener(_onTextFieldChanged);
    _steamProfileController.addListener(_onTextFieldChanged);
    _loadListsAndSources();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      await ref
          .read(mangalibAuthProvider.notifier)
          .readMangalibStatus(autoDetectIfMissing: true);
      if (!mounted) return;
      if (_sanitizeProfileInput(_mangalibProfileController.text) == null &&
          _mangalibProfileController.text.isNotEmpty) {
        _mangalibProfileController.clear();
      }
      _syncMangalibProfileFromAuth(ref.read(mangalibAuthProvider).userId);
    });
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
    _anilistUsernameController.dispose();
    _steamProfileController.dispose();
    _steamApiKeyController.dispose();
    _mangalibProfileController.dispose();
    _newListNameController.dispose();
    super.dispose();
  }

  // ------------------------------------------------------------------
  // Пресеты импорта: восстановление и сохранение (settings.importPresets).
  // ------------------------------------------------------------------

  void _onTextFieldChanged() {
    // Ввод никнейма/ID — пишем пресет дебаунсом, чтобы не дёргать файл
    // на каждый символ.
    _presetSaveTimer?.cancel();
    _presetSaveTimer = Timer(const Duration(milliseconds: 500), () {
      if (mounted) _persistPreset();
    });
  }

  List<String> _statusesAsStrings() =>
      _selectedStatuses.map((id) => '$id').toList()..sort();

  /// Кладёт текущие поля выбранного провайдера в settings.importPresets.
  void _persistPreset() {
    final notifier = ref.read(uiSettingsProvider.notifier);
    final existing = notifier.getImportPreset(_provider.id);
    final targetListId = _addToList && _listMode == 'existing'
        ? _targetListId
        : null;
    final statuses = _statusesAsStrings();

    ImportPreset next;
    switch (_provider) {
      case ImportProvider.anilist:
        next = existing.copyWith(
          mode: _anilistMode == 'profile' ? 'profile' : 'file',
          lastUsername: _anilistUsernameController.text.trim(),
          selectedLists: statuses,
          skipDuplicates: _skipDuplicates,
          addToList: _addToList,
          targetListId: targetListId,
          clearTargetList: targetListId == null,
          clearLastUsername: _anilistUsernameController.text.trim().isEmpty,
        );
      case ImportProvider.mangalib:
        final mangalibInput = _sanitizeProfileInput(_mangalibProfileController.text);
        next = existing.copyWith(
          mode: _mangalibMode == 'collector' ? 'collector' : 'file',
          lastUsername: mangalibInput,
          selectedLists: statuses,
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
          selectedLists: statuses,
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
          selectedLists: statuses,
          skipDuplicates: _skipDuplicates,
          addToList: _addToList,
          targetListId: targetListId,
          clearTargetList: targetListId == null,
        );
    }
    unawaited(notifier.setImportPreset(_provider.id, next));
  }

  /// Восстанавливает поля провайдера из settings.importPresets (если пресет
  /// уже сохранялся — иначе остаются дефолты виджета).
  void _applyPresetToFields(ImportProvider provider) {
    final presets = ref.read(uiSettingsProvider).importPresets;
    final preset = presets[provider.id];
    if (preset == null) return;

    final statuses = preset.selectedLists
        .map((s) => int.tryParse(s))
        .whereType<int>()
        .toSet();

    switch (provider) {
      case ImportProvider.anilist:
        _anilistMode = preset.mode == 'file' ? 'file' : 'profile';
        final username = preset.lastUsername;
        if (username != null) {
          _anilistUsernameController.text = username;
        }
        if (statuses.isNotEmpty) {
          _selectedStatuses
            ..clear()
            ..addAll(statuses);
        }
      case ImportProvider.mangalib:
        _mangalibMode = preset.mode == 'file' ? 'file' : 'collector';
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
          if (sites.isNotEmpty) _mangalibSites..clear()..addAll(sites);
        }
        if (statuses.isNotEmpty) {
          _selectedStatuses
            ..clear()
            ..addAll(statuses);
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
        if (statuses.isNotEmpty) {
          _selectedStatuses
            ..clear()
            ..addAll(statuses);
        }
      case ImportProvider.mal:
      case ImportProvider.shikimori:
      case ImportProvider.letterboxd:
      case ImportProvider.goodreads:
      case ImportProvider.anixart:
      case ImportProvider.custom:
        if (statuses.isNotEmpty) {
          _selectedStatuses
            ..clear()
            ..addAll(statuses);
        }
    }

    _skipDuplicates = preset.skipDuplicates;
    _addToList = preset.addToList;
    if (preset.targetListId != null) {
      _listMode = 'existing';
      _targetListId = preset.targetListId;
    }
  }

  Future<void> _loadListsAndSources() async {
    try {
      final api = ref.read(apiClientProvider);
      final results = await Future.wait([
        api.getLists(),
        api.getSources(),
      ]);
      if (mounted) {
        setState(() {
          _lists = results[0] as List<CustomListSummary>;
          final sources = results[1] as List<SourceInfo>;
          final steamSource = sources.where((s) => s.id == 'steam').firstOrNull;
          _steamKeyConfigured = steamSource?.hasKey ?? false;
        });
      }
    } catch (_) {
      // non-blocking
    }
  }

  List<String> get _allowedExtensions {
    switch (_provider) {
      case ImportProvider.mangalib:
        return const ['json'];
      case ImportProvider.mal:
        return const ['xml', 'gz'];
      case ImportProvider.shikimori:
        return const ['json', 'csv'];
      case ImportProvider.letterboxd:
      case ImportProvider.goodreads:
        return const ['csv'];
      case ImportProvider.anixart:
        return const ['zip'];
      default:
        return const ['json', 'csv'];
    }
  }

  String get _fileAccept {
    switch (_provider) {
      case ImportProvider.mal:
      case ImportProvider.shikimori:
        return '.xml,.json';
      case ImportProvider.letterboxd:
      case ImportProvider.goodreads:
      case ImportProvider.anixart:
        return '.csv';
      case ImportProvider.steam:
      case ImportProvider.anilist:
        return '.json';
      case ImportProvider.mangalib:
      case ImportProvider.custom:
        return '.json,.csv';
    }
  }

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
        return t.importModal.helpLetterboxd;
      case ImportProvider.goodreads:
        return t.importModal.helpGoodreads;
      case ImportProvider.steam:
        return t.importModal.helpSteam;
      case ImportProvider.anixart:
        return t.importModal.helpAnixart;
      case ImportProvider.custom:
        return t.importModal.helpCustom;
    }
  }

  Future<void> _pickFile() async {
    final picked = await platformService.pickFile();
    if (picked != null && mounted) {
      setState(() {
        _file = picked;
        _error = null;
      });
    }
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
    setState(() {
      _mangalibDetectBusy = true;
      _error = null;
    });
    try {
      final res =
          await ref.read(apiClientProvider).detectMangalibBrowserSession();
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

  void _toggleStatus(int id) {
    setState(() {
      if (_selectedStatuses.contains(id)) {
        if (_selectedStatuses.length > 1) {
          _selectedStatuses.remove(id);
        }
      } else {
        _selectedStatuses.add(id);
      }
    });
    _persistPreset();
  }

  Future<void> _runImport() async {
    if (_busy) return;
    final t = ref.read(tProvider);
    // Фиксируем пресет прямо перед импортом: никнейм мог быть введён
    // меньше 500 мс назад (дебаунс сохранения ещё не сработал).
    _presetSaveTimer?.cancel();
    _persistPreset();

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
        setState(() => _error = 'Укажите Steam ID или ссылку на профиль.');
        return;
      }
    } else if (mangalibCollector) {
      final auth = ref.read(mangalibAuthProvider);
      final manualInput = _sanitizeProfileInput(_mangalibProfileController.text);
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
        setState(() => _error = 'Выберите файл для импорта.');
        return;
      }
      final ext = _file!.name.split('.').last.toLowerCase();
      if (!_allowedExtensions.contains(ext)) {
        setState(() => _error = 'Неподдерживаемый формат файла: .$ext');
        return;
      }
    }

    if (_addToList && _listMode == 'existing' && _targetListId == null) {
      setState(() => _error = t.importModal.chooseListError);
      return;
    }
    if (_addToList &&
        _listMode == 'new' &&
        _newListNameController.text.trim().isEmpty) {
      setState(() => _error = 'Укажите название нового списка.');
      return;
    }

    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      final api = ref.read(apiClientProvider);
      final statusIds = _selectedStatuses.toList()..sort();
      ImportPreviewResponseDto preview;

      if (anilistProfile) {
        preview = await api.previewImportProfile(ImportPreviewRequest(
          provider: 'anilist',
          username: _anilistUsernameController.text.trim(),
          statusIds: statusIds,
        ));
      } else if (steamProfile) {
        final val = _steamProfileController.text.trim();
        final isNumeric = RegExp(r'^\d+$').hasMatch(val);
        final apiKey = _steamApiKeyController.text.trim();
        preview = await api.previewImportProfile(ImportPreviewRequest(
          provider: 'steam',
          steamId: isNumeric ? val : null,
          profileUrl: isNumeric ? null : val,
          steamApiKey: apiKey.isNotEmpty ? apiKey : null,
          minPlaytimeMinutes: _steamSkipShortSessions ? 120 : null,
        ));

        if (_saveSteamKey && apiKey.isNotEmpty) {
          await api.saveSourceKey('steam', apiKey);
        }
      } else if (mangalibCollector) {
        final auth = ref.read(mangalibAuthProvider);
        final manualInput = _sanitizeProfileInput(_mangalibProfileController.text);
        final authId = normalizePositiveUserId(auth.userId);
        final idOrUrl = manualInput ?? authId ?? '';
        preview = await api.previewImportProfile(ImportPreviewRequest(
          provider: 'mangalib',
          profileUrlOrId: idOrUrl,
          siteIds: _mangalibSites,
          statusIds: statusIds,
          includeCustomFolders: _mangalibIncludeCustomFolders,
        ));
      } else {
        final formData = FormData.fromMap(<String, dynamic>{
          'file': MultipartFile.fromBytes(
            _file!.bytes,
            filename: _file!.name,
          ),
          'provider': _provider.id,
        });
        preview = await api.previewImportFile(formData);
      }

      if (mounted) {
        setState(() {
          _preview = preview;
        });
      }
    } catch (caught) {
      if (mounted) {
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

  Future<void> _commitPreviewSelection(
      List<ParsedMediaItemDto> selectedItems) async {
    final api = ref.read(apiClientProvider);
    final targetListId =
        _addToList && _listMode == 'existing' ? _targetListId : null;
    final newListName = _addToList && _listMode == 'new'
        ? _newListNameController.text.trim()
        : null;

    final res = await api.commitImport(ImportCommitRequest(
      items: selectedItems,
      skipDuplicates: _skipDuplicates,
      targetListId: targetListId,
      newListName: newListName,
    ));

    if (mounted) {
      setState(() {
        _preview = null;
        _result = res;
      });
      ref.read(jobsClientProvider.notifier).startActivePolling();
      widget.onImportCompleted?.call();
      _loadListsAndSources();
    }
  }

  void _resetResult() {
    setState(() {
      _preview = null;
      _result = null;
      _file = null;
      _error = null;
      _showSkippedTitles = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(tProvider);
    final theme = TsundokuTheme.of(context);
    ref.listen<MangalibAuthState>(mangalibAuthProvider, (_, next) {
      _syncMangalibProfileFromAuth(next.userId);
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
                        style: TextStyle(
                          fontSize: 13,
                          color: theme.textMuted,
                        ),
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
            if (_result != null) ...[
              _buildResultBanner(t, theme),
            ],

            if (_result == null) ...[
              // Block 1: Provider Selection Rail
              _buildProviderSelector(theme, t),
              const SizedBox(height: 24),

              // Block 2: Provider Specific Settings
              _buildProviderBody(t, theme),
              const SizedBox(height: 24),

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
                        color: const Color(0x40F43F5E)), // rose-400/25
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
            onClose: () => setState(() => _preview = null),
            onConfirmCommit: _commitPreviewSelection,
          ),
        ),
      ],
    );
  }

  Widget _buildResultBanner(Translations t, TsundokuTheme theme) {
    final res = _result!;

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
                    _provider.label,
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
          Row(
            children: [
              Expanded(
                child: _buildMetricCard(
                  label: t.importModal.total,
                  value: '${res.totalFound}',
                  valueColor: const Color(0xFFF1F5F9),
                  bgColor: const Color(0x99181E2C), // card/60
                  borderColor: Colors.white.withAlpha(25), // white/10
                ),
              ),
              const SizedBox(width: 12), // gap-3 = 12
              Expanded(
                child: _buildMetricCard(
                  label: t.importModal.imported,
                  value: '${res.importedCount}',
                  valueColor: const Color(0xFFA7F3D0), // emerald-200
                  bgColor: const Color(0x0D10B981), // emerald-400/5
                  borderColor: const Color(0x3334D399), // emerald-400/20
                ),
              ),
              const SizedBox(width: 12), // gap-3 = 12
              Expanded(
                child: _buildMetricCard(
                  label: t.importModal.skipped,
                  value: '${res.skippedDuplicates}',
                  valueColor: const Color(0xFFF1F5F9),
                  bgColor: const Color(0x99181E2C), // card/60
                  borderColor: Colors.white.withAlpha(25), // white/10
                ),
              ),
            ],
          ),
          if (res.skippedTitles != null && res.skippedTitles!.isNotEmpty) ...[
            const SizedBox(height: 12), // mt-3 = 12
            Container(
              padding: const EdgeInsets.all(12), // p-3 = 12
              decoration: BoxDecoration(
                color: const Color(0x66181E2C), // card/40
                borderRadius: BorderRadius.circular(8), // rounded-lg
                border: Border.all(color: Colors.white.withAlpha(25)), // white/10
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  InkWell(
                    onTap: () =>
                        setState(() => _showSkippedTitles = !_showSkippedTitles),
                    splashFactory: NoSplash.splashFactory,
                    overlayColor: const WidgetStatePropertyAll(Colors.transparent),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          t.importModal.skippedDuplicatesWithCount(count: res.skippedTitles!.length),
                          style: TextStyle(fontSize: 12, color: theme.textMuted),
                        ),
                        AnimatedRotation(
                          turns: _showSkippedTitles ? 0.5 : 0.0,
                          duration: const Duration(milliseconds: 180),
                          curve: Curves.easeOutCubic,
                          child: Icon(
                            LucideIcons.chevronDown,
                            size: 14,
                            color: theme.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  AnimatedSize(
                    duration: const Duration(milliseconds: 180),
                    curve: Curves.easeOutCubic,
                    alignment: Alignment.topCenter,
                    child: AnimatedOpacity(
                      duration: const Duration(milliseconds: 160),
                      curve: Curves.easeOutCubic,
                      opacity: _showSkippedTitles ? 1.0 : 0.0,
                      child: _showSkippedTitles
                          ? Padding(
                              padding: const EdgeInsets.only(top: 4),
                              child: Text(
                                t.importModal.duplicatesWithTitles(titles: res.skippedTitles!.join(', ')),
                                style: TextStyle(
                                    fontSize: 12, color: theme.textMuted, height: 1.5),
                              ),
                            )
                          : const SizedBox.shrink(),
                    ),
                  ),
                ],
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

  Widget _buildMetricCard({
    required String label,
    required String value,
    required Color valueColor,
    required Color bgColor,
    required Color borderColor,
  }) {
    return Container(
      padding: const EdgeInsets.all(14), // p-3.5 = 14
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(8), // rounded-lg
        border: Border.all(color: borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(fontSize: 12, color: Color(0xFF94A3B8)),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: TextStyle(
                fontSize: 20, fontWeight: FontWeight.bold, color: valueColor), // text-xl = 20
          ),
        ],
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
            final cols = constraints.maxWidth >= 840
                ? 4
                : (constraints.maxWidth >= 420 ? 2 : 1);

            return GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: ImportProvider.values.length,
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: cols,
                crossAxisSpacing: 10,
                mainAxisSpacing: 10,
                mainAxisExtent: 82,
              ),
              itemBuilder: (context, index) {
                final p = ImportProvider.values[index];
                final isSelected = _provider == p;
                final pTheme = theme.sourceTheme(p.id);

                bool hovered = false;
                return StatefulBuilder(
                  builder: (context, setCardState) => MouseRegion(
                    cursor: SystemMouseCursors.click,
                    onEnter: (_) => setCardState(() => hovered = true),
                    onExit: (_) => setCardState(() => hovered = false),
                    child: InkWell(
                      onTap: () {
                        setState(() {
                          _provider = p;
                          _file = null;
                          _error = null;
                        });
                        // Выбор провайдера: восстановить его сохранённый пресет
                        // (галочки списков, сайты, режим, никнейм).
                        _applyPresetToFields(p);
                      },
                      splashFactory: NoSplash.splashFactory,
                      overlayColor: const WidgetStatePropertyAll(Colors.transparent),
                      borderRadius: BorderRadius.circular(12),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 180),
                        curve: Curves.easeOutCubic,
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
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
                                    ? Colors.white.withAlpha(56)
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
                            borderRadius: BorderRadius.circular(8), // rounded-lg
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
                                p.label,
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
                                p.subtitle,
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
                          Icon(LucideIcons.check, size: 16, color: pTheme.accent),
                      ],
                    ),
                  ),
                ),
              ),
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
          title: t.importModal.fileLabel,
          dotColor: st.accent,
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: _buildTabPill(
                label: t.importModal.anilistProfileTab,
                active: _anilistMode == 'profile',
                onTap: () { setState(() => _anilistMode = 'profile'); _persistPreset(); },
                st: st,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _buildTabPill(
                label: t.importModal.anilistFileTab,
                active: _anilistMode == 'file',
                onTap: () { setState(() => _anilistMode = 'file'); _persistPreset(); },
                st: st,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (_anilistMode == 'profile') ...[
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
            style: TextStyle(
              fontSize: 12,
              color: theme.textMuted,
              height: 1.5,
            ),
          ),
        ] else ...[
          _buildFileDropArea(
            hint: t.importModal.formats(formats: _fileAccept),
            st: st,
          ),
          const SizedBox(height: 8),
          Text(
            _getHelpText(t),
            style: TextStyle(
              fontSize: 12,
              color: theme.textMuted,
              height: 1.5,
            ),
          ),
        ],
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
                label: 'Steam профиль',
                active: _steamMode == 'profile',
                onTap: () { setState(() => _steamMode = 'profile'); _persistPreset(); },
                st: st,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _buildTabPill(
                label: 'Файл',
                active: _steamMode == 'file',
                onTap: () { setState(() => _steamMode = 'file'); _persistPreset(); },
                st: st,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (_steamMode == 'profile') ...[
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0x80181E2C), // bg-card/50
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.white.withAlpha(20)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Steam ID или ссылка на профиль',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: theme.textSecondary,
                  ),
                ),
                const SizedBox(height: 6),
                TsundokuTextField(
                  controller: _steamProfileController,
                  placeholder:
                      'https://steamcommunity.com/id/... or 76561198...',
                ),
                const SizedBox(height: 14),
                Text(
                  'Steam Web API Key (опционально)',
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
                      ? 'Ключ уже сохранён на сервере'
                      : '••••••••••••••••••••••••••••••••',
                ),
                if (_steamKeyConfigured) ...[
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      const Icon(LucideIcons.check,
                          size: 14, color: Color(0xFF6EE7B7)),
                      const SizedBox(width: 6),
                      Text(
                        t.importModal.steamKeyConfigured,
                        style: const TextStyle(
                            fontSize: 12, color: Color(0xFF6EE7B7)),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 12),
                _buildCheckboxRow(
                  label: 'Сохранить ключ Steam в настройках',
                  value: _saveSteamKey,
                  accentColor: st.accent,
                  onChanged: (v) => setState(() => _saveSteamKey = v ?? false),
                ),
                const SizedBox(height: 10),
                Divider(color: Colors.white.withAlpha(15), height: 1),
                const SizedBox(height: 10),
                _buildCheckboxRow(
                  label: 'Пропускать игры с временем < 2 часов',
                  value: _steamSkipShortSessions,
                  accentColor: st.accent,
                  onChanged: (v) {
                    setState(() => _steamSkipShortSessions = v ?? true);
                    _persistPreset();
                  },
                ),
                _buildCheckboxRow(
                  label: 'Синхронизировать достижения',
                  value: _steamSyncAchievements,
                  accentColor: st.accent,
                  onChanged: (v) {
                    setState(() => _steamSyncAchievements = v ?? true);
                    _persistPreset();
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Text(
            _getHelpText(t),
            style: TextStyle(
              fontSize: 12,
              color: theme.textMuted,
              height: 1.5,
            ),
          ),
        ] else ...[
          _buildFileDropArea(
            hint: t.importModal.formats(formats: _fileAccept),
            st: st,
          ),
          const SizedBox(height: 8),
          Text(
            _getHelpText(t),
            style: TextStyle(
              fontSize: 12,
              color: theme.textMuted,
              height: 1.5,
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildMangaLibBody(Translations t, TsundokuTheme theme) {
    final mangalibAuth = ref.watch(mangalibAuthProvider);
    final st = theme.sourceTheme('mangalib');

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
          value: _mangalibMode,
          options: [
            SegmentedOption(
              value: 'collector',
              label: t.importModal.instantCollector,
            ),
            SegmentedOption(
              value: 'file',
              label: t.importModal.fileJsonCsv,
            ),
          ],
          onChanged: (val) {
            setState(() => _mangalibMode = val);
            _persistPreset();
          },
        ),
        const SizedBox(height: 12),

        // 2. Active session / profile / file card
        if (_mangalibMode == 'collector') ...[
          _buildMangaLibCollectorCard(mangalibAuth, t, theme),
        ] else ...[
          _buildFileDropArea(
            hint: t.importModal.supportsMangaLibFiles,
            st: st,
          ),
        ],
        const SizedBox(height: 12),

        // 3. Sites selection card
        Container(
          padding: const EdgeInsets.all(14), // p-3.5
          decoration: BoxDecoration(
            color: const Color(0x80181E2C), // bg-card/50
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.white.withAlpha(20)),
          ),
          child: Column(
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
                    t.importModal.selectedOf(selected: _mangalibSites.length, total: _socialLibSites.length),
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
                              horizontal: 10, vertical: 8),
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
                                    ? Icon(LucideIcons.check,
                                        size: 12, color: theme.accentSoft)
                                    : null,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.start,
                                  mainAxisAlignment:
                                      MainAxisAlignment.center,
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
                                      site.tag,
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
        ),
        const SizedBox(height: 12),

        // 4. Folders selection card
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: const Color(0x80181E2C),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.white.withAlpha(20)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    t.importModal.listsToImport,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFFE2E8F0),
                    ),
                  ),
                  Text(
                    t.importModal.selectedOf(selected: _selectedStatuses.length, total: _folderOptions.length),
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
                    itemCount: _folderOptions.length,
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: cols,
                      crossAxisSpacing: 8,
                      mainAxisSpacing: 8,
                      mainAxisExtent: 40,
                    ),
                    itemBuilder: (context, index) {
                      final opt = _folderOptions[index];
                      final isChecked = _selectedStatuses.contains(opt.id);

                      return InkWell(
                        onTap: () => _toggleStatus(opt.id),
                        borderRadius: BorderRadius.circular(10),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 8),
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
                                    ? Icon(LucideIcons.check,
                                        size: 12, color: theme.accentSoft)
                                    : null,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  opt.label,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: isChecked
                                        ? FontWeight.w600
                                        : FontWeight.normal,
                                    color: isChecked
                                        ? Colors.white
                                        : const Color(0xFF94A3B8),
                                  ),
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

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0x80181E2C),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white.withAlpha(20)),
      ),
      child: Column(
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
                        const Icon(LucideIcons.check,
                            size: 14, color: Color(0xFF34D399)),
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
                            '· ID: $validUserId',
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

                final refreshAction = TsundokuButton(
                  variant: ButtonVariant.secondary,
                  size: ButtonSize.sm,
                  onPressed:
                      _mangalibDetectBusy ? null : _detectMangalibBrowser,
                  loading: _mangalibDetectBusy,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(LucideIcons.refreshCw, size: 13),
                      const SizedBox(width: 6),
                      Text(authCopy.refreshSession),
                    ],
                  ),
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
                const SizedBox(width: 8),
                TsundokuButton(
                  variant: ButtonVariant.secondary,
                  size: ButtonSize.md,
                  onPressed:
                      _mangalibDetectBusy ? null : _detectMangalibBrowser,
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
        ],
      ),
    );
  }

  Widget _buildFilePickerBody(Translations t, TsundokuTheme theme) {
    final st = theme.sourceTheme(_provider.id);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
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
          style: TextStyle(
            fontSize: 12,
            color: theme.textMuted,
            height: 1.5,
          ),
        ),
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
                            Icon(LucideIcons.fileText,
                                size: 16, color: st.accent),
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
                          top: BorderSide(
                              color: Colors.white.withAlpha(20))),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              t.importModal.templateJsonLabel
                                  .toUpperCase(),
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
                                color: Colors.white.withAlpha(25)),
                          ),
                          child: const SelectableText(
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
                              t.importModal.templateCsvLabel
                                  .toUpperCase(),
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
                                color: Colors.white.withAlpha(25)),
                          ),
                          child: const SelectableText(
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
        if (files.isNotEmpty && mounted) {
          setState(() {
            _file = (name: files.first.name, bytes: files.first.bytes);
            _error = null;
          });
        }
      },
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: _pickFile,
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(24), // p-6 = 24
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: borderColor,
              width: 2,
            ),
          ),
          child: hasFile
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
                      '${(_file!.bytes.length / 1024).toStringAsFixed(1)} KB',
                      style: TextStyle(
                        fontSize: 12,
                        color: theme.textMuted,
                      ),
                    ),
                    const SizedBox(height: 12),
                    TsundokuButton(
                      variant: ButtonVariant.secondary,
                      size: ButtonSize.sm,
                      onPressed: () {
                        setState(() {
                          _file = null;
                        });
                      },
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
                      style: TextStyle(
                        fontSize: 12,
                        color: theme.textMuted,
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }

  Widget _buildCommonOptions(Translations t, TsundokuTheme theme) {
    final st = theme.sourceTheme(_provider.id);

    return Container(
      padding: const EdgeInsets.all(16), // p-4 = 16
      decoration: BoxDecoration(
        color: const Color(0x99181E2C), // bg-card/60
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white.withAlpha(20)),
      ),
      child: Column(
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
                  left: BorderSide(
                      color: Colors.white.withAlpha(25), width: 2),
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
                          setState(() => _listMode = 'existing');
                          _persistPreset();
                        },
                        st: st,
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  if (_listMode == 'new') ...[
                    Text(
                      'Название нового списка',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: theme.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 6),
                    TsundokuTextField(
                      controller: _newListNameController,
                      placeholder: t.importModal.defaultList(provider: _provider.label),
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
                    DropdownButtonFormField<String>(
                      initialValue: _targetListId,
                      dropdownColor: const Color(0xFF1E2230),
                      style: const TextStyle(
                          fontSize: 13, color: Colors.white),
                      decoration: InputDecoration(
                        constraints: const BoxConstraints(
                            minHeight: 36, maxHeight: 36),
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 8),
                        filled: true,
                        fillColor: const Color(0xFF0F1219),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8),
                          borderSide:
                              const BorderSide(color: Color(0x1AFFFFFF)),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8),
                          borderSide:
                              const BorderSide(color: Color(0x1AFFFFFF)),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8),
                          borderSide: BorderSide(
                              color: theme.accent.withAlpha(153)),
                        ),
                      ),
                      items: _lists.map((l) {
                        return DropdownMenuItem<String>(
                          value: l.id,
                          child: Text(l.name),
                        );
                      }).toList(),
                      onChanged: (val) {
                        setState(() => _targetListId = val);
                        _persistPreset();
                      }),
                  ],
                ],
              ),
            ),
          ],

          // Folder selection chips for other sources
          if (_provider != ImportProvider.mangalib &&
              _provider != ImportProvider.anixart &&
              _provider != ImportProvider.steam) ...[
            const SizedBox(height: 14),
            Divider(color: Colors.white.withAlpha(15), height: 1),
            const SizedBox(height: 14),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  t.importModal.listsToImport,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFFE2E8F0),
                  ),
                ),
                Text(
                  t.importModal.selectedOf(selected: _selectedStatuses.length, total: _folderOptions.length),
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
                  itemCount: _folderOptions.length,
                  gridDelegate:
                      SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: cols,
                    crossAxisSpacing: 8,
                    mainAxisSpacing: 8,
                    mainAxisExtent: 40,
                  ),
                  itemBuilder: (context, index) {
                    final opt = _folderOptions[index];
                    final isChecked = _selectedStatuses.contains(opt.id);

                    return InkWell(
                      onTap: () => _toggleStatus(opt.id),
                      borderRadius: BorderRadius.circular(10),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 8),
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
                                borderRadius:
                                    BorderRadius.circular(4),
                                border: Border.all(
                                  color: isChecked
                                      ? theme.accent.withValues(alpha: 0.65)
                                      : Colors.white24,
                                ),
                              ),
                              alignment: Alignment.center,
                              child: isChecked
                                  ? Icon(LucideIcons.check,
                                      size: 12, color: theme.accentSoft)
                                  : null,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                opt.label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: isChecked
                                      ? FontWeight.w600
                                      : FontWeight.normal,
                                  color: isChecked
                                      ? Colors.white
                                      : const Color(0xFF94A3B8),
                                ),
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
        ],
      ),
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
            child: Text(_busy
                ? t.importModal.importing
                : t.importModal.start),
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
            horizontal: 14, vertical: 8), // px-3.5 py-2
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
              Icon(icon,
                  size: 14,
                  color: active
                      ? (st?.accent ?? Colors.white)
                      : const Color(0xFF94A3B8)),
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
                activeColor: accentColor ?? const Color(0xFF6366F1),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(4)),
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
