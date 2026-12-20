/// Shared modal with an opaque panel, dim overlay, and size-specific
/// animations. Dismiss on backdrop press only when the gesture stays on the
/// backdrop.
library;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/tsundoku_theme.dart';
import 'tsundoku_scroll.dart';

enum ModalSize { md, lg, xl, search, jobs }

/// Supported modal sizes.
class ModalGeometry {
  final double? width;
  final double? maxWidth;
  final double? height;
  final double? maxHeight;
  final bool stretchColumn;

  const ModalGeometry({
    this.width,
    this.maxWidth,
    this.height,
    this.maxHeight,
    this.stretchColumn = false,
  });

  static ModalGeometry of(
    ModalSize size,
    double viewportWidth,
    double viewportHeight,
  ) {
    switch (size) {
      case ModalSize.jobs:
        return ModalGeometry(
          width: viewportWidth * 0.92, // w-[92vw]
          maxWidth: 1600,
          height: viewportHeight * 0.88, // h-[88vh]
          maxHeight: viewportHeight * 0.88,
          stretchColumn: true,
        );
      case ModalSize.search:
        return ModalGeometry(
          maxWidth: (viewportWidth * 0.80).clamp(0, 1040).toDouble(),
          maxHeight: (viewportHeight * 0.86).clamp(0, 780).toDouble(),
          stretchColumn: true,
        );
      case ModalSize.xl:
        return ModalGeometry(
          width: viewportWidth * 0.90, // w-[90vw]
          maxWidth: 1280, // max-w-7xl
          height: viewportHeight * 0.86,
          maxHeight: viewportHeight * 0.90,
          stretchColumn: true,
        );
      case ModalSize.lg:
        return ModalGeometry(maxWidth: 1024); // max-w-5xl
      case ModalSize.md:
        return ModalGeometry(maxWidth: 672); // max-w-2xl
    }
  }
}

/// Tracks page dialogs in opening order, including OverlayPortal children.
/// The shell dispatches Back once, after handling its own higher layers.
class PageModalHost extends StatefulWidget {
  final Widget child;

  const PageModalHost({super.key, required this.child});

  @override
  State<PageModalHost> createState() => PageModalHostState();
}

class PageModalHostState extends State<PageModalHost> {
  final _open = <_TsundokuModalState>[];

  bool get hasOpenModal => _open.isNotEmpty;

