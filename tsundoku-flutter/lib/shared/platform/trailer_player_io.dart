import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:youtube_explode_dart/youtube_explode_dart.dart' hide Video;

import '../i18n/index.dart';
import '../theme/tsundoku_tokens.dart';

class EmbeddedTrailerPlayer extends ConsumerStatefulWidget {
  final String videoId;
  final String title;
  final VoidCallback onOpenExternal;
  final Future<Uri?> Function(String videoId)? streamResolver;

  const EmbeddedTrailerPlayer({
    super.key,
    required this.videoId,
    required this.title,
    required this.onOpenExternal,
    this.streamResolver,
  });

  @override
  ConsumerState<EmbeddedTrailerPlayer> createState() =>
      _EmbeddedTrailerPlayerState();
}

class _EmbeddedTrailerPlayerState extends ConsumerState<EmbeddedTrailerPlayer> {
  static bool _mediaKitInitialized = false;

  Player? _player;
  VideoController? _controller;
  bool _loading = true;
  bool _disposed = false;
  bool _ageGated = false;

  @override
  void initState() {
    super.initState();
    unawaited(_loadAndPlay());
  }

  @override
  void didUpdateWidget(covariant EmbeddedTrailerPlayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.videoId != widget.videoId) {
      unawaited(_reload());
    }
  }

  @override
  void dispose() {
    _disposed = true;
    final player = _player;
    _player = null;
    _controller = null;
    if (player != null) {
      unawaited(player.dispose());
    }
    super.dispose();
  }

  Future<void> _reload() async {
    final oldPlayer = _player;
    _player = null;
    _controller = null;
    if (oldPlayer != null) {
      await oldPlayer.dispose();
    }
    if (!_disposed) {
      await _loadAndPlay();
    }
  }

  bool _isAgeGateError(Object error) {
    if (error is VideoRequiresPurchaseException) return true;
    final lower = error.toString().toLowerCase();
    return lower.contains('age') ||
        lower.contains('sign in') ||
        lower.contains('confirm your age') ||
        lower.contains('inappropriate');
  }

  Future<Uri?> _resolveStreamUri() async {
    final resolver = widget.streamResolver;
    if (resolver != null) {
      return resolver(widget.videoId);
    }
    if (Platform.environment.containsKey('FLUTTER_TEST')) {
      return null;
    }

    final yt = YoutubeExplode();
    try {
      final manifest = await yt.videos.streamsClient.getManifest(
        widget.videoId,
      );
      if (manifest.muxed.isNotEmpty) {
        return manifest.muxed.withHighestBitrate().url;
      }
      if (manifest.videoOnly.isNotEmpty) {
        return manifest.videoOnly.withHighestBitrate().url;
      }
      return null;
    } finally {
      yt.close();
    }
  }

  Future<void> _loadAndPlay() async {
    if (_disposed) return;
    setState(() {
      _loading = true;
      _ageGated = false;
    });

    try {
      final streamUri = await _resolveStreamUri();
      if (_disposed) return;

      if (streamUri == null) {
        throw VideoUnavailableException(
          'No playable stream for ${widget.videoId}',
        );
      }

      if (!_mediaKitInitialized) {
        MediaKit.ensureInitialized();
        _mediaKitInitialized = true;
      }

      final player = Player();
      final controller = VideoController(player);
      if (_disposed) {
        await player.dispose();
        return;
      }

      await player.open(Media(streamUri.toString()), play: true);
      if (_disposed) {
        await player.dispose();
        return;
      }

      setState(() {
        _player = player;
        _controller = controller;
        _loading = false;
      });
    } catch (error) {
      if (_disposed) return;
      final ageGated = _isAgeGateError(error);
      setState(() {
        _loading = false;
        _ageGated = ageGated;
      });
      if (ageGated) {
        widget.onOpenExternal();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    final t = ref.watch(tProvider);

    return Container(
      color: Colors.black,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (_loading)
            const Center(
              child: SizedBox(
                width: 28,
                height: 28,
                child: CircularProgressIndicator(
                  strokeWidth: 2.5,
                  color: Colors.white,
                ),
              ),
            )
          else if (controller != null)
            Video(
              controller: controller,
              fit: BoxFit.contain,
              fill: Colors.black,
            )
          else
            Material(
              color: TsundokuTheme.of(context).bgSurface,
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(Workspace.inset),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        _ageGated
                            ? LucideIcons.shieldAlert
                            : LucideIcons.videoOff,
                      ),
                      const SizedBox(height: Workspace.related),
                      Text(
                        _ageGated
                            ? t.detail.trailerAgeRestriction
                            : t.detail.trailerPlaybackFailed,
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: Workspace.field),
                      Wrap(
                        spacing: Workspace.related,
                        runSpacing: Workspace.related,
                        alignment: WrapAlignment.center,
                        children: [
                          FilledButton.icon(
                            onPressed: widget.onOpenExternal,
                            icon: const Icon(LucideIcons.arrowUpRight),
                            label: Text(t.detail.trailerOpenBrowser),
                          ),
                          OutlinedButton.icon(
                            onPressed: () => unawaited(_loadAndPlay()),
                            icon: const Icon(LucideIcons.refreshCw),
                            label: Text(t.common.retry),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          if (_loading || controller != null)
            Positioned(
              top: Workspace.related,
              right: Workspace.related,
              child: Material(
                color: TsundokuTheme.of(context).bgSurface,
                borderRadius: BorderRadius.circular(Workspace.radius),
                child: IconButton(
                  tooltip: t.detail.trailerOpenBrowser,
                  onPressed: widget.onOpenExternal,
                  icon: const Icon(LucideIcons.arrowUpRight),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
