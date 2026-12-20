import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../../data/db/database_provider.dart';
import '../../data/settings/app_settings.dart';
import '../library/library_providers.dart';
import '../reader/reader_config.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final notifier = ref.read(settingsProvider.notifier);
    final defaults =
        ReaderConfig.fromJsonString(settings.defaultReaderConfigJson) ??
            const ReaderConfig();

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        children: [
          _Header('Appearance'),
          ListTile(
            title: const Text('Theme'),
            subtitle: Text(switch (settings.themeModeIndex) {
              1 => 'Light',
              2 => 'Dark',
              _ => 'System',
            }),
            onTap: () => _pickTheme(context, ref),
          ),
          ListTile(
            title: const Text('Accent color'),
            subtitle: const Text('Used across the whole app'),
            trailing: CircleAvatar(
              radius: 12,
              backgroundColor: AppTheme.accent(settings.accentColorIndex),
            ),
            onTap: () => _pickAccent(context, ref),
          ),
          SwitchListTile(
            title: const Text('Pure black dark theme'),
            subtitle: const Text('AMOLED-friendly true black'),
            value: settings.amoledDark,
            onChanged: notifier.setAmoledDark,
          ),
          const Divider(),
          _Header('Default reader settings'),
          ListTile(
            title: const Text('Reading mode'),
            subtitle: Text(defaults.mode.label),
            onTap: () => _pickDefaultMode(context, ref, defaults),
          ),
          SwitchListTile(
            title: const Text('Dual-page spread'),
            value: defaults.dualPage,
            onChanged: (v) => _saveDefault(ref, defaults.copyWith(dualPage: v)),
          ),
          SwitchListTile(
            title: const Text('Keep screen on'),
            value: defaults.keepScreenOn,
            onChanged: (v) =>
                _saveDefault(ref, defaults.copyWith(keepScreenOn: v)),
          ),
          SwitchListTile(
            title: const Text('Invert colors'),
            subtitle: const Text('Night-mode reading'),
            value: defaults.invertColors,
            onChanged: (v) =>
                _saveDefault(ref, defaults.copyWith(invertColors: v)),
          ),
          ListTile(
            title: const Text('Navigation layout'),
            subtitle: Text(switch (settings.navLayoutIndex) {
              1 => 'Edges + kindle-ish bottom',
              _ => 'Edges (left / right thirds)',
            }),
            onTap: () => _pickNavLayout(context, ref),
          ),
          const Divider(),
          _Header('Library'),
          ListTile(
            title: const Text('Grid columns'),
            subtitle: Text(settings.libraryColumnCount == 0
                ? 'Automatic'
                : '${settings.libraryColumnCount} columns'),
            onTap: () => _pickColumns(context, ref),
          ),
          ListTile(
            title: const Text('Manage categories'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => _manageCategories(context, ref),
          ),
          const Divider(),
          _Header('About'),
          const ListTile(
            leading: CircleAvatar(
              backgroundImage: AssetImage('assets/icon/logo.png'),
              radius: 20,
            ),
            title: Text('Daftari'),
            subtitle: Text('A simple, fast PDF reader'),
          ),
        ],
      ),
    );
  }

  void _saveDefault(WidgetRef ref, ReaderConfig cfg) {
    ref.read(settingsProvider.notifier).setDefaultReaderConfig(cfg.toJson());
  }

  Future<void> _pickTheme(BuildContext context, WidgetRef ref) async {
    final v = await showDialog<int>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('Theme'),
        children: [
          for (final (i, label) in [(0, 'System'), (1, 'Light'), (2, 'Dark')])
            SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx, i),
              child: Text(label),
            ),
        ],
      ),
    );
    if (v != null) ref.read(settingsProvider.notifier).setThemeModeIndex(v);
  }

  Future<void> _pickAccent(BuildContext context, WidgetRef ref) async {
    final current = ref.read(settingsProvider).accentColorIndex;
    final v = await showDialog<int>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('Accent color'),
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
            child: Wrap(
              spacing: 16,
              runSpacing: 16,
              children: [
                for (var i = 0; i < AppTheme.accentColors.length; i++)
                  InkWell(
                    customBorder: const CircleBorder(),
                    onTap: () => Navigator.pop(ctx, i),
                    child: CircleAvatar(
                      radius: 22,
                      backgroundColor: AppTheme.accentColors[i],
                      child: i == current
                          ? const Icon(Icons.check, color: Colors.white)
                          : null,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
    if (v != null) ref.read(settingsProvider.notifier).setAccentColorIndex(v);
  }

  Future<void> _pickNavLayout(BuildContext context, WidgetRef ref) async {
    final v = await showDialog<int>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('Navigation layout'),
        children: [
          for (final (i, label) in [
            (0, 'Edges (left / right thirds)'),
            (1, 'Edges + kindle-ish bottom'),
          ])
            SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx, i),
              child: Text(label),
            ),
        ],
      ),
    );
    if (v != null) ref.read(settingsProvider.notifier).setNavLayoutIndex(v);
  }

  Future<void> _pickColumns(BuildContext context, WidgetRef ref) async {
    final v = await showDialog<int>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('Grid columns'),
        children: [
          for (final (i, label) in [
            (0, 'Automatic'),
            (2, '2'), (3, '3'), (4, '4'), (5, '5'), (6, '6'),
          ])
            SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx, i),
              child: Text(label),
            ),
        ],
      ),
    );
    if (v != null) ref.read(settingsProvider.notifier).setLibraryColumnCount(v);
  }

  Future<void> _pickDefaultMode(
      BuildContext context, WidgetRef ref, ReaderConfig cfg) async {
    final v = await showDialog<ReadingMode>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('Reading mode'),
        children: [
          for (final m in ReadingMode.values)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx, m),
              child: Text(m.label),
            ),
        ],
      ),
    );
    if (v != null) _saveDefault(ref, cfg.copyWith(mode: v));
  }

  Future<void> _manageCategories(BuildContext context, WidgetRef ref) async {
    final db = ref.read(databaseProvider);
    final nameCtrl = TextEditingController();
    await showDialog(
      context: context,
      builder: (ctx) => Consumer(
        builder: (context, ref, _) {
          final cats = ref.watch(categoriesProvider).value ?? const [];
          return AlertDialog(
            title: const Text('Categories'),
            content: SizedBox(
              width: 360,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: nameCtrl,
                          decoration: const InputDecoration(
                            hintText: 'New category name',
                            isDense: true,
                          ),
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.add),
                        onPressed: () async {
                          final name = nameCtrl.text.trim();
                          if (name.isNotEmpty) {
                            await db.insertCategory(name);
                            nameCtrl.clear();
                          }
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Flexible(
                    child: ListView(
                      shrinkWrap: true,
                      children: [
                        for (final c in cats)
                          ListTile(
                            dense: true,
                            title: Text(c.name),
                            trailing: IconButton(
                              icon: const Icon(Icons.delete_outline),
                              onPressed: () => db.deleteCategory(c.id),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Close'),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
      child: Text(
        text,
        style: Theme.of(context).textTheme.titleSmall?.copyWith(
              color: Theme.of(context).colorScheme.primary,
            ),
      ),
    );
  }
}
