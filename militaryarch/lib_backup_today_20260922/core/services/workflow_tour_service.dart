import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tutorial_coach_mark/tutorial_coach_mark.dart';
import 'package:newmsdcarcheive/controller/main_page_controller.dart';
import 'package:newmsdcarcheive/core/services/services.dart';
import 'package:newmsdcarcheive/view/widgets/tutorial/tour_target_card.dart';

class WorkflowTourService extends GetxService {
  // ===================== Persistence Keys =====================
  static const String keyHasSeenTour = 'has_seen_workflow_tour';
  static const String keyHasSeenDocDetailsTour = 'has_seen_doc_details_tour';
  static const String keyHasSeenSaderDocDetailsTour = 'has_seen_sader_doc_details_tour';

  // ===================== Sidebar Tree Keys =====================
  final GlobalKey waredTreeKey = GlobalKey();
  final GlobalKey saderTreeKey = GlobalKey();

  // ===================== Wared Inbox Tour Keys =====================
  final GlobalKey searchKey = GlobalKey();
  final GlobalKey columnSettingsKey = GlobalKey();
  final GlobalKey filterActionsKey = GlobalKey();
  final GlobalKey dateFilterKey = GlobalKey();
  final GlobalKey refreshKey = GlobalKey();
  final GlobalKey toolbarKey = GlobalKey();
  final GlobalKey tableKey = GlobalKey();
  final GlobalKey helpButtonKey = GlobalKey();

  // ===================== Sader Inbox Tour Keys =====================
  final GlobalKey saderSearchKey = GlobalKey();
  final GlobalKey saderFilterActionsKey = GlobalKey();
  final GlobalKey saderDateFilterKey = GlobalKey();
  final GlobalKey saderRefreshKey = GlobalKey();
  final GlobalKey saderToolbarKey = GlobalKey();
  final GlobalKey saderTableKey = GlobalKey();
  final GlobalKey saderHelpButtonKey = GlobalKey();

  // ===================== Wared Document Details Tour Keys =====================
  final GlobalKey docTabsKey = GlobalKey();
  final GlobalKey docTasheratButtonKey = GlobalKey();
  final GlobalKey docDistributionButtonKey = GlobalKey();
  final GlobalKey docSignatureButtonKey = GlobalKey();
  final GlobalKey docSaveButtonKey = GlobalKey();
  final GlobalKey docPenToolbarKey = GlobalKey();
  GlobalKey docNavButtonsKey = GlobalKey();
  final GlobalKey docHelpButtonKey = GlobalKey();

  // ===================== Sader Document Details Tour Keys =====================
  final GlobalKey saderDocTabsKey = GlobalKey();
  final GlobalKey saderDocSignatureButtonKey = GlobalKey();
  final GlobalKey saderDocReturnButtonKey = GlobalKey();
  final GlobalKey saderDocSaveButtonKey = GlobalKey();
  final GlobalKey saderDocPenToolbarKey = GlobalKey();
  GlobalKey saderDocNavButtonsKey = GlobalKey();
  final GlobalKey saderDocHelpButtonKey = GlobalKey();

  TutorialCoachMark? _tutorialCoachMark;

  void dismissTour() {
    _tutorialCoachMark?.finish();
    _tutorialCoachMark = null;
  }

  // ===================== Persistence Helpers =====================
  bool hasSeenTour(SharedPreferences prefs) =>
      prefs.getBool(keyHasSeenTour) ?? false;

  Future<void> markTourAsSeen(SharedPreferences prefs) =>
      prefs.setBool(keyHasSeenTour, true);

  bool hasSeenDocDetailsTour(SharedPreferences prefs) =>
      prefs.getBool(keyHasSeenDocDetailsTour) ?? false;

  Future<void> markDocDetailsTourAsSeen(SharedPreferences prefs) =>
      prefs.setBool(keyHasSeenDocDetailsTour, true);

