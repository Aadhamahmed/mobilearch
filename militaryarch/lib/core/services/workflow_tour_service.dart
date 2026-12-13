import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tutorial_coach_mark/tutorial_coach_mark.dart';
import 'package:newmsdcarcheive/controller/main_page_controller.dart';
import 'package:newmsdcarcheive/core/notes/notes_tour.dart';
import 'package:newmsdcarcheive/core/services/services.dart';
import 'package:newmsdcarcheive/view/widgets/tutorial/tour_target_card.dart';

class WorkflowTourService extends GetxService {
  // ===================== Persistence Keys =====================
  static const String keyHasSeenTour = 'has_seen_workflow_tour';
  static const String keyHasSeenDocDetailsTour = 'has_seen_doc_details_tour';
  static const String keyHasSeenSendToManagerTour =
      'has_seen_send_to_manager_tour';
  static const String keyHasSeenSaderDocDetailsTour =
      'has_seen_sader_doc_details_tour';
  static const String keyHasSeenDashboardTour = 'has_seen_dashboard_tour';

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
  GlobalKey docTabsKey = GlobalKey();
  GlobalKey docTasheratButtonKey = GlobalKey();
  GlobalKey docDistributionButtonKey = GlobalKey();
  GlobalKey docSignatureButtonKey = GlobalKey();
  GlobalKey docSaveButtonKey = GlobalKey();
  GlobalKey docSendToManagerButtonKey = GlobalKey();
  GlobalKey docPenToolbarKey = GlobalKey();
  GlobalKey docNavButtonsKey = GlobalKey();
  GlobalKey docHelpButtonKey = GlobalKey();

  void resetDocDetailsKeys() {
    docTabsKey = GlobalKey();
    docTasheratButtonKey = GlobalKey();
    docDistributionButtonKey = GlobalKey();
    docSignatureButtonKey = GlobalKey();
    docSaveButtonKey = GlobalKey();
    docSendToManagerButtonKey = GlobalKey();
    docPenToolbarKey = GlobalKey();
    docNavButtonsKey = GlobalKey();
    docHelpButtonKey = GlobalKey();
  }

  // ===================== Sader Document Details Tour Keys =====================
  GlobalKey saderDocTabsKey = GlobalKey();
  GlobalKey saderDocSignatureButtonKey = GlobalKey();
  GlobalKey saderDocReturnButtonKey = GlobalKey();
  GlobalKey saderDocSaveButtonKey = GlobalKey();
  GlobalKey saderDocPenToolbarKey = GlobalKey();
  GlobalKey saderDocNavButtonsKey = GlobalKey();
  GlobalKey saderDocHelpButtonKey = GlobalKey();

  // ===================== Dashboard Tour Keys =====================
  final GlobalKey dashboardTabsKey = GlobalKey();
  final GlobalKey dashboardFiltersKey = GlobalKey();
  final GlobalKey dashboardPersonalKpiKey = GlobalKey();
  final GlobalKey dashboardUnitKpiKey = GlobalKey();
  final GlobalKey dashboardKpiKey = GlobalKey();
  final GlobalKey dashboardTaklefKey = GlobalKey();
  final GlobalKey dashboardPerformanceKey = GlobalKey();
  final GlobalKey dashboardMiddleKey = GlobalKey();
  final GlobalKey dashboardBranchKey = GlobalKey();
  final GlobalKey dashboardAdsKey = GlobalKey();
  final GlobalKey dashboardHelpKey = GlobalKey();
  final GlobalKey dashboardStrengthDateKey = GlobalKey();
  final GlobalKey dashboardStrengthCardsKey = GlobalKey();
  final GlobalKey dashboardStrengthTableKey = GlobalKey();
  final GlobalKey dashboardCommitmentsKey = GlobalKey();
  final GlobalKey dashboardCommitmentsFiltersKey = GlobalKey();
  final NotesTourHandles notesTour = NotesTourHandles();

  /// الجولة فتحت ملاحظة جديدة بنفسها (فتقفلها لما تخلص).
  bool _notesTourOpenedEditor = false;

  void resetSaderDocDetailsKeys() {
    saderDocTabsKey = GlobalKey();
    saderDocSignatureButtonKey = GlobalKey();
    saderDocReturnButtonKey = GlobalKey();
    saderDocSaveButtonKey = GlobalKey();
    saderDocPenToolbarKey = GlobalKey();
    saderDocNavButtonsKey = GlobalKey();
    saderDocHelpButtonKey = GlobalKey();
  }

