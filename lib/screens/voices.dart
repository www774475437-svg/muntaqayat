import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';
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

/// One accepted recitation, as listed in the repository's index.
class Voice {
  final String id, key, title, poet, name, base;
  final List<int> ms; // the length of each verse
  const Voice(this.id, this.key, this.title, this.poet, this.name, this.base, this.ms);
  int get seconds => ms.fold<int>(0, (a, b) => a + b) ~/ 1000;
  String get length => '${Ar.num(seconds ~/ 60)}:${Ar.num(seconds % 60).padLeft(2, '٠')}';
  String part(int n) => '$base/v/$id/$n.m4a';
}

class Voices extends ChangeNotifier {
  Voices._();
  static final i = Voices._();

  /// Storage repositories: when one fills, the next is added here.
  static const repos = ['www774475437-svg/muntaqayat-voices'];
  static const maxBytes = 900 * 1000;
  static const maxVerseSeconds = 40;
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
          out.add(Voice('${x['id']}', '${x['key']}', '${x['title']}', '${x['poet'] ?? ''}', '${x['name'] ?? 'قارئ'}', 'https://raw.githubusercontent.com/${e.key}/main', [for (final m in x['ms'] as List) (m as num).toInt()]));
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
        final res = await http.get(Uri.parse('https://raw.githubusercontent.com/$r/main/index.json')).timeout(const Duration(seconds: 12));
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
        final n = (m['n'] as num).toInt();
        final parts = <Blob>[];
        for (var v = 0; v < n; v++) {
          parts.add(Blob(await File('${d.path}/$v.m4a').readAsBytes()));
        }
        await _col.doc(docId(key)).set({
          'uid': Cloud.i.uid, 'name': Cloud.i.name, 'publicId': Cloud.i.publicId, 'key': key,
          'title': m['title'], 'poet': m['poet'], 'ms': m['ms'], 'parts': parts,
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

  static Future<List<Map<String, dynamic>>> pending() async {
    try {
      final s = await _col.where('status', isEqualTo: 'pending').limit(30).get();
      return [for (final d in s.docs) {...d.data(), 'id': d.id}];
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
        'returned' => 'رُدّ إلقاؤك «$title» للتعديل: $note\nتسجيلك محفوظ في جوالك: افتحه، وأعد تسجيل البيت الذي فيه الملاحظة وحده، ثم أرسله.',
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

/// Records a poem verse by verse, plays it back, and sends it.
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
  late List<int> ms = List.filled(widget.lines.length, 0);
  int recording = -1, playing = -1;
  bool _all = false;
  int _started = 0;
  Timer? _cap;
  String sent = ''; // '', queued, pending, returned, rejected, approved
  String note = '';
  bool agreed = false;
  StreamSubscription<void>? _done;

  String get _prefs => 'voice:${widget.voiceKey}';

  @override
  void initState() {
    super.initState();
    _load();
    _done = _player.onPlayerComplete.listen((_) {
      if (!mounted) return;
      if (_all && playing + 1 < ms.length && ms[playing + 1] > 0) {
        _play(playing + 1, all: true);
      } else {
        setState(() => playing = -1);
      }
    });
  }

  Future<void> _load() async {
    _dir = await Voices.dir(widget.voiceKey);
    final p = await SharedPreferences.getInstance();
    try {
      final l = [for (final x in jsonDecode(p.getString(_prefs) ?? '[]') as List) (x as num).toInt()];
      for (var v = 0; v < ms.length && v < l.length; v++) {
        if (File('${_dir!.path}/$v.m4a').existsSync()) ms[v] = l[v];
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

  Future<void> _save() async => (await SharedPreferences.getInstance()).setString(_prefs, jsonEncode(ms));

  @override
  void dispose() {
    _cap?.cancel();
    _done?.cancel();
    _rec.dispose();
    _player.dispose();
    super.dispose();
  }

  Future<void> _start(int v) async {
    if (_dir == null) return;
    await _player.stop();
    if (!await _rec.hasPermission()) {
      if (mounted) toast(context, 'اسمح للتطبيق بالميكروفون من إعدادات الجوال');
      return;
    }
    await _rec.start(const RecordConfig(encoder: AudioEncoder.aacLc, bitRate: 24000, sampleRate: 22050, numChannels: 1), path: '${_dir!.path}/$v.m4a');
    _started = DateTime.now().millisecondsSinceEpoch;
    _cap = Timer(const Duration(seconds: Voices.maxVerseSeconds), _stop);
    setState(() {
      recording = v;
      playing = -1;
    });
  }

  Future<void> _stop() async {
    _cap?.cancel();
    final v = recording;
    if (v < 0) return;
    await _rec.stop();
    ms[v] = DateTime.now().millisecondsSinceEpoch - _started;
    await _save();
    if (mounted) setState(() => recording = -1);
  }

  Future<void> _play(int v, {bool all = false}) async {
    if (_dir == null || ms[v] == 0) return;
    _all = all;
    await _player.stop();
    await _player.play(DeviceFileSource('${_dir!.path}/$v.m4a'));
    if (mounted) setState(() => playing = v);
  }

  int get _bytes {
    var n = 0;
    for (var v = 0; v < ms.length; v++) {
      final f = File('${_dir?.path}/$v.m4a');
      if (ms[v] > 0 && f.existsSync()) n += f.lengthSync();
    }
    return n;
  }

  Future<void> _send() async {
    if (!Cloud.i.signedIn) return toast(context, 'سجّل الدخول أولاً لترسل إلقاءك');
    if (_bytes > Voices.maxBytes) return toast(context, 'الإلقاء أطول من الحد المسموح (نحو دقيقتين). اختر قصيدة أقصر أو أسرع قليلاً.');
    await Voices.queue(widget.voiceKey, {'title': widget.title, 'poet': widget.poet, 'n': ms.length, 'ms': ms});
    if (!mounted) return;
    setState(() => sent = 'queued');
    toast(context, 'يُرسل إلقاؤك مع الدفعة القادمة (خلال ثلاث ساعات والتطبيق مفتوح)، ثم يراجعه المطوّر.');
  }

  @override
  Widget build(BuildContext context) {
    final count = ms.where((x) => x > 0).length;
    final total = ms.fold<int>(0, (a, b) => a + b);
    final complete = count == ms.length;
    final state = switch (sent) {
      'queued' => ('ينتظر الدفعة القادمة ليُرسل إلى المطوّر.', C.accent(context)),
      'pending' => ('وصل إلقاؤك إلى المطوّر وينتظر المراجعة.', C.accent(context)),
      'returned' => ('رُدّ للتعديل: $note\nأعد تسجيل البيت المقصود وحده ثم أرسل.', const Color(0xFFB3261E)),
      'rejected' => ('لم يُقبل هذا الإلقاء.${note.isEmpty ? '' : ' $note'}', const Color(0xFFB3261E)),
      'approved' => ('قُبل إلقاؤك، ويظهر في «القرّاء» باسمك.', const Color(0xFF2E7D32)),
      _ => null,
    };
    return Scaffold(
      appBar: AppBar(title: const Text('سجّل إلقاءك')),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 150), children: [
        SoftCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(widget.title, style: TextStyle(fontFamily: verseFont, fontSize: 21, height: 1.6, color: C.ink(context))),
            if (widget.poet.isNotEmpty) Text(widget.poet, style: TextStyle(color: C.muted(context))),
            const SizedBox(height: 8),
            Text('سجّل كل بيت وحده: اضغط الميكروفون، ألقِ البيت، ثم أوقف. إن أخطأت في بيت فأعده وحده. تسجيلك يبقى في جوالك ولا يسمعه أحد حتى ترسله أنت.', style: TextStyle(fontSize: 14, height: 1.7, color: C.muted(context))),
            const SizedBox(height: 8),
            Text('سجّلت ${Ar.num(count)} من ${Ar.num(ms.length)} · المدة ${_mmss(total)}', style: TextStyle(fontWeight: FontWeight.w700, color: C.ink(context))),
            if (state != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text(state.$1, style: TextStyle(height: 1.6, color: state.$2))),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 6, children: [
              OutlinedButton.icon(
                onPressed: count == 0 || recording >= 0 ? null : () => playing >= 0 ? _player.stop().then((_) => setState(() => playing = -1)) : _play(ms.indexWhere((x) => x > 0), all: true),
                icon: Icon(playing >= 0 ? Icons.stop_rounded : Icons.play_arrow_rounded, size: 18),
                label: Text(playing >= 0 ? 'أوقف' : 'استمع إلى ما سجّلت'),
              ),
            ]),
          ]),
        ),
        for (var v = 0; v < widget.lines.length; v++)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              padding: const EdgeInsets.fromLTRB(12, 8, 6, 8),
              decoration: BoxDecoration(
                color: playing == v || recording == v ? C.accent(context).withValues(alpha: 0.12) : C.card(context),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: recording == v ? const Color(0xFFB3261E) : C.line(context)),
              ),
              child: Row(children: [
                Expanded(child: VerseLines(widget.lines[v], size: 19, number: v + 1)),
                if (ms[v] > 0 && recording != v) ...[
                  Text(_mmss(ms[v]), style: TextStyle(fontSize: 12, color: C.muted(context))),
                  IconButton(tooltip: 'استمع', onPressed: recording >= 0 ? null : () => _play(v), icon: const Icon(Icons.play_arrow_rounded)),
                ],
                IconButton(
                  tooltip: recording == v ? 'أوقف' : (ms[v] > 0 ? 'أعد تسجيل هذا البيت' : 'سجّل هذا البيت'),
                  onPressed: recording >= 0 && recording != v ? null : () => recording == v ? _stop() : _start(v),
                  icon: Icon(recording == v ? Icons.stop_circle_rounded : (ms[v] > 0 ? Icons.refresh_rounded : Icons.mic_rounded), color: recording == v ? const Color(0xFFB3261E) : C.accent(context), size: 28),
                ),
              ]),
            ),
          ),
        const SizedBox(height: 16),
        if (complete && sent != 'queued' && sent != 'pending') ...[
          SoftCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('أرسله إلى المطوّر', style: TextStyle(fontWeight: FontWeight.w800, color: C.ink(context))),
              const SizedBox(height: 4),
              Text('إن قبله ظهر في «القرّاء» باسمك وسمعه الجميع. الشروط: صوتك أنت، بلا موسيقى ولا مؤثرات ولا غناء، وإلقاء واضح سليم اللغة.', style: TextStyle(fontSize: 14, height: 1.7, color: C.muted(context))),
              CheckboxListTile(contentPadding: EdgeInsets.zero, controlAffinity: ListTileControlAffinity.leading, value: agreed, onChanged: (v) => setState(() => agreed = v ?? false), title: const Text('هذا صوتي، وأوافق على نشره باسمي في التطبيق', style: TextStyle(fontSize: 14.5))),
              FilledButton.icon(onPressed: agreed ? _send : null, icon: const Icon(Icons.send_rounded, size: 18), label: Text(sent == 'returned' ? 'أرسله بعد التعديل' : 'أرسل إلقائي')),
            ]),
          ),
        ],
      ]),
    );
  }
}

