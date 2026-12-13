import 'package:flutter/widgets.dart';

/// مقابض دليل «ملاحظاتي»: مفاتيح العناصر اللي بيشرحها الدليل، ودوال
/// بتسمح للدليل يفتح ملاحظة جديدة ويبدّل بين النص والقلم أثناء الجولة.
class NotesTourHandles {
  // قائمة الملاحظات.
  final GlobalKey toolbarKey = GlobalKey();
  final GlobalKey listAreaKey = GlobalKey();

  // محرر الملاحظة.
  final GlobalKey modeToggleKey = GlobalKey();
  final GlobalKey saveKey = GlobalKey();
  final GlobalKey alarmKey = GlobalKey();
  final GlobalKey micKey = GlobalKey();

  // وضع القلم.
  final GlobalKey penToolsKey = GlobalKey();
  final GlobalKey penCanvasKey = GlobalKey();
  final GlobalKey penPagerKey = GlobalKey();

  // وضع النص.
  final GlobalKey textToolsKey = GlobalKey();
  final GlobalKey textAreaKey = GlobalKey();

  /// تضبطها صفحة «ملاحظاتي».
  bool Function()? isEditorOpen;
  void Function()? openNewNote;
  void Function()? closeEditor;

  /// يضبطها محرر الملاحظة.
  bool Function()? isDrawMode;
  void Function(bool draw)? setDrawMode;
}
