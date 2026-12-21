/// Displays media artwork, a fallback, and overlaid status and actions.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../shared/api/api.dart';
import '../../../shared/api/jobs_client.dart';
import '../../../shared/i18n/index.dart';
import '../../../shared/theme/tsundoku_tokens.dart';
import '../../../shared/ui/tsundoku_image.dart';
import 'placeholder404.dart';

class MediaPoster extends ConsumerStatefulWidget {
  final String? src;
  final String alt;

  /// Status + score cluster, rendered inside the poster's top-left corner.
  final Widget? badges;

  /// Destructive/secondary actions, rendered top-right and revealed on hover.
  final Widget? actions;

  /// Background enrichment is still filling this item in. The card stays
  /// clickable.
  final bool syncing;

  /// The matcher parked this title for manual confirmation; the badge opens
  /// the review tab.
  final bool needsReview;

  /// Optional decode width cap for grid thumbnails to avoid scaling huge covers.
  final int? cacheWidth;

  /// Request full-resolution decoding when true.
  final bool fullSize;
  final bool blurred;

  const MediaPoster({
    super.key,
    required this.src,
    required this.alt,
    this.badges,
    this.actions,
    this.syncing = false,
    this.needsReview = false,
    this.cacheWidth,
    this.fullSize = false,
    this.blurred = false,
  });

  @override
  ConsumerState<MediaPoster> createState() => _MediaPosterState();
}

class _MediaPosterState extends ConsumerState<MediaPoster> {
  /// A broken remote or proxied cover falls back to the placeholder without retrying.
  bool _imgError = false;
  int _reloadVersion = 0;

  void _resetAndReloadImage() {
    final src = widget.src;
    if (src != null && src.isNotEmpty) {
      final resolved = resolveTsundokuImageUrl(
        src,
        ref.read(apiBaseUrlProvider),
      );
      evictTsundokuImageCache(
        resolved,
        cacheWidth: widget.fullSize ? null : widget.cacheWidth,
      );
    }
    if (!mounted) return;
    setState(() {
      _imgError = false;
      _reloadVersion += 1;
    });
  }

  @override
  void didUpdateWidget(MediaPoster oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Reset on a new src or when syncing completes: cover may now be on disk.
    if (oldWidget.src != widget.src) {
      _imgError = false;
    } else if (oldWidget.syncing && !widget.syncing) {
      _resetAndReloadImage();
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<int>(jobsClientProvider.select((s) => s.settledVersion), (
      previous,
      next,
    ) {
      if (previous != null &&
          previous != next &&
          (_imgError || widget.syncing)) {
        _resetAndReloadImage();
      }
    });

    final src = widget.src;
    final th = TsundokuTheme.of(context);
    final showImage = src != null && src.startsWith('/') && !_imgError;

    final reviewLabel = widget.needsReview
        ? ref.watch(tProvider).backgroundJobs.refineBadge
        : '';
    return Stack(
      fit: StackFit.expand,
      children: [
        // bg-canvas
        ColoredBox(color: TsundokuTheme.of(context).bgCanvas),
        if (showImage)
          TsundokuImage(
            src: src,
            fit: BoxFit.cover, // object-cover
            cacheWidth: widget.cacheWidth,
            fullSize: widget.fullSize,
            blurred: widget.blurred,
            syncing: widget.syncing,
            reloadTrigger: _reloadVersion,
            semanticLabel: widget.alt, // alt
            errorWidget: const Placeholder404(),
            onRetryExhausted: () {
              if (mounted && !_imgError) {
                setState(() => _imgError = true);
              }
            },
          )
        else
          const Placeholder404(),

        if (widget.syncing)
          Positioned.fill(
            child: ColoredBox(
              color: th.bgCanvas.withValues(alpha: .94),
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (!th.reducedMotion &&
                        !MediaQuery.disableAnimationsOf(context))
                      const SizedBox.square(
                        dimension: Workspace.icon,
                        child: CircularProgressIndicator(
                          strokeWidth: Workspace.focusWidth,
                        ),
                      ),
                    const SizedBox(height: Workspace.related),
                    Flexible(
                      child: Text(
                        ref.watch(tProvider).activity.syncing,
                        textAlign: TextAlign.center,
                        overflow: TextOverflow.ellipsis,
                        maxLines: 2,
                        style: Theme.of(context).textTheme.labelSmall
                            ?.copyWith(color: th.textPrimary),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),

        if (widget.badges case final badges?)
          Positioned(
            top: Workspace.tight,
            left: Workspace.tight,
            child: badges,
          ),
        if (widget.actions case final actions?)
          Positioned(
            top: Workspace.tight,
            right: Workspace.tight,
            child: actions,
          ),
        if (widget.needsReview)
          LayoutBuilder(
            builder: (context, constraints) {
              final narrow =
                  constraints.maxWidth < 240 ||
                  MediaQuery.textScalerOf(context).scale(14) > Workspace.icon;
              final lower =
                  widget.actions != null || (narrow && widget.badges != null);

              return Align(
                alignment: Alignment.topRight,
                child: Padding(
                  padding: EdgeInsets.only(
                    top: lower
                        ? th.target(context) + Workspace.related
                        : Workspace.tight,
                    right: Workspace.tight,
                  ),
                  child: Material(
                    color: th.bgCard,
                    borderRadius: BorderRadius.circular(Workspace.radius),
                    child: TextButton.icon(
                      onPressed: () => ref
                          .read(jobsClientProvider.notifier)
                          .openModal(JobsModalTab.review),
                      icon: Icon(
                        LucideIcons.triangleAlert,
                        size: Workspace.iconSmall,
                        color: th.roles.warning,
                      ),
                      label: Text(
                        reviewLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
      ],
    );
  }
}
