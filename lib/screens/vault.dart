import 'dart:convert';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_ai/firebase_ai.dart';
import 'package:flutter/foundation.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:async';

import '../data.dart';
import '../services/cloud.dart';
import '../ui.dart';
import 'cloud_ui.dart' show DevChatScreen;
import 'lists.dart';
import 'qawafi.dart';

/// Profile backgrounds.
///
/// A picture waits in Firestore (`backgrounds/{uid}`, as text) until the developer or a
/// «صور» supervisor accepts it. Accepted pictures are then copied by the storage repository
/// (Cloudflare: muntaqayat-store) into its `bg/` folder, and the copy in Firestore is
/// dropped, so only the status and the file's number stay in Firebase.
class Vault {
  /// The store on Cloudflare (R2) that keeps the accepted pictures.
  static const store = 'https://muntaqayat-store.www774475437.workers.dev';

  /// The most a picture may weigh as bytes (a Firestore record holds one megabyte, as text).
  static const maxBytes = 700 * 1000;

  /// On for everyone unless the developer switches it off.
  static bool get backgrounds => Cloud.i.ready && (Store.i.features['bg'] ?? true);

  static CollectionReference<Map<String, dynamic>> get _col => FirebaseFirestore.instance.collection('backgrounds');

  /// The developer and every supervisor: their pictures show at once, with no review.
  static bool get staff => Cloud.i.isStaff;

  /// May this account review the waiting pictures?
  static bool get reviewer => Cloud.i.can('صور');

  static String fileUrl(String uid, dynamic v) => '$store/bg/${uid}_$v.jpg';

  static final _cache = <String, Map<String, dynamic>?>{};

  /// The owner's own accepted picture while its copy is still in Firebase (his circle shows it at once).
  static Uint8List? ownBytes;
  static String ownUid = '';

  /// The list as the phone holds it now, if it was read already.
  static Map<String, dynamic>? get indexNow => _index;

  // ---- the list of accepted backgrounds, read from the storage repository (no database read)
  static Map<String, dynamic>? _index;
  static int _indexAt = 0;
  static Future<Map<String, dynamic>>? _indexJob;

  /// Account → number of its accepted picture. Fetched once, then kept for half an hour.
  static Future<Map<String, dynamic>> index() {
    final now = DateTime.now().millisecondsSinceEpoch;
    if (_index != null && now - _indexAt < 30 * 60000) return Future.value(_index);
    return _indexJob ??= () async {
      try {
        final r = await http.get(Uri.parse('$store/bg/index.json')).timeout(const Duration(seconds: 15));
        if (r.statusCode == 200) {
          _index = Map<String, dynamic>.from(jsonDecode(utf8.decode(r.bodyBytes)) as Map);
          _indexAt = DateTime.now().millisecondsSinceEpoch;
        }
      } catch (_) {}
      _indexJob = null;
      return _index ?? <String, dynamic>{};
    }();
  }

  // ---- a member's picture waits on his phone and leaves with the three-hour batch
  static const batch = Duration(hours: 3);
  static Timer? _timer;

  static Future<int> queuedDue() async {
    final p = await SharedPreferences.getInstance();
    return p.getString('bgQueue:${Cloud.i.uid}') == null ? 0 : (p.getInt('bgQueueDue:${Cloud.i.uid}') ?? 0);
  }

  static Future<Uint8List?> queued() async {
    final p = await SharedPreferences.getInstance();
    final t = p.getString('bgQueue:${Cloud.i.uid}');
    try {
      return t == null ? null : base64Decode(t);
    } catch (_) {
      return null;
    }
  }

  static Future<void> queue(Uint8List jpeg) async {
    final p = await SharedPreferences.getInstance();
    final now = DateTime.now().millisecondsSinceEpoch;
    // the moment the next batch of likes leaves
    final last = p.getInt('likeLast') ?? 0;
    var due = last + batch.inMilliseconds;
    if (due < now || due > now + batch.inMilliseconds) due = now + batch.inMilliseconds;
    await p.setString('bgQueue:${Cloud.i.uid}', base64Encode(jpeg));
    await p.setInt('bgQueueDue:${Cloud.i.uid}', due);
    tick();
  }

