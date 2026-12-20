import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tsundoku_flutter/entities/media/model/cover_url.dart';
import 'package:tsundoku_flutter/shared/api/api.dart';
import 'package:tsundoku_flutter/shared/api/server_session.dart';
import 'package:tsundoku_flutter/shared/i18n/index.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_tokens.dart';
import 'package:tsundoku_flutter/shared/types/dtos.dart';
import 'package:tsundoku_flutter/shared/ui/tsundoku_image.dart';

SmartListQuery readSmartRules(String json) {
  final map = jsonDecode(json) as Map<String, dynamic>;
  final query = SmartListQuery.fromJson(map);
  // Don't overwrite unsupported rules with a silent "match everything".
  const sortKeys = {
    'score',
    'title',
    'createdAt',
    'externalRating',
    'releaseYear',
  };
  const categories = {'anime', 'tvshow', 'game', 'movie', 'manga', 'book'};
  if (!query.toJson().keys.toSet().containsAll(map.keys) ||
      query.categories?.any((c) => !categories.contains(c.toLowerCase())) ==
          true ||
      query.statuses?.any((s) => s < 0 || s > 4) == true ||
      query.genres?.any((g) => g.trim().isEmpty) == true ||
      (query.sortBy != null && !sortKeys.contains(query.sortBy)) ||
      !const {null, 'asc', 'desc'}.contains(query.sortOrder?.toLowerCase())) {
    throw const FormatException();
  }
  final status = switch (query.releaseStatus?.trim().toUpperCase()) {
    null || '' => null,
    'COMPLETED' || 'COMPLETE' || 'FINISHED' => 'FINISHED',
    'ONGOING' || 'RELEASING' => 'RELEASING',
    'ANNOUNCED' || 'UPCOMING' || 'NOT_YET_RELEASED' => 'NOT_YET_RELEASED',
    _ => throw const FormatException(),
  };
  return query.copyWith(
    releaseStatus: status,
    sortOrder: query.sortOrder?.toLowerCase(),
    categories: query.categories?.map((e) => e.toLowerCase()).toList(),
  );
}

bool validSmartRules(SmartListQuery query) {
  final limits = [
    query.maxChapters,
    query.maxEpisodes,
    query.maxDurationMinutes,
    query.maxPages,
    query.limit,
    query.releaseYearFrom,
    query.releaseYearTo,
  ];
  final rating = query.minExternalRating ?? 0;
  return limits.every((n) => n == null || (n > 0 && n <= 0x7fffffff)) &&
      (query.releaseYearFrom ?? 0) <= (query.releaseYearTo ?? 0x7fffffff) &&
      (query.minScore ?? 0) >= 0 &&
      (query.maxScore ?? 10) <= 10 &&
      (query.minScore ?? 0) <= (query.maxScore ?? 10) &&
      rating >= 0 &&
      rating <= 10;
}

typedef _Preview = ({int count, List<String?> covers});

_Preview _readPreview(Object? body) {
  final json = body as Map<String, dynamic>;
  final count = json['itemsCount'] as int;
  final covers = json['previewCovers'] as List<dynamic>;
  if (count < 0 || covers.length > 4 || covers.length > count) {
    throw const FormatException();
  }
  return (count: count, covers: covers.cast<String?>().toList());
}

/// Keyed by editor and rules so disposal cancels both the debounce and request.
class SmartListPreview extends ConsumerStatefulWidget {
  const SmartListPreview({required super.key, required this.query});

  final SmartListQuery query;

  @override
  ConsumerState<SmartListPreview> createState() => _SmartListPreviewState();
}

class _SmartListPreviewState extends ConsumerState<SmartListPreview>
    with ServerDataState<SmartListPreview> {
  late final Timer _timer;
  final _cancel = CancelToken();
  _Preview? _preview;
  bool _failed = false;
  bool _invalid = false;

  @override
  void initState() {
    super.initState();
    _timer = Timer(const Duration(milliseconds: 350), _load);
  }

  @override
  void dispose() {
    _timer.cancel();
    _cancel.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    if (!isCurrentServerData) return;
    if (_failed) setState(() => _failed = false);
    try {
      final result = await ref
          .read(apiClientProvider)
          .requestJson<_Preview>(
            '/api/lists/preview',
            method: 'POST',
            body: widget.query.toJson(),
            cancelToken: _cancel,
            parse: _readPreview,
          );
      if (isCurrentServerData) setState(() => _preview = result);
    } catch (error) {
      if (!isCurrentServerData || _cancel.isCancelled) return;
      setState(() {
        _failed = true;
        _invalid = error is ApiError && error.status == 400;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(tProvider);
    final theme = TsundokuTheme.of(context);
    final preview = _preview;
    if (_invalid) return Text(t.smartFlow.invalid);
    return Wrap(
      spacing: 8,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (_failed) ...[
          Text(t.smartFlow.unavailable),
          TextButton(onPressed: _load, child: Text(t.common.retry)),
        ] else if (preview == null)
          Text(t.smartFlow.loading)
        else ...[
          Text(
            t.views.smartPreviewCount(n: preview.count),
            style: TextStyle(
              color: theme.accentSoft,
              fontWeight: FontWeight.w600,
            ),
          ),
          for (final cover in preview.covers)
            if (cover != null && cover.isNotEmpty)
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: TsundokuImage(
                  imageUrl: fullSizeCoverUrl(cover),
                  width: 24,
                  height: 34,
                  fit: BoxFit.cover,
                  errorWidget: Icon(LucideIcons.image, color: theme.textMuted),
                ),
              ),
        ],
      ],
    );
  }
}
