import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/format.dart';
import '../../core/providers.dart';
import '../../core/strings.dart';
import 'rti_logic.dart';
import 'rti_pdf.dart';

/// Screen 7: tracker with due dates and reminders (in-app banners + calendar .ics export).
class MyRtisScreen extends ConsumerWidget {
  const MyRtisScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(stringsProvider);
    final list = ref.watch(rtiStoreProvider);
    final today = DateTime.now();
    return Scaffold(
      appBar: AppBar(title: Text(s.t('my.title'))),
      body: list.isEmpty
          ? Center(child: Text(s.t('my.empty')))
          : ListView(children: [
              Padding(
                padding: const EdgeInsets.all(12),
                child: Text(s.t('my.local_only'), style: const TextStyle(fontSize: 12, color: Color(0xFF757575))),
              ),
              for (final r in list) _RtiCard(r: r, s: s, today: today),
            ]),
    );
  }
}

class _RtiCard extends ConsumerWidget {
  final RtiRecord r;
  final S s;
  final DateTime today;
  const _RtiCard({required this.r, required this.s, required this.today});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = deadlineState(r, today);
    final color = switch (state) {
      DeadlineState.overdue => const Color(0xFFC62828),
      DeadlineState.soon => const Color(0xFFEF6C00),
      _ => const Color(0xFF616161),
    };
    final store = ref.read(rtiStoreProvider.notifier);
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(r.workTitle, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 6),
          Row(children: [
            Chip(label: Text(s.t('rtistatus.${r.status}'))),
            const SizedBox(width: 8),
            if (state == DeadlineState.overdue) Text(s.t('my.overdue'), style: TextStyle(color: color)),
            if (state == DeadlineState.soon) Text(s.t('my.due_soon'), style: TextStyle(color: color)),
          ]),
          if (r.filedOn != null) Text('${s.t('rtistatus.Filed')}: ${formatDate(r.filedOn)}'),
          if (r.replyDue != null) Text('${s.t('my.reply_due')}: ${formatDate(r.replyDue)}', style: TextStyle(color: r.status == 'Filed' ? color : null)),
          if (r.firstAppealDue != null && r.status != 'First appeal' && r.status != 'Second appeal')
            Text('${s.t('my.first_appeal_due')}: ${formatDate(r.firstAppealDue)}',
                style: TextStyle(color: r.status == 'Reply received' ? color : null)),
          if (r.secondAppealDue != null)
            Text('${s.t('my.second_appeal_due')}: ${formatDate(r.secondAppealDue)}',
                style: TextStyle(color: r.status == 'First appeal' ? color : null)),
          const SizedBox(height: 8),
          Wrap(spacing: 4, runSpacing: 4, children: [
            if (r.status == 'Drafted')
              OutlinedButton(
                onPressed: () async {
                  final d = await _pickDate(context);
                  if (d != null) await store.save(r.copyWith(status: 'Filed', filedOn: d));
                },
                child: Text(s.t('my.mark_filed')),
              ),
            PopupMenuButton<String>(
              tooltip: s.t('my.change_status'),
              child: Padding(padding: const EdgeInsets.all(8), child: Text(s.t('my.change_status'))),
              onSelected: (st) async {
                if (st == 'First appeal') {
                  final d = await _pickDate(context);
                  if (d != null) await store.save(r.copyWith(status: st, firstAppealOn: d));
                } else if (st == 'Filed' && r.filedOn == null) {
                  final d = await _pickDate(context);
                  if (d != null) await store.save(r.copyWith(status: st, filedOn: d));
                } else {
                  await store.save(r.copyWith(status: st));
                }
              },
              itemBuilder: (_) => [for (final st in rtiStatuses) PopupMenuItem(value: st, child: Text(s.t('rtistatus.$st')))],
            ),
            if (r.nextDeadline != null)
              TextButton.icon(
                icon: const Icon(Icons.event),
                label: Text(s.t('my.add_calendar')),
                onPressed: () {
                  final ics = icsEvent(
                    uid: '${r.id}_${r.status}',
                    title: 'RTI: ${s.t('rtistatus.${r.status}')} — ${r.workTitle}',
                    day: r.nextDeadline!,
                    description: r.workTitle,
                  );
                  SharePlus.instance.share(ShareParams(files: [
                    XFile.fromData(Uint8List.fromList(utf8.encode(ics)), mimeType: 'text/calendar', name: 'rti_reminder.ics'),
                  ]));
                },
              ),
            IconButton(
              tooltip: 'PDF',
              icon: const Icon(Icons.picture_as_pdf),
              onPressed: () async => Printing.sharePdf(bytes: await buildRtiPdf(r.text), filename: 'RTI.pdf'),
            ),
            IconButton(tooltip: s.t('my.delete'), icon: const Icon(Icons.delete_outline), onPressed: () => store.delete(r.id)),
          ]),
        ]),
      ),
    );
  }

  Future<DateTime?> _pickDate(BuildContext context) =>
      showDatePicker(context: context, firstDate: DateTime(2020), lastDate: DateTime.now(), initialDate: DateTime.now());
}
