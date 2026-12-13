import 'dart:math' as math;
import 'dart:ui';

import 'package:syncfusion_flutter_pdf/pdf.dart';
import 'package:syncfusion_flutter_pdf/src/pdf/implementation/graphics/pdf_graphics.dart'
    show PdfGraphicsHelper;
import 'package:syncfusion_flutter_pdf/src/pdf/implementation/pages/pdf_page.dart'
    show PdfPageHelper;
import 'package:syncfusion_flutter_pdf/src/pdf/implementation/primitives/pdf_array.dart'
    show PdfArray;
import 'package:syncfusion_flutter_pdf/src/pdf/implementation/primitives/pdf_number.dart'
    show PdfNumber;

/// يطابق رسم التوقيع والتأشيرة والتوزيع والقلم مع الصفحة المعروضة.
///
/// صندوق الصفحة أربعة أرقام [يسار، أسفل، يمين، أعلى] بأي ترتيب أو إزاحة.
/// التصحيح يحوّلها كلها إلى أصل أعلى-يسار ومقاس موجب قبل الحرق.
class PdfPageBurnFrame {
  PdfPageBurnFrame._(this.graphics, this.visualSize, this._state);

  final PdfGraphics graphics;
  final Size visualSize;
  PdfGraphicsState? _state;

  /// مقاس الصفحة الظاهر، موجب، من غير قلب المحاور. للتخطيط على الشاشة.
  static Size displayedPageSize(PdfPage page) {
    final box = _visibleBox(page);
    if (box == null || box.visual.width <= 0 || box.visual.height <= 0) {
      return Size(page.size.width.abs(), page.size.height.abs());
    }
    return box.visual;
  }

  static PdfPageBurnFrame begin(PdfPage page) {
    final graphics = page.graphics;
    final rotation = page.rotation;
    final fix = _boxFix(page, graphics);
    final needsTranslate = fix.delta.distance > 0.05;
    final needsState =
        rotation != PdfPageRotateAngle.rotateAngle0 || needsTranslate;
    if (!needsState) {
      return PdfPageBurnFrame._(graphics, fix.visual, null);
    }

    final state = graphics.save();
    if (needsTranslate) {
      graphics.translateTransform(fix.delta.dx, fix.delta.dy);
      print(
        '[BURN-DIAG] boxCorrection '
        'raw=[${fix.raw}] '
        'delta=(${fix.delta.dx.toStringAsFixed(2)},${fix.delta.dy.toStringAsFixed(2)}) '
        'visual=${fix.visual.width.toStringAsFixed(2)}x${fix.visual.height.toStringAsFixed(2)}',
      );
    }

    if (rotation == PdfPageRotateAngle.rotateAngle0) {
      return PdfPageBurnFrame._(graphics, fix.visual, state);
    }

    final raw = fix.visual;
    final Size visual;
    if (rotation == PdfPageRotateAngle.rotateAngle90) {
      graphics.translateTransform(0, raw.height);
      graphics.rotateTransform(-90);
      visual = Size(raw.height, raw.width);
    } else if (rotation == PdfPageRotateAngle.rotateAngle180) {
      graphics.translateTransform(raw.width, raw.height);
      graphics.rotateTransform(-180);
      visual = raw;
    } else if (rotation == PdfPageRotateAngle.rotateAngle270) {
      graphics.translateTransform(raw.width, 0);
      graphics.rotateTransform(-270);
      visual = Size(raw.height, raw.width);
    } else {
      graphics.restore(state);
      return PdfPageBurnFrame._(graphics, raw, null);
    }

    print(
      '[PDF-ROTATION][BURN] rotation=$rotation '
      'raw=${raw.width.toStringAsFixed(1)}x${raw.height.toStringAsFixed(1)} '
      'visual=${visual.width.toStringAsFixed(1)}x${visual.height.toStringAsFixed(1)}',
    );
    return PdfPageBurnFrame._(graphics, visual, state);
  }

  static Future<T> run<T>(
    PdfPage page,
    Future<T> Function(PdfGraphics graphics, Size visualSize) draw,
  ) async {
    final frame = begin(page);
    try {
      return await draw(frame.graphics, frame.visualSize);
    } finally {
      frame.end();
    }
  }

  void end() {
    final state = _state;
    if (state == null) return;
    _state = null;
    graphics.restore(state);
  }

