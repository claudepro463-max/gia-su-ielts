// Gia sư IELTS – ứng dụng Android chuyển đổi từ luyen-ielts.html.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'data/content.dart';
import 'data/db.dart';
import 'screens/home.dart';
import 'state/providers.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await AppDb.open();
  Content.I = Content.parse(await rootBundle.loadString('assets/data/content.json'));
  runApp(const ProviderScope(child: GiaSuIeltsApp()));
}

class GiaSuIeltsApp extends ConsumerWidget {
  const GiaSuIeltsApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mode = ref.watch(settingsProvider.select((s) => s.themeMode));
    return MaterialApp(
      title: 'Gia sư IELTS',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(Brightness.light),
      darkTheme: buildTheme(Brightness.dark),
      themeMode: mode,
      home: const HomeScreen(),
    );
  }
}
