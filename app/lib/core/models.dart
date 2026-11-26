// Plain models parsed from Supabase views (work_public, flag_public, contractor)
// or from the pipeline's app_bundle.json. No code generation needed.

double? _num(dynamic v) => v == null ? null : (v is num ? v.toDouble() : double.tryParse(v.toString()));
int? _int(dynamic v) => v == null ? null : (v is int ? v : int.tryParse(v.toString()));
DateTime? _date(dynamic v) => v == null ? null : DateTime.tryParse(v.toString());
String? _str(dynamic v) => v?.toString();

class Region {
  final String id;
  final String nameEn;
  final String? nameHi;
  final String? lgdCode;
  const Region({required this.id, required this.nameEn, this.nameHi, this.lgdCode});

  factory Region.fromJson(Map<String, dynamic> j) => Region(
        id: j['id'].toString(),
        nameEn: (j['name_en'] ?? '').toString(),
        nameHi: _str(j['name_hi']),
        lgdCode: _str(j['lgd_code']),
      );
  Map<String, dynamic> toJson() => {'id': id, 'name_en': nameEn, 'name_hi': nameHi, 'lgd_code': lgdCode};
  String label(String lang) => lang == 'hi' && (nameHi?.isNotEmpty ?? false) ? nameHi! : nameEn;
}

class Work {
  final String id;
  final String source;
  final String sourceUrl;
  final List<String> extraSourceUrls;
  final String? tenderId;
  final String? nitRef;
  final String title;
  final String? department;
  final String? divisionName;
  final String? orgChain;
  final String? districtName;
  final String? districtId;
  final String? subdistrictId;
  final String? placeId;
  final String? placeName;
  final String? placeNameHi;
  final double? placeConfidence;
  final String? category;
  final double? estimatedValue;
  final double? awardedValue;
  final double? revisedValue;
  final DateTime? nitDate;
  final DateTime? bidOpenDate;
  final DateTime? awardDate;
  final DateTime? stipulatedEndDate;
  final DateTime? actualEndDate;
  final String status;
  final String? contractorId;
  final String? contractorName;
  final int? numBids;
  final DateTime? lastSeenAt;
  final Map<String, dynamic> raw;

  Work({
    required this.id,
    required this.source,
    required this.sourceUrl,
    required this.extraSourceUrls,
    required this.title,
    required this.status,
    required this.raw,
    this.tenderId,
    this.nitRef,
    this.department,
    this.divisionName,
    this.orgChain,
    this.districtName,
    this.districtId,
    this.subdistrictId,
    this.placeId,
    this.placeName,
    this.placeNameHi,
    this.placeConfidence,
    this.category,
    this.estimatedValue,
    this.awardedValue,
    this.revisedValue,
    this.nitDate,
    this.bidOpenDate,
    this.awardDate,
    this.stipulatedEndDate,
    this.actualEndDate,
    this.contractorId,
    this.contractorName,
    this.numBids,
    this.lastSeenAt,
  });

  factory Work.fromJson(Map<String, dynamic> j) => Work(
        id: j['id'].toString(),
        source: (j['source'] ?? '').toString(),
        sourceUrl: (j['source_url'] ?? '').toString(),
        extraSourceUrls: ((j['extra_source_urls'] as List?) ?? const []).map((e) => e.toString()).toList(),
        tenderId: _str(j['tender_id']),
        nitRef: _str(j['nit_ref']),
        title: (j['title'] ?? '').toString(),
        department: _str(j['department']),
        divisionName: _str(j['division_name']),
        orgChain: _str(j['org_chain']),
        districtName: _str(j['district']),
        districtId: _str(j['district_id']),
        subdistrictId: _str(j['subdistrict_id']),
        placeId: _str(j['place_id']),
        placeName: _str(j['place_name']),
        placeNameHi: _str(j['place_name_hi']),
        placeConfidence: _num(j['place_confidence']),
        category: _str(j['category']),
        estimatedValue: _num(j['estimated_value']),
        awardedValue: _num(j['awarded_value']),
        revisedValue: _num(j['revised_value']),
        nitDate: _date(j['nit_date']),
        bidOpenDate: _date(j['bid_open_date']),
        awardDate: _date(j['award_date']),
        stipulatedEndDate: _date(j['stipulated_end_date']),
        actualEndDate: _date(j['actual_end_date']),
        status: (j['status'] ?? 'Tendered').toString(),
        contractorId: _str(j['contractor_id']),
        contractorName: _str(j['contractor_name']),
        numBids: _int(j['num_bids']),
        lastSeenAt: _date(j['last_seen_at']),
        raw: j,
      );

  Map<String, dynamic> toJson() => raw;

  double? get value => revisedValue ?? awardedValue ?? estimatedValue;

  /// Days past stipulated completion (0 when not delayed).
  int daysDelayed(DateTime today) {
    final end = stipulatedEndDate;
    if (end == null || status == 'Completed' || status == 'Cancelled') return 0;
    final d = today.difference(end).inDays;
    return d > 0 ? d : 0;
  }