  bool hasSeenSaderDocDetailsTour(SharedPreferences prefs) =>
      prefs.getBool(keyHasSeenSaderDocDetailsTour) ?? false;

  Future<void> markSaderDocDetailsTourAsSeen(SharedPreferences prefs) =>
      prefs.setBool(keyHasSeenSaderDocDetailsTour, true);

  // ========================================================
  //  Main Inbox Tour  (الوارد والصادر)
  // ========================================================
  Future<void> showTour(BuildContext context,
      {bool force = true, bool? isSader}) async {
    final prefs = Get.isRegistered<MyServices>()
        ? Get.find<MyServices>().sharedPreferences
        : await SharedPreferences.getInstance();

    if (!force && hasSeenTour(prefs)) return;

    // Mark immediately so it never auto-fires again
    if (!force) await markTourAsSeen(prefs);

    // Ensure drawer is open so tree items are rendered
    if (Get.isRegistered<MainPageController>()) {
      final mainCtrl = Get.find<MainPageController>();
      if (!mainCtrl.isDrawerExpanded.value) {
        mainCtrl.isDrawerExpanded.value = true;
        await Future.delayed(const Duration(milliseconds: 260));
      }
    }

    if (!context.mounted) return;

    // Small delay on first-run to let the UI settle
    if (!force) await Future.delayed(const Duration(milliseconds: 600));
    if (!context.mounted) return;

    final targets = _createInboxTargets(isSader: isSader);
    if (targets.isEmpty) return;

    dismissTour();

    _tutorialCoachMark = TutorialCoachMark(
      targets: targets,
      colorShadow: const Color(0xFF001C30),
      opacityShadow: 0.87,
      paddingFocus: 10,
      pulseEnable: true,
      hideSkip: true,
      onFinish: () => markTourAsSeen(prefs),
      onSkip: () {
        markTourAsSeen(prefs);
        return true;
      },
    )..show(context: context);
  }

  // ─── Check if key is mounted and rendered with positive size ───
  bool _isKeyRendered(GlobalKey key) {
    final ctx = key.currentContext;
    if (ctx == null) return false;
    final renderBox = ctx.findRenderObject();
    if (renderBox is RenderBox) {
      return renderBox.hasSize &&
          renderBox.size.width > 0 &&
          renderBox.size.height > 0;
    }
    return true;
  }

  // ─── Determine active mode (wared vs sader) ───
  bool _resolveSaderMode(bool? isSader) {
    if (isSader != null) return isSader;
    if (Get.isRegistered<MainPageController>()) {
      final page = Get.find<MainPageController>().selectedPage.value;
      if (page == MainPageController.saderRecentPage ||
          page == MainPageController.saderArchivePage) {
        return true;
      }
    }
    return saderToolbarKey.currentContext != null ||
        saderSearchKey.currentContext != null;
  }

