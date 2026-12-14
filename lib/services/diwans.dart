import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data.dart';

/// Whole diwans kept on the store (Cloudflare), not inside the app and not in Firestore.
/// A phone reads each diwan once and keeps it; after that it opens from the phone, with no internet.
/// Once a day it asks the store's small list whether a diwan was added or corrected.
class Diwans {
  static const store = 'https://muntaqayat-store.www774475437.workers.dev/diwan';
  static const _seen = 'diwansSeen', _at = 'diwansAt';

  static Future<Directory?> _dir() async {
    if (kIsWeb) return null;
    final d = Directory('${(await getApplicationSupportDirectory()).path}/diwan');
    if (!d.existsSync()) d.createSync(recursive: true);
    return d;
  }

  /// What the phone already keeps: read before the first page shows, so the poems are there at once.
  static Future<void> load() async {
    try {
      final p = await SharedPreferences.getInstance();
      final seen = (jsonDecode(p.getString(_seen) ?? '{}') as Map).cast<String, dynamic>();
      final d = await _dir();
      if (d == null) return;
      for (final e in seen.entries) {
        final f = File('${d.path}/${e.key}.json');
        if (!f.existsSync()) continue;
        Library.addDiwan('${(e.value as Map)['title']}', jsonDecode(await f.readAsString()) as Map<String, dynamic>);
      }
    } catch (_) {}
  }

  /// Fetches what is new: a diwan the phone has not got, or one whose number on the store went up.
  static Future<void> sync() async {
    try {
      final p = await SharedPreferences.getInstance();
      final now = DateTime.now().millisecondsSinceEpoch;
      final seen = (jsonDecode(p.getString(_seen) ?? '{}') as Map).cast<String, dynamic>();
      final d = await _dir();
      final missing = d != null && seen.keys.any((k) => !File('${d.path}/$k.json').existsSync());
      if (!kIsWeb && seen.isNotEmpty && !missing && now - (p.getInt(_at) ?? 0) < 24 * 3600 * 1000) return;
      final r = await http.get(Uri.parse('$store/index.json')).timeout(const Duration(seconds: 20));
      if (r.statusCode != 200) return;
      final list = (jsonDecode(utf8.decode(r.bodyBytes)) as Map)['diwans'] as List;
      var changed = false;
      for (final x in list) {
        final m = (x as Map).cast<String, dynamic>();
        final id = '${m['id']}';
        if (!RegExp(r'^[a-z0-9_-]+$').hasMatch(id)) continue;
        final have = seen[id] as Map?;
        final f = d == null ? null : File('${d.path}/$id.json');
        if (!kIsWeb && have != null && have['v'] == m['v'] && f != null && f.existsSync()) continue;
        final g = await http.get(Uri.parse('$store/$id.json')).timeout(const Duration(seconds: 60));
        if (g.statusCode != 200) continue;
        final text = utf8.decode(g.bodyBytes);
        final j = jsonDecode(text) as Map<String, dynamic>;
        if (f != null) await f.writeAsString(text);
        Library.addDiwan('${m['title']}', j);
        seen[id] = {'v': m['v'], 'title': m['title']};
        changed = true;
      }
      await p.setString(_seen, jsonEncode(seen));
      await p.setInt(_at, now);
      if (changed) {
        Library.refresh();
        Store.i.touch();
      }
    } catch (_) {}
  }
}
