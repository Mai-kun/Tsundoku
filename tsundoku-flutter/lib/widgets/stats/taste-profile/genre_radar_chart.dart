library;

import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tsundoku_flutter/shared/ui/panel.dart';

import 'package:tsundoku_flutter/shared/i18n/index.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_tokens.dart';
import 'package:tsundoku_flutter/shared/types/models.dart';
import 'package:tsundoku_flutter/widgets/stats/taste-profile/genre_label.dart';

import '../stats_hero_banner.dart' show formatStatsScore;

class GenreRadarChart extends ConsumerWidget {
  final List<RadarAxis> axes;

  const GenreRadarChart({super.key, required this.axes});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(tProvider);
    final locale = ref.watch(i18nProvider);
    final theme = TsundokuTheme.of(context);
    final filteredAxes = axes.where((a) => !isMediaTypeGenre(a.genre)).toList();

    return TsundokuPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Icon(LucideIcons.sparkles, size: 16, color: theme.roles.link),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  t.stats.taste.radarTitle,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            t.stats.taste.radarHint,
            style: TextStyle(fontSize: 12, color: theme.roles.muted),
          ),
          const SizedBox(height: 8),

          if (filteredAxes.isEmpty)
            Container(
              constraints: const BoxConstraints(minHeight: 256), // min-h-64
              alignment: Alignment.center,
              child: Text(
                t.stats.taste.emptyData,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, color: theme.textSecondary),
              ),
            )
          else
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 400), // max-w-md
                child: AspectRatio(
                  aspectRatio: 430 / 340, // viewBox="-45 0 430 340"
                  child: CustomPaint(
                    painter: _RadarChartPainter(
                      axes: filteredAxes.length > 6
                          ? filteredAxes.sublist(0, 6)
                          : filteredAxes,
                      t: t,
                      locale: locale,
                      accentColor: theme.roles.c0,
                      gridColor: theme.roles.input,
                      axisInk: theme.textPrimary,
                    ),
                  ),
                ),
              ),
            ),
          for (final axis in filteredAxes.take(6))
            MergeSemantics(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: Workspace.tight),
                child: Wrap(
                  spacing: Workspace.related,
                  children: [
                    Text(genreLabel(axis.genre, t, locale)),
                    Text('${formatStatsScore(axis.volumeScore)} / 100'),
                    if (axis.averageScore > 0)
                      Text('★ ${formatStatsScore(axis.averageScore)}'),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _RadarChartPainter extends CustomPainter {
  final List<RadarAxis> axes;
  final Translations t;
  final Locale locale;
  final Color accentColor, gridColor, axisInk;

  static const double centerCoord = 170.0;
  static const double maxR = 100.0;
  static const double vbMinX = -45.0;
  static const double vbMinY = 0.0;
  static const double vbW = 430.0;
  static const double vbH = 340.0;

  const _RadarChartPainter({
    required this.axes,
    required this.t,
    required this.locale,
    required this.accentColor,
    required this.gridColor,
    required this.axisInk,
  });

  static Offset _axisPoint(int index, double radius) {
    final angle = ((index * 60 - 90) * math.pi) / 180.0;
    return Offset(
      centerCoord + radius * math.cos(angle),
      centerCoord + radius * math.sin(angle),
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    // Scale the original chart coordinates to the allocated canvas size.
    final scaleX = size.width / vbW;
    final scaleY = size.height / vbH;
    final scale = math.min(scaleX, scaleY);

    canvas.save();
    canvas.translate(-vbMinX * scale, -vbMinY * scale);
    canvas.scale(scale, scale);

    final gridPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0
      ..color = gridColor; // rgba(255,255,255,0.08)

    const gridLevels = [maxR / 3, (maxR * 2) / 3, maxR];
    for (final level in gridLevels) {
      final path = Path();
      for (var i = 0; i < 6; i++) {
        final pt = _axisPoint(i, level);
        if (i == 0) {
          path.moveTo(pt.dx, pt.dy);
        } else {
          path.lineTo(pt.dx, pt.dy);
        }
      }
      path.close();
      canvas.drawPath(path, gridPaint);
    }

    for (var i = 0; i < 6; i++) {
      final spoke = _axisPoint(i, maxR);
      canvas.drawLine(const Offset(centerCoord, centerCoord), spoke, gridPaint);
    }

    if (axes.isNotEmpty) {
      final dataPath = Path();
      final points = <Offset>[];

      for (var i = 0; i < axes.length; i++) {
        final radius = (math.max(axes[i].volumeScore, 0.0) / 100.0) * maxR;
        final pt = _axisPoint(i, radius);
        points.add(pt);
        if (i == 0) {
          dataPath.moveTo(pt.dx, pt.dy);
        } else {
          dataPath.lineTo(pt.dx, pt.dy);
        }
      }
      dataPath.close();

      final fillPaint = Paint()
        ..style = PaintingStyle.fill
        ..color = accentColor.withAlpha(64); // fill-opacity="0.25"
      canvas.drawPath(dataPath, fillPaint);

      final strokePaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0
        ..strokeJoin = StrokeJoin.round
        ..color = accentColor; // stroke="#818cf8"
      canvas.drawPath(dataPath, strokePaint);

      final dotPaint = Paint()
        ..style = PaintingStyle.fill
        ..color = accentColor;
      for (final pt in points) {
        canvas.drawCircle(pt, 4.0, dotPaint);
      }
    }

    for (var i = 0; i < axes.length; i++) {
      final axis = axes[i];
      final radius = (math.max(axis.volumeScore, 0.0) / 100.0) * maxR;

      if (axis.averageScore > 0) {
        final scorePoint = _axisPoint(i, radius + 16.0);
        final scorePainter = TextPainter(
          text: TextSpan(
            text: '★ ${formatStatsScore(axis.averageScore)}',
            style: TextStyle(
              fontFamily: 'Inter',
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: axisInk,
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();

        scorePainter.paint(
          canvas,
          Offset(
            scorePoint.dx - scorePainter.width / 2,
            scorePoint.dy - scorePainter.height / 2,
          ),
        );
      }

      final labelPoint = _axisPoint(i, maxR + 30.0);
      final localizedGenre = genreLabel(axis.genre, t, locale);

      final cos = math.cos(((i * 60 - 90) * math.pi) / 180.0);
      final labelPainter = TextPainter(
        text: TextSpan(
          text: localizedGenre,
          style: TextStyle(
            fontFamily: 'Inter',
            fontSize: 12,
            fontWeight: FontWeight.w400,
            color: axisInk,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();

      double labelX;
      if (cos.abs() < 0.35) {
        labelX = labelPoint.dx - labelPainter.width / 2; // middle
      } else if (cos > 0) {
        labelX = labelPoint.dx; // start
      } else {
        labelX = labelPoint.dx - labelPainter.width; // end
      }

      labelPainter.paint(
        canvas,
        Offset(labelX, labelPoint.dy - labelPainter.height / 2),
      );
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _RadarChartPainter oldDelegate) {
    if (oldDelegate.axes.length != axes.length) return true;
    for (var i = 0; i < axes.length; i++) {
      if (oldDelegate.axes[i].genre != axes[i].genre ||
          oldDelegate.axes[i].volumeScore != axes[i].volumeScore ||
          oldDelegate.axes[i].averageScore != axes[i].averageScore) {
        return true;
      }
    }
    return oldDelegate.locale != locale ||
        oldDelegate.accentColor != accentColor ||
        oldDelegate.gridColor != gridColor ||
        oldDelegate.axisInk != axisInk;
  }
}