  // ─── Create granular inbox targets ───
  List<TargetFocus> _createInboxTargets({bool? isSader}) {
    final bool saderMode = _resolveSaderMode(isSader);

    final List<Map<String, dynamic>> rawSteps = [];

    // ── Step: Wared Sidebar Tree ──
    if (_isKeyRendered(waredTreeKey)) {
      rawSteps.add({
        'id': 'wared_tree',
        'key': waredTreeKey,
        'align': ContentAlign.left,
        'cardAlignment': Alignment.centerRight,
        'shape': ShapeLightFocus.RRect,
        'radius': 12.0,
        'title': 'الوارد',
        'desc':
            '• وارد حديثاً: للاطلاع الفوري واتخاذ الإجراءات وتكليف الضباط والأفرع.\n\n• أرشيف الوارد: للاطلاع على المكاتبات الواردة سابقاً.',
      });
    }

    // ── Step: Sader Sidebar Tree ──
    if (_isKeyRendered(saderTreeKey)) {
      rawSteps.add({
        'id': 'sader_tree',
        'key': saderTreeKey,
        'align': ContentAlign.left,
        'cardAlignment': Alignment.centerRight,
        'shape': ShapeLightFocus.RRect,
        'radius': 12.0,
        'title': 'الصادر',
        'desc':
            '• الصادر: للتصديق أو رفض المكاتبات المطلوب تصديرها.\n\n• أرشيف الصادر: للاطلاع على المكاتبات التي تم تصديرها للجهات.',
      });
    }

    // ── Step: Search ──
    final activeSearchKey = saderMode ? saderSearchKey : searchKey;
    if (_isKeyRendered(activeSearchKey)) {
      rawSteps.add({
        'id': 'search',
        'key': activeSearchKey,
        'align': ContentAlign.bottom,
        'cardAlignment': const Alignment(0.65, -1.0),
        'shape': ShapeLightFocus.RRect,
        'radius': 8.0,
        'title': 'البحث السريع',
        'desc': saderMode
            ? 'يمكنك البحث السريع في مكاتبات الصادر عن طريق رقم الأرشيف أو الموضوع أو الشأن.'
            : 'يمكنك البحث السريع في المكاتبات عن طريق رقم الأرشيف أو الموضوع أو الشأن.',
      });
    }

    // ── Step: Column Settings (Wared only) ──
    if (!saderMode && _isKeyRendered(columnSettingsKey)) {
      rawSteps.add({
        'id': 'column_settings',
        'key': columnSettingsKey,
        'align': ContentAlign.bottom,
        'cardAlignment': const Alignment(0.40, -1.0),
        'shape': ShapeLightFocus.RRect,
        'radius': 8.0,
        'title': 'إعدادات الأعمدة',
        'desc':
            'اضغط هنا لإخفاء أو إظهار أعمدة الجدول حسب رغبتك لتخصيص طريقة عرض المكاتبات.',
      });
    }

    // ── Step: Filter Actions ──
    final activeFilterKey = saderMode ? saderFilterActionsKey : filterActionsKey;
    if (_isKeyRendered(activeFilterKey)) {
      rawSteps.add({
        'id': 'filter_actions',
        'key': activeFilterKey,
        'align': ContentAlign.bottom,
        'cardAlignment': const Alignment(0.0, -1.0),
        'shape': ShapeLightFocus.RRect,
        'radius': 8.0,
        'title': saderMode ? 'تصفية حالة التصديق' : 'تصفية المكاتبات',
        'desc': saderMode
            ? 'يمكنك تصفية المكاتبات حسب حالة التصديق:\n• منتظر التصديق\n• تم التصديق\n• لم يتم التصديق\n• الكل\n\nأو التبديل لعرض مكاتبات الأمانة فقط.'
            : 'يمكنك التبديل بين عرض «كل المكاتبات» أو مكاتبات «الأمانة» فقط، أو تصفية حسب حالة التوزيع.',
      });
    }

    // ── Step: Date Filter ──
    final activeDateKey = saderMode ? saderDateFilterKey : dateFilterKey;
    if (_isKeyRendered(activeDateKey)) {
      rawSteps.add({
        'id': 'date_filter',
        'key': activeDateKey,
        'align': ContentAlign.bottom,
        'cardAlignment': const Alignment(-0.40, -1.0),
        'shape': ShapeLightFocus.RRect,
        'radius': 8.0,
        'title': 'تحديد الفترة الزمنية',
        'desc':
            'اضغط هنا لتحديد فترة زمنية (من – إلى) لعرض المكاتبات الخاصة بهذه الفترة فقط.',
      });
    }

    // ── Step: Refresh Button ──
    final activeRefreshKey = saderMode ? saderRefreshKey : refreshKey;
    if (_isKeyRendered(activeRefreshKey)) {
      rawSteps.add({
        'id': 'refresh',
        'key': activeRefreshKey,
        'align': ContentAlign.bottom,
        'cardAlignment': const Alignment(-0.70, -1.0),
        'shape': ShapeLightFocus.RRect,
        'radius': 8.0,
        'title': 'تحديث المكاتبات',
        'desc':
            'اضغط هنا لسحب آخر المكاتبات والتحديثات من السيرفر.\n\nيمكنك أيضاً التحديث بسحب الشاشة للأسفل.',
      });
    }

    // ── Step: Data Table ──
    final activeTableKey = saderMode ? saderTableKey : tableKey;
    if (_isKeyRendered(activeTableKey)) {
      rawSteps.add({
        'id': 'table',
        'key': activeTableKey,
        'align': ContentAlign.custom,
        'customPosition': CustomTargetContentPosition(top: 90, left: 0),
        'cardAlignment': Alignment.topCenter,
        'shape': ShapeLightFocus.RRect,
        'radius': 12.0,
        'title': saderMode
            ? 'جدول مكاتبات الصادر'
            : 'جدول المكاتبات',
        'desc': saderMode
            ? 'هنا تظهر مكاتبات الصادر (الشأن والتاريخ والجهات والموضوع).\n\nاضغط على أي مكاتبة لعرضها والتصديق عليها.'
            : 'هنا تظهر المكاتبات (الشأن والتاريخ والجهة والموضوع).\n\nاضغط على أي مكاتبة لعرضها واتخاذ الإجراءات عليها.',
      });
    }

    // ── Step: Help / Guide Button ──
    final activeHelpKey = saderMode ? saderHelpButtonKey : helpButtonKey;
    if (_isKeyRendered(activeHelpKey)) {
      rawSteps.add({
        'id': 'help_button',
        'key': activeHelpKey,
        'align': ContentAlign.bottom,
        'cardAlignment': const Alignment(-0.85, -1.0),
        'shape': ShapeLightFocus.RRect,
        'radius': 6.0,
        'title': 'إعادة تشغيل الدليل',
        'desc':
            'يمكنك إعادة تشغيل هذه الجولة الإرشادية في أي وقت بالضغط على هذا الزر.',
      });
    }

    return _buildTargetsFromRawSteps(rawSteps, width: 310);
  }

