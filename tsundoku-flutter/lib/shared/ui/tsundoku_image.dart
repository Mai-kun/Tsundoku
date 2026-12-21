import 'dart:async';
import 'dart:io';
import 'dart:ui' show Codec, ImageFilter, ImmutableBuffer;

import 'package:flutter/foundation.dart'
    show SynchronousFuture, consolidateHttpClientResponseBytes, mapEquals;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../entities/media/model/cover_url.dart';
import '../api/api.dart';
import '../api/jobs_client.dart';
import '../i18n/index.dart';
import '../theme/tsundoku_tokens.dart';
import 'detail_artwork.dart';

/// Backoff delays for retrying transient image load errors (e.g. cover file
/// still being written to disk right after adding an item from AniList).
const List<Duration> kTsundokuImageRetryDelays = <Duration>[
  Duration(milliseconds: 1000),
  Duration(milliseconds: 2000),
  Duration(milliseconds: 3500),
];

/// Returns true for local `/media-assets/...` or proxied `/api/external/image-proxy`
/// URLs that may temporarily 404 while the server finishes saving to disk.
bool isRetryableTsundokuImageUrl(String resolvedUrl) =>
    resolvedUrl.contains('/media-assets/') ||
    resolvedUrl.contains('/api/external/image-proxy');

/// Appends cache-busting query params (`retry` / `v`) without clobbering existing query strings.
String buildCacheBustedImageUrl(
  String resolvedUrl, {
  int retryAttempt = 0,
  int reloadEpoch = 0,
}) {
  if (resolvedUrl.isEmpty || (retryAttempt <= 0 && reloadEpoch <= 0)) {
    return resolvedUrl;
  }
  var result = resolvedUrl;
  if (retryAttempt > 0) {
    final sep = result.contains('?') ? '&' : '?';
    result = '$result${sep}retry=$retryAttempt';
  }
  if (reloadEpoch > 0) {
    final sep = result.contains('?') ? '&' : '?';
    result = '$result${sep}v=$reloadEpoch';
  }
  return result;
}

/// Configures Flutter's in-memory [ImageCache] for grids with hundreds of
/// media posters so decoded thumbnails are not evicted mid-scroll.
void configureTsundokuImageCache({
  int maximumSize = 1000,
  int maximumSizeBytes = 320 << 20,
}) {
  final cache = PaintingBinding.instance.imageCache;
  if (cache.maximumSize < maximumSize) {
    cache.maximumSize = maximumSize;
  }
  if (cache.maximumSizeBytes < maximumSizeBytes) {
    cache.maximumSizeBytes = maximumSizeBytes;
  }
}

/// Evicts both the base [NetworkImage] and any [ResizeImage] wrapper from
/// Flutter's in-memory image cache so subsequent attempts hit the server.
void evictTsundokuImageCache(
  String url, {
  int? cacheWidth,
  Map<String, String>? headers,
}) {
  if (url.isEmpty) return;
  final network = _imageProvider(url, headers);
  PaintingBinding.instance.imageCache.evict(network);
  if (cacheWidth != null && cacheWidth > 0) {
    _evictResized(network, cacheWidth);
  }
}

// ResizeImage caches a ResizeImageKey, not the provider. Our network providers
// return synchronous keys, so removal happens before the next build.
void _evictResized(ImageProvider network, int width) {
  final image = ResizeImage(network, width: width);
  unawaited(
    image.obtainKey(ImageConfiguration.empty).then<void>((key) {
      PaintingBinding.instance.imageCache.evict(key);
    }),
  );
}

// ImageCache has no URL enumeration. Remember only the decode widths and
// retry/reload suffixes in use, never URLs, credentials or image objects.
const _maxImageVariants = 64;
final _imageVariants = <(int?, int, int)>{};

Map<String, String> _imageHeaders(String base, String url, String? token) =>
    serverUrlAllowsToken(base) && _isServerImageOrigin(Uri.tryParse(url), base)
    ? TsundokuApi.authHeadersForToken(token)
    : const <String, String>{};

