/// The caller owns the list of alternate titles. Users can paste multiple titles or edit and remove them individually.
library;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import 'package:tsundoku_flutter/features/edit-media/module_card.dart';
import 'package:tsundoku_flutter/shared/i18n/index.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_tokens.dart';
import 'package:tsundoku_flutter/shared/ui/text_field.dart';

class AltTitlesModule extends ConsumerStatefulWidget {
  final bool flat;
  final bool showLabel;
  final List<String> altTitles;

  final ValueChanged<List<String>>? onChange;

  const AltTitlesModule({
    super.key,
    this.flat = false,
    this.showLabel = true,
    required this.altTitles,
    required this.onChange,
  });

  @override
  ConsumerState<AltTitlesModule> createState() => _AltTitlesModuleState();
}

class _AltTitlesModuleState extends ConsumerState<AltTitlesModule> {
  final TextEditingController _quickController = TextEditingController();
  int? _editingIndex;
  final TextEditingController _editingController = TextEditingController();

  void _commit(List<String> next) => widget.onChange?.call(next);

  /// Split on slashes, commas, and newlines; ignore case-insensitive duplicates.
  void _commitQuickInput() {
    final parts = _quickController.text
        .split(RegExp(r'[/,,\n]'))
        .map((value) => value.trim())
        .where((value) => value.isNotEmpty)
        .toList();
    if (parts.isEmpty) return;
    final existing = widget.altTitles
        .map((value) => value.toLowerCase())
        .toSet();
    final fresh = parts
        .where((value) => !existing.contains(value.toLowerCase()))
        .toList();
    if (fresh.isNotEmpty) _commit([...widget.altTitles, ...fresh]);
    _quickController.clear();
    setState(() {});
  }

  void _removeTitle(int index) {
    _commit(List<String>.from(widget.altTitles)..removeAt(index));
    if (_editingIndex == index) {
      setState(() {
        _editingIndex = null;
        _editingController.clear();
      });
    }
  }

  void _startEditing(int index) {
    setState(() {
      _editingIndex = index;
      _editingController.text = widget.altTitles[index];
    });
  }

  void _commitEditing() {
    if (_editingIndex == null) return;
    final trimmed = _editingController.text.trim();
    if (trimmed.isNotEmpty && trimmed != widget.altTitles[_editingIndex!]) {
      final next = List<String>.from(widget.altTitles);
      next[_editingIndex!] = trimmed;
      _commit(next);
    }
    setState(() {
      _editingIndex = null;
      _editingController.clear();
    });
  }

  void _cancelEditing() {
    setState(() {
      _editingIndex = null;
      _editingController.clear();
    });
  }

  @override
  void dispose() {
    _quickController.dispose();
    _editingController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(tProvider);
    final th = TsundokuTheme.of(context);

    return ModuleCard(
      flat: widget.flat,
      showLabel: widget.showLabel,
      title: t.createModal.modules.altTitles,
      count: widget.altTitles.length,
      icon: const Icon(LucideIcons.tag, size: Workspace.iconSmall),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: th.gap,
        children: [
          Row(
            spacing: Workspace.related,
            children: [
              Expanded(
                child: TsundokuTextField(
                  controller: _quickController,
                  placeholder:
                      t.createModal.altTitlesModule.quickAddPlaceholder,
                  onSubmitted: (_) => _commitQuickInput(),
                  onChanged: (_) => setState(() {}),
                ),
              ),
              IconButton(
                tooltip: t.createModal.altTitlesModule.add,
                onPressed: _quickController.text.trim().isEmpty
                    ? null
                    : _commitQuickInput,
                icon: const Icon(LucideIcons.plus),
              ),
            ],
          ),
          if (widget.altTitles.isEmpty)
            Text(
              t.createModal.altTitlesModule.empty,
              style: Theme.of(context).textTheme.bodyMedium
                  ?.copyWith(color: th.textMuted),
            ),
          for (var index = 0; index < widget.altTitles.length; index++)
            if (_editingIndex == index)
              Focus(
                onFocusChange: (focused) {
                  if (!focused) _commitEditing();
                },
                onKeyEvent: (node, event) {
                  if (event is KeyDownEvent &&
                      event.logicalKey == LogicalKeyboardKey.escape) {
                    _cancelEditing();
                    return KeyEventResult.handled;
                  }
                  return KeyEventResult.ignored;
                },
                child: Row(
                  spacing: Workspace.related,
                  children: [
                    Expanded(
                      child: Semantics(
                        label: t.createModal.fields.altTitles,
                        child: TsundokuTextField(
                          controller: _editingController,
                          autofocus: true,
                          onSubmitted: (_) => _commitEditing(),
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: t.createModal.altTitlesModule.cancel,
                      icon: const Icon(LucideIcons.x),
                      onPressed: _cancelEditing,
                    ),
                  ],
                ),
              )
            else
              Row(
                spacing: Workspace.related,
                children: [
                  Expanded(child: Text(widget.altTitles[index])),
                  IconButton(
                    tooltip: t.detailModal.edit,
                    icon: const Icon(LucideIcons.pencil),
                    onPressed: () => _startEditing(index),
                  ),
                  IconButton(
                    tooltip: t.createModal.altTitlesModule.remove,
                    icon: Icon(LucideIcons.trash2, color: th.dangerText),
                    onPressed: () => _removeTitle(index),
                  ),
                ],
              ),
        ],
      ),
    );
  }
}