  // ========================================================
  //  Document Details Tour  (الوارد حديثاً)
  // ========================================================
  Future<void> showDocumentDetailsTour(BuildContext context,
      {bool force = true}) async {
    final prefs = Get.isRegistered<MyServices>()
        ? Get.find<MyServices>().sharedPreferences
        : await SharedPreferences.getInstance();

    if (!force && hasSeenDocDetailsTour(prefs)) return;
    if (!force) await markDocDetailsTourAsSeen(prefs);

    if (!context.mounted) return;

    if (!force) await Future.delayed(const Duration(milliseconds: 600));
    if (!context.mounted) return;

    final targets = _createDocumentDetailsTargets();
    if (targets.isEmpty) return;

    dismissTour();

    _tutorialCoachMark = TutorialCoachMark(
      targets: targets,
      colorShadow: const Color(0xFF001C30),
      opacityShadow: 0.87,
      paddingFocus: 10,
      pulseEnable: true,
      hideSkip: true,
      onFinish: () => markDocDetailsTourAsSeen(prefs),
      onSkip: () {
        markDocDetailsTourAsSeen(prefs);
        return true;
      },
    )..show(context: context);
  }

  List<TargetFocus> _createDocumentDetailsTargets() {
    final List<Map<String, dynamic>> rawSteps = [];

    if (docTabsKey.currentContext != null) {
      rawSteps.add({
        'id': 'doc_tabs',
        'key': docTabsKey,
        'align': ContentAlign.bottom,
        'shape': ShapeLightFocus.RRect,
        'radius': 8.0,
        'title': 'التبويبات الرئيسية للمكاتبة',
        'desc':
            '• المكاتبة: استعراض ملف المكاتبة والتأشير والتوقيع عليها.\n\n• بيانات المكاتبة: للاطلاع على تفاصيل القيد.\n\n• التأشيرات والتوزيعات: لوضع تأشيرات على المكاتبة وتوزيع المكاتبة للأفرع.',
      });
    }

    if (docTasheratButtonKey.currentContext != null) {
      rawSteps.add({
        'id': 'doc_tasherat',
        'key': docTasheratButtonKey,
        'align': ContentAlign.left,
        'shape': ShapeLightFocus.RRect,
        'radius': 8.0,
        'title': 'زر التأشيرات',
        'desc':
            'اضغط هنا لاختيار أو كتابة تأشيرة نصية جاهزة لإدراجها مباشرة على المكاتبة وسحبها للمكان المطلوب.',
      });
    }

    if (docDistributionButtonKey.currentContext != null) {
      rawSteps.add({
        'id': 'doc_distribution',
        'key': docDistributionButtonKey,
        'align': ContentAlign.left,
        'shape': ShapeLightFocus.RRect,
        'radius': 8.0,
        'title': 'زر التوجيه والتوزيع',
        'desc':
            'اضغط هنا لاختيار الأفرع أو الضباط المختصين لتوزيع المكاتبة لهم.',
      });
    }

    if (docSignatureButtonKey.currentContext != null) {
      rawSteps.add({
        'id': 'doc_signature',
        'key': docSignatureButtonKey,
        'align': ContentAlign.left,
        'shape': ShapeLightFocus.RRect,
        'radius': 8.0,
        'title': 'زر التوقيع السريع',
        'desc':
            'اضغط هنا لوضع توقيعك المعتمد فوراً على المكاتبة في المكان المناسب وبنقرة واحدة، أو الضغط مطولاً لإضافة توقيع جديد.',
      });
    }

    if (docSaveButtonKey.currentContext != null) {
      rawSteps.add({
        'id': 'doc_save',
        'key': docSaveButtonKey,
        'align': ContentAlign.left,
        'shape': ShapeLightFocus.RRect,
        'radius': 8.0,
        'title': 'زر حفظ وإرسال',
        'desc':
            'حفظ كافة التأشيرات والتوقيعات المدخلة، وإرسال المكاتبة والانتقال تلقائياً للمكاتبة التالية مباشرة.',
      });
    }

    if (docPenToolbarKey.currentContext != null) {
      rawSteps.add({
        'id': 'doc_pen',
        'key': docPenToolbarKey,
        'align': ContentAlign.right,
        'shape': ShapeLightFocus.RRect,
        'radius': 8.0,
        'title': 'أدوات العرض والقلم والتأشيرة الصوتية',
        'desc':
            '• الوضع الرأسي: فتح المكاتبة بكامل الشاشة بالوضع الرأسي لتسهيل القراءة والعمل.\n\n• تراجع: التراجع عن آخر خط تم رسمه بالقلم.\n\n• وضع القلم: تفعيل أو إيقاف الكتابة والتأشير اليدوي الحر بالقلم.\n\n• الميكروفون: لتسجيل التأشيرات الصوتية.',
      });
    }

    if (docNavButtonsKey.currentContext != null) {
      rawSteps.add({
        'id': 'doc_nav',
        'key': docNavButtonsKey,
        'align': ContentAlign.bottom,
        'shape': ShapeLightFocus.RRect,
        'radius': 8.0,
        'title': 'التنقل بين المكاتبات',
        'desc':
            'التنقل المباشر للمكاتبة السابقة أو التالية، مع عرض عداد المكاتبات المتبقية لسرعة إنجاز العمل.',
      });
    }

    if (docHelpButtonKey.currentContext != null) {
      rawSteps.add({
        'id': 'doc_help',
        'key': docHelpButtonKey,
        'align': ContentAlign.bottom,
        'shape': ShapeLightFocus.RRect,
        'radius': 6.0,
        'title': 'دليل المكاتبة في أي وقت',
        'desc':
            'يمكنك إعادة تشغيل هذه الجولة الإرشادية لأزرار المكاتبة في أي وقت بالضغط على هذه الأيقونة.',
      });
    }

    return _buildTargetsFromRawSteps(rawSteps);
  }

