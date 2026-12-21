library;

import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import 'package:tsundoku_flutter/features/lists/smart_list_builder.dart';
import 'package:tsundoku_flutter/features/lists/smart_list_preview.dart';
import 'package:tsundoku_flutter/shared/api/api.dart';
import 'package:tsundoku_flutter/shared/api/server_session.dart';
import 'package:tsundoku_flutter/shared/i18n/index.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_tokens.dart';
import 'package:tsundoku_flutter/shared/types/dtos.dart';
import 'package:tsundoku_flutter/shared/ui/modal.dart';
import 'package:tsundoku_flutter/shared/ui/text_field.dart';
import 'package:tsundoku_flutter/shared/ui/tsundoku_scroll.dart';

const List<String> kCustomListColors = <String>[
  '#087f88',
  '#4a72b8',
  '#3f8f6b',
  '#c08a3e',
  '#b85a86',
  '#3d8fa3',
  '#473bb8',
];

const List<({String key, IconData icon})> kCustomListIcons =
    <({String key, IconData icon})>[
      (key: 'list', icon: LucideIcons.list),
      (key: 'bookmark', icon: LucideIcons.bookmark),
      (key: 'heart', icon: LucideIcons.heart),
      (key: 'star', icon: LucideIcons.star),
      (key: 'sparkles', icon: LucideIcons.sparkles),
      (key: 'flame', icon: LucideIcons.flame),
    ];

/// List colors are saved metadata. Resolve malformed input for display only.
Color customListColor(String? hex) {
  final raw = hex?.replaceFirst(RegExp(r'^#'), '') ?? '';
  final value = RegExp(r'^[0-9a-fA-F]{6}$').hasMatch(raw)
      ? int.parse(raw, radix: 16)
      : int.parse(kCustomListColors.first.substring(1), radix: 16);
  return Color(0xFF000000 | value);
}

/// Choose the higher contrast foreground for an arbitrary saved swatch.
Color customListForeground(Color color) =>
    color.computeLuminance() > 0.179 ? Colors.black : Colors.white;

class CreateListModal extends ConsumerStatefulWidget {
  final bool isOpen;
  final CustomListSummary? list;
  final VoidCallback onClose;
  final VoidCallback onSaved;

  const CreateListModal({
    super.key,
    required this.isOpen,
    this.list,
    required this.onClose,
    required this.onSaved,
  });

  @override
  ConsumerState<CreateListModal> createState() => CreateListModalState();
}