/// Drop all decoded sizes of changed artwork for the current server session.
void evictTsundokuImages(WidgetRef ref, Iterable<String?> sources) {
  final cache = PaintingBinding.instance.imageCache;
  if (_imageVariants.length > _maxImageVariants) {
    // Unknown combinations may exist. Preserve the old fallback in this case.
    cache.clear();
    if (cache.liveImageCount == 0) _imageVariants.clear();
    return;
  }
  final base = ref.read(apiBaseUrlProvider);
  final token = ref.read(apiTokenProvider);
  final urls = {for (final src in sources) resolveTsundokuImageUrl(src, base)};
  for (final url in urls) {
    if (url.isEmpty) continue;
    final headers = _imageHeaders(base, url, token);
    final network = _imageProvider(url, headers);
    cache.evict(network);
    for (final (width, retry, epoch) in _imageVariants) {
      final provider = retry == 0 && epoch == 0
          ? network
          : _imageProvider(
              buildCacheBustedImageUrl(
                url,
                retryAttempt: retry,
                reloadEpoch: epoch,
              ),
              headers,
            );
      if (width != null) {
        _evictResized(provider, width);
      } else if (!identical(provider, network)) {
        cache.evict(provider);
      }
    }
  }
}

ImageProvider _imageProvider(String url, Map<String, String>? headers) =>
    headers == null || headers.isEmpty
    ? NetworkImage(url)
    : AuthenticatedCoverImage(url, headers);

/// Keeps authenticated image requests on their original connection and
/// partitions Flutter's decoded cache when the credential changes.
class AuthenticatedCoverImage extends ImageProvider<AuthenticatedCoverImage> {
  AuthenticatedCoverImage(this.url, Map<String, String> headers)
    : _headers = Map.unmodifiable(headers);

  static final _http = HttpClient()
    ..connectionTimeout = const Duration(seconds: 15);
  final String url;
  final Map<String, String> _headers;

  @override
  Future<AuthenticatedCoverImage> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(
    AuthenticatedCoverImage key,
    ImageDecoderCallback decode,
  ) {
    final chunks = StreamController<ImageChunkEvent>();
    return MultiFrameImageStreamCompleter(
      codec: _load(decode, chunks),
      scale: 1,
      chunkEvents: chunks.stream,
    );
  }

  Future<Codec> _load(
    ImageDecoderCallback decode,
    StreamController<ImageChunkEvent> chunks,
  ) async {
    try {
      final uri = Uri.parse(url);
      final request = await _http.getUrl(uri);
      request.followRedirects = false;
      _headers.forEach(request.headers.set);
      final response = await request.close();
      if (response.statusCode != HttpStatus.ok) {
        unawaited(response.drain<void>());
        throw NetworkImageLoadException(
          statusCode: response.statusCode,
          uri: uri,
        );
      }
      final bytes = await consolidateHttpClientResponseBytes(
        response,
        onBytesReceived: (loaded, total) => chunks.add(
          ImageChunkEvent(
            cumulativeBytesLoaded: loaded,
            expectedTotalBytes: total,
          ),
        ),
      );
      return await decode(await ImmutableBuffer.fromUint8List(bytes));
    } catch (_) {
      scheduleMicrotask(() => PaintingBinding.instance.imageCache.evict(this));
      rethrow;
    } finally {
      unawaited(chunks.close());
    }
  }

  @override
  bool operator ==(Object other) =>
      other is AuthenticatedCoverImage &&
      url == other.url &&
      mapEquals(_headers, other._headers);

  @override
  int get hashCode => Object.hash(
    url,
    Object.hashAllUnordered(
      _headers.entries.map((entry) => Object.hash(entry.key, entry.value)),
    ),
  );
}

