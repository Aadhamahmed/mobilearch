import 'dart:async';
import 'package:flutter/material.dart';
import 'package:newmsdcarcheive/core/constant/color.dart';
import 'package:newmsdcarcheive/view/widgets/document_detail/voice_note_pdf.dart';
import 'package:newmsdcarcheive/view/widgets/voice_to_text_button.dart';

String? distributionSectionHeaderWord(String line) {
  if (line.contains('معلومية')) return 'معلومية';
  if (line.contains('أساسى') || line.contains('أساسي')) return 'أساسى';
  return null;
}

/// مسافة RTL ثابتة: 6 لأساسى و6 لمعلومية — نفس العدد على الشاشة والتحريق.
String distributionBranchIndent(String headerWord, double _) {
  const malomya = 6;
  const asasy = 6;
  return '\u00A0' * (headerWord.contains('معلومية') ? malomya : asasy);
}

class TextAnnotationOverlay extends StatefulWidget {
  final String text;
  final Offset position;
  final double scale;
  final double width;
  final double height;
  final bool isDragging;
  final GestureScaleStartCallback onScaleStart;
  final GestureScaleUpdateCallback onScaleUpdate;
  final GestureScaleEndCallback onScaleEnd;
  final String? managerLevel;
  final bool isFromManager;
  final bool isFromOriginalDoc; // توزيعة أصلية؟
  final String? documentFromManager; // المكاتبة جت من مدير؟
  final String? documentFromDeputy; // المكاتبة جت من نائب؟
  /// ضغطة بدون سحب — لتعديل النص على الصندوق نفسه.
  final VoidCallback? onTap;
  /// ضغطة مطولة لتفعيل التعديل
  final VoidCallback? onLongPress;
  final bool isInlineEditing;
  final TextEditingController? editController;
  final VoidCallback? onEditingComplete;
  final ValueChanged<String>? onTextChanged;

  /// للصوت: الصندوق يكبر مع النص بدل ما يقصّه على مقاس ثابت.
  final bool sizeToContent;
  final double fontSize;

  const TextAnnotationOverlay({
    super.key,
    required this.text,
    required this.position,
    required this.scale,
    required this.width,
    required this.height,
    required this.isDragging,
    required this.onScaleStart,
    required this.onScaleUpdate,
    required this.onScaleEnd,
    this.managerLevel,
    this.isFromManager = false,
    this.isFromOriginalDoc = false,
    this.documentFromManager,
    this.documentFromDeputy,
    this.onTap,
    this.onLongPress,
    this.isInlineEditing = false,
    this.editController,
    this.onEditingComplete,
    this.onTextChanged,
    this.sizeToContent = false,
    this.fontSize = 18.0,
  });

  @override
  State<TextAnnotationOverlay> createState() => _TextAnnotationOverlayState();
}

class _TextAnnotationOverlayState extends State<TextAnnotationOverlay> {
  static const double _dragSlop = 10.0;
  Offset? _pointerStart;
  Offset? _editLast;
  int? _editPointer;
  bool _didDrag = false;
  Timer? _longPressTimer;
  bool _longPressTriggered = false;

  @override
  void dispose() {
    _longPressTimer?.cancel();
    super.dispose();
  }

