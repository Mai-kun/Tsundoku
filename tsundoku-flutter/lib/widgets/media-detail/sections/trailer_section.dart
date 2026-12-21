library;

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../shared/i18n/index.dart';
import '../../../shared/platform/platform.dart';
import '../../../shared/platform/trailer_player.dart';
import '../../../shared/theme/tsundoku_tokens.dart';
import '../../../shared/ui/context_menu_controller.dart';
import '../../../shared/ui/tsundoku_image.dart';

class TrailerSection extends ConsumerStatefulWidget {
  final String? trailerVideoId;
  final String title;

  const TrailerSection({
    super.key,
    required this.trailerVideoId,
    required this.title,
  });

  @override
  ConsumerState<TrailerSection> createState() => _TrailerSectionState();
}

class _TrailerSectionState extends ConsumerState<TrailerSection> {
  bool _playing = false;

  @override
  void didUpdateWidget(covariant TrailerSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.trailerVideoId != widget.trailerVideoId) {
      _playing = false;
    }
  }

  void _openExternal(String videoId) {
    unawaited(
      platformService.openExternalUrl(
        'https://www.youtube-nocookie.com/embed/${Uri.encodeComponent(videoId)}?autoplay=1',
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(tProvider);
    final th = TsundokuTheme.of(context);
    final videoId = widget.trailerVideoId;

    if (videoId == null || videoId.isEmpty) {
      return Container(
        // aspect-video w-full, min-h-[190px]; panel-line/40.
        constraints: const BoxConstraints(minHeight: 190),
        padding: const EdgeInsets.all(Workspace.inset),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12), // rounded-xl
          border: Border.all(color: th.borderSubtle), // white/5
          color: th.bgSurface, // /[0.40]
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(LucideIcons.film, size: 26, color: th.textMuted),
            const SizedBox(height: 8), // mb-2
            Text(
              t.detail.trailerNotFound,
              style: TextStyle(fontSize: 14, color: th.textMuted),
            ),
          ],
        ),
      );
    }

    final thumbnail =
        'https://img.youtube.com/vi/${Uri.encodeComponent(videoId)}/hqdefault.jpg';

    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12), // rounded-xl
        border: Border.all(color: th.borderSubtle), // white/10
        color: Colors.black.withAlpha(153), // bg-black/60
      ),
      child: AspectRatio(
        aspectRatio: 16 / 9, // aspect-video
        child: _playing
            ? EmbeddedTrailerPlayer(
                videoId: videoId,
                title: widget.title,
                onOpenExternal: () => _openExternal(videoId),
              )
            : Stack(
                fit: StackFit.expand,
                children: [
                  TsundokuImage(
                    imageUrl: thumbnail,
                    fit: BoxFit.cover,
                    errorWidget: Container(color: Colors.black),
                  ),
                  ColoredBox(color: Colors.black.withAlpha(96)),
                  Center(
                    child: IconButton.filled(
                      tooltip: t.detail.trailerTitle,
                      onPressed: () => setState(() => _playing = true),
                      icon: const Icon(
                        LucideIcons.play,
                        size: Workspace.iconLarge,
                      ),
                    ),
                  ),
                  Positioned(
                    top: Workspace.related,
                    right: Workspace.related,
                    child: LinkContextArea(
                      url:
                          'https://www.youtube-nocookie.com/embed/${Uri.encodeComponent(videoId)}?autoplay=1',
                      child: Tooltip(
                        message: t.detail.trailerOpenBrowser,
                        child: Material(
                          color: Colors.black.withAlpha(140),
                          borderRadius: BorderRadius.circular(8),
                          child: InkWell(
                            onTap: () => _openExternal(videoId),
                            borderRadius: BorderRadius.circular(8),
                            child: Container(
                              width: 30,
                              height: 30,
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: Colors.white.withAlpha(38),
                                ),
                              ),
                              child: const Icon(
                                LucideIcons.arrowUpRight,
                                size: 15,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    left: 12, // bottom-3 left-3
                    bottom: 12,
                    child: Text(
                      t.detail.trailerTitle,
                      style: const TextStyle(
                        fontSize: 12, // text-xs
                        fontWeight: FontWeight.w600, // font-semibold
                        color: Colors.white,
                      ),
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}
