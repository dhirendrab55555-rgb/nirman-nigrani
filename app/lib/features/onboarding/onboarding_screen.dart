import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/providers.dart';

/// Screen 1: language choice, one-screen explainer, disclaimer.
class OnboardingScreen extends ConsumerWidget {
  const OnboardingScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(stringsProvider);
    final lang = ref.watch(settingsProvider).lang;
    return Scaffold(
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.all(24), children: [
          const SizedBox(height: 12),
          const Icon(Icons.construction, size: 56, color: Color(0xFFE65100)),
          const SizedBox(height: 12),
          Text(s.t('app.title'), textAlign: TextAlign.center, style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 6),
          Text(s.t('app.tagline'), textAlign: TextAlign.center),
          const SizedBox(height: 24),
          Text(s.t('onb.choose_lang'), style: const TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'hi', label: Text('हिन्दी')),
              ButtonSegment(value: 'en', label: Text('English')),
            ],
            selected: {lang},
            onSelectionChanged: (v) => ref.read(settingsProvider.notifier).setLang(v.first),
          ),
          const SizedBox(height: 24),
          Text(s.t('onb.explainer')),
          const SizedBox(height: 20),
          Card(
            color: const Color(0xFFFFF8E1),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(s.t('onb.disclaimer_title'), style: const TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 6),
                Text(s.t('onb.disclaimer')),
              ]),
            ),
          ),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: () async {
              await ref.read(settingsProvider.notifier).finishOnboarding();
              if (context.mounted) context.go('/');
            },
            child: Padding(padding: const EdgeInsets.all(12), child: Text(s.t('onb.agree'))),
          ),
        ]),
      ),
    );
  }
}
