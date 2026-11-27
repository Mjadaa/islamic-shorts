import 'package:flutter/material.dart';

import 'app/shell.dart';
import 'app/theme.dart';

void main() {
  runApp(const IslamicShortsApp());
}

class IslamicShortsApp extends StatelessWidget {
  const IslamicShortsApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'مقاطع العلماء',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar')],
      localizationsDelegates: appLocalizationsDelegates,
      home: const AppShell(
        initialIndex: AppShell.reelsTab,
        pages: [
          _Soon('صفحة اليوم'),
          _Soon('المقاطع'),
          _Soon('المكتبة'),
          _Soon('المحفوظات'),
        ],
      ),
    );
  }
}

class _Soon extends StatelessWidget {
  const _Soon(this.title);
  final String title;

  @override
  Widget build(BuildContext context) => Center(
        child: Text('$title — قريبًا', style: Theme.of(context).textTheme.titleLarge),
      );
}
