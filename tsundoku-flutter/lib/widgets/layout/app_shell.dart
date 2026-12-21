library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../features/lists/create_list_modal.dart';
import '../../features/lists/list_picker.dart';
import '../../shared/theme/tsundoku_tokens.dart';
import '../../shared/ui/context_menu_controller.dart';

const double kTsundokuLgBreakpoint = Workspace.desktop;

class AppShell extends ConsumerStatefulWidget {
  final Widget sidebar;
  final Widget header;
  final Widget body;
  final VoidCallback? onListsChanged;

  const AppShell({
    super.key,
    required this.sidebar,
    required this.header,
    required this.body,
    this.onListsChanged,
  });

  @override
  ConsumerState<AppShell> createState() => AppShellState();
}

class AppShellState extends ConsumerState<AppShell> {
  bool _isCreateListOpen = false;
  final _createListKey = GlobalKey<CreateListModalState>();
  final GlobalKey<ListPickerState> _listPickerKey =
      GlobalKey<ListPickerState>();

  bool closeCreateList() {
    if (!_isCreateListOpen) return false;
    _createListKey.currentState?.requestClose();
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final th = TsundokuTheme.of(context);
    final isDesktop = MediaQuery.sizeOf(context).width >= kTsundokuLgBreakpoint;
    final listPickerMediaId = ref.watch(activeListPickerMediaIdProvider);

    final mainArea = Container(
      color: th.bgCanvas, // bg-canvas
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            key: const Key('appshell-header'), // data-widget="header"
            constraints: const BoxConstraints(minHeight: 56),
            decoration: BoxDecoration(
              color: th.bgCanvas,
              border: Border(
                bottom: BorderSide(
                  color: th.borderSubtle,
                ),
              ),
            ),
            child: widget.header,
          ),
          Expanded(key: const Key('appshell-main'), child: widget.body),
        ],
      ),
    );

    final Widget shell;
    if (isDesktop) {
      shell = Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            key: const Key('appshell-sidebar'), // data-widget="sidebar"
            width: 240, // lg:w-60
            padding: const EdgeInsets.all(Workspace.field),
            decoration: BoxDecoration(
              color: th.roles.side,
              border: Border(
                right: BorderSide(
                  color: th.borderSubtle,
                ),
              ),
            ),
            child: widget.sidebar,
          ),
          Expanded(child: mainArea),
        ],
      );
    } else {
      shell = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: mainArea),
          Container(
            key: const Key('appshell-sidebar'), // data-widget="sidebar"
            constraints: const BoxConstraints(minHeight: Workspace.touch + 2 * Workspace.tight + Workspace.hairline),
            padding: const EdgeInsets.symmetric(horizontal: Workspace.related, vertical: Workspace.tight),
            decoration: BoxDecoration(
              color: th.roles.side,
              border: Border(
                top: BorderSide(color: th.borderSubtle),
              ),
            ),
            child: widget.sidebar,
          ),
        ],
      );
    }

    return Material(
      color: th.bgCanvas,
      child: Stack(
        children: [
          Positioned.fill(child: SafeArea(child: shell)),
          if (listPickerMediaId != null)
            ListPicker(
              key: _listPickerKey,
              mediaId: listPickerMediaId,
              isOpen: true,
              showTrigger: false,
              onClose: () => closeListPicker(ref),
              onChanged: widget.onListsChanged,
              onCreateList: () => setState(() => _isCreateListOpen = true),
            ),
          if (_isCreateListOpen)
            Positioned.fill(
              child: CreateListModal(
                key: _createListKey,
                isOpen: true,
                onClose: () => setState(() => _isCreateListOpen = false),
                onSaved: () {
                  setState(() => _isCreateListOpen = false);
                  _listPickerKey.currentState?.refreshLists();
                  widget.onListsChanged?.call();
                },
              ),
            ),
        ],
      ),
    );
  }
}
