import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/format.dart';
import '../../core/models.dart';
import '../../core/providers.dart';
import '../../core/widgets.dart';

enum WorkSort { newest, value, delayed }

class WorkFilter {
  final Set<String> statuses;
  final int? year;
  final double? minValue;
  final double? maxValue;
  final bool flaggedOnly;
  final WorkSort sort;
  const WorkFilter({
    this.statuses = const {},
    this.year,
    this.minValue,
    this.maxValue,
    this.flaggedOnly = false,
    this.sort = WorkSort.newest,
  });

  WorkFilter copyWith({Set<String>? statuses, int? year, bool clearYear = false, double? minValue, double? maxValue,
          bool clearValues = false, bool? flaggedOnly, WorkSort? sort}) =>
      WorkFilter(
        statuses: statuses ?? this.statuses,
        year: clearYear ? null : (year ?? this.year),
        minValue: clearValues ? null : (minValue ?? this.minValue),
        maxValue: clearValues ? null : (maxValue ?? this.maxValue),
        flaggedOnly: flaggedOnly ?? this.flaggedOnly,
        sort: sort ?? this.sort,
      );
}

/// Pure filter + sort (unit-tested).
List<Work> applyFilter(List<Work> works, WorkFilter f, Set<String> flaggedIds, DateTime today) {
  final out = works.where((w) {
    if (f.statuses.isNotEmpty && !f.statuses.contains(w.status)) return false;
    if (f.year != null && w.nitDate?.year != f.year) return false;
    final v = w.value;
    if (f.minValue != null && (v == null || v < f.minValue!)) return false;
    if (f.maxValue != null && (v == null || v > f.maxValue!)) return false;
    if (f.flaggedOnly && !flaggedIds.contains(w.id)) return false;
    return true;
  }).toList();
  switch (f.sort) {
    case WorkSort.newest:
      out.sort((a, b) => (b.nitDate ?? DateTime(1900)).compareTo(a.nitDate ?? DateTime(1900)));
    case WorkSort.value:
      out.sort((a, b) => (b.value ?? -1).compareTo(a.value ?? -1));
    case WorkSort.delayed:
      out.sort((a, b) => b.daysDelayed(today).compareTo(a.daysDelayed(today)));
  }
  return out;
}

String worksCsv(List<Work> works, DistrictData data) => toCsv([
      ['tender_id', 'title', 'status', 'division', 'place', 'estimated_value', 'awarded_value', 'revised_value', 'nit_date',
        'stipulated_end_date', 'contractor', 'flags', 'source_url'],
      for (final w in works)
        [w.tenderId, w.title, w.status, w.divisionName, w.placeName, w.estimatedValue, w.awardedValue, w.revisedValue,
          w.raw['nit_date'], w.raw['stipulated_end_date'], w.contractorName, data.flagsFor(w.id).map((f) => f.code).join('|'),
          w.sourceUrl],
    ]);

class _FilterNotifier extends Notifier<WorkFilter> {
  @override
  WorkFilter build() => const WorkFilter();
  void set(WorkFilter f) => state = f;
}

final workFilterProvider = NotifierProvider<_FilterNotifier, WorkFilter>(_FilterNotifier.new);

/// Screen 3: works list with filters, sort, flagged badges and CSV export.
class WorksListScreen extends ConsumerWidget {
  const WorksListScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(stringsProvider);
    final data = ref.watch(districtDataProvider).value;
    final f = ref.watch(workFilterProvider);
    final all = ref.watch(areaWorksProvider);
    final flaggedIds = data?.flags.map((x) => x.workId).whereType<String>().toSet() ?? {};
    final list = applyFilter(all, f, flaggedIds, DateTime.now());