  /// Facts only, for the RTI draft / AI input (no personal data).
  Map<String, dynamic> factsForRti() => {
        'id': id,
        'title': title,
        'tender_id': tenderId,
        'nit_ref': nitRef,
        'department': department,
        'division_name': divisionName,
        'org_chain': orgChain,
        'district': districtName,
        'place_name': placeName,
        'estimated_value': estimatedValue,
        'awarded_value': awardedValue,
        'revised_value': revisedValue,
        'nit_date': raw['nit_date'],
        'award_date': raw['award_date'],
        'stipulated_end_date': raw['stipulated_end_date'],
        'actual_end_date': raw['actual_end_date'],
        'status': status,
        'contractor_name': contractorName,
        'source_url': sourceUrl,
      }..removeWhere((k, v) => v == null);
}

class Contractor {
  final String id;
  final String displayName;
  final String? registrationNo;
  final String? klass;
  final String? district;
  final bool debarred;
  final String? debarSourceUrl;
  final String? sourceUrl;

  const Contractor({
    required this.id,
    required this.displayName,
    this.registrationNo,
    this.klass,
    this.district,
    this.debarred = false,
    this.debarSourceUrl,
    this.sourceUrl,
  });

  factory Contractor.fromJson(Map<String, dynamic> j) => Contractor(
        id: j['id'].toString(),
        displayName: (j['display_name'] ?? j['normalised_name'] ?? '').toString(),
        registrationNo: _str(j['registration_no']),
        klass: _str(j['class']),
        district: _str(j['district'] ?? j['district_id']),
        debarred: j['debarred'] == true,
        debarSourceUrl: _str(j['debar_source_url']),
        sourceUrl: _str(j['source_url']),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'display_name': displayName,
        'registration_no': registrationNo,
        'class': klass,
        'district': district,
        'debarred': debarred,
        'debar_source_url': debarSourceUrl,
        'source_url': sourceUrl,
      };
}

class RedFlag {
  final String id;
  final String? workId;
  final String? contractorId;
  final String code;
  final String severity;
  final String reasonEn;
  final String reasonHi;

  const RedFlag({
    required this.id,
    required this.code,
    required this.severity,
    required this.reasonEn,
    required this.reasonHi,
    this.workId,
    this.contractorId,
  });

  factory RedFlag.fromJson(Map<String, dynamic> j) => RedFlag(
        id: j['id'].toString(),
        workId: _str(j['work_id']),
        contractorId: _str(j['contractor_id']),
        code: (j['code'] ?? '').toString(),
        severity: (j['severity'] ?? 'low').toString(),
        reasonEn: (j['reason_en'] ?? '').toString(),
        reasonHi: (j['reason_hi'] ?? '').toString(),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'work_id': workId,
        'contractor_id': contractorId,
        'code': code,
        'severity': severity,
        'reason_en': reasonEn,
        'reason_hi': reasonHi,
      };

  String reason(String lang) => lang == 'hi' ? reasonHi : reasonEn;
}

/// One district's cached data set.
class DistrictData {
  final String districtKey;
  final DateTime fetchedAt;
  final DateTime? generatedAt;
  final List<Work> works;
  final Map<String, Contractor> contractors;
  final List<RedFlag> flags;
  final bool fromCache;

  DistrictData({
    required this.districtKey,
    required this.fetchedAt,
    required this.works,
    required this.contractors,
    required this.flags,
    this.generatedAt,
    this.fromCache = false,
  });

  List<RedFlag> flagsFor(String workId) => flags.where((f) => f.workId == workId).toList();

  Map<String, dynamic> toJson() => {
        'district': districtKey,
        'fetched_at': fetchedAt.toIso8601String(),
        'generated_at': generatedAt?.toIso8601String(),
        'works': works.map((w) => w.toJson()).toList(),
        'contractors': contractors.values.map((c) => c.toJson()).toList(),
        'flags': flags.map((f) => f.toJson()).toList(),
      };

  factory DistrictData.fromBundle(Map<String, dynamic> j, {bool fromCache = false}) => DistrictData(
        districtKey: (j['district'] ?? '').toString(),
        fetchedAt: DateTime.tryParse((j['fetched_at'] ?? '').toString()) ?? DateTime.now(),
        generatedAt: DateTime.tryParse((j['generated_at'] ?? '').toString()),
        works: ((j['works'] as List?) ?? const []).map((e) => Work.fromJson(Map<String, dynamic>.from(e as Map))).toList(),
        contractors: {
          for (final c in ((j['contractors'] as List?) ?? const []))
            (c as Map)['id'].toString(): Contractor.fromJson(Map<String, dynamic>.from(c)),
        },
        flags: ((j['flags'] as List?) ?? const []).map((e) => RedFlag.fromJson(Map<String, dynamic>.from(e as Map))).toList(),
        fromCache: fromCache,
      );
}
