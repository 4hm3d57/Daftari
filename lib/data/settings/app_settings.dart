import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

final sharedPrefsProvider = Provider<SharedPreferences>(
  (ref) => throw UnimplementedError('overridden in main()'),
);

final settingsProvider =
    NotifierProvider<SettingsNotifier, AppSettings>(SettingsNotifier.new);

class AppSettings {
  const AppSettings({
    this.themeModeIndex = 0, // 0=system,1=light,2=dark
    this.amoledDark = true,
    this.defaultReaderConfigJson,
    this.navLayoutIndex = 0, // 0=edges,1=kindle-ish
    this.libraryColumnCount = 0, // 0 = auto
    this.accentColorIndex = 0,
  });

  final int themeModeIndex;
  final bool amoledDark;
  final String? defaultReaderConfigJson;
  final int navLayoutIndex;
  final int libraryColumnCount;
  final int accentColorIndex;

  AppSettings copyWith({
    int? themeModeIndex,
    bool? amoledDark,
    String? defaultReaderConfigJson,
    int? navLayoutIndex,
    int? libraryColumnCount,
    int? accentColorIndex,
  }) {
    return AppSettings(
      themeModeIndex: themeModeIndex ?? this.themeModeIndex,
      amoledDark: amoledDark ?? this.amoledDark,
      defaultReaderConfigJson:
          defaultReaderConfigJson ?? this.defaultReaderConfigJson,
      navLayoutIndex: navLayoutIndex ?? this.navLayoutIndex,
      libraryColumnCount: libraryColumnCount ?? this.libraryColumnCount,
      accentColorIndex: accentColorIndex ?? this.accentColorIndex,
    );
  }
}

class SettingsNotifier extends Notifier<AppSettings> {
  static const _kThemeMode = 'themeModeIndex';
  static const _kAmoled = 'amoledDark';
  static const _kDefaultReaderConfig = 'defaultReaderConfigJson';
  static const _kNavLayout = 'navLayoutIndex';
  static const _kColumns = 'libraryColumnCount';
  static const _kAccent = 'accentColorIndex';

  SharedPreferences get _prefs => ref.read(sharedPrefsProvider);

  @override
  AppSettings build() {
    final p = _prefs;
    return AppSettings(
      themeModeIndex: p.getInt(_kThemeMode) ?? 0,
      amoledDark: p.getBool(_kAmoled) ?? true,
      defaultReaderConfigJson: p.getString(_kDefaultReaderConfig),
      navLayoutIndex: p.getInt(_kNavLayout) ?? 0,
      libraryColumnCount: p.getInt(_kColumns) ?? 0,
      accentColorIndex: p.getInt(_kAccent) ?? 0,
    );
  }

  void setThemeModeIndex(int v) {
    _prefs.setInt(_kThemeMode, v);
    state = state.copyWith(themeModeIndex: v);
  }

  void setAmoledDark(bool v) {
    _prefs.setBool(_kAmoled, v);
    state = state.copyWith(amoledDark: v);
  }

  void setDefaultReaderConfig(Map<String, dynamic> json) {
    final s = jsonEncode(json);
    _prefs.setString(_kDefaultReaderConfig, s);
    state = state.copyWith(defaultReaderConfigJson: s);
  }

  void setNavLayoutIndex(int v) {
    _prefs.setInt(_kNavLayout, v);
    state = state.copyWith(navLayoutIndex: v);
  }

  void setLibraryColumnCount(int v) {
    _prefs.setInt(_kColumns, v);
    state = state.copyWith(libraryColumnCount: v);
  }

  void setAccentColorIndex(int v) {
    _prefs.setInt(_kAccent, v);
    state = state.copyWith(accentColorIndex: v);
  }
}
