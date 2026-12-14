import 'device.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data.dart';

typedef Doc = Map<String, dynamic>;

/// Accounts and shared data (Firebase project «muntaqayat»).
/// Every call is safe offline: it fails quietly and the app keeps working.
class Cloud extends ChangeNotifier {
  Cloud._();
  static final i = Cloud._();

  static const devEmail = 'www774475437@gmail.com';
  static const _webClient = '581548975960-gohqhrnvuu7o9ukiiulhu4b8bm66rp26.apps.googleusercontent.com';
  static const _key = 'AIzaSyDGy7PPhEtyp5J5PNn9f2waBwEblfD1Ntg';
  static const _web = FirebaseOptions(
    apiKey: _key,
    appId: '1:581548975960:web:321cc335d4bc68ae78e72d',
    messagingSenderId: '581548975960',
    projectId: 'muntaqayat',
    authDomain: 'muntaqayat.firebaseapp.com',
    storageBucket: 'muntaqayat.firebasestorage.app',
  );
  static const _android = FirebaseOptions(
    apiKey: _key,
    appId: '1:581548975960:android:41e1d8c25995696a78e72d',
    messagingSenderId: '581548975960',
    projectId: 'muntaqayat',
    storageBucket: 'muntaqayat.firebasestorage.app',
  );

  static const _iosClient = '581548975960-c9fut35d4qqov4qqe4pgs3mad1h8qam3.apps.googleusercontent.com';
  static const _ios = FirebaseOptions(
    apiKey: _key,
    appId: '1:581548975960:ios:9e3553fd9d33da2678e72d',
    messagingSenderId: '581548975960',
    projectId: 'muntaqayat',
    storageBucket: 'muntaqayat.firebasestorage.app',
    iosBundleId: 'com.muntaqayat.muntaqayat',
    iosClientId: _iosClient,
  );

  static String get signInLabel => onApple ? 'ادخل بحسابك' : 'ادخل بحساب جوجل';

  /// On an iPhone or iPad: «الدخول بحساب Apple» is offered beside Google.
  static bool get onApple => !kIsWeb && (defaultTargetPlatform == TargetPlatform.iOS || defaultTargetPlatform == TargetPlatform.macOS);

  bool ready = false;
  User? user;
  Doc profile = {};
  late SharedPreferences _p;
  Future<void>? _profileJob;
  Timer? _pushTimer;

  FirebaseFirestore get _db => FirebaseFirestore.instance;
  bool get signedIn => ready && user != null;
  bool get isDev => signedIn && user!.email == devEmail && user!.emailVerified;
  String get uid => user?.uid ?? '';
  String get publicId => '${profile['publicId'] ?? ''}';
  bool get banned => profile['banned'] == true;
  String get name {
    final n = '${profile['name'] ?? ''}'.trim();
    if (n.isNotEmpty) return n;
    final m = '${Store.i.majlis['name'] ?? ''}'.trim();
    if (m.isNotEmpty) return m;
    return (user?.displayName ?? '').trim().isEmpty ? 'قارئ' : user!.displayName!.trim();
  }

  static int get _now => DateTime.now().millisecondsSinceEpoch;

  Future<void> init() async {
    _p = await SharedPreferences.getInstance();
    try {
      await Firebase.initializeApp(options: kIsWeb ? _web : (onApple ? _ios : _android));
      ready = true;
      Store.cloudPush = _schedulePush;
      Store.isDevAccount = () => isDev;
      Store.cloudHidden = _hiddenChanged;
      Store.cloudFamous = _famousChanged;
      Store.cloudVerified = _verifiedChanged;
      Store.cloudBrowse = _browseChanged;
      FirebaseAuth.instance.authStateChanges().listen(_onUser);
      unawaited(pullConfig());
      _listenLive();
    } catch (_) {
      ready = false;
    }
    notifyListeners();
  }

  Future<void> _onUser(User? u) async {
    user = u;
    // Developer mode belongs to the developer's account only: off for anyone else on this device.
    if (!isDev) Store.i.setDeveloper(false);
    Store.i.accountChanged();
    if (u == null) {
      profile = {};
      Store.plusUser = false;
      notifyListeners();
      return;
    }
    await _ensureProfile();
    // Signing in as the developer opens nothing by itself: his tools stay out of sight
    // until he taps the version line fifteen times in the settings.
    if (isDev) await pullConfig(force: true);
    await _restore();
    unawaited(syncSoon());
    notifyListeners();
  }

  // ------------------------------------------------------------ sign in

  /// Returns an Arabic error text, or null when signed in.
  Future<String?> signIn({bool apple = false}) async {
    if (!ready) return 'تعذّر الاتصال بالخادم. تحقّق من الإنترنت ثم أعد فتح التطبيق.';
    try {
      if (apple) {
        // Apple's own sheet; the reader may hide his email, and the app asks for nothing else.
        await FirebaseAuth.instance.signInWithProvider(AppleAuthProvider()
          ..addScope('email')
          ..addScope('name'));
      } else if (kIsWeb) {
        // Always show the list of Google accounts to choose from.
        await FirebaseAuth.instance.signInWithPopup(GoogleAuthProvider()..setCustomParameters({'prompt': 'select_account'}));
      } else {
        final g = GoogleSignIn(clientId: onApple ? _iosClient : null, serverClientId: _webClient, scopes: const ['email']);
        try {
          await g.signOut();
        } catch (_) {}
        final acc = await g.signIn();
        if (acc == null) return 'أُلغي الدخول.';
        final a = await acc.authentication;
        await FirebaseAuth.instance.signInWithCredential(GoogleAuthProvider.credential(idToken: a.idToken, accessToken: a.accessToken));
      }
      user = FirebaseAuth.instance.currentUser;
      await _ensureProfile();
      notifyListeners();
      return user == null ? 'لم يكتمل الدخول.' : null;
    } catch (e) {
      if ('$e'.contains('canceled') || '$e'.contains('cancelled')) return 'أُلغي الدخول.';
      return 'تعذّر الدخول بحساب ${apple ? 'Apple' : 'جوجل'}.\n$e';
    }
  }

  /// «احذف حسابي»: everything of the reader that he may remove goes at once (his record, his
  /// personal number, what he published, his place on the board, his saved copy and his
  /// background), then the sign-in account itself. A note reaches the developer so that
  /// whatever could not be removed from the phone is removed by hand.
  Future<bool> requestDeletion() async {
    if (!signedIn) return false;
    final me = uid, pid = publicId;
    try {
      await _db.collection('messages').add({'uid': me, 'name': name, 'publicId': pid, 'text': 'طلب حذف الحساب وكل بياناته', 'kind': 'delete', 'reply': '', 'at': _now});
    } catch (_) {
      return false;
    }
    Future<void> tryIt(Future<void> Function() job) async {
      try {
        await job();
      } catch (_) {}
    }

    await tryIt(() async {
      final q = await _db.collection('quotes').where('uid', isEqualTo: me).limit(300).get();
      for (final d in q.docs) {
        await d.reference.delete();
      }
    });
    await tryIt(() => _db.collection('board').doc(me).delete());
    await tryIt(() => _db.collection('saves').doc(me).delete());
    await tryIt(() => _db.collection('backgrounds').doc(me).delete());
    await tryIt(() => _db.collection('forum_notes').doc(me).delete());
    if (pid.isNotEmpty) await tryIt(() => _db.collection('ids').doc(pid).delete());
    await tryIt(() => _db.collection('users').doc(me).delete());
    // the sign-in account itself (Apple or Google); it needs a fresh sign-in, else the developer removes it
    await tryIt(() => FirebaseAuth.instance.currentUser!.delete());
    await signOut();
    return true;
  }

  Future<void> signOut() async {
    try {
      await FirebaseAuth.instance.signOut();
      if (!kIsWeb) await GoogleSignIn().signOut();
    } catch (_) {}
  }

  Future<void> _ensureProfile() => _profileJob ??= _loadProfile().whenComplete(() => _profileJob = null);

  Future<void> _loadProfile() async {
    if (user == null) return;
    final cached = _p.getString('profile:$uid');
    if (cached != null) {
      profile = Map<String, dynamic>.from(jsonDecode(cached) as Map);
      Store.plusUser = plus || isDev;
      notifyListeners();
      // Refreshed from the server at most every six hours.
      if (_now - (_p.getInt('profileAt:$uid') ?? 0) < 6 * 3600 * 1000) return;
    }
    try {
      final ref = _db.collection('users').doc(uid);
      final snap = await ref.get();
      if (snap.exists) {
        profile = snap.data()!;
      } else {
        await _createProfile();
      }
      _cacheProfile();
      // The developer's account carries the golden mark for everyone to see.
      if (isDev && grants['dev'] != true) {
        await ref.update({'grants.dev': true});
        profile['grants'] = {...grants, 'dev': true};
        _cacheProfile();
      }
    } catch (_) {}
  }

  void _cacheProfile() {
    Store.plusUser = plus || isDev;
    _p.setString('profile:$uid', jsonEncode(profile));
    _p.setInt('profileAt:$uid', _now);
  }

  /// A fixed personal number of seven digits, unique among all readers.
  Future<void> _createProfile() async {
    final rnd = Random.secure();
    for (var attempt = 0; attempt < 8; attempt++) {
      final id = '${1000000 + rnd.nextInt(9000000)}';
      final idRef = _db.collection('ids').doc(id);
      final data = <String, dynamic>{
        'name': name,
        'publicId': id,
        'joined': _now,
        'joinedDay': Store.today,
        'lastDay': Store.today,
        'lastAt': _now,
      };
      try {
        final ok = await _db.runTransaction<bool>((tx) async {
          if ((await tx.get(idRef)).exists) return false;
          tx.set(idRef, {'uid': uid});
          tx.set(_db.collection('users').doc(uid), data);
          return true;
        });
        if (ok) {
          profile = data;
          return;
        }
      } catch (_) {
        return;
      }
    }
  }

  Future<bool> setName(String v) async {
    v = v.trim();
    if (v.isEmpty || !signedIn) return false;
    try {
      await _db.collection('users').doc(uid).update({'name': v});
      profile['name'] = v;
      _cacheProfile();
      notifyListeners();
      unawaited(pushBoard());
      return true;
    } catch (_) {
      return false;
    }
  }

  // ------------------------------------------------------------ daily sync (one write a day)

  Map<String, dynamic> get _days => (Store.i.majlis['days'] as Map<String, dynamic>?) ?? {};
  int _sum(int fromDay) {
    var s = 0;
    _days.forEach((k, v) {
      if ((int.tryParse(k) ?? 0) >= fromDay) s += ((v as List)[0] as num).toInt();
    });
    return s;
  }

  int get _weekStart => Store.today - ((DateTime.now().weekday + 1) % 7);
  int get _monthStart => Store.today - (DateTime.now().day - 1);
  int get _streak {
    var n = 0;
    var d = Store.today;
    if (_days['$d'] == null) d--;
    while (_days['$d'] != null) {
      n++;
      d--;
    }
    return n;
  }

  /// A phone id made once (a reinstall makes a new one).
  String get deviceId {
    var d = _p.getString('device');
    if (d == null) {
      d = '$_now${Random().nextInt(1 << 30)}';
      _p.setString('device', d);
    }
    return d;
  }

  /// Everything is kept on the phone first, then sent to the account at most
  /// four times a day (one slot every six hours), all at once.
  Future<void> syncSoon({bool force = false}) async {
    if (!signedIn || profile.isEmpty) return;
    // Never overwrite the saved copy before it was brought back to this phone.
    if (_p.getBool('restored:$uid') != true && '${profile['saveId'] ?? ''}'.isNotEmpty) return;
    final slot = '${Store.today}:${DateTime.now().hour ~/ 6}';
    if (!force && _p.getString('syncSlot:$uid') == slot) return;
    final s = Store.i;
    final data = <String, dynamic>{
      'lastDay': Store.today,
      'lastAt': _now,
      'likes': s.likes.length,
      'memo': s.memorized.values.fold<int>(0, (a, b) => a + b.length),
      'days': s.days.length,
      'points': _sum(0),
      'streak': _streak,
      'poets': s.followed.length,
      'device': deviceId,
      if ((_p.getInt('msgSeen:$uid') ?? 0) > 0) 'msgSeen': _p.getInt('msgSeen:$uid'),
    };
    try {
      // The full copy (likes, collections, memorised verses, levels) in one private document.
      final save = {'teacher': uid, 'students': <String>[], 'kind': 'save', 'data': jsonEncode(s.exportAll()), 'at': _now};
      var id = '${profile['saveId'] ?? ''}';
      if (id.isEmpty) {
        id = (await _db.collection('tests').add(save)).id;
        data['saveId'] = id;
      } else {
        await _db.collection('tests').doc(id).update({'data': save['data'], 'at': _now});
      }
      await _db.collection('users').doc(uid).update(data);
      profile.addAll(data);
      _cacheProfile();
      _p.setString('syncSlot:$uid', slot);
      _p.setBool('restored:$uid', true);
    } catch (_) {}
  }

  Future<void> dailySync() => syncSoon();

  /// On a new phone: bring back what the account saved, once.
  Future<void> _restore() async {
    if (!signedIn || _p.getBool('restored:$uid') == true) return;
    final id = '${profile['saveId'] ?? ''}';
    try {
      if (id.isEmpty) {
        // Maybe the cached profile is old: look once.
        final snap = await _db.collection('users').doc(uid).get();
        if (snap.exists) profile = snap.data()!;
        _cacheProfile();
      }
      final sid = '${profile['saveId'] ?? ''}';
      if (sid.isNotEmpty) {
        final doc = await _db.collection('tests').doc(sid).get();
        final raw = doc.data()?['data'];
        if (raw is String) {
          final m = Map<String, dynamic>.from(jsonDecode(raw) as Map);
          var cloudXp = 0;
          try {
            final days = (jsonDecode('${m['majlis'] ?? '{}'}') as Map)['days'] as Map? ?? {};
            for (final v in days.values) {
              cloudXp += ((v as List)[0] as num).toInt();
            }
          } catch (_) {}
          final localEmpty = Store.i.likes.isEmpty && Store.i.collections.isEmpty && _sum(0) == 0;
          if (localEmpty || cloudXp > _sum(0)) await Store.i.importAll(m);
        }
      }
      _p.setBool('restored:$uid', true);
    } catch (_) {}
  }

