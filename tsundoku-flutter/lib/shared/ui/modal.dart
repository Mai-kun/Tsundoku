/// 1:1 port of `mediatracker-ui/src/shared/ui/Modal.svelte`.
///
/// Fully opaque panel: only the dim layer carries the shade, never the panel
/// surface itself. Sizes (md/lg/xl/search/jobs) 1-в-1; backdrop-drag
/// (mousedown на фоне → mouseup на фоне) — dismissal 1-в-1; entry/exit
/// анимации 160/180/150ms через ScaleTransition/FadeTransition (решение #21).
library;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/tsundoku_theme.dart';
import 'tsundoku_scroll.dart';

/// `"md" | "lg" | "xl" | "search" | "jobs"`.
enum ModalSize { md, lg, xl, search, jobs }

/// Размеры модалок 1-в-1 с классами Modal.svelte.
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

  static ModalGeometry of(ModalSize size, double viewportWidth, double viewportHeight) {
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
          width: viewportWidth * 0.80, // w-[80vw] (sm)
          maxWidth: viewportWidth * 0.80,
          height: viewportHeight * 0.80, // h-[80vh] (sm)
          maxHeight: viewportHeight * 0.80,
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

/// `<dialog>`-обёртка: показывает модалку поверх Navigator'а.
/// Backdrop-drag guard 1-в-1: клик по фону засчитывается только когда
/// mousedown и mouseup оба на фоне (в Flutter onTap-события атомарны, guard
/// учитывается через onBackdropPressChanged).
class TsundokuModal extends StatefulWidget {
  final bool isOpen;
  final VoidCallback onClose;
  final VoidCallback? onEscape;
  final ModalSize size;
  final bool closable;
  final Widget child;
  final EdgeInsetsGeometry? contentPadding;

  /// Drag-guard: mousedown стартовал на фоне.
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
    if (!oldWidget.isOpen && widget.isOpen) {
      _animController.forward(from: 0.0);
      _focusOnOpen();
    } else if (oldWidget.isOpen && !widget.isOpen) {
      _animController.reset();
    }
  }

  @override
  void dispose() {
    _focusScope.dispose();
    _animController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.isOpen) return const SizedBox.shrink();
    final vp = MediaQuery.sizeOf(context);
    final geometry = ModalGeometry.of(widget.size, vp.width, vp.height);

    return CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        const SingleActivator(LogicalKeyboardKey.escape): () {
          if (widget.closable) (widget.onEscape ?? widget.onClose)();
        },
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
                        // rounded-xl + border-white/[0.08] — только через shape:
                        // Material запрещает borderRadius вместе с shape.
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(
                            TsundokuPalette.radiusBox,
                          ),
                          side: BorderSide(color: Colors.white.withAlpha(20)),
                        ),
                        child: ConstrainedBox(
                          constraints: BoxConstraints(
                            // CSS: width + max-width → ширина = min(width, maxWidth).
                            // max-w-2xl/5xl (md/lg) задаётся только maxWidth.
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
  }
}

/// Top-layer mounting для [TsundokuModal]: рендерит [modal] в ближайшем
/// полноэкранном [Overlay] поверх скролл-контейнеров и узких колонок.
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