class CreateListModalState extends ConsumerState<CreateListModal>
    with ServerDataState<CreateListModal> {
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _descriptionController = TextEditingController();
  String _color = kCustomListColors[0];
  String _icon = 'list';
  bool _busy = false;
  void requestClose() {
    if (!_busy) widget.onClose();
  }

  String? _error;
  String _listType = 'manual'; // 'manual' | 'smart'
  SmartListQuery _smartQuery = const SmartListQuery();
  bool _validInput = true;
  bool _unreadableRules = false;
  int _generation = 0;

  bool get _invalidRules =>
      _listType == 'smart' &&
      (_unreadableRules || !_validInput || !validSmartRules(_smartQuery));

  @override
  void initState() {
    super.initState();
    if (widget.isOpen) {
      _initFields();
    }
  }

  @override
  void didUpdateWidget(covariant CreateListModal oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isOpen &&
        (!oldWidget.isOpen || widget.list?.id != oldWidget.list?.id)) {
      _initFields();
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  void _initFields() {
    final list = widget.list;
    _nameController.text = list?.name ?? '';
    _descriptionController.text = list?.description ?? '';
    _color = list?.color ?? kCustomListColors[0];
    _icon = list?.icon ?? 'list';
    _error = null;

    _generation++;
    _busy = false;
    _validInput = true;
    _unreadableRules = false;
    _smartQuery = const SmartListQuery();
    _listType = 'manual';
    if (list?.isSmart == true || list?.smartQueryJson != null) {
      _listType = 'smart';
      try {
        _smartQuery = readSmartRules(list!.smartQueryJson!);
      } catch (_) {
        _unreadableRules = true;
      }
    }
  }

  Future<void> _save() async {
    final name = _nameController.text.trim();
    if (name.isEmpty || _busy || _invalidRules || !isCurrentServerData) return;
    final generation = _generation;
    bool active() =>
        isCurrentServerData && widget.isOpen && generation == _generation;

    setState(() {
      _busy = true;
      _error = null;
    });

    final payload = CreateListPayload(
      name: name,
      description: _descriptionController.text.trim().isEmpty
          ? null
          : _descriptionController.text.trim(),
      icon: _icon,
      color: _color,
      smartQueryJson: _listType == 'smart'
          ? jsonEncode(_smartQuery.toJson())
          : null,
    );

    try {
      final api = ref.read(apiClientProvider);
      if (widget.list != null) {
        await api.updateList(widget.list!.id, payload);
      } else {
        await api.createList(payload);
      }
      if (!active()) return;
      widget.onSaved();
      widget.onClose();
    } catch (caught) {
      if (active()) {
        setState(() {
          _error = errorMessage(caught, ref.read(i18nProvider));
        });
      }
    } finally {
      if (active()) {
        setState(() => _busy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(serverDataRevisionProvider);
    if (!widget.isOpen || !isCurrentServerData) {
      return TsundokuModal(
        isOpen: false,
        onClose: widget.onClose,
        size: ModalSize.lg,
        child: const SizedBox.shrink(),
      );
    }

    final t = ref.watch(tProvider);
    final theme = TsundokuTheme.of(context);
    final type = Theme.of(context).textTheme;
    final motion =
        theme.reducedMotion || MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : Workspace.settle;

    return TsundokuModal(
      isOpen: true,
      closable: !_busy,
      onClose: widget.onClose,
      size: ModalSize.lg,
      contentPadding: EdgeInsets.zero,
      child: Container(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.85,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Flexible(
              child: TsundokuSmoothScrollView(
                padding: EdgeInsets.all(theme.padding),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            widget.list != null
                                ? t.views.listEdit
                                : t.views.listCreate,
                            style: type.titleLarge,
                          ),
                        ),
                        IconButton(
                          tooltip: t.common.close,
                          icon: const Icon(LucideIcons.x),
                          onPressed: _busy ? null : widget.onClose,
                        ),
                      ],
                    ),
                    Text(
                      t.views.listModalHint,
                      style: type.bodySmall?.copyWith(color: theme.textMuted),
                    ),
                    if (widget.list == null) ...[
                      const SizedBox(height: Workspace.field),
                      Wrap(
                        spacing: Workspace.related,
                        runSpacing: Workspace.related,
                        children: [
                          ChoiceChip(
                            label: Text(t.views.listTypeManual),
                            selected: _listType == 'manual',
                            onSelected: (_) {
                              setState(() {
                                _listType = 'manual';
                                _validInput = true;
                                _unreadableRules = false;
                                _smartQuery = const SmartListQuery();
                              });
                            },
                          ),
                          ChoiceChip(
                            label: Text(t.views.listTypeSmart),
                            selected: _listType == 'smart',
                            onSelected: (_) =>
                                setState(() => _listType = 'smart'),
                          ),
                        ],
                      ),
                    ],
                    const SizedBox(height: Workspace.inset),
                    // Name
                    Text(t.views.listName, style: type.labelLarge),
                    const SizedBox(height: Workspace.related),
                    TsundokuTextField(
                      controller: _nameController,
                      autofocus: true,
                      maxLength: 100,
                      placeholder: t.views.listNamePlaceholder,
                      onChanged: (_) => setState(() {}),
                      onSubmitted: (_) {
                        if (!_busy && _nameController.text.trim().isNotEmpty) {
                          _save();
                        }
                      },
                    ),
                    const SizedBox(height: 16),

                    // Description
                    Text(t.views.listDescription, style: type.labelLarge),
                    const SizedBox(height: Workspace.related),
                    TsundokuTextField(
                      controller: _descriptionController,
                      maxLength: 500,
                      multiline: true,
                      minLines: 3,
                      maxLines: 4,
                      placeholder: t.views.listDescriptionPlaceholder,
                    ),
                    const SizedBox(height: 16),

                    Text(t.views.listColor, style: type.labelLarge),
                    const SizedBox(height: Workspace.related),
                    Wrap(
                      spacing: Workspace.related,
                      runSpacing: Workspace.related,
                      children: [
                        for (final hex in kCustomListColors)
                          IconButton(
                            key: ValueKey(hex),
                            tooltip: '${t.views.listColor} $hex',
                            isSelected: _color.toLowerCase() == hex,
                            onPressed: () => setState(() => _color = hex),
                            icon: CircleAvatar(
                              radius: Workspace.field,
                              backgroundColor: customListColor(hex),
                              child: _color.toLowerCase() == hex
                                  ? Icon(
                                      LucideIcons.check,
                                      size: Workspace.iconSmall,
                                      color: customListForeground(
                                        customListColor(hex),
                                      ),
                                    )
                                  : null,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: Workspace.inset),
                    Text(t.views.listIcon, style: type.labelLarge),
                    const SizedBox(height: Workspace.related),
                    Wrap(
                      spacing: Workspace.related,
                      runSpacing: Workspace.related,
                      children: [
                        for (final (index, option) in kCustomListIcons.indexed)
                          IconButton.filledTonal(
                            tooltip: '${t.views.listIcon} ${index + 1}',
                            isSelected: _icon == option.key,
                            icon: Icon(option.icon),
                            onPressed: () => setState(() => _icon = option.key),
                          ),
                      ],
                    ),
                    const SizedBox(height: Workspace.inset),
                    AnimatedSwitcher(
                      duration: motion,
                      switchInCurve: Curves.easeOutCubic,
                      switchOutCurve: Curves.easeInCubic,
                      child: _listType == 'smart'
                          ? Column(
                              key: const ValueKey('smart-builder-open'),
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                const Divider(height: Workspace.hairline),
                                const SizedBox(height: 16),
                                SmartListBuilder(
                                  key: ValueKey(_generation),
                                  query: _smartQuery,
                                  onValidityChanged: (valid) =>
                                      _validInput = valid,
                                  onQueryChange: (query) => setState(() {
                                    _smartQuery = query;
                                    _unreadableRules = false;
                                  }),
                                ),
                                const SizedBox(height: 16),
                              ],
                            )
                          : const SizedBox.shrink(
                              key: ValueKey('smart-builder-closed'),
                            ),
                    ),

                    AnimatedSwitcher(
                      duration: motion,
                      switchInCurve: Curves.easeOutCubic,
                      switchOutCurve: Curves.easeInCubic,
                      child: _error != null
                          ? Padding(
                              key: ValueKey(_error),
                              padding: const EdgeInsets.only(bottom: 12),
                              child: Text(
                                _error!,
                                style: type.bodySmall?.copyWith(
                                  color: theme.dangerText,
                                ),
                              ),
                            )
                          : const SizedBox.shrink(
                              key: ValueKey('no-list-error'),
                            ),
                    ),
                  ],
                ),
              ),
            ),

            Container(
              padding: EdgeInsets.all(theme.padding),
              decoration: BoxDecoration(
                border: Border(top: BorderSide(color: theme.borderSubtle)),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_listType == 'smart')
                    Semantics(
                      liveRegion: true,
                      child: _invalidRules
                          ? Text(
                              _unreadableRules
                                  ? t.smartFlow.unreadable
                                  : t.smartFlow.invalid,
                              style: TextStyle(
                                color: TsundokuTheme.of(context).warning,
                              ),
                            )
                          : SmartListPreview(
                              key: ValueKey((_generation, _smartQuery)),
                              query: _smartQuery,
                            ),
                    ),
                  Wrap(
                    alignment: WrapAlignment.end,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    children: [
                      TextButton(
                        onPressed: _busy ? null : widget.onClose,
                        child: Text(t.views.listModal.cancel),
                      ),
                      FilledButton(
                        onPressed:
                            _nameController.text.trim().isEmpty ||
                                _busy ||
                                _invalidRules
                            ? null
                            : _save,
                        child: Text(
                          _busy
                              ? t.views.listModal.saving
                              : widget.list != null
                              ? t.views.listModal.save
                              : t.views.listCreate,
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
    );
  }
}
