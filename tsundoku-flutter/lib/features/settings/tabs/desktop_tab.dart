/// Вкладка «Приложение» (Desktop & Подключения):
/// - Серверы и подключения (список профилей из connections.json, переключение
///   в 1 клик со сбросом кэшей, добавление/редактирование/удаление)
/// - Действие при закрытии окна (Спрашивать при закрытии / В трей / Полный выход)
/// - Сброс запомненных решений в диалогах подтверждения (confirmMemory.clear)
/// - Кнопка завершения работы приложения (exitApp)
library;

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../shared/api/api.dart';
import '../../../shared/api/server_connections.dart';
import '../../../shared/i18n/index.dart';
import '../../../shared/platform/platform.dart';
import '../../../shared/theme/tsundoku_tokens.dart';
import '../../../shared/ui/confirm_dialog.dart';
import '../../../shared/ui/text_field.dart';
import '../../../shared/ui/toast.dart';
import '../../../shared/utils/ui_settings.dart';
import '../settings_layout.dart';

enum DesktopTabSection { all, servers, window, exit }

class DesktopTab extends ConsumerStatefulWidget {
  const DesktopTab({
    super.key,
    this.embedded = false,
    this.section = DesktopTabSection.all,
  });

  final bool embedded;
  final DesktopTabSection section;

  @override
  ConsumerState<DesktopTab> createState() => _DesktopTabState();
}

class _DesktopTabState extends ConsumerState<DesktopTab> {
  bool _saving = false;
  bool _exiting = false;
  bool _serverDialogOpen = false;
  String? _pendingProfileId;
  bool _clearingMemory = false;
  int _memoryRead = 0;
  int _confirmMemoryCount = 0;

  bool get _hasWindowSection =>
      widget.section == DesktopTabSection.all ||
      widget.section == DesktopTabSection.window;

  bool get _serverBusy => _serverDialogOpen || _pendingProfileId != null;

