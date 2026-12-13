import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:newmsdcarcheive/controller/document_details_controller_wared.dart';
import 'package:newmsdcarcheive/core/constant/color.dart';
import 'package:newmsdcarcheive/core/constant/themes.dart';
import 'package:newmsdcarcheive/core/database/wared_inbox_scope.dart';
import 'package:newmsdcarcheive/core/services/services.dart';
import 'package:newmsdcarcheive/model/distribution_step_model.dart';
import 'package:newmsdcarcheive/model/document_model.dart';
import 'package:newmsdcarcheive/view/widgets/document_detail/documents_details_tabs.dart';
import 'package:newmsdcarcheive/view/widgets/document_detail/tab_row.dart';
import 'package:newmsdcarcheive/view/widgets/document_detail/wared/distribution_path_wared.dart';
import 'package:newmsdcarcheive/view/widgets/document_detail/wared/document_info_tab_wared.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeWaredController extends DocumentDetailsControllerWared {
  int loadStepsCalls = 0;
  bool lastForceRefresh = false;

  @override
  Future<void> loadDistributionSteps([
    DocumentModel? targetDoc,
    bool forceRefresh = false,
  ]) async {
    loadStepsCalls++;
    lastForceRefresh = forceRefresh;
  }
}

DocumentModel _sampleDoc() => DocumentModel(
      documentId: 'DOC_100',
      documentNumber: '59389',
      documentTitle: 'بشأن متابعة خطة التدريب السنوية وتقارير التنفيذ',
      documentSubject: 'تدريب',
      documentDate: '2026/11/24',
      documentTime: '10:30',
      fromDep: 'فرع العمليات',
      toDep: 'إدارة النظم',
      fromDistDep: 'فرع التخطيط',
      security: 'عادي',
      priority: 'عادي',
      managerNotes: 'برجاء العرض والمتابعة',
      deputyNotes: 'للعلم والتنفيذ',
      managerFlag: '0',
      deputyFlag: '0',
      fromManager: '0',
      fromDeputy: '0',
      docInNo: '20073',
    );

List<DistributionStepModel> _sampleSteps() => const [
      DistributionStepModel(
        stepIndex: 1,
        stepTitle: 'توجيه / تكليف',
        senderTitle: 'تم الإرسال من',
        senderName: 'لواء / أيمن عبدالله سالم',
        date: '2026/11/22',
        time: '10:42',
        receivers: [
          DistributionReceiver(
            name: 'عميد / أيمن محمد أبو بكر',
            isReceived: true,
            hasActionTaken: true,
            actionStatus: 'تم التنفيذ',
            actionDetails:
                'تم التنسيق مع الأفرع المختصة ومراجعة الموقف التنفيذي بالكامل',
          ),
          DistributionReceiver(
            name: 'عقيد / طارق حسن علي',
            branchName: 'فرع نظم المعلومات',
            isReceived: false,
            hasActionTaken: false,
          ),
          DistributionReceiver(
            name: 'مقدم / محمد حامد',
            branchName: 'فرع العمليات',
            isReceived: true,
            hasActionTaken: false,
          ),
        ],
      ),
      DistributionStepModel(
        stepIndex: 2,
        stepTitle: 'إحالة وتوجيه المكاتبة',
        senderTitle: 'تم الإرسال من',
        senderName: 'عميد / أيمن محمد أبو بكر',
        date: '2026/11/23',
        time: '13:15',
        receivers: [
          DistributionReceiver(
            name: 'رائد / محمود حسين',
            branchName: 'قسم الشبكات',
            isReceived: true,
            hasActionTaken: true,
            actionStatus: 'تم التنفيذ',
            actionDetails: 'تم إعداد الرد النهائي وإرساله',
          ),
        ],
      ),
    ];

Future<_FakeWaredController> _initController({
  List<DistributionStepModel> steps = const [],
  String error = '',
}) async {
  Get.reset();
  SharedPreferences.setMockInitialValues({'mgr_level': '1'});
  final prefs = await SharedPreferences.getInstance();
  final services = MyServices()..sharedPreferences = prefs;
  Get.put<MyServices>(services);

  final controller = _FakeWaredController();
  controller.documents.assignAll([_sampleDoc()]);
  controller.currentDocumentIndex.value = 0;
  controller.distributionSteps.assignAll(steps);
  controller.distributionStepsError.value = error;
  return controller;
}

