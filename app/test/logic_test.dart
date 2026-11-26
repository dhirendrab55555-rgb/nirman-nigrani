// Unit tests. All works below are synthetic TEST FIXTURES, not real records.
import 'package:flutter_test/flutter_test.dart';
import 'package:nirman_nigrani/core/format.dart';
import 'package:nirman_nigrani/core/models.dart';
import 'package:nirman_nigrani/features/contractor/contractor_screen.dart';
import 'package:nirman_nigrani/features/rti/rti_logic.dart';
import 'package:nirman_nigrani/features/rti/rti_pdf.dart';
import 'package:nirman_nigrani/features/search/search_screen.dart';
import 'package:nirman_nigrani/features/works/works_list_screen.dart';

Work work(Map<String, dynamic> m) => Work.fromJson({
      'id': 'w1',
      'source': 'eproc',
      'source_url': 'https://example.invalid/tender/1',
      'title': 'Construction of test CC road',
      'status': 'Awarded',
      ...m,
    });

void main() {
  final today = DateTime(2026, 11, 26);

  group('RTI template (F6)', () {
    final w = work({
      'tender_id': '2026_PWD_000001_1',
      'division_name': 'EE PWD DN. TESTDIV',
      'estimated_value': 1250000,
      'stipulated_end_date': '2026-03-31',
    });

    test('English draft has Sec 6(1), PIO of division, numbered questions, fee, placeholders', () {
      final t = buildRtiText(w: w, questions: rtiQuestionBank.take(3).toList(), lang: 'en', bpl: false, period: '2025-26', today: today);
      expect(t, contains('Section 6(1) of the Right to Information Act, 2005'));
      expect(t, contains('Executive Engineer, Public Works Department (EE PWD DN. TESTDIV) cum PIO'));
      expect(t, contains('1. Certified copy of the work order'));
      expect(t, contains('3. Measurement Book'));
      expect(t, contains('Rs 10 has been paid'));
      expect(t, contains('[Applicant Name]'));
      expect(t, contains('[Address]'));
      expect(t, contains('[Mobile/Email]'));
      expect(t, contains('Period of information: 2025-26'));
      expect(t, contains('Rs 12,50,000'));
      expect(t, contains('26-11-2026'));
      expect(t.toLowerCase(), isNot(contains('reason')));
    });

    test('Hindi draft and BPL exemption', () {
      final t = buildRtiText(w: w, questions: [rtiQuestionBank[5]], lang: 'hi', bpl: true, today: today);
      expect(t, contains('धारा 6(1)'));
      expect(t, contains('लोक सूचना अधिकारी'));
      expect(t, contains('1. कार्य पूर्णता प्रमाण-पत्र'));
      expect(t, contains('शुल्क से छूट'));
      expect(t, contains('[Applicant Name]'));
    });

    test('uses only facts present on the work (no invented values)', () {
      final bare = work({});
      final t = buildRtiText(w: bare, questions: [rtiQuestionBank.first], lang: 'en', bpl: false, today: today);
      expect(t, isNot(contains('Tender ID')));
      expect(t, isNot(contains('Awarded value')));
      expect(t, contains('Division ______'));
    });

    test('question bank has the 8 spec questions', () {
      expect(rtiQuestionBank.length, 8);
      expect(rtiQuestionBank.map((q) => q.id), [1, 2, 3, 4, 5, 6, 7, 8]);
    });
  });

  group('My RTIs deadlines', () {
    final r = RtiRecord(
      id: 'r', workId: 'w1', workTitle: 't', language: 'en', questions: const [1], text: 'x',
      status: 'Filed', createdAt: today, filedOn: DateTime(2026, 11, 1),
    );
    test('reply due day 30, first appeal 30 days later', () {
      expect(r.replyDue, DateTime(2026, 12, 1));
      expect(r.firstAppealDue, DateTime(2026, 12, 31));
      expect(r.nextDeadline, DateTime(2026, 12, 1));
    });
    test('reminder states', () {
      expect(deadlineState(r, DateTime(2026, 11, 20)), DeadlineState.ok);
      expect(deadlineState(r, DateTime(2026, 11, 29)), DeadlineState.soon);
      expect(deadlineState(r, DateTime(2026, 12, 2)), DeadlineState.overdue);
    });
    test('second appeal estimate and json round trip', () {
      final a = r.copyWith(status: 'First appeal', firstAppealOn: DateTime(2027, 1, 5));
      expect(a.secondAppealDue, DateTime(2027, 5, 5));
      final b = RtiRecord.fromJson(a.toJson());
      expect(b.status, 'First appeal');
      expect(b.firstAppealOn, DateTime(2027, 1, 5));
      expect(b.toJson()['appeal_due'], isNotNull);
    });
  });

  group('works list, search, contractor stats, exports', () {
    final works = [
      work({'id': 'a', 'nit_date': '2026-01-10', 'estimated_value': 100, 'stipulated_end_date': '2026-06-01', 'status': 'In progress', 'contractor_name': 'Alpha Infra'}),
      work({'id': 'b', 'nit_date': '2025-05-10', 'estimated_value': 900, 'status': 'Completed', 'stipulated_end_date': '2025-09-01', 'actual_end_date': '2025-08-01', 'title': 'Remaining work at risk and cost'}),
      work({'id': 'c', 'nit_date': '2026-03-10', 'estimated_value': 500, 'status': 'Cancelled', 'tender_id': '2026_PWD_9_1'}),
    ];
    test('filter + sort', () {
      expect(applyFilter(works, const WorkFilter(), {}, today).map((w) => w.id), ['c', 'a', 'b']);
      expect(applyFilter(works, const WorkFilter(sort: WorkSort.value), {}, today).map((w) => w.id), ['b', 'c', 'a']);
      expect(applyFilter(works, const WorkFilter(sort: WorkSort.delayed), {}, today).first.id, 'a');
      expect(applyFilter(works, const WorkFilter(flaggedOnly: true), {'b'}, today).map((w) => w.id), ['b']);
      expect(applyFilter(works, const WorkFilter(year: 2025), {}, today).map((w) => w.id), ['b']);
      expect(applyFilter(works, const WorkFilter(minValue: 200, maxValue: 600), {}, today).map((w) => w.id), ['c']);
      expect(applyFilter(works, const WorkFilter(statuses: {'Completed'}), {}, today).map((w) => w.id), ['b']);
    });
    test('search by title, tender id, contractor', () {
      expect(searchWorks(works, 'risk cost').map((w) => w.id), ['b']);
      expect(searchWorks(works, '2026_pwd_9').map((w) => w.id), ['c']);
      expect(searchWorks(works, 'alpha').map((w) => w.id), ['a']);
      expect(searchWorks(works, 'a'), isEmpty);
    });
    test('contractor stats', () {
      final st = contractorStats(works, today);
      expect(st.works, 3);
      expect(st.totalValue, 1500);
      expect(st.onTime, 1);
      expect(st.delayed, 1);
      expect(st.cancelled, 1);
      expect(st.riskCost, 1);
    });
    test('csv quoting and ics', () {
      expect(toCsv([['a,b', 'q"x', null]]), '"a,b","q""x",');
      final ics = icsEvent(uid: 'u', title: 'RTI, reply', day: DateTime(2026, 12, 1));
      expect(ics, contains('DTSTART;VALUE=DATE:20261201'));
      expect(ics, contains('SUMMARY:RTI\\, reply'));
      expect(formatRs(1250000), '₹ 12,50,000');
    });
  });

  group('RTI PDF', () {
    test('English draft -> valid PDF with text', () async {
      final w = work({'division_name': 'EE TEST'});
      final bytes = await buildRtiPdf(buildRtiText(w: w, questions: rtiQuestionBank, lang: 'en', bpl: false, today: today));
      expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
      expect(bytes.length, greaterThan(1000));
    });
    testWidgets('Hindi draft -> rasterised pages -> valid PDF', (tester) async {
      await tester.runAsync(() async {
        final w = work({'division_name': 'EE TEST'});
        final text = buildRtiText(w: w, questions: rtiQuestionBank, lang: 'hi', bpl: true, today: today);
        final pages = await rasterizePages(text, scale: 1);
        expect(pages, isNotEmpty);
        final bytes = await buildRtiPdf(text);
        expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
      });
    });
  });
}
