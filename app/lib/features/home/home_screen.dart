import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../../core/providers.dart';
import '../../core/widgets.dart';
import '../rti/rti_logic.dart';

/// Screen 2: pick district / tehsil / town (remembered), counts, recent works.
class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(stringsProvider);
    final st = ref.watch(settingsProvider);
    final dataAsync = ref.watch(districtDataProvider);
    final works = ref.watch(areaWorksProvider);
    final rtis = ref.watch(rtiStoreProvider);
    final today = DateTime.now();
    final dueSoon = rtis.where((r) => const [DeadlineState.soon, DeadlineState.overdue].contains(deadlineState(r, today))).length;

    return Scaffold(
      appBar: AppBar(
        title: Text(s.t('app.title')),
        actions: [
          IconButton(tooltip: s.t('home.search'), icon: const Icon(Icons.search), onPressed: () => context.push('/search')),
          const LanguageToggle(),
        ],
      ),
      drawer: Drawer(
        child: ListView(children: [
          DrawerHeader(child: Text(s.t('app.title'), style: Theme.of(context).textTheme.titleLarge)),
          ListTile(leading: const Icon(Icons.description), title: Text(s.t('home.my_rtis')), onTap: () => context.push('/rtis')),
          ListTile(leading: const Icon(Icons.help_outline), title: Text(s.t('rti.how_to_file')), onTap: () => context.push('/filing-guide')),
          ListTile(leading: const Icon(Icons.info_outline), title: Text(s.t('home.about')), onTap: () => context.push('/about')),
        ]),
      ),
      body: RefreshIndicator(
        onRefresh: () async => ref.invalidate(districtDataProvider),
        child: ListView(children: [
          if (dueSoon > 0)
            MaterialBanner(
              content: Text(s.t('home.rti_due')),
              leading: const Icon(Icons.alarm, color: Color(0xFFC62828)),
              actions: [TextButton(onPressed: () => context.push('/rtis'), child: Text(s.t('home.my_rtis')))],
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
            child: Column(children: [
              _PickerTile(
                label: s.t('home.pick_district'),
                value: st.district?.label(st.lang),
                onTap: () async {
                  ref.invalidate(districtsProvider);
                  final r = await _pick(context, ref, s.t('home.pick_district'), ref.read(districtsProvider.future));
                  if (r != null) await ref.read(settingsProvider.notifier).select(district: r, level: 0);
                },
              ),
              if (st.district != null)
                _PickerTile(
                  label: s.t('home.pick_tehsil'),
                  value: st.tehsil?.label(st.lang),
                  onClear: st.tehsil == null ? null : () => ref.read(settingsProvider.notifier).select(level: 1),
                  onTap: () async {
                    ref.invalidate(subdistrictsProvider(st.district!.id));
                    final r = await _pick(context, ref, s.t('home.pick_tehsil'), ref.read(subdistrictsProvider(st.district!.id).future));
                    if (r != null) await ref.read(settingsProvider.notifier).select(tehsil: r, level: 1);
                  },
                ),
              if (st.tehsil != null)
                _PickerTile(
                  label: s.t('home.pick_town'),
                  value: st.town?.label(st.lang),
                  onClear: st.town == null ? null : () => ref.read(settingsProvider.notifier).select(level: 2),
                  onTap: () async {
                    final r = await _pick(context, ref, s.t('home.pick_town'), ref.read(placesProvider(st.tehsil!.id).future));
                    if (r != null) await ref.read(settingsProvider.notifier).select(town: r, level: 2);
                  },
                ),
            ]),
          ),
          if (st.district != null)
            dataAsync.when(
              loading: () => const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator())),
              error: (e, _) => DataMessage(error: e, onRetry: () => ref.invalidate(districtDataProvider)),
              data: (data) {
                if (data == null) return const SizedBox.shrink();
                final flaggedIds = data.flags.map((f) => f.workId).toSet();
                final flagged = works.where((w) => flaggedIds.contains(w.id)).length;
                final delayed = works.where((w) => w.daysDelayed(today) > 0).length;
                final recent = [...works]..sort((a, b) => (b.nitDate ?? DateTime(1900)).compareTo(a.nitDate ?? DateTime(1900)));
                return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  LastUpdated(data),
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: Row(children: [
                      _Count(s.t('home.works'), works.length, const Color(0xFF1565C0)),
                      _Count(s.t('home.flagged'), flagged, const Color(0xFFEF6C00)),
                      _Count(s.t('home.delayed'), delayed, const Color(0xFFC62828)),
                    ]),
                  ),
                  if (works.isEmpty) const DataMessage(empty: true),
                  if (works.isNotEmpty) ...[
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Row(children: [
                        Expanded(child: Text(s.t('home.recent'), style: Theme.of(context).textTheme.titleMedium)),
                        TextButton(onPressed: () => context.push('/works'), child: Text(s.t('home.see_all'))),
                      ]),
                    ),
                    for (final w in recent.take(10)) WorkCard(work: w, flags: data.flagsFor(w.id)),
                  ],
                  const SizedBox(height: 24),
                ]);
              },
            ),
          if (st.district == null)
            ref.watch(districtsProvider).maybeWhen(
                  error: (e, _) => DataMessage(error: e, onRetry: () => ref.invalidate(districtsProvider)),
                  orElse: () => const SizedBox.shrink(),
                ),
        ]),
      ),
    );
  }
}

