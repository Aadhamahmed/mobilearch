import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:newmsdcarcheive/core/constant/color.dart';

/// Logs for tracing signature-with-date placement (filter logcat by `[SIG-DATE]`).
void logSignatureDate(String message, [Map<String, dynamic>? fields]) {
  if (fields == null || fields.isEmpty) {
    debugPrint('[SIG-DATE] $message');
    return;
  }
  final parts = fields.entries.map((e) => '${e.key}=${e.value}').join(' ');
  debugPrint('[SIG-DATE] $message | $parts');
}

String toEgyptianArabicDigits(String input) {
  const western = '0123456789';
  const eastern = '٠١٢٣٤٥٦٧٨٩';
  return input.split('').map((char) {
    final index = western.indexOf(char);
    return index >= 0 ? eastern[index] : char;
  }).join();
}

String formatTodaySignatureDate([DateTime? now]) {
  final value = now ?? DateTime.now();
  final western =
      '${value.year}/${value.month.toString().padLeft(2, '0')}/${value.day.toString().padLeft(2, '0')}';
  return toEgyptianArabicDigits(western);
}

Color resolveSignatureDateColor(Color? preferred) =>
    AppColor.migrateLegacyInk(preferred ?? Colors.black);

/// مواصفات خط نص التاريخ تحت التوقيع — نفس الأصل (Arial Bold, 18).
const String signatureDateFontFamily = 'Arial';
const double signatureDateFixedFontSize = 18.0;
const FontWeight signatureDateFontWeight = FontWeight.bold;

/// تقريب بين الخانات. 1 = المسافة الأصلية.
double signatureDateGlyphAdvance = 0.76;

/// حد خفيف فوق الـ Bold عشان التخانة تزيد قليل. بيتناسب مع حجم الخط.
const double signatureDateOutlineWidth = 0.35;

TextStyle _dateFillStyle(Color color, double fontSize) => TextStyle(
      color: color,
      fontSize: fontSize,
      fontWeight: signatureDateFontWeight,
      fontFamily: signatureDateFontFamily,
    );

TextStyle _dateStrokeStyle(TextStyle fill) {
  final fontSize = fill.fontSize ?? signatureDateFixedFontSize;
  final color = fill.color ?? Colors.black;
  return TextStyle(
    fontSize: fontSize,
    fontWeight: fill.fontWeight,
    fontFamily: fill.fontFamily,
    foreground: Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth =
          signatureDateOutlineWidth * (fontSize / signatureDateFixedFontSize)
      ..strokeJoin = StrokeJoin.round
      ..color = color,
  );
}

class _DateGlyphRun {
  _DateGlyphRun._(this._glyphs, this.width, this.height);

  final List<({TextPainter fill, TextPainter stroke, double advance})> _glyphs;
  final double width;
  final double height;

  factory _DateGlyphRun(String text, TextStyle style) {
    final chars = text.characters.toList();
    final strokeStyle = _dateStrokeStyle(style);
    final glyphs = <({TextPainter fill, TextPainter stroke, double advance})>[];
    var width = 0.0;
    var height = 0.0;
    for (var i = 0; i < chars.length; i++) {
      final fill = TextPainter(
        text: TextSpan(text: chars[i], style: style),
        textDirection: TextDirection.ltr,
      )..layout();
      final stroke = TextPainter(
        text: TextSpan(text: chars[i], style: strokeStyle),
        textDirection: TextDirection.ltr,
      )..layout();
      final isLast = i == chars.length - 1;
      final advance = isLast ? fill.width : fill.width * signatureDateGlyphAdvance;
      glyphs.add((fill: fill, stroke: stroke, advance: advance));
      width += advance;
      if (fill.height > height) height = fill.height;
    }
    return _DateGlyphRun._(glyphs, width, height);
  }

