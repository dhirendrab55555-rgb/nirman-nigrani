import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/rti/rti_logic.dart';
import 'models.dart';
import 'repository.dart';
import 'storage.dart';
import 'strings.dart';

// ------------------------------------------------------------------ settings

class Settings {
  final String lang;
  final bool onboarded;
  final Region? district;
  final Region? tehsil;
  final Region? town;
  const Settings({this.lang = 'hi', this.onboarded = false, this.district, this.tehsil, this.town});
}

Region? _region(dynamic v) {
  if (v is! String) return null;
  try {
    return Region.fromJson(Map<String, dynamic>.from(jsonDecode(v) as Map));
  } catch (_) {
    return null;
  }
}

class SettingsNotifier extends Notifier<Settings> {
  @override
  Settings build() {
    final b = Storage.settings;
    return Settings(
      lang: (b.get('lang') as String?) ?? 'hi', // Hindi is the default (spec 1.3)
      onboarded: (b.get('onboarded') as bool?) ?? false,
      district: _region(b.get('district')),
      tehsil: _region(b.get('tehsil')),
      town: _region(b.get('town')),
    );
  }

  Future<void> setLang(String lang) async {
    await Storage.settings.put('lang', lang);
    state = Settings(lang: lang, onboarded: state.onboarded, district: state.district, tehsil: state.tehsil, town: state.town);
  }

  Future<void> finishOnboarding() async {
    await Storage.settings.put('onboarded', true);
    state = Settings(lang: state.lang, onboarded: true, district: state.district, tehsil: state.tehsil, town: state.town);
  }

  /// Remember the last choice (spec 9.2). Changing a higher level clears the lower ones.
  Future<void> select({Region? district, Region? tehsil, Region? town, int level = 0}) async {
    final b = Storage.settings;
    Region? d = state.district, t = state.tehsil, w = state.town;
    if (level == 0) {
      d = district;
      t = null;
      w = null;
    } else if (level == 1) {
      t = tehsil;
      w = null;
    } else {
      w = town;
    }
    for (final e in {'district': d, 'tehsil': t, 'town': w}.entries) {
      if (e.value == null) {
        await b.delete(e.key);
      } else {
        await b.put(e.key, jsonEncode(e.value!.toJson()));
      }
    }
    state = Settings(lang: state.lang, onboarded: state.onboarded, district: d, tehsil: t, town: w);
  }
}

final settingsProvider = NotifierProvider<SettingsNotifier, Settings>(SettingsNotifier.new);
final stringsProvider = Provider<S>((ref) => S(ref.watch(settingsProvider).lang));

// ------------------------------------------------------------------ data

final repositoryProvider = Provider<Repository>((ref) => Repository());

final districtsProvider = FutureProvider<List<Region>>((ref) => ref.watch(repositoryProvider).districts());

final subdistrictsProvider =
    FutureProvider.family<List<Region>, String>((ref, districtId) => ref.watch(repositoryProvider).subdistricts(districtId));

final placesProvider =
    FutureProvider.family<List<Region>, String>((ref, subId) => ref.watch(repositoryProvider).places(subId));

final districtDataProvider = FutureProvider<DistrictData?>((ref) async {
  final d = ref.watch(settingsProvider.select((s) => s.district));
  if (d == null) return null;
  return ref.watch(repositoryProvider).district(d);
});

/// Works of the selected area (district / tehsil / town).
final areaWorksProvider = Provider<List<Work>>((ref) {
  final data = ref.watch(districtDataProvider).value;
  if (data == null) return const [];
  final s = ref.watch(settingsProvider);
  return data.works.where((w) {
    if (s.town != null) {
      return w.placeId == s.town!.id || (w.placeId == null && w.placeName?.toLowerCase() == s.town!.nameEn.toLowerCase());
    }
    if (s.tehsil != null) return w.subdistrictId == s.tehsil!.id;
    return true;
  }).toList();
});

// ------------------------------------------------------------------ My RTIs (local only)

class RtiStore extends Notifier<List<RtiRecord>> {
  @override
  List<RtiRecord> build() {
    final list = Storage.rtis.values
        .whereType<String>()
        .map((s) => RtiRecord.fromJson(Map<String, dynamic>.from(jsonDecode(s) as Map)))
        .toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return list;
  }

  Future<void> save(RtiRecord r) async {
    await Storage.rtis.put(r.id, jsonEncode(r.toJson()));
    state = build();
  }

  Future<void> delete(String id) async {
    await Storage.rtis.delete(id);
    state = build();
  }
}

final rtiStoreProvider = NotifierProvider<RtiStore, List<RtiRecord>>(RtiStore.new);