class _Count extends StatelessWidget {
  final String label;
  final int n;
  final Color color;
  const _Count(this.label, this.n, this.color);
  @override
  Widget build(BuildContext context) => Expanded(
        child: Card(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 14),
            child: Column(children: [
              Text('$n', style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: color)),
              Text(label, style: const TextStyle(fontSize: 12)),
            ]),
          ),
        ),
      );
}

class _PickerTile extends StatelessWidget {
  final String label;
  final String? value;
  final VoidCallback onTap;
  final VoidCallback? onClear;
  const _PickerTile({required this.label, required this.value, required this.onTap, this.onClear});
  @override
  Widget build(BuildContext context) => Card(
        child: ListTile(
          title: Text(value ?? label, style: TextStyle(fontWeight: value == null ? FontWeight.normal : FontWeight.w600)),
          subtitle: value == null ? null : Text(label, style: const TextStyle(fontSize: 12)),
          trailing: onClear != null
              ? IconButton(icon: const Icon(Icons.clear), onPressed: onClear)
              : const Icon(Icons.arrow_drop_down),
          onTap: onTap,
        ),
      );
}

/// Searchable picker (Hindi and English names).
Future<Region?> _pick(BuildContext context, WidgetRef ref, String title, Future<List<Region>> items) {
  return showModalBottomSheet<Region>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => _RegionSheet(title: title, items: items),
  );
}

class _RegionSheet extends ConsumerStatefulWidget {
  final String title;
  final Future<List<Region>> items;
  const _RegionSheet({required this.title, required this.items});
  @override
  ConsumerState<_RegionSheet> createState() => _RegionSheetState();
}

class _RegionSheetState extends ConsumerState<_RegionSheet> {
  String q = '';
  @override
  Widget build(BuildContext context) {
    final s = ref.watch(stringsProvider);
    final lang = ref.watch(settingsProvider).lang;
    return SafeArea(
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.8,
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: TextField(
              autofocus: false,
              decoration: InputDecoration(prefixIcon: const Icon(Icons.search), hintText: s.t('home.search_hint'), labelText: widget.title),
              onChanged: (v) => setState(() => q = v.trim().toLowerCase()),
            ),
          ),
          Expanded(
            child: FutureBuilder<List<Region>>(
              future: widget.items,
              builder: (ctx, snap) {
                if (snap.hasError) return SingleChildScrollView(child: DataMessage(error: snap.error));
                if (!snap.hasData) return const Center(child: CircularProgressIndicator());
                final list = snap.data!
                    .where((r) => q.isEmpty || r.nameEn.toLowerCase().contains(q) || (r.nameHi ?? '').contains(q))
                    .toList();
                if (list.isEmpty) return Center(child: Text(s.t('search.no_results')));
                return ListView.builder(
                  itemCount: list.length,
                  itemBuilder: (_, i) => ListTile(
                    title: Text(list[i].label(lang)),
                    subtitle: Text(lang == 'hi' ? list[i].nameEn : (list[i].nameHi ?? '')),
                    onTap: () => Navigator.of(context).pop(list[i]),
                  ),
                );
              },
            ),
          ),
        ]),
      ),
    );
  }
}