  void paint(Canvas canvas, Offset offset) {
    var x = offset.dx;
    for (final glyph in _glyphs) {
      glyph.stroke.paint(canvas, Offset(x, offset.dy));
      x += glyph.advance;
    }
    x = offset.dx;
    for (final glyph in _glyphs) {
      glyph.fill.paint(canvas, Offset(x, offset.dy));
      x += glyph.advance;
    }
  }
}

class _DateGlyphPainter extends CustomPainter {
  _DateGlyphPainter(this.run);

  final _DateGlyphRun run;

  @override
  void paint(Canvas canvas, Size size) => run.paint(canvas, Offset.zero);

  @override
  bool shouldRepaint(covariant _DateGlyphPainter oldDelegate) => true;
}

double resolveSignatureDateStrokeWidth(double? stored,
    {double fallback = 10.0}) {
  final value = stored ?? fallback;
  return value.clamp(4.0, 34.0);
}

double signatureDateFontSize({
  double? strokeWidth,
  double? signatureDisplayHeight,
}) {
  return signatureDateFixedFontSize;
}

/// Height of the on-screen date row (outer `top: 4` + label padding + text).
double signatureDateRowHeight({
  double? dateStrokeWidth,
  String? dateText,
}) {
  final metrics = _signatureDateTextMetrics(
    dateStrokeWidth: dateStrokeWidth,
    dateText: dateText,
  );
  return metrics.outerTopPad + metrics.innerTopPad + metrics.run.height;
}

({
  double fontSize,
  double outerTopPad,
  double innerTopPad,
  _DateGlyphRun run,
}) _signatureDateTextMetrics({
  double? dateStrokeWidth,
  String? dateText,
}) {
  const fontSize = signatureDateFixedFontSize;
  final text = dateText ?? formatTodaySignatureDate();
  final run = _DateGlyphRun(text, _dateFillStyle(Colors.black, fontSize));
  return (
    fontSize: fontSize,
    outerTopPad: 4.0,
    innerTopPad: fontSize * 0.1,
    run: run,
  );
}

/// Screen placement box: signature image area + optional date row below.
Size signatureOnScreenDisplaySize({
  required double width,
  required bool withDate,
  double? dateStrokeWidth,
  double signatureAspectRatio = 0.45,
}) {
  final signatureHeight = width * signatureAspectRatio;
  if (!withDate) return Size(width, signatureHeight);
  return Size(
    width,
    signatureHeight + signatureDateRowHeight(dateStrokeWidth: dateStrokeWidth),
  );
}

/// شارة «بتاريخ» — نص داخل كونتينر بزوايا مدورة.
Widget signatureWithDateBadge({
  Color? backgroundColor,
  double fontSize = 10,
  EdgeInsetsGeometry? padding,

  /// يمنع خروج الشارة عن عرض الكارد.
  double? maxWidth,
}) {
  final resolvedPadding = padding ??
      EdgeInsets.symmetric(
        horizontal: (fontSize * 0.45).clamp(3.0, 8.0),
        vertical: (fontSize * 0.2).clamp(1.5, 3.0),
      );
  Widget badge = Container(
    padding: resolvedPadding,
    decoration: BoxDecoration(
      color: backgroundColor ?? Colors.blue.shade700,
      borderRadius: BorderRadius.circular(8),
      border: Border.all(color: Colors.white, width: 1.2),
      boxShadow: [
        BoxShadow(
          color: Colors.black.withValues(alpha: 0.14),
          blurRadius: 3,
          offset: const Offset(0, 1),
        ),
      ],
    ),
    alignment: Alignment.center,
    child: Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Icon(
          Icons.calendar_today_rounded,
          size: (fontSize * 1.0).clamp(9.0, 14.0),
          color: Colors.white,
        ),
        SizedBox(width: (fontSize * 0.25).clamp(2.0, 4.0)),
        Text(
          'بتاريخ',
          textAlign: TextAlign.center,
          maxLines: 1,
          softWrap: false,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: Colors.white,
            fontSize: fontSize,
            fontWeight: FontWeight.w700,
            fontFamily: signatureDateFontFamily,
            height: 1.1,
          ),
        ),
      ],
    ),
  );
  if (maxWidth != null && maxWidth > 0) {
    badge = ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth),
      child: badge,
    );
  }
  return badge;
}

