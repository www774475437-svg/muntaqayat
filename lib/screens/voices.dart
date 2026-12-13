import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:cloud_firestore/cloud_firestore.dart' hide Source;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data.dart';
import '../services/cloud.dart';
import '../ui.dart';
import 'lists.dart';
import 'recitals.dart';

// «ركن الإلقاء»: a reader records a poem in his own voice, one verse at a time, so every verse
// has its own sound: the verse being heard is lit with no timing by hand, and a verse said
// wrongly is said again alone. The recording stays on the phone. If he wishes he sends it to the
// developer; an accepted one is copied to a storage repository on GitHub and heard by everyone
// from there, under its owner's name.
//
//   voices/<uid>_<key>   status pending | returned | rejected | approved, the verses' sounds
//                        (until they reach the repository), and the supervisor's note

/// One accepted recitation, as listed in the repository's index: one sound for the whole poem,
/// and the moment each verse starts in it.
class Voice {
  final String id, key, title, poet, name, base;
  final List<int> t;
  final int dur;
  const Voice(this.id, this.key, this.title, this.poet, this.name, this.base, this.t, this.dur);
  int get seconds => dur ~/ 1000;
  String get length => '${Ar.num(seconds ~/ 60)}:${Ar.num(seconds % 60).padLeft(2, '٠')}';
  String get url => '$base/v/$id/all.m4a';
}

class Voices extends ChangeNotifier {
  Voices._();
  static final i = Voices._();

  /// Storage: the store on Cloudflare (R2) that keeps the accepted recitations.
  static const repos = ['https://muntaqayat-store.www774475437.workers.dev/voices'];
  static const maxBytes = 900 * 1000;
  static const maxSeconds = 180;
  static const keepDays = 14;
  static const batch = Duration(hours: 3);

  static bool get available => !kIsWeb;
  static bool get reviewer => Cloud.i.can('إلقاء');
  static CollectionReference<Map<String, dynamic>> get _col => FirebaseFirestore.instance.collection('voices');

  List<Voice> all = [];
  int _at = 0;

  /// The accepted recitations, read from the repositories (no database read), every six hours at most.
  Future<void> load({bool fresh = false}) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    if (!fresh && now - _at < 6 * 3600000) return;
    _at = now;
    final p = await SharedPreferences.getInstance();
    void read(String t) {
      final out = <Voice>[];
      for (final e in (jsonDecode(t) as Map).entries) {
        for (final x in e.value as List) {
          out.add(Voice('${x['id']}', '${x['key']}', '${x['title']}', '${x['poet'] ?? ''}', '${x['name'] ?? 'قارئ'}', _base('${e.key}'), [for (final m in x['t'] as List? ?? const []) (m as num).toInt()], ((x['dur'] ?? 0) as num).toInt()));
        }
      }
      all = out;
    }

