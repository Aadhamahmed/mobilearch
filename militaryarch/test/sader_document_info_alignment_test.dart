import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:newmsdcarcheive/controller/document_details_controller_sader.dart';
import 'package:newmsdcarcheive/core/constant/themes.dart';
import 'package:newmsdcarcheive/core/database/sader_inbox_scope.dart';
import 'package:newmsdcarcheive/core/services/services.dart';
import 'package:newmsdcarcheive/model/document_model._sader.dart';
import 'package:newmsdcarcheive/view/widgets/document_detail/sader/document_info_tab_sader.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _StubSaderController extends DocumentDetailsControllerSader {
  @override
  // ignore: must_call_super
  void onInit() {}
}

DocumentModelSader _sampleSaderDoc() => DocumentModelSader(
      documentId: '1M20261811094917',
      documentNumber: '14',
      documentTitle: 'تجربة الصادر تابلت 1',
      documentSubject: 'تدريب',
      documentDate: '2026/11/18',
      documentTime: '09:49',
      fromDep: '9990760015',
      toDep: 'إدارة النظم',
      security: 'سري',
      priority: 'عاجل',
      sender: 'فلان الفلاني',
      senderRank: 'رائد',
      lastSender: 'فلان آخر',
      lastSenderRank: 'عميد',
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  tearDown(Get.reset);

  for (final isArchive in const [false, true]) {
    testWidgets(
      'DocumentInfoTabSader aligns رقم المكاتبة, الشأن, صادر الى from line start in RTL (isArchive=$isArchive)',
      (tester) async {
        Get.reset();
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        Get.put<MyServices>(MyServices()..sharedPreferences = prefs);

        final controller = _StubSaderController();
        controller.setInboxScope(
          isArchive ? SaderInboxScope.archive : SaderInboxScope.recent,
        );
        final doc = _sampleSaderDoc();

        await tester.binding.setSurfaceSize(const Size(1280, 900));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        await tester.pumpWidget(
          GetMaterialApp(
            theme: AppTheme.lightTheme,
            home: Directionality(
              textDirection: TextDirection.rtl,
              child: DefaultTabController(
                length: 6,
                child: Scaffold(
                  body: DocumentInfoTabSader(
                    theme: AppTheme.lightTheme,
                    document: doc,
                    controller: controller,
                    isArchive: isArchive,
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pump();

        expect(tester.takeException(), isNull);

        // تاريخ المكاتبة يبدأ من بداية السطر (يمين الشاشة في RTL)
        final dateRect = tester.getRect(find.textContaining('تاريخ المكاتبة'));
        final numberRect = tester.getRect(find.textContaining('رقم المكاتبة'));
        final titleRect = tester.getRect(find.textContaining('الشأن'));
        final toDepRect = tester.getRect(find.textContaining('صادر الى'));

        // نتحقق أن بداية الأيقونة/السطر لكل منهم متطابقة مع بداية السطر على اليمين
        expect(numberRect.right, closeTo(dateRect.right, 4.0));
        expect(titleRect.right, closeTo(dateRect.right, 4.0));
        expect(toDepRect.right, closeTo(dateRect.right, 4.0));
      },
    );
  }
}
