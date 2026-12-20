/// 1:1 port of `mediatracker-ui/src/features/lists/CreateListModal.svelte`.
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
  '#473bb8',
  '#4a72b8',
  '#3f8f6b',
  '#c08a3e',
  '#b85a86',
  '#3d8fa3',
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

  Color _parseHex(String hex) {
    try {
      return Color(int.parse(hex.replaceAll('#', '0xFF')));
    } catch (_) {
      return const Color(0xFF473BB8);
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
    final accentColor = TsundokuTheme.of(context).accent;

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
            // 1. Header
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
              decoration: const BoxDecoration(
                color: Color(0xFF151A26),
                border: Border(bottom: BorderSide(color: Color(0x14FFFFFF))),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              widget.list != null
                                  ? t.views.listEdit
                                  : t.views.listCreate,
                              style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                                color: Colors.white,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              t.views.listModalHint,
                              style: const TextStyle(
                                fontSize: 12,
                                color: Color(0xFF94A3B8),
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        padding: const EdgeInsets.all(4),
                        constraints: const BoxConstraints(),
                        icon: const Icon(
                          LucideIcons.x,
                          size: 18,
                          color: Color(0xFF94A3B8),
                        ),
                        onPressed: _busy ? null : widget.onClose,
                      ),
                    ],
                  ),
                  if (widget.list == null) ...[
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: _buildTypeButton(
                            icon: LucideIcons.folder,
                            label: t.views.listTypeManual,
                            active: _listType == 'manual',
                            activeColor: accentColor,
                            onTap: () {
                              setState(() {
                                _listType = 'manual';
                                _validInput = true;
                                _unreadableRules = false;
                                _smartQuery = const SmartListQuery();
                              });
                            },
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _buildTypeButton(
                            icon: LucideIcons.zap,
                            label: t.views.listTypeSmart,
                            active: _listType == 'smart',
                            activeColor: const Color(0xFFA78BFA), // violet-400
                            onTap: () {
                              setState(() => _listType = 'smart');
                            },
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),

            // 2. Body
            Flexible(
              child: TsundokuSmoothScrollView(
                padding: const EdgeInsets.all(24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Name
                    Text(
                      t.views.listName,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 6),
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
                    Text(
                      t.views.listDescription,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 6),
                    TsundokuTextField(
                      controller: _descriptionController,
                      maxLength: 500,
                      multiline: true,
                      minLines: 3,
                      maxLines: 4,
                      placeholder: t.views.listDescriptionPlaceholder,
                    ),
                    const SizedBox(height: 16),

                    // Color
                    Text(
                      t.views.listColor,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 12,
                      runSpacing: 8,
                      children: kCustomListColors.map((colorHex) {
                        final isSelected = _color == colorHex;
                        final parsed = _parseHex(colorHex);
                        return InkWell(
                          borderRadius: BorderRadius.circular(16),
                          onTap: () => setState(() => _color = colorHex),
                          child: Container(
                            width: 32,
                            height: 32,
                            decoration: BoxDecoration(
                              color: parsed,
                              shape: BoxShape.circle,
                              border: isSelected
                                  ? Border.all(color: Colors.white, width: 2)
                                  : null,
                              boxShadow: isSelected
                                  ? const [
                                      BoxShadow(
                                        color: Colors.black45,
                                        blurRadius: 4,
                                        spreadRadius: 1,
                                      ),
                                    ]
                                  : null,
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 16),

                    // Icon
                    Text(
                      t.views.listIcon,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: kCustomListIcons.map((entry) {
                        final isSelected = _icon == entry.key;
                        return InkWell(
                          borderRadius: BorderRadius.circular(8),
                          onTap: () => setState(() => _icon = entry.key),
                          child: Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              color: isSelected
                                  ? accentColor.withValues(alpha: 0.15)
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: isSelected
                                    ? accentColor
                                    : const Color(0x1AFFFFFF),
                              ),
                            ),
                            child: Center(
                              child: Icon(
                                entry.icon,
                                size: 18,
                                color: isSelected
                                    ? accentColor
                                    : const Color(0xFF94A3B8),
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 20),

                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 160),
                      switchInCurve: Curves.easeOutCubic,
                      switchOutCurve: Curves.easeInCubic,
                      child: _listType == 'smart'
                          ? Column(
                              key: const ValueKey('smart-builder-open'),
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                const Divider(color: Colors.white10, height: 1),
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
                      duration: const Duration(milliseconds: 160),
                      switchInCurve: Curves.easeOutCubic,
                      switchOutCurve: Curves.easeInCubic,
                      child: _error != null
                          ? Padding(
                              key: ValueKey(_error),
                              padding: const EdgeInsets.only(bottom: 12),
                              child: Text(
                                _error!,
                                style: const TextStyle(
                                  fontSize: 13,
                                  color: Color(0xFFFDA4AF),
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

            // 3. Footer
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
              decoration: const BoxDecoration(
                color: Color(0xE612151C),
                border: Border(top: BorderSide(color: Color(0x14FFFFFF))),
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
                        child: Text(
                          t.views.listModal.cancel,
                          style: const TextStyle(
                            fontSize: 13,
                            color: Color(0xFF94A3B8),
                          ),
                        ),
                      ),
                      ElevatedButton(
                        onPressed:
                            _nameController.text.trim().isEmpty ||
                                _busy ||
                                _invalidRules
                            ? null
                            : _save,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: accentColor,
                          foregroundColor: Colors.white,
                          disabledBackgroundColor: accentColor.withValues(
                            alpha: 0.4,
                          ),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 10,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                        child: Text(
                          _busy
                              ? t.views.listModal.saving
                              : widget.list != null
                              ? t.views.listModal.save
                              : t.views.listCreate,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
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

  Widget _buildTypeButton({
    required IconData icon,
    required String label,
    required bool active,
    required Color activeColor,
    required VoidCallback onTap,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8),
        decoration: BoxDecoration(
          color: active
              ? activeColor.withValues(alpha: 0.15)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: active ? activeColor : const Color(0x1AFFFFFF),
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 15,
              color: active ? activeColor : const Color(0xFF94A3B8),
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: active ? activeColor : const Color(0xFF94A3B8),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
