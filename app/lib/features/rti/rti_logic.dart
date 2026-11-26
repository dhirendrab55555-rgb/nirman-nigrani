import '../../core/format.dart';
import '../../core/models.dart';

/// F6 suggested question bank for a PWD work (spec order).
class RtiQuestion {
  final int id;
  final String en;
  final String hi;
  const RtiQuestion(this.id, this.en, this.hi);
  String text(String lang) => lang == 'hi' ? hi : en;
}

const rtiQuestionBank = <RtiQuestion>[
  RtiQuestion(1, 'Certified copy of the work order and agreement (with BOQ).',
      'कार्यादेश (वर्क ऑर्डर) और अनुबंध (BOQ सहित) की प्रमाणित प्रति।'),
  RtiQuestion(2, 'Administrative and technical sanction, with sanctioned amount.',
      'प्रशासनिक एवं तकनीकी स्वीकृति की प्रति, स्वीकृत राशि सहित।'),
  RtiQuestion(3, 'Measurement Book (MB) entries and running bills paid till date.',
      'माप पुस्तिका (MB) की प्रविष्टियाँ और आज तक भुगतान किए गए रनिंग बिलों का विवरण।'),
  RtiQuestion(4, 'Quality control / material test reports.', 'गुणवत्ता नियंत्रण / सामग्री परीक्षण रिपोर्ट की प्रतियाँ।'),
  RtiQuestion(5, 'Name and designation of the JEN / AEN / XEN supervising the work.',
      'इस काम की निगरानी करने वाले कनिष्ठ अभियंता (JEN) / सहायक अभियंता (AEN) / अधिशासी अभियंता (XEN) का नाम और पद।'),
  RtiQuestion(6, 'Completion certificate, or reasons for delay and any extension granted.',
      'कार्य पूर्णता प्रमाण-पत्र, या देरी के कारण और दिए गए किसी भी समय-विस्तार (एक्सटेंशन) का विवरण।'),
  RtiQuestion(7, 'Penalty or liquidated damages imposed for delay.',
      'देरी के लिए लगाए गए दंड या परिनिर्धारित क्षतिपूर्ति (लिक्विडेटेड डैमेजेज़) का विवरण।'),
  RtiQuestion(8, 'Inspection notes and site photographs.', 'निरीक्षण टिप्पणियाँ और कार्यस्थल के फ़ोटोग्राफ़ की प्रतियाँ।'),
];

/// "EE PWD DN. SANGOD" -> PIO line. Uses only the division text we have.
String pioAddress(Work w, String lang) {
  final div = (w.divisionName ?? '').trim();
  if (lang == 'hi') {
    return div.isNotEmpty
        ? 'लोक सूचना अधिकारी (PIO),\nअधिशासी अभियंता, सार्वजनिक निर्माण विभाग ($div)'
        : 'लोक सूचना अधिकारी (PIO),\nअधिशासी अभियंता, सार्वजनिक निर्माण विभाग, खंड ______';
  }
  return div.isNotEmpty
      ? 'The Public Information Officer,\nExecutive Engineer, Public Works Department ($div) cum PIO'
      : 'The Public Information Officer,\nExecutive Engineer, Public Works Department, Division ______ cum PIO';
}

/// Deterministic, offline RTI application under Section 6(1) (F6 output). Uses only facts in [w].
String buildRtiText({
  required Work w,
  required List<RtiQuestion> questions,
  required String lang,
  required bool bpl,
  String? period,
  DateTime? today,
}) {
  final d = formatDate(today ?? DateTime.now());
  final facts = <String>[];
  final hi = lang == 'hi';
  void add(String en, String hiLabel, String? v) {
    if (v != null && v.isNotEmpty && v != '—') facts.add('${hi ? hiLabel : en}: $v');
  }

  add('Work', 'कार्य', w.title);
  add('Tender ID', 'टेंडर आईडी', w.tenderId);
  add('NIT reference', 'NIT संदर्भ', w.nitRef);
  add('Place', 'स्थान', w.placeName);
  String? money(double? v) => v == null ? null : (hi ? formatRs(v) : formatRs(v).replaceFirst('₹', 'Rs'));
  add('Sanctioned / tender value', 'स्वीकृत / टेंडर राशि', money(w.estimatedValue));
  add('Awarded value', 'आवंटित राशि', money(w.awardedValue));
  add('Stipulated completion date', 'निर्धारित समाप्ति तिथि', w.stipulatedEndDate == null ? null : formatDate(w.stipulatedEndDate));
  add('Source', 'स्रोत', w.sourceUrl);

  final qs = [for (var i = 0; i < questions.length; i++) '${i + 1}. ${questions[i].text(lang)}'].join('\n');
  final per = (period == null || period.trim().isEmpty) ? null : period.trim();

  if (hi) {
    return [
      'सेवा में,',
      pioAddress(w, 'hi'),
      '',
      'विषय: सूचना का अधिकार अधिनियम, 2005 की धारा 6(1) के अंतर्गत सूचना हेतु आवेदन।',
      '',
      'महोदय/महोदया,',
      'मैं सूचना का अधिकार अधिनियम, 2005 की धारा 6(1) के अंतर्गत निम्नलिखित कार्य से संबंधित सूचना प्राप्त करना चाहता/चाहती हूँ:',
      '',
      ...facts,
      '',
      'वांछित सूचना:',
      qs,
      '',
      if (per != null) 'सूचना की अवधि: $per',
      if (per != null) '',
      bpl
          ? 'मैं गरीबी रेखा से नीचे (BPL) श्रेणी का/की आवेदक हूँ, अतः शुल्क से छूट है। BPL प्रमाण की प्रति संलग्न है।'
          : 'आवेदन शुल्क ₹10 का भुगतान कर दिया गया है / संलग्न है।',
      'कृपया सूचना अधिनियम में निर्धारित 30 दिन की अवधि में उपलब्ध कराएँ। यदि सूचना किसी अन्य लोक प्राधिकरण से संबंधित है तो धारा 6(3) के अंतर्गत आवेदन अंतरित करें।',
      '',
      'आवेदक का नाम: [Applicant Name]',
      'पता: [Address]',
      'मोबाइल / ईमेल: [Mobile/Email]',
      'BPL: ${bpl ? 'हाँ' : 'नहीं'}',
      '',
      'दिनांक: $d',
      'स्थान: [Place]',
      'हस्ताक्षर: ____________',
    ].join('\n');
  }
  return [
    'To,',
    pioAddress(w, 'en'),
    '',
    'Subject: Application for information under Section 6(1) of the Right to Information Act, 2005.',
    '',
    'Sir/Madam,',
    'I request the following information under Section 6(1) of the Right to Information Act, 2005, about the work described below:',
    '',
    ...facts,
    '',
    'Information sought:',
    qs,
    '',
    if (per != null) 'Period of information: $per',
    if (per != null) '',
    bpl
        ? 'I belong to the Below Poverty Line (BPL) category and am exempt from the fee. A copy of my BPL proof is attached.'
        : 'The application fee of Rs 10 has been paid / is enclosed.',
    'Please provide the information within the 30 days prescribed by the Act. If any part relates to another public authority, kindly transfer it under Section 6(3).',
    '',
    'Applicant name: [Applicant Name]',
    'Address: [Address]',
    'Mobile / Email: [Mobile/Email]',
    'BPL: ${bpl ? 'Yes' : 'No'}',
    '',
    'Date: $d',
    'Place: [Place]',
    'Signature: ____________',
  ].join('\n');
}