/// Resolves any image URL according to Tsundoku architecture:
/// 1. Relative paths (`/media-assets/...` or `/api/...`): prepended with [baseUrl].
/// 2. External HTTP/HTTPS URLs: ALWAYS wrapped via [proxiedExternalCoverUrl] + [baseUrl],
///    producing `http://127.0.0.1:{port}/api/external/image-proxy?url=...` so that
///    direct TLS connections to external CDNs are prevented, eliminating `HandshakeException`
///    and CDN 403/429 blocks.
/// 3. Local/proxied URLs on the selected server origin are reused.
/// True when [url] is blank or matches a known external provider placeholder
/// (such as AniList's `/default.jpg` or Shikimori's `missing_original.jpg`).
bool isPlaceholderImageUrl(String? url) {
  if (url == null) return true;
  final trimmed = url.trim();
  if (trimmed.isEmpty) return true;

  final qIdx = trimmed.indexOfAny(<String>['?', '#']);
  final pathOnly = (qIdx >= 0 ? trimmed.substring(0, qIdx) : trimmed)
      .toLowerCase();

  return pathOnly.endsWith('/default.jpg') ||
      pathOnly.endsWith('/default.png') ||
      pathOnly.endsWith('/default.webp') ||
      pathOnly.contains('missing_original') ||
      pathOnly.contains('/missing.') ||
      pathOnly.contains('no_image') ||
      pathOnly.contains('no-image') ||
      pathOnly.contains('placeholder');
}

String resolveTsundokuImageUrl(
  String? url,
  String baseUrl, {
  bool forceRefresh = false,
}) {
  if (isPlaceholderImageUrl(url)) return '';
  final trimmed = url!.trim();

  final cleanBase = baseUrl.endsWith('/')
      ? baseUrl.substring(0, baseUrl.length - 1)
      : baseUrl;

  final uri = Uri.tryParse(trimmed);
  if (_isServerImageOrigin(uri, cleanBase)) {
    return trimmed;
  }

  // External HTTP/HTTPS URL: route through backend image proxy
  if (uri != null && (uri.scheme == 'http' || uri.scheme == 'https')) {
    final proxiedPath = proxiedExternalCoverUrl(
      trimmed,
      forceRefresh: forceRefresh,
    );
    if (cleanBase.isEmpty) {
      return proxiedPath;
    }
    return '$cleanBase$proxiedPath';
  }

  // Relative path (starts with /)
  if (trimmed.startsWith('/')) {
    if (cleanBase.isEmpty) return trimmed;
    return '$cleanBase$trimmed';
  }

  // Relative path without leading /
  if (cleanBase.isEmpty) return '/$trimmed';
  return '$cleanBase/$trimmed';
}

bool _isServerImageOrigin(Uri? target, String baseUrl) {
  final base = Uri.tryParse(baseUrl);
  return target != null &&
      base != null &&
      target.host.isNotEmpty &&
      target.userInfo.isEmpty &&
      target.scheme == base.scheme &&
      target.host == base.host &&
      target.port == base.port;
}

/// Unified image component replacing direct `Image.network` calls.
/// Automatically resolves relative paths against [apiBaseUrlProvider] and
/// routes all external images through the server's caching image-proxy.
class TsundokuImage extends ConsumerStatefulWidget {
  final String? src;
  final String? imageUrl;
  final double? width;
  final double? height;
  final BoxFit fit;
  final Alignment alignment;
  final String? semanticLabel;
  final Widget Function(BuildContext, Object, StackTrace?)? errorBuilder;
  final Widget? errorWidget;
  final Widget? placeholder;
  final bool forceRefresh;
  final int? cacheWidth;
  final bool fullSize;
  final bool blurred;
  final bool syncing;
  final int reloadTrigger;
  final VoidCallback? onRetryExhausted;
  final DetailArtwork? detailArtwork;

  const TsundokuImage({
    super.key,
    this.src,
    this.imageUrl,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
    this.alignment = Alignment.center,
    this.semanticLabel,
    this.errorBuilder,
    this.errorWidget,
    this.placeholder,
    this.forceRefresh = false,
    this.cacheWidth,
    this.fullSize = false,
    this.blurred = false,
    this.syncing = false,
    this.reloadTrigger = 0,
    this.onRetryExhausted,
    this.detailArtwork,
  });

  @override
  ConsumerState<TsundokuImage> createState() => _TsundokuImageState();
}