/// Plays a recitation verse after verse, lighting the verse being heard. [files] for the
/// reviewer (sounds still in the database), or [voice] for an accepted one in the repository.
class VoicePlayScreen extends StatefulWidget {
  final Voice? voice;
  final Map<String, dynamic>? waiting;
  const VoicePlayScreen({super.key, this.voice, this.waiting});
  @override
  State<VoicePlayScreen> createState() => _VoicePlayScreenState();
}

class _VoicePlayScreenState extends State<VoicePlayScreen> {
  final _player = AudioPlayer();
  StreamSubscription<void>? _done;
  int at = -1;
  List<String> _files = [];
  late final String key = widget.voice?.key ?? '${widget.waiting!['key']}';
  late final String title = widget.voice?.title ?? '${widget.waiting!['title']}';
  late final String name = widget.voice?.name ?? '${widget.waiting!['name'] ?? 'قارئ'}';
  late final List<List<String>> lines = linesOfKey(key);
  late final int n = widget.voice?.ms.length ?? (widget.waiting!['parts'] as List? ?? const []).length;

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
    _done = _player.onPlayerComplete.listen((_) {
      if (!mounted) return;
      at + 1 < n ? _play(at + 1) : setState(() => at = -1);
    });
    _prepare();
  }

  Future<void> _prepare() async {
    final w = widget.waiting;
    if (w == null) return;
    // the reviewer hears the sounds from files written for the moment
    final d = Directory('${(await getTemporaryDirectory()).path}/voice_review/${w['id']}');
    if (!d.existsSync()) d.createSync(recursive: true);
    final parts = w['parts'] as List? ?? const [];
    final out = <String>[];
    for (var v = 0; v < parts.length; v++) {
      final f = File('${d.path}/$v.m4a');
      await f.writeAsBytes((parts[v] as Blob).bytes);
      out.add(f.path);
    }
    if (mounted) setState(() => _files = out);
  }

  Future<void> _play(int v) async {
    await _player.stop();
    final voice = widget.voice;
    if (voice != null) {
      await _player.play(UrlSource(voice.part(v)));
    } else if (v < _files.length) {
      await _player.play(DeviceFileSource(_files[v]));
    } else {
      return;
    }
    if (mounted) setState(() => at = v);
  }

  @override
  void dispose() {
    _done?.cancel();
    _player.dispose();
    super.dispose();
  }

  Future<void> _decide(String status, {bool ask = false}) async {
    var note = '';
    if (ask) {
      final c = TextEditingController();
      final t = await showDialog<String>(
        context: context,
        builder: (d) => AlertDialog(
          title: Text(status == 'returned' ? 'ملاحظتك لصاحب الإلقاء' : 'سبب الرفض'),
          content: TextField(controller: c, autofocus: true, minLines: 2, maxLines: 4, decoration: InputDecoration(hintText: status == 'returned' ? 'مثلاً: البيت الثالث فيه لحن، أعده' : 'يصله في رسالة خاصة')),
          actions: [TextButton(onPressed: () => Navigator.pop(d), child: const Text('إلغاء')), FilledButton(onPressed: () => Navigator.pop(d, c.text.trim()), child: const Text('أرسل'))],
        ),
      );
      if (t == null) return;
      note = t;
    }
    final ok = await Voices.decide(widget.waiting!, status, note);
    if (!mounted) return;
    toast(context, ok ? 'تم' : 'تعذّر: تحقّق من الإنترنت أو من نشر القواعد');
    if (ok) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis)),
        body: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: Row(children: [
              Expanded(child: Text('إلقاء $name', style: TextStyle(fontWeight: FontWeight.w700, color: C.accent(context)))),
              FilledButton.icon(
                onPressed: () => at >= 0 ? _player.stop().then((_) => setState(() => at = -1)) : _play(0),
                icon: Icon(at >= 0 ? Icons.stop_rounded : Icons.play_arrow_rounded, size: 18),
                label: Text(at >= 0 ? 'أوقف' : 'استمع'),
              ),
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
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 140),
              itemCount: n,
              itemBuilder: (context, v) => InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () => _play(v),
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
            return ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 140), children: [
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
                          Text('${x['name']} · ${x['publicId'] ?? ''} · ${Ar.num((x['parts'] as List? ?? const []).length)} بيتاً', style: TextStyle(fontSize: 13, color: C.muted(context))),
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
              : ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 140), children: [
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
