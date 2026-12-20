import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'reader_config.dart';
import 'reader_providers.dart';

/// Mihon-style reader settings bottom sheet.
///
/// Reads config from [readerConfigProvider] and writes through the notifier,
/// so taps rebuild instantly instead of round-tripping through the screen.
class ReaderMenu extends ConsumerWidget {
  const ReaderMenu({
    super.key,
    required this.bookId,
    this.brightness,
    this.onBrightnessChanged,
  });

  final int bookId;
  final double? brightness;
  final ValueChanged<double>? onBrightnessChanged;

  static Future<void> show(
    BuildContext context, {
    required int bookId,
    double? brightness,
    ValueChanged<double>? onBrightnessChanged,
  }) {
    return showModalBottomSheet(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => ReaderMenu(
        bookId: bookId,
        brightness: brightness,
        onBrightnessChanged: onBrightnessChanged,
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final config = ref.watch(readerConfigProvider(bookId));
    if (config == null) {
      return const SafeArea(
        child: SizedBox(
          height: 200,
          child: Center(child: CircularProgressIndicator()),
        ),
      );
    }
    void update(ReaderConfig cfg) =>
        ref.read(readerConfigProvider(bookId).notifier).update(cfg);

    final showBrightness = !kIsWeb &&
        (Platform.isAndroid ||
            Platform.isIOS ||
            Platform.isMacOS ||
            Platform.isWindows);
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
                    onSelected: (_) => update(config.copyWith(mode: m)),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            _Section('Page fit'),
            Wrap(
              spacing: 8,
              children: [
                for (final (label, fit) in [
                  ('Fill screen', PageFit.fill),
                  ('Fit width', PageFit.fitWidth),
                  ('Fit screen', PageFit.fitPage),
                ])
                  ChoiceChip(
                    label: Text(label),
                    selected: config.pageFit == fit,
                    onSelected: (_) => update(config.copyWith(pageFit: fit)),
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
              onChanged: (v) => update(config.copyWith(dualPage: v)),
            ),
            SwitchListTile(
              dense: true,
              title: const Text('Invert colors'),
              value: config.invertColors,
              onChanged: (v) => update(config.copyWith(invertColors: v)),
            ),
            SwitchListTile(
              dense: true,
              title: const Text('Grayscale'),
              value: config.grayscale,
              onChanged: (v) => update(config.copyWith(grayscale: v)),
            ),
            SwitchListTile(
              dense: true,
              title: const Text('Keep screen on'),
              value: config.keepScreenOn,
              onChanged: (v) => update(config.copyWith(keepScreenOn: v)),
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
                        update(config.copyWith(background: bg)),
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
