import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:newmsdcarcheive/controller/document_details_controller_wared.dart';
import 'package:newmsdcarcheive/controller/inbox_controller_wared.dart';
import 'package:newmsdcarcheive/controller/inbox_controller_wared_secondary.dart';
import 'package:newmsdcarcheive/controller/main_page_controller.dart';
import 'package:newmsdcarcheive/core/api/app_mode.dart';
import 'package:newmsdcarcheive/core/database/wared_inbox_scope.dart';
import 'package:newmsdcarcheive/core/services/connection_service.dart';
import 'package:newmsdcarcheive/core/services/services.dart';
import 'package:newmsdcarcheive/core/services/workflow_tour_service.dart';
import 'package:newmsdcarcheive/core/sync/metadata_sync_service.dart';
import 'package:newmsdcarcheive/model/document_model.dart';
import 'package:newmsdcarcheive/view/screen/inbox_page_wared.dart';
import 'package:newmsdcarcheive/view/screen/inbox_page_wared_direction_branch.dart';
import 'package:newmsdcarcheive/view/widgets/document_detail/FilterSwitchOption.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _StubConnectionService extends ConnectionService {
  _StubConnectionService(AppMode mode) {
    currentMode.value = mode;
  }

  @override
  // ignore: must_call_super
  void onInit() {}

  @override
  // ignore: must_call_super
  void onClose() {}
}

class _StubMainPageController extends MainPageController {
  @override
  // ignore: must_call_super
  void onInit() {
    loadUserData();
    rolePages = const [SizedBox()];
  }
}

class _StubInboxControllerWared extends InboxControllerWared {
  @override
  // ignore: must_call_super
  void onInit() {}

  @override
  Future<void> loadDocuments() async {}
}

class _StubInboxControllerWaredDirectionBranch
    extends InboxControllerWaredDirectionBranch {
  @override
  // ignore: must_call_super
  void onInit() {
    isDistributedFilter.value =
        InboxControllerWaredDirectionBranch.filterNewWared;
  }

  @override
  Future<void> loadDocuments() async {}

  @override
  void filterDocumentsByDistribution(String filter) {
    amanahOnly.value = false;
    isDistributedFilter.value = filter;
  }
}

class _StubDocumentDetailsControllerWared
    extends DocumentDetailsControllerWared {
  @override
  // ignore: must_call_super
  void onInit() {}

  @override
  Future<void> getManagerLevel() async {}
}

DocumentModel _doc({
  required String id,
  required String title,
  required int isDistributed,
  int isChanged = 0,
}) {
  return DocumentModel(
    documentId: id,
    documentNumber: id,
    documentTitle: title,
    documentSubject: '',
    documentDate: '2026/11/22',
    documentTime: '11:00',
    fromDep: 'جهة',
    toDep: 'فرع شئون الضباط',
    fromDistDep: '',
    security: 'سري',
    priority: 'عاجل',
    managerNotes: '',
    deputyNotes: '',
    managerFlag: '0',
    deputyFlag: '0',
    fromManager: '0',
    fromDeputy: '0',
    importedDate: '',
    isDistributed: isDistributed,
    isChanged: isChanged,
  );
}

Future<InboxControllerWaredDirectionBranch> _pumpWaredPage(
  WidgetTester tester, {
  required Widget page,
  required AppMode mode,
}) async {
  Get.reset();
  tester.view.physicalSize = const Size(1280, 800);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
    Get.reset();
  });

  SharedPreferences.setMockInitialValues({
    WorkflowTourService.keyHasSeenTour: true,
    'mgr_level': '3',
    'user_data': jsonEncode({
      'role': 3,
      'mgr_level': '3',
      'branch_code': '9990760015',
    }),
  });
  final prefs = await SharedPreferences.getInstance();
  final services = MyServices()..sharedPreferences = prefs;
  Get.put<MyServices>(services);
  Get.put<ConnectionService>(_StubConnectionService(mode));
  Get.put<MainPageController>(_StubMainPageController());
  Get.put<InboxControllerWared>(_StubInboxControllerWared());
  final dirController = Get.put<InboxControllerWaredDirectionBranch>(
    _StubInboxControllerWaredDirectionBranch(),
  );
  Get.put<DocumentDetailsControllerWared>(
    _StubDocumentDetailsControllerWared(),
  );

  await tester.pumpWidget(
    GetMaterialApp(
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: page,
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 700));
  return dirController;
}