    try {
      final kept = p.getString('voicesIndex');
      if (kept != null && all.isEmpty) read(kept);
    } catch (_) {}
    try {
      final got = <String, dynamic>{};
      for (final r in repos) {
        final res = await http.get(Uri.parse('$r/index.json')).timeout(const Duration(seconds: 12));
        if (res.statusCode == 200) got[r] = (jsonDecode(utf8.decode(res.bodyBytes)) as Map)['items'] ?? [];
      }
      if (got.isNotEmpty) {
        final t = jsonEncode(got);
        read(t);
        p.setString('voicesIndex', t);
      }
    } catch (_) {}
    notifyListeners();
  }

  // a list kept from before the move names its GitHub store; its files now live on Cloudflare
  static String _base(String k) => k.startsWith('http') ? k : repos.first;

  List<Voice> forKeys(Iterable<String> keys) => [for (final v in all) if (keys.contains(v.key)) v];

  // ------------------------------------------------------------ on the phone

  static Future<Directory> dir(String key) async {
    final d = Directory('${(await getApplicationDocumentsDirectory()).path}/voices/${key.replaceAll(RegExp(r'[^\w-]'), '_')}');
    if (!d.existsSync()) d.createSync(recursive: true);
    return d;
  }

  // ------------------------------------------------------------ sending, with the three-hour batch

  static String docId(String key) => '${Cloud.i.uid}_${key.replaceAll(RegExp(r'[^\w-]'), '_')}';

  /// Puts the recitation in the queue: it leaves the phone when the next batch does.
  static Future<void> queue(String key, Map<String, dynamic> meta) async {
    final p = await SharedPreferences.getInstance();
    final now = DateTime.now().millisecondsSinceEpoch;
    final last = p.getInt('likeLast') ?? 0;
    var due = last + batch.inMilliseconds;
    if (due < now || due > now + batch.inMilliseconds) due = now + batch.inMilliseconds;
    final q = jsonDecode(p.getString('voiceQueue') ?? '{}') as Map<String, dynamic>;
    q[key] = {...meta, 'due': due};
    await p.setString('voiceQueue', jsonEncode(q));
    tick();
  }

  static Future<Map<String, dynamic>> queued() async => jsonDecode((await SharedPreferences.getInstance()).getString('voiceQueue') ?? '{}') as Map<String, dynamic>;

  static Timer? _timer;

  /// Sends what is due. Called when the app opens and when something is queued.
  static Future<void> tick() async {
    _timer?.cancel();
    if (!available || !Cloud.i.signedIn) return;
    final p = await SharedPreferences.getInstance();
    final q = await queued();
    if (q.isEmpty) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    var next = 0;
    for (final key in q.keys.toList()) {
      final m = Map<String, dynamic>.from(q[key] as Map);
      final due = (m['due'] as num).toInt();
      if (due > now) {
        if (next == 0 || due < next) next = due;
        continue;
      }
      try {
        final d = await dir(key);
        await _col.doc(docId(key)).set({
          'uid': Cloud.i.uid, 'name': Cloud.i.name, 'publicId': Cloud.i.publicId, 'key': key,
          'title': m['title'], 'poet': m['poet'], 't': m['t'], 'dur': m['dur'],
          'parts': [Blob(await File('${d.path}/all.m4a').readAsBytes())],
          'status': 'pending', 'stored': false, 'note': '', 'at': now,
        });
        q.remove(key);
        p.setString('voiceSent:$key', 'pending');
      } catch (_) {
        next = now + 15 * 60000; // no connection: tried again in a quarter of an hour
      }
    }
    await p.setString('voiceQueue', jsonEncode(q));
    if (next > 0) _timer = Timer(Duration(milliseconds: next - now + 2000), tick);
  }

  /// What became of my recitation (one read, asked only for one I sent).
  static Future<Map<String, dynamic>?> mine(String key) async {
    try {
      final d = await _col.doc(docId(key)).get();
      final m = d.data();
      return m == null ? null : {'status': m['status'], 'note': m['note'] ?? ''};
    } catch (_) {
      return null;
    }
  }

  // ------------------------------------------------------------ the reviewer

  /// What waits for a decision. One that waited two weeks is dropped from the database (its
  /// owner still has it on his phone and may send it again).
  static Future<List<Map<String, dynamic>>> pending() async {
    try {
      final s = await _col.where('status', isEqualTo: 'pending').limit(30).get();
      final limit = DateTime.now().millisecondsSinceEpoch - keepDays * 86400000;
      final out = <Map<String, dynamic>>[];
      for (final d in s.docs) {
        if (((d.data()['at'] ?? 0) as num) < limit) {
          d.reference.update({'status': 'expired', 'parts': FieldValue.delete()}).catchError((_) {});
        } else {
          out.add({...d.data(), 'id': d.id});
        }
      }
      return out;
    } catch (_) {
      return [];
    }
  }

  static Future<bool> decide(Map<String, dynamic> x, String status, String note) async {
    try {
      await _col.doc('${x['id']}').update({
        'status': status, 'note': note, 'by': Cloud.i.name, 'byAt': DateTime.now().millisecondsSinceEpoch,
        if (status != 'approved') 'parts': FieldValue.delete(),
      });
      final title = '${x['title']}';
      await Cloud.i.inboxSend('${x['uid']}', switch (status) {
        'approved' => 'قُبل إلقاؤك «$title»، وسيظهر في «القرّاء» باسمك بعد قليل. جزاك الله خيراً.',
        'returned' => 'رُدّ إلقاؤك «$title» للتعديل: $note\nتسجيلك محفوظ في جوالك: افتحه وعدّل توقيت الأبيات، أو أعد التسجيل، ثم أرسله.',
        _ => 'لم يُقبل إلقاؤك «$title».${note.isEmpty ? '' : ' $note'}',
      });
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Accepted ones that reached the repository drop their copy in the database.
  static Future<void> settle() async {
    if (!reviewer) return;
    try {
      await i.load(fresh: true);
      final s = await _col.where('status', isEqualTo: 'approved').where('stored', isEqualTo: false).limit(20).get();
      for (final d in s.docs) {
        if (i.all.any((v) => v.id == d.id)) await d.reference.update({'parts': FieldValue.delete(), 'stored': true});
      }
    } catch (_) {}
  }
}

String _mmss(int ms) => '${Ar.num(ms ~/ 60000)}:${Ar.num((ms ~/ 1000) % 60).padLeft(2, '٠')}';

/// A first guess for the start of every verse: the time shared out by the length of each one.
List<int> spreadVerses(List<List<String>> lines, int dur) {
  final w = [for (final l in lines) (Ar.norm(l.join()).replaceAll(' ', '').length).clamp(6, 400)];
  final sum = w.fold<int>(0, (a, b) => a + b);
  final start = dur > 6000 ? 400 : 0, end = dur - (dur > 6000 ? 500 : 0);
  var acc = 0;
  final t = <int>[];
  for (final x in w) {
    t.add(start + ((end - start) * acc / sum).round());
    acc += x;
  }
  return t;
}

/// The reader recites the whole poem in one breath, then sets where each verse starts (a first
/// guess is made for him), hears it with the verses lit, and keeps it on his phone or sends it.
class VoiceRecordScreen extends StatefulWidget {
  final String voiceKey, title, poet;
  final List<List<String>> lines;
  const VoiceRecordScreen({super.key, required this.voiceKey, required this.title, required this.poet, required this.lines});
  @override
  State<VoiceRecordScreen> createState() => _VoiceRecordScreenState();
}

class _VoiceRecordScreenState extends State<VoiceRecordScreen> {
  final _rec = AudioRecorder();
  final _player = AudioPlayer();
  Directory? _dir;
  List<int> t = []; // where each verse starts
  int dur = 0;
  bool recording = false, playing = false, timed = false;
  int _started = 0, _pos = 0, _elapsed = 0;
  Timer? _cap, _clock;
  String sent = ''; // '', queued, pending, returned, rejected, expired, approved
  String note = '';
  bool agreed = false;
  final _subs = <StreamSubscription<dynamic>>[];

  String get _prefs => 'voice:${widget.voiceKey}';
  String get _file => '${_dir!.path}/all.m4a';
  bool get has => dur > 0;

  @override
  void initState() {
    super.initState();
    _load();
    _subs.add(_player.onPositionChanged.listen((d) {
      if (mounted) setState(() => _pos = d.inMilliseconds);
    }));
    _subs.add(_player.onPlayerComplete.listen((_) {
      if (mounted) setState(() => playing = false);
    }));
  }

  Future<void> _load() async {
    _dir = await Voices.dir(widget.voiceKey);
    final p = await SharedPreferences.getInstance();
    try {
      final j = jsonDecode(p.getString(_prefs) ?? '{}');
      if (j is Map && File(_file).existsSync()) {
        dur = ((j['dur'] ?? 0) as num).toInt();
        t = [for (final x in j['t'] as List? ?? const []) (x as num).toInt()];
        timed = j['timed'] == true;
      }
    } catch (_) {}
    sent = (await Voices.queued()).containsKey(widget.voiceKey) ? 'queued' : (p.getString('voiceSent:${widget.voiceKey}') ?? '');
    if (mounted) setState(() {});
    if (sent == 'pending' || sent == 'returned') {
      final m = await Voices.mine(widget.voiceKey);
      if (m != null && mounted) {
        setState(() {
          sent = '${m['status']}';
          note = '${m['note']}';
        });
        p.setString('voiceSent:${widget.voiceKey}', sent);
      }
    }
  }

  Future<void> _save() async => (await SharedPreferences.getInstance()).setString(_prefs, jsonEncode({'dur': dur, 't': t, 'timed': timed}));

  @override
  void dispose() {
    _cap?.cancel();
    _clock?.cancel();
    for (final s in _subs) {
      s.cancel();
    }
    _rec.dispose();
    _player.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    if (_dir == null) return;
    if (has) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (d) => AlertDialog(
          title: const Text('إعادة التسجيل؟'),
          content: const Text('يُمحى تسجيلك الحالي وتوقيته، وتسجّل القصيدة من أولها.'),
          actions: [TextButton(onPressed: () => Navigator.pop(d), child: const Text('لا')), FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('أعد التسجيل'))],
        ),
      );
      if (ok != true) return;
    }
    await _player.stop();
    if (!await _rec.hasPermission()) {
      if (mounted) toast(context, 'اسمح للتطبيق بالميكروفون من إعدادات الجوال');
      return;
    }
    await _rec.start(const RecordConfig(encoder: AudioEncoder.aacLc, bitRate: 32000, sampleRate: 22050, numChannels: 1), path: _file);
    _started = DateTime.now().millisecondsSinceEpoch;
    _cap = Timer(const Duration(seconds: Voices.maxSeconds), _stop);
    _clock = Timer.periodic(const Duration(milliseconds: 500), (_) {
      if (mounted) setState(() => _elapsed = DateTime.now().millisecondsSinceEpoch - _started);
    });
    setState(() {
      recording = true;
      playing = false;
      _elapsed = 0;
    });
  }

  Future<void> _stop() async {
    _cap?.cancel();
    _clock?.cancel();
    if (!recording) return;
    await _rec.stop();
    dur = DateTime.now().millisecondsSinceEpoch - _started;
    // the verses are shared out over the recording at once; the reader then moves what is off
    t = spreadVerses(widget.lines, dur);
    timed = false;
    sent = sent == 'returned' ? sent : '';
    await _save();
    if (mounted) setState(() => recording = false);
  }

  Future<void> _play([int? from]) async {
    if (!has) return;
    if (playing && from == null) {
      await _player.pause();
      return setState(() => playing = false);
    }
    await _player.play(DeviceFileSource(_file), position: Duration(milliseconds: from ?? (_pos >= dur - 300 ? 0 : _pos)));
    if (mounted) setState(() => playing = true);
  }

  int get _now {
    var at = -1;
    for (var i = 0; i < t.length; i++) {
      if (_pos + 120 >= t[i]) at = i;
    }
    return at;
  }

  void _nudge(int v, int by) {
    setState(() {
      t[v] = (t[v] + by).clamp(v == 0 ? 0 : t[v - 1], v + 1 < t.length ? t[v + 1] : dur);
      timed = true;
    });
    _save();
  }

  /// «وقّت هنا»: the verse after the one being heard starts at this moment.
  void _mark() {
    final v = _now + 1;
    if (v <= 0 || v >= t.length) return;
    setState(() {
      t[v] = _pos;
      for (var i = v + 1; i < t.length; i++) {
        if (t[i] < t[i - 1]) t[i] = t[i - 1];
      }
      timed = true;
    });
    _save();
  }

  Future<void> _send() async {
    if (!Cloud.i.signedIn) return toast(context, 'سجّل الدخول أولاً لترسل إلقاءك');
    if (File(_file).lengthSync() > Voices.maxBytes) return toast(context, 'الإلقاء أطول من الحد المسموح. اختر قصيدة أقصر.');
    await Voices.queue(widget.voiceKey, {'title': widget.title, 'poet': widget.poet, 't': t, 'dur': dur});
    if (!mounted) return;
    setState(() => sent = 'queued');
    toast(context, 'يُرسل إلقاؤك مع الدفعة القادمة (خلال ثلاث ساعات والتطبيق مفتوح)، ثم يراجعه المطوّر.');
  }

  @override
  Widget build(BuildContext context) {
    final now = playing || _pos > 0 ? _now : -1;
    final state = switch (sent) {
      'queued' => ('ينتظر الدفعة القادمة ليُرسل إلى المطوّر.', C.accent(context)),
      'pending' => ('وصل إلقاؤك إلى المطوّر وينتظر المراجعة.', C.accent(context)),
      'returned' => ('رُدّ للتعديل: $note\nعدّل التوقيت أو أعد التسجيل ثم أرسل.', const Color(0xFFB3261E)),
      'rejected' => ('لم يُقبل هذا الإلقاء.${note.isEmpty ? '' : ' $note'}', const Color(0xFFB3261E)),
      'expired' => ('مضى أسبوعان ولم يُراجَع فحُذف من الانتظار. تسجيلك ما زال في جوالك، ولك أن ترسله من جديد.', const Color(0xFFB3261E)),
      'approved' => ('قُبل إلقاؤك، ويظهر في «القرّاء» وفي صفحة القصيدة باسمك.', const Color(0xFF2E7D32)),
      _ => null,
    };
    return Scaffold(
      appBar: AppBar(title: const Text('سجّل إلقاءك')),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: SoftCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(widget.title, style: TextStyle(fontFamily: verseFont, fontSize: 20, height: 1.6, color: C.ink(context))),
              Text(
                recording
                    ? 'يسجّل الآن… ${_mmss(_elapsed)}  (الحد ${Ar.num(Voices.maxSeconds ~/ 60)} دقائق)'
                    : has
                        ? 'تسجيلك ${_mmss(dur)} · محفوظ في جوالك، لا يسمعه أحد حتى ترسله.'
                        : 'ألقِ القصيدة كلها من أولها إلى آخرها بنَفَس متصل، ثم أوقف. بعدها تضبط بداية كل بيت.',
                style: TextStyle(fontSize: 14, height: 1.7, color: recording ? const Color(0xFFB3261E) : C.muted(context)),
              ),
              if (state != null) Padding(padding: const EdgeInsets.only(top: 4), child: Text(state.$1, style: TextStyle(height: 1.6, color: state.$2))),
              const SizedBox(height: 8),
              Wrap(spacing: 8, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
                FilledButton.icon(
                  style: recording ? FilledButton.styleFrom(backgroundColor: const Color(0xFFB3261E)) : null,
                  onPressed: recording ? _stop : _start,
                  icon: Icon(recording ? Icons.stop_rounded : Icons.mic_rounded, size: 18),
                  label: Text(recording ? 'أوقف التسجيل' : (has ? 'أعد التسجيل' : 'ابدأ التسجيل')),
                ),
                if (has && !recording) ...[
                  OutlinedButton.icon(onPressed: _play, icon: Icon(playing ? Icons.pause_rounded : Icons.play_arrow_rounded, size: 18), label: Text(playing ? 'أوقف' : 'عاين: استمع والأبيات تُضاء')),
                  OutlinedButton.icon(onPressed: playing ? _mark : null, icon: const Icon(Icons.touch_app_rounded, size: 18), label: const Text('وقّت هنا: بداية البيت التالي')),
                  TextButton(
                    onPressed: () {
                      setState(() {
                        t = spreadVerses(widget.lines, dur);
                        timed = false;
                      });
                      _save();
                    },
                    child: const Text('وزّع تلقائياً'),
                  ),
                  Text('${_mmss(_pos)} / ${_mmss(dur)}', style: TextStyle(fontSize: 12.5, color: C.muted(context))),
                ],
              ]),
              if (has && !recording)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text('وُزّعت الأبيات على تسجيلك تقديراً. استمع، وما تقدّم أو تأخّر من الأبيات حرّكه بزرَّي − و + (عُشر ثانية)، أو اضغط «وقّت هنا» عند أول كل بيت.', style: TextStyle(fontSize: 12.5, height: 1.6, color: C.muted(context))),
                ),
            ]),
          ),
        ),
        Expanded(
          child: ListView(padding: pagePad(context, const EdgeInsets.fromLTRB(16, 0, 16, 150)), children: [
            for (var v = 0; v < widget.lines.length; v++)
              InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: has && !recording && v < t.length ? () => _play(t[v]) : null,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  margin: const EdgeInsets.only(bottom: 6),
                  padding: const EdgeInsets.fromLTRB(12, 6, 4, 6),
                  decoration: BoxDecoration(color: now == v ? C.accent(context).withValues(alpha: 0.14) : Colors.transparent, borderRadius: BorderRadius.circular(14)),
                  child: Row(children: [
                    Expanded(child: VerseLines(widget.lines[v], size: 19, color: now == v ? C.accent(context) : null)),
                    if (has && !recording && v < t.length) ...[
                      IconButton(visualDensity: VisualDensity.compact, tooltip: 'أبكر بعُشر ثانية', onPressed: () => _nudge(v, -100), icon: const Icon(Icons.remove_rounded, size: 18)),
                      Text(_mmss(t[v]), style: TextStyle(fontSize: 11.5, color: C.muted(context))),
                      IconButton(visualDensity: VisualDensity.compact, tooltip: 'أبعد بعُشر ثانية', onPressed: () => _nudge(v, 100), icon: const Icon(Icons.add_rounded, size: 18)),
                    ],
                  ]),
                ),
              ),
            if (has && !recording && sent != 'queued' && sent != 'pending') ...[
              const SizedBox(height: 10),
              SoftCard(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('أرسله إلى المطوّر', style: TextStyle(fontWeight: FontWeight.w800, color: C.ink(context))),
                  const SizedBox(height: 4),
                  Text('عاين التوقيت أولاً. إن قبله المطوّر ظهر باسمك في «القرّاء» وفي صفحة القصيدة، وصار له رابط تنشره. الشروط: صوتك أنت، بلا موسيقى ولا مؤثرات ولا غناء، وإلقاء واضح سليم اللغة.', style: TextStyle(fontSize: 14, height: 1.7, color: C.muted(context))),
                  CheckboxListTile(contentPadding: EdgeInsets.zero, controlAffinity: ListTileControlAffinity.leading, value: agreed, onChanged: (v) => setState(() => agreed = v ?? false), title: const Text('هذا صوتي، وعاينتُ التوقيت، وأوافق على نشره باسمي', style: TextStyle(fontSize: 14.5))),
                  FilledButton.icon(onPressed: agreed ? _send : null, icon: const Icon(Icons.send_rounded, size: 18), label: Text(sent == 'returned' ? 'أرسله بعد التعديل' : 'أرسل إلقائي')),
                ]),
              ),
            ],
          ]),
        ),
      ]),
    );
  }
}

