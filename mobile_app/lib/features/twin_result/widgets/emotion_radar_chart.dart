import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../core/constants/cohort_flags.dart';
import '../../../core/theme/cosmic_theme.dart';

/// 5 eksenli karşılaştırmalı duygu radar grafiği (CustomPainter — 60 FPS).
class EmotionRadarChart extends StatelessWidget {
  const EmotionRadarChart({
    super.key,
    required this.userEmotions,
    required this.twinEmotions,
    this.size = 220,
  });

  final Map<String, double> userEmotions;
  final Map<String, double> twinEmotions;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            final maxW = constraints.maxWidth.isFinite
                ? constraints.maxWidth
                : (size + 84);
            final chartWidth = math.min(maxW, size + 84);
            final chartHeight = math.max(180.0, chartWidth * 0.78);
            return SizedBox(
              width: chartWidth,
              height: chartHeight,
              child: CustomPaint(
                painter: _RadarPainter(
                  userValues: EmotionAxes.keys
                      .map((k) => (userEmotions[k] ?? 0.0).clamp(0.0, 1.0))
                      .toList(growable: false),
                  twinValues: EmotionAxes.keys
                      .map((k) => (twinEmotions[k] ?? 0.0).clamp(0.0, 1.0))
                      .toList(growable: false),
                  labels: EmotionAxes.keys
                      .map((k) => EmotionAxes.labelsTr[k] ?? k)
                      .toList(growable: false),
                ),
              ),
            );
          },
        ),
        const SizedBox(height: 8),
        const Wrap(
          alignment: WrapAlignment.center,
          spacing: 18,
          runSpacing: 6,
          children: [
            _LegendDot(color: CosmicTheme.starGold, label: 'Senin Rüyan'),
            _LegendDot(
              color: CosmicTheme.cosmicCyan,
              label: 'Tarihsel Rüya İkizin',
            ),
          ],
        ),
        const SizedBox(height: 12),
        for (final key in EmotionAxes.keys)
          Padding(
            padding: const EdgeInsets.only(bottom: 7),
            child: _AxisBarRow(
              label: EmotionAxes.labelsTr[key] ?? key,
              userVal: (userEmotions[key] ?? 0.0).clamp(0.0, 1.0),
              twinVal: (twinEmotions[key] ?? 0.0).clamp(0.0, 1.0),
            ),
          ),
      ],
    );
  }
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Text(
          label,
          style: const TextStyle(fontSize: 11.5, color: Colors.white70),
        ),
      ],
    );
  }
}

class _AxisBarRow extends StatelessWidget {
  const _AxisBarRow({
    required this.label,
    required this.userVal,
    required this.twinVal,
  });