  TutorialCoachMark? _tutorialCoachMark;

  /// تظهر إيد ضاغطة على زرّي «الوارد حديثاً» و«الصادر حديثاً» أثناء تمييزهما.
  final ValueNotifier<bool> recentButtonsTapHint = ValueNotifier(false);

  void dismissTour() {
    recentButtonsTapHint.value = false;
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

  bool hasSeenSendToManagerTour(SharedPreferences prefs) =>
      prefs.getBool(keyHasSeenSendToManagerTour) ?? false;

  Future<void> markSendToManagerTourAsSeen(SharedPreferences prefs) =>
      prefs.setBool(keyHasSeenSendToManagerTour, true);

  void _markSendToManagerTourIfShown(SharedPreferences prefs) {
    if (docSendToManagerButtonKey.currentContext != null) {
      markSendToManagerTourAsSeen(prefs);
    }
  }

  bool hasSeenSaderDocDetailsTour(SharedPreferences prefs) =>
      prefs.getBool(keyHasSeenSaderDocDetailsTour) ?? false;

  Future<void> markSaderDocDetailsTourAsSeen(SharedPreferences prefs) =>
      prefs.setBool(keyHasSeenSaderDocDetailsTour, true);

  bool hasSeenDashboardTour(SharedPreferences prefs) =>
      prefs.getBool(keyHasSeenDashboardTour) ?? false;

  Future<void> markDashboardTourAsSeen(SharedPreferences prefs) =>
      prefs.setBool(keyHasSeenDashboardTour, true);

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
  /// موضع كارت الشرح جوه منطقة الهدف (أعلى المنطقة وفي النص أفقياً)،
  /// عشان الكارت يفضل ظاهر حتى لو المنطقة قريبة من أعلى الشاشة.
  CustomTargetContentPosition _cardInsideTarget(
    GlobalKey key, {
    double cardWidth = 360,
  }) {
    final ctx = key.currentContext!;
    final box = ctx.findRenderObject()! as RenderBox;
    final origin = box.localToGlobal(Offset.zero);
    final screen = MediaQuery.sizeOf(ctx);
    const chrome = 32.0;
    final maxLeft = screen.width - cardWidth - chrome - 12;
    final centered = origin.dx + (box.size.width - cardWidth) / 2;
    final left = centered < 8 ? 8.0 : (centered > maxLeft ? maxLeft : centered);
    final topWanted = origin.dy + 16;
    final maxTop = screen.height - 300;
    final top = topWanted > maxTop ? (maxTop < 8 ? 8.0 : maxTop) : topWanted;
    return CustomTargetContentPosition(top: top, left: left);
  }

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
    if (!saderMode && _isKeyRendered(waredTreeKey)) {
      rawSteps.add({
        'id': 'wared_tree',
        'key': waredTreeKey,
        'align': ContentAlign.left,
        'cardAlignment': Alignment.centerRight,
        'shape': ShapeLightFocus.RRect,
        'radius': 12.0,
        'title': 'الوارد',
        'desc':
            '• وارد حديثاً: للاطلاع واتخاذ الإجراءات وتكليف الضباط والأفرع.\n\n• أرشيف الوارد: للاطلاع على المكاتبات الواردة سابقاً.',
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
            '• صادر حديثاً: لمراجعة المكاتبات والتصديق عليها أو رفضها.\n\n• أرشيف الصادر: للاطلاع على المكاتبات التي تم تصديرها للجهات ومتابعة حالتها.',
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
            ? 'يمكنك البحث السريع في مكاتبات الصادر عن طريق رقم الأرشيف أو الموضوع أو الشأن أو الجهة.'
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
    final activeFilterKey =
        saderMode ? saderFilterActionsKey : filterActionsKey;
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
            ? 'تصفية مكاتبات الصادر حسب حالة التصديق:\n• منتظر التصديق: لعرض المكاتبات المطلوب اتخاذ قرار بشأنها.\n• تم التصديق: لعرض المكاتبات المعتمدة.\n• لم يتم التصديق: لعرض المكاتبات المرفوضة.\n• الكل: لعرض جميع المكاتبات.\n\nأو اختيار «الأمانة» لعرض مكاتبات الأمانة فقط.'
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
        'desc': saderMode
            ? 'اضغط هنا لتحديد فترة زمنية (من – إلى) لعرض مكاتبات الصادر الخاصة بهذه الفترة فقط.'
            : 'اضغط هنا لتحديد فترة زمنية (من – إلى) لعرض المكاتبات الخاصة بهذه الفترة فقط.',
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
        'desc': saderMode
            ? 'اضغط هنا لسحب آخر مكاتبات الصادر والتحديثات من السيرفر.\n\nيمكنك أيضاً التحديث بسحب الشاشة للأسفل.'
            : 'اضغط هنا لسحب آخر المكاتبات والتحديثات من السيرفر.\n\nيمكنك أيضاً التحديث بسحب الشاشة للأسفل.',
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
        'title': saderMode ? 'جدول مكاتبات الصادر' : 'جدول المكاتبات',
        'desc': saderMode
            ? 'هنا تظهر مكاتبات الصادر وتفاصيلها (رقم القيد، الموضوع، الجهة، التاريخ، وحالة التصديق).\n\nاضغط على أي مكاتبة لعرضها والتصديق عليها.'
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
      onFinish: () {
        markDocDetailsTourAsSeen(prefs);
        _markSendToManagerTourIfShown(prefs);
      },
      onSkip: () {
        markDocDetailsTourAsSeen(prefs);
        _markSendToManagerTourIfShown(prefs);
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
            '• المكاتبة: استعراض ملف المكاتبة والتأشير والتوقيع والتوزيع عليها.\n\n• بيانات المكاتبة والمرفقات: للاطلاع على تفاصيل المكاتبة ومرفقاتها.\n\n• إيماءً: تظهر هنا المكاتبات المربوطة (الإيماءات) بهذه المكاتبة.\n\n• مسار التوزيع: لمتابعة مراحل إرسال وتوجيه المكاتبة وحالة الاستلام والإجراءات المتخذة.\n\n• التوزيعات والتأشيرات: لتوزيع المكاتبة للأفرع والضباط ووضع التأشيرات.',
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

    if (docSendToManagerButtonKey.currentContext != null) {
      rawSteps.add({
        'id': 'doc_send_to_manager',
        'key': docSendToManagerButtonKey,
        'align': ContentAlign.left,
        'shape': ShapeLightFocus.RRect,
        'radius': 8.0,
        'title': 'إرسال للمدير',
        'desc':
            'يرسل مقترح التوزيعات الذي اخترته إلى السيد المدير. التوزيع هنا مقترح، والاعتماد يتم عند المدير.',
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
            'حفظ كافة التأشيرات والتوقيعات والتوزيعات، وإرسال المكاتبة والانتقال تلقائياً للمكاتبة التالية مباشرة.',
      });
    }

    if (docPenToolbarKey.currentContext != null) {
      rawSteps.add({
        'id': 'doc_pen',
        'key': docPenToolbarKey,
        'align': ContentAlign.right,
        'shape': ShapeLightFocus.RRect,
        'radius': 8.0,
        'title': 'أدوات القلم والتأشيرة الصوتية',
        'desc':
            '• الوضع الرأسي: تكبير وعرض المكاتبة في الوضع الرأسي.\n\n• وضع القلم: تفعيل أو إيقاف الكتابة والتأشير اليدوي الحر بالقلم.\n\n• تراجع: التراجع عن آخر خط تم رسمه بالقلم.\n\n• الميكروفون: لتسجيل التأشيرات الصوتية.',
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
            'التنقل المباشر للمكاتبة السابقة أو التالية، مع عرض عداد المكاتبات المتبقية.',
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

  /// شرح زر إرسال للمدير وحده، لمن أنهى دليل المكاتبة قبل إضافة الزر.
  Future<void> showSendToManagerStep(BuildContext context) async {
    final prefs = Get.isRegistered<MyServices>()
        ? Get.find<MyServices>().sharedPreferences
        : await SharedPreferences.getInstance();
    if (hasSeenSendToManagerTour(prefs)) return;
    if (docSendToManagerButtonKey.currentContext == null) return;
    if (!context.mounted) return;

    final targets = _buildTargetsFromRawSteps([
      {
        'id': 'doc_send_to_manager',
        'key': docSendToManagerButtonKey,
        'align': ContentAlign.left,
        'shape': ShapeLightFocus.RRect,
        'radius': 8.0,
        'title': 'إرسال للمدير',
        'desc':
            'يرسل مقترح التوزيعات الذي اخترته إلى السيد المدير. التوزيع هنا مقترح، والاعتماد يتم عند المدير.',
      },
    ]);
    if (targets.isEmpty) return;

    dismissTour();
    _tutorialCoachMark = TutorialCoachMark(
      targets: targets,
      colorShadow: const Color(0xFF001C30),
      opacityShadow: 0.87,
      paddingFocus: 10,
      pulseEnable: true,
      hideSkip: true,
      onFinish: () => markSendToManagerTourAsSeen(prefs),
      onSkip: () {
        markSendToManagerTourAsSeen(prefs);
        return true;
      },
    )..show(context: context);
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
        'title': 'أدوات القلم والتأشيرة الصوتية',
        'desc':
            '• الوضع الرأسي: تكبير وعرض المكاتبة في الوضع الرأسي.\n\n• وضع القلم: تفعيل أو إيقاف الكتابة والتأشير اليدوي الحر بالقلم.\n\n• تراجع: التراجع عن آخر خط تم رسمه بالقلم.\n\n• الميكروفون: لتسجيل التأشيرات الصوتية.',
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
            'التنقل المباشر للمكاتبة السابقة أو التالية، مع عرض عداد المكاتبات المتبقية.',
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
  //  Dashboard Tour  (لوحة المعلومات)
  // ========================================================
  Future<void> showDashboardTour(
    BuildContext context, {
    bool force = true,
    int section = 0,
  }) async {
    final prefs = Get.isRegistered<MyServices>()
        ? Get.find<MyServices>().sharedPreferences
        : await SharedPreferences.getInstance();

    if (!force && hasSeenDashboardTour(prefs)) return;
    if (!force) await markDashboardTourAsSeen(prefs);

    if (!context.mounted) return;
    if (!force) await Future.delayed(const Duration(milliseconds: 600));
    if (!context.mounted) return;

    // لو المحرر مفتوح بالفعل (ممكن فيه كتابة المستخدم) منقفلوش ولا
    // نفتح غيره: الجولة تشرح المحرر المفتوح بس.
    final editorWasOpen =
        section == 3 && (notesTour.isEditorOpen?.call() ?? false);
    _notesTourOpenedEditor = false;

    final targets = _createDashboardTargets(
      section,
      MediaQuery.sizeOf(context),
      notesEditorWasOpen: editorWasOpen,
    );
    if (targets.isEmpty) return;

    dismissTour();

    void cleanup() {
      recentButtonsTapHint.value = false;
      if (_notesTourOpenedEditor) {
        _notesTourOpenedEditor = false;
        notesTour.closeEditor?.call();
      }
    }

    recentButtonsTapHint.value = false;
    _tutorialCoachMark = TutorialCoachMark(
      targets: targets,
      colorShadow: const Color(0xFF001C30),
      opacityShadow: 0.87,
      paddingFocus: 10,
      pulseEnable: true,
      hideSkip: true,
      beforeFocus: (target) async {
        recentButtonsTapHint.value =
            target.identify == 'dashboard_personal_kpi' ||
                target.identify == 'dashboard_kpi';
        if (section == 3) {
          await _prepareNotesStep(target, ownsEditor: !editorWasOpen);
        }
      },
      onFinish: () {
        cleanup();
        markDashboardTourAsSeen(prefs);
      },
      onSkip: () {
        cleanup();
        markDashboardTourAsSeen(prefs);
        return true;
      },
    )..show(context: context);
  }

  // ─── خطوات «ملاحظاتي»: كل خطوة محتاجة حالة معيّنة للشاشة ───
  static const Set<String> _notesListSteps = {'dashboard_notes_toolbar'};
  static const Set<String> _notesPenSteps = {
    'dashboard_notes_mode',
    'dashboard_notes_pen_tools',
    'dashboard_notes_pen_canvas',
    'dashboard_notes_pen_pager',
  };
  static const Set<String> _notesTextSteps = {
    'dashboard_notes_text_tools',
    'dashboard_notes_text_area',
    'dashboard_notes_mic',
  };

  /// يجهّز الشاشة للخطوة: يفتح ملاحظة جديدة / يبدّل الوضع / يرجع للقائمة،
  /// ويستنى لحد ما العنصر المستهدف يظهر.
  Future<void> _prepareNotesStep(
    TargetFocus target, {
    required bool ownsEditor,
  }) async {
    final id = target.identify as String?;
    if (id == null || !id.startsWith('dashboard_notes_')) return;
    final h = notesTour;
    final open = h.isEditorOpen?.call() ?? false;

    if (_notesListSteps.contains(id)) {
      if (open && ownsEditor) {
        h.closeEditor?.call();
        _notesTourOpenedEditor = false;
      }
    } else {
      if (!open) {
        if (!ownsEditor) return;
        h.openNewNote?.call();
        _notesTourOpenedEditor = h.isEditorOpen?.call() ?? false;
      }
      if (_notesPenSteps.contains(id)) {
        h.setDrawMode?.call(true);
      } else if (_notesTextSteps.contains(id)) {
        h.setDrawMode?.call(false);
      }
    }

    final key = target.keyTarget;
    if (key is GlobalKey) {
      for (var i = 0; i < 30; i++) {
        await WidgetsBinding.instance.endOfFrame;
        if (_isKeyRendered(key)) break;
        await Future.delayed(const Duration(milliseconds: 50));
      }
    }
    // وقت قصير عشان التخطيط يستقر قبل حساب مكان الهدف.
    await Future.delayed(const Duration(milliseconds: 120));
    await WidgetsBinding.instance.endOfFrame;
  }

  /// كارت في منتصف الشاشة أفقياً وعلى ارتفاع نسبي (للعناصر الكبيرة اللي
  /// لسه مش ظاهرة وقت بناء الخطوات).
  CustomTargetContentPosition _cardAtScreen(
    Size screen, {
    double topFraction = 0.3,
    double cardWidth = 360,
  }) {
    const chrome = 32.0;
    final maxLeft = screen.width - cardWidth - chrome - 12;
    final centered = (screen.width - cardWidth) / 2;
    final left = centered < 8 ? 8.0 : (centered > maxLeft ? maxLeft : centered);
    final maxTop = screen.height - 300;
    final wanted = screen.height * topFraction;
    final top = wanted > maxTop ? (maxTop < 8 ? 8.0 : maxTop) : wanted;
    return CustomTargetContentPosition(top: top, left: left);
  }

  List<TargetFocus> _createDashboardTargets(
    int section,
    Size screen, {
    bool notesEditorWasOpen = false,
  }) {
    final List<Map<String, dynamic>> rawSteps = [];

    void addStep({
      required String id,
      required GlobalKey key,
      required ContentAlign align,
      required String title,
      required String desc,
      double radius = 12,
      CustomTargetContentPosition? customPosition,
      AlignmentGeometry? cardAlignment,
      bool assumeRendered = false,
    }) {
      if (!assumeRendered && !_isKeyRendered(key)) return;
      rawSteps.add({
        'id': id,
        'key': key,
        'align': align,
        'shape': ShapeLightFocus.RRect,
        'radius': radius,
        'title': title,
        'desc': desc,
        if (customPosition != null) 'customPosition': customPosition,
        if (cardAlignment != null) 'cardAlignment': cardAlignment,
      });
    }

    if (section == 0) {
      addStep(
        id: 'dashboard_tabs',
        key: dashboardTabsKey,
        align: ContentAlign.bottom,
        radius: 14,
        title: 'احصائيات الأرشيف',
        desc:
            'أعداد الوارد والصادر والتكليفات خلال الفترة التي تختارها. الخطوات التالية تشرح كل جزء ظاهر في هذه التاب.',
      );

      addStep(
        id: 'dashboard_filters',
        key: dashboardFiltersKey,
        align: ContentAlign.bottom,
        radius: 8,
        title: 'تحديد الفترة',
        desc:
            'اختر أسبوعاً أو شهراً، أو حدّد فترة من التقويم.\n\nأرقام احصائيات الأرشيف تتحدث حسب هذه الفترة. ويمكن سحب الشاشة للأسفل لتحديث البيانات.',
      );

      addStep(
        id: 'dashboard_personal_kpi',
        key: dashboardPersonalKpiKey,
        align: ContentAlign.bottom,
        title: 'الوارد والصادر الشخصي',
        desc:
            '• الوارد: العدد الكلي، والوارد حديثاً، وما تم توزيعه. اضغط «الوارد حديثاً» للانتقال إلى مكاتباته.\n\n• الصادر: العدد الكلي، والصادر حديثاً، وما تم التصديق عليه. اضغط «صادر حديثاً» لعرضه.',
      );

      addStep(
        id: 'dashboard_unit_kpi',
        key: dashboardUnitKpiKey,
        align: ContentAlign.bottom,
        title: 'وارد الوحدة وصادر الوحدة',
        desc:
            'عدد مكاتبات وارد الوحدة بالكامل وصادر الوحدة بالكامل خلال الفترة المحددة.',
      );

      addStep(
        id: 'dashboard_kpi',
        key: dashboardKpiKey,
        align: ContentAlign.bottom,
        title: 'وارد وصادر الوحدة والشخصي',
        desc:
            '• الوارد والصادر الشخصي: الإجمالي، والحديث، وما تم توزيعه أو التصديق عليه. اضغط البطاقة الداخلية للانتقال إلى الوارد أو الصادر حديثاً.\n\n• وارد الوحدة وصادر الوحدة: العدد الكامل خلال الفترة المحددة.',
      );

      addStep(
        id: 'dashboard_taklef',
        key: dashboardTaklefKey,
        align: ContentAlign.top,
        title: 'التكليفات',
        desc:
            '• إجمالي التوزيع للأفرع: كل التوزيعات في الفترة.\n\n• تم الإطلاع: ما فُتح واطُّلِع عليه.\n\n• لم يتم الإطلاع: ما زال معلّقاً.',
      );

      addStep(
        id: 'dashboard_performance',
        key: dashboardPerformanceKey,
        align: ContentAlign.top,
        title: 'مستوى الأداء اليومي',
        desc: 'نسبة ما تم الإطلاع عليه من إجمالي التوزيعات.',
      );

      addStep(
        id: 'dashboard_middle',
        key: dashboardMiddleKey,
        align: ContentAlign.top,
        title: 'التكليفات ومستوى الأداء',
        desc:
            '• إجمالي التوزيع للأفرع، وتم الإطلاع، ولم يتم الإطلاع.\n\n• مستوى الأداء اليومي: نسبة ما تم الإطلاع عليه من إجمالي التوزيعات.',
      );

      addStep(
        id: 'dashboard_branch',
        key: dashboardBranchKey,
        align: ContentAlign.top,
        title: 'التوزيع حسب الفرع',
        desc:
            '• التوزيعات التي تم الإطلاع عليها حسب الفرع.\n\n• التوزيعات التي لم يتم الإطلاع عليها حسب الفرع.\n\nاضغط أي جزء في الرسم لإبرازه.',
      );

      if (_isKeyRendered(dashboardAdsKey)) {
        final adsBox =
            dashboardAdsKey.currentContext!.findRenderObject()! as RenderBox;
        final adsOrigin = adsBox.localToGlobal(Offset.zero);
        final screen = MediaQuery.sizeOf(dashboardAdsKey.currentContext!);
        const cardWidth = 360.0;
        const cardChrome = 32.0;
        var cardLeft = adsOrigin.dx + adsBox.size.width + 16;
        final maxLeft = screen.width - cardWidth - cardChrome - 12;
        if (cardLeft > maxLeft) cardLeft = maxLeft;
        if (cardLeft < 8) cardLeft = 8;
        addStep(
          id: 'dashboard_ads',
          key: dashboardAdsKey,
          align: ContentAlign.custom,
          customPosition: CustomTargetContentPosition(
            top: adsOrigin.dy + 12,
            left: cardLeft,
          ),
          cardAlignment: Alignment.topLeft,
          title: 'الإعلانات',
          desc: 'مساحة الإعلانات بجانب اللوحة. مرّر بينها أو اضغط للانتقال.',
        );
      }
    } else if (section == 1) {
      addStep(
        id: 'dashboard_strength_date',
        key: dashboardStrengthDateKey,
        align: ContentAlign.bottom,
        radius: 8,
        title: 'التمام اليومي',
        desc:
            'بيانات التمام بتيجي من منظومة العمل اليومي، وبتعرض قوة الوحدة عن اليوم الحالي.\n\nاسحب الشاشة للأسفل لتحديث البيانات. ولو الجهاز غير متصل، بتفضل آخر نسخة محفوظة.',
      );
      // الكارت بيتحط جوه المنطقة نفسها (مش فوقها) عشان ما يطلعش برا الشاشة.
      if (_isKeyRendered(dashboardStrengthCardsKey)) {
        addStep(
          id: 'dashboard_strength_cards',
          key: dashboardStrengthCardsKey,
          align: ContentAlign.custom,
          radius: 12,
          customPosition: _cardInsideTarget(dashboardStrengthCardsKey),
          cardAlignment: Alignment.topLeft,
          title: 'التمام',
          desc:
              'بيعرض قوة الوحدة، وأعداد الضباط وضباط الصف والجنود، ونسبة التواجد، وتمام الخوارج.\n\nاضغط أي كارت منهم، والجدول اللي على الشمال هيعرض الأسماء المطابقة.',
        );
      }
      if (_isKeyRendered(dashboardStrengthTableKey)) {
        addStep(
          id: 'dashboard_strength_table',
          key: dashboardStrengthTableKey,
          align: ContentAlign.custom,
          radius: 12,
          customPosition: _cardInsideTarget(dashboardStrengthTableKey),
          cardAlignment: Alignment.topLeft,
          title: 'الأسماء',
          desc:
              'بيعرض الأسماء والخوارج على حسب اللي اخترته في الجزء اليمين:\n\n• لو اخترت قوة: كل الأسماء.\n• لو اخترت موجود: الموجودين.\n• لو اخترت خارج: الخوارج مع سبب الغياب.\n\nتقدر تبحث بالاسم أو الرتبة أو الدرجة.',
        );
      }
    } else if (section == 2) {
      if (_isKeyRendered(dashboardCommitmentsKey)) {
        addStep(
          id: 'dashboard_commitments',
          key: dashboardCommitmentsKey,
          align: ContentAlign.custom,
          radius: 16,
          customPosition: _cardInsideTarget(dashboardCommitmentsKey),
          cardAlignment: Alignment.topLeft,
          title: 'تقويم الالتزامات',
          desc:
              '• اضغط على أي يوم لعرض الالتزامات اللي فيه.\n• اسحب الشاشة للأسفل لتحديث الالتزامات.\n• بدّل الشهر والسنة من الأسهم فوق التقويم.',
        );
      }
      if (_isKeyRendered(dashboardCommitmentsFiltersKey)) {
        addStep(
          id: 'dashboard_commitments_filters',
          key: dashboardCommitmentsFiltersKey,
          align: ContentAlign.top,
          radius: 16,
          title: 'فلاتر الالتزامات',
          desc:
              'الفلاتر تحت التقويم: جميع الالتزامات، أو التزامات المدير، أو النائب، أو الأفرع.\n\nاضغط أي فلتر وهيعرض التقويم الالتزامات الخاصة بيه بس.',
        );
      }
      if (_isKeyRendered(dashboardCommitmentsKey)) {
        addStep(
          id: 'dashboard_commitments_alerts',
          key: dashboardCommitmentsKey,
          align: ContentAlign.custom,
          radius: 16,
          customPosition: _cardInsideTarget(dashboardCommitmentsKey),
          cardAlignment: Alignment.topLeft,
          title: 'تنبيهات الالتزامات',
          desc:
              'بيوصلك تنبيه بالالتزام قبله بـ 24 ساعة، وتنبيه تاني قبله بساعتين. والتنبيه شغال سواء الجهاز متصل أو غير متصل.\n\nتقدر تشغّل صوت التنبيه أو تلغيه من «الإعدادات».',
        );
      }
    } else {
      // لو المحرر كان مفتوح قبل بدء الجولة منعرضش خطوات القائمة.
      if (!notesEditorWasOpen) {
        addStep(
          id: 'dashboard_notes_toolbar',
          key: notesTour.toolbarKey,
          align: ContentAlign.bottom,
          radius: 12,
          title: 'ملاحظاتك',
          desc:
              '• «ملاحظة جديدة» تفتح المحرر.\n• البحث في العنوان والنص.\n• عرض شبكة أو قائمة، والترتيب بالأحدث أو الأقدم أو العنوان.\n\nالملاحظات تُحفظ على جهازك وتظهر لك وحدك، أونلاين وأوفلاين.\n\nالخطوة الجاية هتفتح ملاحظة جديدة وتشرح لك أدواتها.',
        );
      }
      addStep(
        id: 'dashboard_notes_mode',
        key: notesTour.modeToggleKey,
        align: ContentAlign.bottom,
        radius: 10,
        assumeRendered: true,
        title: 'الكتابة والقلم',
        desc:
            'نفس الصفحة فيها الاتنين، والتبديل من هنا. الملاحظة بتفتح على القلم.\n\n• قلم: ترسم وتكتب بخط اليد فوق النص.\n• كتابة: تكتب وتنسّق بالكيبورد.\n\nالاختيار بيغيّر الأدوات اللي تحت، والصفحة نفسها ما بتتغيرش.',
      );
      addStep(
        id: 'dashboard_notes_pen_tools',
        key: notesTour.penToolsKey,
        align: ContentAlign.bottom,
        radius: 10,
        assumeRendered: true,
        title: 'أدوات القلم',
        desc:
            '• قلم وتمييز وممحاة، وتراجع وإعادة.\n• ألوان القلم: أسود وأزرق وأحمر وأخضر، وللتمييز ألوانه الخاصة ويظهر تحت الكتابة.\n• حجم الخط من القائمة.\n• في آخر الشريط: صفحة جديدة بالأخضر، وحذف الصفحة بالأحمر.\n\nالخط يترسم فوق النص ويفضل لازق فيه لما تعمل تمرير.',
      );
      addStep(
        id: 'dashboard_notes_pen_canvas',
        key: notesTour.penCanvasKey,
        align: ContentAlign.custom,
        radius: 12,
        assumeRendered: true,
        customPosition: _cardAtScreen(screen, topFraction: 0.3),
        cardAlignment: Alignment.topCenter,
        title: 'الصفحة',
        desc:
            'اكتب أو ارسم بإصبعك أو بالقلم على نفس صفحة النص. الأداة واللون المختارين من الشريط اللي فوق هما اللي بيتستخدموا.',
      );
      addStep(
        id: 'dashboard_notes_pen_pager',
        key: notesTour.penPagerKey,
        align: ContentAlign.top,
        radius: 12,
        assumeRendered: true,
        title: 'التنقّل بين الصفحات',
        desc:
            'كل صفحة ليها نصها وخط القلم بتاعها. من هنا تتنقّل بين الصفحة السابقة والتالية وتشوف رقم الصفحة الحالية.',
      );
      addStep(
        id: 'dashboard_notes_text_tools',
        key: notesTour.textToolsKey,
        align: ContentAlign.bottom,
        radius: 10,
        assumeRendered: true,
        title: 'أدوات وضع النص',
        desc:
            'بعد الضغط على «كتابة»، الشريط بقى مقسّم لمجموعات. من اليمين:\n\n• لون النص، ثم حجم الخط، ثم تمييز خلفية النص المحدد.\n• عريض ومائل وتحته خط.\n• تراجع وإعادة.\n• القوائم المرقّمة والنقطية والمهام.\n• المحاذاة.',
      );
      addStep(
        id: 'dashboard_notes_text_area',
        key: notesTour.textAreaKey,
        align: ContentAlign.custom,
        radius: 12,
        assumeRendered: true,
        customPosition: _cardAtScreen(screen, topFraction: 0.3),
        cardAlignment: Alignment.topCenter,
        title: 'منطقة الكتابة',
        desc:
            'اكتب ملاحظتك هنا، والتنسيق من الشريط اللي فوقها. الاتجاه عربي وإنجليزي بيتظبط حسب السطر.',
      );
      addStep(
        id: 'dashboard_notes_mic',
        key: notesTour.micKey,
        align: ContentAlign.bottom,
        radius: 24,
        assumeRendered: true,
        title: 'الإملاء الصوتي',
        desc:
            'اضغط المايك وتكلّم، والكلام بيتحوّل لنص ويتضاف مكان المؤشر.',
      );
      addStep(
        id: 'dashboard_notes_alarm',
        key: notesTour.alarmKey,
        align: ContentAlign.bottom,
        radius: 24,
        assumeRendered: true,
        title: 'منبّه الملاحظة',
        desc:
            'حدّد موعداً ينبّهك بالملاحظة. لما تحدد منبّه يتغيّر لون الجرس.',
      );
      addStep(
        id: 'dashboard_notes_save',
        key: notesTour.saveKey,
        align: ContentAlign.bottom,
        radius: 10,
        assumeRendered: true,
        title: 'حفظ الملاحظة',
        desc:
            'زر «حفظ» يثبّت الملاحظة على جهازك ويرجّعك للقائمة. وزر الرجوع يسألك لو في تعديلات لسه ما اتحفظتش.',
      );
    }

    addStep(
      id: 'dashboard_help',
      key: dashboardHelpKey,
      align: ContentAlign.bottom,
      radius: 20,
      title: 'إعادة تشغيل الدليل',
      desc:
          'يمكنك إعادة تشغيل دليل التاب المفتوحة في أي وقت بالضغط على هذه الأيقونة.',
    );

    return _buildTargetsFromRawSteps(rawSteps, width: 360);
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