  static Future<void> unqueue() async {
    final p = await SharedPreferences.getInstance();
    await p.remove('bgQueue:${Cloud.i.uid}');
    await p.remove('bgQueueDue:${Cloud.i.uid}');
  }

  /// Sends the waiting picture once its batch time has come. Called when the app opens.
  static Future<void> tick() async {
    _timer?.cancel();
    if (!Cloud.i.signedIn) return;
    final due = await queuedDue();
    if (due == 0) return;
    final wait = due - DateTime.now().millisecondsSinceEpoch;
    if (wait > 0) {
      _timer = Timer(Duration(milliseconds: wait + 2000), tick);
      return;
    }
    final b = await queued();
    if (b == null) return unqueue();
    final r = await upload(b);
    if (r == 'fail') {
      // no connection: tried again in a quarter of an hour
      _timer = Timer(const Duration(minutes: 15), tick);
    } else {
      await unqueue();
    }
  }

  /// The record of one member's background (null when he has none, or it still waits).
  static Future<Map<String, dynamic>?> of(String uid, {bool fresh = false}) async {
    if (!fresh && _cache.containsKey(uid)) return _cache[uid];
    try {
      final d = await _col.doc(uid).get();
      return _cache[uid] = d.exists ? d.data() : null;
    } catch (_) {
      return null;
    }
  }