  final String label;
  final double userVal;
  final double twinVal;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: const TextStyle(fontSize: 11.5, color: Colors.white70),
              ),
            ),
            Text(
              '%${(userVal * 100).round()}',
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: CosmicTheme.starGold,
              ),
            ),
            const Text(
              '  /  ',
              style: TextStyle(fontSize: 10.5, color: CosmicTheme.mutedText),
            ),
            Text(
              '%${(twinVal * 100).round()}',
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: CosmicTheme.cosmicCyan,
              ),
            ),
          ],
        ),
        const SizedBox(height: 3),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: SizedBox(
            height: 6,
            child: Stack(
              children: [
                const ColoredBox(
                  color: Colors.white10,
                  child: SizedBox.expand(),
                ),
                FractionallySizedBox(
                  widthFactor: twinVal,
                  child: ColoredBox(
                    color: CosmicTheme.cosmicCyan.withValues(alpha: 0.65),
                    child: const SizedBox.expand(),
                  ),
                ),
                FractionallySizedBox(
                  widthFactor: userVal,
                  child: Align(
                    alignment: Alignment.topCenter,
                    child: Container(
                      height: 3,
                      color: CosmicTheme.starGold,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _RadarPainter extends CustomPainter {
  _RadarPainter({
    required this.userValues,
    required this.twinValues,
    required this.labels,
  });

  final List<double> userValues;
  final List<double> twinValues;
  final List<String> labels;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2 + 4);
    final radius = math.min(size.width - 104, size.height - 62) / 2;
    const sides = 5;

    final gridPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.12)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;

    // 4 eşmerkezli beşgen halka
    for (var ring = 1; ring <= 4; ring++) {
      final r = radius * (ring / 4.0);
      final path = Path();
      for (var i = 0; i < sides; i++) {
        final angle = -math.pi / 2 + (2 * math.pi * i / sides);
        final pt = Offset(
          center.dx + r * math.cos(angle),
          center.dy + r * math.sin(angle),
        );
        if (i == 0) {
          path.moveTo(pt.dx, pt.dy);
        } else {
          path.lineTo(pt.dx, pt.dy);
        }
      }
      path.close();
      canvas.drawPath(path, gridPaint);
    }

    // Merkezden köşelere eksen çizgileri ve etiketler
    for (var i = 0; i < sides; i++) {
      final angle = -math.pi / 2 + (2 * math.pi * i / sides);
      final end = Offset(
        center.dx + radius * math.cos(angle),
        center.dy + radius * math.sin(angle),
      );
      canvas.drawLine(center, end, gridPaint);

      final labelOffset = Offset(
        center.dx + (radius + 28) * math.cos(angle),
        center.dy + (radius + 20) * math.sin(angle),
      );
      final tp = TextPainter(
        text: TextSpan(
          text: labels[i].replaceAll(' / ', '\n'),
          style: const TextStyle(
            fontSize: 10,
            height: 1.15,
            color: CosmicTheme.mutedText,
            fontWeight: FontWeight.w500,
          ),
        ),
        textAlign: TextAlign.center,
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: 72);
      tp.paint(
        canvas,
        Offset(labelOffset.dx - tp.width / 2, labelOffset.dy - tp.height / 2),
      );
    }

    // Tarihsel Rüya İkizi çokgeni (Camgöbeği)
    _drawDataPolygon(
      canvas,
      center,
      radius,
      twinValues,
      CosmicTheme.cosmicCyan,
      fillAlpha: 0.20,
      strokeWidth: 2.0,
    );

    // Kullanıcının rüyası çokgeni (Altın)
    _drawDataPolygon(
      canvas,
      center,
      radius,
      userValues,
      CosmicTheme.starGold,
      fillAlpha: 0.28,
      strokeWidth: 2.3,
    );
  }

  void _drawDataPolygon(
    Canvas canvas,
    Offset center,
    double radius,
    List<double> values,
    Color color, {
    required double fillAlpha,
    required double strokeWidth,
  }) {
    final path = Path();
    final points = <Offset>[];
    const sides = 5;
    for (var i = 0; i < sides; i++) {
      final v = values[i].clamp(0.05, 1.0);
      final angle = -math.pi / 2 + (2 * math.pi * i / sides);
      final pt = Offset(
        center.dx + radius * v * math.cos(angle),
        center.dy + radius * v * math.sin(angle),
      );
      points.add(pt);
      if (i == 0) {
        path.moveTo(pt.dx, pt.dy);
      } else {
        path.lineTo(pt.dx, pt.dy);
      }
    }
    path.close();

    final fillPaint = Paint()
      ..color = color.withValues(alpha: fillAlpha)
      ..style = PaintingStyle.fill;
    final strokePaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth;
    final dotPaint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;

    canvas.drawPath(path, fillPaint);
    canvas.drawPath(path, strokePaint);
    for (final pt in points) {
      canvas.drawCircle(pt, 3.6, dotPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _RadarPainter oldDelegate) {
    for (var i = 0; i < userValues.length; i++) {
      if (userValues[i] != oldDelegate.userValues[i] ||
          twinValues[i] != oldDelegate.twinValues[i]) {
        return true;
      }
    }
    return false;
  }
}