  // ========================================================
  //  Document Details Tour  (الصادر حديثاً)
  // ========================================================
  Future<void> showSaderDocumentDetailsTour(BuildContext context,
      {bool force = true}) async {
    final prefs = Get.isRegistered<MyServices>()
        ? Get.find<MyServices>().sharedPreferences
        : await SharedPreferences.getInstance();

    if (!force && hasSeenSaderDocDetailsTour(prefs)) return;
    if (!force) await markSaderDocDetailsTourAsSeen(prefs);

    if (!context.mounted) return;

    if (!force) await Future.delayed(const Duration(milliseconds: 600));
    if (!context.mounted) return;

    final targets = _createSaderDocumentDetailsTargets();
    if (targets.isEmpty) return;

    dismissTour();

    _tutorialCoachMark = TutorialCoachMark(
      targets: targets,
      colorShadow: const Color(0xFF001C30),
      opacityShadow: 0.87,
      paddingFocus: 10,
      pulseEnable: true,
      hideSkip: true,
      onFinish: () => markSaderDocDetailsTourAsSeen(prefs),
      onSkip: () {
        markSaderDocDetailsTourAsSeen(prefs);
        return true;
      },
    )..show(context: context);
  }

  List<TargetFocus> _createSaderDocumentDetailsTargets() {
    final List<Map<String, dynamic>> rawSteps = [];

    if (saderDocTabsKey.currentContext != null) {
      rawSteps.add({
        'id': 'sader_doc_tabs',
        'key': saderDocTabsKey,
        'align': ContentAlign.bottom,
        'shape': ShapeLightFocus.RRect,
        'radius': 8.0,
        'title': 'التبويبات الرئيسية للمكاتبة',
        'desc':
            '• المكاتبة: استعراض ملف المكاتبة واتخاذ الإجراءات عليها.\n\n• بيانات المكاتبة والمرفقات: للاطلاع على رقم المكاتبة وبياناتها والمرفقات والمخطط الزمني للمكاتبة.',
      });
    }

    if (saderDocSignatureButtonKey.currentContext != null) {
      rawSteps.add({
        'id': 'sader_doc_signature',
        'key': saderDocSignatureButtonKey,
        'align': ContentAlign.left,
        'shape': ShapeLightFocus.RRect,
        'radius': 8.0,
        'title': 'زر التوقيع السريع والتصديق',
        'desc':
            'اضغط هنا لوضع توقيعك المعتمد فوراً على المكاتبة، أو الضغط مطولاً للتصديق واختيار نوع التوقيع.',
      });
    }

    if (saderDocReturnButtonKey.currentContext != null) {
      rawSteps.add({
        'id': 'sader_doc_return',
        'key': saderDocReturnButtonKey,
        'align': ContentAlign.left,
        'shape': ShapeLightFocus.RRect,
        'radius': 8.0,
        'title': 'زر عودة المكاتبة للمختص',
        'desc':
            'اضغط هنا لإعادة المكاتبة إلى الضابط أو الفرع المختص مع كتابة سبب الإرجاع أو الملاحظات.',
      });
    }

    if (saderDocSaveButtonKey.currentContext != null) {
      rawSteps.add({
        'id': 'sader_doc_save',
        'key': saderDocSaveButtonKey,
        'align': ContentAlign.left,
        'shape': ShapeLightFocus.RRect,
        'radius': 8.0,
        'title': 'زر حفظ وإرسال',
        'desc':
            'حفظ كافة التعديلات والتوقيعات المدخلة، وإرسال المكاتبة والانتقال تلقائياً للمكاتبة التالية مباشرة.',
      });
    }

    if (saderDocPenToolbarKey.currentContext != null) {
      rawSteps.add({
        'id': 'sader_doc_pen',
        'key': saderDocPenToolbarKey,
        'align': ContentAlign.right,
        'shape': ShapeLightFocus.RRect,
        'radius': 8.0,
        'title': 'أدوات العرض والقلم والتأشيرة الصوتية',
        'desc':
            '• الوضع الرأسي: فتح المكاتبة بكامل الشاشة بالوضع الرأسي لتسهيل القراءة والعمل.\n\n• تراجع: التراجع عن آخر خط تم رسمه بالقلم.\n\n• وضع القلم: تفعيل أو إيقاف الكتابة والتأشير اليدوي الحر بالقلم.\n\n• الميكروفون: لتسجيل التأشيرات الصوتية.',
      });
    }

    if (saderDocNavButtonsKey.currentContext != null) {
      rawSteps.add({
        'id': 'sader_doc_nav',
        'key': saderDocNavButtonsKey,
        'align': ContentAlign.bottom,
        'shape': ShapeLightFocus.RRect,
        'radius': 8.0,
        'title': 'التنقل بين المكاتبات',
        'desc':
            'التنقل المباشر للمكاتبة السابقة أو التالية، مع عرض عداد المكاتبات المتبقية لسرعة إنجاز العمل.',
      });
    }

    if (saderDocHelpButtonKey.currentContext != null) {
      rawSteps.add({
        'id': 'sader_doc_help',
        'key': saderDocHelpButtonKey,
        'align': ContentAlign.bottom,
        'shape': ShapeLightFocus.RRect,
        'radius': 6.0,
        'title': 'دليل المكاتبة في أي وقت',
        'desc':
            'يمكنك إعادة تشغيل هذه الجولة الإرشادية لأزرار المكاتبة الصادرة في أي وقت بالضغط على هذه الأيقونة.',
      });
    }

    return _buildTargetsFromRawSteps(rawSteps);
  }