class _TsundokuImageState extends ConsumerState<TsundokuImage> {
  Timer? _retryTimer;
  int _retryAttempt = 0;
  int _reloadEpoch = 0;
  bool _hasError = false;
  String? _lastBaseResolvedUrl;
  String? _lastRequestUrl;
  int? _lastCacheWidth;
  Map<String, String>? _lastHeaders;

  int? _resolveCacheWidth(BuildContext context) {
    if (widget.fullSize) return null;
    if (widget.cacheWidth != null) {
      return widget.cacheWidth! > 0 ? widget.cacheWidth : null;
    }
    final double? w = widget.width;
    if (w != null && w.isFinite && w > 0) {
      final double dpr = MediaQuery.maybeDevicePixelRatioOf(context) ?? 1.0;
      return (w * dpr).round().clamp(1, 1920);
    }
    return null;
  }

  Widget _defaultFallback(BuildContext context) {
    if (widget.errorWidget != null) return widget.errorWidget!;
    if (widget.placeholder != null) return widget.placeholder!;
    final th = TsundokuTheme.of(context);
    return Container(
      width: widget.width,
      height: widget.height,
      color: th.roles.subdued,
      child: Center(
        child: Icon(
          LucideIcons.image,
          size: Workspace.iconLarge,
          color: th.textMuted,
        ),
      ),
    );
  }

  void _cancelRetryTimer() {
    _retryTimer?.cancel();
    _retryTimer = null;
  }

  void _triggerReload() {
    widget.detailArtwork?.invalidate();
    _cancelRetryTimer();
    final baseUrl = _lastBaseResolvedUrl;
    final reqUrl = _lastRequestUrl;
    if (baseUrl != null) {
      evictTsundokuImageCache(
        baseUrl,
        cacheWidth: _lastCacheWidth,
        headers: _lastHeaders,
      );
    }
    if (reqUrl != null && reqUrl != baseUrl) {
      evictTsundokuImageCache(
        reqUrl,
        cacheWidth: _lastCacheWidth,
        headers: _lastHeaders,
      );
    }
    if (!mounted) return;
    setState(() {
      _retryAttempt = 0;
      _reloadEpoch += 1;
      _hasError = false;
    });
  }

  void _handleImageError(String resolvedUrl, String requestUrl, int? cw) {
    _hasError = true;
    final canRetry =
        isRetryableTsundokuImageUrl(resolvedUrl) &&
        _retryAttempt < kTsundokuImageRetryDelays.length;
    if (!canRetry) {
      widget.onRetryExhausted?.call();
      return;
    }
    if (_retryTimer != null) return;
    final delay = kTsundokuImageRetryDelays[_retryAttempt];
    _retryTimer = Timer(delay, () {
      _retryTimer = null;
      if (!mounted) return;
      evictTsundokuImageCache(
        resolvedUrl,
        cacheWidth: cw,
        headers: _lastHeaders,
      );
      evictTsundokuImageCache(
        requestUrl,
        cacheWidth: cw,
        headers: _lastHeaders,
      );
      setState(() {
        _retryAttempt += 1;
        _hasError = false;
      });
    });
  }

  @override
  void didUpdateWidget(covariant TsundokuImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    final oldSrc = oldWidget.src ?? oldWidget.imageUrl;
    final newSrc = widget.src ?? widget.imageUrl;
    if (oldSrc != newSrc || oldWidget.forceRefresh != widget.forceRefresh) {
      oldWidget.detailArtwork?.invalidate();
      _cancelRetryTimer();
      _retryAttempt = 0;
      _hasError = false;
    } else if ((oldWidget.syncing && !widget.syncing) ||
        oldWidget.reloadTrigger != widget.reloadTrigger) {
      _triggerReload();
    }
  }