/// Plays a recitation with the verse being heard lit. [waiting] for the reviewer (the sound is
/// still in the database), or [voice] for an accepted one in the repository.
class VoicePlayScreen extends StatefulWidget {
  final Voice? voice;
  final Map<String, dynamic>? waiting;
  const VoicePlayScreen({super.key, this.voice, this.waiting});
  @override
  State<VoicePlayScreen> createState() => _VoicePlayScreenState();
}

class _VoicePlayScreenState extends State<VoicePlayScreen> {
  final _player = AudioPlayer();
  final _subs = <StreamSubscription<dynamic>>[];
  int _pos = 0;
  bool playing = false, started = false;
  String? _local;
  late final String vkey = widget.voice?.key ?? '${widget.waiting!['key']}';
  late final String title = widget.voice?.title ?? '${widget.waiting!['title']}';
  late final String name = widget.voice?.name ?? '${widget.waiting!['name'] ?? 'قارئ'}';
  late final List<List<String>> lines = linesOfKey(vkey);
  late final List<int> t = widget.voice?.t ?? [for (final x in widget.waiting!['t'] as List? ?? const []) (x as num).toInt()];

  /// The verses a key points at: a selection of the book, or the poem of a recording.
  static List<List<String>> linesOfKey(String key) {
    if (key.startsWith('p')) return Library.byId[int.tryParse(key.substring(1)) ?? -1]?.lines ?? const [];
    final r = Recitals.i.all.where((x) => 'r${x.id}' == key).firstOrNull;
    if (r == null) return const [];
    final w = Recitals.i.qasidaOf(r);
    if (w != null) return w.lines;
    final h = Recitals.i.poemOf(r);
    return h == null ? const [] : h.$1.lines.skip(h.$2).toList();
  }