  /// Is the accepted file already in the storage repository?
  static Future<bool> _stored(String uid, dynamic v) async {
    try {
      final r = await http.head(Uri.parse(fileUrl(uid, v))).timeout(const Duration(seconds: 15));
      return r.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  /// Once the repository holds the accepted picture, the copy kept in Firebase is dropped.
  /// A removed background's record goes away once its file left the repository.
  static Future<void> settle(String uid, Map<String, dynamic> d) async {
    try {
      if (d['status'] == 'approved' && d['stored'] != true && d['data'] != null) {
        if (await _stored(uid, d['v'])) {
          await _col.doc(uid).update({'stored': true, 'data': FieldValue.delete()});
          _cache.remove(uid);
        }
      } else if (d['status'] == 'removed' && ((d['rej'] ?? 0) as num) == 0 && uid == Cloud.i.uid) {
        if (d['fv'] == null || !await _stored(uid, d['fv'])) {
          await _col.doc(uid).delete();
          _cache.remove(uid);
        }
      }
    } catch (_) {}
  }

  /// Sends my picture: shown at once for the staff, waiting for a review for everyone else.
  /// Answers ok, wait, big or fail.
  static Future<String> upload(Uint8List jpeg) async {
    final c = Cloud.i;
    if (!c.signedIn) return 'fail';
    if (jpeg.length > maxBytes) return 'big';
    final now = DateTime.now().millisecondsSinceEpoch;
    final old = await of(c.uid, fresh: true);
    try {
      await _col.doc(c.uid).set({
        'uid': c.uid,
        'name': c.name,
        'pid': c.publicId,
        'status': staff ? 'approved' : 'pending',
        'stored': false,
        'v': now,
        'at': now,
        'data': base64Encode(jpeg),
        // rejections in a row stay on the record until a picture is accepted
        if (((old?['rej'] ?? 0) as num) > 0) 'rej': old!['rej'],
        // the file the repository may still hold from before, to be cleared
        if (old != null && (old['stored'] == true || old['fv'] != null)) 'fv': old['stored'] == true ? old['v'] : old['fv'],
      });
      _cache.remove(c.uid);
      return staff ? 'ok' : 'wait';
    } catch (_) {
      return 'fail';
    }
  }

  static Future<bool> deleteMine() async {
    final c = Cloud.i;
    try {
      final d = await of(c.uid, fresh: true);
      if (d == null) return true;
      final fv = d['stored'] == true ? d['v'] : d['fv'];
      final rej = ((d['rej'] ?? 0) as num).toInt();
      if (fv == null && rej == 0) {
        await _col.doc(c.uid).delete();
      } else {
        // a mark for the repository to clear the file; the record goes after it
        await _col.doc(c.uid).set({'uid': c.uid, 'status': 'removed', 'stored': false, if (fv != null) 'fv': fv, 'v': DateTime.now().millisecondsSinceEpoch, if (rej > 0) 'rej': rej});
      }
      _cache.remove(c.uid);
      return true;
    } catch (_) {
      return false;
    }
  }

  static Future<List<Map<String, dynamic>>> pending() async {
    try {
      final q = await _col.where('status', isEqualTo: 'pending').limit(12).get();
      final l = [for (final d in q.docs) d.data()];
      l.sort((a, b) => ((a['at'] ?? 0) as num).compareTo((b['at'] ?? 0) as num));
      return l;
    } catch (_) {
      return [];
    }
  }

  static Future<bool> approve(String uid) async {
    try {
      await _col.doc(uid).update({'status': 'approved', 'rej': 0, 'by': Cloud.i.name, 'byAt': DateTime.now().millisecondsSinceEpoch});
      _cache.remove(uid);
      return true;
    } catch (_) {
      return false;
    }
  }

  /// The picture is dropped, and its owner reads [reason] in «خلفية صفحتي».
  static Future<bool> reject(String uid, String reason) async {
    try {
      await _col.doc(uid).update({'status': 'rejected', 'reason': reason, 'rej': FieldValue.increment(1), 'by': Cloud.i.name, 'byAt': DateTime.now().millisecondsSinceEpoch, 'data': FieldValue.delete()});
      _cache.remove(uid);
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Three pictures refused in a row stop a reader until the developer lets him again.
  static const maxRejected = 3;

  /// A reader's changes in one day (the staff have no limit; a refused picture is not counted).
  static const perDay = 2;

  static Future<int> changesToday() async {
    final p = await SharedPreferences.getInstance();
    return p.getInt('bgDay:${Cloud.i.uid}') == Store.today ? (p.getInt('bgN:${Cloud.i.uid}') ?? 0) : 0;
  }

  static Future<void> countChange() async {
    final p = await SharedPreferences.getInstance();
    final n = await changesToday();
    await p.setInt('bgDay:${Cloud.i.uid}', Store.today);
    await p.setInt('bgN:${Cloud.i.uid}', n + 1);
  }

  /// A supervisor takes a member's background down from his page.
  static Future<bool> removeOf(String uid) async {
    try {
      final d = (await _col.doc(uid).get()).data();
      if (d == null) return true;
      final fv = d['stored'] == true ? d['v'] : d['fv'];
      await _col.doc(uid).set({'uid': uid, 'status': 'removed', 'stored': false, if (fv != null) 'fv': fv, 'v': DateTime.now().millisecondsSinceEpoch, if (((d['rej'] ?? 0) as num) > 0) 'rej': d['rej'], 'by': Cloud.i.name});
      _cache.remove(uid);
      _index?.remove(uid);
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Lets a stopped reader add backgrounds again: the ban and the count of refusals both go.
  static Future<bool> allow(String uid) async {
    final ok = await Cloud.i.setNoBg(uid, false);
    try {
      await _col.doc(uid).update({'rej': 0});
    } catch (_) {}
    return ok;
  }

  /// A look by the machine before the picture is sent: is it indecent, and where are the
  /// faces in it. Null when the check could not run; the reviewer's own look is what decides.
  static Future<({bool bad, List<List<num>> faces})?> inspect(Uint8List bytes) async {
    try {
      final m = FirebaseAI.googleAI().generativeModel(model: 'gemini-2.5-flash', generationConfig: GenerationConfig(responseMimeType: 'application/json', temperature: 0));
      final r = await m.generateContent([
        Content.multi([
          TextPart('Inspect this image and answer with JSON only, in this exact shape: {"bad": true|false, "faces": [[ymin, xmin, ymax, xmax], ...]}. '
              '"bad" is true if the image shows nudity, sexual or indecent content, or a religious symbol such as a cross. '
              '"faces" lists a bounding box for EVERY face or head of a human or an animal (real, drawn, cartoon or statue), including small, side-view and partly hidden ones. '
              'Each box uses coordinates normalized to 0-1000 and must cover the whole head. Use an empty list when there is no face.'),
          InlineDataPart('image/jpeg', bytes),
        ]),
      ]).timeout(const Duration(seconds: 45));
      var t = (r.text ?? '').trim();
      final a = t.indexOf('{'), b = t.lastIndexOf('}');
      if (a < 0 || b <= a) return null;
      t = t.substring(a, b + 1);
      final j = jsonDecode(t) as Map;
      final faces = <List<num>>[
        for (final f in j['faces'] as List? ?? [])
          if (f is List && f.length == 4 && f.every((x) => x is num)) [for (final x in f) x as num],
      ];
      return (bad: j['bad'] == true, faces: faces);
    } catch (_) {
      return null;
    }
  }
}

/// Smudges every face box beyond recognition and returns the picture as JPEG, light enough to send.
/// Runs away from the screen's thread.
Uint8List? _prepare((Uint8List, List<List<num>>, int) job) {
  final (bytes, faces, maxBytes) = job;
  var im = img.decodeImage(bytes);
  if (im == null) return null;
  if (im.width > 1080) im = img.copyResize(im, width: 1080, interpolation: img.Interpolation.average);
  for (final f in faces) {
    // a little wider than the box, so the hair line and chin go too
    final h = (f[2] - f[0]) / 1000 * im.height, w = (f[3] - f[1]) / 1000 * im.width;
    final x0 = (f[1] / 1000 * im.width - w * 0.18).round().clamp(0, im.width - 1).toInt();
    final y0 = (f[0] / 1000 * im.height - h * 0.18).round().clamp(0, im.height - 1).toInt();
    final x1 = (f[3] / 1000 * im.width + w * 0.18).round().clamp(x0 + 1, im.width).toInt();
    final y1 = (f[2] / 1000 * im.height + h * 0.18).round().clamp(y0 + 1, im.height).toInt();
    final cw = x1 - x0, ch = y1 - y0;
    if (cw < 2 || ch < 2) continue;
    final part = img.copyCrop(im, x: x0, y: y0, width: cw, height: ch);
    // shrunk to a few dots then stretched back: nothing of the features is left
    final tiny = img.copyResize(part, width: 5, height: 5, interpolation: img.Interpolation.average);
    final back = img.copyResize(tiny, width: cw, height: ch, interpolation: img.Interpolation.cubic);
    img.compositeImage(im, back, dstX: x0, dstY: y0);
  }
  for (final q in const [88, 80, 72, 62]) {
    final out = img.encodeJpg(im, quality: q);
    if (out.length <= maxBytes) return out;
  }
  return img.encodeJpg(img.copyResize(im, width: 860, interpolation: img.Interpolation.average), quality: 70);
}

/// A picture made ready to send: a JPEG no wider than 1080 and no heavier than [maxBytes].
Future<Uint8List?> prepareJpeg(Uint8List raw, {int maxBytes = Vault.maxBytes}) => compute(_prepare, (raw, const <List<num>>[], maxBytes));

/// The accepted background at the top of a member's page. Shows nothing when there is none.
class VaultBanner extends StatefulWidget {
  final String uid;
  const VaultBanner({super.key, required this.uid});
  @override
  State<VaultBanner> createState() => _VaultBannerState();
}

class _VaultBannerState extends State<VaultBanner> {
  Map<String, dynamic>? d;
  Uint8List? bytes;

  @override
  void initState() {
    super.initState();
    if (Vault.backgrounds && widget.uid.isNotEmpty) _load();
  }

  Future<void> _load() async {
    if (widget.uid != Cloud.i.uid) {
      // everyone else's: from the repository's list, with no database read
      final v = (await Vault.index())[widget.uid];
      if (mounted && v != null) setState(() => d = {'v': v});
      return;
    }
    final x = await Vault.of(widget.uid);
    if (!mounted || x == null || x['status'] != 'approved') return;
    // the owner's visit is when the copy kept in Firebase gets dropped
    if (x['stored'] != true) Vault.settle(widget.uid, x);
    Uint8List? b;
    if (x['data'] is String) {
      try {
        b = base64Decode(x['data'] as String);
      } catch (_) {}
    }
    Vault.ownBytes = b;
    Vault.ownUid = widget.uid;
    setState(() {
      d = x;
      bytes = b;
    });
  }

  @override
  Widget build(BuildContext context) {
    final x = d;
    if (x == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: bytes != null
            ? Image.memory(bytes!, height: 150, width: double.infinity, fit: BoxFit.cover, gaplessPlayback: true)
            : CachedNetworkImage(
                imageUrl: Vault.fileUrl(widget.uid, x['v']),
                height: 150,
                width: double.infinity,
                fit: BoxFit.cover,
                errorWidget: (_, __, ___) => const SizedBox.shrink(),
                placeholder: (_, __) => const SizedBox(height: 150),
              ),
      ),
    );
  }
}

/// «خلفية صفحتي»: the reader agrees to the conditions and picks a picture. The staff's shows at
/// once; everyone else's waits for a review.
class MyBackgroundScreen extends StatefulWidget {
  const MyBackgroundScreen({super.key});
  @override
  State<MyBackgroundScreen> createState() => _MyBackgroundScreenState();
}

class _MyBackgroundScreenState extends State<MyBackgroundScreen> {
  Map<String, dynamic>? state;
  bool loaded = false;
  bool busy = false;
  bool agreed = false;
  bool asked = false;
  String note = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Uint8List? waiting;
  int waitingDue = 0;

  Future<void> _load() async {
    final uid = Cloud.i.uid;
    final q = await Vault.queued(), qd = await Vault.queuedDue();
    if (mounted) {
      setState(() {
        waiting = q;
        waitingDue = qd;
      });
    }
    var s = await Vault.of(uid, fresh: true);
    if (s != null) {
      await Vault.settle(uid, s);
      s = await Vault.of(uid);
    }
    if (mounted) {
      setState(() {
        state = s;
        loaded = true;
      });
    }
  }

  bool get _banned => Cloud.i.grants['noBg'] == true || ((state?['rej'] ?? 0) as num) >= Vault.maxRejected;

  Future<void> _pick() async {
    if (!Vault.staff && state?['status'] != 'rejected' && await Vault.changesToday() >= Vault.perDay) {
      if (mounted) setState(() => note = 'غيّرت خلفيتك مرتين اليوم. حاول غداً.');
      return;
    }
    final x = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 1080, imageQuality: 90);
    if (x == null || !mounted) return;
    setState(() {
      busy = true;
      note = 'تُفحص الصورة…';
    });
    final raw = await x.readAsBytes();
    // the machine reads a JPEG no wider than 1080
    var bytes = await compute(_prepare, (raw, const <List<num>>[], Vault.maxBytes));
    if (bytes == null) {
      if (mounted) {
        setState(() {
          busy = false;
          note = 'هذا الملف ليس صورة مقبولة. اختر صورة JPG أو PNG.';
        });
      }
      return;
    }
    final look = await Vault.inspect(bytes);
    if (look?.bad == true) {
      if (mounted) {
        setState(() {
          busy = false;
          note = 'لم تُقبل الصورة: فيها ما يخالف الأدب أو الشرع. اختر صورة أخرى.';
        });
      }
      return;
    }
    var smudged = 0;
    if (look != null && look.faces.isNotEmpty) {
      if (mounted) setState(() => note = 'تُطمس الوجوه…');
      final b = await compute(_prepare, (bytes, look.faces, Vault.maxBytes));
      if (b != null) {
        bytes = b;
        smudged = look.faces.length;
      }
    }
    if (mounted) setState(() => note = 'تُرفع الصورة…');
    String r;
    if (Vault.staff) {
      r = await Vault.upload(bytes);
    } else if (bytes.length > Vault.maxBytes) {
      r = 'big';
    } else {
      // leaves with the next three-hour batch, not alone
      final free = state?['status'] == 'rejected';
      await Vault.queue(bytes);
      // a picture sent in place of a refused one is not counted
      if (!free) await Vault.countChange();
      r = 'queued';
    }
    if (!mounted) return;
    final faces = smudged > 0 ? ' وطُمس ${Ar.num(smudged)} من الوجوه فيها.' : '';
    setState(() {
      busy = false;
      note = switch (r) {
        'ok' => 'ظهرت خلفيتك في صفحتك.$faces',
        'queued' => 'حُفظت صورتك، وتُرسل إلى المراجعة مع الدفعة القادمة (خلال ثلاث ساعات تقريباً)، ثم تظهر بعد قبولها.$faces',
        'big' => 'الصورة كبيرة جداً. اختر صورة أصغر.',
        _ => 'تعذّر الرفع. تحقق من الإنترنت وحاول مرة أخرى.',
      };
    });
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final c = Cloud.i;
    final s = state;
    final status = '${s?['status'] ?? ''}';
    final pending = status == 'pending', approved = status == 'approved', rejected = status == 'rejected';
    Uint8List? shown;
    if (s?['data'] is String) {
      try {
        shown = base64Decode(s!['data'] as String);
      } catch (_) {}
    }
    return Scaffold(
      appBar: AppBar(title: const Text('صورتي')),
      body: !c.signedIn
          ? const EmptyNote(Icons.lock_outline_rounded, 'ادخل بحسابك لتضيف صورتك.')
          : ListView(padding: pagePad(context, const EdgeInsets.fromLTRB(16, 4, 16, 140)), children: [
              SoftCard(
                padding: const EdgeInsets.all(16),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('شروط الصورة (تظهر في دائرتك وأعلى صفحتك)', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: C.ink(context))),
                  const SizedBox(height: 8),
                  Text(
                    '١. بلا ذوات الأرواح (إنسان أو حيوان أو طير، حقيقية أو مرسومة). تصلح المناظر والسماء والبحر والزخارف والخطوط.\n'
                    '٢. إن ظهر في الصورة شخص طمس التطبيق وجهه تلقائياً قبل الرفع.\n'
                    '٣. لا عري ولا ما يخالف الأدب والشرع، ولا رموز دينية كالصليب.\n'
                    '${Vault.staff ? '٤. خلفيتك تظهر فوراً لأنك من المشرفين.' : '٤. كل صورة تُراجَع قبل أن تظهر. لك تغييران في اليوم، ومن رُفضت صوره ثلاث مرات متتالية أُوقف عن الخلفيات.'}',
                    style: TextStyle(fontSize: 15, height: 1.8, color: C.muted(context)),
                  ),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    value: agreed,
                    onChanged: (v) => setState(() => agreed = v ?? false),
                    title: const Text('قرأت الشروط وألتزم بها'),
                  ),
                ]),
              ),
              const SizedBox(height: 14),
              if (!loaded) const Center(child: Padding(padding: EdgeInsets.all(20), child: CircularProgressIndicator())),
              if (waiting != null) ...[
                Text('صورتك المحفوظة في جهازك', style: TextStyle(fontWeight: FontWeight.w700, color: C.ink(context))),
                const SizedBox(height: 8),
                ClipRRect(borderRadius: BorderRadius.circular(18), child: Image.memory(waiting!, height: 150, width: double.infinity, fit: BoxFit.cover)),
                const SizedBox(height: 8),
                Row(children: [
                  Icon(Icons.schedule_send_outlined, color: C.accent(context)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      () {
                        final m = ((waitingDue - DateTime.now().millisecondsSinceEpoch) / 60000).ceil();
                        return m <= 1 ? 'تُرسل إلى المراجعة الآن.' : 'تُرسل إلى المراجعة مع الدفعة القادمة، بعد نحو ${m >= 60 ? '${Ar.num((m / 60).ceil())} ساعة' : '${Ar.num(m)} دقيقة'}.';
                      }(),
                      style: TextStyle(color: C.ink(context), height: 1.6),
                    ),
                  ),
                ]),
                const SizedBox(height: 14),
              ],
              if (approved || pending) ...[
                Text(approved ? 'خلفيتك الظاهرة الآن' : 'صورتك التي تنتظر المراجعة', style: TextStyle(fontWeight: FontWeight.w700, color: C.ink(context))),
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(18),
                  child: shown != null
                      ? Image.memory(shown, height: 150, width: double.infinity, fit: BoxFit.cover)
                      : Image.network(Vault.fileUrl(c.uid, s?['v']), height: 150, width: double.infinity, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const SizedBox.shrink()),
                ),
                const SizedBox(height: 14),
              ],
              if (pending)
                Padding(
                  padding: const EdgeInsets.only(bottom: 14),
                  child: Row(children: [
                    Icon(Icons.hourglass_top_rounded, color: C.accent(context)),
                    const SizedBox(width: 8),
                    Expanded(child: Text('تنتظر المراجعة، وتظهر للناس بعد قبولها.', style: TextStyle(color: C.ink(context)))),
                  ]),
                ),
              if (rejected)
                Padding(
                  padding: const EdgeInsets.only(bottom: 14),
                  child: Text('لم تُقبل صورتك السابقة${'${s?['reason'] ?? ''}'.isEmpty ? '.' : ': ${s?['reason']}'}\nاختر صورة أخرى توافق الشروط.', style: const TextStyle(fontSize: 15, height: 1.7, color: Color(0xFFB3261E))),
                ),
              if (note.isNotEmpty) Padding(padding: const EdgeInsets.only(bottom: 14), child: Text(note, style: TextStyle(fontSize: 15, height: 1.6, color: C.accent(context)))),
              if (_banned && !Vault.staff) ...[
                SoftCard(
                  padding: const EdgeInsets.all(14),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(
                      c.grants['noBg'] == true ? 'أُوقفت عن إضافة الخلفيات.' : 'رُفضت صورك ثلاث مرات متتالية، فأُوقفت عن إضافة الخلفيات.',
                      style: const TextStyle(fontSize: 15.5, height: 1.6, fontWeight: FontWeight.w700, color: Color(0xFFB3261E)),
                    ),
                    const SizedBox(height: 4),
                    Text('إن رأيت أن في ذلك خطأ فاطلب المراجعة، فيصل طلبك إلى المطوّر.', style: TextStyle(height: 1.6, color: C.muted(context))),
                    const SizedBox(height: 8),
                    OutlinedButton.icon(
                      onPressed: asked
                          ? null
                          : () async {
                              final ok = await c.askBgReview();
                              if (!context.mounted) return;
                              if (ok) setState(() => asked = true);
                              toast(context, ok ? 'وصل طلبك إلى المطوّر' : 'تعذّر الإرسال');
                            },
                      icon: const Icon(Icons.rate_review_outlined),
                      label: Text(asked ? 'أُرسل طلب المراجعة' : 'اطلب المراجعة'),
                    ),
                  ]),
                ),
              ] else
              FilledButton.icon(
                onPressed: busy || !agreed ? null : _pick,
                icon: busy ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.add_photo_alternate_outlined),
                label: Text(approved || pending || waiting != null ? 'غيّر الصورة' : 'اختر صورة من جهازك'),
              ),
              if (!agreed && !(_banned && !Vault.staff)) Padding(padding: const EdgeInsets.only(top: 6), child: Text('وافق على الشروط أولاً ليعمل الزر.', textAlign: TextAlign.center, style: TextStyle(fontSize: 13, color: C.muted(context)))),
              if (approved || pending || rejected || waiting != null)
                TextButton.icon(
                  onPressed: busy
                      ? null
                      : () async {
                          await Vault.unqueue();
                          final ok = await Vault.deleteMine();
                          if (!context.mounted) return;
                          toast(context, ok ? 'حُذفت خلفيتك' : 'تعذّر الحذف');
                          setState(() => note = '');
                          _load();
                        },
                  icon: const Icon(Icons.delete_outline_rounded),
                  label: const Text('احذف خلفيتي'),
                ),
            ]),
    );
  }
}

