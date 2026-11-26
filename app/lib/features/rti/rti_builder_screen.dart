import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/config.dart';
import '../../core/models.dart';
import '../../core/providers.dart';
import '../../core/widgets.dart';
import 'rti_logic.dart';
import 'rti_pdf.dart';

/// Screen 6: question checkboxes, language, preview, edit, PDF / share, "How to file".
class RtiBuilderScreen extends ConsumerStatefulWidget {
  final String workId;
  const RtiBuilderScreen({super.key, required this.workId});
  @override
  ConsumerState<RtiBuilderScreen> createState() => _RtiBuilderScreenState();
}

class _RtiBuilderScreenState extends ConsumerState<RtiBuilderScreen> {
  final selected = <int>{1, 2, 6};
  late String draftLang = ref.read(settingsProvider).lang;
  bool bpl = false;
  final period = TextEditingController();
  final preview = TextEditingController();
  bool busy = false;
  String? note;

  Work? get _work => ref.read(districtDataProvider).value?.works.where((w) => w.id == widget.workId).firstOrNull;

  List<RtiQuestion> get _questions => rtiQuestionBank.where((q) => selected.contains(q.id)).toList();

  void _generateLocal() {
    final w = _work;
    if (w == null) return;
    preview.text = buildRtiText(w: w, questions: _questions, lang: draftLang, bpl: bpl, period: period.text);
    setState(() => note = null);
  }

  Future<void> _generateAi() async {
    final w = _work;
    if (w == null) return;
    setState(() => busy = true);
    final text = await ref.read(repositoryProvider).aiRtiDraft(
          work: w.factsForRti(),
          questions: _questions.map((q) => q.text(draftLang)).toList(),
          lang: draftLang,
          bpl: bpl,
          period: period.text.trim().isEmpty ? null : period.text.trim(),
        );
    if (!mounted) return;
    final s = ref.read(stringsProvider);
    if (text == null || text.trim().isEmpty) {
      _generateLocal();
      setState(() => note = s.t('rti.ai_failed'));
    } else {
      preview.text = text;
      setState(() => note = null);
    }
    setState(() => busy = false);
  }

  @override
  void dispose() {
    period.dispose();
    preview.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(stringsProvider);
    final w = ref.watch(districtDataProvider).value?.works.where((x) => x.id == widget.workId).firstOrNull;
    if (w == null) return Scaffold(appBar: AppBar(title: Text(s.t('rti.title'))), body: const DataMessage(empty: true));
    final hasDraft = preview.text.trim().isNotEmpty;

    return Scaffold(
      appBar: AppBar(title: Text(s.t('rti.title')), actions: [
        TextButton(onPressed: () => context.push('/filing-guide'), child: Text(s.t('rti.how_to_file'))),
      ]),
      body: ListView(padding: const EdgeInsets.all(12), children: [
        Text(w.title, style: const TextStyle(fontWeight: FontWeight.w600)),
        const SizedBox(height: 12),
        Text(s.t('rti.questions'), style: Theme.of(context).textTheme.titleSmall),
        for (final q in rtiQuestionBank)
          CheckboxListTile(
            dense: true,
            value: selected.contains(q.id),
            title: Text('${q.id}. ${q.text(s.lang)}'),
            onChanged: (v) => setState(() => v == true ? selected.add(q.id) : selected.remove(q.id)),
          ),
        const SizedBox(height: 8),
        Row(children: [
          Text('${s.t('rti.draft_lang')}: '),
          const SizedBox(width: 8),
          SegmentedButton<String>(
            segments: const [ButtonSegment(value: 'hi', label: Text('हिन्दी')), ButtonSegment(value: 'en', label: Text('English'))],
            selected: {draftLang},
            onSelectionChanged: (v) => setState(() => draftLang = v.first),
          ),
        ]),
        const SizedBox(height: 8),
        Row(children: [
          Text('${s.t('rti.fee')}: '),
          const SizedBox(width: 8),
          SegmentedButton<bool>(
            segments: [ButtonSegment(value: false, label: Text(s.t('rti.fee_paid'))), ButtonSegment(value: true, label: Text(s.t('rti.fee_bpl')))],
            selected: {bpl},
            onSelectionChanged: (v) => setState(() => bpl = v.first),
          ),
        ]),
        TextField(controller: period, decoration: InputDecoration(labelText: s.t('rti.period'), hintText: s.t('rti.period_hint'))),
        const SizedBox(height: 12),
        Wrap(spacing: 8, children: [
          FilledButton(
            onPressed: selected.isEmpty ? null : _generateLocal,
            child: Text(s.t('rti.generate')),
          ),
          if (AppConfig.aiAvailable)
            OutlinedButton.icon(
              icon: busy ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.auto_awesome),
              label: Text(s.t('rti.ai_polish')),
              onPressed: selected.isEmpty || busy ? null : _generateAi,
            ),
        ]),
        if (selected.isEmpty) Text(s.t('rti.select_one'), style: const TextStyle(color: Color(0xFFC62828))),
        if (note != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text(note!, style: const TextStyle(color: Color(0xFFEF6C00)))),
        const SizedBox(height: 12),
        Text(s.t('rti.preview'), style: Theme.of(context).textTheme.titleSmall),
        const SizedBox(height: 4),
        Text(s.t('rti.check_before_filing'), style: const TextStyle(fontSize: 12, color: Color(0xFF757575))),
        TextField(
          controller: preview,
          maxLines: null,
          minLines: 10,
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(border: OutlineInputBorder()),
          style: const TextStyle(fontSize: 13, height: 1.4),
        ),
        const SizedBox(height: 12),
        Wrap(spacing: 8, runSpacing: 8, children: [
          FilledButton.icon(
            icon: const Icon(Icons.picture_as_pdf),
            label: Text(s.t('rti.pdf')),
            onPressed: !hasDraft
                ? null
                : () async {
                    final bytes = await buildRtiPdf(preview.text);
                    await Printing.sharePdf(bytes: bytes, filename: 'RTI_${w.tenderId ?? w.id}.pdf');
                  },
          ),
          OutlinedButton.icon(
            icon: const Icon(Icons.share),
            label: Text(s.t('rti.share_text')),
            onPressed: !hasDraft ? null : () => SharePlus.instance.share(ShareParams(text: preview.text)),
          ),
          OutlinedButton.icon(
            icon: const Icon(Icons.save_alt),
            label: Text(s.t('rti.save')),
            onPressed: !hasDraft
                ? null
                : () async {
                    final now = DateTime.now();
                    await ref.read(rtiStoreProvider.notifier).save(RtiRecord(
                          id: 'rti_${now.microsecondsSinceEpoch}',
                          workId: w.id,
                          workTitle: w.title,
                          language: draftLang,
                          questions: selected.toList()..sort(),
                          text: preview.text,
                          status: 'Drafted',
                          createdAt: now,
                        ));
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s.t('rti.saved'))));
                    }
                  },
          ),
        ]),
        const SizedBox(height: 40),
      ]),
    );
  }
}