  /// الفرق بين نقل Syncfusion والنقل الذي يضع (0,0) عند أعلى يسار الجزء الظاهر.
  static _BoxFix _boxFix(PdfPage page, PdfGraphics graphics) {
    final helper = PdfGraphicsHelper.getHelper(graphics);
    final canvas = graphics.size;
    final bound = helper.mediaBoxUpperRightBound ?? 0;
    final attached = _boxFromArray(helper.cropBox);
    if (attached != null) {
      final applied = _appliedWithCrop(helper.cropBox!, canvas, bound);
      return _BoxFix(
        delta: Offset(
          attached.xMin - applied.dx,
          -attached.yMax - applied.dy,
        ),
        visual: _positiveSize(attached.visual, page),
        raw: attached.label,
      );
    }

    if (_syncfusionNormalizedNegativeCrop(page)) {
      return _BoxFix(
        delta: Offset.zero,
        visual: _positiveSize(
          Size(canvas.width.abs(), canvas.height.abs()),
          page,
        ),
        raw: 'negative-normalized',
      );
    }

    final media = _boxFromArray(_lookupBox(page, 'MediaBox'));
    if (media == null) {
      return _BoxFix(
        delta: Offset.zero,
        visual: _positiveSize(page.size, page),
        raw: 'none',
      );
    }
    final applied = _appliedTranslateOnly(bound, canvas);
    return _BoxFix(
      delta: Offset(media.xMin - applied.dx, -media.yMax - applied.dy),
      visual: _positiveSize(media.visual, page),
      raw: media.label,
    );
  }

  /// نفس فرع Syncfusion لما صندوق القص متعيّن على الرسم.
  static Offset _appliedWithCrop(PdfArray crop, Size canvas, double bound) {
    final cropX = _boxNumber(crop, 0);
    final cropY = _boxNumber(crop, 1);
    final cropRight = _boxNumber(crop, 2);
    final cropTop = _boxNumber(crop, 3);
    if (cropX == null ||
        cropY == null ||
        cropRight == null ||
        cropTop == null) {
      return _appliedTranslateOnly(bound, canvas);
    }
    if (cropX != 0 ||
        cropY != 0 ||
        canvas.width == cropRight ||
        canvas.height == cropTop) {
      return Offset(cropX, -cropTop);
    }
    return _appliedTranslateOnly(bound, canvas);
  }

  static Offset _appliedTranslateOnly(double bound, Size canvas) {
    if (bound == -canvas.height) return Offset.zero;
    if (bound == canvas.height || bound == 0) {
      return Offset(0, -canvas.height);
    }
    return Offset(0, -bound);
  }

  /// Syncfusion بيتعامل مع بعض الصناديق السالبة كصفحة موجبة من غير ما نعيد تحريكها.
  static bool _syncfusionNormalizedNegativeCrop(PdfPage page) {
    final crop = _lookupBox(page, 'CropBox');
    if (crop == null || crop.count < 4) return false;
    final cropX = _boxNumber(crop, 0);
    final cropY = _boxNumber(crop, 1);
    final cropRight = _boxNumber(crop, 2);
    final cropTop = _boxNumber(crop, 3);
    if (cropX == null ||
        cropY == null ||
        cropRight == null ||
        cropTop == null) {
      return false;
    }
    if (cropX >= 0 && cropY >= 0 && cropRight >= 0 && cropTop >= 0) {
      return false;
    }
    final width = page.size.width.abs().floor();
    final height = page.size.height.abs().floor();
    return cropY.abs().floor() == height && cropX.abs().floor() == width;
  }

  static _PageBox? _visibleBox(PdfPage page) {
    return _boxFromArray(_lookupBox(page, 'CropBox')) ??
        _boxFromArray(_lookupBox(page, 'MediaBox'));
  }

  static PdfArray? _lookupBox(PdfPage page, String key) {
    final dict = PdfPageHelper.getHelper(page).dictionary;
    if (dict == null) return null;
    final value = dict.getValue(key, 'Parent');
    if (value is PdfArray && value.count >= 4) return value;
    return null;
  }

  static _PageBox? _boxFromArray(PdfArray? array) {
    if (array == null || array.count < 4) return null;
    final left = _boxNumber(array, 0);
    final bottom = _boxNumber(array, 1);
    final right = _boxNumber(array, 2);
    final top = _boxNumber(array, 3);
    if (left == null || bottom == null || right == null || top == null) {
      return null;
    }
    return _PageBox(left, bottom, right, top);
  }

  static double? _boxNumber(PdfArray box, int index) {
    final value = box[index];
    if (value is PdfNumber && value.value != null) {
      return value.value!.toDouble();
    }
    return null;
  }

  static Size _positiveSize(Size size, PdfPage page) {
    final width = size.width.abs();
    final height = size.height.abs();
    if (width <= 0 || height <= 0) {
      return Size(page.size.width.abs(), page.size.height.abs());
    }
    return Size(width, height);
  }
}

class _PageBox {
  _PageBox(this.left, this.bottom, this.right, this.top);

  final double left;
  final double bottom;
  final double right;
  final double top;

  double get xMin => math.min(left, right);
  double get xMax => math.max(left, right);
  double get yMin => math.min(bottom, top);
  double get yMax => math.max(bottom, top);

  Size get visual => Size(xMax - xMin, yMax - yMin);

  String get label =>
      '${left.toStringAsFixed(2)} ${bottom.toStringAsFixed(2)} '
      '${right.toStringAsFixed(2)} ${top.toStringAsFixed(2)}';
}

class _BoxFix {
  _BoxFix({required this.delta, required this.visual, required this.raw});

  final Offset delta;
  final Size visual;
  final String raw;
}
