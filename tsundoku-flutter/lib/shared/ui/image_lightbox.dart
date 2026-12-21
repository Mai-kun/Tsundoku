/// Full-screen image overlay with a dim backdrop, short fade, and escape
/// or backdrop dismissal.
library;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../i18n/index.dart';
import '../theme/tsundoku_tokens.dart';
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
    final theme = TsundokuTheme.of(context);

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
                  // Keep artwork on a neutral dark surround even in light mode.
                  color: Colors.black.withValues(alpha: .85),
                  alignment: Alignment.center,
                  padding: const EdgeInsets.all(Workspace.inset),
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
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(
                                    Workspace.radius,
                                  ),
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
                              if (state.caption != null)
                                Padding(
                                  padding: const EdgeInsets.only(
                                    top: Workspace.field,
                                  ),
                                  child: Text(
                                    state.caption!,
                                    textAlign: TextAlign.center,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodyMedium
                                        ?.copyWith(color: Colors.white),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                      // Close button in the upper-right corner.
                      Positioned(
                        top: 0,
                        right: 0,
                        child: Material(
                          color: theme.bgOverlay,
                          animationDuration: Duration.zero,
                          borderRadius: BorderRadius.circular(Workspace.radius),
                          child: IconButton(
                            onPressed: () => _close(ref),
                            icon: const Icon(
                              Icons.close,
                              size: Workspace.iconLarge,
                            ),
                            tooltip: ref.watch(tProvider).common.close,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );

    return AnimatedSwitcher(
      duration: theme.motion(Workspace.settle),
      switchInCurve: Workspace.curve,
      switchOutCurve: Curves.easeInCubic,
      child: content,
    );
  }

  void _close(WidgetRef ref) {
    ref.read(lightboxProvider.notifier).closeLightbox();
  }
}