    return Scaffold(
      appBar: AppBar(title: Text(s.t('works.title')), actions: [
        IconButton(
          tooltip: s.t('works.export_csv'),
          icon: const Icon(Icons.download),
          onPressed: data == null || list.isEmpty
              ? null
              : () => SharePlus.instance.share(ShareParams(
                    files: [XFile.fromData(Uint8List.fromList(utf8.encode(worksCsv(list, data))), mimeType: 'text/csv', name: 'works.csv')],
                    fileNameOverrides: ['nirman_nigrani_works.csv'],
                  )),
        ),
        IconButton(tooltip: s.t('works.filters'), icon: const Icon(Icons.filter_list), onPressed: () => _filters(context, ref, all)),
      ]),
      body: data == null
          ? const DataMessage(empty: true)
          : Column(children: [
              LastUpdated(data),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Row(children: [
                  FilterChip(
                    label: Text(s.t('works.flagged_only')),
                    selected: f.flaggedOnly,
                    onSelected: (v) => ref.read(workFilterProvider.notifier).set(f.copyWith(flaggedOnly: v)),
                  ),
                  const SizedBox(width: 8),
                  for (final so in WorkSort.values) ...[
                    ChoiceChip(
                      label: Text(s.t('works.sort.${so.name}')),
                      selected: f.sort == so,
                      onSelected: (_) => ref.read(workFilterProvider.notifier).set(f.copyWith(sort: so)),
                    ),
                    const SizedBox(width: 6),
                  ],
                ]),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                child: Align(alignment: Alignment.centerLeft, child: Text('${list.length} ${s.t('works.count')}')),
              ),
              Expanded(
                child: list.isEmpty
                    ? const DataMessage(empty: true)
                    : ListView.builder(
                        itemCount: list.length,
                        itemBuilder: (_, i) => WorkCard(work: list[i], flags: data.flagsFor(list[i].id)),
                      ),
              ),
            ]),
    );
  }

  Future<void> _filters(BuildContext context, WidgetRef ref, List<Work> all) async {
    final years = all.map((w) => w.nitDate?.year).whereType<int>().toSet().toList()..sort((a, b) => b.compareTo(a));
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => Consumer(builder: (ctx, ref, _) {
        final s = ref.watch(stringsProvider);
        final f = ref.watch(workFilterProvider);
        final n = ref.read(workFilterProvider.notifier);
        return SafeArea(
          child: Padding(
            padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.of(ctx).viewInsets.bottom),
            child: SingleChildScrollView(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(s.t('works.status'), style: const TextStyle(fontWeight: FontWeight.w600)),
                Wrap(spacing: 6, children: [
                  for (final st in const ['Tendered', 'Awarded', 'In progress', 'Completed', 'Cancelled', 'Re-tendered'])
                    FilterChip(
                      label: Text(s.status(st)),
                      selected: f.statuses.contains(st),
                      onSelected: (v) => n.set(f.copyWith(statuses: v ? {...f.statuses, st} : ({...f.statuses}..remove(st)))),
                    ),
                ]),
                const SizedBox(height: 12),
                Text(s.t('works.year'), style: const TextStyle(fontWeight: FontWeight.w600)),
                Wrap(spacing: 6, children: [
                  ChoiceChip(label: Text(s.t('common.all')), selected: f.year == null, onSelected: (_) => n.set(f.copyWith(clearYear: true))),
                  for (final y in years) ChoiceChip(label: Text('$y'), selected: f.year == y, onSelected: (_) => n.set(f.copyWith(year: y))),
                ]),
                const SizedBox(height: 12),
                Text(s.t('works.value'), style: const TextStyle(fontWeight: FontWeight.w600)),
                Row(children: [
                  Expanded(child: _numField(s.t('works.min_value'), f.minValue, (v) => n.set(WorkFilter(statuses: f.statuses, year: f.year, minValue: v, maxValue: f.maxValue, flaggedOnly: f.flaggedOnly, sort: f.sort)))),
                  const SizedBox(width: 8),
                  Expanded(child: _numField(s.t('works.max_value'), f.maxValue, (v) => n.set(WorkFilter(statuses: f.statuses, year: f.year, minValue: f.minValue, maxValue: v, flaggedOnly: f.flaggedOnly, sort: f.sort)))),
                ]),
                const SizedBox(height: 12),
                TextButton(onPressed: () => n.set(const WorkFilter()), child: Text(s.t('works.clear'))),
              ]),
            ),
          ),
        );
      }),
    );
  }

  Widget _numField(String label, double? value, void Function(double?) onChanged) => TextFormField(
        initialValue: value?.toStringAsFixed(0),
        keyboardType: TextInputType.number,
        decoration: InputDecoration(labelText: label),
        onChanged: (v) => onChanged(double.tryParse(v.replaceAll(',', ''))),
      );
}

