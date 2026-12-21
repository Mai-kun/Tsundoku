library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../shared/i18n/index.dart';
import '../../shared/theme/tsundoku_tokens.dart';
import '../../shared/ui/button.dart';
import '../../shared/ui/modal.dart';
import '../../shared/utils/app_exit.dart';
import '../../shared/utils/ui_settings.dart';

enum _CloseChoice { tray, exit }

class CloseAppModal extends ConsumerStatefulWidget {
  final VoidCallback onClose;

  /// The caller handles whether the app exits or minimizes to the tray.
  final AppExit? appExit;
  final Future<void> Function() closeWindow;
  final Future<void> Function()? beforeExit;
  final void Function({required String title, required String description})
  showToast;

  /// True when opened explicitly via the Header power button `[⏻]`:
  /// hides "Remember my choice", shows a hint banner, and performs the
  /// selected action one-time without overwriting the saved `[✕]` preference.
  final bool forcePrompt;

  const CloseAppModal({
    super.key,
    required this.onClose,
    required this.closeWindow,
    required this.showToast,
    this.beforeExit,
    this.appExit,
    this.forcePrompt = false,
  });

  @override
  ConsumerState<CloseAppModal> createState() => _CloseAppModalState();
}

class _CloseAppModalState extends ConsumerState<CloseAppModal> {
  _CloseChoice _choice = _CloseChoice.tray; // choice = $state("tray")
  bool _rememberChoice = false;
  bool _isApplying = false;

  Future<void> _apply() async {
    setState(() => _isApplying = true);
    try {
      await widget.beforeExit?.call();
      if (!mounted) return;
      if (!widget.forcePrompt && _rememberChoice) {
        final pref = _choice == _CloseChoice.exit
            ? OnCloseActionPref.exit
            : OnCloseActionPref.tray;
        final settings = ref.read(uiSettingsProvider.notifier);
        final saved = await settings.confirmCloseAction(
          pref,
          localServer: widget.appExit != null,
        );
        if (!mounted || !saved) return;
      }
      if (_choice == _CloseChoice.exit) {
        await widget.appExit?.exitApp(
          closeWindow: widget.closeWindow,
          showStoppedScreen: (_) {},
        );
        return;
      }
      widget.appExit?.closeToTray(
        closeWindow: widget.closeWindow,
        showToast: widget.showToast,
      );
      widget.onClose();
    } finally {
      if (mounted) setState(() => _isApplying = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(tProvider);
    final th = TsundokuTheme.of(context);

    final labels = t.closeAppModal;
    final type = Theme.of(context).textTheme;
    return TsundokuModal(
      isOpen: true,
      closable: !_isApplying,
      onClose: widget.onClose,
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: Text(labels.title, style: type.titleLarge),
            ),
            SizedBox(height: th.gap),
            RadioGroup<_CloseChoice>(
              groupValue: _choice,
              onChanged: (value) {
                if (value != null && !_isApplying) {
                  setState(() => _choice = value);
                }
              },
              child: Column(
                children: [
                  for (final (choice, title, description) in [
                    (
                      _CloseChoice.tray,
                      labels.backgroundTitle,
                      labels.backgroundDescription,
                    ),
                    (
                      _CloseChoice.exit,
                      labels.exitTitle,
                      labels.exitDescription,
                    ),
                  ])
                    RadioListTile<_CloseChoice>(
                      value: choice,
                      enabled: !_isApplying,
                      contentPadding: EdgeInsets.zero,
                      title: Text(title, style: type.titleMedium),
                      subtitle: Text(
                        description,
                        style: type.bodyMedium?.copyWith(color: th.textMuted),
                      ),
                    ),
                ],
              ),
            ),
            if (widget.forcePrompt)
              Padding(
                padding: const EdgeInsets.symmetric(
                  vertical: Workspace.related,
                ),
                child: Text(
                  labels.forcePromptHint,
                  style: type.bodyMedium?.copyWith(color: th.textSecondary),
                ),
              )
            else
              CheckboxListTile(
                value: _rememberChoice,
                controlAffinity: ListTileControlAffinity.leading,
                contentPadding: EdgeInsets.zero,
                title: Text(labels.rememberChoice),
                onChanged: _isApplying
                    ? null
                    : (value) =>
                          setState(() => _rememberChoice = value ?? false),
              ),
            const SizedBox(height: Workspace.inset),
            Wrap(
              alignment: WrapAlignment.end,
              spacing: Workspace.related,
              runSpacing: Workspace.related,
              children: [
                TsundokuButton(
                  onPressed: widget.onClose,
                  disabled: _isApplying,
                  child: Text(labels.cancel),
                ),
                TsundokuButton(
                  variant: ButtonVariant.primary,
                  onPressed: _apply,
                  loading: _isApplying,
                  child: Text(labels.apply),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