  // ------------------------------------------------------------ leaderboard

  List<String> get boardFields => ['w$_weekStart', 'm$_monthStart', 'total'];

  /// Sent after the daily challenge: one write a day.
  Future<void> pushBoard() async {
    if (!signedIn || banned) return;
    try {
      await _db.collection('board').doc(uid).set({
        'name': name,
        'publicId': publicId,
        'total': _sum(0),
        'w$_weekStart': _sum(_weekStart),
        'm$_monthStart': _sum(_monthStart),
        'streak': _streak,
        'titles': grants['titles'] ?? [],
        'at': _now,
      }, SetOptions(merge: true));
    } catch (_) {}
  }

  /// The top readers. Read from the server once a day for each range.
  Future<List<Doc>> board(int range, {bool refresh = false}) async {
    final field = boardFields[range];
    final key = 'board:$field';
    var list = <Doc>[];
    final cached = _p.getString(key);
    if (!refresh && cached != null && _p.getInt('$key:day') == Store.today) {
      list = [for (final x in jsonDecode(cached) as List) Map<String, dynamic>.from(x as Map)];
    } else if (ready) {
      try {
        final q = await _db.collection('board').orderBy(field, descending: true).limit(20).get();
        list = [
          for (final d in q.docs) {'uid': d.id, 'name': d.data()['name'], 'publicId': d.data()['publicId'], 'pts': d.data()[field], 'total': d.data()['total'], 'streak': d.data()['streak'], 'titles': d.data()['titles'] ?? []}
        ];
        _p.setString(key, jsonEncode(list));
        _p.setInt('$key:day', Store.today);
      } catch (_) {
        if (cached != null) list = [for (final x in jsonDecode(cached) as List) Map<String, dynamic>.from(x as Map)];
      }
    }
    // The reader's own row is always up to date.
    if (signedIn) {
      final mine = [_sum(_weekStart), _sum(_monthStart), _sum(0)][range];
      list.removeWhere((x) => x['uid'] == uid);
      if (mine > 0) list.add({'uid': uid, 'name': name, 'publicId': publicId, 'pts': mine, 'total': _sum(0), 'streak': _streak});
    }
    list.sort((a, b) => ((b['pts'] ?? 0) as num).compareTo((a['pts'] ?? 0) as num));
    return list;
  }

  /// Writes my own totals to the shared board. Only these numbers leave the device.
  Future<void> publishStats(Map<String, num> stats) async {
    if (!signedIn) return;
    try {
      await _db.collection('board').doc(uid).set({'name': name, 'publicId': publicId, ...stats}, SetOptions(merge: true));
    } catch (_) {}
  }

  /// One ranking by a single field. Read from the server once a day, like [board].
  Future<List<Doc>> statBoard(String field) async {
    final key = 'stat:$field';
    final cached = _p.getString(key);
    List<Doc> fromCache() => cached == null ? [] : [for (final x in jsonDecode(cached) as List) Map<String, dynamic>.from(x as Map)];
    if (cached != null && _p.getInt('$key:day') == Store.today) return fromCache();
    if (!ready) return fromCache();
    try {
      final q = await _db.collection('board').orderBy(field, descending: true).limit(20).get();
      final list = [
        for (final d in q.docs)
          if (((d.data()[field] ?? 0) as num) > 0) {'uid': d.id, 'name': d.data()['name'], 'publicId': d.data()['publicId'], 'v': d.data()[field]}
      ];
      await _p.setString(key, jsonEncode(list));
      await _p.setInt('$key:day', Store.today);
      return list;
    } catch (_) {
      return fromCache();
    }
  }

  /// Puts the reader's own fresh score into the saved ranking, which is read from the server
  /// only once a day, so he sees himself in it right after playing.
  Future<void> noteOwnStat(String field, num value) async {
    if (!signedIn || value <= 0) return;
    final key = 'stat:$field';
    final cached = _p.getString(key);
    final list = <Doc>[if (cached != null) for (final x in jsonDecode(cached) as List) Map<String, dynamic>.from(x as Map)];
    list.removeWhere((d) => d['uid'] == uid);
    list.add({'uid': uid, 'name': name, 'publicId': publicId, 'v': value});
    list.sort((x, y) => ((y['v'] ?? 0) as num).compareTo((x['v'] ?? 0) as num));
    await _p.setString(key, jsonEncode(list.take(20).toList()));
  }

  /// Counts one answered question of the proverb quiz and publishes the totals.
  Future<void> countQuizAnswer(bool correct) async {
    final a = (_p.getInt('quiz:answered') ?? 0) + 1;
    final c = (_p.getInt('quiz:correct') ?? 0) + (correct ? 1 : 0);
    await _p.setInt('quiz:answered', a);
    await _p.setInt('quiz:correct', c);
    await publishStats({'quizAnswered': a, 'quizCorrect': c});
  }

  // ------------------------------------------------------------ developer marks and settings (for everyone)

  Future<void> pullConfig({bool force = false}) async {
    if (!ready) return;
    if (!force && _now - (_p.getInt('cfgAt') ?? 0) < 6 * 3600 * 1000) return;
    try {
      final dirty = _p.getBool('cfgDirty') ?? false;
      if (dirty && isDev) {
        await _push();
        return;
      }
      final app = await _db.collection('config').doc('app').get();
      final marks = await _db.collection('config').doc('marks').get();
      // The corrections («تحرير») stand in a record of their own, so a supervisor's change is one small write.
      Map<String, dynamic>? edits;
      try {
        edits = _parseEdits(await _db.collection('config').doc('edits').get());
      } catch (_) {}
      _p.setInt('cfgAt', _now);
      if (!marks.exists && !app.exists) {
        if (isDev) await _push();
        return;
      }
      final a = app.data() ?? {}, m = marks.data() ?? {};
      if (app.exists) {
        _p.setStringList('bannedDevices', List<String>.from(a['bannedDevices'] as List? ?? []));
        _p.setString('mods', a['mods'] is String ? a['mods'] as String : '{}');
        _p.setString('modNames', a['modNames'] is String ? a['modNames'] as String : '{}');
        _p.setString('modx', a['modx'] is String ? a['modx'] as String : '{}');
        if (a['mutedReporters'] is List) _p.setStringList('mutedReporters', List<String>.from(a['mutedReporters'] as List));
        if (a['acceptedSharh'] is List) _p.setStringList('acceptedSharh', List<String>.from(a['acceptedSharh'] as List));
        if (a['ann'] is String) _p.setString('ann', a['ann'] as String);
        if (a['force'] is String) _p.setString('force', a['force'] as String);
      }
      if (marks.exists) Store.i.setModHidden(List<String>.from(m['modHidden'] as List? ?? []));
      if (marks.exists) Store.i.setModDaySkip([for (final x in m['daySkip'] as List? ?? const []) if (x is num) x.toInt()]);
      if (marks.exists) _takeHidBy(m['hidBy']);
      if (a['devUid'] is String) _p.setString('devUid', a['devUid'] as String);
      if (isDev && app.exists && a['devUid'] != uid) {
        _db.collection('config').doc('app').update({'devUid': uid}).then((_) {}, onError: (_) {});
      }
      Store.i.applyCloud(
        famous: marks.exists && m['famous'] is List ? List<String>.from(m['famous'] as List) : null,
        verified: marks.exists ? List<String>.from(m['verified'] as List? ?? []) : null,
        shShown: marks.exists && m['shShown'] is List ? List<String>.from(m['shShown'] as List) : null,
        shHidden: marks.exists && m['shHidden'] is List ? List<String>.from(m['shHidden'] as List) : null,
        hidden: marks.exists ? List<String>.from(m['hidden'] as List? ?? []) : null,
        deleted: marks.exists ? List<String>.from(m['deleted'] as List? ?? []) : null,
        plus: (a['plusShow'] as bool?) ?? false,
        payLink: a['payLink'] as String?,
        shuruh: a['shuruh'] is String ? jsonDecode(a['shuruh'] as String) as Map<String, dynamic> : null,
        features: a['features'] is Map ? Map<String, dynamic>.from(a['features'] as Map) : null,
        diwan: a['diwan'] is String ? jsonDecode(a['diwan'] as String) as Map<String, dynamic> : null,
        edits: edits,
        browse: a['browse'] is String ? jsonDecode(a['browse'] as String) as Map<String, dynamic> : null,
      );
    } catch (_) {}
  }

  /// The corrections record as the app keeps it (on the server each one's verses are one text, 'l').
  static Map<String, dynamic>? _parseEdits(DocumentSnapshot<Map<String, dynamic>> e) {
    if (!e.exists) return null;
    final edits = <String, dynamic>{};
    final m = e.data()?['m'];
    if (m is Map) {
      for (final x in m.entries) {
        final v = x.value;
        if (v is! Map) continue;
        edits['${x.key}'] = {
          if (v['poet'] is String) 'poet': v['poet'],
          if (v['l'] is String && (v['l'] as String).isNotEmpty) 'lines': jsonDecode(v['l'] as String),
          if (v['ref'] != null) 'ref': v['ref'],
          if (v['n'] != null) 'n': v['n'],
        };
      }
    }
    return edits;
  }

  StreamSubscription? _liveEdits, _liveMarks;

  /// The supervisors' work reaches every open app the moment it is saved: the app listens to the two small
  /// records of corrections and of hidden/shown verses while it is open (one read each when it opens,
  /// then one read for each change).
  void _listenLive() {
    _liveEdits?.cancel();
    _liveMarks?.cancel();
    _liveEdits = _db.collection('config').doc('edits').snapshots().listen((e) {
      if (e.metadata.hasPendingWrites) return;
      try {
        final edits = _parseEdits(e);
        if (edits != null) Store.i.applyCloud(edits: edits);
      } catch (_) {}
    }, onError: (_) {});
    _liveMarks = _db.collection('config').doc('marks').snapshots().listen((d) {
      if (d.metadata.hasPendingWrites || !d.exists) return;
      // the developer's own unsent changes are not overwritten
      if (isDev && (_p.getBool('cfgDirty') ?? false)) return;
      final m = d.data() ?? {};
      try {
        Store.i.setModHidden(List<String>.from(m['modHidden'] as List? ?? []));
        Store.i.setModDaySkip([for (final x in m['daySkip'] as List? ?? const []) if (x is num) x.toInt()]);
        _takeHidBy(m['hidBy']);
        Store.i.applyCloud(
          famous: m['famous'] is List ? List<String>.from(m['famous'] as List) : null,
          verified: List<String>.from(m['verified'] as List? ?? []),
          shShown: m['shShown'] is List ? List<String>.from(m['shShown'] as List) : null,
          shHidden: m['shHidden'] is List ? List<String>.from(m['shHidden'] as List) : null,
          hidden: List<String>.from(m['hidden'] as List? ?? []),
          deleted: List<String>.from(m['deleted'] as List? ?? []),
        );
      } catch (_) {}
    }, onError: (_) {});
  }

  void _schedulePush() {
    _p.setBool('cfgDirty', true);
    if (!isDev) return;
    _pushTimer?.cancel();
    _pushTimer = Timer(const Duration(milliseconds: 1500), _push);
  }

  Future<void> _push() async {
    if (!isDev) return;
    final s = Store.i;
    try {
      await _db.collection('config').doc('marks').set({
        'verified': s.verified.toList(),
        'famous': s.famous.toList(),
        'hidden': s.hidden.difference(s.modHidden).toList(),
        'deleted': s.deleted.toList(),
        'at': _now,
        // The cited verses' lists are left as they are: each change to them is sent on its own (setShahid).
      }, SetOptions(merge: true));
      await _db.collection('config').doc('app').set({
        'plusShow': s.plusOn,
        'payLink': s.payLink,
        'shuruh': jsonEncode(s.shuruh),
        'diwan': jsonEncode(s.diwan),
        'browse': jsonEncode({'order': s.browseOrder, 'hidden': s.browseHidden.toList(), 'sizes': s.browseSizes, 'skip': s.daySkip.toList()}),
        'features': s.features,
        'bannedDevices': bannedDevices,
        'mods': jsonEncode(mods),
        'modNames': jsonEncode(modNames),
        'modx': jsonEncode(modx),
        'devUid': uid,
        'mutedReporters': mutedReporters,
        'acceptedSharh': acceptedSharh,
        'ann': _p.getString('ann') ?? '{}',
        'force': _p.getString('force') ?? '{}',
        'at': _now,
      });
      // The supervisors as a map, for the server rules to read.
      // What each one may really do (templates added, the expired and the stopped left out), for the server rules.
      await _db.collection('config').doc('mods').set({'list': {for (final k in mods.keys) k: permsOf(k)}, 'at': _now});
      _p.setBool('cfgDirty', false);
      _p.setInt('cfgAt', _now);
    } catch (_) {}
  }

  // ------------------------------------------------------------ quotes

  List<Doc>? _feed;
  // Daily counters belong to the account, not to the phone: each account has its own.
  String _dayKey(String k) => '$k:${uid.isEmpty ? 'guest' : uid}:${Store.today}';
  int _count(String k) => _p.getInt(_dayKey(k)) ?? 0;
  void _bump(String k) => _p.setInt(_dayKey(k), _count(k) + 1);
  int get quotesLeft => 10 - _count('q');
  bool get plus => isPlus(profile);

  /// A subscriber: given it by the developer, or paid in the store and still running.
  static bool isPlus(Map u) => u['plus'] == true || (u['paid'] is Map && (((u['paid'] as Map)['until'] as num?) ?? 0) > DateTime.now().millisecondsSinceEpoch);

  /// What the store said of this reader's subscription: kept on his own record (the server rules let him write
  /// only this), never shortened by an older report.
  Future<void> setPaid(String store, String id, int until, {bool fresh = false, String plan = ''}) async {
    if (!signedIn) return;
    final was = profile['paid'] is Map ? (((profile['paid'] as Map)['until'] as num?) ?? 0).toInt() : 0;
    if (until <= was && !fresh) return;
    final old = profile['paid'] is Map ? profile['paid'] as Map : const {};
    final paid = {'store': store, 'id': id, 'until': until > was ? until : was, 'at': _now, 'since': old['since'] ?? _now, if (plan.isNotEmpty) 'plan': plan else if (old['plan'] != null) 'plan': old['plan']};
    try {
      await _db.collection('users').doc(uid).update({'paid': paid});
      profile['paid'] = paid;
      _cacheProfile();
      notifyListeners();
    } catch (_) {}
  }