List<String> _extractTabLabels(WidgetTester tester) {
  final tabBar = tester.widget<TabBar>(find.byType(TabBar));
  return tabBar.tabs
      .whereType<TabRow>()
      .map((tab) => tab.label)
      .toList(growable: false);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  tearDown(Get.reset);

  group('DocumentsDetailsTabs order & layout', () {
    testWidgets(
      'wared non-archive leadership renders 7 tabs in the requested order',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(1280, 800));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            home: const Directionality(
              textDirection: TextDirection.rtl,
              child: DefaultTabController(
                length: 7,
                child: Scaffold(
                  appBar: PreferredSize(
                    preferredSize: Size.fromHeight(60),
                    child: DocumentsDetailsTabs(
                      documentType: 'wared',
                      isArchive: false,
                      showTasheratTab: true,
                      attachmentsCount: 2,
                      relatedCount: 3,
                    ),
                  ),
                  body: SizedBox.shrink(),
                ),
              ),
            ),
          ),
        );

        expect(tester.takeException(), isNull);
        expect(
          _extractTabLabels(tester),
          const [
            'المكاتبة',
            'بيانات المكاتبة',
            'المرفقات',
            'إيماءً',
            'مسار التوزيع',
            'التوزيعات',
            'التأشيرات',
          ],
        );
      },
    );

    testWidgets(
      'wared archive renders 6 tabs with مسار التوزيع after إيماءً and hides التأشيرات',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(1280, 800));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            home: const Directionality(
              textDirection: TextDirection.rtl,
              child: DefaultTabController(
                length: 6,
                child: Scaffold(
                  appBar: PreferredSize(
                    preferredSize: Size.fromHeight(60),
                    child: DocumentsDetailsTabs(
                      documentType: 'wared',
                      isArchive: true,
                      showTasheratTab: true,
                    ),
                  ),
                  body: SizedBox.shrink(),
                ),
              ),
            ),
          ),
        );

        expect(tester.takeException(), isNull);
        expect(
          _extractTabLabels(tester),
          const [
            'المكاتبة',
            'بيانات المكاتبة',
            'المرفقات',
            'إيماءً',
            'مسار التوزيع',
            'التوزيعات',
          ],
        );
      },
    );

    testWidgets(
      'wared regular officer (showTasheratTab=false) renders 6 tabs in requested order',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(1024, 768));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            home: const Directionality(
              textDirection: TextDirection.rtl,
              child: DefaultTabController(
                length: 6,
                child: Scaffold(
                  appBar: PreferredSize(
                    preferredSize: Size.fromHeight(60),
                    child: DocumentsDetailsTabs(
                      documentType: 'wared',
                      isArchive: false,
                      showTasheratTab: false,
                    ),
                  ),
                  body: SizedBox.shrink(),
                ),
              ),
            ),
          ),
        );

        expect(tester.takeException(), isNull);
        expect(
          _extractTabLabels(tester),
          const [
            'المكاتبة',
            'بيانات المكاتبة',
            'المرفقات',
            'إيماءً',
            'مسار التوزيع',
            'التوزيعات',
          ],
        );
      },
    );

    testWidgets(
      'sader tabs remain unchanged with المؤيدات and المخطط الزمني',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(1280, 800));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            home: const Directionality(
              textDirection: TextDirection.rtl,
              child: DefaultTabController(
                length: 6,
                child: Scaffold(
                  appBar: PreferredSize(
                    preferredSize: Size.fromHeight(60),
                    child: DocumentsDetailsTabs(
                      documentType: 'sader',
                      showMoaydatTab: true,
                      moaydatCount: 1,
                    ),
                  ),
                  body: SizedBox.shrink(),
                ),
              ),
            ),
          ),
        );

        expect(tester.takeException(), isNull);
        expect(
          _extractTabLabels(tester),
          const [
            'المكاتبة',
            'بيانات المكاتبة',
            'المرفقات',
            'المؤيدات',
            'المخطط الزمني',
            'إيماءً',
          ],
        );
      },
    );

    testWidgets(
      '7 wared tabs fit without overflow across tablet and narrow widths',
      (tester) async {
        const widths = [1366.0, 1280.0, 1024.0, 800.0, 600.0, 420.0];
        addTearDown(() => tester.binding.setSurfaceSize(null));

        for (final w in widths) {
          await tester.binding.setSurfaceSize(Size(w, 600));
          await tester.pumpWidget(
            MaterialApp(
              theme: AppTheme.lightTheme,
              home: const Directionality(
                textDirection: TextDirection.rtl,
                child: DefaultTabController(
                  length: 7,
                  child: Scaffold(
                    appBar: PreferredSize(
                      preferredSize: Size.fromHeight(60),
                      child: DocumentsDetailsTabs(
                        documentType: 'wared',
                        isArchive: false,
                        showTasheratTab: true,
                        attachmentsCount: 5,
                        relatedCount: 2,
                      ),
                    ),
                    body: SizedBox.shrink(),
                  ),
                ),
              ),
            ),
          );
          await tester.pump();
          expect(tester.takeException(), isNull,
              reason: 'overflow at width $w');
        }
      },
    );
  });

  group('DocumentInfoTabWared separation', () {
    testWidgets(
      'does not embed DistributionPathWared and uses full width cleanly',
      (tester) async {
        final controller = await _initController(steps: _sampleSteps());
        final doc = _sampleDoc();
        addTearDown(() => tester.binding.setSurfaceSize(null));

        for (final size in const [Size(1280, 800), Size(600, 960)]) {
          await tester.binding.setSurfaceSize(size);
          await tester.pumpWidget(
            MaterialApp(
              theme: AppTheme.lightTheme,
              home: Directionality(
                textDirection: TextDirection.rtl,
                child: Scaffold(
                  body: DocumentInfoTabWared(
                    theme: AppTheme.lightTheme,
                    document: doc,
                    ManagerLevel: controller.managerLevel,
                    controller: controller,
                  ),
                ),
              ),
            ),
          );
          await tester.pump();

          expect(tester.takeException(), isNull, reason: 'at size $size');
          expect(find.byType(DistributionPathWared), findsNothing);
          expect(find.text('59389'), findsOneWidget);
          expect(find.text('فرع العمليات'), findsOneWidget);
        }
      },
    );

    testWidgets(
      'hides الفرع المختص in DocumentInfoTabWared for directionBranch only',
      (tester) async {
        final controller = await _initController(steps: _sampleSteps());
        final doc = _sampleDoc();
        addTearDown(() => tester.binding.setSurfaceSize(null));

        controller.setInboxScope(WaredInboxScope.directionBranch);
        await tester.binding.setSurfaceSize(const Size(1280, 800));
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            home: Directionality(
              textDirection: TextDirection.rtl,
              child: Scaffold(
                body: DocumentInfoTabWared(
                  theme: AppTheme.lightTheme,
                  document: doc,
                  ManagerLevel: controller.managerLevel,
                  controller: controller,
                ),
              ),
            ),
          ),
        );
        await tester.pump();

        expect(tester.takeException(), isNull);
        expect(find.textContaining('الفرع المختص'), findsNothing);
        expect(find.text('فرع التخطيط'), findsNothing);

        controller.setInboxScope(WaredInboxScope.recent);
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            home: Directionality(
              textDirection: TextDirection.rtl,
              child: Scaffold(
                body: DocumentInfoTabWared(
                  theme: AppTheme.lightTheme,
                  document: doc,
                  ManagerLevel: controller.managerLevel,
                  controller: controller,
                ),
              ),
            ),
          ),
        );
        await tester.pump();

        expect(find.textContaining('الفرع المختص'), findsOneWidget);
        expect(find.text('فرع التخطيط'), findsOneWidget);
      },
    );
  });

  group('DistributionPathWared full-screen responsive tab', () {
    testWidgets(
      'gives each receiver a dedicated row with receipt status beside name, action and details on the row below, and keeps right timeline rail',
      (tester) async {
        final controller = await _initController(steps: _sampleSteps());
        final doc = _sampleDoc();
        addTearDown(() => tester.binding.setSurfaceSize(null));

        const sizes = [
          Size(1366, 1024),
          Size(1280, 800),
          Size(1024, 1366),
          Size(800, 1280),
          Size(600, 960),
          Size(420, 800),
        ];

        for (final theme in [AppTheme.lightTheme, AppTheme.darkTheme]) {
          for (final size in sizes) {
            await tester.binding.setSurfaceSize(size);
            await tester.pumpWidget(
              MaterialApp(
                theme: theme,
                home: Directionality(
                  textDirection: TextDirection.rtl,
                  child: Scaffold(
                    body: DistributionPathWared(
                      controller: controller,
                      document: doc,
                      theme: theme,
                    ),
                  ),
                ),
              ),
            );
            await tester.pump();

            expect(
              tester.takeException(),
              isNull,
              reason: 'overflow at $size (${theme.brightness})',
            );
            expect(find.text('مسار التوزيع'), findsNothing);
            expect(find.textContaining('مرحلتان'), findsNothing);
            expect(find.byTooltip('تحديث مسار التوزيع'), findsNothing);
            expect(find.textContaining('لواء / أيمن عبدالله سالم'),
                findsOneWidget);
            expect(find.text('عميد / أيمن محمد أبو بكر'), findsOneWidget);
            expect(
              find.text('عقيد / طارق حسن علي (فرع نظم المعلومات)'),
              findsOneWidget,
            );
          }
        }

        // Verify exact layout geometry on wide tablet screen (1280x800)
        await tester.binding.setSurfaceSize(const Size(1280, 800));
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            home: Directionality(
              textDirection: TextDirection.rtl,
              child: Scaffold(
                body: DistributionPathWared(
                  controller: controller,
                  document: doc,
                  theme: AppTheme.lightTheme,
                ),
              ),
            ),
          ),
        );
        await tester.pump();

        // 1. Each receiver gets its own row (receiver 2 is below receiver 1 even on wide screens)
        final firstReceiverRect =
            tester.getRect(find.text('عميد / أيمن محمد أبو بكر'));
        final secondReceiverRect = tester.getRect(
          find.text('عقيد / طارق حسن علي (فرع نظم المعلومات)'),
        );
        expect(
          secondReceiverRect.top,
          greaterThan(firstReceiverRect.bottom + 12),
          reason: 'Each receiver must occupy its own dedicated row',
        );

        // 2. Receipt status sits beside receiver name on the same row (not below it)
        final firstReceiptStatusRect =
            tester.getRect(find.text('تم الاستلام').first);
        expect(
          (firstReceiptStatusRect.center.dy - firstReceiverRect.center.dy)
              .abs(),
          lessThan(10.0),
          reason:
              'Receipt status should be aligned horizontally beside the receiver name',
        );
        expect(
          firstReceiptStatusRect.right,
          lessThan(firstReceiverRect.left),
          reason: 'In RTL, receipt status appears to the left of receiver name',
        );

        // 3. Action taken sits below the receiver name row, with action details beside it
        final actionTakenRect =
            tester.getRect(find.textContaining('الإجراء المتخذ').first);
        final actionDetailsRect =
            tester.getRect(find.textContaining('تفاصيل الإجراء').first);
        expect(
          actionTakenRect.top,
          greaterThan(firstReceiverRect.bottom),
          reason: 'Action taken should appear below the name + receipt row',
        );
        expect(
          (actionTakenRect.top - actionDetailsRect.top).abs(),
          lessThan(10.0),
          reason:
              'Action details should sit beside action taken on the same row',
        );
        expect(
          actionDetailsRect.right,
          lessThan(actionTakenRect.left),
          reason:
              'In RTL, action details appear beside (to the left of) action taken',
        );

        // 4. Connected numbered timeline rail stays on the right side (higher dx in RTL)
        final stepOneBadgeRect = tester.getRect(find.text('1').first);
        expect(
          stepOneBadgeRect.left,
          greaterThan(firstReceiverRect.right),
          reason: 'Numbered timeline badge must sit on the right rail in RTL',
        );

        // 5. Receiver count badge is shown even when a step has only 1 receiver
        expect(
          find.byKey(const ValueKey('receivers-count-1')),
          findsOneWidget,
          reason:
              'Single-receiver steps should also display count badge 1 next to إلى',
        );
        expect(
          find.byKey(const ValueKey('receivers-count-3')),
          findsOneWidget,
        );

        // 6. Card header uses distinct dark primary color and card width is comfortably narrowed
        final headerFinder = find.byKey(const ValueKey('step-card-header-1'));
        expect(headerFinder, findsOneWidget);
        final headerContainer = tester.widget<Container>(headerFinder);
        final headerDecoration = headerContainer.decoration as BoxDecoration;
        expect(headerDecoration.color, AppColor.primaryColor);
        expect(
          tester.getSize(headerFinder).width,
          lessThanOrEqualTo(900.0),
          reason: 'Cards should be narrower than full 1280px screen width',
        );
      },
    );

    testWidgets(
      'renders cards only without header title, step count label, or refresh button',
      (tester) async {
        final singleStep = [_sampleSteps().first];
        final controller = await _initController(steps: singleStep);
        final doc = _sampleDoc();
        await tester.binding.setSurfaceSize(const Size(1280, 800));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            home: Directionality(
              textDirection: TextDirection.rtl,
              child: Scaffold(
                body: DistributionPathWared(
                  controller: controller,
                  document: doc,
                  theme: AppTheme.lightTheme,
                ),
              ),
            ),
          ),
        );
        await tester.pump();

        expect(tester.takeException(), isNull);
        expect(find.text('مسار التوزيع'), findsNothing);
        expect(find.text('مرحلة واحدة'), findsNothing);
        expect(find.byTooltip('تحديث مسار التوزيع'), findsNothing);
        expect(find.byIcon(Icons.refresh_rounded), findsNothing);
        expect(find.byIcon(Icons.outbox_rounded), findsNothing);
        expect(find.textContaining('لواء / أيمن عبدالله سالم'), findsOneWidget);
        expect(find.text('عميد / أيمن محمد أبو بكر'), findsOneWidget);
      },
    );

    testWidgets(
      'shows empty state and error retry state cleanly without overflow',
      (tester) async {
        final controller = await _initController(steps: const []);
        final doc = _sampleDoc();
        await tester.binding.setSurfaceSize(const Size(1280, 800));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            home: Directionality(
              textDirection: TextDirection.rtl,
              child: Scaffold(
                body: DistributionPathWared(
                  controller: controller,
                  document: doc,
                  theme: AppTheme.lightTheme,
                ),
              ),
            ),
          ),
        );
        await tester.pump();

        expect(tester.takeException(), isNull);
        expect(find.text('لم يتم توزيع المكاتبة بعد'), findsOneWidget);

        controller.distributionStepsError.value =
            'لا يوجد اتصال بالسيرفر لعرض مسار التوزيع';
        await tester.pump();

        expect(tester.takeException(), isNull);
        expect(find.text('إعادة المحاولة'), findsOneWidget);
        await tester.tap(find.text('إعادة المحاولة'));
        await tester.pump();
        expect(controller.lastForceRefresh, isTrue);
      },
    );

    testWidgets(
      'DocumentsDetailsTabs displays distributionStepsCount badge on مسار التوزيع',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(1280, 800));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            home: const Directionality(
              textDirection: TextDirection.rtl,
              child: DefaultTabController(
                length: 7,
                child: Scaffold(
                  appBar: PreferredSize(
                    preferredSize: Size.fromHeight(60),
                    child: DocumentsDetailsTabs(
                      documentType: 'wared',
                      isArchive: false,
                      showTasheratTab: true,
                      distributionStepsCount: 4,
                    ),
                  ),
                  body: SizedBox.shrink(),
                ),
              ),
            ),
          ),
        );
        await tester.pump();

        expect(tester.takeException(), isNull);
        expect(find.text('مسار التوزيع'), findsOneWidget);
        expect(find.text('4'), findsOneWidget);
      },
    );
  });
}
