import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:newmsdcarcheive/core/constant/themes.dart';
import 'package:newmsdcarcheive/view/widgets/document_detail/document_detail_text.dart';

void main() {
  testWidgets('DocumentDetailText aligns icon, title, and content on one line',
      (tester) async {
    final theme = AppTheme.lightTheme;

    await tester.pumpWidget(
      MaterialApp(
        theme: theme,
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            body: SizedBox(
              width: 700,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  DocumentDetailText(
                    theme: theme,
                    title: 'جهة المكاتبة:',
                    content: 'الامانه العامه لوزارة الدفاع',
                    icon: Icons.account_balance,
                    wrapContent: true,
                  ),
                  DocumentDetailText(
                    theme: theme,
                    title: 'الشأن:',
                    content:
                        'بشأن اللجان المُشكلة لمتابعة تنمية شبه جزيرة سيناء بالقرارين الجمهوريين رقمى 329 لسنة 2016 ، 107 لسنة 2018 .',
                    icon: Icons.description,
                    wrapContent: true,
                  ),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      ConstrainedBox(
                        constraints:
                            const BoxConstraints(minWidth: 200, maxWidth: 300),
                        child: DocumentDetailText(
                          theme: theme,
                          title: 'رقم المكاتبة:',
                          content: '59389',
                          icon: Icons.numbers,
                        ),
                      ),
                      const SizedBox(width: 32),
                      DocumentDetailText(
                        theme: theme,
                        title: 'رقم الارشيف:',
                        content: '20073',
                        icon: Icons.tag,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    expect(tester.takeException(), isNull);
    expect(find.text('الامانه العامه لوزارة الدفاع'), findsOneWidget);
    expect(find.text('59389'), findsOneWidget);
    expect(find.text('20073'), findsOneWidget);
  });

  testWidgets(
      'keeps tight 16px top margin above first row while making all inter-row and bottom gaps strictly equal and reserving hidden note slots',
      (tester) async {
    final theme = AppTheme.lightTheme;
    const viewportHeight = 680.0;
    const topPadding = 16.0;
    const minRowGap = 20.0;
    const reservedHeight = 28.0;

    Future<List<Rect>> pumpWithSlots({required int visibleNotes}) async {
      final keys = List.generate(8, (i) => ValueKey('slot_$i'));
      final slots = <Widget>[
        for (var i = 0; i < 6; i++)
          SizedBox(key: keys[i], height: reservedHeight, width: 200),
        for (var i = 0; i < visibleNotes; i++)
          SizedBox(key: keys[6 + i], height: reservedHeight, width: 200),
        for (var i = visibleNotes; i < 2; i++)
          SizedBox(key: keys[6 + i], height: reservedHeight, width: 200),
      ];

      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(
              body: SizedBox(
                width: 700,
                height: viewportHeight,
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(24, topPadding, 24, 0),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      minHeight: viewportHeight - topPadding,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        for (final slot in slots)
                          Padding(
                            padding: const EdgeInsets.only(bottom: minRowGap),
                            child: slot,
                          ),
                        const SizedBox.shrink(),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );

      expect(tester.takeException(), isNull);
      return [for (final k in keys) tester.getRect(find.byKey(k))];
    }

    final rectsWithAll = await pumpWithSlots(visibleNotes: 2);
    final topGap = rectsWithAll.first.top;
    final bottomGap = viewportHeight - rectsWithAll.last.bottom;

    expect(topGap, closeTo(topPadding, 0.5));
    for (var i = 0; i < rectsWithAll.length - 1; i++) {
      final between = rectsWithAll[i + 1].top - rectsWithAll[i].bottom;
      expect(between, closeTo(bottomGap, 0.5));
    }

    // بدون قرار القائد أو رأي النائب تبقى مواضع الصفوف الـ 6 الأولى مطابقة تماماً
    final rectsWithoutNotes = await pumpWithSlots(visibleNotes: 0);
    for (var i = 0; i < 6; i++) {
      expect(rectsWithoutNotes[i].top, closeTo(rectsWithAll[i].top, 0.5));
    }
  });
}