  /// Subscribers may remove the closing mark «،.🪶» when copying. Stored on the account.
  bool get noMark => plus && profile['noMark'] == true;

  Future<bool> setNoMark(bool v) async {
    if (!signedIn || !plus) return false;
    try {
      await _db.collection('users').doc(uid).update({'noMark': v});
      profile['noMark'] = v;
      _cacheProfile();
      notifyListeners();
      return true;
    } catch (_) {
      return false;
    }
  }

  /// One message a day for free, twenty for subscribers.
  int get messagesLimit => grants['msgLimit'] is num ? (grants['msgLimit'] as num).toInt() : (plus ? 20 : 3);
  int get messagesLeft => isDev ? 99 : messagesLimit - _count('msg');

  /// Pictures a reader may send the developer each day: one, unless the developer changed it for him.
  int get picLimit => grants['picLimit'] is num ? (grants['picLimit'] as num).toInt() : 1;
  Set<String> get likedQuotes => (_p.getStringList('likedQ') ?? []).toSet();

  static List<Doc> _docs(QuerySnapshot<Map<String, dynamic>> q) => [
        for (final d in q.docs) {...d.data(), 'id': d.id}
      ]..sort((a, b) => ((b['at'] ?? 0) as num).compareTo((a['at'] ?? 0) as num));

  Future<List<Doc>> quotes({String? of, bool refresh = false}) async {
    if (!ready) return [];
    try {
      if (of != null) {
        final l = _docs(await _db.collection('quotes').where('uid', isEqualTo: of).limit(60).get()).where(_notSharh).toList();
        return of == uid ? [...stashedQuotes, ...l] : l;
      }
      if (_feed != null && !refresh) return _feed!;
      _feed = _docs(await _db.collection('quotes').orderBy('at', descending: true).limit(30).get()).where(_notSharh).toList();
      unawaited(Device.saveQawafi([for (final q in _feed!) if (q['hidden'] != true && q['modHidden'] != true) q]));
      return _feed!;
    } catch (_) {
      return _feed ?? [];
    }
  }

  // Readers' explanations live beside the quotes, marked «sharh», and stay out of the quote lists.
  bool _notSharh(Doc d) =>
      d['kind'] != 'sharh' && !isBlocked(d['uid']) && (d['hidden'] != true || d['uid'] == uid) && (d['modHidden'] != true || d['uid'] == uid || can('إخفاء الاقتباسات'));

  /// Whether this account carries a badge (the developer carries them all).
  bool hasTitle(String t) => isDev || ((grants['titles'] as List?)?.contains(t) ?? false);

  /// An explanation of one verse, by a reader who carries «الشارح».
  /// While he also carries «تحت التجربة», only he and the developer see it.
  Future<String?> publishSharh(Poem p, int verse, String text) async {
    if (!signedIn) return 'ادخل بحسابك أولاً.';
    if (!hasTitle('الشارح')) return 'الشرح لمن يحمل شارة «الشارح».';
    if (!canPost) return 'حسابك موقوف عن النشر.';
    if (text.trim().length < 10) return 'اكتب شرحاً أوفى.';
    final l = p.lines[verse];
    try {
      await _db.collection('quotes').add({
        'kind': 'sharh',
        'uid': uid,
        'name': name,
        'publicId': publicId,
        'poem': p.id,
        'v': verse,
        'a': l[0],
        'b': l.length > 1 ? l[1] : '',
        'poet': p.poet,
        'text': text.trim(),
        'trial': !isDev && hasTitle('تحت التجربة'),
        'hue': profile['hue'] ?? 0,
        'mark': mark,
        'titles': grants['titles'] ?? [],
        'likes': 0,
        'at': _now,
      });
      return null;
    } catch (_) {
      return 'تعذّر النشر. تحقّق من الإنترنت.';
    }
  }

  /// Trial explanations the developer accepted (kept with the app's settings, which everyone reads).
  List<String> get acceptedSharh => _p.getStringList('acceptedSharh') ?? [];
  bool sharhOnTrial(Doc x) => x['trial'] == true && !acceptedSharh.contains(x['id']);
  List<Doc> _visibleSharh(List<Doc> l) => [for (final x in l) if ((!sharhOnTrial(x) || isDev || x['uid'] == uid) && !isBlocked(x['uid'])) x];

  Future<List<Doc>> sharhOf(int poemId) async {
    if (!ready) return [];
    try {
      return _visibleSharh(_docs(await _db.collection('quotes').where('kind', isEqualTo: 'sharh').where('poem', isEqualTo: poemId).limit(60).get()));
    } catch (_) {
      return [];
    }
  }

  Future<List<Doc>> sharhBy(String userUid) async {
    if (!ready) return [];
    try {
      return _visibleSharh(_docs(await _db.collection('quotes').where('kind', isEqualTo: 'sharh').where('uid', isEqualTo: userUid).limit(100).get()));
    } catch (_) {
      return [];
    }
  }

  /// The developer accepts a trial explanation: everyone sees it from then on.
  void acceptSharh(String id) {
    _p.setStringList('acceptedSharh', {...acceptedSharh, id}.toList());
    notifyListeners();
    _schedulePush();
  }

  Future<String?> publishQuote(Poem p, int verse, {int count = 1}) async {
    if (!signedIn) return 'ادخل بحسابك أولاً.';
    if (!canPost) return banned ? 'حسابك محظور عن النشر.${blockReason.isEmpty ? '' : '\nالسبب: $blockReason'}' : 'حسابك موقوف مؤقتاً عن النشر.${blockReason.isEmpty ? '' : '\nالسبب: $blockReason'}';
    if (quotesLeft <= 0) return 'نشرت عشرة اقتباسات اليوم. عُد غداً.';
    final l = p.lines[verse];
    try {
      final data = <String, dynamic>{
        'uid': uid,
        'name': name,
        'publicId': publicId,
        'poem': p.id,
        'v': verse,
        'a': l[0],
        'b': l.length > 1 ? l[1] : '',
        // the verses after the first, when he quoted several in a row
        if (count > 1)
          'more': [
            for (var i = verse + 1; i < verse + count && i < p.lines.length; i++) {'a': p.lines[i][0], 'b': p.lines[i].length > 1 ? p.lines[i][1] : ''}
          ],
        'poet': p.poet,
        'hue': profile['hue'] ?? 0,
        'mark': mark,
        'titles': grants['titles'] ?? [],
        'likes': 0,
        'at': _now,
      };
      final ref = await _db.collection('quotes').add(data);
      _bump('q');
      _feed?.insert(0, {...data, 'id': ref.id});
      _wall?.insert(0, {...data, 'id': ref.id});
      notifyListeners();
      return null;
    } catch (_) {
      return 'تعذّر النشر. تحقّق من الإنترنت.';
    }
  }

  Future<void> likeQuote(Doc q) async {
    if (!signedIn) return;
    final liked = likedQuotes;
    final on = !liked.contains(q['id']);
    on ? liked.add(q['id'] as String) : liked.remove(q['id']);
    _p.setStringList('likedQ', liked.toList());
    q['likes'] = ((q['likes'] ?? 0) as num).toInt() + (on ? 1 : -1);
    notifyListeners();
    // Who liked it is kept inside the quote's own record (the newest five hundred), so showing them costs no read.
    final me = {'u': uid, 'n': name};
    final old = [for (final x in q['likers'] as List? ?? const []) if (x is Map && x['u'] != uid) x];
    final likers = on ? [...old, me] : old;
    final kept = likers.length > 500 ? likers.sublist(likers.length - 500) : likers;
    q['likers'] = kept;
    final ref = _db.collection('quotes').doc(q['id'] as String);
    try {
      await ref.update({'likes': FieldValue.increment(on ? 1 : -1), 'likers': kept});
    } catch (_) {
      // Until the new server rules are published, the count alone is sent as before.
      try {
        await ref.update({'likes': FieldValue.increment(on ? 1 : -1)});
      } catch (_) {}
    }
  }

  /// Quotes their owner hid while the server did not yet take the «hidden» mark: kept on his phone,
  /// off the server, and published again when he shows them.
  List<Doc> get stashedQuotes {
    final out = <Doc>[];
    for (final x in _p.getStringList('stashQ:$uid') ?? const <String>[]) {
      try {
        out.add(Map<String, dynamic>.from(jsonDecode(x) as Map));
      } catch (_) {}
    }
    return out;
  }

  void _stash(List<Doc> l) => _p.setStringList('stashQ:$uid', [for (final x in l) jsonEncode(x)]);

