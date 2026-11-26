import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../../core/providers.dart';
import '../../core/widgets.dart';

/// F8 search over title, tender ID, contractor and town (pure, unit-tested).
List<Work> searchWorks(List<Work> works, String query) {
  final q = query.trim().toLowerCase();
  if (q.length < 2) return const [];
  final terms = q.split(RegExp(r'\s+'));
  return works.where((w) {
    final hay = [w.title, w.tenderId, w.nitRef, w.contractorName, w.placeName, w.placeNameHi, w.divisionName]
        .whereType<String>()
        .join(' ')
        .toLowerCase();
    return terms.every(hay.contains);
  }).toList();
}

/// Screen 9.
class SearchScreen extends ConsumerStatefulWidget {
  const SearchScreen({super.key});
  @override
  ConsumerState<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends ConsumerState<SearchScreen> {
  String q = '';
  @override
  Widget build(BuildContext context) {
    final s = ref.watch(stringsProvider);
    final data = ref.watch(districtDataProvider).value;
    final results = data == null ? const <Work>[] : searchWorks(data.works, q);
    return Scaffold(
      appBar: AppBar(
        title: TextField(
          autofocus: true,
          decoration: InputDecoration(hintText: s.t('search.hint'), border: InputBorder.none),
          onChanged: (v) => setState(() => q = v),
        ),
      ),
      body: data == null
          ? const DataMessage(empty: true)
          : ListView(children: [
              Padding(
                padding: const EdgeInsets.all(12),
                child: Text(s.t('search.scope'), style: const TextStyle(fontSize: 12, color: Color(0xFF757575))),
              ),
              if (q.trim().length >= 2 && results.isEmpty) Center(child: Text(s.t('search.no_results'))),
              for (final w in results) WorkCard(work: w, flags: data.flagsFor(w.id)),
            ]),
    );
  }
}