  @override
  void initState() {
    super.initState();
    _subs.add(_player.onPositionChanged.listen((d) {
      if (mounted) setState(() => _pos = d.inMilliseconds);
    }));
    _subs.add(_player.onPlayerComplete.listen((_) {
      if (mounted) {
        setState(() {
          playing = false;
          started = false;
          _pos = 0;
        });
      }
    }));
    _prepare();
  }

  Future<void> _prepare() async {
    final w = widget.waiting;
    if (w == null) return;
    // the reviewer hears the sound from a file written for the moment
    final parts = w['parts'] as List? ?? const [];
    if (parts.isEmpty) return;
    final d = Directory('${(await getTemporaryDirectory()).path}/voice_review');
    if (!d.existsSync()) d.createSync(recursive: true);
    final f = File('${d.path}/${w['id']}.m4a');
    await f.writeAsBytes((parts.first as Blob).bytes);
    if (mounted) setState(() => _local = f.path);
  }

  Future<void> _play([int? from]) async {
    if (playing && from == null) {
      await _player.pause();
      return setState(() => playing = false);
    }
    final Source? src = widget.voice != null ? UrlSource(widget.voice!.url) : (_local == null ? null : DeviceFileSource(_local!));
    if (src == null) return;
    if (started && from == null) {
      await _player.resume();
    } else {
      await _player.play(src, position: Duration(milliseconds: from ?? 0));
      started = true;
    }
    if (mounted) setState(() => playing = true);
  }

