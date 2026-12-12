/// Full-screen image overlay with a dim backdrop, zoom transition, and escape
/// or backdrop dismissal.
library;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../i18n/index.dart';
import 'lightbox.dart';
import 'tsundoku_image.dart';

/// Renders the active lightbox above the application views.
class ImageLightbox extends ConsumerWidget {
  const ImageLightbox({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(lightboxProvider);
    final url = state.url;
    final vp = MediaQuery.sizeOf(context);

    final Widget content = url == null
        ? const SizedBox.shrink(key: ValueKey('lightbox-closed'))
        : CallbackShortcuts(
            key: ValueKey('lightbox-open-$url'),
            bindings: <ShortcutActivator, VoidCallback>{
              const SingleActivator(LogicalKeyboardKey.escape): () =>
                  _close(ref),
            },
            child: Focus(
              autofocus: true,
              child: GestureDetector(
                onTap: () => _close(ref),
                behavior: HitTestBehavior.opaque,
                child: Container(
                  // bg-black/85 + backdrop-blur-md.
                  color: const Color(0xD9000000),
                  alignment: Alignment.center,
                  padding: const EdgeInsets.all(16), // p-4
                  child: Stack(
                    children: [
                      Center(
                        child: ConstrainedBox(
                          constraints: BoxConstraints(
                            maxHeight: vp.height * 0.85, // max-h-[85dvh]
                            maxWidth: double.infinity,
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Flexible(
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(
                                      8,
                                    ), // rounded-lg
                                    border: Border.all(
                                      color: Colors.white.withAlpha(51),
                                    ), // border-white/20
                                    boxShadow: const [
                                      BoxShadow(
                                        color: Color(0x66000000), // shadow-2xl
                                        blurRadius: 50,
                                        offset: Offset(0, 25),
                                        spreadRadius: -12,
                                      ),
                                    ],
                                  ),
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(8),
                                    child: GestureDetector(
                                      onTap: () {},
                                      child: TsundokuImage(
                                        imageUrl: url,
                                        fit: BoxFit.contain,
                                        fullSize: true,
                                        errorWidget: const SizedBox(
                                          width: 200,
                                          height: 200,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              if (state.caption != null)
                                Padding(
                                  padding: const EdgeInsets.only(top: 12),
                                  child: Text(
                                    state.caption!,
                                    textAlign: TextAlign.center,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w500,
                                      color: Color(
                                        0xFFE5E7EB,
                                      ), // text-slate-200
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                      // Close button in the upper-right corner.
                      Positioned(
                        top: 16,
                        right: 16,
                        child: IconButton(
                          onPressed: () => _close(ref),
                          icon: const Icon(
                            Icons.close,
                            size: 24,
                            color: Colors.white,
                          ),
                          style: IconButton.styleFrom(
                            backgroundColor: const Color(
                              0x1AFFFFFF,
                            ), // bg-white/10
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(
                                8,
                              ), // rounded-lg = 8px
                            ),
                          ),
                          tooltip: ref.watch(tProvider).common.close,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );

    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 220),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      child: content,
    );
  }

  void _close(WidgetRef ref) {
    ref.read(lightboxProvider.notifier).closeLightbox();
  }
}