/// «مراجعة الصور»: the pictures waiting for the developer or a «صور» supervisor.
/// Nothing shows to readers before one of them accepts it.
class PendingBackgroundsScreen extends StatefulWidget {
  const PendingBackgroundsScreen({super.key});
  @override
  State<PendingBackgroundsScreen> createState() => _PendingBackgroundsScreenState();
}

class _PendingBackgroundsScreenState extends State<PendingBackgroundsScreen> {
  List<Map<String, dynamic>>? items;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final l = await Vault.pending();
    if (mounted) setState(() => items = l);
  }

  Future<void> _accept(String uid) async {
    final ok = await Vault.approve(uid);
    if (!mounted) return;
    toast(context, ok ? 'قُبلت وظهرت في صفحته' : 'تعذّر التنفيذ');
    _load();
  }

  Future<void> _reject(Map<String, dynamic> x) async {
    final t = TextEditingController(text: 'الخلفية غير مناسبة، غيّرها من فضلك.');
    final reason = await showDialog<String>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('سبب الرفض (يقرؤه صاحبها)'),
        content: TextField(controller: t, minLines: 2, maxLines: 4, autofocus: true),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(d, t.text.trim()), child: const Text('ارفضها')),
        ],
      ),
    );
    if (reason == null) return;
    final ok = await Vault.reject('${x['uid']}', reason);
    if (!mounted) return;
    toast(context, ok ? 'رُفضت، ووصله السبب في «خلفية صفحتي»' : 'تعذّر التنفيذ');
    _load();
  }

  Future<void> _message(Map<String, dynamic> x) async {
    final u = await Cloud.i.userByUid('${x['uid']}');
    if (u != null && mounted) push(context, DevChatScreen(msgs: const [], user: u));
  }

  @override
  Widget build(BuildContext context) {
    final l = items;
    return Scaffold(
      appBar: AppBar(title: const Text('مراجعة الصور'), actions: [IconButton(onPressed: _load, icon: const Icon(Icons.refresh_rounded))]),
      body: !Vault.reviewer
          ? const EmptyNote(Icons.lock_outline_rounded, 'هذه الصفحة للمطوّر ومشرف الصور.')
          : l == null
              ? const Center(child: CircularProgressIndicator())
              : l.isEmpty
                  ? const EmptyNote(Icons.image_outlined, 'لا صور تنتظر المراجعة.')
                  : ListView(padding: pagePad(context, const EdgeInsets.fromLTRB(16, 4, 16, 140)), children: [
                      Text('الخلفيات التي أرسلها القرّاء. لا تظهر صورة لأحد حتى تُقبل هنا.', style: TextStyle(color: C.muted(context), height: 1.6)),
                      const SizedBox(height: 10),
                      for (final x in l)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 14),
                          child: SoftCard(
                            padding: const EdgeInsets.all(12),
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(14),
                                child: Builder(builder: (_) {
                                  try {
                                    return Image.memory(base64Decode('${x['data']}'), height: 190, width: double.infinity, fit: BoxFit.cover);
                                  } catch (_) {
                                    return const SizedBox(height: 60, child: Center(child: Text('تعذّر عرض الصورة')));
                                  }
                                }),
                              ),
                              const SizedBox(height: 8),
                              Text('${x['name'] ?? 'قارئ'} · رقمه ${x['pid'] ?? ''}', style: TextStyle(fontWeight: FontWeight.w700, color: C.ink(context))),
                              const SizedBox(height: 6),
                              Row(children: [
                                Expanded(child: FilledButton(onPressed: () => _accept('${x['uid']}'), child: const Text('اقبلها'))),
                                const SizedBox(width: 8),
                                Expanded(child: OutlinedButton(onPressed: () => _reject(x), child: const Text('ارفضها'))),
                                if (Cloud.i.can('رسائل'))
                                  IconButton(tooltip: 'راسله', onPressed: () => _message(x), icon: const Icon(Icons.forum_outlined)),
                                IconButton(
                                  tooltip: 'صفحة صاحبها',
                                  onPressed: () => openMember(context, uid: '${x['uid']}', name: '${x['name'] ?? ''}'),
                                  icon: const Icon(Icons.person_outline_rounded),
                                ),
                              ]),
                            ]),
                          ),
                        ),
                    ]),
    );
  }
}