/// تقدير ارتفاع شارة «بتاريخ» لضبط موضعها فوق الكارد.
double signatureWithDateBadgeHeight({double fontSize = 10}) =>
    fontSize * 1.1 + (fontSize * 0.4).clamp(3.0, 6.0) + 3;

/// نصف الشارة فوق الكارد ونصفها داخله — منتصف الحافة العلوية.
Widget signatureWithDateCardBadge({
  Color? backgroundColor,
  double fontSize = 10,

  /// للتوافق مع الاستدعاءات القديمة؛ يُستخدم كارتفاع تقديري للموضع.
  double? size,
  double? maxWidth,
}) {
  final badgeHeight = size ?? signatureWithDateBadgeHeight(fontSize: fontSize);
  return Positioned(
    top: -badgeHeight / 2,
    left: 0,
    right: 0,
    child: Center(
      child: signatureWithDateBadge(
        backgroundColor: backgroundColor,
        fontSize: fontSize,
        maxWidth: maxWidth,
      ),
    ),
  );
}

/// زر على زاوية علوية للكارد — نصفه خارج الحافة (يسار أو يمين).
Widget signatureCardTopCornerAction({
  required double horizontalInset,
  required double size,
  required bool alignRight,
  required Widget child,
}) {
  return Positioned(
    top: -size / 2,
    left: alignRight ? null : horizontalInset - size / 2,
    right: alignRight ? horizontalInset - size / 2 : null,
    child: child,
  );
}

Widget buildSignatureDateLabel({
  double? strokeWidth,
  Color? color,
  String? dateText,
  TextAlign textAlign = TextAlign.center,
}) {
  final resolvedColor = resolveSignatureDateColor(color);
  const fontSize = signatureDateFixedFontSize;
  final text = dateText ?? formatTodaySignatureDate();
  final run = _DateGlyphRun(text, _dateFillStyle(resolvedColor, fontSize));
  return Padding(
    padding: EdgeInsets.only(
      top: fontSize * 0.1,
      left: fontSize * 0.25,
      right: fontSize * 0.25,
    ),
    child: CustomPaint(
      size: Size(run.width, run.height),
      painter: _DateGlyphPainter(run),
    ),
  );
}

void _drawImageBoxFitContain(
  Canvas canvas,
  ui.Image image,
  Rect dst,
) {
  final srcSize = Size(image.width.toDouble(), image.height.toDouble());
  if (srcSize.width <= 0 || srcSize.height <= 0 || dst.isEmpty) return;
  final fitted = applyBoxFit(BoxFit.contain, srcSize, dst.size);
  final input = Alignment.center.inscribe(fitted.source, Offset.zero & srcSize);
  final output = Alignment.center.inscribe(fitted.destination, dst);
  final paint = Paint()
    ..filterQuality = FilterQuality.high
    ..isAntiAlias = true;
  canvas.drawImageRect(image, input, output, paint);
  // Double-draw to strengthen alpha on antialiased pen stroke borders so it never looks washed-out/faint on white PDF
  canvas.drawImageRect(image, input, output, paint);
}

