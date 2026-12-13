import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:newmsdcarcheive/view/screen/unit_strength_page.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('unit strength layout fits tablet content sizes', (tester) async {
    const sizes = <Size>[
      Size(1210, 720),
      Size(960, 560),
      Size(774, 520),
      Size(700, 400),
      Size(603, 1100),
      Size(530, 960),
      Size(350, 900),
      Size(350, 480),
      Size(1400, 900),
      Size(800, 1280),
      Size(1280, 800),
      Size(834, 1194),
      Size(1194, 834),
      Size(1024, 1366),
      Size(1366, 1024),
      Size(960, 600),
      Size(600, 960),
    ];

    for (final size in sizes) {
      await tester.binding.setSurfaceSize(size);
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      await tester.pumpWidget(
        GetMaterialApp(
          locale: const Locale('ar'),
          home: const UnitStrengthPage(),
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull, reason: 'overflow at $size');
      await tester.pump(const Duration(milliseconds: 50));
      expect(tester.takeException(), isNull, reason: 'after load at $size');
    }

    await tester.binding.setSurfaceSize(null);
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
}
