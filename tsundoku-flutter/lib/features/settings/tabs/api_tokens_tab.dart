/// Manage token policies and access scopes. Prevent enabling required authentication without a usable token in the active profile.
library;

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../shared/api/api.dart';
import '../../../shared/api/server_connections.dart';
import '../../../shared/api/server_session.dart'
    show serverSessionNavigatorKeyProvider;
import '../../../shared/i18n/index.dart';
import '../../../shared/platform/platform.dart';
import '../../../shared/theme/tsundoku_tokens.dart';
import '../../../shared/ui/button.dart';
import '../../../shared/types/dtos.dart';
import '../../../shared/ui/context_menu_controller.dart';
import '../../../shared/ui/segmented_control.dart';
import '../../../shared/ui/text_field.dart';
import '../../../shared/ui/toast.dart';
import '../settings_layout.dart';

const List<String> kCanonicalApiScopes = <String>[
  'media',
  'seasons',
  'lists',
  'goals',
  'calendar',
  'history',
  'external',
  'jobs',
  'settings',
  'system',
];

class ApiTokensTab extends ConsumerStatefulWidget {
  const ApiTokensTab({super.key, this.embedded = false});

  final bool embedded;

  @override
  ConsumerState<ApiTokensTab> createState() => _ApiTokensTabState();
}

class _ApiTokensTabState extends ConsumerState<ApiTokensTab> {
  List<ApiTokenSummary> _tokens = [];
  String? _authRequirementMode;
  bool _hasLoadedTokens = false;
  bool _isLoadingTokens = true;
  bool _isLoadingPolicy = true;
  String? _pendingPolicy;
  bool _confirmingPolicy = false;
  String? _confirmingRevocation;
  Object? _tokenLoadError;
  int _tokenLoad = 0;
  int _tokenVersion = 0;
  int _policyVersion = 0;
  int _connectionVersion = 0;
  late (String, String?, String?) _target;
  String? _bindingToken;
  final _revokingTokens = <String>{};

