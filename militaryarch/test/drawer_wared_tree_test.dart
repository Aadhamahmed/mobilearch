import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:newmsdcarcheive/controller/inbox_controller_wared_secondary.dart';
import 'package:newmsdcarcheive/controller/main_page_controller.dart';
import 'package:newmsdcarcheive/core/database/wared_inbox_scope.dart';
import 'package:newmsdcarcheive/core/database/wared_inbox_tables.dart';
import 'package:newmsdcarcheive/core/services/services.dart';
import 'package:newmsdcarcheive/core/sync/file_download_status.dart';
import 'package:newmsdcarcheive/model/document_model.dart';
import 'package:newmsdcarcheive/view/screen/inbox_page_wared_direction_branch.dart';
import 'package:newmsdcarcheive/view/widgets/mainpage/drawer_wared_tree.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _TestMainPageController extends MainPageController {
  @override
  // ignore: must_call_super
  void onInit() {
    loadUserData();
    rolePages = List<Widget>.generate(
      MainPageController.waredDirectionBranchPage + 1,
      (i) => i == MainPageController.waredDirectionBranchPage
          ? const InboxPageWaredDirectionBranch()
          : const SizedBox(),
    );
  }
}

Future<void> _pumpDrawerWaredTree(
  WidgetTester tester, {
  required String mgrLevel,
}) async {
  Get.reset();
  SharedPreferences.setMockInitialValues({
    'mgr_level': mgrLevel,
    'user_data': jsonEncode({
      'role': 3,
      'mgr_level': mgrLevel,
    }),
  });
  final prefs = await SharedPreferences.getInstance();
  final services = MyServices()..sharedPreferences = prefs;
  Get.put<MyServices>(services);
  Get.put<MainPageController>(_TestMainPageController());

  await tester.pumpWidget(
    const MaterialApp(
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          body: SizedBox(
            width: 250,
            child: DrawerWaredTree(
              extended: true,
              isDark: false,
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
}

void main() {
  tearDown(Get.reset);

  test('DrawerWaredTree.waredArchiveLabel returns expected label per leadership', () {
    expect(DrawerWaredTree.waredArchiveLabel(isLeadership: true), 'أرشيف الوارد');
    expect(DrawerWaredTree.waredArchiveLabel(isLeadership: false), 'وارد تم توزيعه');
  });

  testWidgets('keeps أرشيف الوارد and hides وارد اتجاه/الفرع in sidebar for manager (mgr_level = 1)', (tester) async {
    await _pumpDrawerWaredTree(tester, mgrLevel: '1');

    expect(find.text('أرشيف الوارد'), findsOneWidget);
    expect(find.text('وارد تم توزيعه'), findsNothing);
    expect(find.text('وارد اتجاه/الفرع'), findsNothing);
  });

  testWidgets('keeps أرشيف الوارد and hides وارد اتجاه/الفرع in sidebar for deputy (mgr_level = 2)', (tester) async {
    await _pumpDrawerWaredTree(tester, mgrLevel: '2');

    expect(find.text('أرشيف الوارد'), findsOneWidget);
    expect(find.text('وارد تم توزيعه'), findsNothing);
    expect(find.text('وارد اتجاه/الفرع'), findsNothing);
  });

  testWidgets('shows وارد اتجاه/الفرع under وارد تم توزيعه in sidebar when mgr_level is empty', (tester) async {
    await _pumpDrawerWaredTree(tester, mgrLevel: '');

    expect(find.text('وارد تم توزيعه'), findsOneWidget);
    expect(find.text('أرشيف الوارد'), findsNothing);
    expect(find.text('وارد اتجاه/الفرع'), findsOneWidget);

    final archiveBottom = tester.getBottomLeft(find.text('وارد تم توزيعه')).dy;
    final directionBranchTop =
        tester.getTopLeft(find.text('وارد اتجاه/الفرع')).dy;
    expect(directionBranchTop, greaterThanOrEqualTo(archiveBottom));
  });

  testWidgets('shows وارد اتجاه/الفرع under وارد تم توزيعه in sidebar when mgr_level is neither 1 nor 2', (tester) async {
    await _pumpDrawerWaredTree(tester, mgrLevel: '3');

    expect(find.text('وارد تم توزيعه'), findsOneWidget);
    expect(find.text('أرشيف الوارد'), findsNothing);
    expect(find.text('وارد اتجاه/الفرع'), findsOneWidget);

    final archiveBottom = tester.getBottomLeft(find.text('وارد تم توزيعه')).dy;
    final directionBranchTop =
        tester.getTopLeft(find.text('وارد اتجاه/الفرع')).dy;
    expect(directionBranchTop, greaterThanOrEqualTo(archiveBottom));

    await tester.tap(find.text('وارد اتجاه/الفرع'));
    await tester.pump();
    final ctrl = Get.find<MainPageController>();
    expect(ctrl.selectedPage.value, MainPageController.waredDirectionBranchPage);
  });

  testWidgets('blocks leadership from navigating to waredDirectionBranchPage', (tester) async {
    await _pumpDrawerWaredTree(tester, mgrLevel: '1');
    final ctrl = Get.find<MainPageController>();
    expect(ctrl.canSeeWaredDirectionBranch, isFalse);

    ctrl.changePage(MainPageController.waredDirectionBranchPage);
    tester.binding.scheduleFrame();
    await tester.pump();
    expect(ctrl.selectedPage.value, MainPageController.waredRecentPage);
  });

  test('WaredInboxScope.directionBranch is isolated and editable like recent wared', () {
    expect(WaredInboxTables.isValid(WaredInboxTables.directionBranch), isTrue);
    final scope = WaredInboxScope.fromSource(WaredInboxSource.directionBranch);
    expect(scope.documentsTable, 'documents_direction_branch');
    expect(scope.filesTable, 'documentFilesDirectionBranch');
    expect(scope.relatedTable, 'relatedDocumentsDirectionBranch');
    expect(scope.distributionsTable, 'distributionsDirectionBranch');
    expect(scope.inboxKind, DocumentInboxKind.waredDirectionBranch);
    expect(scope.inboxKind.label, 'وارد اتجاه/الفرع');
    expect(scope.isReadOnly, isFalse);
    expect(
      WaredInboxScope.fromDocumentsTable('documents_direction_branch'),
      same(WaredInboxScope.directionBranch),
    );
  });

  test(
      'countNewWaredDocuments counts only new undiversified documents (isDistributed != 1)',
      () {
    DocumentModel doc({required String id, required int isDistributed, int isChanged = 0}) {
      return DocumentModel(
        documentId: id,
        documentNumber: id,
        documentTitle: 'Doc $id',
        documentSubject: '',
        documentDate: '2026/11/24',
        documentTime: '10:00',
        fromDep: '',
        toDep: '',
        fromDistDep: '',
        security: '',
        priority: '',
        managerNotes: '',
        deputyNotes: '',
        managerFlag: '0',
        deputyFlag: '0',
        fromManager: '0',
        fromDeputy: '0',
        isDistributed: isDistributed,
        isChanged: isChanged,
      );
    }

    final docs = [
      doc(id: '1', isDistributed: 1),
      doc(id: '2', isDistributed: 0),
      doc(id: '3', isDistributed: 1),
      doc(id: '4', isDistributed: 0),
      doc(id: '5', isDistributed: 0, isChanged: 1),
    ];

    expect(
      InboxControllerWaredDirectionBranch.countNewWaredDocuments(docs),
      2,
    );
  });

  testWidgets(
      'DrawerWaredTree displays counter badge for وارد اتجاه/الفرع equal to new wared count',
      (tester) async {
    await _pumpDrawerWaredTree(tester, mgrLevel: '3');
    final ctrl = Get.find<MainPageController>();

    expect(find.text('2'), findsNothing);

    ctrl.waredDirectionBranchCount.value = 2;
    await tester.pump();

    expect(find.text('2'), findsOneWidget);

    ctrl.waredDirectionBranchCount.value = 0;
    await tester.pump();

    expect(find.text('2'), findsNothing);
  });
}