  /// The owner hides one of his quotes from everyone, or shows it again. It stays in his own list.
  Future<bool> setQuoteHidden(Doc q, bool on) async {
    if (!signedIn || q['uid'] != uid) return false;
    final id = '${q['id']}';
    try {
      if (q['stash'] == true) {
        if (on) return true;
        // back to the server as it was
        final data = {...q}..remove('id')..remove('stash')..remove('hidden');
        final ref = await _db.collection('quotes').add(data).timeout(const Duration(seconds: 15));
        _stash(stashedQuotes.where((x) => x['id'] != id).toList());
        q
          ..remove('stash')
          ..remove('hidden')
          ..['id'] = ref.id;
        _wall?.insert(0, {...q});
        notifyListeners();
        return true;
      }
      try {
        await _db.collection('quotes').doc(id).update({'hidden': on}).timeout(const Duration(seconds: 15));
        q['hidden'] = on;
      } catch (_) {
        if (!on) return false;
        // the server does not take the mark yet: off the server, and kept here
        await _db.collection('quotes').doc(id).delete().timeout(const Duration(seconds: 15));
        q['hidden'] = true;
        q['stash'] = true;
        final keep = {...q}..remove('likers');
        _stash([keep, ...stashedQuotes]);
      }
      if (on) {
        _feed?.removeWhere((x) => x['id'] == id);
        _wall?.removeWhere((x) => x['id'] == id);
      }
      notifyListeners();
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<bool> deleteQuote(String id) async {
    if (stashedQuotes.any((x) => x['id'] == id)) {
      _stash(stashedQuotes.where((x) => x['id'] != id).toList());
      notifyListeners();
      return true;
    }
    Doc? was;
    for (final x in [...?_feed, ...?_wall]) {
      if (x['id'] == id) was = x;
    }
    try {
      await _db.collection('quotes').doc(id).delete();
      // a supervisor deleting another's quote: kept in the log so the developer can put it back
      if (was != null && was['uid'] != uid) {
        logMod('حذف اقتباس', 'q:$id:${was['uid']}', '${was['a'] ?? ''} … ${was['b'] ?? ''}', before: {for (final e in was.entries) if (e.key != 'id' && e.value is! Timestamp) e.key: e.value});
      }
      _feed?.removeWhere((x) => x['id'] == id);
      _wall?.removeWhere((x) => x['id'] == id);
      notifyListeners();
      return true;
    } catch (_) {
      return false;
    }
  }

  // ------------------------------------------------------------ «قوافي»: the wall of verses

  List<Doc>? _wall;
  DocumentSnapshot<Map<String, dynamic>>? _wallLast;
  bool wallEnd = false;

  /// The newest posts (quotes and members' own poems), forty at a time.
  Future<List<Doc>> wall({bool refresh = false, bool more = false}) async {
    if (!ready) return _wall ?? [];
    if (_wall != null && !refresh && !more) return _wall!;
    if (more && wallEnd) return _wall ?? [];
    try {
      var q = _db.collection('quotes').orderBy('at', descending: true).limit(40);
      if (more && _wallLast != null) q = q.startAfterDocument(_wallLast!);
      final snap = await q.get();
      final docs = [
        for (final d in snap.docs)
          if (d.data()['kind'] != 'sharh' && d.data()['hidden'] != true && (d.data()['modHidden'] != true || can('إخفاء الاقتباسات'))) {...d.data(), 'id': d.id}
      ];
      if (snap.docs.isNotEmpty) _wallLast = snap.docs.last;
      wallEnd = snap.docs.length < 40;
      _wall = more ? [...?_wall, ...docs] : docs;
      return _wall!;
    } catch (_) {
      return _wall ?? [];
    }
  }

  /// Two poems of one's own a day (the developer has no limit).
  /// A verified poet may post five of his own poems a day, others two.
  int get ownMax => isDev ? 99 : (hasTitle('شاعر موثّق') ? 5 : 2);
  int get ownLeft => ownMax - _count('own');

  Future<String?> publishOwn({required String title, required List<List<String>> lines, String meter = '', String purpose = ''}) async {
    if (!signedIn) return 'ادخل بحسابك أولاً.';
    if (!canPost) return banned ? 'حسابك محظور عن النشر.' : 'حسابك موقوف مؤقتاً عن النشر.';
    if (ownLeft <= 0) return 'تنشر قصيدتين في اليوم. عُد غداً.';
    try {
      final data = <String, dynamic>{
        'uid': uid,
        'name': name,
        'publicId': publicId,
        'kind': 'own',
        'title': title.trim(),
        'lines': [
          for (final l in lines) {'a': l[0].trim(), 'b': l.length > 1 ? l[1].trim() : ''}
        ],
        'a': lines.first[0].trim(),
        'b': lines.first.length > 1 ? lines.first[1].trim() : '',
        'poet': name,
        'hue': profile['hue'] ?? 0,
        'mark': mark,
        'titles': grants['titles'] ?? [],
        'meter': meter,
        'purpose': purpose,
        'likes': 0,
        'at': _now,
      };
      final ref = await _db.collection('quotes').add(data);
      _bump('own');
      final doc = {...data, 'id': ref.id};
      _feed?.insert(0, doc);
      _wall?.insert(0, doc);
      notifyListeners();
      return null;
    } catch (_) {
      return 'تعذّر النشر. تحقّق من الإنترنت.';
    }
  }

  void forgetPost(String id) {
    _wall?.removeWhere((x) => x['id'] == id);
    _feed?.removeWhere((x) => x['id'] == id);
    notifyListeners();
  }

  /// What the reader writes on his own page: bio, country, poets, verse, colour.
  Future<bool> setProfile(Map<String, dynamic> data) async {
    if (!signedIn) return false;
    try {
      await _db.collection('users').doc(uid).update(data);
      profile.addAll(data);
      _cacheProfile();
      notifyListeners();
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<Doc?> userByUid(String id) async {
    if (!signedIn || id.isEmpty) return null;
    if (id == uid) return {...profile, 'uid': uid};
    try {
      final u = await _db.collection('users').doc(id).get();
      return u.exists ? {...u.data()!, 'uid': u.id} : null;
    } catch (_) {
      return null;
    }
  }

  // ------------------------------------------------------------ reports

  // ------------------------------------------------------------ blocking another member

  /// Members this reader blocked (account id → name): nothing they write shows on this phone.
  Map<String, String> get blocked {
    try {
      return Map<String, String>.from(jsonDecode(_p.getString('blocked:${uid.isEmpty ? 'guest' : uid}') ?? '{}') as Map);
    } catch (_) {
      return {};
    }
  }

  bool isBlocked(dynamic userUid) => userUid != null && blocked.containsKey('$userUid');

  /// Blocks a member: his messages, quotes and poems disappear here at once, and the
  /// supervisors are told, so they can look at what he wrote.
  Future<void> blockUser(String userUid, String userName, {String why = ''}) async {
    if (userUid.isEmpty || userUid == uid) return;
    final b = blocked..[userUid] = userName;
    await _p.setString('blocked:${uid.isEmpty ? 'guest' : uid}', jsonEncode(b));
    _feed = null;
    notifyListeners();
    if (signedIn) await report('حجب', userUid, 'حجب المستخدم «$userName»${why.isEmpty ? '' : '\n$why'}', ofUid: userUid);
  }

  Future<void> unblockUser(String userUid) async {
    final b = blocked..remove(userUid);
    await _p.setString('blocked:${uid.isEmpty ? 'guest' : uid}', jsonEncode(b));
    _feed = null;
    notifyListeners();
  }

  Future<bool> report(String kind, String target, String text, {String ofUid = ''}) async {
    if (!signedIn) return false;
    try {
      await _db.collection('reports').add({'kind': kind, 'target': target, 'text': text, 'ofUid': ofUid, 'by': uid, 'byName': name, 'byTitles': grants['titles'] ?? [], 'at': _now});
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<List<Doc>> reports() async {
    try {
      return _docs(await _db.collection('reports').orderBy('at', descending: true).limit(200).get());
    } catch (_) {
      return [];
    }
  }

  /// Closing a report moves it to the archive; it is deleted only from there.
  Future<void> closeReport(String id, {bool closed = true}) async {
    try {
      await _db.collection('reports').doc(id).update({'closed': closed, 'closedAt': _now});
    } catch (_) {}
  }

  /// How a report was settled: «عولج» or «لا مخالفة», a note, and who did it. It goes to the archive.
  Future<void> settleReport(String id, {String? verdict, String? note, bool close = true}) async {
    try {
      await _db.collection('reports').doc(id).update({
        if (close) 'closed': true,
        if (close) 'closedAt': _now,
        if (verdict != null) 'verdict': verdict,
        if (note != null) 'note': note,
        'handledBy': name,
        'handledAt': _now,
      });
    } catch (_) {}
  }

  Future<void> deleteReport(String id) async {
    try {
      await _db.collection('reports').doc(id).delete();
    } catch (_) {}
  }

  /// Readers whose reports no longer reach the main list (false reports).
  List<String> get mutedReporters => _p.getStringList('mutedReporters') ?? [];
  void muteReporter(String userUid, bool on) {
    if (userUid.isEmpty) return;
    final l = mutedReporters;
    on ? l.add(userUid) : l.remove(userUid);
    _p.setStringList('mutedReporters', l.toSet().toList());
    notifyListeners();
    _schedulePush();
  }

  /// Members whose posts this reader chose not to see (kept on this phone).
  List<String> get hiddenAuthors => _p.getStringList('hiddenAuthors') ?? [];
  void hideAuthor(String userUid, bool on) {
    if (userUid.isEmpty) return;
    final l = hiddenAuthors;
    on ? l.add(userUid) : l.remove(userUid);
    _p.setStringList('hiddenAuthors', l.toSet().toList());
    notifyListeners();
  }

  /// One reader's numbers on the shared board (golden verses, quiz, duels).
  Future<Doc> boardOf(String userUid) async {
    try {
      return (await _db.collection('board').doc(userUid).get()).data() ?? {};
    } catch (_) {
      return {};
    }
  }

  /// Everyone who carries a badge.
  Future<List<Doc>> usersWithTitle(String title) async {
    try {
      return _docs(await _db.collection('users').where('grants.titles', arrayContains: title).limit(100).get());
    } catch (_) {
      return [];
    }
  }

  Future<bool> setBanned(String userUid, bool on) async {
    try {
      await _db.collection('users').doc(userUid).update({'banned': on});
      return true;
    } catch (_) {
      return false;
    }
  }

  // ------------------------------------------------------------ messages to the developer

  /// The developer's own account, so that his page offers «راسله شخصياً».
  String get devUid => _p.getString('devUid') ?? '';

  /// Messages written to the developer himself (from his page) live apart: no supervisor reads them.
  static const _dm = 'dms';

  Future<String?> sendMessage(String text, {String kind = 'message', Map<String, dynamic>? extra, bool private = false, String re = ''}) async {
    if (!signedIn) return 'ادخل بحسابك أولاً.';
    if (text.trim().isEmpty) return 'اكتب رسالتك أولاً.';
    final counter = kind == 'message' ? 'msg' : 'msg$kind';
    if (grants['noMsg'] == true) return 'أُوقفت مراسلتك للمطوّر.';
    // Counted on the account itself, whatever phone it is opened from.
    final now = DateTime.now(), dayStart = DateTime(now.year, now.month, now.day).millisecondsSinceEpoch;
    final sent = (await myMessages(private: private)).where((m) => (m['kind'] ?? 'message') == kind && ((m['at'] ?? 0) as num) >= dayStart).length;
    _p.setInt(_dayKey(counter), sent);
    final limit = kind == 'message' ? messagesLimit : (kind == 'pic' ? picLimit : (kind == 'suggest' || kind == 'fix' ? 5 : 1));
    if (!isDev && sent >= limit) {
      if (kind == 'pic') return limit <= 0 ? 'إرسال الصور موقوف لك.' : 'بلغت حدّ الصور اليومي (${Ar.num(limit)}). عُد غداً.';
      if (kind == 'suggest' || kind == 'fix') return 'أرسلت خمسة اليوم. عُد غداً.';
      if (grants['msgLimit'] is num) return 'بلغت الحدّ اليومي لرسائلك ($messagesLimit). عُد غداً.';
      return plus ? 'أرسلت عشرين رسالة اليوم. عُد غداً.' : 'المجاني ثلاث رسائل في اليوم. عُد غداً، أو اشترك لتراسل عشرين مرة في اليوم.';
    }
    try {
      await _db.collection(private ? _dm : 'messages').add({'uid': uid, 'name': name, 'publicId': publicId, 'text': text.trim(), 'kind': kind, 'reply': '', 'at': _now, if (re.isNotEmpty) 're': re, ...?extra});
      _bump(counter);
      notifyListeners();
      return null;
    } catch (_) {
      return 'تعذّر الإرسال. تحقّق من الإنترنت.';
    }
  }

  /// The messages of one reader (for the developer's conversation with him).
  Future<List<Doc>> messagesOf(String uid) async {
    // Same query the developer's list uses, filtered here by the reader's id.
    final all = isDev || can('رسائل') ? await allMessages() : await fixMessages();
    return [for (final m in all) if ('${m['uid']}' == uid) m];
  }

  /// The whole conversation one message belongs to (for the supervisors' log: open what was replied to).
  Future<List<Doc>> threadOf(String id, {bool private = false}) async {
    try {
      final d = await _db.collection(private ? _dm : 'messages').doc(id).get();
      final u = '${d.data()?['uid'] ?? ''}';
      if (u.isEmpty) return [];
      if (private) return [for (final m in await privateMessages()) if ('${m['uid']}' == u) m];
      final l = await messagesOf(u);
      return l.isEmpty ? [{...d.data()!, 'id': d.id}] : l;
    } catch (_) {
      return [];
    }
  }

  Future<List<Doc>> myMessages({bool private = false}) async {
    if (!signedIn) return [];
    try {
      return _docs(await _db.collection(private ? _dm : 'messages').where('uid', isEqualTo: uid).limit(40).get());
    } catch (_) {
      return [];
    }
  }

  /// What readers wrote to the developer himself: his eyes only.
  Future<List<Doc>> privateMessages() async {
    if (!isDev) return [];
    try {
      return [for (final m in _docs(await _db.collection(_dm).orderBy('at', descending: true).limit(150).get())) {...m, 'pv': true}];
    } catch (_) {
      return [];
    }
  }

  /// Hands a conversation to one supervisor of «رسائل», with a word on what to do.
  Future<bool> forwardChat(Doc last, String toKey, String toName, String note) async {
    try {
      final f = {'to': toKey, 'toName': toName, 'note': note.trim(), 'at': _now};
      await _db.collection('messages').doc('${last['id']}').update({'fw': f});
      last['fw'] = f;
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<List<Doc>> allMessages() async {
    try {
      return _docs(await _db.collection('messages').orderBy('at', descending: true).limit(300).get());
    } catch (_) {
      return [];
    }
  }

  /// The corrections readers suggested («اقترح تصحيحاً»), for the correctors' supervisor.
  Future<List<Doc>> fixMessages() async {
    try {
      return _docs(await _db.collection('messages').where('kind', isEqualTo: 'fix').limit(150).get());
    } catch (_) {
      return [];
    }
  }

  /// The reader sees only «المطوّر» or «المشرف» over a reply; which supervisor it was is the developer's to know
  /// (the reply carries his account, and the supervisors' log a line).
  Future<bool> reply(String id, String text, {bool private = false, String re = '', String to = ''}) async {
    try {
      await _db.collection(private ? _dm : 'messages').doc(id).update({
        'reply': text.trim(),
        'replyAt': _now,
        'replies': FieldValue.arrayUnion([
          {'text': text.trim(), 'at': _now, 'r': isDev ? 'dev' : 'mod', if (!isDev) 'u': myModKey, if (re.isNotEmpty) 're': re}
        ]),
      });
      logMod('ردّ على رسالة', '${private ? 'pm' : 'msg'}:$id', text.trim(), target: to);
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> deleteMessage(String id, {bool private = false}) async {
    try {
      await _db.collection(private ? _dm : 'messages').doc(id).delete();
    } catch (_) {}
  }

  /// Who is acting on a message: the developer, a supervisor (by his key), or the reader who wrote it.
  Doc get _actor => {'r': isDev ? 'dev' : (can('رسائل') || can('تصحيح') ? 'mod' : 'me'), if (!isDev) 'u': myModKey, 'at': _now};

  /// Nothing is erased: the message (or one reply, by its time) is marked deleted. The developer still
  /// reads it with a red line saying who deleted it; everyone else stops seeing it.
  Future<bool> softDeleteMsg(Doc m, {int replyAt = 0, bool undo = false}) async {
    try {
      final f = replyAt > 0 ? 'rdel.$replyAt' : 'del';
      await _db.collection(m['pv'] == true ? _dm : 'messages').doc('${m['id']}').update({f: undo ? FieldValue.delete() : _actor});
      if (replyAt > 0) {
        final x = Map<String, dynamic>.from(m['rdel'] as Map? ?? {});
        undo ? x.remove('$replyAt') : x['$replyAt'] = _actor;
        m['rdel'] = x;
      } else {
        undo ? m.remove('del') : m['del'] = _actor;
      }
      if (!undo && _actor['r'] == 'mod') logMod('حذف رسالة', '${m['pv'] == true ? 'pm' : 'msg'}:${m['id']}', '${m['text'] ?? ''}', target: '${m['name'] ?? ''}');
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Rewrites a message (or one reply). What it said before is kept for the developer.
  Future<bool> editMsg(Doc m, String text, {int replyAt = 0}) async {
    final t = text.trim();
    if (t.isEmpty) return false;
    try {
      final ref = _db.collection(m['pv'] == true ? _dm : 'messages').doc('${m['id']}');
      if (replyAt > 0) {
        final list = [for (final x in (m['replies'] as List? ?? const [])) Map<String, dynamic>.from(x as Map)];
        final i = list.indexWhere((x) => (x['at'] as num?)?.toInt() == replyAt);
        if (i < 0) return false;
        final was = '${list[i]['text']}';
        list[i]['text'] = t;
        final e = {..._actor, 'was': was};
        await ref.update({'replies': list, 'red.$replyAt': e, if (i == list.length - 1) 'reply': t});
        m['replies'] = list;
        m['red'] = {...(m['red'] as Map? ?? {}), '$replyAt': e};
        if (_actor['r'] == 'mod') logMod('تعديل رسالة', '${m['pv'] == true ? 'pm' : 'msg'}:${m['id']}', t, before: was, after: t, target: '${m['name'] ?? ''}');
      } else {
        final e = {..._actor, 'was': '${m['text']}'};
        await ref.update({'text': t, 'ed': e});
        if (_actor['r'] == 'mod') logMod('تعديل رسالة', '${m['pv'] == true ? 'pm' : 'msg'}:${m['id']}', t, before: '${m['text']}', after: t, target: '${m['name'] ?? ''}');
        m['text'] = t;
        m['ed'] = e;
      }
      return true;
    } catch (_) {
      return false;
    }
  }

  /// A supervisor passes one message up to the developer, with a word of his own.
  Future<bool> sendUpMsg(Doc m, String text, String note) async {
    try {
      final x = {'u': myModKey, 'at': _now, 'text': text, 'note': note.trim()};
      await _db.collection('messages').doc('${m['id']}').update({'tod': FieldValue.arrayUnion([x])});
      m['tod'] = [...(m['tod'] as List? ?? const []), x];
      return true;
    } catch (_) {
      return false;
    }
  }

  /// The developer's alone: the whole conversation goes to «المحذوفة», from which he can bring it back.
  Future<void> trashChat(List<Doc> msgs, {bool undo = false}) async {
    for (final m in msgs) {
      try {
        await _db.collection(m['pv'] == true ? _dm : 'messages').doc('${m['id']}').update({'gone': undo ? FieldValue.delete() : _actor});
        undo ? m.remove('gone') : m['gone'] = _actor;
      } catch (_) {}
    }
  }

  Future<void> pinChat(Doc first, bool on) async {
    try {
      await _db.collection(first['pv'] == true ? _dm : 'messages').doc('${first['id']}').update({'pin': on ? _now : FieldValue.delete()});
      on ? first['pin'] = _now : first.remove('pin');
    } catch (_) {}
  }

  /// A mark on the conversation («تصحيح»، «اقتراح»، «شكوى»، «سؤال»), to sort the list by.
  Future<void> tagChat(Doc first, String tag) async {
    try {
      await _db.collection(first['pv'] == true ? _dm : 'messages').doc('${first['id']}').update({'tag': tag.isEmpty ? FieldValue.delete() : tag});
      tag.isEmpty ? first.remove('tag') : first['tag'] = tag;
    } catch (_) {}
  }

  /// Notes the staff keep on a reader, over his conversation: he never sees them; each carries who wrote it.
  Future<List<Doc>> staffNotes(String userUid) async {
    try {
      return [for (final x in ((await _db.collection('modnotes').doc(userUid).get()).data()?['l'] as List? ?? const [])) Map<String, dynamic>.from(x as Map)];
    } catch (_) {
      return [];
    }
  }

  Future<bool> addStaffNote(String userUid, String text, {Doc? remove}) async {
    try {
      await _db.collection('modnotes').doc(userUid).set({
        'l': remove != null ? FieldValue.arrayRemove([remove]) : FieldValue.arrayUnion([
          {'t': text.trim(), 'by': isDev ? 'المطوّر' : name, 'u': isDev ? 'dev' : myModKey, 'at': _now}
        ])
      }, SetOptions(merge: true));
      return true;
    } catch (_) {
      return false;
    }
  }

  /// When the reader last opened his messages: kept on the phone and sent with his usual upload.
  void noteMsgSeen() => _p.setInt('msgSeen:$uid', _now);

  // ------------------------------------------------------------ people

  /// The account behind a personal number, or null.
  Future<Doc?> findUser(String id) async {
    if (!signedIn) return null;
    try {
      final x = await _db.collection('ids').doc(id.trim()).get();
      if (!x.exists) return null;
      final u = await _db.collection('users').doc(x.data()!['uid'] as String).get();
      return u.exists ? {...u.data()!, 'uid': u.id} : null;
    } catch (_) {
      return null;
    }
  }

  Map<String, String> get following => Map<String, String>.from(jsonDecode(_p.getString('following') ?? '{}') as Map);
  void follow(String id, String name, bool on, {String ofUid = ''}) {
    final f = following;
    on ? f[id] = name : f.remove(id);
    _p.setString('following', jsonEncode(f));
    notifyListeners();
    if (signedIn && ofUid.isNotEmpty) {
      _db.collection('users').doc(uid).update({
        'following': on ? FieldValue.arrayUnion([ofUid]) : FieldValue.arrayRemove([ofUid])
      }).then((_) {
        final l = [...(profile['following'] as List? ?? [])];
        on ? l.add(ofUid) : l.remove(ofUid);
        profile['following'] = l.toSet().toList();
        _cacheProfile();
      }).catchError((_) {});
    }
  }

  /// How many readers follow this account.
  Future<int> followersCount(String ofUid) async {
    try {
      return (await _db.collection('users').where('following', arrayContains: ofUid).count().get()).count ?? 0;
    } catch (_) {
      return 0;
    }
  }

  Future<List<Doc>> followers(String ofUid) async {
    try {
      final q = await _db.collection('users').where('following', arrayContains: ofUid).limit(100).get();
      return [
        for (final d in q.docs) {...d.data(), 'uid': d.id}
      ];
    } catch (_) {
      return [];
    }
  }

  Future<List<Doc>> usersByUid(List<String> uids) async {
    final out = <Doc>[];
    try {
      for (var i = 0; i < uids.length && i < 90; i += 30) {
        final q = await _db.collection('users').where(FieldPath.documentId, whereIn: uids.sublist(i, min(i + 30, uids.length))).get();
        out.addAll([
          for (final d in q.docs) {...d.data(), 'uid': d.id}
        ]);
      }
    } catch (_) {}
    return out;
  }

  // ------------------------------------------------------------ teacher tests by personal number

  /// Tests by personal numbers a teacher may send each day: one for the free account, unless the
  /// developer gave him more.
  int get testLimit => grants['testLimit'] is num ? (grants['testLimit'] as num).toInt() : (plus ? 1000 : 1);
  bool get testSentToday => _count('test') >= testLimit;

  /// How many tests by numbers one reader may send each day (null: back to the usual).
  Future<bool> setTestLimit(String userUid, int? n) => _mod(userUid, {'grants.testLimit': n == null ? FieldValue.delete() : n});

  /// Returns (error, how many students were found).
  Future<(String?, int)> sendTest({required List<String> ids, required String matn, required String title, required int from, required int to, required int mode}) async {
    if (!signedIn) return ('ادخل بحسابك أولاً.', 0);
    if (testSentToday && !isDev) return (grants['testLimit'] is num ? 'بلغت حدّك اليومي من الاختبارات بالأرقام (${Ar.num(testLimit)}). أرسل الباقي بالرابط، أو اطلب المزيد من المطوّر.' : 'المجاني اختبار واحد بالأرقام في اليوم. أرسل الباقي بالرابط، أو اطلب اختباراً آخر.', 0);
    try {
      final uids = <String>[];
      for (final id in ids.take(30)) {
        final x = await _db.collection('ids').doc(id).get();
        if (x.exists) uids.add(x.data()!['uid'] as String);
      }
      if (uids.isEmpty) return ('لم أجد حساباً بهذه الأرقام. تأكد من أرقام طلابك.', 0);
      await _db.collection('tests').add({
        'teacher': uid,
        'teacherName': name,
        'students': uids,
        'matn': matn,
        'title': title,
        'from': from,
        'to': to,
        'mode': mode,
        'results': <String, dynamic>{},
        'at': _now,
      });
      _bump('test');
      return (null, uids.length);
    } catch (_) {
      return ('تعذّر الإرسال. تحقّق من الإنترنت.', 0);
    }
  }

  /// Tests sent to me (as a student).
  Future<List<Doc>> myTests() async {
    if (!signedIn) return [];
    try {
      return _docs(await _db.collection('tests').where('students', arrayContains: uid).limit(40).get()).where((t) => t['kind'] == null).toList();
    } catch (_) {
      return [];
    }
  }

  /// Tests I sent (as a teacher), with the students' results.
  Future<List<Doc>> sentTests() async {
    if (!signedIn) return [];
    try {
      return _docs(await _db.collection('tests').where('teacher', isEqualTo: uid).limit(40).get()).where((t) => t['kind'] == null).toList();
    } catch (_) {
      return [];
    }
  }

  /// [errors]: where the student went wrong, for the teacher: [{v, w, c}] (verse, written, correct).
  Future<bool> submitResult(String testId, int right, int total, {List<Map<String, dynamic>>? errors}) async {
    if (!signedIn) return false;
    try {
      await _db.collection('tests').doc(testId).update({
        'results.$uid': {'name': name, 'publicId': publicId, 'r': right, 't': total, 'at': _now, if (errors != null) 'errors': errors.take(40).toList()}
      });
      return true;
    } catch (_) {
      return false;
    }
  }

  // ------------------------------------------------------------ book design orders and subscribers

  Future<String?> orderDesign(String note) async {
    if (!signedIn) return 'ادخل بحسابك أولاً.';
    try {
      await _db.collection('orders').add({'uid': uid, 'name': name, 'publicId': publicId, 'note': note.trim(), 'status': 'جديد', 'at': _now});
      return null;
    } catch (_) {
      return 'تعذّر الإرسال. تحقّق من الإنترنت.';
    }
  }

  Future<List<Doc>> orders() async {
    try {
      return _docs(await _db.collection('orders').orderBy('at', descending: true).limit(60).get());
    } catch (_) {
      return [];
    }
  }

  Future<void> setOrderStatus(String id, String status) async {
    try {
      await _db.collection('orders').doc(id).update({'status': status});
    } catch (_) {}
  }

  /// The registered readers for the developer's statistics page, sorted by [field]
  /// (joined = newest first, lastAt / lastDay = last seen first, points = most active first).
  Future<List<Doc>> members(String field, {int limit = 100}) async {
    if (!isDev) return [];
    try {
      final q = await _db.collection('users').orderBy(field, descending: true).limit(limit).get();
      return [
        for (final d in q.docs) {...d.data(), 'uid': d.id}
      ];
    } catch (_) {
      return [];
    }
  }

  Future<List<Doc>> subscribers() async {
    try {
      final q = await _db.collection('users').where('plus', isEqualTo: true).limit(200).get();
      return [
        for (final d in q.docs) {...d.data(), 'uid': d.id}
      ];
    } catch (_) {
      return [];
    }
  }

  /// Everyone who ever paid through Apple or Google (their `paid`), newest renewal first.
  Future<List<Doc>> storeSubscribers() async {
    try {
      final q = await _db.collection('users').where('paid.until', isGreaterThan: 0).limit(300).get();
      final l = [
        for (final d in q.docs) {...d.data(), 'uid': d.id}
      ];
      int n(Object? v) => v is num ? v.toInt() : 0;
      l.sort((a, b) => n((b['paid'] as Map)['at']).compareTo(n((a['paid'] as Map)['at'])));
      return l;
    } catch (_) {
      return [];
    }
  }

  /// Redraws the screens that listen to the cloud.
  void touch() => notifyListeners();

  /// Fresh from the server (after the developer changed my subscription, for example).
  Future<void> refreshProfile() async {
    if (!signedIn) return;
    try {
      final snap = await _db.collection('users').doc(uid).get();
      if (snap.exists) {
        profile = snap.data()!;
        _cacheProfile();
        notifyListeners();
      }
    } catch (_) {}
  }

  /// Readers who were subscribers and are not any more.
  Future<List<Doc>> formerSubscribers() async {
    try {
      final q = await _db.collection('users').where('plus', isEqualTo: false).limit(200).get();
      return [
        for (final d in q.docs) {...d.data(), 'uid': d.id}
      ];
    } catch (_) {
      return [];
    }
  }

  /// [kind]: «هدية» (granted by the developer) or «مدفوع» (paid).
  Future<bool> setPlus(String userUid, bool on, {String kind = 'هدية'}) async {
    try {
      await _db.collection('users').doc(userUid).update({'plus': on, if (on) 'plusKind': kind, if (on) 'plusAt': _now else 'plusEnded': _now});
      return true;
    } catch (_) {
      return false;
    }
  }

  // ------------------------------------------------------------ statistics (developer)

  /// [all readers, today, this week, new this week, subscribers] — five cheap counts.
  (int, int)? _today;
  int _todayAt = 0;

  /// For the developer's card in «حسابك»: who opened the app today and who signed up today.
  /// Two counts (a read each), kept ten minutes so going back and forth reads nothing more.
  Future<(int, int)?> todayCounts({bool fresh = false}) async {
    if (!isDev) return null;
    if (!fresh && _today != null && _now - _todayAt < 600000) return _today;
    try {
      final u = _db.collection('users');
      final a = (await u.where('lastDay', isEqualTo: Store.today).count().get()).count ?? 0;
      final b = (await u.where('joinedDay', isEqualTo: Store.today).count().get()).count ?? 0;
      _today = (a, b);
      _todayAt = _now;
    } catch (_) {}
    return _today;
  }

  Future<List<int>?> stats() async {
    if (!isDev) return null;
    try {
      final u = _db.collection('users');
      Future<int> c(Query<Map<String, dynamic>> q) async => (await q.count().get()).count ?? 0;
      return [
        await c(u),
        await c(u.where('lastDay', isEqualTo: Store.today)),
        await c(u.where('lastDay', isGreaterThanOrEqualTo: Store.today - 6)),
        await c(u.where('joinedDay', isGreaterThanOrEqualTo: Store.today - 6)),
        await c(u.where('plus', isEqualTo: true)),
        await c(u.where('lastDay', isGreaterThanOrEqualTo: Store.today - 29)),
        await c(u.where('joinedDay', isEqualTo: Store.today)),
        await c(u.where('joinedDay', isGreaterThanOrEqualTo: Store.today - 29)),
      ];
    } catch (_) {
      return null;
    }
  }

  /// «ملخّص الأسبوع» for the developer: three cheap counts, taken once a week and kept on the phone.
  /// [new readers, readers who opened the app, subscribers], with the day it was taken.
  Future<Map<String, dynamic>?> weekly({bool refresh = false}) async {
    if (!isDev) return null;
    Map<String, dynamic>? old;
    try {
      old = Map<String, dynamic>.from(jsonDecode(_p.getString('weekly') ?? '') as Map);
    } catch (_) {}
    if (!refresh && old != null && Store.today - ((old['day'] ?? 0) as num) < 7) return old;
    try {
      final u = _db.collection('users');
      Future<int> c(Query<Map<String, dynamic>> q) async => (await q.count().get()).count ?? 0;
      final now = {
        'day': Store.today,
        'new': await c(u.where('joinedDay', isGreaterThanOrEqualTo: Store.today - 6)),
        'active': await c(u.where('lastDay', isGreaterThanOrEqualTo: Store.today - 6)),
        'plus': await c(u.where('plus', isEqualTo: true)),
        if (old != null) 'prevNew': old['new'],
        if (old != null) 'prevActive': old['active'],
      };
      _p.setString('weekly', jsonEncode(now));
      return now;
    } catch (_) {
      return old;
    }
  }

  // ------------------------------------------------------------ warnings, suspension and bans

  Map<String, dynamic> get grants => Map<String, dynamic>.from(profile['grants'] as Map? ?? {});
  bool get suspended => ((grants['until'] ?? 0) as num) > _now;
  bool get canPost => !banned && !suspended;
  String get blockReason => '${grants['reason'] ?? ''}';
  List<Map> get warns => [for (final w in grants['warns'] as List? ?? []) w as Map];
  List<String> get bannedDevices => _p.getStringList('bannedDevices') ?? [];
  bool get deviceBanned => ready && bannedDevices.contains(deviceId);

  /// Supervisors: email → what they may do («حظر», «رسائل», «مراجعة», «توثيق»).
  Map<String, dynamic> get mods => Map<String, dynamic>.from(jsonDecode(_p.getString('mods') ?? '{}') as Map);
  /// May this account show and hide the verses a scholar cited? Either for every scholar or for this one.
  bool canShahid(String scholar) => isDev || (Library.verseBooks.containsKey(scholar) ? can('كتب الشعر') : (can('شواهد') || can('شواهد: $scholar')));

  /// Shows a cited verse to readers (1), puts it away (-1) or returns it to the draft (0).
  /// Sent as one small change, so two supervisors working together do not undo each other.
  Future<bool> setShahid(String id, int state) async {
    final before = Store.i.shShown.contains(id) ? 1 : (Store.i.shHidden.contains(id) ? -1 : 0);
    Store.i.setShahid(id, state);
    try {
      await _db.collection('config').doc('marks').update({
        'shShown': state > 0 ? FieldValue.arrayUnion([id]) : FieldValue.arrayRemove([id]),
        'shHidden': state < 0 ? FieldValue.arrayUnion([id]) : FieldValue.arrayRemove([id]),
      }).timeout(const Duration(seconds: 15));
      logMod(state > 0 ? 'إظهار' : (state < 0 ? 'إخفاء مقطع' : 'إعادة إلى المسودة'), 's:$id', _pieceText(id), before: {'state': before});
      return true;
    } catch (_) {
      Store.i.setShahid(id, before);
      return false;
    }
  }

  /// A supervisor is known by his email, or by his account when the developer chose him from his page.
  /// May this account open a reader's supervision card at all?
  bool get canManage => isDev || can('حظر') || can('إيقاف') || can('منع من الخلفيات') || can('حذف خلفية');

  /// Stops a reader from adding profile backgrounds, or lets him again.
  Future<bool> setNoBg(String userUid, bool on) => _mod(userUid, {'grants.noBg': on});

  /// The reader asks the developer to look again at his ban from backgrounds (one plain message).
  Future<bool> askBgReview() async {
    try {
      await _db.collection('messages').add({'uid': uid, 'name': name, 'publicId': publicId, 'text': 'أطلب مراجعة منعي من إضافة خلفية لصفحتي.', 'kind': 'bg', 'reply': '', 'at': _now});
      return true;
    } catch (_) {
      return false;
    }
  }

  /// The developer and every supervisor, whatever his powers.
  bool get isStaff {
    if (isDev) return true;
    if (!signedIn) return false;
    final m = mods;
    return m.containsKey(user!.email) || m.containsKey(uid);
  }

  bool can(String what) {
    if (isDev) return true;
    if (!signedIn) return false;
    final m = mods;
    final e = '${user!.email}'.toLowerCase();
    return (m.containsKey(e) && permsOf(e).contains(what)) || (m.containsKey(uid) && permsOf(uid).contains(what));
  }

  // ------------------------------------------------------------ supervision: templates, time, limits, the emergency stop

  /// Everything about the supervisors beyond their own powers, kept as one text with the app's settings:
  /// 'tpl' name → powers, 'mt' supervisor → his templates, 'exp' supervisor → when his supervision ends,
  /// 'lim' supervisor → how many dangerous acts a day, 'rev' supervisors whose edits wait for the developer,
  /// 'stop' every supervisor stopped at once, 'note' the developer's word about each.
  Map<String, dynamic> get modx {
    try {
      return Map<String, dynamic>.from(jsonDecode(_p.getString('modx') ?? '{}') as Map);
    } catch (_) {
      return {};
    }
  }

  void setModx(String part, Object? value) {
    final x = modx;
    value == null ? x.remove(part) : x[part] = value;
    _p.setString('modx', jsonEncode(x));
    notifyListeners();
    _schedulePush();
  }

  /// One supervisor's entry in a part of [modx] (null takes it away).
  void setModxOf(String part, String who, Object? value) {
    final m = Map<String, dynamic>.from(modx[part] as Map? ?? {});
    value == null ? m.remove(who) : m[who] = value;
    setModx(part, m);
  }

  Map<String, List<String>> get templates => {
        for (final e in (modx['tpl'] as Map? ?? {}).entries) '${e.key}': [for (final p in e.value as List) '$p']
      };
  List<String> templatesOf(String who) => [for (final t in ((modx['mt'] as Map?)?[who] as List? ?? [])) '$t'];
  int? expiryOf(String who) => ((modx['exp'] as Map?)?[who] as num?)?.toInt();
  int? limitOf(String who) => ((modx['lim'] as Map?)?[who] as num?)?.toInt();
  bool reviewOf(String who) => (modx['rev'] as List? ?? []).contains(who);
  bool get modsStopped => modx['stop'] == true;
  bool expired(String who) {
    final e = expiryOf(who);
    return e != null && e < _now;
  }

  /// What one supervisor may really do: his own powers and his templates', unless his time ended or all are stopped.
  List<String> permsOf(String who) {
    if (modsStopped || expired(who)) return const [];
    final t = templates;
    return {
      for (final p in mods[who] as List? ?? []) '$p',
      for (final n in templatesOf(who)) ...?t[n],
    }.toList();
  }

  /// The supervisor's key here: his account if the developer chose him from his page, else his email.
  String get myModKey => mods.containsKey(uid) ? uid : '${user?.email ?? ''}'.toLowerCase();

  /// Do this supervisor's edits wait for the developer before readers see them?
  bool get myEditsWait => !isDev && signedIn && reviewOf(myModKey);

  /// A dangerous act (ban, stop, delete): counted for the day; false when his daily limit is reached.
  bool dangerOk() {
    if (isDev || !signedIn) return true;
    final l = limitOf(myModKey);
    if (l != null && _count('danger') >= l) return false;
    _bump('danger');
    return true;
  }

  String get limitNote => 'بلغتَ حدّك اليومي من الحظر والإيقاف والحذف (${Ar.num(limitOf(myModKey) ?? 0)}). راسل المطوّر في «رسائل المشرفين».';

  /// Whether the editing tools show here: the developer with his tools opened, or a supervisor given this power.
  bool modCan(String what) => Store.i.developer || (!isDev && can(what));

  /// The names of the supervisors chosen from their pages: account → name.
  Map<String, dynamic> get modNames => Map<String, dynamic>.from(jsonDecode(_p.getString('modNames') ?? '{}') as Map);

  /// [who] is an email, or an account id (then [name] is kept to show beside it).
  void setMod(String who, List<String>? perms, {String? name}) {
    final key = who.contains('@') ? who.trim().toLowerCase() : who.trim();
    final m = mods;
    perms == null ? m.remove(key) : m[key] = perms;
    _p.setString('mods', jsonEncode(m));
    final n = modNames;
    if (perms == null) n.remove(key);
    if (perms != null && name != null && name.isNotEmpty) n[key] = name;
    _p.setString('modNames', jsonEncode(n));
    notifyListeners();
    _schedulePush();
  }

  // ------------------------------------------------------------ corrections, hiding, and the supervisors' log

  String _pieceText(String shahidId) {
    final x = Library.shahidOf(shahidId);
    return x == null || x.lines.isEmpty ? '' : x.lines.first.join(' … ');
  }

  /// Saves a correction of a piece (or takes it back when both are null) for every reader.
  /// One small write, so the developer and the supervisors do not undo each other.
  Future<bool> setEdit(String key, {String? poet, List<List<String>>? lines, String note = ''}) async {
    final before = Store.i.edits[key];
    final after = poet == null && lines == null ? null : {'poet': poet ?? '', 'lines': lines ?? const []};
    if (myEditsWait) {
      // a supervisor on trial: his edit waits in the log until the developer accepts it
      logMod('تحرير بانتظار الموافقة', key, note, before: before, after: after, pending: true);
      return true;
    }
    Store.i.setEdit(key, poet: poet, lines: lines);
    try {
      final doc = _db.collection('config').doc('edits');
      if (poet == null && lines == null) {
        await doc.update({FieldPath(['m', key]): FieldValue.delete(), 'at': _now}).timeout(const Duration(seconds: 15));
      } else {
        // A list within a list is not stored by the server: the verses go as one text.
        await doc.set({
          'm': {
            key: {'poet': poet ?? '', 'l': jsonEncode(lines ?? const [])}
          },
          'at': _now,
        }, SetOptions(merge: true)).timeout(const Duration(seconds: 15));
      }
      logMod(poet == null && lines == null ? 'إرجاع الأصل' : 'تحرير', key, note, before: before, after: after, keepBefore: true);
      return true;
    } catch (_) {
      before == null ? Store.i.setEdit(key) : Store.i.setEdit(key, poet: before['poet'] as String?, lines: Store.linesOf(before['lines']));
      return false;
    }
  }

  /// Who sorts a poet's pieces into «موثوق» and «مشكوك فيه».
  bool get canReview => modCan('مراجعة القصائد');

  /// Marks a piece trusted ('ok'), doubtful ('doubt|why') or not reviewed ('').
  Future<bool> setReview(Poem p, String state) =>
      setEdit('rv:${p.fromShahid ? 's${p.shahidId}' : 'p${p.id}'}', poet: state.isEmpty ? null : state, lines: state.isEmpty ? null : const [], note: p.firstVerse.join(' … '));

  /// Who may write the hard words of a verse and how it is read on its meter.
  bool get canVerseNotes => modCan('تحرير') || modCan('غريب الألفاظ');

  /// The notes under one verse: its hard words with their meanings, and the verse as it is pronounced
  /// on its meter («وَمُعْتَرِضُ تْرُكِ عْتِمَادَ مَقَالِهِي»). Empty both: the notes are taken away.
  Future<bool> setVerseNote(String piece, int verse, {List<List<String>> words = const [], String say = ''}) {
    final w = [for (final x in words) if (x.isNotEmpty && x.first.trim().isNotEmpty) [x.first.trim(), x.length > 1 ? x[1].trim() : '']];
    final m = {if (w.isNotEmpty) 'g': w, if (say.trim().isNotEmpty) 'w': say.trim()};
    return setEdit('gw:$piece:$verse', poet: m.isEmpty ? null : jsonEncode(m), lines: m.isEmpty ? null : const [], note: 'غريب الألفاظ والنطق، البيت $verse');
  }

  /// Who may correct a poet's own details (name, era, year of death, a word about him).
  bool get canPoetInfo => modCan('تحرير') || modCan('معلومات الشعراء');

  /// Saves a poet's corrected details for every reader; empty fields keep what the app had.
  /// A new name moves all his pieces (the book's, the shown and the cited) under it.
  Future<bool> setPoetInfo(String nameNow, {String name = '', String era = '', String death = '', String bio = ''}) async {
    final key = 'pi:${Library.origNameOf(nameNow)}';
    final orig = key.substring(3);
    final m = {if (name.trim().isNotEmpty && name.trim() != orig) 'name': name.trim(), if (era.trim().isNotEmpty) 'era': era.trim(), if (death.trim().isNotEmpty) 'death': death.trim(), if (bio.trim().isNotEmpty) 'bio': bio.trim()};
    return setEdit(key, poet: m.isEmpty ? null : jsonEncode(m), lines: m.isEmpty ? null : const [], note: m.isEmpty ? 'إرجاع معلومات $orig' : 'معلومات الشاعر $orig');
  }

  /// Who may correct the book's own selections, and who the scholars' pieces and the diwans:
  /// «تحرير» covers both, and each has a narrower power of its own.
  bool get canEditPoems => modCan('تحرير') || modCan('تحرير المختارات');
  bool get canEditPieces => modCan('تحرير') || modCan('تحرير الشواهد');

  /// A supervisor with «تعديل الاقتباسات» corrects the text of a reader's quote in «قوافي».
  Future<bool> editQuote(Doc q, List<List<String>> lines) async {
    if (lines.isEmpty || !can('تعديل الاقتباسات')) return false;
    final data = <String, dynamic>{
      'a': lines.first[0],
      'b': lines.first.length > 1 ? lines.first[1] : '',
      'more': [
        for (final l in lines.skip(1)) {'a': l[0], 'b': l.length > 1 ? l[1] : ''}
      ],
      'fixed': true,
    };
    try {
      await _db.collection('quotes').doc('${q['id']}').update(data).timeout(const Duration(seconds: 15));
      q.addAll(data);
      logMod('تعديل اقتباس', 'q:${q['id']}:${q['uid']}', lines.first.join(' … '), before: {
        'lines': [
          [q['a'] ?? '', q['b'] ?? ''],
          for (final m in q['more'] as List? ?? []) [m['a'] ?? '', m['b'] ?? '']
        ]
      });
      notifyListeners();
      return true;
    } catch (_) {
      return false;
    }
  }

  /// A supervisor with «إخفاء الاقتباسات» takes a quote out of «قوافي» without deleting it, or returns it.
  Future<bool> modHideQuote(Doc q, bool on) async {
    if (!can('إخفاء الاقتباسات')) return false;
    try {
      await _db.collection('quotes').doc('${q['id']}').update({'modHidden': on}).timeout(const Duration(seconds: 15));
      q['modHidden'] = on;
      logMod(on ? 'إخفاء اقتباس' : 'إظهار اقتباس', 'q:${q['id']}:${q['uid']}', '${q['a'] ?? ''} … ${q['b'] ?? ''}');
      notifyListeners();
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Who may edit the poems for memorizing: the developer, and a supervisor given «تحرير» or «متون».
  bool get canMatn => Store.i.developer || (!isDev && (can('تحرير') || can('متون')));

  /// Saves «تحرير المنظومة» for every reader (null takes the poem back to the shipped text).
  /// A short edit rides in the corrections' record, which every phone reads anyway; a long one
  /// stands in records of its own, read once by whoever opens that poem.
  /// The red marks of a matn, for everyone: null goes back to what the text itself tells.
  Future<bool> setMatnTags(Matn m, List<String>? tags) async {
    final key = 'mt:${m.id}';
    final before = m.tags;
    try {
      final doc = _db.collection('config').doc('edits');
      if (tags == null) {
        await doc.update({FieldPath(['m', key]): FieldValue.delete(), 'at': _now}).timeout(const Duration(seconds: 15));
        Store.i.setEdit(key);
      } else {
        await doc.set({
          'm': {
            key: {'poet': jsonEncode(tags), 'l': '[]'}
          },
          'at': _now,
        }, SetOptions(merge: true)).timeout(const Duration(seconds: 15));
        Store.i.setEdit(key, poet: jsonEncode(tags), lines: const []);
      }
      logMod('علامات متن', 'm:${m.id}', '${m.title}: ${tags == null ? 'الأصل' : (tags.isEmpty ? 'بلا علامة' : tags.join('، '))}', before: {'tags': before}, after: {'tags': tags ?? m.tags});
      return true;
    } catch (_) {
      return false;
    }
  }

  /// The red marks of a piece («حرف ناقص»…) under [key] ('pt:<id>' a selection, 'st:<id>' a cited verse or a diwan piece),
  /// or its attribution mark under 'pa:<id>' (one word in the list). `null` returns to what the app shipped.
  Future<bool> setTags(String key, String title, List<String>? tags, {Object? before}) async {
    try {
      final doc = _db.collection('config').doc('edits');
      if (tags == null) {
        await doc.update({FieldPath(['m', key]): FieldValue.delete(), 'at': _now}).timeout(const Duration(seconds: 15));
        Store.i.setEdit(key);
      } else {
        await doc.set({
          'm': {
            key: {'poet': jsonEncode(tags), 'l': '[]'}
          },
          'at': _now,
        }, SetOptions(merge: true)).timeout(const Duration(seconds: 15));
        Store.i.setEdit(key, poet: jsonEncode(tags), lines: const []);
      }
      Library.refresh();
      logMod(key.substring(1, 3) == 'a:' ? 'علامة النسبة' : 'علامات بيت', key, '$title: ${tags == null ? 'الأصل' : (tags.isEmpty ? 'بلا علامة' : tags.join('، '))}', before: {'tags': before is List ? before : const []}, after: {'tags': tags ?? const []}, keepBefore: true);
      return true;
    } catch (_) {
      return false;
    }
  }

  bool get canTag => modCan('علامات الأبيات');
  bool get canStatus => modCan('علامة النسبة');

  /// The verses that differ between two versions of a poem: [number, before, after] for each,
  /// with an empty side for a verse added or taken out (kept short for the log).
  static List<List<Object>> changedVerses(List<List<String>> b, List<List<String>> a) {
    final out = <List<Object>>[];
    final n = b.length > a.length ? b.length : a.length;
    for (var i = 0; i < n && out.length < 60; i++) {
      final x = i < b.length ? b[i].join(' … ') : '', y = i < a.length ? a[i].join(' … ') : '';
      if (x != y) out.add([i + 1, x, y]);
    }
    return out;
  }

  Future<bool> setMatn(Matn m, List<Object>? delta) async {
    final key = 'm:${m.id}';
    final before = Store.i.edits[key];
    final was = [for (final l in m.lines) [...l]];
    final doc = _db.collection('config').doc('edits');
    const t = Duration(seconds: 25);
    try {
      if (delta == null) {
        await doc.update({FieldPath(['m', key]): FieldValue.delete(), 'at': _now}).timeout(t);
        Store.i.setMatnEdit(m.id, null);
        logMod('إرجاع الأصل', key, m.title, before: {'ch': changedVerses(was, m.lines)}, after: {'n': m.lines.length});
        return true;
      }
      final text = jsonEncode(delta);
      if (text.length <= 9000) {
        await doc.set({
          'm': {
            key: {'poet': '', 'l': text, 'ref': FieldValue.delete(), 'n': FieldValue.delete()}
          },
          'at': _now,
        }, SetOptions(merge: true)).timeout(t);
        Store.i.setMatnEdit(m.id, {'poet': '', 'lines': delta});
      } else {
        const part = 240000;
        final n = (text.length / part).ceil();
        final ref = _now;
        for (var i = 0; i < n; i++) {
          final end = (i + 1) * part;
          await _db.collection('config').doc('matn_${m.id}_$i').set({'l': text.substring(i * part, end > text.length ? text.length : end), 'ref': ref}).timeout(t);
        }
        await doc.set({
          'm': {
            key: {'poet': '', 'l': '', 'ref': ref, 'n': n}
          },
          'at': _now,
        }, SetOptions(merge: true)).timeout(t);
        Store.i.keepMatnBig(m.id, ref, delta);
        Store.i.setMatnEdit(m.id, {'poet': '', 'ref': ref, 'n': n});
      }
      logMod('تحرير منظومة', key, m.title, before: {'ch': changedVerses(was, m.lines)}, after: {'n': m.lines.length});
      return true;
    } catch (_) {
      Store.i.setMatnEdit(m.id, before);
      return false;
    }
  }

  final _matnBusy = <String>{};

  /// A long edit of this poem that the phone has not read yet: read it once and keep it.
  Future<void> ensureMatn(Matn m) async {
    final x = Store.i.edits['m:${m.id}'];
    final ref = x?['ref'];
    // tried once in a sitting, whatever came of it: a page that draws again never reads again
    if (ref == null || !ready || Store.i.hasMatnBig(m.id, ref) || !_matnBusy.add('${m.id}:$ref')) return;
    try {
      final n = (x?['n'] as num?)?.toInt() ?? 1;
      final b = StringBuffer();
      for (var i = 0; i < n; i++) {
        final d = await _db.collection('config').doc('matn_${m.id}_$i').get();
        if (d.data()?['ref'] != ref) return;
        b.write(d.data()?['l'] ?? '');
      }
      final delta = jsonDecode(b.toString());
      if (delta is List) Store.i.keepMatnBig(m.id, ref, delta);
    } catch (_) {}
  }

  /// Takes a verse out of «بيت اليوم» (or puts it back): the developer keeps his list with the app's
  /// settings; a supervisor given «بيت اليوم» writes it beside the hidden marks, which every reader reads.
  void skipDay(int id, {bool back = false, String verse = ''}) {
    final s = Store.i;
    if (s.developer || isDev) {
      final d = {...s.daySkip};
      back ? d.remove(id) : d.add(id);
      s.setDaySkip(d);
      if (back && s.modDaySkip.contains(id)) {
        s.setModDaySkip(s.modDaySkip.where((x) => x != id));
        _db.collection('config').doc('marks').update({'daySkip': FieldValue.arrayRemove([id])}).then((_) {}, onError: (_) {});
      }
      return;
    }
    if (!ready || !signedIn || !can('بيت اليوم')) return;
    s.setModDaySkip(back ? s.modDaySkip.where((x) => x != id) : {...s.modDaySkip, id});
    _db.collection('config').doc('marks').update({'daySkip': back ? FieldValue.arrayRemove([id]) : FieldValue.arrayUnion([id])}).then((_) {}, onError: (_) {});
    logMod(back ? 'أرجع بيتاً إلى بيت اليوم' : 'أبعد بيتاً من بيت اليوم', 'day:$id', verse);
  }

  /// The developer brings back every verse taken out, his and the supervisors'.
  void unskipAllDays() {
    if (!(Store.i.developer || isDev)) return;
    Store.i.setDaySkip({});
    Store.i.setModDaySkip(const []);
    _db.collection('config').doc('marks').update({'daySkip': <int>[]}).then((_) {}, onError: (_) {});
  }

  /// A verse was hidden or shown again: the supervisor's own list on the server follows.
  /// A supervisor with «أشهر الأبيات» marks a poet's best-known verse: one small write of his own.
  /// A supervisor given «ترتيب الأزرار» orders, hides and sizes the «تصفّح» buttons, and shows or hides the map.
  void _browseChanged({bool? map}) {
    if (!ready || !signedIn || isDev || !can('ترتيب الأزرار')) return;
    final s = Store.i;
    final up = <String, dynamic>{
      if (map == null) 'browse': jsonEncode({'order': s.browseOrder, 'hidden': s.browseHidden.toList(), 'sizes': s.browseSizes, 'skip': s.daySkip.toList()}),
      if (map != null) 'features.map': map,
    };
    _db.collection('config').doc('app').update(up).then((_) {}, onError: (_) {});
    logMod(map == null ? 'رتّب أزرار «تصفّح»' : (map ? 'أظهر خريطة الشعر' : 'أخفى خريطة الشعر'), 'browse', '');
  }

  /// A supervisor given «توثيق» puts or takes off the blue mark: one small write of his own.
  void _verifiedChanged(String key, bool on) {
    if (!ready || !signedIn || isDev || !can('توثيق')) return;
    _db.collection('config').doc('marks').update({'verified': on ? FieldValue.arrayUnion([key]) : FieldValue.arrayRemove([key])}).then((_) {}, onError: (_) {});
    logMod(on ? 'توثيق' : 'إلغاء توثيق', key, '');
  }

  void _famousChanged(String key, bool on) {
    if (!ready || !signedIn || isDev || !can('أشهر الأبيات')) return;
    _db.collection('config').doc('marks').update({'famous': on ? FieldValue.arrayUnion([key]) : FieldValue.arrayRemove([key])}).then((_) {}, onError: (_) {});
    logMod(on ? 'علامة أشهر بيت' : 'نزع علامة أشهر بيت', key, '');
  }

  /// Hidden verse → «the supervisor's name|when»: kept beside the supervisors' hidden list.
  late final Map<String, dynamic> hidBy = () {
    try {
      return Map<String, dynamic>.from(jsonDecode(_p.getString('hidBy') ?? '{}') as Map);
    } catch (_) {
      return <String, dynamic>{};
    }
  }();
  void _takeHidBy(Object? m) {
    if (m is! Map) return;
    hidBy
      ..clear()
      ..addAll(Map<String, dynamic>.from(m));
    _p.setString('hidBy', jsonEncode(hidBy));
  }

  /// Who hid this verse and when (0 when unknown); the developer himself when no supervisor did.
  (String, int) hiddenBy(String key) {
    final v = '${hidBy[key] ?? ''}';
    if (v.isEmpty) return (Store.i.modHidden.contains(key) ? 'مشرف' : 'المطوّر', 0);
    final i = v.lastIndexOf('|');
    return (v.substring(0, i), int.tryParse(v.substring(i + 1)) ?? 0);
  }

  void _hiddenChanged(String key, bool on, bool wasMod) {
    if (!ready || !signedIn) return;
    final mod = !isDev && can('إخفاء');
    if (!mod && !(isDev && !on && wasMod)) return;
    if (mod && on) Store.i.setModHidden({...Store.i.modHidden, key});
    // who hid it and when, for the developer to see under the hidden verse
    if (mod && on) {
      hidBy[key] = '$name|$_now';
    } else {
      hidBy.remove(key);
    }
    _p.setString('hidBy', jsonEncode(hidBy));
    _db.collection('config').doc('marks').update({
      'modHidden': on ? FieldValue.arrayUnion([key]) : FieldValue.arrayRemove([key]),
      FieldPath(['hidBy', key]): mod && on ? '$name|$_now' : FieldValue.delete(),
    }).then((_) {}, onError: (_) {});
    if (mod) {
      final part = key.split(':');
      final p = part.length == 3 ? Library.byId[int.tryParse(part[1])] : null;
      final v = part.length == 3 ? (int.tryParse(part[2]) ?? 0) : 0;
      logMod(on ? 'إخفاء بيت' : 'إظهار بيت', key, p != null && v >= 1 && v <= p.lines.length ? p.lines[v - 1].join(' … ') : '');
    }
  }

  /// One line in the supervisors' log, for the developer to read. The developer's own work is not logged.
  void logMod(String what, String key, String text, {Object? before, Object? after, bool pending = false, bool keepBefore = false, String target = ''}) {
    if (isDev || !signedIn) return;
    String cut(Object? o) {
      try {
        final t = jsonEncode(o);
        return t.length > 30000 ? 'null' : t;
      } catch (_) {
        return 'null';
      }
    }

    _db.collection('modlog').add({
      'uid': uid,
      'email': user?.email ?? '',
      'name': name,
      'what': what,
      'key': key,
      'text': text.length > 160 ? text.substring(0, 160) : text,
      'at': _now,
      if (before != null || after != null || pending || keepBefore) 'b': cut(before),
      if (after != null) 'a': cut(after),
      if (pending) 'pend': true,
      if (target.isNotEmpty) 'target': target,
    }).then((_) {}, onError: (_) {});
  }

  /// The kind of a line in the log, for the tabs at the top.
  static String logKind(Doc x) {
    final w = '${x['what']}';
    if (x['pend'] == true) return 'بانتظارك';
    if (w.contains('حظر') || w.contains('إيقاف') || w.contains('إنذار')) return 'حظر';
    if (w.contains('حذف')) return 'حذف';
    if (w.contains('تحرير') || w.contains('تعديل') || w.contains('إرجاع الأصل') || w.contains('علام')) return 'تعديل';
    if (w.contains('إخفاء') || w.contains('إظهار') || w.contains('المسودة')) return 'إخفاء';
    if (w.contains('شارات')) return 'شارات';
    return 'أخرى';
  }

  /// Ban, stop and delete: shown in red, and in the developer's notifications.
  static bool logDanger(Doc x) {
    final k = logKind(x);
    return (k == 'حظر' || k == 'حذف') && !'${x['what']}'.contains('رفع');
  }

  List<Doc>? _todayLog;
  int _todayLogAt = 0;

  /// Today's lines, for the developer's notifications (kept ten minutes, so opening the bell again reads nothing).
  Future<List<Doc>> modLogToday() async {
    if (!isDev) return [];
    if (_todayLog != null && _now - _todayLogAt < 600000) return _todayLog!;
    final d = DateTime.now();
    try {
      _todayLog = _docs(await _db.collection('modlog').where('at', isGreaterThanOrEqualTo: DateTime(d.year, d.month, d.day).millisecondsSinceEpoch).orderBy('at', descending: true).limit(200).get());
      _todayLogAt = _now;
    } catch (_) {
      _todayLog = [];
    }
    return _todayLog!;
  }

  /// A supervisor's own lines (his page «سجلّي»).
  Future<List<Doc>> myModLog() async {
    try {
      return _docs(await _db.collection('modlog').where('uid', isEqualTo: uid).limit(300).get())..sort((a, b) => ((b['at'] ?? 0) as num).compareTo((a['at'] ?? 0) as num));
    } catch (_) {
      return [];
    }
  }

  /// The developer puts back what a supervisor did, and the line says so (with why).
  Future<String?> undoMod(Doc x, String why) async {
    if (!isDev) return 'للمطوّر وحده';
    final w = '${x['what']}', key = '${x['key'] ?? ''}';
    final k = key.split(':');
    Object? b;
    try {
      b = x['b'] == null ? null : jsonDecode('${x['b']}');
    } catch (_) {}
    var ok = false;
    if (x['pend'] == true) {
      ok = true; // a waiting edit was never shown: refusing it is enough
    } else if (w == 'تحرير' || w == 'إرجاع الأصل') {
      if (!x.containsKey('b')) return 'هذا سطر قديم لا يحفظ ما كان قبله: افتح البيت وأرجعه بيدك.';
      ok = b is Map ? await setEdit(key, poet: '${b['poet'] ?? ''}', lines: Store.linesOf(b['lines'])) : await setEdit(key);
    } else if ((w == 'علامات بيت' || w == 'علامة النسبة') && b is List) {
      ok = await setTags(key, 'إرجاع', [for (final t in b) if ('$t'.isNotEmpty) '$t']);
    } else if (w == 'إخفاء بيت' || w == 'إظهار بيت') {
      Store.i.setHidden(key, w == 'إظهار بيت');
      ok = true;
    } else if (k.first == 's' && b is Map && b['state'] is num) {
      ok = await setShahid(key.substring(2), (b['state'] as num).toInt());
    } else if (w == 'إخفاء اقتباس' || w == 'إظهار اقتباس') {
      ok = await modHideQuote(<String, dynamic>{'id': k[1], 'uid': k.length > 2 ? k[2] : ''}, w == 'إظهار اقتباس');
    } else if (w == 'تعديل اقتباس' && b is Map) {
      ok = await editQuote(<String, dynamic>{'id': k[1], 'uid': k.length > 2 ? k[2] : ''}, Store.linesOf(b['lines']) ?? const []);
    } else if (w == 'حظر') {
      ok = await banUser(k[1], false, '');
    } else if (w.startsWith('إيقاف')) {
      ok = await suspendUser(k[1], 0, '');
    } else if (w == 'شارات' && b is List) {
      ok = await setTitles(k[1], [for (final t in b) '$t']);
    } else if (w == 'حذف رسالة' && b is Map) {
      ok = await restoreForumMessage(Map<String, dynamic>.from(b));
    } else if (w == 'حذف اقتباس' && b is Map) {
      try {
        await _db.collection('quotes').doc(k[1]).set(Map<String, dynamic>.from(b));
        ok = true;
      } catch (_) {}
    } else {
      return 'لا إرجاع لهذا النوع بعد.';
    }
    if (!ok) return 'تعذّر الإرجاع، حاول ثانية.';
    try {
      await _db.collection('modlog').doc('${x['id']}').update({'undone': {'at': _now, 'why': why}, 'pend': FieldValue.delete()});
      x['undone'] = {'at': _now, 'why': why};
      x.remove('pend');
    } catch (_) {}
    return null;
  }

  /// The developer accepts a waiting edit: it reaches the readers now.
  Future<bool> approveMod(Doc x) async {
    if (!isDev) return false;
    Object? a;
    try {
      a = x['a'] == null ? null : jsonDecode('${x['a']}');
    } catch (_) {}
    final key = '${x['key']}';
    final ok = a is Map ? await setEdit(key, poet: '${a['poet'] ?? ''}', lines: Store.linesOf(a['lines'])) : await setEdit(key);
    if (!ok) return false;
    try {
      await _db.collection('modlog').doc('${x['id']}').update({'pend': FieldValue.delete(), 'what': 'تحرير (وافقتَ عليه)', 'okAt': _now});
      x.remove('pend');
      x['what'] = 'تحرير (وافقتَ عليه)';
    } catch (_) {}
    return true;
  }

  /// A forum message a supervisor deleted goes back to its day.
  Future<bool> restoreForumMessage(Map<String, dynamic> m) async {
    final day = ((m['at'] ?? 0) as num) ~/ 86400000;
    final part = (m['part'] as num?)?.toInt() ?? 0;
    m.remove('part');
    try {
      await _db.collection('forum').doc('d${day}_$part').set({
        'msgs': FieldValue.arrayUnion([m])
      }, SetOptions(merge: true));
      _db.collection('forum').doc('state').update({
        'gone': FieldValue.arrayRemove(['${m['id']}'])
      }).then((_) {}, onError: (_) {});
      return true;
    } catch (_) {
      return false;
    }
  }

  /// The log is the developer's, and a supervisor's who was given «سجلّ المشرفين».
  bool get canSeeLog => isDev || can('سجلّ المشرفين');

  Future<List<Doc>> modLog() async {
    try {
      return _docs(await _db.collection('modlog').orderBy('at', descending: true).limit(400).get());
    } catch (_) {
      return [];
    }
  }

  void banDevice(String device, bool on) {
    if (device.isEmpty) return;
    final l = bannedDevices;
    on ? l.add(device) : l.remove(device);
    _p.setStringList('bannedDevices', l.toSet().toList());
    notifyListeners();
    _schedulePush();
  }

  Future<bool> _mod(String userUid, Map<String, dynamic> data) async {
    try {
      await _db.collection('users').doc(userUid).update(data);
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Badges the developer gives a reader («الشارح», «المقتبس»…). Kept in
  /// «grants», which only the developer and the supervisors may change.
  Future<bool> setTitles(String userUid, List<String> titles, {List<String>? before}) async {
    final ok = await _mod(userUid, {'grants.titles': titles});
    if (ok) logMod('شارات', 'u:$userUid', titles.join('، '), before: before);
    return ok;
  }

  /// «gold» for the developer, «blue» for a subscriber, '' otherwise.
  String get mark => isDev ? 'gold' : (plus ? 'blue' : '');

  /// A written warning: it reaches the reader in his messages.
  Future<bool> warnUser(String userUid, String text, {String name = ''}) async {
    final ok = await _warn(userUid, text);
    if (ok) logMod('إنذار', 'u:$userUid', text, target: name);
    return ok;
  }

  Future<bool> _warn(String userUid, String text) => _mod(userUid, {
        'grants.warns': FieldValue.arrayUnion([
          {'text': text, 'at': _now}
        ]),
        'grants.nWarn': FieldValue.increment(1),
        'grants.inbox': FieldValue.arrayUnion([
          {'text': 'إنذار: $text', 'at': _now}
        ]),
      });
  Future<bool> suspendUser(String userUid, int days, String reason, {String name = ''}) async {
    final ok = await _mod(userUid, {'grants.until': days <= 0 ? 0 : _now + days * 86400000, 'grants.reason': reason, 'grants.at': _now});
    if (ok) logMod(days <= 0 ? 'رفع الإيقاف' : 'إيقاف ${Ar.num(days)} أيام', 'u:$userUid', reason, target: name);
    return ok;
  }

  Future<bool> banUser(String userUid, bool on, String reason, {String name = ''}) async {
    final ok = await _mod(userUid, {'banned': on, 'grants.reason': reason, 'grants.at': _now, if (!on) 'grants.until': 0});
    if (ok) logMod(on ? 'حظر' : 'رفع الحظر', 'u:$userUid', reason, target: name);
    return ok;
  }
  Future<bool> setNoMsg(String userUid, bool on) => _mod(userUid, {'grants.noMsg': on});

  /// How many messages one reader may send the developer each day (null: back to the usual 1 / 20).
  Future<bool> setMsgLimit(String userUid, int? n) => _mod(userUid, {'grants.msgLimit': n == null ? FieldValue.delete() : n});

  /// How many pictures one reader may send the developer each day (null: back to one).
  Future<bool> setPicLimit(String userUid, int? n) => _mod(userUid, {'grants.picLimit': n == null ? FieldValue.delete() : n});

  /// The developer's private note about one reader: nobody else can read it.
  Future<String?> devNote(String userUid) async {
    try {
      return '${(await _db.collection('devnotes').doc(userUid).get()).data()?['text'] ?? ''}';
    } catch (_) {
      return null;
    }
  }

  Future<bool> setDevNote(String userUid, String text) async {
    try {
      await _db.collection('devnotes').doc(userUid).set({'text': text.trim(), 'at': _now});
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Pictures of the conversations older than thirty days leave the server (each phone keeps its copy).
  /// Run by the developer's phone, at most once a day.
  Future<void> cleanDmPics() async {
    if (!isDev || _now - (_p.getInt('dmPicsCleanAt') ?? 0) < 86400000) return;
    _p.setInt('dmPicsCleanAt', _now);
    try {
      final old = await _db.collection('pics').where('dmAt', isLessThan: _now - 30 * 86400000).limit(40).get();
      for (final d in old.docs) {
        await d.reference.delete();
      }
    } catch (_) {}
  }

  /// «الأبيات المقترحة»: what readers suggested and the developer accepted. One record for all of
  /// them, read at most once a day.
  Future<List<Doc>> suggested({bool refresh = false}) async {
    if (!refresh && _now - (_p.getInt('suggestedAt') ?? 0) < 86400000) {
      try {
        return [for (final x in jsonDecode(_p.getString('suggested') ?? '[]') as List) Map<String, dynamic>.from(x as Map)];
      } catch (_) {}
    }
    try {
      final d = await _db.collection('config').doc('suggested').get();
      final l = [for (final x in d.data()?['list'] as List? ?? const []) Map<String, dynamic>.from(x as Map)];
      _p.setString('suggested', jsonEncode(l));
      _p.setInt('suggestedAt', _now);
      return l;
    } catch (_) {
      try {
        return [for (final x in jsonDecode(_p.getString('suggested') ?? '[]') as List) Map<String, dynamic>.from(x as Map)];
      } catch (_) {
        return [];
      }
    }
  }

  Future<bool> addSuggested({required String poet, required String text, required String by, required String byName}) async {
    try {
      await _db.collection('config').doc('suggested').set({
        'list': FieldValue.arrayUnion([
          {'poet': poet.trim(), 'text': text.trim(), 'by': by, 'byName': byName, 'at': _now}
        ])
      }, SetOptions(merge: true));
      _p.remove('suggestedAt');
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<bool> removeSuggested(Doc item) async {
    try {
      await _db.collection('config').doc('suggested').update({
        'list': FieldValue.arrayRemove([item])
      });
      _p.remove('suggestedAt');
      return true;
    } catch (_) {
      return false;
    }
  }

  /// The developer's announcement: a thin red line on the home page, above «بيت الذهب».
  /// It travels with the app's settings, which every phone reads anyway.
  Map<String, dynamic> get ann {
    try {
      return Map<String, dynamic>.from(jsonDecode(_p.getString('ann') ?? '{}') as Map);
    } catch (_) {
      return {};
    }
  }

  /// The announcement to show now, or '' (none, ended, or closed by this reader).
  String get annText {
    final a = ann;
    final t = '${a['text'] ?? ''}'.trim();
    if (t.isEmpty || a['on'] != true) return '';
    final until = (a['until'] ?? 0) as num;
    if (until > 0 && until < _now) return '';
    // scheduled: not before its day
    if (((a['from'] ?? 0) as num) > _now) return '';
    if (_p.getString('annClosed') == '${a['id']}') return '';
    return t;
  }

  void closeAnn() {
    _p.setString('annClosed', '${ann['id']}');
    notifyListeners();
  }

  /// [days] 0: stays until the developer switches it off.
  void setAnn(String text, {required bool on, int days = 0, int from = 0}) {
    if (!isDev) return;
    final start = from > _now ? from : _now;
    _p.setString('ann', jsonEncode({'text': text.trim(), 'on': on, 'from': from > _now ? from : 0, 'until': days <= 0 ? 0 : start + days * 86400000, 'id': '$_now'}));
    _schedulePush();
    notifyListeners();
  }

  /// The forced update: {on, min}. Off until the developer switches it on; builds below
  /// [min] are then asked to update. It travels with the app's settings.
  Map<String, dynamic> get force {
    try {
      return Map<String, dynamic>.from(jsonDecode(_p.getString('force') ?? '{}') as Map);
    } catch (_) {
      return {};
    }
  }

  void setForce(bool on, int min) {
    if (!isDev) return;
    _p.setString('force', jsonEncode({'on': on, 'min': min, 'at': _now}));
    _schedulePush();
    notifyListeners();
  }

  /// The developer writes first: it lands in the reader's messages.
  Future<bool> inboxSend(String userUid, String text) => _mod(userUid, {
        'grants.inbox': FieldValue.arrayUnion([
          {'text': text.trim(), 'at': _now}
        ])
      });

  /// 0 banned, 1 suspended now, 2 warned.
  Future<List<Doc>> flagged(int kind) async {
    try {
      final u = _db.collection('users');
      final q = await [
        u.where('banned', isEqualTo: true),
        u.where('grants.until', isGreaterThan: _now),
        u.where('grants.nWarn', isGreaterThan: 0),
      ][kind]
          .limit(200)
          .get();
      return [
        for (final d in q.docs) {...d.data(), 'uid': d.id}
      ];
    } catch (_) {
      return [];
    }
  }

  // ------------------------------------------------------------ duels

  /// Creates a duel: both play the same five verses. Returns its id.
  Future<String?> newDuel(Doc opponent, List<(Poem, int)> picks) async {
    if (!signedIn) return null;
    try {
      final ref = await _db.collection('tests').add({
        'teacher': uid,
        'teacherName': name,
        'teacherPublicId': publicId,
        'students': ['${opponent['uid']}'],
        'oppName': '${opponent['name'] ?? 'قارئ'}',
        'oppPublicId': '${opponent['publicId'] ?? ''}',
        'kind': 'duel',
        'picks': [
          for (final x in picks) '${x.$1.id}:${x.$2}'
        ],
        'results': <String, dynamic>{},
        'at': _now,
      });
      return ref.id;
    } catch (_) {
      return null;
    }
  }

  Future<List<Doc>> duels() async {
    if (!signedIn) return [];
    try {
      final a = await _db.collection('tests').where('teacher', isEqualTo: uid).limit(40).get();
      final b = await _db.collection('tests').where('students', arrayContains: uid).limit(40).get();
      return [..._docs(a), ..._docs(b)].where((t) => t['kind'] == 'duel').toList()..sort((x, y) => ((y['at'] ?? 0) as num).compareTo((x['at'] ?? 0) as num));
    } catch (_) {
      return [];
    }
  }
}
