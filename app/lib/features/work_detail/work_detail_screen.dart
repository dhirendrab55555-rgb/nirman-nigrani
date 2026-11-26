import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/config.dart';
import '../../core/format.dart';
import '../../core/models.dart';
import '../../core/providers.dart';
import '../../core/strings.dart';
import '../../core/widgets.dart';

/// Screen 4: facts, timeline, contractor card, flags, ground reports, Draft RTI, Report, Open source.
class WorkDetailScreen extends ConsumerStatefulWidget {
  final String workId;
  const WorkDetailScreen({super.key, required this.workId});
  @override
  ConsumerState<WorkDetailScreen> createState() => _WorkDetailScreenState();
}

class _WorkDetailScreenState extends ConsumerState<WorkDetailScreen> {
  String? aiText;
  bool aiLoading = false;

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(stringsProvider);
    final data = ref.watch(districtDataProvider).value;
    final w = data?.works.where((x) => x.id == widget.workId).firstOrNull;
    if (data == null || w == null) {
      return Scaffold(appBar: AppBar(title: Text(s.t('detail.title'))), body: const DataMessage(empty: true));
    }
    final flags = data.flagsFor(w.id);
    final c = w.contractorId == null ? null : data.contractors[w.contractorId];

    return Scaffold(
      appBar: AppBar(title: Text(s.t('detail.title')), actions: const [LanguageToggle()]),
      body: ListView(padding: const EdgeInsets.only(bottom: 100), children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(w.title, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            Row(children: [StatusChip(w.status), const SizedBox(width: 8), Text(s.category(w.category))]),
          ]),
        ),
        LastUpdated(data),
        _Section(title: s.t('detail.facts'), children: [
          _kv(s.t('f.tender_id'), w.tenderId),
          _kv(s.t('f.nit_ref'), w.nitRef),
          _kv(s.t('f.department'), w.department),
          _kv(s.t('f.division'), w.divisionName ?? w.orgChain),
          _kv(s.t('f.place'), w.placeName == null ? null : '${s.isHi ? (w.placeNameHi ?? w.placeName) : w.placeName}'
              '${w.placeConfidence != null ? '  (${s.t('detail.place_conf')}: ${(w.placeConfidence! * 100).round()}%)' : ''}'),
          _kv(s.t('f.estimated'), w.estimatedValue == null ? null : formatRs(w.estimatedValue)),
          _kv(s.t('f.awarded'), w.awardedValue == null ? null : formatRs(w.awardedValue)),
          _kv(s.t('f.revised'), w.revisedValue == null ? null : formatRs(w.revisedValue)),
          _kv(s.t('f.num_bids'), w.numBids?.toString()),
        ]),
        _Section(title: s.t('detail.timeline'), children: [
          _step(s.t('f.nit_date'), w.nitDate),
          _step(s.t('f.bid_open'), w.bidOpenDate),
          _step(s.t('f.award_date'), w.awardDate),
          _step(s.t('f.stipulated_end'), w.stipulatedEndDate),
          _step(s.t('f.actual_end'), w.actualEndDate),
        ]),
        _Section(title: s.t('detail.contractor'), children: [
          if (w.contractorName == null)
            Text(s.t('detail.no_contractor'))
          else
            Card(
              child: ListTile(
                leading: Icon(Icons.business, color: c?.debarred == true ? const Color(0xFFC62828) : null),
                title: Text(w.contractorName!),
                subtitle: Text([
                  if (c?.klass != null) '${s.t('contractor.class')}: ${c!.klass}',
                  if (c?.registrationNo != null) '${s.t('contractor.reg')}: ${c!.registrationNo}',
                  if (c?.debarred == true) s.t('contractor.debarred'),
                ].join(' • ')),
                trailing: const Icon(Icons.chevron_right),
                onTap: w.contractorId == null ? null : () => context.push('/contractor/${Uri.encodeComponent(w.contractorId!)}'),
              ),
            ),
        ]),
        _Section(title: s.t('detail.flags'), children: [
          const DisclaimerBanner(),
          const SizedBox(height: 8),
          if (flags.isEmpty) Text(s.t('detail.no_flags')),
          for (final f in flags)
            Card(
              child: ListTile(
                leading: Icon(Icons.flag, color: severityColor(f.severity)),
                title: Text('${s.flagTitle(f.code)} • ${s.severity(f.severity)}'),
                subtitle: Text(f.reason(s.lang)),
              ),
            ),
          if (flags.isNotEmpty && AppConfig.aiAvailable)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                icon: aiLoading
                    ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.auto_awesome),
                label: Text(s.t('detail.explain_ai')),
                onPressed: aiLoading ? null : () => _explain(flags, s),
              ),
            ),
          if (aiText != null) Card(color: const Color(0xFFF3E5F5), child: Padding(padding: const EdgeInsets.all(12), child: Text(aiText!))),
          TextButton(
            onPressed: () => _correction(context, w, s),
            child: Text(s.t('detail.request_correction')),
          ),
        ]),
        _Section(title: s.t('detail.reports'), children: [Text(s.t('detail.no_reports'))]),
        _Section(title: s.t('detail.sources'), children: [
          for (final u in {w.sourceUrl, ...w.extraSourceUrls}.where((u) => u.startsWith('http')))
            ListTile(
              dense: true,
              leading: const Icon(Icons.open_in_new),
              title: Text(u, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12)),
              onTap: () => openUrl(u),
            ),
        ]),
      ]),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(children: [
            Expanded(
              child: FilledButton.icon(
                icon: const Icon(Icons.description),
                label: Text(s.t('detail.draft_rti')),
                onPressed: () => context.push('/rti/${Uri.encodeComponent(w.id)}'),
              ),
            ),
            const SizedBox(width: 8),
            OutlinedButton.icon(
              icon: const Icon(Icons.report_problem_outlined),
              label: Text(s.t('detail.report_problem')),
              onPressed: () => context.push('/report/${Uri.encodeComponent(w.id)}'),
            ),
            IconButton(tooltip: s.t('common.open_source'), icon: const Icon(Icons.open_in_new), onPressed: () => openUrl(w.sourceUrl)),
          ]),
        ),
      ),
    );
  }

  Future<void> _explain(List<RedFlag> flags, S s) async {
    setState(() => aiLoading = true);
    try {
      final t = await ref.read(repositoryProvider).explainFlags(flags, s.lang);
      setState(() => aiText = t);
    } catch (_) {
      setState(() => aiText = null);
    } finally {
      setState(() => aiLoading = false);
    }
  }

  void _correction(BuildContext context, Work w, S s) {
    final email = AppConfig.contactEmail;
    if (email.isEmpty) return;
    openUrl(Uri(scheme: 'mailto', path: email, queryParameters: {'subject': 'Correction: ${w.tenderId ?? w.id}'}).toString());
  }

  Widget _kv(String k, String? v) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(width: 140, child: Text(k, style: const TextStyle(color: Color(0xFF616161), fontSize: 13))),
          Expanded(child: Text(v ?? '—', style: const TextStyle(fontSize: 13))),
        ]),
      );

  Widget _step(String label, DateTime? d) => Row(children: [
        Icon(d == null ? Icons.radio_button_unchecked : Icons.check_circle, size: 18,
            color: d == null ? const Color(0xFFBDBDBD) : const Color(0xFF2E7D32)),
        const SizedBox(width: 8),
        Expanded(child: Text(label)),
        Text(formatDate(d)),
      ]);
}

class _Section extends StatelessWidget {
  final String title;
  final List<Widget> children;
  const _Section({required this.title, required this.children});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold)),
          const SizedBox(height: 6),
          ...children,
        ]),
      );
}
