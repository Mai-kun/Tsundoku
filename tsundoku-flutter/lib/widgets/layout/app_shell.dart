library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../features/lists/create_list_modal.dart';
import '../../features/lists/list_picker.dart';
import '../../shared/theme/tsundoku_tokens.dart';
import '../../shared/ui/context_menu_controller.dart';

const double kTsundokuLgBreakpoint = 1024;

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
          // header: bg-surface h-14 border-b border-white/[0.07] z-20.
          Container(
            key: const Key('appshell-header'), // data-widget="header"
            height: 56, // h-14
            decoration: BoxDecoration(
              color: th.bgSurface, // bg-surface
              border: Border(
                bottom: BorderSide(
                  color: Colors.white.withAlpha(18),
                ), // white/[0.07]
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
          // aside: lg:w-60 lg:border-r lg:px-3 lg:py-5.
          Container(
            key: const Key('appshell-sidebar'), // data-widget="sidebar"
            width: 240, // lg:w-60
            padding: const EdgeInsets.fromLTRB(12, 20, 12, 12),
            decoration: BoxDecoration(
              color: th.bgSurface, // bg-surface
              border: Border(
                right: BorderSide(
                  color: Colors.white.withAlpha(18),
                ), // border-r white/[0.07]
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
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
            decoration: BoxDecoration(
              color: th.bgSurface,
              border: Border(
                top: BorderSide(color: Colors.white.withAlpha(18)),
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
          Positioned.fill(child: shell),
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