  int get _now {
    var at = -1;
    if (!started) return at;
    for (var i = 0; i < t.length; i++) {
      if (_pos + 120 >= t[i]) at = i;
    }
    return at;
  }

  @override
  void dispose() {
    for (final s in _subs) {
      s.cancel();
    }
    _player.dispose();
    super.dispose();
  }

  Future<void> _decide(String status, {bool ask = false}) async {
    var note = '';
    if (ask) {
      final c = TextEditingController();
      final r = await showDialog<String>(
        context: context,
        builder: (d) => AlertDialog(
          title: Text(status == 'returned' ? 'ملاحظتك لصاحب الإلقاء' : 'سبب الرفض'),
          content: TextField(controller: c, autofocus: true, minLines: 2, maxLines: 4, decoration: InputDecoration(hintText: status == 'returned' ? 'مثلاً: البيت الثالث متأخر، عدّل توقيته' : 'يصله في رسالة خاصة')),
          actions: [TextButton(onPressed: () => Navigator.pop(d), child: const Text('إلغاء')), FilledButton(onPressed: () => Navigator.pop(d, c.text.trim()), child: const Text('أرسل'))],
        ),
      );
      if (r == null) return;
      note = r;
    }
    final ok = await Voices.decide(widget.waiting!, status, note);
    if (!mounted) return;
    toast(context, ok ? 'تم' : 'تعذّر: تحقّق من الإنترنت أو من نشر القواعد');
    if (ok) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final at = _now;
    return Scaffold(
      appBar: AppBar(title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis), actions: [
        if (widget.voice != null)
          IconButton(
            tooltip: 'انسخ رابط الإلقاء وشاركه',
            onPressed: () => Share.share('$title\nإلقاء $name\nhttps://muntaqayat.com/#/v/${widget.voice!.id}'),
            icon: const Icon(Icons.ios_share_rounded),
          ),
      ]),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: Row(children: [
            Expanded(child: Text('إلقاء $name', style: TextStyle(fontWeight: FontWeight.w700, color: C.accent(context)))),
            FilledButton.icon(onPressed: _play, icon: Icon(playing ? Icons.pause_rounded : Icons.play_arrow_rounded, size: 18), label: Text(playing ? 'أوقف' : 'استمع')),
          ]),
        ),
        if (widget.waiting != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Wrap(spacing: 8, runSpacing: 6, children: [
              FilledButton.tonalIcon(onPressed: () => _decide('approved'), icon: const Icon(Icons.check_rounded, size: 18), label: const Text('اقبله')),
              OutlinedButton(onPressed: () => _decide('returned', ask: true), child: const Text('ردّه للتعديل')),
              OutlinedButton(onPressed: () => _decide('rejected', ask: true), child: const Text('ارفضه نهائياً')),
            ]),
          ),
        Expanded(
          child: ListView.builder(
            padding: pagePad(context, const EdgeInsets.fromLTRB(16, 4, 16, 140)),
            itemCount: lines.isEmpty ? t.length : lines.length,
            itemBuilder: (context, v) => InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: v < t.length ? () => _play(t[v]) : null,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                margin: const EdgeInsets.only(bottom: 6),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(color: at == v ? C.accent(context).withValues(alpha: 0.14) : Colors.transparent, borderRadius: BorderRadius.circular(14)),
                child: v < lines.length ? VerseLines(lines[v], size: 21, color: at == v ? C.accent(context) : null) : Text('البيت ${Ar.num(v + 1)}', style: TextStyle(color: C.muted(context))),
              ),
            ),
          ),
        ),
      ]),
    );
  }
}