/// Rasterize the on-screen signature column (image `BoxFit.contain` ± date).
/// Same visual path as the draggable overlay — no stroke outline on the date.
///
/// Tab pages: pass [imageBox] only (date grows height below).
/// Fullscreen: pass [fixedOuterBox] so image+date fit inside the display size.
///
/// Width may grow past [imageBox] so Arial date glyphs / pen strokes are not
/// clipped — callers should center the extra width when placing on the PDF.
Future<({Uint8List bytes, Size screenSize})?> renderSignatureOverlayPng({
  required Uint8List signatureBytes,
  required Size imageBox,
  required bool withDate,
  Color? dateColor,
  double? dateStrokeWidth,
  String? dateText,
  Size? fixedOuterBox,
  double pixelRatio = 4.0,
}) async {
  if (imageBox.width <= 0 || imageBox.height <= 0) return null;
  final pr = pixelRatio <= 0 ? 3.0 : pixelRatio;
  final signatureImage = await _decodeUiImage(signatureBytes);
  final color = resolveSignatureDateColor(dateColor);

  /// هامش يمين/شمال عشان أطراف التوقيع وأرقام التاريخ متتقصّش.
  const edgePad = 8.0;

  double imageAreaH = imageBox.height;
  late final Size screenSize;
  _DateGlyphRun? datePainter;
  double outerTopPad = 0;
  double innerTopPad = 0;
  var hPad = edgePad;

  if (withDate) {
    final metrics = _signatureDateTextMetrics(
      dateStrokeWidth: dateStrokeWidth,
      dateText: dateText,
    );
    datePainter = _DateGlyphRun(
      dateText ?? formatTodaySignatureDate(),
      _dateFillStyle(color, metrics.fontSize),
    );
    outerTopPad = metrics.outerTopPad;
    innerTopPad = metrics.innerTopPad;
    final dateBlockH = outerTopPad + innerTopPad + datePainter.height;
    if (fixedOuterBox != null &&
        fixedOuterBox.width > 0 &&
        fixedOuterBox.height > 0) {
      // Fullscreen: احتفظ بالحجم الخارجي وضيّق الهامش جوّه الصندوق.
      screenSize = fixedOuterBox;
      imageAreaH = math.max(1.0, fixedOuterBox.height - dateBlockH);
      hPad = math.min(edgePad, math.max(2.0, screenSize.width * 0.06));
    } else {
      final contentW = math.max(imageBox.width, datePainter.width);
      screenSize = Size(contentW + hPad * 2, imageBox.height + dateBlockH);
    }
  } else if (fixedOuterBox != null &&
      fixedOuterBox.width > 0 &&
      fixedOuterBox.height > 0) {
    screenSize = fixedOuterBox;
    imageAreaH = fixedOuterBox.height;
    hPad = math.min(edgePad, math.max(2.0, screenSize.width * 0.06));
  } else {
    screenSize = Size(imageBox.width + hPad * 2, imageBox.height);
  }

  final imagePixelWidth = math.max(1, (screenSize.width * pr).round());
  final imagePixelHeight = math.max(1, (screenSize.height * pr).round());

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

  final innerW = math.max(1.0, screenSize.width - hPad * 2);
  final imageDst = Rect.fromLTWH(
    hPad * pr,
    0,
    innerW * pr,
    imageAreaH * pr,
  );
  _drawImageBoxFitContain(canvas, signatureImage, imageDst);

  if (withDate && datePainter != null) {
    final maxTextW = innerW * pr;
    final dateLabel = dateText ?? formatTodaySignatureDate();
    var paintFont = signatureDateFixedFontSize * pr;
    var fillPainter = _DateGlyphRun(dateLabel, _dateFillStyle(color, paintFont));
    // في الصندوق الثابت: صغّر الخط لو التاريخ أعرض من المساحة المتاحة.
    while (fillPainter.width > maxTextW + 0.5 && paintFont > 8.0 * pr) {
      paintFont *= 0.92;
      fillPainter = _DateGlyphRun(dateLabel, _dateFillStyle(color, paintFont));
    }
    final textX = ((screenSize.width * pr) - fillPainter.width) / 2;
    final textY = (imageAreaH + outerTopPad + innerTopPad) * pr;
    fillPainter.paint(canvas, Offset(textX, textY));
  }

  final image =
      await recorder.endRecording().toImage(imagePixelWidth, imagePixelHeight);
  final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
  if (bytes == null) return null;

  logSignatureDate('renderSignatureOverlayPng', {
    'withDate': withDate,
    'screenW': screenSize.width.toStringAsFixed(1),
    'screenH': screenSize.height.toStringAsFixed(1),
    'imageBoxW': imageBox.width.toStringAsFixed(1),
    'hPad': hPad.toStringAsFixed(1),
    'pxW': imagePixelWidth,
    'pxH': imagePixelHeight,
  });

  return (bytes: bytes.buffer.asUint8List(), screenSize: screenSize);
}