  // Parse text with formatting markers
  List<TextSpan> _parseFormattedText(String text, double fontSize) {
    final List<TextSpan> spans = [];
    final lines = text.split('\n');

    // تحديد اللون بناءً على المنطق الجديد
    Color textColor;

    if (widget.isFromOriginalDoc) {
      // التوزيعة جت مع المكاتبة الأصلية
      if (widget.managerLevel == "1") {
        // المدير فاتح → التوزيعات من النائب خضراء
        if (widget.documentFromDeputy == "1" ||
            widget.documentFromDeputy == "1.0") {
          textColor = AppColor.pdfBurnGreen;
        } else {
          textColor = AppColor.pdfBurnRed;
        }
      } else if (widget.managerLevel == "2") {
        // النائب فاتح → التوزيعات من المدير حمراء
        if (widget.documentFromManager == "1" ||
            widget.documentFromManager == "1.0") {
          textColor = AppColor.pdfBurnRed;
        } else {
          textColor = AppColor.pdfBurnGreen;
        }
      } else {
        textColor = AppColor.pdfBurnRed; // مستوى غير معروف
      }
    } else {
      // التوزيعة جديدة (يضيفها المستخدم الحالي) — أحمر إلا لو نائب
      textColor = AppColor.inkForManagerLevel(widget.managerLevel);
    }

    final hasDistributionHeaders = lines.any((l) =>
        distributionSectionHeaderWord(l) != null ||
        l.contains('__أساسى') ||
        l.contains('__أساسي') ||
        l.contains('__معلومية'));

    String? currentSection;
    for (int i = 0; i < lines.length; i++) {
      final line = lines[i];
      final headerWord = distributionSectionHeaderWord(line);
      if (headerWord != null) currentSection = headerWord;
      final indent = (hasDistributionHeaders &&
              headerWord == null &&
              currentSection != null &&
              line.trim().isNotEmpty)
          ? distributionBranchIndent(currentSection, fontSize)
          : '';

      // Check for • first (new distributions) - must be before other checks
      if (line.contains('•')) {
        // التوزيعات الجديدة (بعلامة •) — أخضر للنائب فقط
        Color newDistColor = AppColor.inkForManagerLevel(widget.managerLevel);
        print(
            '🎨 لون التوزيعة الجديدة: ${widget.managerLevel == "2" ? "🟢 أخضر" : "🔴 أحمر"} (managerLevel=${widget.managerLevel}) - Line: $line');
        // إزالة علامة • عند العرض فقط
        String displayLine = indent + line.replaceAll('•', '').trim();
        spans.add(TextSpan(
          text: displayLine,
          style: TextStyle(
            fontSize: fontSize,
            color: newDistColor,
            fontFamily: "Arial",
            height: 1.15,
            fontWeight: AppColor.pdfAnnotationFontWeight,
          ),
        ));
      }
      // Check for bold text (surrounded by **)
      else if (line.contains('**')) {
        if (indent.isNotEmpty) {
          spans.add(TextSpan(
            text: indent,
            style: TextStyle(
              fontSize: fontSize,
              color: textColor,
              fontFamily: "Arial",
              height: 1.15,
              fontWeight: AppColor.pdfAnnotationFontWeight,
            ),
          ));
        }
        final parts = line.split('**');
        for (int j = 0; j < parts.length; j++) {
          if (j % 2 == 0) {
            // Regular text - make bold
            if (parts[j].isNotEmpty) {
              spans.add(TextSpan(
                text: parts[j],
                style: TextStyle(
                  fontSize: fontSize,
                  color: textColor,
                  fontFamily: "Arial",
                  height: 1.15,
                  fontWeight: AppColor.pdfAnnotationFontWeight,
                ),
              ));
            }
          } else {
            // Bold text
            if (parts[j].isNotEmpty) {
              spans.add(TextSpan(
                text: parts[j],
                style: TextStyle(
                  fontSize: fontSize,
                  color: textColor,
                  fontFamily: "Arial",
                  height: 1.15,
                  fontWeight: AppColor.pdfAnnotationFontWeight,
                ),
              ));
            }
          }
        }
      } else if (line.contains('•')) {
        Color newDistColor =
            AppColor.inkForManagerLevel(widget.managerLevel == "1" ? "1" : "2");
        print(
            '🎨 لون التوزيعة الجديدة: ${widget.managerLevel == "1" ? "🔴 أحمر" : "🟢 أخضر"} (managerLevel=${widget.managerLevel})');
        String displayLine = indent + line.replaceAll('•', '').trim();
        spans.add(TextSpan(
          text: displayLine,
          style: TextStyle(
            fontSize: fontSize,
            color: newDistColor,
            fontFamily: "Arial",
            height: 1.15,
            fontWeight: AppColor.pdfAnnotationFontWeight,
          ),
        ));
      }

      // Check for underlined text (surrounded by __)
      else if (line.contains('__')) {
        final parts = line.split('__');
        for (int j = 0; j < parts.length; j++) {
          if (j % 2 == 0) {
            if (parts[j].isNotEmpty) {
              spans.add(TextSpan(
                text: parts[j],
                style: TextStyle(
                  fontSize: fontSize,
                  color: textColor,
                  fontFamily: "Arial",
                  height: 1.15,
                  fontWeight: AppColor.pdfAnnotationFontWeight,
                ),
              ));
            }
          } else {
            if (parts[j].isNotEmpty) {
              Color headerColor = textColor;

              bool isManagerViewingDeputyDoc = widget.managerLevel == "1" &&
                  (widget.documentFromDeputy == "1" ||
                      widget.documentFromDeputy == "1.0");
              bool isDeputyViewingManagerDoc = widget.managerLevel == "2" &&
                  (widget.documentFromManager == "1" ||
                      widget.documentFromManager == "1.0");

              if ((isManagerViewingDeputyDoc || isDeputyViewingManagerDoc) &&
                  (parts[j].contains('أساسى') ||
                      parts[j].contains('معلومية'))) {
                int originalDistCount = lines
                    .where((line) =>
                        line.isNotEmpty &&
                        !line.contains('__') &&
                        !line.contains('**') &&
                        !line.contains('•'))
                    .length;

                if (originalDistCount == 0) {
                  headerColor =
                      AppColor.inkForManagerLevel(widget.managerLevel);
                  print(
                      '🎨 لون العنوان: ${widget.managerLevel == "1" ? "🔴 أحمر" : "🟢 أخضر"} (كل التوزيعات جديدة) - Text: ${parts[j]}');
                } else {
                  if (isManagerViewingDeputyDoc) {
                    headerColor = AppColor.pdfBurnGreen;
                    print(
                        '🎨 لون العنوان: 🟢 أخضر (يوجد توزيعات من النائب: $originalDistCount) - Text: ${parts[j]}');
                  } else {
                    headerColor = AppColor.pdfBurnRed;
                    print(
                        '🎨 لون العنوان: 🔴 أحمر (يوجد توزيعات من المدير: $originalDistCount) - Text: ${parts[j]}');
                  }
                }
              }

              spans.add(TextSpan(
                text: parts[j],
                style: TextStyle(
                  fontSize: fontSize,
                  color: headerColor,
                  fontFamily: "Arial",
                  height: 1.15,
                  decoration: TextDecoration.underline,
                  fontWeight: AppColor.pdfAnnotationFontWeight,
                ),
              ));
            }
          }
        }
      } else {
        if (line.isNotEmpty) {
          spans.add(TextSpan(
            text: indent + line,
            style: TextStyle(
              fontSize: fontSize,
              color: textColor,
              fontFamily: "Arial",
              height: 1.15,
              fontWeight: AppColor.pdfAnnotationFontWeight,
            ),
          ));
        }
      }

      if (i < lines.length - 1) {
        spans.add(const TextSpan(text: '\n'));
      }
    }

    return spans;
  }

