import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import 'reader_config.dart';

/// Mihon-style reader settings bottom sheet.
class ReaderMenu extends StatelessWidget {
  const ReaderMenu({
    super.key,
    required this.config,
    required this.onChanged,
    this.brightness,
    this.onBrightnessChanged,
  });

  final ReaderConfig config;
  final ValueChanged<ReaderConfig> onChanged;
  final double? brightness;
  final ValueChanged<double>? onBrightnessChanged;

  static Future<void> show(
    BuildContext context, {
    required ReaderConfig config,
    required ValueChanged<ReaderConfig> onChanged,
    double? brightness,
    ValueChanged<double>? onBrightnessChanged,
  }) {
    return showModalBottomSheet(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => ReaderMenu(
        config: config,
        onChanged: onChanged,
        brightness: brightness,
        onBrightnessChanged: onBrightnessChanged,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final showBrightness =
        !kIsWeb && (Platform.isAndroid || Platform.isIOS || Platform.isMacOS || Platform.isWindows);
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            _Section('Reading mode'),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final m in ReadingMode.values)
                  ChoiceChip(
                    label: Text(m.label),
                    selected: config.mode == m,
                    onSelected: (_) => onChanged(config.copyWith(mode: m)),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            _Section('Display'),
            SwitchListTile(
              dense: true,
              title: const Text('Dual-page spread'),
              subtitle: const Text('Two pages side by side (vertical modes)'),
              value: config.dualPage,
              onChanged: (v) => onChanged(config.copyWith(dualPage: v)),
            ),
            SwitchListTile(
              dense: true,
              title: const Text('Invert colors'),
              value: config.invertColors,
              onChanged: (v) => onChanged(config.copyWith(invertColors: v)),
            ),
            SwitchListTile(
              dense: true,
              title: const Text('Grayscale'),
              value: config.grayscale,
              onChanged: (v) => onChanged(config.copyWith(grayscale: v)),
            ),
            SwitchListTile(
              dense: true,
              title: const Text('Keep screen on'),
              value: config.keepScreenOn,
              onChanged: (v) => onChanged(config.copyWith(keepScreenOn: v)),
            ),
            const SizedBox(height: 8),
            _Section('Background'),
            Wrap(
              spacing: 8,
              children: [
                for (final (label, bg) in [
                  ('White', ReaderBackground.white),
                  ('Black', ReaderBackground.black),
                  ('Gray', ReaderBackground.gray),
                  ('Sepia', ReaderBackground.sepia),
                ])
                  ChoiceChip(
                    label: Text(label),
                    selected: config.background == bg,
                    onSelected: (_) =>
                        onChanged(config.copyWith(background: bg)),
                  ),
              ],
            ),
            if (showBrightness) ...[
              const SizedBox(height: 16),
              _Section('Brightness'),
              Row(
                children: [
                  const Icon(Icons.brightness_low),
                  Expanded(
                    child: Slider(
                      value: (brightness ?? 0.5).clamp(0.0, 1.0),
                      onChanged: onBrightnessChanged,
                    ),
                  ),
                  const Icon(Icons.brightness_high),
                ],
              ),
            ],
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(text,
          style: Theme.of(context)
              .textTheme
              .titleSmall
              ?.copyWith(color: Theme.of(context).colorScheme.primary)),
    );
  }
}
