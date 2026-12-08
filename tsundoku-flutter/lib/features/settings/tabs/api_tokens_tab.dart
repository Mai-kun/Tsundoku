/// Вкладка «API и доступ»:
/// - Режим проверки токенов (authRequirementMode): disabled / public_ip_only / external_only / always.
/// - Защита от самоблокировки при включении always без токена в активном профиле.
/// - Список активных API-токенов с компактными бейджами операций и эндпоинтов.
/// - Конструктор создания и редактирования гранулярных прав токенов (PUT /api/settings/api-tokens/{id}).
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../shared/api/api.dart';
import '../../../shared/api/server_connections.dart';
import '../../../shared/i18n/index.dart';
import '../../../shared/platform/platform.dart';
import '../../../shared/theme/tsundoku_tokens.dart';
import '../../../shared/types/dtos.dart';
import '../../../shared/ui/context_menu_controller.dart';
import '../../../shared/ui/segmented_control.dart';
import '../../../shared/ui/text_field.dart';
import '../../../shared/ui/toast.dart';
import '../../../shared/ui/tsundoku_scroll.dart';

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
  const ApiTokensTab({super.key});

  @override
  ConsumerState<ApiTokensTab> createState() => _ApiTokensTabState();
}

class _ApiTokensTabState extends ConsumerState<ApiTokensTab> {
  List<ApiTokenSummary> _tokens = [];
  String _authRequirementMode = 'public_ip_only';
  bool _isLoading = false;
  bool _isSavingPolicy = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadData());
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

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    try {
      final res = await ref.read(apiClientProvider).getApiTokensWithPolicy();
      if (mounted) {
        setState(() {
          _tokens = res.tokens;
          _authRequirementMode = res.authRequirementMode;
        });
      }
    } catch (_) {
      // Keep current state if loading failed
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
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
    if (mode == _authRequirementMode || _isSavingPolicy) return;

    if (mode == 'always') {
      final connections = ref.read(serverConnectionsProvider);
      final activeProfile = connections.activeProfile;
      final currentToken = activeProfile?.apiToken ?? ref.read(apiTokenProvider);
      if (activeProfile != null &&
          (currentToken == null || currentToken.trim().isEmpty)) {
        final action = await _showSelfLockoutDialog(t);
        if (!mounted || action == null) return;
        if (action == _SelfLockoutAction.createAndBind) {
          await _createAndBindProfileTokenAndEnableAlways(t);
          return;
        }
      }
    }

    await _savePolicy(mode, t);
  }

  Future<void> _savePolicy(String mode, Translations t) async {
    setState(() => _isSavingPolicy = true);
    try {
      final saved = await ref.read(apiClientProvider).saveAuthPolicy(mode);
      if (!mounted) return;
      setState(() => _authRequirementMode = saved);
      _toast(
        title: t.settingsModal.apiTokens.policySavedToast,
        description: t.toast.descSaved,
        type: ToastType.success,
      );
    } catch (e) {
      if (mounted) {
        _toast(
          title: t.toast.actionFailed,
          description: errorMessage(e, t.locale),
          type: ToastType.error,
        );
      }
    } finally {
      if (mounted) setState(() => _isSavingPolicy = false);
    }
  }

  Future<void> _createAndBindProfileTokenAndEnableAlways(
      Translations t) async {
    final serverUrl = ref.read(serverConnectionsProvider).activeProfile?.url;
    if (serverUrl != null && !serverUrlAllowsToken(serverUrl)) {
      _toast(
        title: t.toast.actionFailed,
        description: t.serverConnect.insecureToken,
        type: ToastType.error,
      );
      return;
    }

    setState(() => _isSavingPolicy = true);
    try {
      final created = await ref.read(apiClientProvider).createApiToken(
            'Tsundoku Desktop',
            canRead: true,
            canWrite: true,
            canDelete: true,
            endpointRuleMode: 'all',
          );
      await ref
          .read(serverConnectionsProvider.notifier)
          .setActiveProfileApiToken(created.rawToken);
      final saved = await ref.read(apiClientProvider).saveAuthPolicy('always');
      if (!mounted) return;
      setState(() => _authRequirementMode = saved);
      _toast(
        title: t.settingsModal.apiTokens.selfLockoutBoundToast,
        description: t.toast.descSaved,
        type: ToastType.success,
      );
      await _loadData();
      if (mounted) {
        setState(() => _isSavingPolicy = false);
        await _showTokenRevealDialog(created, t);
      }
    } catch (e) {
      if (mounted) {
        _toast(
          title: t.toast.actionFailed,
          description: errorMessage(e, t.locale),
          type: ToastType.error,
        );
      }
    } finally {
      if (mounted && _isSavingPolicy) setState(() => _isSavingPolicy = false);
    }
  }

  Future<_SelfLockoutAction?> _showSelfLockoutDialog(Translations t) {
    final theme = TsundokuTheme.of(context);
    final i18n = t.settingsModal.apiTokens;

    return showDialog<_SelfLockoutAction>(
      context: context,
      barrierColor: const Color(0xCC090B10),
      builder: (dialogCtx) => Dialog(
        backgroundColor: const Color(0xFF151A26),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: Colors.white.withAlpha(20)),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 500),
          child: Padding(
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
                        color: Colors.amber.withAlpha(30),
                        shape: BoxShape.circle,
                      ),
                      alignment: Alignment.center,
                      child: const Icon(
                        LucideIcons.triangleAlert,
                        size: 20,
                        color: Colors.amber,
                      ),
                    ),
                    const SizedBox(width: 14),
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
                          const SizedBox(height: 6),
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
                const SizedBox(height: 22),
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
                      style: OutlinedButton.styleFrom(
                        foregroundColor: theme.textSecondary,
                        side: BorderSide(color: theme.borderSubtle),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                      onPressed: () => Navigator.of(dialogCtx)
                          .pop(_SelfLockoutAction.enableWithoutToken),
                      child: Text(i18n.selfLockoutConfirmOnlyButton),
                    ),
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: theme.accent,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                      onPressed: () => Navigator.of(dialogCtx)
                          .pop(_SelfLockoutAction.createAndBind),
                      icon: const Icon(LucideIcons.keyRound, size: 14),
                      label: Text(i18n.selfLockoutAutoCreateButton),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _showTokenFormDialog(
    Translations t, {
    ApiTokenSummary? existing,
  }) async {
    final result = await showDialog<_TokenFormResult?>(
      context: context,
      barrierColor: const Color(0xCC090B10),
      builder: (_) => _TokenFormDialog(
        existing: existing,
        t: t,
        scopeLabelBuilder: (scope) => _scopeLabel(scope, t),
        onError: (e) => _toast(
          title: t.toast.actionFailed,
          description: errorMessage(e, t.locale),
          type: ToastType.error,
        ),
      ),
    );

    if (result == null) return;
    await _loadData();
    if (!mounted) return;
    if (result.created != null) {
      await _showTokenRevealDialog(result.created!, t);
    } else if (result.updated != null) {
      _toast(
        title: t.settingsModal.apiTokens.updatedToast,
        description: t.toast.descSaved,
        type: ToastType.success,
      );
    }
  }

  Future<void> _showTokenRevealDialog(
      CreateApiTokenResponse token, Translations t) async {
    bool hasCopied = false;
    final theme = TsundokuTheme.of(context);

    await showDialog<void>(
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
              constraints: const BoxConstraints(maxWidth: 540),
              child: Padding(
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
                            color: const Color(0xFF10B981).withAlpha(30),
                            shape: BoxShape.circle,
                          ),
                          alignment: Alignment.center,
                          child: const Icon(LucideIcons.shieldCheck,
                              size: 22, color: Color(0xFF34D399)),
                        ),
                        const SizedBox(width: 14),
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
                                    fontSize: 12, color: theme.textMuted),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),

                    // Amber warning box
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: Colors.amber.withAlpha(20),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: Colors.amber.withAlpha(70)),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(LucideIcons.triangleAlert,
                              size: 18, color: Colors.amber),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  t.settingsModal.apiTokens.warningTitle,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                    color: Colors.amber,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  t.settingsModal.apiTokens.warningText,
                                  style: const TextStyle(
                                      fontSize: 11,
                                      height: 1.35,
                                      color: Color(0xFFFDE68A)),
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
                          horizontal: 14, vertical: 10),
                      decoration: BoxDecoration(
                        color: Colors.black.withAlpha(70),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.white.withAlpha(25)),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: SelectableText(
                              token.rawToken,
                              style: const TextStyle(
                                fontFamily: 'monospace',
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: Color(0xFF34D399),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: theme.accent,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 12, vertical: 8),
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(6)),
                            ),
                            onPressed: () async {
                              await platformService.copyText(token.rawToken);
                              setDialogState(() => hasCopied = true);
                            },
                            icon: Icon(
                                hasCopied
                                    ? LucideIcons.check
                                    : LucideIcons.copy,
                                size: 13),
                            label: Text(
                              hasCopied
                                  ? t.settingsModal.apiTokens.copied
                                  : t.settingsModal.apiTokens.copyToken,
                              style: const TextStyle(
                                  fontSize: 11, fontWeight: FontWeight.bold),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),

                    Align(
                      alignment: Alignment.centerRight,
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: theme.textPrimary,
                          side: BorderSide(color: theme.borderSubtle),
                        ),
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

  Future<void> _handleRevokeToken(
      ApiTokenSummary token, Translations t) async {
    final theme = TsundokuTheme.of(context);

    final confirmed = await showDialog<bool>(
      context: context,
      barrierColor: const Color(0xCC090B10),
      builder: (dialogCtx) => Dialog(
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
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: Colors.red.withAlpha(30),
                        shape: BoxShape.circle,
                      ),
                      alignment: Alignment.center,
                      child: const Icon(LucideIcons.triangleAlert,
                          size: 20, color: Colors.redAccent),
                    ),
                    const SizedBox(width: 14),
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
                          const SizedBox(height: 6),
                          Text(
                            t.settingsModal.apiTokens.revokeConfirmText,
                            style: TextStyle(
                                fontSize: 12,
                                height: 1.4,
                                color: theme.textMuted),
                          ),
                          const SizedBox(height: 12),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 8),
                            decoration: BoxDecoration(
                              color: theme.bgSurface,
                              borderRadius: BorderRadius.circular(6),
                              border:
                                  Border.all(color: Colors.white.withAlpha(20)),
                            ),
                            child: Row(
                              children: [
                                Text(
                                  '${token.name}: ',
                                  style: TextStyle(
                                      fontSize: 12, color: theme.textMuted),
                                ),
                                Text(
                                  '${token.tokenPrefix}••••••••',
                                  style: const TextStyle(
                                    fontFamily: 'monospace',
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: Color(0xFFA5B4FC),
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
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      onPressed: () => Navigator.of(dialogCtx).pop(false),
                      child: Text(
                        t.settingsModal.apiTokens.cancel,
                        style: TextStyle(color: theme.textMuted),
                      ),
                    ),
                    const SizedBox(width: 8),
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.red.shade700,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8)),
                      ),
                      onPressed: () => Navigator.of(dialogCtx).pop(true),
                      icon: const Icon(LucideIcons.trash2, size: 14),
                      label: Text(t.settingsModal.apiTokens.revokeButton),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );

    if (confirmed == true) {
      try {
        await ref.read(apiClientProvider).revokeApiToken(token.id);
        _toast(
          title: t.settingsModal.apiTokens.revokedToast,
          description: t.toast.descSaved,
          type: ToastType.success,
        );
        await _loadData();
      } catch (e) {
        _toast(
          title: t.toast.actionFailed,
          description: errorMessage(e, t.locale),
          type: ToastType.error,
        );
      }
    }
  }

  Widget _buildAuthPolicySection(Translations t, TsundokuTheme theme) {
    final i18n = t.settingsModal.apiTokens;
    final modes = i18n.policyModes;

    final options = <({
      String mode,
      String title,
      String desc,
      IconData icon,
    })>[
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
            Icon(LucideIcons.shield, size: 16, color: theme.accentBright),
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
            if (_isSavingPolicy)
              const SizedBox(
                width: 14,
                height: 14,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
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
              _PolicyOptionCard(
                key: ValueKey('auth-policy-${options[i].mode}'),
                title: options[i].title,
                description: options[i].desc,
                icon: options[i].icon,
                selected: _authRequirementMode == options[i].mode,
                enabled: !_isSavingPolicy,
                theme: theme,
                onTap: () => _handleSelectPolicy(options[i].mode, t),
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
        ? const Color(0xFF34D399)
        : (parts.isEmpty ? Colors.redAccent : const Color(0xFFA5B4FC));

    return _PermissionBadge(label: label, color: color);
  }

  Widget _buildEndpointsBadge(
    ApiTokenSummary token,
    Translations t,
    TsundokuTheme theme,
  ) {
    final i18n = t.settingsModal.apiTokens;
    final scopeLabels =
        token.endpointScopes.map((s) => _scopeLabel(s, t)).join(', ');

    final String label;
    final Color color;
    if (token.endpointRuleMode == 'allow_list') {
      label = i18n.badgeOnlyPrefix(scopes: scopeLabels);
      color = Colors.amber;
    } else if (token.endpointRuleMode == 'deny_list') {
      label = i18n.badgeExceptPrefix(scopes: scopeLabels);
      color = const Color(0xFFF87171);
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

    return TsundokuSmoothScrollView(
      padding: const EdgeInsets.all(24),
      child: Align(
        alignment: Alignment.topLeft,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 920),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header Row
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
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
                      ],
                    ),
                  ),
                  const SizedBox(width: 16),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      LinkContextArea(
                        url: ref.read(apiClientProvider).absoluteUrl('/api/docs'),
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: theme.textSecondary,
                            side: BorderSide(color: theme.borderSubtle),
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 10),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(8)),
                          ),
                          onPressed: () => platformService.openExternalUrl(
                            ref.read(apiClientProvider).absoluteUrl('/api/docs'),
                          ),
                          icon: const Icon(LucideIcons.externalLink, size: 13),
                          label: Text(
                            t.settingsModal.apiTokens.docsButton,
                            style: const TextStyle(
                                fontSize: 12, fontWeight: FontWeight.w600),
                          ),
                        ),
                      ),
                      if (_tokens.isNotEmpty)
                        ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: theme.accent,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(
                                horizontal: 14, vertical: 10),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(8)),
                          ),
                          onPressed: () => _showTokenFormDialog(t),
                          icon: const Icon(LucideIcons.plus, size: 14),
                          label: Text(
                            t.settingsModal.apiTokens.createButton,
                            style: const TextStyle(
                                fontSize: 12, fontWeight: FontWeight.w600),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 20),

              // Block 1: Auth Requirement Policy
              _buildAuthPolicySection(t, theme),

              const SizedBox(height: 20),
              const Divider(color: Color(0x14FFFFFF)),
              const SizedBox(height: 20),

              if (_isLoading)
                const Center(
                  child: Padding(
                    padding: EdgeInsets.all(40),
                    child: CircularProgressIndicator(),
                  ),
                )
              else if (_tokens.isEmpty) ...[
                // Empty State
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(40),
                  decoration: BoxDecoration(
                    color: Colors.white.withAlpha(5),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: Colors.white.withAlpha(20)),
                  ),
                  child: Column(
                    children: [
                      Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          color: theme.accent.withAlpha(25),
                          borderRadius: BorderRadius.circular(16),
                        ),
                        alignment: Alignment.center,
                        child: Icon(LucideIcons.keyRound,
                            size: 22, color: theme.accent),
                      ),
                      const SizedBox(height: 14),
                      Text(
                        t.settingsModal.apiTokens.emptyState,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: theme.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        t.settingsModal.apiTokens.description,
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 12, color: theme.textMuted),
                      ),
                      const SizedBox(height: 18),
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: theme.accent,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(
                              horizontal: 16, vertical: 10),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8)),
                        ),
                        onPressed: () => _showTokenFormDialog(t),
                        icon: const Icon(LucideIcons.plus, size: 14),
                        label: Text(
                          t.settingsModal.apiTokens.createButton,
                          style: const TextStyle(
                              fontSize: 12, fontWeight: FontWeight.w600),
                        ),
                      ),
                    ],
                  ),
                ),
              ] else ...[
                // Tokens List
                ListView.separated(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: _tokens.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (context, index) {
                    final token = _tokens[index];

                    return Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: theme.bgSurface,
                        borderRadius: BorderRadius.circular(12),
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
                                          horizontal: 8, vertical: 2),
                                      decoration: BoxDecoration(
                                        color: Colors.black.withAlpha(50),
                                        borderRadius: BorderRadius.circular(4),
                                        border: Border.all(
                                            color: Colors.white.withAlpha(15)),
                                      ),
                                      child: Text(
                                        '${token.tokenPrefix}••••••••',
                                        style: const TextStyle(
                                          fontFamily: 'monospace',
                                          fontSize: 11,
                                          color: Color(0xFFA5B4FC),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 6,
                                  children: [
                                    _buildOperationsBadge(token, t, theme),
                                    _buildEndpointsBadge(token, t, theme),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 4,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    Text(
                                      t.settingsModal.apiTokens.createdAtValue(
                                          date: _formatDate(token.createdAt)),
                                      style: TextStyle(
                                          fontSize: 11, color: theme.textMuted),
                                    ),
                                    Text('•',
                                        style: TextStyle(
                                            fontSize: 11,
                                            color: theme.textMuted)),
                                    Text(
                                      t.settingsModal.apiTokens.lastUsedValue(
                                          date: token.lastUsedAt != null
                                              ? _formatDate(token.lastUsedAt!)
                                              : t.settingsModal.apiTokens
                                                  .neverUsed),
                                      style: TextStyle(
                                          fontSize: 11,
                                          color: theme.textSecondary),
                                    ),
                                    if (token.expiresAt != null) ...[
                                      Text('•',
                                          style: TextStyle(
                                              fontSize: 11,
                                              color: theme.textMuted)),
                                      Text(
                                        t.settingsModal.apiTokens
                                            .expiresAtValue(
                                                date: _formatDate(
                                                    token.expiresAt!)),
                                        style: const TextStyle(
                                            fontSize: 11, color: Colors.amber),
                                      ),
                                    ],
                                  ],
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          IconButton(
                            key: ValueKey('edit-token-${token.id}'),
                            icon: Icon(LucideIcons.slidersHorizontal,
                                size: 16, color: theme.textSecondary),
                            tooltip: t.settingsModal.apiTokens.editButton,
                            onPressed: () =>
                                _showTokenFormDialog(t, existing: token),
                          ),
                          IconButton(
                            key: ValueKey('revoke-token-${token.id}'),
                            icon: const Icon(LucideIcons.trash2,
                                size: 16, color: Color(0xFFF87171)),
                            tooltip: t.settingsModal.apiTokens.revokeButton,
                            onPressed: () => _handleRevokeToken(token, t),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

enum _SelfLockoutAction { createAndBind, enableWithoutToken }

class _TokenFormDialog extends ConsumerStatefulWidget {
  final ApiTokenSummary? existing;
  final Translations t;
  final String Function(String scope) scopeLabelBuilder;
  final ValueChanged<Object> onError;

  const _TokenFormDialog({
    required this.existing,
    required this.t,
    required this.scopeLabelBuilder,
    required this.onError,
  });

  @override
  ConsumerState<_TokenFormDialog> createState() => _TokenFormDialogState();
}

class _TokenFormDialogState extends ConsumerState<_TokenFormDialog> {
  late final TextEditingController _nameController;
  late final TextEditingController _daysController;
  late bool _canRead;
  late bool _canWrite;
  late bool _canDelete;
  late String _endpointRuleMode;
  late final Set<String> _selectedScopes;
  bool _isSubmitting = false;
  bool _showScopeError = false;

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
    final needsScopes = _endpointRuleMode != 'all';
    if (needsScopes && _selectedScopes.isEmpty) {
      setState(() => _showScopeError = true);
      return;
    }

    setState(() => _isSubmitting = true);
    try {
      final api = ref.read(apiClientProvider);
      final scopesList = _endpointRuleMode == 'all'
          ? const <String>[]
          : kCanonicalApiScopes.where(_selectedScopes.contains).toList();
      if (_isEdit) {
        final updated = await api.updateApiToken(
          widget.existing!.id,
          name: _nameController.text.trim(),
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
        final days = int.tryParse(_daysController.text.trim());
        final created = await api.createApiToken(
          _nameController.text.trim(),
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
      if (mounted) setState(() => _isSubmitting = false);
      widget.onError(e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = TsundokuTheme.of(context);
    final i18n = widget.t.settingsModal.apiTokens;
    final isNameValid = _nameController.text.trim().isNotEmpty;
    final needsScopes = _endpointRuleMode != 'all';
    final hasValidScopes = !needsScopes || _selectedScopes.isNotEmpty;

    return Dialog(
      backgroundColor: const Color(0xFF151A26),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: Colors.white.withAlpha(20)),
      ),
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
                      color: theme.accent.withAlpha(30),
                      shape: BoxShape.circle,
                    ),
                    alignment: Alignment.center,
                    child: Icon(
                      _isEdit
                          ? LucideIcons.slidersHorizontal
                          : LucideIcons.keyRound,
                      size: 20,
                      color: theme.accent,
                    ),
                  ),
                  const SizedBox(width: 14),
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
                            fontSize: 11,
                            color: theme.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),

              RichText(
                text: TextSpan(
                  text: i18n.nameLabel,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: theme.textSecondary,
                  ),
                  children: const [
                    TextSpan(
                      text: ' *',
                      style: TextStyle(color: Colors.redAccent),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 6),
              TsundokuTextField(
                controller: _nameController,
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
                const SizedBox(height: 6),
                TsundokuTextField(
                  controller: _daysController,
                  keyboardType: TextInputType.number,
                  placeholder: i18n.expiresInDaysPlaceholder,
                ),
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
              const SizedBox(height: 6),
              _OperationCheckboxTile(
                label: i18n.opWrite,
                value: _canWrite,
                theme: theme,
                onChanged: (v) => setState(() => _canWrite = v),
              ),
              const SizedBox(height: 6),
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
                  fontSize: 12,
                  value: _endpointRuleMode,
                  options: [
                    SegmentedOption(value: 'all', label: i18n.ruleAll),
                    SegmentedOption(
                        value: 'allow_list', label: i18n.ruleAllowList),
                    SegmentedOption(
                        value: 'deny_list', label: i18n.ruleDenyList),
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
                        visualDensity: VisualDensity.compact,
                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 2),
                        selected: _selectedScopes.contains(scope),
                        label: Text(
                          '${widget.scopeLabelBuilder(scope)} ($scope)',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: _selectedScopes.contains(scope)
                                ? FontWeight.w600
                                : FontWeight.normal,
                            color: _selectedScopes.contains(scope)
                                ? Colors.white
                                : theme.textSecondary,
                          ),
                        ),
                        selectedColor: theme.accent,
                        backgroundColor: theme.bgSurface,
                        checkmarkColor: Colors.white,
                        side: BorderSide(
                          color: _selectedScopes.contains(scope)
                              ? theme.accent
                              : Colors.white.withAlpha(25),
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
                  const SizedBox(height: 6),
                  Text(
                    i18n.scopesValidationError,
                    style: const TextStyle(
                      fontSize: 11,
                      color: Colors.redAccent,
                    ),
                  ),
                ],
              ],

              const SizedBox(height: 20),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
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
                    style: ElevatedButton.styleFrom(
                      backgroundColor: theme.accent,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    onPressed: (!isNameValid || _isSubmitting) ? null : _submit,
                    icon: _isSubmitting
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : Icon(
                            _isEdit ? LucideIcons.check : LucideIcons.plus,
                            size: 14,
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
  }
}

class _TokenFormResult {
  final CreateApiTokenResponse? created;
  final ApiTokenSummary? updated;

  const _TokenFormResult.created(this.created) : updated = null;
  const _TokenFormResult.updated(this.updated) : created = null;
}

class _PolicyOptionCard extends StatelessWidget {
  final String title;
  final String description;
  final IconData icon;
  final bool selected;
  final bool enabled;
  final TsundokuTheme theme;
  final VoidCallback onTap;

  const _PolicyOptionCard({
    super.key,
    required this.title,
    required this.description,
    required this.icon,
    required this.selected,
    required this.enabled,
    required this.theme,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: enabled ? onTap : null,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: selected
              ? theme.accent.withAlpha(22)
              : Colors.white.withAlpha(4),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: selected
                ? theme.accent.withAlpha(140)
                : Colors.white.withAlpha(18),
          ),
        ),
        child: Row(
          children: [
            Icon(
              icon,
              size: 16,
              color: selected ? theme.accentBright : theme.textMuted,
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
                      color: theme.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    description,
                    style: TextStyle(
                      fontSize: 11,
                      height: 1.35,
                      color: theme.textMuted,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Icon(
              selected ? LucideIcons.circleCheck : LucideIcons.circle,
              size: 16,
              color: selected ? theme.accentBright : theme.textMuted,
            ),
          ],
        ),
      ),
    );
  }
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
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () => onChanged(!value),
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: theme.bgSurface,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: value
                ? theme.accent.withAlpha(90)
                : Colors.white.withAlpha(18),
          ),
        ),
        child: Row(
          children: [
            Checkbox(
              value: value,
              activeColor: theme.accent,
              onChanged: (v) => onChanged(v ?? false),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  color: theme.textPrimary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PermissionBadge extends StatelessWidget {
  final String label;
  final Color color;

  const _PermissionBadge({
    required this.label,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withAlpha(24),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withAlpha(75)),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
    );
  }
}
