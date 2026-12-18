import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Public like counts of poems.
/// A like is counted on the phone at once. The changes are sent together, in one batch,
/// every three hours while the app is open, and the new totals come back with it.
/// So a member's like shows on his own screen at once, and on others' screens at the next batch.
class LikeCounts extends ChangeNotifier {
  static final LikeCounts i = LikeCounts._();
  LikeCounts._();

  static const period = Duration(hours: 3);
  static const _maxWatched = 200;

  /// Changes not yet sent, poem id → +1 or -1 (summed).
  final Map<String, int> _pending = {};

  /// Last totals read from the server.
  final Map<String, int> _totals = {};

  /// Poems on screen or liked, whose totals are read at each batch.
  final List<String> _watched = [];

  /// Ids this member has liked (verses of scholars' citations, etc.).
  final Set<String> _liked = {};

  SharedPreferences? _p;
  Timer? _timer;
  bool _sending = false;

  Future<void> load() async {
    _p = await SharedPreferences.getInstance();
    final raw = _p!.getString('likeDelta');
    if (raw != null) {
      final m = jsonDecode(raw) as Map<String, dynamic>;
      m.forEach((k, v) => _pending[k] = (v as num).toInt());
    }
    _liked.addAll(_p!.getStringList('likedIds') ?? []);
    final last = _p!.getInt('likeLast') ?? 0;
    final due = DateTime.now().millisecondsSinceEpoch - last >= period.inMilliseconds;
    _timer = Timer.periodic(period, (_) => flush());
    if (due && _pending.isNotEmpty) flush();
  }

  /// Number to show: the last total from the server, plus this member's own unsent likes.
  int count(String id) => (_totals[id] ?? 0) + (_pending[id] ?? 0);

  /// Called when a like is pressed or taken back.
  void add(String id, bool on) {
    _pending[id] = (_pending[id] ?? 0) + (on ? 1 : -1);
    if (_pending[id] == 0) _pending.remove(id);
    _save();
    notifyListeners();
  }

  bool liked(String id) => _liked.contains(id);

  /// Press or take back a like on [id], and keep the member's own state.
  void toggle(String id) {
    final on = !_liked.contains(id);
    on ? _liked.add(id) : _liked.remove(id);
    _p?.setStringList('likedIds', _liked.toList());
    add(id, on);
  }

  /// Makes sure this poem's total is read at the next batch.
  void watch(String id) {
    if (_watched.contains(id)) return;
    _watched.add(id);
    if (_watched.length > _maxWatched) _watched.removeAt(0);
  }

  Future<void> flush() async {
    final p = _p;
    if (p == null || _sending) return;
    _sending = true;
    final sent = Map<String, int>.from(_pending);
    try {
      final db = FirebaseFirestore.instance;
      if (sent.isNotEmpty) {
        final batch = db.batch();
        sent.forEach((id, d) => batch.set(db.collection('likeCounts').doc(id), {'n': FieldValue.increment(d)}, SetOptions(merge: true)));
        await batch.commit();
        // Remove only what was sent; likes pressed during the send stay pending.
        sent.forEach((id, d) {
          final left = (_pending[id] ?? 0) - d;
          if (left == 0) {
            _pending.remove(id);
          } else {
            _pending[id] = left;
          }
        });
      }
      final ids = {..._watched, ...sent.keys}.toList();
      final snaps = await Future.wait(ids.map((id) => db.collection('likeCounts').doc(id).get()));
      for (var k = 0; k < ids.length; k++) {
        _totals[ids[k]] = ((snaps[k].data()?['n']) as num? ?? 0).toInt();
      }
      await p.setInt('likeLast', DateTime.now().millisecondsSinceEpoch);
    } catch (_) {
      // No network or no permission: keep the likes pending and try at the next batch.
    } finally {
      _save();
      _sending = false;
      notifyListeners();
    }
  }

  /// How many times a piece was opened. Its record is read at most once a day on this phone
  /// (kept between runs), and a reader's first opening is sent with the likes' batch.
  int views(String id) => count('v$id');

  Future<void> seeViews(String id, {required bool first}) async {
    final p = _p;
    if (p == null) return;
    final key = 'v$id';
    if (first) add(key, true);
    Map<String, dynamic> kept = {};
    try {
      kept = jsonDecode(p.getString('viewTotals') ?? '{}') as Map<String, dynamic>;
    } catch (_) {}
    final day = DateTime.now().millisecondsSinceEpoch ~/ 86400000;
    final had = kept[key];
    if (had is List && had.length == 2) {
      _totals[key] = (had[0] as num).toInt();
      if (had[1] == day) {
        notifyListeners();
        return;
      }
    }
    try {
      final s = await FirebaseFirestore.instance.collection('likeCounts').doc(key).get();
      _totals[key] = ((s.data()?['n']) as num? ?? 0).toInt();
      kept[key] = [_totals[key], day];
      if (kept.length > 400) kept.remove(kept.keys.first);
      await p.setString('viewTotals', jsonEncode(kept));
    } catch (_) {
      // no network: the number kept from before stays
    }
    notifyListeners();
  }

  /// The totals of a few records, read once (yesterday's vote).
  Future<Map<String, int>?> read(List<String> ids) async {
    try {
      final db = FirebaseFirestore.instance;
      final snaps = await Future.wait(ids.map((id) => db.collection('likeCounts').doc(id).get()));
      return {for (var k = 0; k < ids.length; k++) ids[k]: ((snaps[k].data()?['n']) as num? ?? 0).toInt()};
    } catch (_) {
      return null;
    }
  }

  void _save() {
    _p?.setString('likeDelta', jsonEncode(_pending));
  }
}
