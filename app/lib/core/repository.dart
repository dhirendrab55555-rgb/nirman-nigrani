import 'package:dio/dio.dart';

import 'config.dart';
import 'models.dart';
import 'storage.dart';

class DataUnavailable implements Exception {
  final String message;
  DataUnavailable(this.message);
  @override
  String toString() => message;
}

/// Reads public data from Supabase (preferred) or a static bundle host, and keeps an
/// offline copy of every district the user opens (spec 5: cache district data offline).
class Repository {
  final Dio _dio;

  Repository([Dio? dio])
      : _dio = dio ??
            Dio(BaseOptions(
              connectTimeout: const Duration(seconds: 20),
              receiveTimeout: const Duration(seconds: 60),
              headers: AppConfig.hasSupabase
                  ? {'apikey': AppConfig.supabaseAnonKey, 'Authorization': 'Bearer ${AppConfig.supabaseAnonKey}'}
                  : null,
            ));

  String get _rest => '${AppConfig.supabaseUrl}/rest/v1';

  Future<List<Map<String, dynamic>>> _select(String table, Map<String, String> query) async {
    final out = <Map<String, dynamic>>[];
    const page = 1000;
    for (var from = 0;; from += page) {
      final r = await _dio.get<List<dynamic>>('$_rest/$table',
          queryParameters: query, options: Options(headers: {'Range': '$from-${from + page - 1}', 'Range-Unit': 'items'}));
      final rows = (r.data ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
      out.addAll(rows);
      if (rows.length < page) break;
    }
    return out;
  }

  // ------------------------------------------------------------------ regions

  Future<List<Region>> _regions(String cacheKey, Future<List<Map<String, dynamic>>> Function() load) async {
    try {
      final rows = await load();
      await Storage.writeJson(Storage.cache, cacheKey, {'rows': rows});
      return rows.map(Region.fromJson).toList();
    } catch (_) {
      final cached = Storage.readJson(Storage.cache, cacheKey);
      if (cached != null) {
        return (cached['rows'] as List).map((e) => Region.fromJson(Map<String, dynamic>.from(e as Map))).toList();
      }
      rethrow;
    }
  }

  Future<List<Region>> districts() {
    if (AppConfig.hasSupabase) {
      return _regions('districts', () => _select('district', {'select': 'id,lgd_code,name_en,name_hi', 'order': 'name_en'}));
    }
    if (AppConfig.hasBundle) {
      return _regions('districts', () async {
        final r = await _dio.get<Map<String, dynamic>>('${AppConfig.bundleBaseUrl}/index.json');
        return ((r.data?['districts'] as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
      });
    }
    throw DataUnavailable('not_configured');
  }

  Future<List<Region>> subdistricts(String districtId) {
    if (!AppConfig.hasSupabase) return Future.value(const []);
    return _regions('sub_$districtId', () => _select('subdistrict', {
          'select': 'id,lgd_code,name_en,name_hi',
          'district_id': 'eq.$districtId',
          'order': 'name_en',
        }));
  }

  Future<List<Region>> places(String subdistrictId) {
    if (!AppConfig.hasSupabase) return Future.value(const []);
    return _regions('places_$subdistrictId', () => _select('place', {
          'select': 'id,lgd_code,name_en,name_hi',
          'subdistrict_id': 'eq.$subdistrictId',
          'order': 'name_en',
        }));
  }

  // ------------------------------------------------------------------ district data

  Future<DistrictData> district(Region d) async {
    final key = 'district_${d.id}';
    try {
      final data = AppConfig.hasSupabase ? await _districtFromSupabase(d) : await _districtFromBundle(d);
      await Storage.writeJson(Storage.cache, key, data.toJson());
      return data;
    } catch (e) {
      final cached = Storage.readJson(Storage.cache, key);
      if (cached != null) return DistrictData.fromBundle(cached, fromCache: true);
      if (!AppConfig.hasAnySource) throw DataUnavailable('not_configured');
      throw DataUnavailable('error');
    }
  }

  Future<DistrictData> _districtFromSupabase(Region d) async {
    final works = await _select('work_public', {'select': '*', 'district_id': 'eq.${d.id}', 'order': 'nit_date.desc.nullslast'});
    final flags = await _select('flag_public', {'select': '*', 'district_id': 'eq.${d.id}'});
    final ids = works.map((w) => w['contractor_id']).whereType<String>().toSet().toList();
    final contractors = <Map<String, dynamic>>[];
    for (var i = 0; i < ids.length; i += 100) {
      final chunk = ids.sublist(i, i + 100 > ids.length ? ids.length : i + 100);
      contractors.addAll(await _select('contractor', {'select': '*', 'id': 'in.(${chunk.map((e) => '"$e"').join(',')})'}));
    }
    final meta = await _select('refresh_meta', {'select': 'value', 'key': 'eq.last_refresh'});
    return DistrictData.fromBundle({
      'district': d.id,
      'fetched_at': DateTime.now().toIso8601String(),
      'generated_at': meta.isNotEmpty ? meta.first['value'] : null,
      'works': works,
      'contractors': contractors,
      'flags': flags,
    });
  }

  Future<DistrictData> _districtFromBundle(Region d) async {
    final r = await _dio.get<Map<String, dynamic>>('${AppConfig.bundleBaseUrl}/${Uri.encodeComponent(d.nameEn)}.json');
    final j = Map<String, dynamic>.from(r.data ?? const {});
    j['fetched_at'] = DateTime.now().toIso8601String();
    j['district'] = d.id;
    return DistrictData.fromBundle(j);
  }

  // ------------------------------------------------------------------ AI (server-side only)

  Future<String?> explainFlags(List<RedFlag> flags, String lang) async {
    if (!AppConfig.aiAvailable || flags.isEmpty) return null;
    final r = await _dio.post<Map<String, dynamic>>('${AppConfig.supabaseUrl}/functions/v1/explain_flags',
        data: {'flags': flags.map((f) => f.toJson()).toList(), 'language': lang});
    return r.data?['text'] as String?;
  }

  Future<String?> aiRtiDraft({
    required Map<String, dynamic> work,
    required List<String> questions,
    required String lang,
    required bool bpl,
    String? period,
  }) async {
    if (!AppConfig.aiAvailable) return null;
    try {
      final r = await _dio.post<Map<String, dynamic>>('${AppConfig.supabaseUrl}/functions/v1/rti_draft', data: {
        'work': work,
        'questions': questions,
        'language': lang,
        'fee_mode': bpl ? 'bpl' : 'fee',
        'period': period,
      });
      return r.data?['text'] as String?;
    } on DioException {
      return null; // safety check failed or network: caller falls back to the local template
    }
  }
}