  void _onScaleStart(ScaleStartDetails details) {
    _pointerStart = details.focalPoint;
    _didDrag = false;
    _longPressTriggered = false;
    widget.onScaleStart(details);

    _longPressTimer?.cancel();
    if (!widget.isInlineEditing && widget.onLongPress != null) {
      _longPressTimer = Timer(const Duration(milliseconds: 500), () {
        if (!_didDrag && !widget.isInlineEditing && mounted) {
          _longPressTriggered = true;
          widget.onLongPress?.call();
        }
      });
    }
  }

  void _onScaleUpdate(ScaleUpdateDetails details) {
    if (_pointerStart != null) {
      final distance = (details.focalPoint - _pointerStart!).distance;
      if (distance > _dragSlop ||
          (details.pointerCount >= 2 && (details.scale - 1.0).abs() > 0.02)) {
        _didDrag = true;
        _longPressTimer?.cancel();
      }
    }
    if (_didDrag || widget.isInlineEditing) {
      widget.onScaleUpdate(details);
    }
  }

  void _onScaleEnd(ScaleEndDetails details) {
    _longPressTimer?.cancel();
    widget.onScaleEnd(details);
    if (!_didDrag && !widget.isInlineEditing && !_longPressTriggered) {
      widget.onTap?.call();
    }
    _pointerStart = null;
    _didDrag = false;
    _longPressTriggered = false;
  }