  // ========================================================
  //  Shared helper — converts raw step maps to TargetFocus
  // ========================================================
  List<TargetFocus> _buildTargetsFromRawSteps(
    List<Map<String, dynamic>> rawSteps, {
    double width = 310,
  }) {
    final int totalSteps = rawSteps.length;
    final List<TargetFocus> targets = [];

    for (int i = 0; i < rawSteps.length; i++) {
      final step = rawSteps[i];
      final stepNumber = i + 1;
      final isLast = stepNumber == totalSteps;
      final isFirst = stepNumber == 1;

      final align = step['align'] as ContentAlign;
      final CustomTargetContentPosition? customPos =
          step['customPosition'] as CustomTargetContentPosition?;

      AlignmentGeometry defaultAlignment;
      switch (align) {
        case ContentAlign.left:
          defaultAlignment = Alignment.centerRight;
          break;
        case ContentAlign.right:
          defaultAlignment = Alignment.centerLeft;
          break;
        case ContentAlign.top:
          defaultAlignment = Alignment.bottomCenter;
          break;
        case ContentAlign.bottom:
        case ContentAlign.custom:
          defaultAlignment = Alignment.topCenter;
          break;
      }

      final AlignmentGeometry cardAlignment =
          (step['cardAlignment'] as AlignmentGeometry?) ?? defaultAlignment;

      targets.add(
        TargetFocus(
          identify: step['id'] as String,
          keyTarget: step['key'] as GlobalKey,
          shape: step['shape'] as ShapeLightFocus,
          radius: step['radius'] as double,
          contents: [
            TargetContent(
              align: customPos != null ? ContentAlign.custom : align,
              customPosition: customPos,
              builder: (context, controller) {
                return TourTargetCard(
                  currentStep: stepNumber,
                  totalSteps: totalSteps,
                  width: width,
                  alignment: cardAlignment,
                  title: step['title'] as String,
                  description: step['desc'] as String,
                  isLast: isLast,
                  onNext: () => controller.next(),
                  onPrevious: isFirst ? null : () => controller.previous(),
                  onSkip: () => controller.skip(),
                );
              },
            ),
          ],
        ),
      );
    }

    return targets;
  }
}
