import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:newmsdcarcheive/core/constant/color.dart';

/// قياس ورسم نص بوكس التأشيرة الصوتية — نفس خط TextAnnotationOverlay.
class VoiceNotePdf {
  static const double fontSize = 18;
  static const String fontFamily = 'Arial';
  static const double lineHeight = 1.15;
  static const double overlayPadding = 8;
  static const double overlayBorder = 1;

  /// فراغ يسار الصندوق (النص يمين جوه البوكس).
  static const double wrapSlack = 24;

  static const Color burnRed = AppColor.pdfBurnRed;
  static const Color burnGreen = AppColor.pdfBurnGreen;
  static const Color burnBlue = AppColor.pdfBurnBlue;

  static TextStyle _style(double size, {Color color = Colors.red}) {
    return TextStyle(
      fontSize: size,
      fontFamily: fontFamily,
      fontWeight: AppColor.pdfAnnotationFontWeight,
      height: lineHeight,
      color: color,
    );
  }

  static StrutStyle _strut(double size) {
    return StrutStyle(
      fontSize: size,
      height: lineHeight,
      leading: 0,
      fontFamily: fontFamily,
      fontWeight: AppColor.pdfAnnotationFontWeight,
      forceStrutHeight: true,
    );
  }

  static Size measure(String text, {double scale = 1.0}) {
    final size = fontSize * (scale <= 0 ? 1.0 : scale);
    final painter = TextPainter(
      text: TextSpan(text: text, style: _style(size)),
      textAlign: TextAlign.right,
      textDirection: TextDirection.rtl,
      strutStyle: _strut(size),
    )..layout();
    return painter.size;
  }

  /// مقاس الصندوق على الشاشة: نص + padding + فراغ يسار (يطابق الـ overlay).
  static Size boxSize(String text, double scale) {
    final measured = measure(text, scale: scale);
    final chromeW = (overlayPadding + overlayBorder) * 2 + wrapSlack;
    final chromeH = (overlayPadding + overlayBorder) * 2 + 8;
    return Size(
      measured.width + chromeW,
      measured.height + chromeH,
    );
  }

  static String normalizeText(String text) {
    return text.trim().replaceAll(RegExp(r'\s+'), ' ');
  }

  /// تحريق الصندوق كامل من زاويته — زي مسار التوزيعات (من غير شفت contentOrigin).
  static Future<({Uint8List bytes, Size screenSize})?> renderBoxPng(
    String text, {
    double scale = 1.0,
    Color color = burnRed,
  }) async {
    const pixelRatio = 4.0;
    final s = scale <= 0 ? 1.0 : scale;
    final box = boxSize(text, s);
    final fontPx = fontSize * s * pixelRatio;
    final leftPad = (overlayPadding + wrapSlack) * pixelRatio;
    final topPad = overlayPadding * pixelRatio;

    final painter = TextPainter(
      text: TextSpan(text: text, style: _style(fontPx, color: color)),
      textAlign: TextAlign.right,
      textDirection: TextDirection.rtl,
      strutStyle: _strut(fontPx),
    )..layout();

    final imagePixelWidth = math.max(1, (box.width * pixelRatio).round());
    final imagePixelHeight = math.max(1, (box.height * pixelRatio).round());

    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    canvas.drawRect(
      Rect.fromLTWH(
        0,
        0,
        imagePixelWidth.toDouble(),
        imagePixelHeight.toDouble(),
      ),
      Paint()..color = Colors.transparent,
    );
    // نفس padding الشمال الكبير على الشاشة.
    // الرسم المتكرر يغمّق حافة التنعيم عشان التأشيرة تطلع مصمتة زي الويب.
    final textOffset = Offset(leftPad, topPad);
    for (var i = 0; i < 3; i++) {
      painter.paint(canvas, textOffset);
    }
    final picture = recorder.endRecording();
    final image = await picture.toImage(imagePixelWidth, imagePixelHeight);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    if (bytes == null) return null;
    return (
      bytes: bytes.buffer.asUint8List(),
      screenSize: box,
    );
  }
}