  bool handleBack() {
    if (_open.isEmpty) return false;
    _open.last._handleEscape();
    return true;
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Shows an overlay above the navigator. Backdrop dismissal requires the
/// press and release to occur on the backdrop.
class TsundokuModal extends StatefulWidget {
  final bool isOpen;
  final VoidCallback onClose;
  final VoidCallback? onEscape;
  final ModalSize size;
  final bool closable;
  final Widget child;
  final EdgeInsetsGeometry? contentPadding;

  /// Records whether the pointer started on the backdrop.
  final void Function(bool pressedOnBackdrop)? onBackdropPressChanged;

  const TsundokuModal({
    super.key,
    required this.isOpen,
    required this.onClose,
    this.onEscape,
    this.size = ModalSize.md,
    this.closable = true,
    this.contentPadding,
    required this.child,
    this.onBackdropPressChanged,
  });

  @override
  State<TsundokuModal> createState() => _TsundokuModalState();
}

class _TsundokuModalState extends State<TsundokuModal>
    with SingleTickerProviderStateMixin {
  late final AnimationController _animController;
  late final Animation<double> _fadeAnim;
  late final Animation<double> _scaleAnim;
  final _focusScope = FocusScopeNode();
  PageModalHostState? _host;

  void _handleEscape() {
    if (mounted && widget.isOpen && widget.closable) {
      (widget.onEscape ?? widget.onClose)();
    }
  }

  void _syncHost() {
    final host = widget.isOpen && TickerMode.valuesOf(context).enabled
        ? context.findAncestorStateOfType<PageModalHostState>()
        : null;
    if (identical(_host, host)) return;
    _host?._open.remove(this);
    _host = host;
    host?._open.add(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncHost();
  }

  void _focusOnOpen() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && widget.isOpen && !_focusScope.hasFocus) {
        _focusScope.requestFocus();
      }
    });
  }

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 180),
    );
    _fadeAnim = CurvedAnimation(
      parent: _animController,
      curve: Curves.easeOutCubic,
    );
    _scaleAnim = Tween<double>(begin: 0.95, end: 1.0).animate(_fadeAnim);
    if (widget.isOpen) {
      _animController.forward(from: 0.0);
      _focusOnOpen();
    }
  }

  @override
  void didUpdateWidget(covariant TsundokuModal oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isOpen != widget.isOpen) _syncHost();
    if (!oldWidget.isOpen && widget.isOpen) {
      _animController.forward(from: 0.0);
      _focusOnOpen();
    } else if (oldWidget.isOpen && !widget.isOpen) {
      _animController.reset();
    }
  }

  @override
  void dispose() {
    _host?._open.remove(this);
    _focusScope.dispose();
    _animController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.isOpen) return const SizedBox.shrink();
    final vp = MediaQuery.sizeOf(context);
    final geometry = ModalGeometry.of(widget.size, vp.width, vp.height);

    final modal = CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        const SingleActivator(LogicalKeyboardKey.escape): _handleEscape,
      },
      child: FocusScope(
        node: _focusScope,
        autofocus: true,
        child: TsundokuScrollBarrier(
          child: Stack(
            children: [
              // backdrop: bg-[#090b10]/80
              FadeTransition(
                opacity: _fadeAnim,
                child: ModalBarrier(
                  dismissible: widget.closable,
                  onDismiss: widget.onClose,
                  color: const Color(0xCC090B10),
                ),
              ),
              Center(
                child: FadeTransition(
                  opacity: _fadeAnim,
                  child: ScaleTransition(
                    scale: _scaleAnim,
                    child: Padding(
                      padding: const EdgeInsets.all(16), // p-4
                      child: Material(
                        color: const Color(
                          0xFF151A26,
                        ), // bg-[#151a26] modal-panel
                        elevation: 24,
                        shadowColor: Colors.black.withAlpha(
                          153,
                        ), // shadow-2xl shadow-black/60
                        // Set both the border and the radius through
                        // Material's shape.
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(
                            TsundokuPalette.radiusBox,
                          ),
                          side: BorderSide(color: Colors.white.withAlpha(20)),
                        ),
                        child: ConstrainedBox(
                          constraints: BoxConstraints(
                            // Use the smaller of the requested width and the
                            // maximum width.
                            maxWidth:
                                (geometry.width != null
                                    ? (geometry.maxWidth != null &&
                                              geometry.width! >
                                                  geometry.maxWidth!
                                          ? geometry.maxWidth
                                          : geometry.width)
                                    : geometry.maxWidth) ??
                                double.infinity,
                            maxHeight: geometry.maxHeight ?? double.infinity,
                          ),
                          child: Padding(
                            padding:
                                widget.contentPadding ??
                                const EdgeInsets.all(16),
                            child: geometry.stretchColumn
                                ? Column(
                                    mainAxisSize: MainAxisSize.min,
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [Flexible(child: widget.child)],
                                  )
                                : widget.child,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    // Veto a system pop even on a page with no navigation history. Only
    // the shell handles the callback, including when several modals veto.
    return PopScope<Object?>(canPop: _host == null, child: modal);
  }
}

/// Mounts the modal in the nearest fullscreen overlay, above scroll
/// containers.
class TsundokuOverlayModal extends StatefulWidget {
  final bool isOpen;
  final Widget modal;

  const TsundokuOverlayModal({
    super.key,
    required this.isOpen,
    required this.modal,
  });

  @override
  State<TsundokuOverlayModal> createState() => _TsundokuOverlayModalState();
}

class _TsundokuOverlayModalState extends State<TsundokuOverlayModal> {
  final OverlayPortalController _portal = OverlayPortalController();

  @override
  void initState() {
    super.initState();
    if (widget.isOpen) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && widget.isOpen && !_portal.isShowing) {
          _portal.show();
        }
      });
    }
  }

  @override
  void didUpdateWidget(covariant TsundokuOverlayModal oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isOpen != oldWidget.isOpen) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (widget.isOpen && !_portal.isShowing) {
          _portal.show();
        } else if (!widget.isOpen && _portal.isShowing) {
          _portal.hide();
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return OverlayPortal(
      controller: _portal,
      overlayChildBuilder: (_) => widget.modal,
      child: const SizedBox.shrink(),
    );
  }
}
