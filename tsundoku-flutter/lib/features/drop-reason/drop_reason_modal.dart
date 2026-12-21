/// 1:1 port of `mediatracker-ui/src/features/drop-reason/DropReasonModal.svelte`.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import 'package:tsundoku_flutter/entities/media/model/drop_reasons.dart';
import 'package:tsundoku_flutter/features/drop-reason/drop_reason_prompt.dart';
import 'package:tsundoku_flutter/shared/api/api.dart';
import 'package:tsundoku_flutter/shared/i18n/index.dart';
import 'package:tsundoku_flutter/shared/types/enums.dart';
import 'package:tsundoku_flutter/shared/ui/modal.dart';
import 'package:tsundoku_flutter/shared/ui/text_field.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_tokens.dart';
import 'package:tsundoku_flutter/shared/ui/button.dart';

class DropReasonModal extends ConsumerStatefulWidget {
  final DropPromptTarget? target;
  final bool? isOpen;
  final VoidCallback? onClose;

  const DropReasonModal({super.key, this.target, this.isOpen, this.onClose});

  @override
  ConsumerState<DropReasonModal> createState() => DropReasonModalState();
}

class DropReasonModalState extends ConsumerState<DropReasonModal> {
  String? _selectedReason;
  late final TextEditingController _notesController;
  bool _saving = false;
  Object? _saveError;
  DropPromptTarget? _lastTarget;

  @override
  void initState() {
    super.initState();
    _notesController = TextEditingController();
    _initFromTarget(_effectiveTarget(ref.read(dropPromptStateProvider)));
  }

  @override
  void dispose() {
    _notesController.dispose();
    super.dispose();
  }

  DropPromptTarget? _effectiveTarget(DropPromptTarget? promptTarget) {
    return widget.target ?? promptTarget;
  }

  void _initFromTarget(DropPromptTarget? target) {
    if (target != null) {
      _lastTarget = target;
      _selectedReason = target.dropReason;
      _notesController.text = target.dropNotes ?? '';
      _saveError = null;
    }
  }

  void _close() {
    if (widget.onClose != null) {
      widget.onClose!();
    } else {
      ref.read(dropPromptStateProvider.notifier).close();
    }
  }

  void handleSkip() {
    if (_saving) return;
    _close();
  }

  void _toggleReason(String key) {
    setState(() {
      _selectedReason = _selectedReason == key ? null : key;
    });
  }

  bool _isCurrent(DropPromptTarget target) =>
      mounted &&
      identical(target, _effectiveTarget(ref.read(dropPromptStateProvider)));

  Future<void> _handleSave(DropPromptTarget target) async {
    if (_saving || !_isCurrent(target)) return;
    setState(() {
      _saving = true;
      _saveError = null;
    });

    try {
      final cleanNotes = _notesController.text.trim().isEmpty
          ? null
          : _notesController.text.trim();
      final api = ref.read(apiClientProvider);
      await api.updateStatusWithDropInfo(
        target.id,
        MediaStatus.dropped,
        cycleToken: target.cycleToken,
        dropReason: _selectedReason,
        dropNotes: cleanNotes,
      );
      if (!_isCurrent(target)) return;
      target.onSaved?.call(_selectedReason, cleanNotes);
      _close();
    } catch (e) {
      if (_isCurrent(target)) {
        setState(() {
          _saveError = e;
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _saving = false;
        });
      }
    }
  }

  Future<void> _handleDeleteReason(DropPromptTarget target) async {
    if (_saving || !_isCurrent(target)) return;
    setState(() {
      _saving = true;
      _saveError = null;
    });

    try {
      final api = ref.read(apiClientProvider);
      await api.updateStatusWithDropInfo(
        target.id,
        MediaStatus.dropped,
        cycleToken: target.cycleToken,
        dropReason: '',
        dropNotes: '',
      );
      if (!_isCurrent(target)) return;
      target.onSaved?.call(null, null);
      _close();
    } catch (e) {
      if (_isCurrent(target)) {
        setState(() {
          _saveError = e;
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _saving = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final promptTarget = ref.watch(dropPromptStateProvider);
    final target = _effectiveTarget(promptTarget);
    final isExplicitOpen = widget.isOpen;
    final isOpen = isExplicitOpen ?? (target != null);

    if (!isOpen || target == null) {
      _lastTarget = null;
      return TsundokuModal(
        isOpen: false,
        onClose: handleSkip,
        size: ModalSize.md,
        child: const SizedBox.shrink(),
      );
    }

    if (!identical(target, _lastTarget)) _initFromTarget(target);

    final t = ref.watch(tProvider);
    final options = getDropReasonsForMediaType(
      target.type,
      isAnime: target.isAnime,
    );

    final th = TsundokuTheme.of(context);
    final type = Theme.of(context).textTheme;
    return TsundokuModal(
      isOpen: true,
      onClose: handleSkip,
      closable: !_saving,
      size: ModalSize.md,
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(t.dropReason.modalTitle, style: type.titleLarge),
                ),
                IconButton(
                  tooltip: t.common.close,
                  icon: const Icon(LucideIcons.x),
                  onPressed: _saving ? null : handleSkip,
                ),
              ],
            ),
            Text(
              target.title,
              style: type.bodyMedium?.copyWith(color: th.textMuted),
            ),
            SizedBox(height: th.padding),
            Wrap(
              spacing: Workspace.related,
              runSpacing: Workspace.related,
              children: [
                for (final option in options)
                  ChoiceChip(
                    label: Text(option.label(t)),
                    selected: _selectedReason == option.key,
                    showCheckmark: true,
                    onSelected: _saving
                        ? null
                        : (_) => _toggleReason(option.key),
                  ),
              ],
            ),
            SizedBox(height: th.padding),
            TsundokuTextField(
              controller: _notesController,
              maxLength: 200,
              placeholder: t.dropReason.notesPlaceholder,
              onSubmitted: (_) => _handleSave(target),
            ),
            if (_saveError != null) ...[
              const SizedBox(height: Workspace.related),
              Semantics(
                liveRegion: true,
                child: Text(
                  errorMessage(_saveError!, t.locale),
                  style: type.bodyMedium?.copyWith(color: th.dangerText),
                ),
              ),
            ],
            SizedBox(height: th.padding),
            Wrap(
              alignment: WrapAlignment.end,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: Workspace.related,
              runSpacing: Workspace.related,
              children: [
                if (target.dropReason?.isNotEmpty == true)
                  TsundokuButton(
                    variant: ButtonVariant.danger,
                    disabled: _saving,
                    onPressed: () => _handleDeleteReason(target),
                    child: Text(t.dropReason.deleteReason),
                  ),
                TextButton(
                  onPressed: _saving ? null : handleSkip,
                  child: Text(t.dropReason.skip),
                ),
                TsundokuButton(
                  variant: ButtonVariant.primary,
                  loading: _saving,
                  onPressed: () => _handleSave(target),
                  child: Text(t.dropReason.save),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