/// Legacy: compose date onto raw signature pixels (prefer [renderSignatureOverlayPng]).
Future<Uint8List> signatureBytesForPdfBurn({
  required Uint8List signatureBytes,
  required bool withDate,
  Color? dateColor,
  double? dateStrokeWidth,
  String? dateText,
}) async {
  logSignatureDate('signatureBytesForPdfBurn', {
    'withDate': withDate,
    'strokeWidth': dateStrokeWidth,
    'color': dateColor?.value,
    'bytesLen': signatureBytes.length,
  });
  if (!withDate) return signatureBytes;
  final result = await appendDateBelowSignature(
    signatureBytes: signatureBytes,
    color: resolveSignatureDateColor(dateColor),
    strokeWidth: resolveSignatureDateStrokeWidth(dateStrokeWidth),
    dateText: dateText,
  );
  logSignatureDate('signatureBytesForPdfBurn composed', {
    'outBytesLen': result.length,
  });
  return result;
}

Future<ui.Image> _decodeUiImage(Uint8List bytes) async {
  final codec = await ui.instantiateImageCodec(bytes);
  final frame = await codec.getNextFrame();
  return frame.image;
}

Future<Uint8List> mergeTransparentSignatureLayers({
  required Uint8List backgroundBytes,
  required Uint8List overlayBytes,
  required int width,
  required int height,
}) async {
  final bg = await _decodeUiImage(backgroundBytes);
  final fg = await _decodeUiImage(overlayBytes);
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  final rect = Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble());

  canvas.drawImageRect(
    bg,
    Rect.fromLTWH(0, 0, bg.width.toDouble(), bg.height.toDouble()),
    rect,
    Paint(),
  );
  canvas.drawImageRect(
    fg,
    Rect.fromLTWH(0, 0, fg.width.toDouble(), fg.height.toDouble()),
    rect,
    Paint(),
  );

  final image = await recorder
      .endRecording()
      .toImage(width.clamp(1, 10000), height.clamp(1, 10000));
  final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
  return bytes!.buffer.asUint8List();
}

Future<Uint8List> appendDateBelowSignature({
  required Uint8List signatureBytes,
  required Color color,
  required double strokeWidth,
  String? dateText,
}) async {
  final signatureImage = await _decodeUiImage(signatureBytes);
  final text = dateText ?? formatTodaySignatureDate();
  const fontSize = signatureDateFixedFontSize;
  final gap = fontSize * 0.15;
  final horizontalPadding = fontSize * 0.4;
  final verticalPadding = fontSize * 0.25;

  final textPainter = _DateGlyphRun(text, _dateFillStyle(color, fontSize));
  final width = math.max(
        signatureImage.width.toDouble(),
        textPainter.width,
      ) +
      horizontalPadding * 2;
  final height =
      signatureImage.height + textPainter.height + gap + verticalPadding * 2;

  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);

  final imageX = (width - signatureImage.width) / 2;
  final imageY = verticalPadding;
  canvas.drawImage(
    signatureImage,
    Offset(imageX, imageY),
    Paint(),
  );

  final textX = (width - textPainter.width) / 2;
  final textY = imageY + signatureImage.height + gap;
  textPainter.paint(canvas, Offset(textX, textY));

  final image = await recorder
      .endRecording()
      .toImage(width.ceil().clamp(1, 10000), height.ceil().clamp(1, 10000));
  final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
  return bytes!.buffer.asUint8List();
}
