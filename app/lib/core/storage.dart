import 'dart:convert';

import 'package:hive_flutter/hive_flutter.dart';

/// Hive boxes (no code generation: values are JSON strings / primitives).
class Storage {
  static const settingsBox = 'settings';
  static const cacheBox = 'cache';
  static const rtiBox = 'rtis';

  static Future<void> init() async {
    await Hive.initFlutter('nirman_nigrani');
    await Hive.openBox(settingsBox);
    await Hive.openBox(cacheBox);
    await Hive.openBox(rtiBox);
  }

  static Box get settings => Hive.box(settingsBox);
  static Box get cache => Hive.box(cacheBox);
  static Box get rtis => Hive.box(rtiBox);

  static Map<String, dynamic>? readJson(Box box, String key) {
    final v = box.get(key);
    if (v is! String) return null;
    try {
      return Map<String, dynamic>.from(jsonDecode(v) as Map);
    } catch (_) {
      return null;
    }
  }

  static Future<void> writeJson(Box box, String key, Object value) => box.put(key, jsonEncode(value));
}