  @override
  void dispose() {
    _cancelRetryTimer();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final effectiveSrc = widget.src ?? widget.imageUrl;
    final baseUrl = ref.watch(apiBaseUrlProvider);
    final resolvedUrl = resolveTsundokuImageUrl(
      effectiveSrc,
      baseUrl,
      forceRefresh: widget.forceRefresh,
    );

    ref.listen<int>(jobsClientProvider.select((s) => s.settledVersion), (
      previous,
      next,
    ) {
      if (previous != null &&
          previous != next &&
          (_hasError || _retryAttempt > 0 || widget.syncing)) {
        _triggerReload();
      }
    });

    if (resolvedUrl.isEmpty) {
      if (widget.errorBuilder != null) {
        return widget.errorBuilder!(
          context,
          Exception('Empty image URL'),
          null,
        );
      }
      return _defaultFallback(context);
    }

    final cw = _resolveCacheWidth(context);
    final apiToken = ref.watch(apiTokenProvider);
    final authHeaders = _imageHeaders(baseUrl, resolvedUrl, apiToken);
    final headers = authHeaders.isEmpty ? null : authHeaders;
    if (_imageVariants.length <= _maxImageVariants) {
      _imageVariants.add((cw, _retryAttempt, _reloadEpoch));
    }
    final requestUrl = buildCacheBustedImageUrl(
      resolvedUrl,
      retryAttempt: _retryAttempt,
      reloadEpoch: _reloadEpoch,
    );
    if (widget.detailArtwork != null &&
        (_lastRequestUrl != requestUrl || !mapEquals(_lastHeaders, headers))) {
      widget.detailArtwork!.invalidate();
    }
    _lastBaseResolvedUrl = resolvedUrl;
    _lastRequestUrl = requestUrl;
    _lastCacheWidth = cw;
    _lastHeaders = headers;

    final image = Image(
      key: ValueKey((baseUrl, Object.hash(apiToken, baseUrl))),
      image: ResizeImage.resizeIfNeeded(
        cw,
        null,
        _imageProvider(requestUrl, headers),
      ),
      width: widget.width,
      height: widget.height,
      fit: widget.fit,
      alignment: widget.alignment,
      semanticLabel: widget.semanticLabel,
      gaplessPlayback: true,
      frameBuilder: (ctx, child, frame, wasSynchronouslyLoaded) {
        if (!widget.blurred && !widget.syncing) {
          widget.detailArtwork?.observe(child, frame);
        }
        if (wasSynchronouslyLoaded) return child;
        return AnimatedOpacity(
          opacity: frame == null ? 0.0 : 1.0,
          duration: MediaQuery.maybeDisableAnimationsOf(ctx) == true
              ? Duration.zero
              : Workspace.settle,
          curve: Workspace.curve,
          child: child,
        );
      },
      loadingBuilder: (ctx, child, loadingProgress) {
        if (loadingProgress == null) return child;
        if (widget.placeholder != null) return widget.placeholder!;
        return _TsundokuImageSkeleton(
          width: widget.width,
          height: widget.height,
        );
      },
      errorBuilder: (ctx, err, st) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted &&
              _lastRequestUrl == requestUrl &&
              mapEquals(_lastHeaders, headers)) {
            widget.detailArtwork?.invalidate();
            _handleImageError(resolvedUrl, requestUrl, cw);
          }
        });
        if (widget.errorBuilder != null) {
          return widget.errorBuilder!(ctx, err, st);
        }
        return _defaultFallback(ctx);
      },
    );
    if (!widget.blurred) return image;

    return Semantics(
      label: ref.watch(tProvider).contextMenu.coverHidden,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(4),
        child: ImageFiltered(
          imageFilter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
          child: image,
        ),
      ),
    );
  }
}

class _TsundokuImageSkeleton extends StatelessWidget {
  final double? width;
  final double? height;

  const _TsundokuImageSkeleton({this.width, this.height});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      color: TsundokuTheme.of(context).roles.subdued,
    );
  }
}

extension on String {
  int indexOfAny(List<String> patterns) {
    var minIndex = -1;
    for (final pattern in patterns) {
      final idx = indexOf(pattern);
      if (idx >= 0 && (minIndex < 0 || idx < minIndex)) {
        minIndex = idx;
      }
    }
    return minIndex;
  }
}