void main() {
  test('MetadataSyncService maps etgahfaraa STATUS_CODE 2 -> distributed, 1 -> new',
      () {
    expect(
      MetadataSyncService.isDirectionBranchDistributedFromApi(
        {'STATUS_CODE': 1.0},
      ),
      isFalse,
    );
    expect(
      MetadataSyncService.isDirectionBranchDistributedFromApi(
        {'STATUS_CODE': '1'},
      ),
      isFalse,
    );
    expect(
      MetadataSyncService.isDirectionBranchDistributedFromApi(
        {'STATUS_CODE': 2.0},
      ),
      isTrue,
    );
    expect(
      MetadataSyncService.isDirectionBranchDistributedFromApi(
        {'STATUS_CODE': 2},
      ),
      isTrue,
    );
    expect(
      MetadataSyncService.isDirectionBranchDistributedFromApi(
        {'STATUS_CODE': '2.0'},
      ),
      isTrue,
    );
    expect(
      MetadataSyncService.isDirectionBranchDistributedFromApi(const {}),
      isFalse,
    );
  });

  for (final mode in const [AppMode.online, AppMode.offline]) {
    testWidgets(
        'وارد اتجاه/الفرع shows [وارد جديد (default), تم التوزيع, كل المكاتبات] in RTL order ($mode)',
        (tester) async {
      final dirController = await _pumpWaredPage(
        tester,
        page: const InboxPageWaredDirectionBranch(),
        mode: mode,
      );

      expect(find.text('الأمانة'), findsNothing);
      expect(find.text('وارد جديد'), findsOneWidget);
      expect(find.text('تم التوزيع'), findsOneWidget);
      expect(find.text('كل المكاتبات'), findsOneWidget);

      // Default selected filter is "وارد جديد"
      expect(dirController.isDistributedFilter.value, 'وارد جديد');
      final newFilterWidget = tester.widget<FilterSwitchOption>(
        find.ancestor(
          of: find.text('وارد جديد'),
          matching: find.byType(FilterSwitchOption),
        ),
      );
      expect(newFilterWidget.value, newFilterWidget.groupValue);

      // Exact RTL order: وارد جديد (right) -> تم التوزيع (middle) -> كل المكاتبات (left)
      final newRect = tester.getRect(find.text('وارد جديد'));
      final distRect = tester.getRect(find.text('تم التوزيع'));
      final allRect = tester.getRect(find.text('كل المكاتبات'));
      expect(newRect.left, greaterThanOrEqualTo(distRect.right));
      expect(distRect.left, greaterThanOrEqualTo(allRect.right));

      // Verify actual filtering across all 3 tabs in this mode (online & offline!)
      final sampleDocs = [
        _doc(id: '1', title: 'اختبار التصدير الداخلي', isDistributed: 1),
        _doc(id: '2', title: 'اختبار الصادر3', isDistributed: 0),
        _doc(id: '3', title: 'اختبار التصدير الداخلي 2', isDistributed: 1),
        _doc(id: '4', title: 'testtesttest', isDistributed: 0),
      ];

      expect(
        dirController
            .filterExtraDocuments(sampleDocs)
            .map((d) => d.documentTitle)
            .toList(),
        ['اختبار الصادر3', 'testtesttest'],
      );

      await tester.tap(find.text('تم التوزيع'));
      await tester.pump();
      expect(dirController.isDistributedFilter.value, 'تم التوزيع');
      expect(
        dirController
            .filterExtraDocuments(sampleDocs)
            .map((d) => d.documentTitle)
            .toList(),
        ['اختبار التصدير الداخلي', 'اختبار التصدير الداخلي 2'],
      );

      await tester.tap(find.text('كل المكاتبات'));
      await tester.pump();
      expect(dirController.isDistributedFilter.value, 'كل المكاتبات');
      expect(dirController.filterExtraDocuments(sampleDocs).length, 4);

      dirController.setAmanahOnly(true);
      expect(dirController.amanahOnly.value, isFalse);
    });
  }

  testWidgets('الوارد حديثاً still shows الأمانة filter (regression check)',
      (tester) async {
    await _pumpWaredPage(
      tester,
      page: const InboxPageWared(source: WaredInboxSource.recent),
      mode: AppMode.online,
    );

    expect(find.text('الأمانة'), findsOneWidget);
    expect(find.text('كل المكاتبات'), findsOneWidget);
  });

  test(
      'Locally distributed document (isChanged = 1 or isDistributed = 1) moves to تم التوزيع and decrements newWaredCount',
      () {
    Get.reset();
    Get.put<ConnectionService>(_StubConnectionService(AppMode.online));
    final controller = _StubInboxControllerWaredDirectionBranch();

    // 4 documents from API: 2 distributed on server, 2 new
    final doc1 = _doc(id: '1', title: 'Doc 1', isDistributed: 1);
    final doc2 = _doc(id: '2', title: 'Doc 2', isDistributed: 0);
    final doc3 = _doc(id: '3', title: 'Doc 3', isDistributed: 1);
    final doc4 = _doc(id: '4', title: 'Doc 4', isDistributed: 0);

    expect(
      InboxControllerWaredDirectionBranch.countNewWaredDocuments([
        doc1,
        doc2,
        doc3,
        doc4,
      ]),
      2,
    );

    controller.filterDocumentsByDistribution(
      InboxControllerWaredDirectionBranch.filterNewWared,
    );
    expect(
      controller
          .filterExtraDocuments([doc1, doc2, doc3, doc4])
          .map((d) => d.documentId)
          .toList(),
      ['2', '4'],
    );

    // Now user distributes Doc 4 locally: isDistributed = 1, isChanged = 1
    final doc4DistributedLocally = _doc(
      id: '4',
      title: 'Doc 4',
      isDistributed: 1,
      isChanged: 1,
    );

    final updatedList = [doc1, doc2, doc3, doc4DistributedLocally];

    // newWaredCount must decrement from 2 to 1!
    expect(
      InboxControllerWaredDirectionBranch.countNewWaredDocuments(updatedList),
      1,
    );

    // Under «وارد جديد»: only Doc 2 remains!
    expect(
      controller
          .filterExtraDocuments(updatedList)
          .map((d) => d.documentId)
          .toList(),
      ['2'],
    );

    // Under «تم التوزيع»: Doc 1, Doc 3, and Doc 4 all appear!
    controller.filterDocumentsByDistribution(
      InboxControllerWaredDirectionBranch.filterDistributed,
    );
    expect(
      controller
          .filterExtraDocuments(updatedList)
          .map((d) => d.documentId)
          .toList(),
      ['1', '3', '4'],
    );
  });
}