/// A shared link to an accepted recitation: the list is read first, then it opens.
class VoiceLink extends StatelessWidget {
  final String id;
  final Widget home;
  const VoiceLink({super.key, required this.id, required this.home});
  @override
  Widget build(BuildContext context) => FutureBuilder<void>(
        future: Future.wait([Recitals.i.load(), Voices.i.load(fresh: true)]),
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) return const Scaffold(body: Center(child: CircularProgressIndicator()));
          final v = Voices.i.all.where((x) => x.id == id).firstOrNull;
          return v == null ? home : VoicePlayScreen(voice: v);
        },
      );
}

/// «مراجعة الإلقاءات»: what readers sent, waiting for the developer or an «إلقاء» supervisor.
class VoiceReviewScreen extends StatefulWidget {
  const VoiceReviewScreen({super.key});
  @override
  State<VoiceReviewScreen> createState() => _VoiceReviewScreenState();
}

class _VoiceReviewScreenState extends State<VoiceReviewScreen> {
  late Future<List<Map<String, dynamic>>> job = Voices.pending();

  @override
  void initState() {
    super.initState();
    Recitals.i.load();
    Voices.settle();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('مراجعة الإلقاءات')),
        body: FutureBuilder<List<Map<String, dynamic>>>(
          future: job,
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
            final list = snap.data ?? [];
            if (list.isEmpty) return const EmptyNote(Icons.mic_none_rounded, 'لا إلقاء ينتظر المراجعة.');
            return ListView(padding: pagePad(context, const EdgeInsets.fromLTRB(16, 0, 16, 140)), children: [
              for (final x in list)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: SoftCard(
                    padding: const EdgeInsets.all(12),
                    onTap: () async {
                      final r = await Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => VoicePlayScreen(waiting: x)));
                      if (r == true && mounted) setState(() => job = Voices.pending());
                    },
                    child: Row(children: [
                      const RoundIcon(Icons.mic_rounded, size: 44),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('${x['title']}', maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontFamily: verseFont, fontSize: 19, height: 1.5, color: C.ink(context))),
                          Text('${x['name']} · ${x['publicId'] ?? ''} · ${_mmss(((x['dur'] ?? 0) as num).toInt())}', style: TextStyle(fontSize: 13, color: C.muted(context))),
                        ]),
                      ),
                    ]),
                  ),
                ),
            ]);
          },
        ),
      );
}

