import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/settings/app_settings.dart';
import 'router.dart';
import 'theme.dart';

class DaftariApp extends ConsumerWidget {
  const DaftariApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final router = ref.watch(routerProvider);
    final themeMode = switch (settings.themeModeIndex) {
      1 => ThemeMode.light,
      2 => ThemeMode.dark,
      _ => ThemeMode.system,
    };
    return MaterialApp.router(
      title: 'Daftari',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(seedIndex: settings.accentColorIndex),
      darkTheme: AppTheme.dark(
          amoled: settings.amoledDark,
          seedIndex: settings.accentColorIndex),
      themeMode: themeMode,
      routerConfig: router,
    );
  }
}
