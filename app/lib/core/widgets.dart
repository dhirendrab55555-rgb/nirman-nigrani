import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import 'format.dart';
import 'models.dart';
import 'providers.dart';
import 'repository.dart';
import 'strings.dart';

Color severityColor(String s) => switch (s) {
      'high' => const Color(0xFFC62828),
      'medium' => const Color(0xFFEF6C00),
      _ => const Color(0xFF6D6D6D),
    };

Color statusColor(String s) => switch (s) {
      'Completed' => const Color(0xFF2E7D32),
      'In progress' => const Color(0xFF1565C0),
      'Awarded' => const Color(0xFF00838F),
      'Cancelled' => const Color(0xFF6D4C41),
      'Re-tendered' => const Color(0xFF8E24AA),
      _ => const Color(0xFF546E7A),
    };

class DisclaimerBanner extends ConsumerWidget {
  const DisclaimerBanner({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(stringsProvider);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(color: const Color(0xFFFFF8E1), borderRadius: BorderRadius.circular(8)),
      child: Row(children: [
        const Icon(Icons.info_outline, size: 18, color: Color(0xFF8D6E00)),
        const SizedBox(width: 8),
        Expanded(child: Text(s.disclaimer, style: const TextStyle(fontSize: 13))),
      ]),
    );
  }
}

class StatusChip extends ConsumerWidget {
  final String status;
  const StatusChip(this.status, {super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(stringsProvider);
    final c = statusColor(status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: c.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(12)),
      child: Text(s.status(status), style: TextStyle(color: c, fontSize: 12, fontWeight: FontWeight.w600)),
    );
  }
}

class FlagBadge extends ConsumerWidget {
  final RedFlag flag;
  const FlagBadge(this.flag, {super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(stringsProvider);
    final c = severityColor(flag.severity);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(border: Border.all(color: c), borderRadius: BorderRadius.circular(10)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(Icons.flag, size: 12, color: c),
        const SizedBox(width: 3),
        Text(s.flagTitle(flag.code), style: TextStyle(color: c, fontSize: 11)),
      ]),
    );
  }
}

class WorkCard extends ConsumerWidget {
  final Work work;
  final List<RedFlag> flags;
  const WorkCard({super.key, required this.work, required this.flags});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(stringsProvider);
    final w = work;
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      child: InkWell(
        onTap: () => context.push('/work/${Uri.encodeComponent(w.id)}'),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(w.title, maxLines: 3, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 6),
            Wrap(spacing: 6, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
              StatusChip(w.status),
              Text(formatRs(w.value), style: const TextStyle(fontSize: 13)),
              if (w.divisionName != null) Text(w.divisionName!, style: const TextStyle(fontSize: 12, color: Color(0xFF616161))),
            ]),
            const SizedBox(height: 4),
            Text(
              '${s.t('detail.contractor')}: ${w.contractorName ?? s.t('detail.no_contractor')}',
              style: const TextStyle(fontSize: 12, color: Color(0xFF424242)),
            ),
            Text(
              '${s.t('f.nit_date')}: ${formatDate(w.nitDate)}   ${s.t('f.stipulated_end')}: ${formatDate(w.stipulatedEndDate)}',
              style: const TextStyle(fontSize: 12, color: Color(0xFF616161)),
            ),
            if (flags.isNotEmpty) ...[
              const SizedBox(height: 6),
              Wrap(spacing: 4, runSpacing: 4, children: flags.map(FlagBadge.new).toList()),
            ],
          ]),
        ),
      ),
    );
  }
}

/// Uniform empty / error / not-configured state.
class DataMessage extends ConsumerWidget {
  final Object? error;
  final VoidCallback? onRetry;
  final bool empty;
  const DataMessage({super.key, this.error, this.onRetry, this.empty = false});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(stringsProvider);
    final notConfigured = error is DataUnavailable && (error as DataUnavailable).message == 'not_configured';
    final msg = empty ? s.t('nodata.empty') : (notConfigured ? s.t('nodata.not_configured') : s.t('nodata.error'));
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Icon(empty ? Icons.inbox_outlined : Icons.cloud_off, size: 40, color: const Color(0xFF9E9E9E)),
        const SizedBox(height: 8),
        Text(msg, textAlign: TextAlign.center),
        if (onRetry != null && !empty && !notConfigured)
          TextButton(onPressed: onRetry, child: Text(s.t('common.retry'))),
      ]),
    );
  }
}

class LastUpdated extends ConsumerWidget {
  final DistrictData data;
  const LastUpdated(this.data, {super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(stringsProvider);
    final when = data.generatedAt ?? data.fetchedAt;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Text(
        '${s.t('common.last_updated')}: ${formatDate(when)}${data.fromCache ? ' • ${s.t('common.offline_cache')}' : ''}',
        style: const TextStyle(fontSize: 12, color: Color(0xFF757575)),
      ),
    );
  }
}

Future<void> openUrl(String url) async {
  final uri = Uri.tryParse(url);
  if (uri != null && (uri.scheme == 'http' || uri.scheme == 'https')) {
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }
}

class LanguageToggle extends ConsumerWidget {
  const LanguageToggle({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lang = ref.watch(settingsProvider).lang;
    return TextButton(
      onPressed: () => ref.read(settingsProvider.notifier).setLang(lang == 'hi' ? 'en' : 'hi'),
      child: Text(lang == 'hi' ? 'English' : 'हिन्दी'),
    );
  }
}

extension SX on WidgetRef {
  S get s => watch(stringsProvider);
}