/// The accepted recitations of readers, in «القرّاء».
class VoicesListScreen extends StatelessWidget {
  const VoicesListScreen({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('إلقاءات القرّاء')),
        body: ListenableBuilder(
          listenable: Voices.i,
          builder: (context, _) => Voices.i.all.isEmpty
              ? const EmptyNote(Icons.mic_none_rounded, 'لا إلقاء منشور بعد. سجّل إلقاءك من صفحة أي قصيدة وأرسله، فإن قُبل ظهر هنا باسمك.')
              : ListView(padding: pagePad(context, const EdgeInsets.fromLTRB(16, 0, 16, 140)), children: [
                  for (final v in Voices.i.all)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: SoftCard(
                        padding: const EdgeInsets.all(12),
                        onTap: () => push(context, VoicePlayScreen(voice: v)),
                        child: Row(children: [
                          const RoundIcon(Icons.play_arrow_rounded, size: 44),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text(v.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontFamily: verseFont, fontSize: 19, height: 1.5, color: C.ink(context))),
                              Text([if (v.poet.isNotEmpty) v.poet, 'إلقاء ${v.name}', v.length].join(' · '), style: TextStyle(fontSize: 13, color: C.muted(context))),
                            ]),
                          ),
                        ]),
                      ),
                    ),
                ]),
        ),
      );
}
