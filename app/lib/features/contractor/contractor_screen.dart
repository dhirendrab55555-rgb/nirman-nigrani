import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/models.dart';
import '../../core/providers.dart';
import '../../core/widgets.dart';

class ContractorStats {
  final int works;
  final double totalValue;
  final int onTime;
  final int delayed;
  final int cancelled;
  final int riskCost;
  const ContractorStats(this.works, this.totalValue, this.onTime, this.delayed, this.cancelled, this.riskCost);
}

/// F4 statistics from the works we have (pure, unit-tested).
ContractorStats contractorStats(List<Work> works, DateTime today) {
  var onTime = 0, delayed = 0, cancelled = 0, risk = 0;
  var total = 0.0;
  for (final w in works) {
    total += w.value ?? 0;
    final end = w.stipulatedEndDate, act = w.actualEndDate;
    if (act != null && end != null && !act.isAfter(end)) onTime++;
    if ((act != null && end != null && act.isAfter(end)) || w.daysDelayed(today) > 0) delayed++;
    if (w.status == 'Cancelled') cancelled++;
    final t = w.title.toLowerCase();
    if (t.contains('risk and cost') || t.contains('risk & cost') || t.contains('remaining work')) risk++;
  }
  return ContractorStats(works.length, total, onTime, delayed, cancelled, risk);
}

/// Screen 5: stats, works list, debarment status. Shows firm, class, district only (spec 10).
class ContractorScreen extends ConsumerWidget {
  final String contractorId;
  const ContractorScreen({super.key, required this.contractorId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(stringsProvider);
    final data = ref.watch(districtDataProvider).value;
    final c = data?.contractors[contractorId];
    final works = data?.works.where((w) => w.contractorId == contractorId).toList() ?? const <Work>[];
    final name = c?.displayName ?? works.firstOrNull?.contractorName;
    if (data == null || name == null) {
      return Scaffold(appBar: AppBar(title: Text(s.t('contractor.title'))), body: const DataMessage(empty: true));
    }
    final st = contractorStats(works, DateTime.now());
    return Scaffold(
      appBar: AppBar(title: Text(s.t('contractor.title')), actions: const [LanguageToggle()]),
      body: ListView(children: [
        ListTile(
          title: Text(name, style: Theme.of(context).textTheme.titleMedium),
          subtitle: Text([
            if (c?.klass != null) '${s.t('contractor.class')}: ${c!.klass}',
            if (c?.registrationNo != null) '${s.t('contractor.reg')}: ${c!.registrationNo}',
            if (c?.district != null) '${s.t('contractor.district')}: ${c!.district}',
          ].join(' • ')),
        ),
        Card(
          margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          color: c?.debarred == true ? const Color(0xFFFFEBEE) : const Color(0xFFE8F5E9),
          child: ListTile(
            leading: Icon(c?.debarred == true ? Icons.block : Icons.verified_outlined),
            title: Text(s.t('contractor.debar_status')),
            subtitle: Text(c?.debarred == true ? s.t('contractor.debarred') : s.t('contractor.not_debarred')),
            trailing: c?.debarSourceUrl != null ? const Icon(Icons.open_in_new) : null,
            onTap: c?.debarSourceUrl != null ? () => openUrl(c!.debarSourceUrl!) : null,
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(12),
          child: Wrap(spacing: 8, runSpacing: 8, children: [
            _stat(s.t('contractor.works_found'), '${st.works}'),
            _stat(s.t('contractor.total_value'), formatRs(st.totalValue)),
            _stat(s.t('contractor.on_time'), '${st.onTime}'),
            _stat(s.t('contractor.delayed'), '${st.delayed}'),
            _stat(s.t('contractor.cancelled'), '${st.cancelled}'),
            _stat(s.t('contractor.risk_cost'), '${st.riskCost}'),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Text(s.t('contractor.scope_note'), style: const TextStyle(fontSize: 12, color: Color(0xFF757575))),
        ),
        const Padding(padding: EdgeInsets.all(12), child: DisclaimerBanner()),
        for (final w in works) WorkCard(work: w, flags: data.flagsFor(w.id)),
        if (c?.sourceUrl != null)
          ListTile(leading: const Icon(Icons.link), title: Text(s.t('common.source')), subtitle: Text(c!.sourceUrl!), onTap: () => openUrl(c.sourceUrl!)),
        const SizedBox(height: 24),
      ]),
    );
  }

  Widget _stat(String label, String value) => SizedBox(
        width: 160,
        child: Card(
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(value, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
              Text(label, style: const TextStyle(fontSize: 12)),
            ]),
          ),
        ),
      );
}
