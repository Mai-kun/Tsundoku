/// Полноэкранный экран выбора / добавления сервера Tsundoku (Obsidian Dark).
/// Показывается, если при прямом запуске UI ни сохранённый активный профиль,
/// ни локальный сервер не найдены или активный сервер недоступен.
library;

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../shared/api/server_connections.dart';
import '../shared/theme/tsundoku_tokens.dart';
import '../shared/ui/text_field.dart';

class ServerConnectView extends ConsumerStatefulWidget {
  final VoidCallback? onCancel;

  const ServerConnectView({super.key, this.onCancel});

  @override
  ConsumerState<ServerConnectView> createState() => _ServerConnectViewState();
}

class _ServerConnectViewState extends ConsumerState<ServerConnectView> {
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _urlController = TextEditingController();
  final TextEditingController _tokenController = TextEditingController();

  final Map<String, ServerPingResult?> _statuses = <String, ServerPingResult?>{};
  String? _editingProfileId;
  String? _errorMessage;
  bool _isSubmitting = false;
  bool _isDiscovering = false;
  bool _obscureToken = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final conn = ref.read(serverConnectionsProvider);
      if (conn.lastConnectionError != null && _errorMessage == null) {
        setState(() => _errorMessage = conn.lastConnectionError);
      }
      _refreshStatuses();
    });
  }

  @override
  void dispose() {
    _nameController.dispose();
    _urlController.dispose();
    _tokenController.dispose();
    super.dispose();
  }

  Future<void> _refreshStatuses() async {
    final profiles = ref.read(serverConnectionsProvider).profiles;
    if (profiles.isEmpty) return;

    final ctrl = ref.read(serverConnectionsProvider.notifier);
    setState(() {
      for (final p in profiles) {
        _statuses[p.id] = null;
      }
    });

    await Future.wait(profiles.map((profile) async {
      final result = await ctrl.pingProfile(profile);
      if (!mounted) return;
      setState(() => _statuses[profile.id] = result);
    }));
  }

  Future<void> _handleConnectForm() async {
    final rawUrl = _urlController.text.trim();
    if (rawUrl.isEmpty) {
      setState(() => _errorMessage = 'Укажите адрес сервера (например, http://192.168.1.50:5000).');
      return;
    }

    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });

    final result = await ref
        .read(serverConnectionsProvider.notifier)
        .connectAndSaveProfile(
          url: rawUrl,
          name: _nameController.text.trim(),
          apiToken: _tokenController.text.trim(),
          editingProfileId: _editingProfileId,
        );

    if (!mounted) return;
    setState(() => _isSubmitting = false);
    if (!result.isOnline) {
      setState(() {
        _errorMessage = result.errorMessage ?? 'Не удалось подключиться к серверу.';
      });
    }
  }

  Future<void> _handleSwitchProfile(ServerProfile profile) async {
    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });

    final ctrl = ref.read(serverConnectionsProvider.notifier);
    final ping = await ctrl.pingProfile(profile);
    if (!mounted) return;

    if (!ping.isOnline) {
      setState(() {
        _isSubmitting = false;
        _statuses[profile.id] = ping;
        _errorMessage =
            'Сервер «${profile.name}» недоступен: ${ping.errorMessage ?? 'нет ответа'}.';
      });
      return;
    }

    await ctrl.switchToProfile(profile.id);
    if (mounted) setState(() => _isSubmitting = false);
  }

  Future<void> _handleDiscoverLocal() async {
    setState(() {
      _isDiscovering = true;
      _errorMessage = null;
    });

    final found =
        await ref.read(serverConnectionsProvider.notifier).discoverLocalServer();

    if (!mounted) return;
    setState(() => _isDiscovering = false);
    if (found == null) {
      setState(() {
        _errorMessage =
            'Локальный сервер не найден (проверены server-instance.json и http://127.0.0.1:5000).';
      });
    }
  }

  void _startEdit(ServerProfile profile) {
    setState(() {
      _editingProfileId = profile.id;
      _nameController.text = profile.name;
      _urlController.text = profile.url;
      _tokenController.text = profile.apiToken ?? '';
      _errorMessage = null;
    });
  }

  void _cancelEdit() {
    setState(() {
      _editingProfileId = null;
      _nameController.clear();
      _urlController.clear();
      _tokenController.clear();
      _errorMessage = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final th = TsundokuTheme.of(context);
    final connState = ref.watch(serverConnectionsProvider);
    final profiles = connState.profiles;

    return Scaffold(
      backgroundColor: th.bgCanvas,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Header
                  Row(
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: th.accent.withAlpha(32),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: th.accent.withAlpha(80)),
                        ),
                        alignment: Alignment.center,
                        child: Icon(
                          LucideIcons.server,
                          size: 22,
                          color: th.accent,
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Подключение к серверу Tsundoku',
                              style: TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.w700,
                                color: th.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Выберите сохранённый сервер или укажите адрес удалённого узла.',
                              style: TextStyle(
                                fontSize: 13,
                                color: th.textMuted,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (widget.onCancel != null)
                        IconButton(
                          onPressed: widget.onCancel,
                          icon: Icon(LucideIcons.x, size: 18, color: th.textMuted),
                        ),
                    ],
                  ),
                  const SizedBox(height: 24),

                  // Saved profiles list (when available)
                  if (profiles.isNotEmpty) ...[
                    Container(
                      padding: const EdgeInsets.all(18),
                      decoration: BoxDecoration(
                        color: th.bgSurface,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: th.borderSubtle),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  'Сохранённые серверы',
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                    color: th.textPrimary,
                                  ),
                                ),
                              ),
                              TextButton.icon(
                                onPressed: _refreshStatuses,
                                icon: const Icon(LucideIcons.refreshCw, size: 13),
                                label: const Text(
                                  'Обновить статус',
                                  style: TextStyle(fontSize: 12),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          for (var i = 0; i < profiles.length; i++) ...[
                            if (i > 0) const SizedBox(height: 10),
                            _ProfileCard(
                              profile: profiles[i],
                              isActive: profiles[i].id == connState.activeProfileId,
                              pingResult: _statuses[profiles[i].id],
                              th: th,
                              disabled: _isSubmitting || _isDiscovering,
                              onConnect: () => _handleSwitchProfile(profiles[i]),
                              onEdit: () => _startEdit(profiles[i]),
                              onDelete: () => ref
                                  .read(serverConnectionsProvider.notifier)
                                  .deleteProfile(profiles[i].id),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),
                  ],

                  // Add / Edit server form
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: th.bgSurface,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: th.borderSubtle),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                _editingProfileId != null
                                    ? 'Редактировать подключение'
                                    : 'Новое подключение',
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                  color: th.textPrimary,
                                ),
                              ),
                            ),
                            if (_editingProfileId != null)
                              TextButton(
                                onPressed: _cancelEdit,
                                child: const Text('Отмена'),
                              ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        Text(
                          'Название (необязательно)',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: th.textSecondary,
                          ),
                        ),
                        const SizedBox(height: 6),
                        TsundokuTextField(
                          controller: _nameController,
                          placeholder: 'Например: Домашний NAS',
                        ),
                        const SizedBox(height: 14),
                        Text(
                          'Адрес сервера (URL:порт)',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: th.textSecondary,
                          ),
                        ),
                        const SizedBox(height: 6),
                        TsundokuTextField(
                          controller: _urlController,
                          placeholder: 'http://192.168.1.50:5000',
                          onSubmitted: (_) => _handleConnectForm(),
                        ),
                        const SizedBox(height: 14),
                        Text(
                          'API-токен (необязательно)',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: th.textSecondary,
                          ),
                        ),
                        const SizedBox(height: 6),
                        TsundokuTextField(
                          controller: _tokenController,
                          obscureText: _obscureToken,
                          placeholder: 'tsk_live_...',
                          suffix: GestureDetector(
                            onTap: () =>
                                setState(() => _obscureToken = !_obscureToken),
                            child: Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: Icon(
                                _obscureToken
                                    ? LucideIcons.eye
                                    : LucideIcons.eyeOff,
                                size: 16,
                                color: th.textMuted,
                              ),
                            ),
                          ),
                          onSubmitted: (_) => _handleConnectForm(),
                        ),
                        if (_errorMessage != null) ...[
                          const SizedBox(height: 14),
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: Colors.red.withAlpha(22),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: Colors.redAccent.withAlpha(90),
                              ),
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Icon(
                                  LucideIcons.circleAlert,
                                  size: 16,
                                  color: Color(0xFFF87171),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    _errorMessage!,
                                    style: const TextStyle(
                                      fontSize: 12,
                                      height: 1.35,
                                      color: Color(0xFFFCA5A5),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                        const SizedBox(height: 18),
                        Wrap(
                          spacing: 10,
                          runSpacing: 10,
                          children: [
                            ElevatedButton.icon(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: th.accent,
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 18,
                                  vertical: 12,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(8),
                                ),
                              ),
                              onPressed: (_isSubmitting || _isDiscovering)
                                  ? null
                                  : _handleConnectForm,
                              icon: _isSubmitting
                                  ? const SizedBox(
                                      width: 14,
                                      height: 14,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: Colors.white,
                                      ),
                                    )
                                  : const Icon(LucideIcons.plug, size: 15),
                              label: const Text(
                                'Подключиться и сохранить',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                foregroundColor: th.textSecondary,
                                side: BorderSide(color: th.borderSubtle),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 12,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(8),
                                ),
                              ),
                              onPressed: (_isSubmitting || _isDiscovering)
                                  ? null
                                  : _handleDiscoverLocal,
                              icon: _isDiscovering
                                  ? const SizedBox(
                                      width: 14,
                                      height: 14,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : const Icon(LucideIcons.radar, size: 15),
                              label: const Text(
                                'Искать локальный сервер',
                                style: TextStyle(fontSize: 13),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ProfileCard extends StatelessWidget {
  final ServerProfile profile;
  final bool isActive;
  final ServerPingResult? pingResult;
  final TsundokuTheme th;
  final bool disabled;
  final VoidCallback onConnect;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  const _ProfileCard({
    required this.profile,
    required this.isActive,
    required this.pingResult,
    required this.th,
    required this.disabled,
    required this.onConnect,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final (Color dotColor, String statusText) = switch (pingResult?.status) {
      ServerPingStatus.online => (const Color(0xFF34D399), 'Онлайн'),
      ServerPingStatus.unauthorized => (const Color(0xFFFBBF24), 'Нужен токен'),
      ServerPingStatus.offline => (const Color(0xFFF87171), 'Офлайн'),
      null => (th.textMuted, 'Проверка…'),
    };

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isActive ? th.accent.withAlpha(18) : th.bgCanvas,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: isActive ? th.accent.withAlpha(140) : th.borderSubtle,
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(
              color: dotColor,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      profile.name,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: th.textPrimary,
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: dotColor.withAlpha(28),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        statusText,
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                          color: dotColor,
                        ),
                      ),
                    ),
                    if (profile.apiToken != null &&
                        profile.apiToken!.isNotEmpty)
                      Icon(
                        LucideIcons.keyRound,
                        size: 12,
                        color: th.textMuted,
                      ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  profile.url,
                  style: TextStyle(
                    fontSize: 12,
                    color: th.textMuted,
                    fontFamily: 'monospace',
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: th.accent,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            onPressed: disabled ? null : onConnect,
            child: const Text(
              'Подключиться',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
            ),
          ),
          const SizedBox(width: 4),
          IconButton(
            tooltip: 'Редактировать',
            onPressed: disabled ? null : onEdit,
            icon: Icon(LucideIcons.pencil, size: 15, color: th.textSecondary),
          ),
          IconButton(
            tooltip: 'Удалить',
            onPressed: disabled ? null : onDelete,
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
