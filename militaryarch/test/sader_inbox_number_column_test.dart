import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:newmsdcarcheive/controller/document_details_controller_sader.dart';
import 'package:newmsdcarcheive/controller/inbox_controller_sader.dart';
import 'package:newmsdcarcheive/controller/inbox_controller_sader_archive.dart';
import 'package:newmsdcarcheive/controller/main_page_controller.dart';
import 'package:newmsdcarcheive/core/api/app_mode.dart';
import 'package:newmsdcarcheive/core/services/connection_service.dart';
import 'package:newmsdcarcheive/core/services/services.dart';
import 'package:newmsdcarcheive/core/services/workflow_tour_service.dart';
import 'package:newmsdcarcheive/core/sync/document_download_queue.dart';
import 'package:newmsdcarcheive/core/sync/file_download_status.dart';
import 'package:newmsdcarcheive/model/document_model._sader.dart';
import 'package:newmsdcarcheive/view/screen/inbox_page_sader.dart';
import 'package:newmsdcarcheive/view/screen/inbox_page_sader_archive.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _StubConnectionService extends ConnectionService {
  _StubConnectionService() {
    currentMode.value = AppMode.online;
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

class _StubInboxControllerSader extends InboxControllerSader {
  @override
  // ignore: must_call_super
  void onInit() {}

  @override
  Future<void> loadDocuments() async {}

  @override
  Future<void> applyAllFilters() async {}

  @override
  void setAmanahOnly(bool value) {
    amanahOnly.value = value;
  }
}

class _StubInboxControllerSaderArchive extends InboxControllerSaderArchive {
  @override
  // ignore: must_call_super
  void onInit() {}

  @override
  Future<void> loadDocuments() async {}

  @override
  void searchDocuments(String query) {}

  @override
  void setAmanahOnly(bool value) {
    amanahOnly.value = value;
  }
}

class _StubDocumentDownloadQueue extends DocumentDownloadQueue {
  @override
  Future<FileDownloadStatus> refreshStatusFromDisk(
    DocumentInboxKind kind,
    String docId,
  ) async =>
      FileDownloadStatus.notStarted;
}

class _StubDocumentDetailsControllerSader
    extends DocumentDetailsControllerSader {
  @override
  // ignore: must_call_super
  void onInit() {}
}

DocumentModelSader _saderDoc({
  String id = 'SADER_001',
  required String number,
  String title = 'بشأن اختبار عمود رقم الصادر',
}) =>
    DocumentModelSader(
      documentId: id,
      documentNumber: number,
      documentTitle: title,
      documentSubject: 'تدريب',
      documentDate: '2026/11/25',
      documentTime: '10:15',
      fromDep: 'فرع النظم',
      toDep: 'إدارة الإمداد',
      security: 'سري',
      priority: 'عاجل',
      sender: 'ضابط مختص',
      senderRank: 'نقيب',
      lastSender: 'رئيس فرع',
      lastSenderRank: 'عميد',
    );

Future<void> _pumpSaderPage(
  WidgetTester tester, {
  required Widget page,
  List<DocumentModelSader>? docs,
  DocumentModelSader? doc,
}) async {
  final initialDocs = docs ?? [doc!];
  Get.reset();
  tester.view.physicalSize = const Size(1280, 800);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
    Get.reset();
  });

  SharedPreferences.setMockInitialValues({
    WorkflowTourService.keyHasSeenTour: true,
    'mgr_level': '1',
    'user_data': jsonEncode({'role': 3, 'mgr_level': '1'}),
  });
  final prefs = await SharedPreferences.getInstance();
  Get.put<MyServices>(MyServices()..sharedPreferences = prefs);
  Get.put<ConnectionService>(_StubConnectionService());
  Get.put<DocumentDownloadQueue>(_StubDocumentDownloadQueue());
  Get.put<MainPageController>(_StubMainPageController());

  final recentCtrl = Get.put<InboxControllerSader>(_StubInboxControllerSader());
  recentCtrl.documents.assignAll(initialDocs);

  final archiveCtrl = Get.put<InboxControllerSaderArchive>(
    _StubInboxControllerSaderArchive(),
  );
  archiveCtrl.documents.assignAll(initialDocs);

  Get.put<DocumentDetailsControllerSader>(
    _StubDocumentDetailsControllerSader(),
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
  await tester.pump(const Duration(milliseconds: 200));
}

void main() {
  for (final entry in <String, Widget>{
    'الصادر حديثاً': const InboxPageSader(),
    'أرشيف الصادر': const InboxPageSaderArchive(),
  }.entries) {
    testWidgets(
      '${entry.key} displays رقم column right after صادر الى with documentNumber',
      (tester) async {
        await _pumpSaderPage(
          tester,
          page: entry.value,
          doc: _saderDoc(number: '987/2026'),
        );

        expect(tester.takeException(), isNull);
        expect(find.text('صادر الى'), findsOneWidget);
        expect(find.text('رقم'), findsOneWidget);
        expect(find.text('المختص'), findsOneWidget);
        expect(find.text('987/2026'), findsOneWidget);

        final toDepRect = tester.getRect(find.text('صادر الى'));
        final docNoRect = tester.getRect(find.text('رقم'));
        final fromDepRect = tester.getRect(find.text('المختص'));

        // RTL order: صادر الى (right) -> رقم (middle) -> المختص (left)
        expect(toDepRect.left, greaterThanOrEqualTo(docNoRect.right));
        expect(docNoRect.left, greaterThanOrEqualTo(fromDepRect.right));

        // الشأن should have significantly more width than صادر الى
        final subjectRect = tester.getRect(find.text('الشأن'));
        expect(subjectRect.width, greaterThan(toDepRect.width * 2));
      },
    );

    testWidgets(
      '${entry.key} filters by documentNumber via search bar',
      (tester) async {
        final docA = _saderDoc(
          id: 'SADER_001',
          number: '987/2026',
          title: 'مكاتبة رقم أول',
        );
        final docB = _saderDoc(
          id: 'SADER_002',
          number: '456/2026',
          title: 'مكاتبة رقم ثاني',
        );

        await _pumpSaderPage(
          tester,
          page: entry.value,
          docs: [docA, docB],
        );

        expect(find.text('987/2026'), findsOneWidget);
        expect(find.text('456/2026'), findsOneWidget);

        await tester.enterText(find.byType(TextField), '987');
        await tester.pump();

        expect(find.text('987/2026'), findsOneWidget);
        expect(find.text('456/2026'), findsNothing);
        expect(find.text('مكاتبة رقم أول'), findsOneWidget);
        expect(find.text('مكاتبة رقم ثاني'), findsNothing);
      },
    );
  }

  test('matchesSaderDocumentSearch matches full and partial documentNumber', () {
    final doc = _saderDoc(id: 'SADER_010', number: '987/2026');

    expect(matchesSaderDocumentSearch(doc, '987/2026'), isTrue);
    expect(matchesSaderDocumentSearch(doc, ' 987 '), isTrue);
    expect(matchesSaderDocumentSearch(doc, '999'), isFalse);
  });
}
