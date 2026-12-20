/// Selects or adds a server when direct startup cannot reach an active or local server.
library;

import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../shared/api/server_connections.dart';
import '../shared/i18n/index.dart';
import '../shared/theme/tsundoku_tokens.dart';
import '../shared/ui/server_profile_actions.dart';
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

  final Map<String, ServerPingResult?> _statuses =
      <String, ServerPingResult?>{};
  String? _editingProfileId;
  String _tokenUrl = '';
  int _statusRequest = 0;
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
      final profile = conn.activeProfile;
      if (profile != null && conn.lastConnectionError != null) {
        _startEdit(profile, clearError: false);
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
    final request = ++_statusRequest;
    final profiles = ref.read(serverConnectionsProvider).profiles;
    if (profiles.isEmpty) return;

    final ctrl = ref.read(serverConnectionsProvider.notifier);
    setState(() {
      for (final p in profiles) {
        _statuses[p.id] = null;
      }
    });

    await Future.wait(
      profiles.map((profile) async {
        final result = await ctrl.pingProfile(profile);
        if (!mounted ||
            request != _statusRequest ||
            !ref.read(serverConnectionsProvider).profiles.contains(profile)) {
          return;
        }
        setState(() => _statuses[profile.id] = result);
      }),
    );
  }

  Future<void> _handleConnectForm() async {
    if (_isSubmitting || _isDiscovering) return;
    final rawUrl = _urlController.text.trim();
    if (rawUrl.isEmpty) {
      setState(
        () => _errorMessage = ref.read(tProvider).serverConnect.enterUrl,
      );
      return;
    }

    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });

    final editing = _editingProfileId;
    bool stillEditing() => mounted && editing == _editingProfileId;
    try {
      final result = await ref
          .read(serverConnectionsProvider.notifier)
          .connectAndSaveProfile(
            url: rawUrl,
            name: _nameController.text.trim(),
            apiToken: _tokenController.text.trim(),
            tokenUrl: _tokenUrl,
            editingProfileId: editing,
            stillEditing: stillEditing,
          );
      if (stillEditing() && !result.isOnline) {
        setState(() {
          _errorMessage =
              result.errorMessage ??
              ref.read(tProvider).serverConnect.unavailable;
        });
      }
    } catch (_) {
      if (stillEditing()) {
        setState(
          () => _errorMessage = ref.read(tProvider).errors.connectionError,
        );
      }
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  Future<void> _handleSwitchProfile(ServerProfile profile) async {
    if (_isSubmitting || _isDiscovering) return;
    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });

    final ctrl = ref.read(serverConnectionsProvider.notifier);
    final epoch = ref.read(serverSessionEpochProvider);
    try {
      final ping = await ctrl.switchToProfile(
        profile.id,
        stillSelecting: () => mounted,
      );
      if (!mounted ||
          ping == null ||
          ping.isOnline ||
          !ctrl.isCurrentEpoch(epoch)) {
        return;
      }
      setState(() {
        _statuses[profile.id] = ping;
        _errorMessage =
            ping.errorMessage ?? ref.read(tProvider).serverConnect.unavailable;
      });
    } catch (_) {
      if (mounted && ctrl.isCurrentEpoch(epoch)) {
        setState(
          () => _errorMessage = ref.read(tProvider).errors.connectionError,
        );
      }
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  Future<void> _handleDelete(ServerProfile profile) async {
    if (_isSubmitting || _isDiscovering) return;
    setState(() => _isSubmitting = true);
    try {
      await ref
          .read(serverConnectionsProvider.notifier)
          .deleteProfile(profile.id);
      if (mounted && _editingProfileId == profile.id) _cancelEdit();
    } catch (_) {
      if (mounted) {
        setState(
          () => _errorMessage = ref.read(tProvider).errors.connectionError,
        );
      }
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  Future<void> _handleDiscoverLocal() async {
    setState(() {
      _isDiscovering = true;
      _errorMessage = null;
    });

    final found = await ref
        .read(serverConnectionsProvider.notifier)
        .discoverLocalServer();

    if (!mounted) return;
    setState(() => _isDiscovering = false);
    if (found == null) {
      setState(() {
        _errorMessage = ref.read(tProvider).serverConnect.notFound;
      });
    }
  }

  void _startEdit(ServerProfile profile, {bool clearError = true}) {
    setState(() {
      _editingProfileId = profile.id;
      _nameController.text = profile.name;
      _urlController.text = profile.url;
      _tokenUrl = profile.url;
      _tokenController.text = profile.apiToken ?? '';
      if (clearError) _errorMessage = null;
    });
  }

  void _cancelEdit() {
    setState(() {
      _editingProfileId = null;
      _nameController.clear();
      _urlController.clear();
      _tokenUrl = '';
      _tokenController.clear();
      _errorMessage = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final labels = ref.watch(tProvider).serverConnect;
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
                              labels.title,
                              style: TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.w700,
                                color: th.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              labels.subtitle,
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
                          icon: Icon(
                            LucideIcons.x,
                            size: 18,
                            color: th.textMuted,
                          ),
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
                          ServerProfileActions(
                            details: Text(
                              labels.savedServers,
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                color: th.textPrimary,
                              ),
                            ),
                            actions: [
                              TextButton.icon(
                                onPressed: _refreshStatuses,
                                icon: const Icon(
                                  LucideIcons.refreshCw,
                                  size: 13,
                                ),
                                label: Text(
                                  labels.refreshStatus,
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
                              isActive:
                                  profiles[i].id == connState.activeProfileId,
                              pingResult: _statuses[profiles[i].id],
                              th: th,
                              disabled: _isSubmitting || _isDiscovering,
                              onConnect: () =>
                                  _handleSwitchProfile(profiles[i]),
                              onEdit: () => _startEdit(profiles[i]),
                              onDelete: () => _handleDelete(profiles[i]),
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
                                    ? labels.editConnection
                                    : labels.newConnection,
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
                                child: Text(labels.cancel),
                              ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        Text(
                          labels.nameLabel,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: th.textSecondary,
                          ),
                        ),
                        const SizedBox(height: 6),
                        TsundokuTextField(
                          controller: _nameController,
                          enabled: !_isSubmitting && !_isDiscovering,
                          placeholder: labels.nameExample,
                        ),
                        const SizedBox(height: 14),
                        Text(
                          labels.urlLabel,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: th.textSecondary,
                          ),
                        ),
                        const SizedBox(height: 6),
                        TsundokuTextField(
                          controller: _urlController,
                          enabled: !_isSubmitting && !_isDiscovering,
                          onChanged: (value) {
                            if (!sameServerOrigin(_tokenUrl, value)) {
                              _tokenController.clear();
                            }
                          },
                          placeholder: t.serverConnect.remoteUrlPlaceholder,
                          onSubmitted: (_) => _handleConnectForm(),
                        ),
                        const SizedBox(height: 14),
                        Text(
                          labels.tokenLabel,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: th.textSecondary,
                          ),
                        ),
                        const SizedBox(height: 6),
                        TsundokuTextField(
                          controller: _tokenController,
                          enabled: !_isSubmitting && !_isDiscovering,
                          onChanged: (_) => _tokenUrl = _urlController.text,
                          obscureText: _obscureToken,
                          placeholder: t.serverConnect.tokenPlaceholder,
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
                              label: Text(
                                labels.connectAndSave,
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            if (!kIsWeb)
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
                                label: Text(
                                  labels.discover,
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

class _ProfileCard extends ConsumerWidget {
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
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = ref.watch(tProvider);
    final labels = strings.serverConnect;
    final (Color dotColor, String statusText) = switch (pingResult?.status) {
      ServerPingStatus.online => (const Color(0xFF34D399), labels.online),
      ServerPingStatus.unauthorized => (
        const Color(0xFFFBBF24),
        labels.needsToken,
      ),
      ServerPingStatus.forbidden => (
        th.warningText,
        strings.profileFlow.forbidden,
      ),
      ServerPingStatus.offline => (const Color(0xFFF87171), labels.offline),
      null => (th.textMuted, labels.checking),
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
      child: ServerProfileActions(
        details: Row(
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
                  if (pingResult?.status == ServerPingStatus.forbidden)
                    Text(
                      pingResult?.errorMessage ??
                          strings.profileFlow.sourcesDenied,
                      style: TextStyle(fontSize: 12, color: th.warningText),
                    ),
                ],
              ),
            ),
          ],
        ),
        actions: [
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
            child: Text(
              labels.connect,
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
            ),
          ),
          IconButton(
            tooltip: labels.edit,
            onPressed: disabled ? null : onEdit,
            icon: Icon(LucideIcons.pencil, size: 15, color: th.textSecondary),
          ),
          IconButton(
            tooltip: labels.delete,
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