// ------------------------------------------------------------------ My RTIs tracker

const rtiStatuses = ['Drafted', 'Filed', 'Reply received', 'First appeal', 'Second appeal'];

class RtiRecord {
  final String id;
  final String workId;
  final String workTitle;
  final String language;
  final List<int> questions;
  final String text;
  final String status;
  final DateTime createdAt;
  final DateTime? filedOn;
  final DateTime? firstAppealOn;

  const RtiRecord({
    required this.id,
    required this.workId,
    required this.workTitle,
    required this.language,
    required this.questions,
    required this.text,
    required this.status,
    required this.createdAt,
    this.filedOn,
    this.firstAppealOn,
  });

  /// PIO must reply within 30 days of filing.
  DateTime? get replyDue => filedOn?.add(const Duration(days: 30));

  /// First appeal: within 30 days of the reply due date (no reply) / unsatisfactory reply.
  DateTime? get firstAppealDue => replyDue?.add(const Duration(days: 30));

  /// Second appeal to RSIC within 90 days of when the First Appellate Officer's decision was due
  /// (30 days after the first appeal). Conservative (earliest) estimate.
  DateTime? get secondAppealDue => firstAppealOn?.add(const Duration(days: 30 + 90));

  /// The next deadline that matters for the current status.
  DateTime? get nextDeadline => switch (status) {
        'Filed' => replyDue,
        'Reply received' => firstAppealDue,
        'First appeal' => secondAppealDue,
        _ => null,
      };

  RtiRecord copyWith({String? status, DateTime? filedOn, DateTime? firstAppealOn, String? text}) => RtiRecord(
        id: id,
        workId: workId,
        workTitle: workTitle,
        language: language,
        questions: questions,
        text: text ?? this.text,
        status: status ?? this.status,
        createdAt: createdAt,
        filedOn: filedOn ?? this.filedOn,
        firstAppealOn: firstAppealOn ?? this.firstAppealOn,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'work_id': workId,
        'work_title': workTitle,
        'language': language,
        'questions': questions,
        'text': text,
        'status': status,
        'created_at': createdAt.toIso8601String(),
        'filed_on': filedOn?.toIso8601String(),
        'first_appeal_on': firstAppealOn?.toIso8601String(),
        'reply_due': replyDue?.toIso8601String(),
        'appeal_due': (status == 'First appeal' ? secondAppealDue : firstAppealDue)?.toIso8601String(),
      };

  factory RtiRecord.fromJson(Map<String, dynamic> j) => RtiRecord(
        id: j['id'] as String,
        workId: (j['work_id'] ?? '') as String,
        workTitle: (j['work_title'] ?? '') as String,
        language: (j['language'] ?? 'hi') as String,
        questions: ((j['questions'] as List?) ?? const []).map((e) => e as int).toList(),
        text: (j['text'] ?? '') as String,
        status: (j['status'] ?? 'Drafted') as String,
        createdAt: DateTime.tryParse((j['created_at'] ?? '') as String) ?? DateTime.now(),
        filedOn: DateTime.tryParse((j['filed_on'] ?? '') as String),
        firstAppealOn: DateTime.tryParse((j['first_appeal_on'] ?? '') as String),
      );
}

/// Deadline state for reminders: overdue, due within [soonDays], or fine.
enum DeadlineState { none, ok, soon, overdue }

DeadlineState deadlineState(RtiRecord r, DateTime today, {int soonDays = 3}) {
  final d = r.nextDeadline;
  if (d == null) return DeadlineState.none;
  final days = DateTime(d.year, d.month, d.day).difference(DateTime(today.year, today.month, today.day)).inDays;
  if (days < 0) return DeadlineState.overdue;
  if (days <= soonDays) return DeadlineState.soon;
  return DeadlineState.ok;
}
