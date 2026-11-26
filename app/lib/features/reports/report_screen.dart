import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/providers.dart';
import '../../core/widgets.dart';

/// Screen 8 placeholder. Camera capture, moderation and blurring arrive in phase P6.
class ReportScreen extends ConsumerWidget {
  final String workId;
  const ReportScreen({super.key, required this.workId});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(stringsProvider);
    return Scaffold(
      appBar: AppBar(title: Text(s.t('report.title'))),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        const Icon(Icons.photo_camera_outlined, size: 48, color: Color(0xFF9E9E9E)),
        const SizedBox(height: 12),
        Text(s.t('common.coming_soon'), textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        Text(s.t('report.p6')),
        const SizedBox(height: 16),
        OutlinedButton(onPressed: () => openUrl('https://sampark.rajasthan.gov.in/'), child: const Text('sampark.rajasthan.gov.in')),
      ]),
    );
  }
}