  @override
  void initState() {
    super.initState();
    _target = _readTarget();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _connectionVersion == 0) _loadAccess();
    });
  }

  (String, String?, String?) _readTarget() => (
    ref.read(apiBaseUrlProvider),
    ref.read(serverConnectionsProvider).activeProfile?.id,
    ref.read(apiTokenProvider),
  );

  bool _isCurrent(int version) =>
      mounted && _connectionVersion == version && _matchesTarget(_readTarget());

  bool _matchesTarget((String, String?, String?) next) {
    if (next == _target) return true;
    // The local binding updates the credentials before its Future completes.
    if (next.$1 == _target.$1 &&
        next.$2 == _target.$2 &&
        _bindingToken != null &&
        next.$3 == _bindingToken) {
      _target = next;
      return true;
    }
    return false;
  }

  void _refreshTarget() {
    // Applying a profile updates the URL and profile ID synchronously.
    scheduleMicrotask(() {
      if (!mounted) return;
      final next = _readTarget();
      if (_matchesTarget(next)) return;
      setState(() {
        _target = next;
        _connectionVersion++;
        _tokens = [];
        _hasLoadedTokens = false;
        _authRequirementMode = null;
        _pendingPolicy = null;
        _confirmingPolicy = false;
        _confirmingRevocation = null;
        _bindingToken = null;
        _revokingTokens.clear();
      });
      _loadAccess();
    });
  }

  void _loadAccess() {
    unawaited(_loadPolicy());
    unawaited(_loadTokens());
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

  Future<void> _loadPolicy() async {
    final connection = _connectionVersion;
    final policyVersion = _policyVersion;
    setState(() => _isLoadingPolicy = true);
    try {
      final mode = await ref.read(apiClientProvider).getAuthPolicy();
      if (_isCurrent(connection) && policyVersion == _policyVersion) {
        setState(() => _authRequirementMode = mode);
      }
    } catch (_) {
      // The token response also carries the policy on supported servers.
    } finally {
      if (_isCurrent(connection)) setState(() => _isLoadingPolicy = false);
    }
  }

  Future<void> _loadTokens() async {
    final connection = _connectionVersion;
    final request = ++_tokenLoad;
    final tokenVersion = _tokenVersion;
    setState(() {
      _isLoadingTokens = true;
      _tokenLoadError = null;
    });
    bool isCurrent() => _isCurrent(connection) && request == _tokenLoad;
    try {
      final response = await ref
          .read(apiClientProvider)
          .getApiTokensWithPolicy();
      if (!isCurrent()) return;
      setState(() {
        _authRequirementMode ??= response.authRequirementMode;
        if (tokenVersion == _tokenVersion) {
          _tokens = response.tokens;
          _hasLoadedTokens = true;
        } else {
          // A mutation finished during this read. Only fill missing metadata
          // for rows that still contain the create response.
          final byId = {for (final token in response.tokens) token.id: token};
          _tokens = [
            for (final token in _tokens)
              if (token.createdAt.isEmpty) byId[token.id] ?? token else token,
          ];
        }
      });
    } catch (error) {
      if (isCurrent()) setState(() => _tokenLoadError = error);
    } finally {
      if (isCurrent()) setState(() => _isLoadingTokens = false);
    }
  }

  void _applyCreatedToken(CreateApiTokenResponse token) {
    setState(() {
      _tokenVersion++;
      _tokens = [
        ApiTokenSummary(
          id: token.id,
          name: token.name,
          tokenPrefix: token.tokenPrefix,
          createdAt: '',
          lastUsedAt: null,
          expiresAt: null,
          canRead: token.canRead,
          canWrite: token.canWrite,
          canDelete: token.canDelete,
          endpointRuleMode: token.endpointRuleMode,
          endpointScopes: token.endpointScopes,
        ),
        ..._tokens.where((existing) => existing.id != token.id),
      ];
    });
  }

  String _formatDate(String isoString) {
    final dt = DateTime.tryParse(isoString);
    if (dt == null) return isoString;
    String pad(int n) => n.toString().padLeft(2, '0');
    return '${dt.year}-${pad(dt.month)}-${pad(dt.day)}';
  }

  String _scopeLabel(String scope, Translations t) {
    final s = t.settingsModal.apiTokens.scopes;
    switch (scope) {
      case 'media':
        return s.media;
      case 'seasons':
        return s.seasons;
      case 'lists':
        return s.lists;
      case 'goals':
        return s.goals;
      case 'calendar':
        return s.calendar;
      case 'history':
        return s.history;
      case 'external':
        return s.external;
      case 'jobs':
        return s.jobs;
      case 'settings':
        return s.settings;
      case 'system':
        return s.system;
      default:
        return scope;
    }
  }

  Future<void> _handleSelectPolicy(String mode, Translations t) async {
    if (_authRequirementMode == null ||
        mode == _authRequirementMode ||
        _pendingPolicy != null) {
      return;
    }

    final connection = _connectionVersion;
    if (!_isCurrent(connection)) return;
    final api = ref.read(apiClientProvider);
    final activeProfile = ref.read(serverConnectionsProvider).activeProfile;
    final profiles = ref.read(serverConnectionsProvider.notifier);
    final container = ProviderScope.containerOf(context);
    final initialEpoch = container.read(serverSessionEpochProvider);
    final hasSessionNavigator =
        container.read(serverSessionNavigatorKeyProvider).currentContext !=
        null;
    final currentToken = activeProfile?.apiToken ?? ref.read(apiTokenProvider);
    final needsConfirmation =
        mode == 'always' &&
        activeProfile != null &&
        (currentToken == null || currentToken.trim().isEmpty);
    CreateApiTokenResponse? created;
    int? boundEpoch;
    bool isBoundSession() =>
        boundEpoch != null && profiles.isCurrentEpoch(boundEpoch);

    setState(() {
      _pendingPolicy = mode;
      _confirmingPolicy = needsConfirmation;
      _policyVersion++;
    });
    try {
      if (needsConfirmation) {
        final action = await _showSelfLockoutDialog(t);
        if (!_isCurrent(connection) || action == null) return;
        setState(() => _confirmingPolicy = false);
        if (action == _SelfLockoutAction.createAndBind) {
          if (!serverUrlAllowsToken(activeProfile.url)) {
            _toast(
              title: t.toast.actionFailed,
              description: t.serverConnect.insecureToken,
              type: ToastType.error,
            );
            return;
          }
          created = await api.createApiToken('Tsundoku Desktop');
          if (!_isCurrent(connection)) return;
          _applyCreatedToken(created);
          _bindingToken = created.rawToken;
          await profiles.setActiveProfileApiToken(
            created.rawToken,
            expectedEpoch: initialEpoch,
          );
          if (!profiles.isCurrentEpoch(initialEpoch + 1) ||
              container.read(apiTokenProvider) != created.rawToken ||
              container.read(serverConnectionsProvider).activeProfile?.id !=
                  activeProfile.id) {
            return;
          }
          boundEpoch = initialEpoch + 1;
        }
      }
      // Binding replaces the client with one that presents the new token.
      final saved =
          await (created == null ? api : container.read(apiClientProvider))
              .saveAuthPolicy(mode);
      final stillMounted = _isCurrent(connection);
      if (!stillMounted && !isBoundSession()) return;
      if (stillMounted) setState(() => _authRequirementMode = saved);
      container
          .read(toastStoreProvider.notifier)
          .show(
            ToastOptions(
              title: created == null
                  ? t.settingsModal.apiTokens.policySavedToast
                  : t.settingsModal.apiTokens.selfLockoutBoundToast,
              description: t.toast.descSaved,
              type: ToastType.success,
            ),
          );
    } catch (e) {
      if (_isCurrent(connection) || isBoundSession()) {
        container
            .read(toastStoreProvider.notifier)
            .show(
              ToastOptions(
                title: t.toast.actionFailed,
                description: errorMessage(e, t.locale),
                type: ToastType.error,
              ),
            );
      }
    } finally {
      if (_isCurrent(connection)) {
        setState(() {
          _pendingPolicy = null;
          _confirmingPolicy = false;
          _bindingToken = null;
        });
        if (created != null) unawaited(_loadTokens());
      }
      // Binding replaces the Navigator. Reveal the one-time token in the new
      // session even when the policy request finishes after the old tab closes.
      if (created != null) {
        if (isBoundSession() && hasSessionNavigator) {
          final key = container.read(serverSessionNavigatorKeyProvider);
          if (key.currentContext == null) {
            await WidgetsBinding.instance.endOfFrame;
          }
          final navigatorContext = key.currentContext;
          if (isBoundSession() &&
              navigatorContext != null &&
              navigatorContext.mounted) {
            await _showTokenRevealDialog(
              created,
              t,
              dialogContext: navigatorContext,
            );
          }
        } else if (_isCurrent(connection)) {
          await _showTokenRevealDialog(created, t);
        }
      }
    }
  }

  Future<_SelfLockoutAction?> _showSelfLockoutDialog(Translations t) {
    final i18n = t.settingsModal.apiTokens;

    return showDialog<_SelfLockoutAction>(
      context: context,
      builder: (dialogCtx) {
        final theme = TsundokuTheme.of(dialogCtx);
        return Dialog(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 500),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: theme.roles.subtle,
                          shape: BoxShape.circle,
                        ),
                        alignment: Alignment.center,
                        child: Icon(
                          LucideIcons.triangleAlert,
                          size: 20,
                          color: theme.warning,
                        ),
                      ),
                      const SizedBox(width: Workspace.field),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              i18n.selfLockoutTitle,
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                                color: theme.textPrimary,
                              ),
                            ),
                            const SizedBox(height: Workspace.related),
                            Text(
                              i18n.selfLockoutDesc,
                              style: TextStyle(
                                fontSize: 12,
                                height: 1.45,
                                color: theme.textMuted,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: Workspace.group),
                  Wrap(
                    alignment: WrapAlignment.end,
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      TextButton(
                        onPressed: () => Navigator.of(dialogCtx).pop(null),
                        child: Text(
                          i18n.cancel,
                          style: TextStyle(color: theme.textMuted),
                        ),
                      ),
                      OutlinedButton(
                        onPressed: () =>
                            Navigator.of(dialogCtx)
                                .pop(_SelfLockoutAction.enableWithoutToken),
                        child: Text(i18n.selfLockoutConfirmOnlyButton),
                      ),
                      ElevatedButton.icon(
                        onPressed: () =>
                            Navigator.of(dialogCtx)
                                .pop(_SelfLockoutAction.createAndBind),
                        icon: const Icon(
                          LucideIcons.keyRound,
                          size: Workspace.iconSmall,
                        ),
                        label: Text(i18n.selfLockoutAutoCreateButton),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Future<void> _showTokenFormDialog(
    Translations t, {
    ApiTokenSummary? existing,
  }) async {
    final connection = _connectionVersion;
    if (!_isCurrent(connection)) return;
    final api = ref.read(apiClientProvider);
    final result = await showDialog<_TokenFormResult?>(
      context: context,
      builder: (_) => _TokenFormDialog(
        existing: existing,
        api: api,
        isCurrentConnection: () => _isCurrent(connection),
        t: t,
        scopeLabelBuilder: (scope) => _scopeLabel(scope, t),
        onError: (e) {
          if (!_isCurrent(connection)) return;
          _toast(
            title: t.toast.actionFailed,
            description: errorMessage(e, t.locale),
            type: ToastType.error,
          );
        },
      ),
    );

    if (result == null || !_isCurrent(connection)) return;
    if (result.created case final created?) {
      _applyCreatedToken(created);
      unawaited(_loadTokens());
      await _showTokenRevealDialog(created, t);
    } else if (result.updated case final updated?) {
      setState(() {
        _tokenVersion++;
        _tokens = [
          for (final token in _tokens)
            if (token.id == updated.id) updated else token,
        ];
      });
      _toast(
        title: t.settingsModal.apiTokens.updatedToast,
        description: t.toast.descSaved,
        type: ToastType.success,
      );
    }
  }

  Future<void> _showTokenRevealDialog(
    CreateApiTokenResponse token,
    Translations t, {
    BuildContext? dialogContext,
  }) async {
    bool hasCopied = false;
    final targetContext = dialogContext ?? context;

    await showDialog<void>(
      context: targetContext,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (context, setDialogState) {
          final theme = TsundokuTheme.of(context);
          return Dialog(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 540),
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: theme.roles.subtle,
                            shape: BoxShape.circle,
                          ),
                          alignment: Alignment.center,
                          child: Icon(
                            LucideIcons.shieldCheck,
                            size: 22,
                            color: theme.success,
                          ),
                        ),
                        const SizedBox(width: Workspace.field),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                token.name,
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                  color: theme.textPrimary,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                t.settingsModal.apiTokens.modalTitle,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: theme.textMuted,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),

                    // Amber warning box
                    Container(
                      padding: EdgeInsets.all(theme.padding),
                      decoration: BoxDecoration(
                        color: theme.roles.subtle,
                        borderRadius: BorderRadius.circular(Workspace.radius),
                        border: Border.all(color: theme.borderSubtle),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            LucideIcons.triangleAlert,
                            size: 18,
                            color: theme.warning,
                          ),
                          const SizedBox(width: Workspace.related),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  t.settingsModal.apiTokens.warningTitle,
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                    color: theme.warning,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  t.settingsModal.apiTokens.warningText,
                                  style: TextStyle(
                                    fontSize: 12,
                                    height: 1.35,
                                    color: theme.warning,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Raw Token Box
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: theme.bgHover,
                        borderRadius: BorderRadius.circular(Workspace.radius),
                        border: Border.all(color: theme.borderSubtle),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              token.rawToken,
                              style: TextStyle(
                                fontFamily: 'monospace',
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: theme.success,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          ElevatedButton.icon(
                            onPressed: () async {
                              await platformService.copyText(token.rawToken);
                              if (context.mounted) {
                                setDialogState(() => hasCopied = true);
                              }
                            },
                            icon: Icon(
                              hasCopied ? LucideIcons.check : LucideIcons.copy,
                              size: Workspace.iconSmall,
                            ),
                            label: Text(
                              hasCopied
                                  ? t.settingsModal.apiTokens.copied
                                  : t.settingsModal.apiTokens.copyToken,
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: Workspace.group),

                    Align(
                      alignment: Alignment.centerRight,
                      child: OutlinedButton(
                        onPressed: () => Navigator.of(dialogCtx).pop(),
                        child: Text(t.settingsModal.apiTokens.closeModal),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _handleRevokeToken(ApiTokenSummary token, Translations t) async {
    final connection = _connectionVersion;
    if (!_isCurrent(connection) ||
        _confirmingRevocation != null ||
        _revokingTokens.contains(token.id)) {
      return;
    }
    final api = ref.read(apiClientProvider);

    _confirmingRevocation = token.id;

    try {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogCtx) {
          final theme = TsundokuTheme.of(dialogCtx);
          return Dialog(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: theme.roles.subtle,
                            shape: BoxShape.circle,
                          ),
                          alignment: Alignment.center,
                          child: Icon(
                            LucideIcons.triangleAlert,
                            size: 20,
                            color: theme.danger,
                          ),
                        ),
                        const SizedBox(width: Workspace.field),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                t.settingsModal.apiTokens.revokeConfirmTitle,
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                  color: theme.textPrimary,
                                ),
                              ),
                              const SizedBox(height: Workspace.related),
                              Text(
                                t.settingsModal.apiTokens.revokeConfirmText,
                                style: TextStyle(
                                  fontSize: 12,
                                  height: 1.4,
                                  color: theme.textMuted,
                                ),
                              ),
                              const SizedBox(height: 12),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 8,
                                ),
                                decoration: BoxDecoration(
                                  color: theme.bgSurface,
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(color: theme.borderSubtle),
                                ),
                                child: Row(
                                  children: [
                                    Text(
                                      '${token.name}: ',
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: theme.textMuted,
                                      ),
                                    ),
                                    Text(
                                      '${token.tokenPrefix}••••••••',
                                      style: TextStyle(
                                        fontFamily: 'monospace',
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                        color: theme.accentSoft,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 24),
                    Wrap(
                      alignment: WrapAlignment.end,
                      runSpacing: Workspace.related,
                      children: [
                        TextButton(
                          autofocus: true,
                          onPressed: () => Navigator.of(dialogCtx).pop(false),
                          child: Text(
                            t.settingsModal.apiTokens.cancel,
                            style: TextStyle(color: theme.textMuted),
                          ),
                        ),
                        const SizedBox(width: 8),
                        TsundokuButton(
                          variant: ButtonVariant.danger,
                          onPressed: () => Navigator.of(dialogCtx).pop(true),
                          child: Text(t.settingsModal.apiTokens.revokeButton),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      );

      if (!_isCurrent(connection)) return;
      _confirmingRevocation = null;
      if (confirmed != true) return;
      setState(() => _revokingTokens.add(token.id));
      await api.revokeApiToken(token.id);
      if (!_isCurrent(connection)) return;
      setState(() {
        _tokenVersion++;
        _tokens = _tokens.where((existing) => existing.id != token.id).toList();
      });
      _toast(
        title: t.settingsModal.apiTokens.revokedToast,
        description: t.toast.descSaved,
        type: ToastType.success,
      );
    } catch (e) {
      if (_isCurrent(connection)) {
        _toast(
          title: t.toast.actionFailed,
          description: errorMessage(e, t.locale),
          type: ToastType.error,
        );
      }
    } finally {
      if (_isCurrent(connection)) {
        setState(() {
          if (_confirmingRevocation == token.id) _confirmingRevocation = null;
          _revokingTokens.remove(token.id);
        });
      }
    }
  }

  Widget _buildAuthPolicySection(Translations t, TsundokuTheme theme) {
    final i18n = t.settingsModal.apiTokens;
    final modes = i18n.policyModes;

    final options = <({String mode, String title, String desc, IconData icon})>[
      (
        mode: 'disabled',
        title: modes.disabledTitle,
        desc: modes.disabledDesc,
        icon: LucideIcons.shieldOff,
      ),
      (
        mode: 'public_ip_only',
        title: modes.publicIpOnlyTitle,
        desc: modes.publicIpOnlyDesc,
        icon: LucideIcons.globe,
      ),
      (
        mode: 'external_only',
        title: modes.externalOnlyTitle,
        desc: modes.externalOnlyDesc,
        icon: LucideIcons.wifi,
      ),
      (
        mode: 'always',
        title: modes.alwaysTitle,
        desc: modes.alwaysDesc,
        icon: LucideIcons.lock,
      ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(LucideIcons.shield, size: 16, color: theme.accentSoft),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                i18n.policyTitle,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: theme.textPrimary,
                ),
              ),
            ),
            if (_isLoadingPolicy && _authRequirementMode == null)
              const SizedBox(
                width: 14,
                height: 14,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            if (!_isLoadingPolicy && _authRequirementMode == null)
              TextButton(onPressed: _loadPolicy, child: Text(t.common.retry)),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          i18n.policyDescription,
          style: TextStyle(fontSize: 12, color: theme.textMuted),
        ),
        const SizedBox(height: 12),
        Column(
          children: [
            for (int i = 0; i < options.length; i++) ...[
              if (i > 0) const SizedBox(height: 8),
              SettingsChoice(
                key: ValueKey('auth-policy-${options[i].mode}'),
                title: options[i].title,
                description: options[i].desc,
                icon: options[i].icon,
                selected: _authRequirementMode == options[i].mode,

                pending:
                    !_confirmingPolicy && _pendingPolicy == options[i].mode,
                onTap: _authRequirementMode != null && _pendingPolicy == null
                    ? () => _handleSelectPolicy(options[i].mode, t)
                    : null,
              ),
            ],
          ],
        ),
      ],
    );
  }

  Widget _buildOperationsBadge(
    ApiTokenSummary token,
    Translations t,
    TsundokuTheme theme,
  ) {
    final i18n = t.settingsModal.apiTokens;
    final isFull = token.canRead && token.canWrite && token.canDelete;
    final parts = <String>[
      if (token.canRead) i18n.opReadShort,
      if (token.canWrite) i18n.opWriteShort,
      if (token.canDelete) i18n.opDeleteShort,
    ];
    final label = isFull
        ? i18n.badgeFullAccess
        : (parts.isEmpty ? i18n.badgeNoOps : parts.join(' · '));

    final color = isFull
        ? theme.success
        : (parts.isEmpty ? theme.danger : theme.accentSoft);

    return _PermissionBadge(label: label, color: color);
  }

  Widget _buildEndpointsBadge(
    ApiTokenSummary token,
    Translations t,
    TsundokuTheme theme,
  ) {
    final i18n = t.settingsModal.apiTokens;
    final scopeLabels = token.endpointScopes
        .map((s) => _scopeLabel(s, t))
        .join(', ');

    final String label;
    final Color color;
    if (token.endpointRuleMode == 'allow_list') {
      label = i18n.badgeOnlyPrefix(scopes: scopeLabels);
      color = theme.warning;
    } else if (token.endpointRuleMode == 'deny_list') {
      label = i18n.badgeExceptPrefix(scopes: scopeLabels);
      color = theme.danger;
    } else {
      label = i18n.badgeAllEndpoints;
      color = theme.textSecondary;
    }

    return _PermissionBadge(label: label, color: color);
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(tProvider);
    final theme = TsundokuTheme.of(context);
    ref.listen(apiBaseUrlProvider, (_, _) => _refreshTarget());
    ref.listen(apiTokenProvider, (_, _) => _refreshTarget());
    ref.listen(
      serverConnectionsProvider.select((state) => state.activeProfile?.id),
      (_, _) => _refreshTarget(),
    );

    return SettingsTabLayout(
      embedded: widget.embedded,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildAuthPolicySection(t, theme),
          const SizedBox(height: 16),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                t.settingsModal.apiTokens.title,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: theme.textPrimary,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                t.settingsModal.apiTokens.description,
                style: TextStyle(
                  fontSize: 12,
                  height: 1.4,
                  color: theme.textMuted,
                ),
              ),
              const SizedBox(height: Workspace.field),
              Wrap(
                spacing: Workspace.related,
                runSpacing: Workspace.related,
                children: [
                  LinkContextArea(
                    url: ref.read(apiClientProvider).absoluteUrl('/api/docs'),
                    child: OutlinedButton.icon(
                      onPressed: () => platformService.openExternalUrl(
                        ref.read(apiClientProvider).absoluteUrl('/api/docs'),
                      ),
                      icon: const Icon(
                        LucideIcons.externalLink,
                        size: Workspace.iconSmall,
                      ),
                      label: Text(
                        t.settingsModal.apiTokens.docsButton,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                  if (_tokens.isNotEmpty)
                    ElevatedButton.icon(
                      onPressed: () => _showTokenFormDialog(t),
                      icon: const Icon(
                        LucideIcons.plus,
                        size: Workspace.iconSmall,
                      ),
                      label: Text(
                        t.settingsModal.apiTokens.createButton,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
          const SizedBox(height: Workspace.group),

          if (_tokenLoadError case final error?)
            Row(
              children: [
                Expanded(child: Text(errorMessage(error, t.locale))),
                TextButton(onPressed: _loadTokens, child: Text(t.common.retry)),
              ],
            ),
          if (_isLoadingTokens && !_hasLoadedTokens && _tokens.isEmpty)
            const Center(
              child: Padding(
                padding: EdgeInsets.all(Workspace.section),
                child: CircularProgressIndicator(),
              ),
            )
          else if (_tokens.isEmpty && _hasLoadedTokens) ...[
            // Empty State
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(Workspace.section),
              decoration: BoxDecoration(
                color: theme.bgHover,
                borderRadius: BorderRadius.circular(Workspace.panelRadius),
                border: Border.all(color: theme.borderSubtle),
              ),
              child: Column(
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: theme.roles.subtle,
                      borderRadius: BorderRadius.circular(
                        Workspace.panelRadius,
                      ),
                    ),
                    alignment: Alignment.center,
                    child: Icon(
                      LucideIcons.keyRound,
                      size: 22,
                      color: theme.accentSoft,
                    ),
                  ),
                  const SizedBox(height: Workspace.field),
                  Text(
                    t.settingsModal.apiTokens.emptyState,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: theme.textPrimary,
                    ),
                  ),
                  const SizedBox(height: Workspace.related),
                  Text(
                    t.settingsModal.apiTokens.description,
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 12, color: theme.textMuted),
                  ),
                  const SizedBox(height: Workspace.inset),
                  ElevatedButton.icon(
                    onPressed: () => _showTokenFormDialog(t),
                    icon: const Icon(
                      LucideIcons.plus,
                      size: Workspace.iconSmall,
                    ),
                    label: Text(
                      t.settingsModal.apiTokens.createButton,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ] else if (_tokens.isNotEmpty) ...[
            // Tokens List
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: _tokens.length,
              separatorBuilder: (_, _) =>
                  const SizedBox(height: Workspace.related),
              itemBuilder: (context, index) {
                final token = _tokens[index];
                final revoking = _revokingTokens.contains(token.id);

                return Container(
                  key: ValueKey(token.id),
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: theme.bgSurface,
                    borderRadius: BorderRadius.circular(Workspace.panelRadius),
                    border: Border.all(color: theme.borderSubtle),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Text(
                                  token.name,
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.bold,
                                    color: theme.textPrimary,
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: theme.bgHover,
                                    borderRadius: BorderRadius.circular(4),
                                    border: Border.all(
                                      color: theme.borderSubtle,
                                    ),
                                  ),
                                  child: Text(
                                    '${token.tokenPrefix}••••••••',
                                    style: TextStyle(
                                      fontFamily: 'monospace',
                                      fontSize: 12,
                                      color: theme.accentSoft,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: Workspace.related,
                              runSpacing: Workspace.related,
                              children: [
                                _buildOperationsBadge(token, t, theme),
                                _buildEndpointsBadge(token, t, theme),
                              ],
                            ),
                            if (token.createdAt.isNotEmpty) ...[
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 8,
                                runSpacing: 4,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  Text(
                                    t.settingsModal.apiTokens.createdAtValue(
                                      date: _formatDate(token.createdAt),
                                    ),
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: theme.textMuted,
                                    ),
                                  ),
                                  Text(
                                    '•',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: theme.textMuted,
                                    ),
                                  ),
                                  Text(
                                    t.settingsModal.apiTokens.lastUsedValue(
                                      date: token.lastUsedAt != null
                                          ? _formatDate(token.lastUsedAt!)
                                          : t.settingsModal.apiTokens.neverUsed,
                                    ),
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: theme.textSecondary,
                                    ),
                                  ),
                                  if (token.expiresAt != null) ...[
                                    Text(
                                      '•',
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: theme.textMuted,
                                      ),
                                    ),
                                    Text(
                                      t.settingsModal.apiTokens.expiresAtValue(
                                        date: _formatDate(token.expiresAt!),
                                      ),
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: theme.warning,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      IconButton(
                        key: ValueKey('edit-token-${token.id}'),
                        icon: Icon(
                          LucideIcons.slidersHorizontal,
                          size: 16,
                          color: theme.textSecondary,
                        ),
                        tooltip: t.settingsModal.apiTokens.editButton,
                        onPressed: revoking || !_hasLoadedTokens
                            ? null
                            : () => _showTokenFormDialog(t, existing: token),
                      ),
                      IconButton(
                        key: ValueKey('revoke-token-${token.id}'),
                        icon: revoking
                            ? const SizedBox.square(
                                dimension: 14,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : Icon(
                                LucideIcons.trash2,
                                size: 16,
                                color: theme.danger,
                              ),
                        tooltip: t.settingsModal.apiTokens.revokeButton,
                        onPressed: revoking || !_hasLoadedTokens
                            ? null
                            : () => _handleRevokeToken(token, t),
                      ),
                    ],
                  ),
                );
              },
            ),
          ],
        ],
      ),
    );
  }
}

enum _SelfLockoutAction { createAndBind, enableWithoutToken }

class _TokenFormDialog extends StatefulWidget {
  final ApiTokenSummary? existing;
  final TsundokuApi api;
  final bool Function() isCurrentConnection;
  final Translations t;
  final String Function(String scope) scopeLabelBuilder;
  final ValueChanged<Object> onError;

  const _TokenFormDialog({
    required this.existing,
    required this.api,
    required this.isCurrentConnection,
    required this.t,
    required this.scopeLabelBuilder,
    required this.onError,
  });

  @override
  State<_TokenFormDialog> createState() => _TokenFormDialogState();
}

class _TokenFormDialogState extends State<_TokenFormDialog> {
  late final TextEditingController _nameController;
  late final TextEditingController _daysController;
  late bool _canRead;
  late bool _canWrite;
  late bool _canDelete;
  late String _endpointRuleMode;
  late final Set<String> _selectedScopes;
  bool _isSubmitting = false;
  bool _showScopeError = false;
  bool _showExpirationError = false;

  bool get _isEdit => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _nameController = TextEditingController(text: e?.name ?? '');
    _daysController = TextEditingController();
    _canRead = e?.canRead ?? true;
    _canWrite = e?.canWrite ?? true;
    _canDelete = e?.canDelete ?? true;
    _endpointRuleMode = e?.endpointRuleMode ?? 'all';
    _selectedScopes = <String>{...(e?.endpointScopes ?? const [])};
  }

  @override
  void dispose() {
    _nameController.dispose();
    _daysController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final name = _nameController.text.trim();
    if (_isSubmitting || name.isEmpty) return;
    if (!widget.isCurrentConnection()) {
      Navigator.of(context).pop();
      return;
    }

    final rawDays = _daysController.text.trim();
    final days = int.tryParse(rawDays, radix: 10);
    if (!_isEdit &&
        rawDays.isNotEmpty &&
        (days == null ||
            days <= 0 ||
            days >
                DateTime.utc(
                  9999,
                  12,
                  31,
                ).difference(DateTime.now().toUtc()).inDays)) {
      setState(() => _showExpirationError = true);
      return;
    }

    final needsScopes = _endpointRuleMode != 'all';
    if (needsScopes && _selectedScopes.isEmpty) {
      setState(() => _showScopeError = true);
      return;
    }

    setState(() => _isSubmitting = true);
    try {
      final api = widget.api;
      final scopesList = _endpointRuleMode == 'all'
          ? const <String>[]
          : kCanonicalApiScopes.where(_selectedScopes.contains).toList();
      if (_isEdit) {
        final updated = await api.updateApiToken(
          widget.existing!.id,
          name: name,
          canRead: _canRead,
          canWrite: _canWrite,
          canDelete: _canDelete,
          endpointRuleMode: _endpointRuleMode,
          endpointScopes: scopesList,
        );
        if (mounted) {
          Navigator.of(context).pop(_TokenFormResult.updated(updated));
        }
      } else {
        final created = await api.createApiToken(
          name,
          expiresInDays: days,
          canRead: _canRead,
          canWrite: _canWrite,
          canDelete: _canDelete,
          endpointRuleMode: _endpointRuleMode,
          endpointScopes: scopesList,
        );
        if (mounted) {
          Navigator.of(context).pop(_TokenFormResult.created(created));
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isSubmitting = false);
        widget.onError(e);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = TsundokuTheme.of(context);
    final i18n = widget.t.settingsModal.apiTokens;
    final isNameValid = _nameController.text.trim().isNotEmpty;
    final needsScopes = _endpointRuleMode != 'all';
    final hasValidScopes = !needsScopes || _selectedScopes.isNotEmpty;

    final dialog = Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 580, maxHeight: 820),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: theme.roles.subtle,
                      shape: BoxShape.circle,
                    ),
                    alignment: Alignment.center,
                    child: Icon(
                      _isEdit
                          ? LucideIcons.slidersHorizontal
                          : LucideIcons.keyRound,
                      size: 20,
                      color: theme.accentSoft,
                    ),
                  ),
                  const SizedBox(width: Workspace.field),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _isEdit ? i18n.editModalTitle : i18n.modalTitle,
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: theme.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          i18n.description,
                          style: TextStyle(
                            fontSize: 12,
                            color: theme.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: Workspace.inset),

              RichText(
                text: TextSpan(
                  text: i18n.nameLabel,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: theme.textSecondary,
                  ),
                  children: [
                    TextSpan(
                      text: ' *',
                      style: TextStyle(color: theme.danger),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: Workspace.related),
              TsundokuTextField(
                controller: _nameController,
                autofocus: true,
                enabled: !_isSubmitting,
                maxLength: 100,
                textInputAction: _isEdit
                    ? TextInputAction.done
                    : TextInputAction.next,
                onSubmitted: _isEdit ? (_) => _submit() : null,
                onChanged: (_) => setState(() {}),
                placeholder: i18n.namePlaceholder,
              ),

              if (!_isEdit) ...[
                const SizedBox(height: 12),
                Text(
                  i18n.expiresInDaysLabel,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: theme.textSecondary,
                  ),
                ),
                const SizedBox(height: Workspace.related),
                TsundokuTextField(
                  controller: _daysController,
                  enabled: !_isSubmitting,
                  keyboardType: TextInputType.number,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => _submit(),
                  onChanged: (_) {
                    if (_showExpirationError) {
                      setState(() => _showExpirationError = false);
                    }
                  },
                  placeholder: i18n.expiresInDaysPlaceholder,
                ),
                if (_showExpirationError) ...[
                  const SizedBox(height: Workspace.related),
                  Text(
                    i18n.invalidExpirationDays,
                    style: TextStyle(fontSize: 12, color: theme.danger),
                  ),
                ],
              ],

              const SizedBox(height: 16),
              Text(
                i18n.operationsLabel,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: theme.textSecondary,
                ),
              ),
              const SizedBox(height: 8),
              _OperationCheckboxTile(
                label: i18n.opRead,
                value: _canRead,
                theme: theme,
                onChanged: (v) => setState(() => _canRead = v),
              ),
              const SizedBox(height: Workspace.related),
              _OperationCheckboxTile(
                label: i18n.opWrite,
                value: _canWrite,
                theme: theme,
                onChanged: (v) => setState(() => _canWrite = v),
              ),
              const SizedBox(height: Workspace.related),
              _OperationCheckboxTile(
                label: i18n.opDelete,
                value: _canDelete,
                theme: theme,
                onChanged: (v) => setState(() => _canDelete = v),
              ),

              const SizedBox(height: 16),
              Text(
                i18n.endpointRuleLabel,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: theme.textSecondary,
                ),
              ),
              const SizedBox(height: 8),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: TsundokuSegmentedControl<String>(
                  animateSelection: false,
                  fontSize: 12,
                  value: _endpointRuleMode,
                  options: [
                    SegmentedOption(value: 'all', label: i18n.ruleAll),
                    SegmentedOption(
                      value: 'allow_list',
                      label: i18n.ruleAllowList,
                    ),
                    SegmentedOption(
                      value: 'deny_list',
                      label: i18n.ruleDenyList,
                    ),
                  ],
                  onChanged: (next) {
                    setState(() {
                      _endpointRuleMode = next;
                      _showScopeError = false;
                    });
                  },
                ),
              ),

              if (needsScopes) ...[
                const SizedBox(height: 12),
                Text(
                  i18n.scopesLabel,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: theme.textSecondary,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final scope in kCanonicalApiScopes)
                      FilterChip(
                        selected: _selectedScopes.contains(scope),
                        label: Text(
                          '${widget.scopeLabelBuilder(scope)} ($scope)',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: _selectedScopes.contains(scope)
                                ? FontWeight.w600
                                : FontWeight.normal,
                            color: _selectedScopes.contains(scope)
                                ? theme.textPrimary
                                : theme.textSecondary,
                          ),
                        ),
                        selectedColor: theme.bgActive,
                        backgroundColor: theme.bgSurface,
                        checkmarkColor: theme.accentSoft,
                        side: BorderSide(
                          color: _selectedScopes.contains(scope)
                              ? theme.roles.edge
                              : theme.borderStrong,
                        ),
                        onSelected: (selected) {
                          setState(() {
                            if (selected) {
                              _selectedScopes.add(scope);
                            } else {
                              _selectedScopes.remove(scope);
                            }
                            if (_selectedScopes.isNotEmpty) {
                              _showScopeError = false;
                            }
                          });
                        },
                      ),
                  ],
                ),
                if (_showScopeError && !hasValidScopes) ...[
                  const SizedBox(height: Workspace.related),
                  Text(
                    i18n.scopesValidationError,
                    style: TextStyle(fontSize: 12, color: theme.danger),
                  ),
                ],
              ],

              const SizedBox(height: Workspace.group),
              Wrap(
                alignment: WrapAlignment.end,
                runSpacing: Workspace.related,
                children: [
                  TextButton(
                    onPressed: _isSubmitting
                        ? null
                        : () => Navigator.of(context).pop(null),
                    child: Text(
                      i18n.cancel,
                      style: TextStyle(color: theme.textMuted),
                    ),
                  ),
                  const SizedBox(width: 8),
                  ElevatedButton.icon(
                    onPressed: (!isNameValid || _isSubmitting) ? null : _submit,
                    icon: _isSubmitting
                        ? SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: theme.roles.onAccent,
                            ),
                          )
                        : Icon(
                            _isEdit ? LucideIcons.check : LucideIcons.plus,
                            size: Workspace.iconSmall,
                          ),
                    label: Text(
                      _isEdit
                          ? (_isSubmitting
                                ? i18n.savingChanges
                                : i18n.saveChanges)
                          : (_isSubmitting
                                ? i18n.generating
                                : i18n.generateSubmit),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    return PopScope(
      canPop: !_isSubmitting,
      child: AbsorbPointer(absorbing: _isSubmitting, child: dialog),
    );
  }
}

class _TokenFormResult {
  final CreateApiTokenResponse? created;
  final ApiTokenSummary? updated;

  const _TokenFormResult.created(this.created) : updated = null;
  const _TokenFormResult.updated(this.updated) : created = null;
}

class _OperationCheckboxTile extends StatelessWidget {
  final String label;
  final bool value;
  final TsundokuTheme theme;
  final ValueChanged<bool> onChanged;

  const _OperationCheckboxTile({
    required this.label,
    required this.value,
    required this.theme,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) => CheckboxListTile(
    value: value,
    controlAffinity: ListTileControlAffinity.leading,
    onChanged: (v) => onChanged(v ?? false),
    contentPadding: EdgeInsets.zero,
    title: Text(
      label,
      style: Theme.of(context).textTheme.bodyMedium
          ?.copyWith(color: theme.textPrimary),
    ),
  );
}

// A token's full allow/deny scope must wrap. TsundokuBadge truncates
// ordinary status labels to one line, which could conceal permissions here.
class _PermissionBadge extends StatelessWidget {
  final String label;
  final Color color;

  const _PermissionBadge({required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: TsundokuTheme.of(context).roles.subtle,
        borderRadius: BorderRadius.circular(6),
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
