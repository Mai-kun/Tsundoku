library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../features/lists/create_list_modal.dart';
import '../../features/lists/list_picker.dart';
import '../../shared/theme/tsundoku_tokens.dart';
import '../../shared/ui/context_menu.dart';
import '../../shared/ui/context_menu_controller.dart';
import '../../shared/ui/image_lightbox.dart';
import '../../shared/ui/tsundoku_scroll.dart';
import 'toast_container.dart';

const double kTsundokuLgBreakpoint = 1024;

class AppShell extends ConsumerStatefulWidget {
  final Widget sidebar;
  final Widget header;

  final Widget? child;

  final Widget? bodyOverride;

  final List<Widget>? slivers;

  /// Allows callers to control scrolling in the main content area.
  final ScrollController? mainScrollController;
  final bool noPadding;
  final bool includeGlobalOverlays;
  final VoidCallback? onListsChanged;

  const AppShell({
    super.key,
    required this.sidebar,
    required this.header,
    this.child,
    this.bodyOverride,
    this.slivers,
    this.mainScrollController,
    this.noPadding = false,
    this.includeGlobalOverlays = true,
    this.onListsChanged,
  });

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell> {
  bool _isCreateListOpen = false;
  final GlobalKey<ListPickerState> _listPickerKey =
      GlobalKey<ListPickerState>();
  SmoothScrollController? _fallbackScrollController;

  ScrollController get _effectiveMainScrollController =>
      widget.mainScrollController ??
      (_fallbackScrollController ??= createTsundokuScrollController());

  @override
  void dispose() {
    _fallbackScrollController?.dispose();
    super.dispose();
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
          // main#main-scroll: min-h-0 flex-1 overflow.
          Expanded(
            key: const Key('appshell-main'), // #main-scroll
            child:
                widget.bodyOverride ??
                (widget.slivers != null
                    ? CustomScrollView(
                        controller: _effectiveMainScrollController,
                        slivers: [
                          if (widget.noPadding)
                            ...?widget.slivers
                          else
                            SliverPadding(
                              padding: const EdgeInsets.all(24),
                              sliver: SliverMainAxisGroup(
                                slivers: widget.slivers!,
                              ),
                            ),
                        ],
                      )
                    : SingleChildScrollView(
                        controller: _effectiveMainScrollController,
                        // overflow-x-hidden + noPadding → h-full overflow-hidden p-0.
                        physics: widget.noPadding
                            ? const NeverScrollableScrollPhysics()
                            : null,
                        padding: EdgeInsets.zero,
                        child: ConstrainedBox(
                          constraints: BoxConstraints(
                            minHeight: widget.noPadding
                                ? (MediaQuery.sizeOf(context).height - 56)
                                : 0,
                          ),
                          child: widget.noPadding
                              ? SizedBox(
                                  height:
                                      MediaQuery.sizeOf(context).height - 56,
                                  child: widget.child,
                                )
                              : Padding(
                                  padding: const EdgeInsets.all(24), // p-6
                                  child: widget.child,
                                ),
                        ),
                      )),
          ),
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
          if (widget.includeGlobalOverlays) const ContextMenu(),
          if (widget.includeGlobalOverlays) const ImageLightbox(),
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
                isOpen: true,
                onClose: () => setState(() => _isCreateListOpen = false),
                onSaved: () {
                  setState(() => _isCreateListOpen = false);
                  _listPickerKey.currentState?.refreshLists();
                  widget.onListsChanged?.call();
                },
              ),
            ),
          if (widget.includeGlobalOverlays) const ToastContainer(),
        ],
      ),
    );
  }
}
