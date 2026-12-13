import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:newmsdcarcheive/controller/main_page_controller.dart';
import 'package:newmsdcarcheive/core/constant/app_version.dart';
import 'package:newmsdcarcheive/core/services/services.dart';
import 'package:newmsdcarcheive/view/screen/about_app_page.dart';
import 'package:newmsdcarcheive/view/widgets/mainpage/drawer_item.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _TestAboutMainPageController extends MainPageController {
  @override
  // ignore: must_call_super
  void onInit() {
    loadUserData();
    loadAboutUpdateSeenState();
    rolePages = List<Widget>.generate(
      MainPageController.waredDirectionBranchPage + 1,
      (_) => const SizedBox(),
    );
  }
}

Future<MainPageController> _initController({
  String? savedSeenVersion,
  String mgrLevel = '1',
}) async {
  Get.reset();
  final initialValues = <String, Object>{
    'mgr_level': mgrLevel,
    'user_data': jsonEncode({
      'role': 3,
      'mgr_level': mgrLevel,
    }),
  };
  if (savedSeenVersion != null) {
    initialValues[MainPageController.aboutUpdatesSeenVersionKey] =
        savedSeenVersion;
  }
  SharedPreferences.setMockInitialValues(initialValues);
  final prefs = await SharedPreferences.getInstance();
  final services = MyServices()..sharedPreferences = prefs;
  Get.put<MyServices>(services);
  return Get.put<MainPageController>(_TestAboutMainPageController());
}

Map<String, dynamic> _aboutMenuItem(MainPageController controller) {
  return controller.menuItems.firstWhere(
    (item) => item['pageIndex'] == MainPageController.aboutPage,
  );
}

void main() {
  tearDown(Get.reset);

  testWidgets(
      'shows pulse highlight and counter badge initially, then clears both permanently on first visit',
      (tester) async {
    final controller = await _initController();

    expect(controller.hasUnseenAboutUpdates.value, isTrue);
    expect(controller.showAboutUpdateIndicator, isTrue);

    final initialItem = _aboutMenuItem(controller);
    expect(initialItem['badge'], AboutAppPage.updatesCount.toString());
    expect(initialItem['highlightPulse'], isTrue);

    await tester.pumpWidget(
      MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            body: Obx(() {
              final item = _aboutMenuItem(controller);
              final selected =
                  controller.selectedPage.value == MainPageController.aboutPage;
              final highlightPulse = item['highlightPulse'] == true;
              final badge = item['badge'] as String?;
              return SizedBox(
                width: 250,
                child: DrawerItem(
                  exit: false,
                  icon: item['icon'] as IconData,
                  label: item['label'] as String,
                  extended: true,
                  selected: selected,
                  highlightPulse: highlightPulse,
                  trailing: badge != null ? Text(badge) : null,
                  collapsedBadge: badge,
                  onTap: () =>
                      controller.changePage(MainPageController.aboutPage),
                ),
              );
            }),
          ),
        ),
      ),
    );

    // Advance one animation tick without settling (pulse animation repeats).
    await tester.pump(const Duration(milliseconds: 350));

    expect(find.byKey(const Key('drawer_item_pulse_highlight')), findsOneWidget);
    expect(find.text(AboutAppPage.updatesCount.toString()), findsOneWidget);

    // User opens "حول التطبيق" once.
    await tester.tap(find.text('حول التطبيق'));
    await tester.pump();
    tester.binding.scheduleFrame();
    await tester.pump();
    // Pulse animation is now removed so pumpAndSettle completes cleanly.
    await tester.pumpAndSettle();

    expect(controller.selectedPage.value, MainPageController.aboutPage);
    expect(controller.hasUnseenAboutUpdates.value, isFalse);
    expect(controller.showAboutUpdateIndicator, isFalse);

    final prefs = Get.find<MyServices>().sharedPreferences;
    expect(
      prefs.getString(MainPageController.aboutUpdatesSeenVersionKey),
      AppVersion.display,
    );

    final visitedItem = _aboutMenuItem(controller);
    expect(visitedItem['badge'], isNull);
    expect(visitedItem['highlightPulse'], isFalse);

    expect(find.byKey(const Key('drawer_item_pulse_highlight')), findsNothing);
    expect(find.text(AboutAppPage.updatesCount.toString()), findsNothing);

    // Switching away to another page keeps it normal (no pulse, no counter).
    controller.changePage(MainPageController.waredRecentPage);
    tester.binding.scheduleFrame();
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('drawer_item_pulse_highlight')), findsNothing);
    expect(find.text(AboutAppPage.updatesCount.toString()), findsNothing);
  });

  test('remains normal after restart when current version was already seen',
      () async {
    final controller = await _initController(
      savedSeenVersion: AppVersion.display,
    );

    expect(controller.hasUnseenAboutUpdates.value, isFalse);
    expect(controller.showAboutUpdateIndicator, isFalse);
    final item = _aboutMenuItem(controller);
    expect(item['badge'], isNull);
    expect(item['highlightPulse'], isFalse);
  });

  test('re-enables pulse and counter when a newer app version is installed',
      () async {
    final controller = await _initController(savedSeenVersion: '25.10.17');

    expect(controller.hasUnseenAboutUpdates.value, isTrue);
    expect(controller.showAboutUpdateIndicator, isTrue);
    final item = _aboutMenuItem(controller);
    expect(item['badge'], AboutAppPage.updatesCount.toString());
    expect(item['highlightPulse'], isTrue);
  });

  test('sidebar counter shows 14 for leadership and 8 for non-leadership users',
      () async {
    final manager = await _initController(mgrLevel: '1');
    expect(_aboutMenuItem(manager)['badge'], '14');

    final deputy = await _initController(mgrLevel: '2');
    expect(_aboutMenuItem(deputy)['badge'], '14');

    final officer = await _initController(mgrLevel: '3');
    expect(_aboutMenuItem(officer)['badge'], '8');
    expect(_aboutMenuItem(officer)['highlightPulse'], isTrue);

    await officer.markAboutUpdatesAsSeen();
    expect(_aboutMenuItem(officer)['badge'], isNull);
    expect(_aboutMenuItem(officer)['highlightPulse'], isFalse);
  });

  testWidgets(
      'collapsed DrawerItem shows pulse highlight and badge before visit, normal icon after',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            body: Column(
              children: [
                SizedBox(
                  width: 70,
                  child: DrawerItem(
                    exit: false,
                    icon: Icons.info_outline_rounded,
                    label: 'حول التطبيق',
                    extended: false,
                    selected: false,
                    highlightPulse: true,
                    collapsedBadge: '9',
                    onTap: () {},
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const Key('drawer_item_pulse_highlight')), findsOneWidget);
    expect(find.text('9'), findsOneWidget);

    // Replace with normal seen state
    await tester.pumpWidget(
      MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            body: Column(
              children: [
                SizedBox(
                  width: 70,
                  child: DrawerItem(
                    exit: false,
                    icon: Icons.info_outline_rounded,
                    label: 'حول التطبيق',
                    extended: false,
                    selected: false,
                    highlightPulse: false,
                    collapsedBadge: null,
                    onTap: () {},
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('drawer_item_pulse_highlight')), findsNothing);
    expect(find.text('9'), findsNothing);
  });
}