  @override
  void initState() {
    super.initState();
    if (_hasWindowSection) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _hasWindowSection) unawaited(_loadConfirmMemory());
      });
    }
  }

  @override
  void didUpdateWidget(covariant DesktopTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_hasWindowSection &&
        oldWidget.section != DesktopTabSection.all &&
        oldWidget.section != DesktopTabSection.window) {
      unawaited(_loadConfirmMemory());
    }
  }

  void _toast({
    required String title,
    required String description,
    ToastType type = ToastType.info,
  }) {
    ref
        .read(toastStoreProvider.notifier)
        .show(ToastOptions(title: title, description: description, type: type));
  }

  Future<void> _loadConfirmMemory() async {
    final request = ++_memoryRead;
    try {
      final count = await ref
          .read(confirmDialogProvider.notifier)
          .rememberedCount();
      if (mounted && request == _memoryRead && !_clearingMemory) {
        setState(() => _confirmMemoryCount = count);
      }
    } catch (_) {
      // Keep the last count if preferences are temporarily unavailable.
    }
  }

  Future<void> _selectCloseAction(OnCloseActionPref pref) async {
    final previous = ref.read(uiSettingsProvider).onCloseAction;
    if (_saving || pref == previous) return;
    setState(() => _saving = true);

    final t = ref.read(tProvider);
    final isLocalServer = ref.read(serverConnectionsProvider).isLocalServer;
    final settings = ref.read(uiSettingsProvider.notifier);
    final api = isLocalServer ? ref.read(apiClientProvider) : null;
    try {
      await settings.setOnCloseAction(pref, syncToServer: isLocalServer);

      // Best-effort sync to server so tray/window-exit backend behavior stays aligned.
      final backendAction = pref == OnCloseActionPref.exit
          ? AppCloseAction.exitAll
          : AppCloseAction.minimizeToTray;
      if (api != null) {
        unawaited(
          api
              .saveAppSettings(
                AppSettings(
                  launchMode: AppLaunchMode.appWindow,
                  closeAction: backendAction,
                ),
              )
              .catchError(
                (Object _) => AppSettings(
                  launchMode: AppLaunchMode.appWindow,
                  closeAction: backendAction,
                ),
              ),
        );
      }

      if (mounted) {
        _toast(
          title: t.settingsModal.closeBehavior.savedToast,
          description: t.toast.descSaved,
          type: ToastType.success,
        );
      }
    } catch (error) {
      try {
        await settings.setOnCloseAction(previous, syncToServer: isLocalServer);
      } catch (_) {
        // The controller applies the rollback to in-memory state before I/O.
      }
      if (mounted) _showError(error, t);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _showError(Object error, Translations t) {
    _toast(
      title: t.toast.actionFailed,
      description: errorMessage(error, t.locale),
      type: ToastType.error,
    );
  }

  Future<void> _updateServer(
    ServerProfile profile, {
    bool delete = false,
  }) async {
    if (_serverBusy || _exiting) return;
    final current = ref.read(serverConnectionsProvider);
    if (delete
        ? current.profiles.length < 2
        : current.activeProfile?.id == profile.id) {
      return;
    }
    final connections = ref.read(serverConnectionsProvider.notifier);
    final t = ref.read(tProvider);
    setState(() => _pendingProfileId = profile.id);
    try {
      if (delete) {
        await connections.deleteProfile(profile.id);
      } else {
        await connections.switchToProfile(profile.id);
        if (mounted &&
            ref.read(serverConnectionsProvider).activeProfileId == profile.id) {
          _toast(
            title: 'Сервер переключён',
            description: '${profile.name} (${profile.url})',
            type: ToastType.success,
          );
        }
      }
    } catch (error) {
      if (mounted) _showError(error, t);
    } finally {
      if (mounted) setState(() => _pendingProfileId = null);
    }
  }

  Future<void> _showServerDialog({ServerProfile? editing}) async {
    if (_serverBusy || _exiting) return;
    setState(() => _serverDialogOpen = true);
    final nameCtrl = TextEditingController(text: editing?.name ?? '');
    final urlCtrl = TextEditingController(text: editing?.url ?? '');
    final tokenCtrl = TextEditingController(text: editing?.apiToken ?? '');
    final theme = TsundokuTheme.of(context);
    final t = ref.read(tProvider);
    final navigator = Navigator.of(context, rootNavigator: true);
    var isSubmitting = false;
    var obscureToken = true;
    String? errorMsg;

    final route = DialogRoute<bool>(
      context: context,
      themes: InheritedTheme.capture(from: context, to: navigator.context),
      barrierColor: const Color(0xCC090B10),
      builder: (dialogCtx) => StatefulBuilder(
        builder: (context, setDialogState) {
          void clearError(String _) {
            if (errorMsg != null) setDialogState(() => errorMsg = null);
          }

          Future<void> submit() async {
            if (isSubmitting || !mounted) return;
            final url = normalizeServerUrl(urlCtrl.text);
            final name = nameCtrl.text.trim();
            final token = tokenCtrl.text.trim();
            if (!isValidServerUrl(url)) {
              setDialogState(() => errorMsg = t.serverConnect.enterUrl);
              return;
            }
            if (token.isNotEmpty && !serverUrlAllowsToken(url)) {
              setDialogState(() => errorMsg = t.serverConnect.insecureToken);
              return;
            }

            final active = ref.read(serverConnectionsProvider).activeProfile;
            final sameConnection =
                editing != null &&
                active != null &&
                active.id == editing.id &&
                active.url == url &&
                (active.apiToken ?? '') == token;
            if (sameConnection &&
                active.name ==
                    (name.isEmpty ? defaultProfileNameForUrl(url) : name)) {
              Navigator.of(dialogCtx).pop(false);
              return;
            }

            setDialogState(() {
              isSubmitting = true;
              errorMsg = null;
            });
            try {
              final res = await ref
                  .read(serverConnectionsProvider.notifier)
                  .connectAndSaveProfile(
                    url: url,
                    name: name,
                    apiToken: token,
                    editingProfileId: editing?.id,
                    skipPing: sameConnection,
                  );
              if (!context.mounted) return;
              if (res.isOnline) {
                Navigator.of(dialogCtx).pop(true);
              } else {
                setDialogState(() {
                  isSubmitting = false;
                  errorMsg = res.errorMessage ?? t.errors.connectionError;
                });
              }
            } catch (error) {
              if (context.mounted) {
                setDialogState(() {
                  isSubmitting = false;
                  errorMsg = errorMessage(error, t.locale);
                });
              }
            }
          }

          final dialog = Dialog(
            backgroundColor: const Color(0xFF151A26),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(color: Colors.white.withAlpha(20)),
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 38,
                          height: 38,
                          decoration: BoxDecoration(
                            color: theme.accent.withAlpha(30),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          alignment: Alignment.center,
                          child: Icon(
                            LucideIcons.server,
                            size: 18,
                            color: theme.accent,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            editing != null
                                ? 'Редактировать сервер'
                                : 'Добавить сервер Tsundoku',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: theme.textPrimary,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    Text(
                      'Название (необязательно)',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: theme.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 6),
                    TsundokuTextField(
                      controller: nameCtrl,
                      enabled: !isSubmitting,
                      onChanged: clearError,
                      textInputAction: TextInputAction.next,
                      placeholder: 'Например: Домашний NAS',
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Адрес сервера (URL:порт)',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: theme.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 6),
                    TsundokuTextField(
                      controller: urlCtrl,
                      autofocus: editing == null,
                      enabled: !isSubmitting,
                      onChanged: clearError,
                      textInputAction: TextInputAction.next,
                      placeholder: 'http://192.168.1.50:5000',
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'API-токен (необязательно)',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: theme.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 6),
                    TsundokuTextField(
                      controller: tokenCtrl,
                      enabled: !isSubmitting,
                      onChanged: clearError,
                      textInputAction: TextInputAction.done,
                      onSubmitted: (_) => submit(),
                      obscureText: obscureToken,
                      placeholder: 'tsk_live_...',
                      suffix: GestureDetector(
                        onTap: isSubmitting
                            ? null
                            : () => setDialogState(
                                () => obscureToken = !obscureToken,
                              ),
                        child: Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: Icon(
                            obscureToken ? LucideIcons.eye : LucideIcons.eyeOff,
                            size: 16,
                            color: theme.textMuted,
                          ),
                        ),
                      ),
                    ),
                    if (errorMsg != null) ...[
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: Colors.red.withAlpha(22),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: Colors.redAccent.withAlpha(80),
                          ),
                        ),
                        child: Text(
                          errorMsg!,
                          style: const TextStyle(
                            fontSize: 12,
                            color: Color(0xFFFCA5A5),
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 20),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        TextButton(
                          onPressed: isSubmitting
                              ? null
                              : () => Navigator.of(dialogCtx).pop(false),
                          child: Text(
                            'Отмена',
                            style: TextStyle(color: theme.textMuted),
                          ),
                        ),
                        const SizedBox(width: 8),
                        ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: theme.accent,
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                          onPressed: isSubmitting ? null : submit,
                          icon: isSubmitting
                              ? const SizedBox(
                                  width: 14,
                                  height: 14,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Icon(LucideIcons.plug, size: 14),
                          label: const Text('Подключиться и сохранить'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          );
          return PopScope(canPop: !isSubmitting, child: dialog);
        },
      ),
    );

    final saved = await navigator.push<bool>(route);
    unawaited(
      route.completed.whenComplete(() {
        nameCtrl.dispose();
        urlCtrl.dispose();
        tokenCtrl.dispose();
      }),
    );

    if (!mounted) return;
    setState(() => _serverDialogOpen = false);
    if (saved == true) {
      _toast(
        title: 'Подключение сохранено',
        description: 'Активный сервер обновлён.',
        type: ToastType.success,
      );
    }
  }

  Future<void> _clearConfirmMemory() async {
    if (_clearingMemory || _confirmMemoryCount == 0) return;
    final t = ref.read(tProvider);
    setState(() {
      _clearingMemory = true;
      _memoryRead++;
    });
    try {
      final confirmations = ref.read(confirmDialogProvider.notifier);
      await confirmations.clearMemory();
      final count = await confirmations.rememberedCount();
      if (!mounted) return;
      setState(() => _confirmMemoryCount = count);
      if (count != 0) {
        _toast(
          title: t.toast.actionFailed,
          description: t.errors.requestFailed,
          type: ToastType.error,
        );
        return;
      }
      _toast(
        title: t.settingsModal.confirmMemory.clearedTitle,
        description: t.settingsModal.confirmMemory.clearedDesc,
        type: ToastType.success,
      );
    } catch (error) {
      if (mounted) _showError(error, t);
    } finally {
      if (mounted) setState(() => _clearingMemory = false);
    }
  }

  Future<void> _handleExitApp() async {
    if (_exiting || _serverBusy) return;
    final isLocalServer = ref.read(serverConnectionsProvider).isLocalServer;
    final t = ref.read(tProvider);
    setState(() => _exiting = true);
    try {
      if (isLocalServer) {
        try {
          await ref.read(apiClientProvider).shutdownApp();
        } catch (_) {}
      }
      await platformService.closeWindow();
    } catch (error) {
      if (mounted) _showError(error, t);
    } finally {
      if (mounted) setState(() => _exiting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(tProvider);
    final theme = TsundokuTheme.of(context);
    final hasServers =
        widget.section == DesktopTabSection.all ||
        widget.section == DesktopTabSection.servers;
    final hasExit =
        widget.section == DesktopTabSection.all ||
        widget.section == DesktopTabSection.exit;
    final onCloseAction = _hasWindowSection
        ? ref.watch(uiSettingsProvider.select((state) => state.onCloseAction))
        : null;
    final (profiles, activeId) = hasServers
        ? ref.watch(
            serverConnectionsProvider.select(
              (state) => (state.profiles, state.activeProfile?.id),
            ),
          )
        : (const <ServerProfile>[], null);
    final currentBaseUrl = hasServers && profiles.isEmpty
        ? ref.watch(apiBaseUrlProvider)
        : '';
    final localServer =
        hasExit &&
        ref.watch(
          serverConnectionsProvider.select((state) => state.isLocalServer),
        );

    if (_hasWindowSection) {
      ref.listen(confirmDialogProvider.select((state) => state.memoryVersion), (
        _,
        _,
      ) {
        if (!_clearingMemory) unawaited(_loadConfirmMemory());
      });
    }

    return SettingsTabLayout(
      embedded: widget.embedded,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (hasServers)
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // 1. Servers & Connections Section
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Серверы и подключения',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: theme.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Подключайтесь к локальному или удалённому серверу Tsundoku. Переключение сбрасывает кэш и сразу загружает библиотеку выбранного сервера.',
                            style: TextStyle(
                              fontSize: 12,
                              height: 1.4,
                              color: theme.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 16),
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: theme.accent,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                      onPressed: _serverBusy || _exiting
                          ? null
                          : _showServerDialog,
                      icon: const Icon(LucideIcons.plus, size: 14),
                      label: const Text(
                        'Добавить сервер',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                if (profiles.isEmpty)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: theme.bgSurface,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: theme.borderSubtle),
                    ),
                    child: Row(
                      children: [
                        Icon(LucideIcons.server, size: 16, color: theme.accent),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Текущее подключение',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: theme.textPrimary,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                currentBaseUrl,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: theme.textMuted,
                                  fontFamily: 'monospace',
                                ),
                              ),
                            ],
                          ),
                        ),
                        _ActiveBadge(theme: theme),
                      ],
                    ),
                  )
                else
                  Column(
                    children: [
                      for (var i = 0; i < profiles.length; i++) ...[
                        if (i > 0) const SizedBox(height: 10),
                        _ServerProfileRow(
                          key: ValueKey(profiles[i].id),
                          profile: profiles[i],
                          isActive: profiles[i].id == activeId,
                          pending: profiles[i].id == _pendingProfileId,
                          canDelete: profiles.length > 1,
                          theme: theme,
                          onSwitch: _serverBusy || _exiting
                              ? null
                              : () => _updateServer(profiles[i]),
                          onEdit: _serverBusy || _exiting
                              ? null
                              : () => _showServerDialog(editing: profiles[i]),
                          onDelete: _serverBusy || _exiting
                              ? null
                              : () => _updateServer(profiles[i], delete: true),
                        ),
                      ],
                    ],
                  ),
              ],
            ),
          if (widget.section == DesktopTabSection.all)
            const SizedBox(height: 16),
          if (_hasWindowSection)
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // 2. Close Action Section (3 radio options, default 'ask')
                Text(
                  t.settingsModal.closeBehavior.title,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: theme.textPrimary,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  t.settingsModal.closeBehavior.description,
                  style: TextStyle(
                    fontSize: 12,
                    height: 1.4,
                    color: theme.textMuted,
                  ),
                ),
                const SizedBox(height: 14),

                _buildRadioOption(
                  title: t.settingsModal.closeBehavior.ask,
                  description: t.settingsModal.closeBehavior.askDescription,
                  isSelected: onCloseAction == OnCloseActionPref.ask,
                  onTap: _saving
                      ? null
                      : () => _selectCloseAction(OnCloseActionPref.ask),
                  theme: theme,
                ),
                const SizedBox(height: 10),
                _buildRadioOption(
                  title: t.settingsModal.closeBehavior.tray,
                  description: t.settingsModal.closeBehavior.trayDescription,
                  isSelected: onCloseAction == OnCloseActionPref.tray,
                  onTap: _saving
                      ? null
                      : () => _selectCloseAction(OnCloseActionPref.tray),
                  theme: theme,
                ),
                const SizedBox(height: 10),
                _buildRadioOption(
                  title: t.settingsModal.closeBehavior.exit,
                  description: t.settingsModal.closeBehavior.exitDescription,
                  isSelected: onCloseAction == OnCloseActionPref.exit,
                  onTap: _saving
                      ? null
                      : () => _selectCloseAction(OnCloseActionPref.exit),
                  theme: theme,
                ),
                const SizedBox(height: 24),

                // 3. Confirm Memory Section
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: theme.bgSurface,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: theme.borderSubtle),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        t.settingsModal.confirmMemory.title,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: theme.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        t.settingsModal.confirmMemory.hint(
                          count: _confirmMemoryCount,
                        ),
                        style: TextStyle(
                          fontSize: 12,
                          height: 1.4,
                          color: theme.textMuted,
                        ),
                      ),
                      const SizedBox(height: 14),
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: theme.textSecondary,
                          side: BorderSide(color: theme.borderSubtle),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 10,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                        onPressed: _confirmMemoryCount > 0 && !_clearingMemory
                            ? _clearConfirmMemory
                            : null,
                        icon: _clearingMemory
                            ? _pendingIndicator
                            : const Icon(LucideIcons.rotateCcw, size: 14),
                        label: Text(
                          t.settingsModal.confirmMemory.clear,
                          style: const TextStyle(fontSize: 13),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          if (widget.section == DesktopTabSection.all)
            const SizedBox(height: 16),
          if (hasExit)
            SettingsCard(
              danger: true,
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          t.settingsModal.exitApp.title,
                          style: TextStyle(
                            color: theme.textPrimary,
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        if (localServer)
                          Text(
                            t.settingsModal.exitApp.description,
                            style: TextStyle(
                              color: theme.textMuted,
                              fontSize: 12,
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.red.shade900.withAlpha(80),
                      foregroundColor: const Color(0xFFFCA5A5),
                      side: const BorderSide(color: Color(0x66EF4444)),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 12,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    onPressed: _exiting || _serverBusy ? null : _handleExitApp,
                    icon: _exiting
                        ? _pendingIndicator
                        : const Icon(LucideIcons.x, size: 15),
                    label: Text(
                      localServer
                          ? t.settingsModal.exitApp.button
                          : t.settingsModal.exitApp.closeClient,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildRadioOption({
    required String title,
    required String description,
    required bool isSelected,
    required VoidCallback? onTap,
    required TsundokuTheme theme,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: isSelected ? theme.accent.withAlpha(25) : theme.bgSurface,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: isSelected ? theme.accent : theme.borderSubtle,
            width: isSelected ? 1.5 : 1.0,
          ),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              margin: const EdgeInsets.only(top: 2),
              width: 16,
              height: 16,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: isSelected ? theme.accent : Colors.white.withAlpha(80),
                  width: isSelected ? 5.0 : 1.5,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: isSelected ? Colors.white : theme.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    description,
                    style: TextStyle(
                      fontSize: 11,
                      height: 1.3,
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
  }
}

class _ActiveBadge extends StatelessWidget {
  final TsundokuTheme theme;

  const _ActiveBadge({required this.theme});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: const Color(0x2634D399),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: const Color(0x6634D399)),
      ),
      child: const Text(
        'Активен',
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: Color(0xFF34D399),
        ),
      ),
    );
  }
}

const _pendingIndicator = SizedBox.square(
  dimension: 14,
  child: CircularProgressIndicator(strokeWidth: 2),
);

class _ServerProfileRow extends StatelessWidget {
  final ServerProfile profile;
  final bool isActive;
  final bool pending;
  final bool canDelete;
  final TsundokuTheme theme;
  final VoidCallback? onSwitch;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;

  const _ServerProfileRow({
    super.key,
    required this.profile,
    required this.isActive,
    required this.pending,
    required this.canDelete,
    required this.theme,
    required this.onSwitch,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isActive ? theme.accent.withAlpha(20) : theme.bgSurface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isActive ? theme.accent : theme.borderSubtle,
          width: isActive ? 1.5 : 1.0,
        ),
      ),
      child: Row(
        children: [
          if (pending)
            _pendingIndicator
          else
            Icon(
              LucideIcons.server,
              size: 16,
              color: isActive ? theme.accent : theme.textMuted,
            ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      profile.name,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: theme.textPrimary,
                      ),
                    ),
                    if (isActive) _ActiveBadge(theme: theme),
                    if (profile.apiToken != null &&
                        profile.apiToken!.isNotEmpty)
                      Icon(
                        LucideIcons.keyRound,
                        size: 12,
                        color: theme.textMuted,
                      ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  profile.url,
                  style: TextStyle(
                    fontSize: 12,
                    color: theme.textMuted,
                    fontFamily: 'monospace',
                  ),
                ),
              ],
            ),
          ),
          if (!isActive) ...[
            const SizedBox(width: 8),
            OutlinedButton(
              style: OutlinedButton.styleFrom(
                foregroundColor: theme.textPrimary,
                side: BorderSide(color: theme.accent.withAlpha(140)),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              onPressed: onSwitch,
              child: const Text(
                'Переключиться',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
              ),
            ),
          ],
          const SizedBox(width: 4),
          IconButton(
            tooltip: 'Редактировать',
            onPressed: onEdit,
            icon: Icon(
              LucideIcons.pencil,
              size: 15,
              color: theme.textSecondary,
            ),
          ),
          if (canDelete)
            IconButton(
              tooltip: 'Удалить',
              onPressed: onDelete,
              icon: const Icon(
                LucideIcons.trash2,
                size: 15,
                color: Color(0xFFF87171),
              ),
            ),
        ],
      ),
    );
  }
}
