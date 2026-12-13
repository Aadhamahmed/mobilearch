import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:newmsdcarcheive/controller/main_page_controller.dart';
import 'package:newmsdcarcheive/core/constant/app_version.dart';
import 'package:newmsdcarcheive/core/services/services.dart';
import 'package:newmsdcarcheive/view/screen/about_app_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _StubRoleMainPageController extends MainPageController {
  @override
  // ignore: must_call_super
  void onInit() {
    loadUserData();
    rolePages = const [SizedBox()];
  }
}

Future<void> _pumpAboutAppPage(
  WidgetTester tester, {
  required Size size,
  Brightness brightness = Brightness.light,
  bool? isLeadership,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });

  await tester.pumpWidget(
    MaterialApp(
      theme: ThemeData(brightness: brightness),
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: AboutAppPage(isLeadership: isLeadership),
      ),
    ),
  );

  // Flush initState delayed animation timer (350ms) and animations.
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pumpAndSettle();
}

void main() {
  test('formatUpdatesCount formats Arabic plural forms accurately', () {
    expect(AboutAppPage.formatUpdatesCount(1), 'تحديث واحد');
    expect(AboutAppPage.formatUpdatesCount(2), 'تحديثين');
    expect(AboutAppPage.formatUpdatesCount(3), '3 تحديثات');
    expect(AboutAppPage.formatUpdatesCount(5), '5 تحديثات');
    expect(AboutAppPage.formatUpdatesCount(9), '9 تحديثات');
    expect(AboutAppPage.formatUpdatesCount(10), '10 تحديثات');
    expect(AboutAppPage.formatUpdatesCount(11), '11 تحديثاً');
  });

  test('updatesCountFor returns 14 for leadership and 8 for non-leadership', () {
    expect(AboutAppPage.updatesCountFor(isLeadership: true), 14);
    expect(AboutAppPage.updatesCountFor(isLeadership: false), 8);
  });

  testWidgets(
      'leadership (mgr_level 1 & 2) sees all 14 updates including commitments & ads',
      (tester) async {
    for (final level in const ['1', '2']) {
      Get.reset();
      addTearDown(Get.reset);
      SharedPreferences.setMockInitialValues({
        'mgr_level': level,
        'user_data': jsonEncode({'role': 3, 'mgr_level': level}),
      });
      final prefs = await SharedPreferences.getInstance();
      Get.put<MyServices>(MyServices()..sharedPreferences = prefs);
      Get.put<MainPageController>(_StubRoleMainPageController());

      await _pumpAboutAppPage(tester, size: const Size(1280, 2400));

      expect(find.text('14 تحديثاً'), findsOneWidget);
      expect(find.text('أداة الماركر في الوارد والصادر حديثاً'), findsOneWidget);
      expect(find.text('الحفظ التلقائي للتوزيعات في الوارد حديثاً'),
          findsOneWidget);
      expect(find.text('تاب «ملاحظاتي» في المعلومات العامة'), findsOneWidget);
      expect(find.text('التذكير بالتوقيع في الوارد'), findsOneWidget);
      expect(find.text('منبّه للملاحظات'), findsOneWidget);
      expect(find.text('مسار التوزيع في الوارد'), findsOneWidget);
      expect(find.text('عرض جميع الالتزامات'), findsOneWidget);
      expect(find.text('تنبيهات الالتزامات (متصل وغير متصل)'), findsOneWidget);
      expect(find.text('كتم وإلغاء صوت تنبيه الالتزامات'), findsOneWidget);
      expect(find.text('الإعلانات'), findsOneWidget);
      expect(find.text('شاشة وارد الاتجاه والفرع'), findsNothing);
    }
  });

  testWidgets(
      'non-leadership users see 8 updates including وارد الاتجاه والفرع and without notes, signature reminder, commitments or ads entries',
      (tester) async {
    Get.reset();
    addTearDown(Get.reset);
    SharedPreferences.setMockInitialValues({
      'mgr_level': '3',
      'user_data': jsonEncode({'role': 3, 'mgr_level': '3'}),
    });
    final prefs = await SharedPreferences.getInstance();
    Get.put<MyServices>(MyServices()..sharedPreferences = prefs);
    Get.put<MainPageController>(_StubRoleMainPageController());

    await _pumpAboutAppPage(tester, size: const Size(1280, 2400));

    expect(find.text('8 تحديثات'), findsOneWidget);

    // Visible to non-leadership users (8 entries):
    expect(find.text('أداة الماركر في الوارد والصادر حديثاً'), findsOneWidget);
    expect(find.text('الحفظ التلقائي للتوزيعات في الوارد حديثاً'),
        findsOneWidget);
    expect(find.text('شاشة وارد الاتجاه والفرع'), findsOneWidget);
    expect(find.text('مسار التوزيع في الوارد'), findsOneWidget);
    expect(find.text('تبويب المؤيدات في دورة عمل الصادر'), findsOneWidget);
    expect(find.text('عدّاد المؤيدات وإيماءً'), findsOneWidget);
    expect(find.text('علامة قرار القائد ورأي النائب'), findsOneWidget);
    expect(find.text('تحسينات عامة واستقرار الأداء'), findsOneWidget);

    // Hidden from non-leadership users (notes + dashboard entries):
    expect(find.text('تاب «ملاحظاتي» في المعلومات العامة'), findsNothing);
    expect(find.text('التذكير بالتوقيع في الوارد'), findsNothing);
    expect(find.text('منبّه للملاحظات'), findsNothing);
    expect(find.text('عرض جميع الالتزامات'), findsNothing);
    expect(find.text('تنبيهات الالتزامات (متصل وغير متصل)'), findsNothing);
    expect(find.text('كتم وإلغاء صوت تنبيه الالتزامات'), findsNothing);
    expect(find.text('الإعلانات'), findsNothing);
  });

  testWidgets(
      'header shows today update date and updates count on the left in RTL wide layout',
      (tester) async {
    await _pumpAboutAppPage(tester, size: const Size(1280, 800));

    expect(find.text('حول التطبيق'), findsOneWidget);
    expect(find.text('الإصدار ${AppVersion.display}'), findsOneWidget);

    final updateCardFinder = find.byKey(const Key('about_header_latest_update'));
    expect(updateCardFinder, findsOneWidget);

    final updateCardWidget = tester.widget<Container>(updateCardFinder);
    expect(updateCardWidget.decoration, isNull);
    expect(updateCardWidget.color, isNull);

    expect(
      find.descendant(
        of: updateCardFinder,
        matching: find.textContaining(
          'تحديث جديد بتاريخ ${AboutAppPage.latestUpdateDate}',
        ),
      ),
      findsOneWidget,
    );
    expect(AboutAppPage.latestUpdateDate, '2026/12/8');

    final expectedCountLabel =
        AboutAppPage.formatUpdatesCount(AboutAppPage.updatesCount);
    expect(
      find.descendant(
        of: updateCardFinder,
        matching: find.text(expectedCountLabel),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: updateCardFinder,
        matching: find.textContaining('ويشمل'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: updateCardFinder,
        matching: find.textContaining('كالآتي'),
      ),
      findsNothing,
    );
    expect(
      find.descendant(
        of: updateCardFinder,
        matching: find.byIcon(Icons.keyboard_arrow_down_rounded),
      ),
      findsNothing,
    );

    // In RTL, the update card must sit on the left side of the header,
    // strictly to the left of the right-aligned "حول التطبيق" title,
    // and have a wide, generous presentation on large screens.
    final titleRect = tester.getRect(find.text('حول التطبيق'));
    final updateCardRect = tester.getRect(updateCardFinder);
    expect(
      updateCardRect.right,
      lessThanOrEqualTo(titleRect.left),
      reason: 'Update summary should sit on the left side of the RTL header',
    );
    expect(
      updateCardRect.width,
      greaterThanOrEqualTo(380),
      reason: 'Update summary box should be wide and balanced on wide screens',
    );
  });

  for (final size in const [
    Size(1280, 800),
    Size(1024, 768),
    Size(800, 1280),
    Size(600, 960),
    Size(480, 800),
  ]) {
    for (final brightness in const [Brightness.light, Brightness.dark]) {
      testWidgets(
          'renders without overflow at ${size.width.toInt()}x${size.height.toInt()} ($brightness)',
          (tester) async {
        final errors = <FlutterErrorDetails>[];
        final originalOnError = FlutterError.onError;
        FlutterError.onError = (details) {
          errors.add(details);
        };
        try {
          await _pumpAboutAppPage(
            tester,
            size: size,
            brightness: brightness,
          );
        } finally {
          FlutterError.onError = originalOnError;
        }

        expect(
          errors,
          isEmpty,
          reason: errors.map((e) => e.exceptionAsString()).join('\n'),
        );
        expect(
          find.byKey(const Key('about_header_latest_update')),
          findsOneWidget,
        );
      });
    }
  }
}