  void _resetEditPointer({bool notifyDragEnd = false}) {
    if (notifyDragEnd && _didDrag) {
      widget.onScaleEnd(ScaleEndDetails());
    }
    setState(() {
      _didDrag = false;
      _pointerStart = null;
      _editLast = null;
      _editPointer = null;
    });
  }

  void _onEditPointerDown(PointerDownEvent event) {
    _editPointer = event.pointer;
    _pointerStart = event.position;
    _editLast = event.position;
    _didDrag = false;
  }

  void _onEditPointerMove(PointerMoveEvent event) {
    if (event.pointer != _editPointer || _pointerStart == null) return;
    if (!_didDrag) {
      if ((event.position - _pointerStart!).distance <= _dragSlop) return;
      setState(() => _didDrag = true);
      widget.onScaleStart(ScaleStartDetails(
        focalPoint: event.position,
        localFocalPoint: event.localPosition,
      ));
    }
    final last = _editLast ?? event.position;
    final delta = event.position - last;
    _editLast = event.position;
    widget.onScaleUpdate(ScaleUpdateDetails(
      focalPoint: event.position,
      localFocalPoint: event.localPosition,
      focalPointDelta: delta,
    ));
  }

  void _onEditPointerUp(PointerUpEvent event) {
    if (event.pointer != _editPointer) return;
    _resetEditPointer(notifyDragEnd: true);
  }

  void _onEditPointerCancel(PointerCancelEvent event) {
    if (event.pointer != _editPointer) return;
    _resetEditPointer(notifyDragEnd: true);
  }

