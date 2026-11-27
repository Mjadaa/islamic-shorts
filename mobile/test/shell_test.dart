import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:islamic_shorts/app/shell.dart';
import 'package:islamic_shorts/app/theme.dart';

Widget _app() => MaterialApp(
      theme: buildTheme(),
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar')],
      localizationsDelegates: appLocalizationsDelegates,
      home: AppShell(
        pages: [
          for (final label in ['اليوم', 'مقاطع', 'المكتبة', 'المحفوظات'])
            Center(child: Text('صفحة $label')),
        ],
      ),
    );

void main() {
  testWidgets('shell shows four Arabic tabs and is RTL', (tester) async {
    await tester.pumpWidget(_app());
    for (final label in ['اليوم', 'مقاطع', 'المكتبة', 'المحفوظات']) {
      expect(find.text(label), findsOneWidget);
    }
    final ctx = tester.element(find.text('صفحة اليوم'));
    expect(Directionality.of(ctx), TextDirection.rtl);
  });

  testWidgets('tapping a tab switches the body', (tester) async {
    await tester.pumpWidget(_app());
    await tester.tap(find.text('مقاطع'));
    await tester.pumpAndSettle();
    expect(find.text('صفحة مقاطع'), findsOneWidget);
  });

  test('theme uses the brand colours and bundled fonts', () {
    final t = buildTheme();
    expect(t.colorScheme.primary, AppColors.brass);
    expect(t.textTheme.bodyMedium!.fontFamily, AppText.sans);
    expect(AppColors.ink, const Color(0xFF0F2A2B));
  });
}
