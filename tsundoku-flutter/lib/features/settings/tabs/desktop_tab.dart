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
import '../../../shared/ui/tsundoku_scroll.dart';
import '../../../shared/utils/ui_settings.dart';

class DesktopTab extends ConsumerStatefulWidget {
  const DesktopTab({super.key});

  @override
  ConsumerState<DesktopTab> createState() => _DesktopTabState();
}

class _DesktopTabState extends ConsumerState<DesktopTab> {
  bool _saving = false;
  int _confirmMemoryCount = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadConfirmMemory();
    });
  }

  void _toast({
    required String title,
    required String description,
    ToastType type = ToastType.info,
  }) {
    ref.read(toastStoreProvider.notifier).show(
          ToastOptions(title: title, description: description, type: type),
        );
  }

  Future<void> _loadConfirmMemory() async {
    final count =
        await ref.read(confirmDialogProvider.notifier).rememberedCount();
    if (mounted) setState(() => _confirmMemoryCount = count);
  }

  Future<void> _selectCloseAction(OnCloseActionPref pref) async {
    if (_saving) return;
    setState(() => _saving = true);

    final t = ref.read(tProvider);
    try {
      await ref.read(uiSettingsProvider.notifier).setOnCloseAction(pref);

      // Best-effort sync to server so tray/window-exit backend behavior stays aligned.
      final backendAction = pref == OnCloseActionPref.exit
          ? AppCloseAction.exitAll
          : AppCloseAction.minimizeToTray;
      unawaited(
        ref
            .read(apiClientProvider)
            .saveAppSettings(AppSettings(
              launchMode: AppLaunchMode.appWindow,
              closeAction: backendAction,
            ))
            .catchError((Object _) => AppSettings(
                  launchMode: AppLaunchMode.appWindow,
                  closeAction: backendAction,
                )),
      );

      _toast(
        title: t.tr('settingsModal.closeBehavior.savedToast'),
        description: t.tr('toast.descSaved'),
        type: ToastType.success,
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _switchServer(ServerProfile profile) async {
    await ref
        .read(serverConnectionsProvider.notifier)
        .switchToProfile(profile.id);
    _toast(
      title: 'Сервер переключён',
      description: '${profile.name} (${profile.url})',
      type: ToastType.success,
    );
  }

  Future<void> _showServerDialog({ServerProfile? editing}) async {
    final nameCtrl = TextEditingController(text: editing?.name ?? '');
    final urlCtrl = TextEditingController(text: editing?.url ?? '');
    final tokenCtrl = TextEditingController(text: editing?.apiToken ?? '');
    final theme = TsundokuTheme.of(context);
    var isSubmitting = false;
    var obscureToken = true;
    String? errorMsg;

    final saved = await showDialog<bool>(
      context: context,
      barrierColor: const Color(0xCC090B10),
      builder: (dialogCtx) => StatefulBuilder(
        builder: (context, setDialogState) {
          return Dialog(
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
                      obscureText: obscureToken,
                      placeholder: 'tsk_live_...',
                      suffix: GestureDetector(
                        onTap: () => setDialogState(
                            () => obscureToken = !obscureToken),
                        child: Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: Icon(
                            obscureToken
                                ? LucideIcons.eye
                                : LucideIcons.eyeOff,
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
                          onPressed: isSubmitting
                              ? null
                              : () async {
                                  final rawUrl = urlCtrl.text.trim();
                                  if (rawUrl.isEmpty) {
                                    setDialogState(() => errorMsg =
                                        'Укажите адрес сервера.');
                                    return;
                                  }
                                  setDialogState(() {
                                    isSubmitting = true;
                                    errorMsg = null;
                                  });
                                  final res = await ref
                                      .read(serverConnectionsProvider.notifier)
                                      .connectAndSaveProfile(
                                        url: rawUrl,
                                        name: nameCtrl.text.trim(),
                                        apiToken: tokenCtrl.text.trim(),
                                        editingProfileId: editing?.id,
                                      );
                                  if (!context.mounted) return;
                                  if (res.isOnline) {
                                    Navigator.of(dialogCtx).pop(true);
                                  } else {
                                    setDialogState(() {
                                      isSubmitting = false;
                                      errorMsg = res.errorMessage ??
                                          'Не удалось подключиться к серверу.';
                                    });
                                  }
                                },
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
        },
      ),
    );

    nameCtrl.dispose();
    urlCtrl.dispose();
    tokenCtrl.dispose();

    if (saved == true && mounted) {
      _toast(
        title: 'Подключение сохранено',
        description: 'Активный сервер обновлён.',
        type: ToastType.success,
      );
    }
  }

  Future<void> _clearConfirmMemory() async {
    final t = ref.read(tProvider);
    await ref.read(confirmDialogProvider.notifier).clearMemory();
    await _loadConfirmMemory();
    _toast(
      title: t.tr('settingsModal.confirmMemory.clearedTitle'),
      description: t.tr('settingsModal.confirmMemory.clearedDesc'),
      type: ToastType.success,
    );
  }

  Future<void> _handleExitApp() async {
    try {
      await ref.read(apiClientProvider).shutdownApp();
    } catch (_) {}
    await platformService.closeWindow();
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(tProvider);
    final theme = TsundokuTheme.of(context);
    final onCloseAction =
        ref.watch(uiSettingsProvider.select((s) => s.onCloseAction));
    final connState = ref.watch(serverConnectionsProvider);
    final currentBaseUrl = ref.watch(apiBaseUrlProvider);

    return TsundokuSmoothScrollView(
      padding: const EdgeInsets.all(24),
      child: Align(
        alignment: Alignment.topLeft,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 920),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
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
                    onPressed: () => _showServerDialog(),
                    icon: const Icon(LucideIcons.plus, size: 14),
                    label: const Text(
                      '+ Добавить сервер',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              if (connState.profiles.isEmpty)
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
                    for (var i = 0; i < connState.profiles.length; i++) ...[
                      if (i > 0) const SizedBox(height: 10),
                      _ServerProfileRow(
                        profile: connState.profiles[i],
                        isActive:
                            connState.profiles[i].id == connState.activeProfileId,
                        theme: theme,
                        onSwitch: () => _switchServer(connState.profiles[i]),
                        onEdit: () =>
                            _showServerDialog(editing: connState.profiles[i]),
                        onDelete: connState.profiles.length > 1
                            ? () => ref
                                .read(serverConnectionsProvider.notifier)
                                .deleteProfile(connState.profiles[i].id)
                            : null,
                      ),
                    ],
                  ],
                ),
              const SizedBox(height: 24),

              // 2. Close Action Section (3 radio options, default 'ask')
              Text(
                t.tr('settingsModal.closeBehavior.title'),
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: theme.textPrimary,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                t.tr('settingsModal.closeBehavior.description'),
                style: TextStyle(
                  fontSize: 12,
                  height: 1.4,
                  color: theme.textMuted,
                ),
              ),
              const SizedBox(height: 14),

              _buildRadioOption(
                title: ref.read(i18nProvider) == Locale.en
                    ? 'Ask on close (default)'
                    : 'Спрашивать при закрытии (по умолчанию)',
                description: ref.read(i18nProvider) == Locale.en
                    ? 'Show a prompt when closing the window: minimize to tray or exit.'
                    : 'При закрытии окна крестиком показывать выбор: свернуть в трей или выйти.',
                isSelected: onCloseAction == OnCloseActionPref.ask,
                onTap: () => _selectCloseAction(OnCloseActionPref.ask),
                theme: theme,
              ),
              const SizedBox(height: 10),
              _buildRadioOption(
                title: t.tr('settingsModal.closeBehavior.tray'),
                description: t.tr('settingsModal.closeBehavior.trayDescription'),
                isSelected: onCloseAction == OnCloseActionPref.tray,
                onTap: () => _selectCloseAction(OnCloseActionPref.tray),
                theme: theme,
              ),
              const SizedBox(height: 10),
              _buildRadioOption(
                title: t.tr('settingsModal.closeBehavior.exit'),
                description: t.tr('settingsModal.closeBehavior.exitDescription'),
                isSelected: onCloseAction == OnCloseActionPref.exit,
                onTap: () => _selectCloseAction(OnCloseActionPref.exit),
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
                      t.tr('settingsModal.confirmMemory.title'),
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: theme.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      t.tf(
                        'settingsModal.confirmMemory.hint',
                        [_confirmMemoryCount],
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
                      onPressed:
                          _confirmMemoryCount > 0 ? _clearConfirmMemory : null,
                      icon: const Icon(LucideIcons.rotateCcw, size: 14),
                      label: Text(
                        t.tr('settingsModal.confirmMemory.clear'),
                        style: const TextStyle(fontSize: 13),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),

              // 4. Exit App Button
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
                onPressed: _handleExitApp,
                icon: const Icon(LucideIcons.x, size: 15),
                label: Text(
                  t.tr('settingsModal.exitApp.button'),
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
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

class _ServerProfileRow extends StatelessWidget {
  final ServerProfile profile;
  final bool isActive;
  final TsundokuTheme theme;
  final VoidCallback onSwitch;
  final VoidCallback onEdit;
  final VoidCallback? onDelete;

  const _ServerProfileRow({
    required this.profile,
    required this.isActive,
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
          if (onDelete != null)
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