  @override
  Widget build(BuildContext context) {
    final textColor = AppColor.inkForManagerLevel(widget.managerLevel);

    return Positioned(
      left: widget.position.dx,
      top: widget.position.dy,
      child: UnconstrainedBox(
        alignment: Alignment.topLeft,
        clipBehavior: Clip.none,
        child: GestureDetector(
          onScaleStart: widget.isInlineEditing ? null : _onScaleStart,
          onScaleUpdate: widget.isInlineEditing ? null : _onScaleUpdate,
          onScaleEnd: widget.isInlineEditing ? null : _onScaleEnd,
          child: widget.isInlineEditing
              ? TapRegion(
                  onTapOutside: (_) {
                    widget.onEditingComplete?.call();
                  },
                  child: Listener(
                  onPointerDown: _onEditPointerDown,
                  onPointerMove: _onEditPointerMove,
                  onPointerUp: _onEditPointerUp,
                  onPointerCancel: _onEditPointerCancel,
                  child: Container(
                    width: widget.width < 260 ? 260 : widget.width,
                    height: () {
                      final needed = widget.height + 52;
                      return needed < 120 ? 120.0 : needed;
                    }(),
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.9),
                      border: Border.all(
                        color: Colors.blue.withOpacity(0.5),
                        width: 1,
                      ),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(4),
                      child: Column(
                        children: [
                          SizedBox(
                            height: 28,
                            child: Row(
                              children: [
                                const Icon(Icons.drag_indicator, size: 18),
                                const Spacer(),
                                GestureDetector(
                                  onTap: _didDrag
                                      ? null
                                      : widget.onEditingComplete,
                                  child: const Icon(Icons.check, size: 20),
                                ),
                              ],
                            ),
                          ),
                          Expanded(
                            child: IgnorePointer(
                              ignoring: _didDrag,
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(
                                    child: TextField(
                                      controller: widget.editController,
                                      autofocus: true,
                                      maxLines: null,
                                      expands: true,
                                      textAlign: TextAlign.right,
                                      textAlignVertical: TextAlignVertical.top,
                                      textDirection: TextDirection.rtl,
                                      style: TextStyle(
                                        fontSize:
                                            widget.fontSize * widget.scale,
                                        color: textColor,
                                        fontFamily: "Arial",
                                        fontWeight: AppColor.pdfAnnotationFontWeight,
                                        height: 1.15,
                                      ),
                                      strutStyle: StrutStyle(
                                        fontSize:
                                            widget.fontSize * widget.scale,
                                        height: 1.15,
                                        leading: 0,
                                        fontFamily: 'Arial',
                                        fontWeight: AppColor.pdfAnnotationFontWeight,
                                        forceStrutHeight: true,
                                      ),
                                      decoration: const InputDecoration(
                                        isDense: true,
                                        border: InputBorder.none,
                                        contentPadding: EdgeInsets.zero,
                                      ),
                                      onChanged: widget.onTextChanged,
                                      onEditingComplete:
                                          widget.onEditingComplete,
                                    ),
                                  ),
                                   if (widget.editController != null)
                                     VoiceToTextButton(
                                       compact: true,
                                       onTranscript: (text) {
                                         appendVoiceTranscript(
                                           widget.editController!,
                                           text,
                                         );
                                         widget.onTextChanged?.call(
                                           widget.editController!.text,
                                         );
                                       },
                                     ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              )
              : widget.sizeToContent
                  ? Container(
                      // تأشيرة/مايك: داخل البوكس بالكامل
                      constraints: BoxConstraints(
                        minWidth: widget.width,
                        minHeight: widget.height,
                        maxWidth: widget.width * 2,
                        maxHeight: widget.height * 2.5,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.9),
                        border: Border.all(
                          color: widget.isDragging
                              ? Colors.blue.withOpacity(0.5)
                              : AppColor.pdfBurnGreen.withOpacity(0.5),
                          width: 1,
                        ),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      padding: const EdgeInsets.all(8),
                      child: RichText(
                        softWrap: false,
                        text: TextSpan(
                          children: _parseFormattedText(
                              widget.text, widget.fontSize * widget.scale),
                        ),
                        textAlign: TextAlign.right,
                        textDirection: TextDirection.rtl,
                        strutStyle: StrutStyle(
                          fontSize: widget.fontSize * widget.scale,
                          height: 1.15,
                          leading: 0,
                          fontFamily: 'Arial',
                          fontWeight: AppColor.pdfAnnotationFontWeight,
                          forceStrutHeight: true,
                        ),
                      ),
                    )
                  : Container(
                      // توزيعات: الصندوق الأصلي — النص يكون بالكامل داخل البوكس
                      constraints: BoxConstraints(
                        minWidth: widget.width,
                        minHeight: widget.height,
                        maxWidth: widget.width * 2,
                        maxHeight: widget.height * 2.5,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.9),
                        border: Border.all(
                          color: widget.isDragging
                              ? Colors.blue.withOpacity(0.5)
                              : AppColor.pdfBurnGreen.withOpacity(0.5),
                          width: 1,
                        ),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(8),
                        child: RichText(
                          softWrap: false,
                          text: TextSpan(
                            children: _parseFormattedText(
                                widget.text, widget.fontSize * widget.scale),
                          ),
                          textAlign: TextAlign.right,
                          textDirection: TextDirection.rtl,
                          strutStyle: StrutStyle(
                            fontSize: widget.fontSize * widget.scale,
                            height: 1.15,
                            leading: 0,
                            fontFamily: 'Arial',
                            fontWeight: AppColor.pdfAnnotationFontWeight,
                            forceStrutHeight: true,
                          ),
                        ),
                      ),
                    ),
        ),
      ),
    );
  }
}
