import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart' as pdf;

/// رسم وتنعيم خطوط القلم (وارد + صادر).
class StrokeRendering {
  static const double defaultMinPointSpacing = 0.8;

  /// يضيف نقاطاً وسيطة لتقليل التقطيع عند الحفظ على PDF.
  static List<Offset> densifyPoints(
    List<Offset> points, {
    double minSpacing = defaultMinPointSpacing,
  }) {
    if (points.length < 2) return List<Offset>.from(points);

    final result = <Offset>[points.first];
    for (var i = 1; i < points.length; i++) {
      final from = result.last;
      final to = points[i];
      final distance = (to - from).distance;
      if (distance <= minSpacing) {
        result.add(to);
        continue;
      }
      final steps = math.max(1, (distance / minSpacing).ceil());
      for (var step = 1; step <= steps; step++) {
        final t = step / steps;
        result.add(Offset(
          from.dx + (to.dx - from.dx) * t,
          from.dy + (to.dy - from.dy) * t,
        ));
      }
    }
    return result;
  }

  /// رسم خط ناعم على PDF — مسار Bezier واحد خفيف (بدون آلاف الشرائح).
  static void drawSmoothStrokeOnPdf(
    pdf.PdfGraphics graphics,
    List<Offset> points,
    pdf.PdfPen pen,
  ) {
    if (points.isEmpty) return;
    if (points.length == 1) {
      graphics.drawLine(pen, points.first, points.first);
      return;
    }
    if (points.length == 2) {
      graphics.drawLine(pen, points[0], points[1]);
      return;
    }

    final path = pdf.PdfPath(pen: pen);
    var current = points.first;

    for (var i = 0; i < points.length - 2; i++) {
      final control = points[i + 1];
      final end = Offset(
        (points[i + 1].dx + points[i + 2].dx) / 2,
        (points[i + 1].dy + points[i + 2].dy) / 2,
      );
      _addQuadraticToPdfPath(path, current, control, end);
      current = end;
    }

    _addQuadraticToPdfPath(
      path,
      current,
      points[points.length - 2],
      points.last,
    );

    graphics.drawPath(path, pen: pen);
  }

  static void _addQuadraticToPdfPath(
    pdf.PdfPath path,
    Offset start,
    Offset control,
    Offset end,
  ) {
    final cp1 = Offset(
      start.dx + 2 / 3 * (control.dx - start.dx),
      start.dy + 2 / 3 * (control.dy - start.dy),
    );
    final cp2 = Offset(
      end.dx + 2 / 3 * (control.dx - end.dx),
      end.dy + 2 / 3 * (control.dy - end.dy),
    );
    path.addBezier(start, cp1, cp2, end);
  }

  static Path _buildSmoothStrokePath(List<Offset> points) {
    final path = Path()..moveTo(points.first.dx, points.first.dy);
    for (var i = 0; i < points.length - 2; i++) {
      final p1 = points[i + 1];
      final end = Offset(
        (points[i + 1].dx + points[i + 2].dx) / 2,
        (points[i + 1].dy + points[i + 2].dy) / 2,
      );
      path.quadraticBezierTo(p1.dx, p1.dy, end.dx, end.dy);
    }
    final secondLast = points[points.length - 2];
    final last = points.last;
    path.quadraticBezierTo(
      secondLast.dx,
      secondLast.dy,
      last.dx,
      last.dy,
    );
    return path;
  }

  /// رسم خط ناعم على الـ canvas (منحنيات Bezier بين النقاط).
  static void drawSmoothStroke(
      Canvas canvas, List<Offset> points, Paint paint) {
    if (points.isEmpty) return;

    if (points.length == 1) {
      canvas.drawCircle(
        points.first,
        paint.strokeWidth / 2,
        paint..style = PaintingStyle.fill,
      );
      return;
    }

    if (points.length == 2) {
      canvas.drawLine(
          points[0], points[1], paint..style = PaintingStyle.stroke);
      return;
    }

    final path = _buildSmoothStrokePath(points);

    final strokePaint = Paint()
      ..color = paint.color
      ..strokeWidth = paint.strokeWidth
      ..strokeCap = paint.strokeCap
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke
      ..isAntiAlias = true
      ..blendMode = paint.blendMode;

    canvas.drawPath(path, strokePaint);
  }
}
