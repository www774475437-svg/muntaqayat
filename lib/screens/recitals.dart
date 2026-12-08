import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:youtube_player_iframe/youtube_player_iframe.dart';

import '../data.dart';
import '../services/cloud.dart';
import '../ui.dart';
import 'khatma.dart';
import 'lists.dart';
import 'voices.dart';

/// One recorded recitation of a poem (played from its own YouTube video).
class Recital {
  final String id, title, poet, by;
  final int seconds;

  /// The poet under the name the app knows him by, with his era and the year he died
  /// ('' when the poet of the recording is not known for sure). [poet] is the label as it came.
  final String poetName, era, death;
  const Recital(this.id, this.title, this.poet, this.by, this.seconds, {this.poetName = '', this.era = '', this.death = ''});

  /// «المتنبي · ٣٥٤هـ» for the lists.
  String get poetLine => [if (poetName.isNotEmpty) poetName else if (poet.isNotEmpty) poet, if (death.isNotEmpty) 'ت $death'].join(' · ');

  String get reciter => by == 'n' ? 'أسامة النهاري' : 'أسامة الواعظ';
  String get length => seconds <= 0 ? '' : '${Ar.num(seconds ~/ 60)}:${Ar.num(seconds % 60).padLeft(2, '٠')}';
}

/// A whole poem (not one of the book's short selections), with the printed source its verses were
/// compared with, the recordings that recite it, and an old commentary on its verses when there is one.
class Qasida {
  final String id, title, poet, era, source, notesFrom;
  final bool checked;
  final List<String> rec;
  final List<List<String>> lines;

  /// Verse number (from 0) → what the commentator said about it.
  final Map<int, String> notes;
  const Qasida(this.id, this.title, this.poet, this.era, this.source, this.notesFrom, this.checked, this.rec, this.lines, this.notes);
}

/// «القرّاء»: the recordings of the reciters, what the developer took out of them, and the
/// moment each hemistich starts (set by hand by the developer or a «توقيت» supervisor).
/// The list ships with the app; the removals and the timings live in one record for every reader.
class Recitals extends ChangeNotifier {
  Recitals._();
  static final i = Recitals._();

  List<Recital> all = [];
  List<Qasida> qasaid = [];

  /// The whole poem a recording recites, when the app holds its text: one of the whole poems
  /// added for the reciters, or a piece of «كتب الشعر» (a diwan with its commentary) that opens
  /// with the same hemistich. A piece the developer has not shown yet is seen by the staff only.
  final _whole = <String, Qasida?>{};
  Qasida? qasidaOf(Recital r) {
    for (final q in qasaid) {
      if (q.rec.contains(r.id)) return q;
    }
    if (_whole.containsKey(r.id)) {
      final q = _whole[r.id];
      return q == null || q.checked || Cloud.i.isStaff ? q : null;
    }
    final m = _pieces ??= () {
      final m = <String, Shahid>{};
      for (final x in Library.shawahid) {
        if (x.lines.length < 3 || x.lines.first.isEmpty) continue;
        final k = _key(x.lines.first.first);
        if (k.length < 8) continue;
        final old = m[k];
        if (old == null || x.lines.length > old.lines.length) m[k] = x;
      }
      return m;
    }();
    final x = m[_key(r.title)];
    final q = x == null
        ? null
        : Qasida(
            x.id, r.title, x.poet.isNotEmpty ? x.poet : r.poet, x.era, x.citeLine, x.fromBook ? (Library.verseBooks[x.scholar] ?? x.scholar) : x.book,
            // «checked» here means: the developer showed this piece to readers
            x.shown, [r.id], x.lines,
            {
              for (final (n, t) in x.sharh)
                if (n >= 1) n - 1: t
            },
          );
    _whole[r.id] = q;
    return q == null || q.checked || Cloud.i.isStaff ? q : null;
  }

  Map<String, Shahid>? _pieces;
  /// The recordings the developer (or a «القرّاء» supervisor) chose to show. Every recording is
  /// hidden from the readers until it is shown here.
  Set<String> shownIds = {};
  Set<String> get hidden => {for (final r in all) if (!shownIds.contains(r.id)) r.id};

  /// The shown recordings of one poet, for his page.
  List<Recital> ofPoet(String name) => [for (final r in all) if (r.poetName == name && shownIds.contains(r.id)) r];

  /// A poet heard in a shown recording gets his place among the poets, with his era and year,
  /// even when the book holds nothing of his.
  void _tellLibrary() {
    final seen = <String>{};
    final list = <Poet>[
      for (final r in all)
        if (r.poetName.isNotEmpty && shownIds.contains(r.id) && seen.add(r.poetName)) Poet.fromJson({'name': r.poetName, 'era': r.era, 'death': r.death, 'count': 0})
    ];
    if (list.length == Library.heardPoets.length && list.every((p) => Library.heardPoets.any((o) => o.name == p.name))) return;
    Library.heardPoets = list;
    if (Library.all.isNotEmpty) Library.refresh();
  }

  /// Who shows and hides the recordings: the developer and «القرّاء» supervisors.
  static bool get canHide => Cloud.i.can('القرّاء');

  /// Video → the start of each hemistich in milliseconds, in the poem's order.
  Map<String, List<int>> times = {};

  /// Timings a «توقيت» supervisor sent, waiting for the developer (or a «توقيت موثّق» supervisor):
  /// video → {t: the timings, by, uid, at, note: why it was sent back}.
  Map<String, Map<String, dynamic>> pending = {};

  /// Those still waiting for a decision (not the ones sent back to their writer).
  List<String> get waiting => [for (final e in pending.entries) if ('${e.value['note'] ?? ''}'.isEmpty) e.key];

  static List<int> _nums(dynamic v) => [for (final t in '$v'.split(',')) if (int.tryParse(t) != null) int.parse(t)];

  bool _loaded = false;
  int _cloudAt = 0;
  Map<String, (Poem, int)>? _byOpening;

  static DocumentReference<Map<String, dynamic>> get _doc => FirebaseFirestore.instance.collection('config').doc('recitals');

  static bool get canTime => Cloud.i.can('توقيت') || Cloud.i.can('توقيت موثّق');

  /// The developer and «توقيت موثّق» supervisors: their timing shows at once, and they decide on others'.
  static bool get canApprove => Cloud.i.can('توقيت موثّق');

  List<Recital> get shown => [for (final r in all) if (shownIds.contains(r.id)) r];

  Future<void> load({bool fresh = false}) async {
    if (fresh) _cloudAt = 0;
    if (!_loaded) {
      _loaded = true;
      try {
        final j = jsonDecode(await rootBundle.loadString('assets/data/recitals.json')) as List;
        all = [for (final x in j) Recital('${x['id']}', '${x['t']}', '${x['p'] ?? ''}', '${x['by']}', (x['d'] ?? 0) as int, poetName: '${x['pn'] ?? ''}', era: '${x['e'] ?? ''}', death: '${x['dd'] ?? ''}')];
      } catch (_) {}
      try {
        final j = jsonDecode(await rootBundle.loadString('assets/data/qasaid.json')) as List;
        qasaid = [
          for (final x in j)
            Qasida(
              '${x['id']}', '${x['title']}', '${x['poet']}', '${x['era'] ?? ''}', '${x['source'] ?? ''}', '${x['notesFrom'] ?? ''}', x['checked'] == true,
              [for (final r in x['rec'] as List? ?? const []) '$r'],
              [for (final l in x['lines'] as List) [for (final h in l as List) '$h']],
              {for (final e in (x['notes'] as Map? ?? const {}).entries) int.parse('${e.key}'): '${e.value}'},
            ),
        ];
      } catch (_) {}
      final p = await SharedPreferences.getInstance();
      _read(jsonDecode(p.getString('recitals') ?? '{}') as Map<String, dynamic>);
      notifyListeners();
    }
    // the shared record: read once every six hours at most
    final now = DateTime.now().millisecondsSinceEpoch;
    if (now - _cloudAt < 6 * 3600000 || !Cloud.i.ready) return;
    _cloudAt = now;
    try {
      final d = await _doc.get();
      if (d.exists) {
        _read(d.data()!);
        (await SharedPreferences.getInstance()).setString('recitals', jsonEncode({'shown': shownIds.toList(), 'times': {for (final e in times.entries) e.key: e.value.join(',')}, 'pending': pending}));
        notifyListeners();
      }
    } catch (_) {}
  }

  void _read(Map<String, dynamic> j) {
    shownIds = {for (final x in j['shown'] as List? ?? const []) '$x'};
    _tellLibrary();
    times = {for (final e in (j['times'] as Map? ?? const {}).entries) '${e.key}': _nums(e.value)};
    pending = {
      for (final e in (j['pending'] as Map? ?? const {}).entries)
        if (e.value is Map) '${e.key}': Map<String, dynamic>.from(e.value as Map),
    };
  }

  /// Developer: takes a recording out of the list for every reader, or brings it back.
  Future<bool> setHidden(String id, bool on) async {
    on ? shownIds.remove(id) : shownIds.add(id);
    _tellLibrary();
    notifyListeners();
    try {
      await _doc.set({'shown': on ? FieldValue.arrayRemove([id]) : FieldValue.arrayUnion([id])}, SetOptions(merge: true));
      final x = all.where((r) => r.id == id);
      Cloud.i.logMod(on ? 'إخفاء تسجيل' : 'إظهار تسجيل', 'r:$id', x.isEmpty ? '' : '${x.first.title} — ${x.first.reciter}');
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Shows or hides every recording of one reciter ('' for both) at once.
  Future<bool> setAllHidden(String by, bool on) async {
    final ids = [for (final r in all) if (by.isEmpty || r.by == by) r.id];
    on ? shownIds.removeAll(ids) : shownIds.addAll(ids);
    _tellLibrary();
    notifyListeners();
    try {
      await _doc.set({'shown': shownIds.toList()}, SetOptions(merge: true));
      Cloud.i.logMod(on ? 'إخفاء تسجيلات' : 'إظهار تسجيلات', 'r:', '${ids.length}');
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Saves the hemistich timings of one recording. From the developer or a «توقيت موثّق»
  /// supervisor they reach every reader at once; from a «توقيت» supervisor they wait for approval.
  /// Answers 'live', 'wait' or 'fail'.
  Future<String> saveTimes(String id, List<int> t) async {
    try {
      if (canApprove) {
        times[id] = [...t];
        pending.remove(id);
        notifyListeners();
        await _doc.set({'times': {id: t.join(',')}}, SetOptions(merge: true));
        try {
          await _doc.update({FieldPath(['pending', id]): FieldValue.delete()});
        } catch (_) {}
        return 'live';
      }
      final e = {'t': t.join(','), 'by': Cloud.i.name, 'uid': Cloud.i.uid, 'at': DateTime.now().millisecondsSinceEpoch, 'note': ''};
      pending[id] = e;
      notifyListeners();
      await _doc.set({'pending': {id: e}}, SetOptions(merge: true));
      return 'wait';
    } catch (_) {
      return 'fail';
    }
  }

  /// Accepts a waiting timing (it reaches every reader), or sends it back with a note for its writer.
  Future<bool> decide(String id, {required bool accept, String note = ''}) async {
    final e = pending[id];
    if (e == null || !canApprove) return false;
    try {
      if (accept) {
        final t = _nums(e['t']);
        await _doc.set({'times': {id: t.join(',')}}, SetOptions(merge: true));
        await _doc.update({FieldPath(['pending', id]): FieldValue.delete()});
        times[id] = t;
        pending.remove(id);
      } else {
        await _doc.update({FieldPath(['pending', id, 'note']): note.isEmpty ? 'يحتاج تعديلاً' : note});
        e['note'] = note.isEmpty ? 'يحتاج تعديلاً' : note;
      }
      notifyListeners();
      return true;
    } catch (_) {
      return false;
    }
  }

  static String _key(String s) => Ar.norm(s).replaceAll(RegExp(r'[^ء-ي ]'), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();

  /// The poem in the app that a recording recites, found by its opening hemistich
  /// (and the line it starts at, when the app holds only a part of the poem).
  final _found = <String, (Poem, int)?>{};
  (Poem, int)? poemOf(Recital r) => _found.containsKey(r.id) ? _found[r.id] : (_found[r.id] = _find(r));

  (Poem, int)? _find(Recital r) {
    final m = _byOpening ??= () {
      final m = <String, (Poem, int)>{};
      for (final p in Library.wide) {
        for (var i = 0; i < p.lines.length; i++) {
          if (p.lines[i].isEmpty) continue;
          final k = _key(p.lines[i].first);
          if (k.length >= 8) m.putIfAbsent(k, () => (p, i));
        }
      }
      return m;
    }();
    final k = _key(r.title);
    if (k.length < 8) return null;
    final hit = m[k];
    if (hit != null) return hit;
    // a title may carry a few more words than the hemistich
    for (final e in m.entries) {
      if (e.key.length >= 12 && (k.startsWith(e.key) || e.key.startsWith(k))) return e.value;
    }
    return null;
  }

  /// The recordings of this poem (by any reciter), for its «استمع» button.
  List<Recital> forPoem(Poem p) => [
        for (final r in shown)
          if (poemOf(r)?.$1.id == p.id) r
      ];
}

/// The page of all recordings, each poem on its own row with who recites it.
class RecitersScreen extends StatefulWidget {
  /// 'n' or 'w': the page of one reciter, with a word about him over his recordings.
  final String by;
  const RecitersScreen({super.key, this.by = ''});
  @override
  State<RecitersScreen> createState() => _RecitersScreenState();
}

class _RecitersScreenState extends State<RecitersScreen> {
  String q = '';
  late String by = widget.by;
  bool mineOnly = false;
  bool removed = false;
  bool withText = false;
  bool review = false;

  @override
  void initState() {
    super.initState();
    Recitals.i.load(fresh: Recitals.canTime);
    Playlist.i.load();
    Voices.i.load();
  }

  Widget _about(BuildContext context, Recitals r) {
    final l = [for (final x in r.shown) if (x.by == widget.by) x];
    final secs = l.fold<int>(0, (a, x) => a + x.seconds);
    final poets = <String, int>{};
    for (final x in l) {
      if (x.poet.isNotEmpty) poets[x.poet] = (poets[x.poet] ?? 0) + 1;
    }
    final top = (poets.entries.toList()..sort((a, b) => b.value.compareTo(a.value))).take(4).map((e) => e.key).join('، ');
    final name = widget.by == 'n' ? 'أسامة النهاري' : 'أسامة الواعظ';
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      child: SoftCard(
        child: Row(children: [
          const RoundIcon(Icons.record_voice_over_rounded, size: 54),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(name, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: C.ink(context))),
              Text('ملقٍ للشعر العربي · ${Ar.num(l.length)} تسجيلاً${secs > 0 ? ' · نحو ${Ar.num((secs / 3600).ceil())} ساعة' : ''}', style: TextStyle(height: 1.6, color: C.muted(context))),
              if (top.isNotEmpty) Text('أكثر من ألقى لهم: $top', style: TextStyle(fontSize: 13, height: 1.6, color: C.muted(context))),
            ]),
          ),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Recitals.i,
        builder: (context, _) {
          final r = Recitals.i;
          final dev = Recitals.canHide;
          final mine = [for (final e in r.pending.entries) if (e.value['uid'] == Cloud.i.uid) e.key];
          final k = Ar.norm(q.trim());
          final list = [
            for (final x in (removed ? r.all.where((x) => r.hidden.contains(x.id)) : (mineOnly ? Playlist.i.of(r) : r.shown)))
              if (review && !(Recitals.canApprove ? r.waiting : mine).contains(x.id))
                ...const <Recital>[]
              else if ((by.isEmpty || x.by == by) && (!withText || r.qasidaOf(x) != null || r.poemOf(x) != null) && (k.isEmpty || Ar.norm(x.title).contains(k) || Ar.norm(x.poet).contains(k) || Ar.norm(x.poetName).contains(k))) x
          ];
          return Scaffold(
            appBar: AppBar(title: Text(widget.by.isEmpty ? 'القرّاء' : 'صفحة الملقي'), actions: [
              if (widget.by.isEmpty) IconButton(tooltip: 'ختمة الشعر', onPressed: () => push(context, const KhatmaScreen()), icon: const Icon(Icons.flag_outlined)),
              if (widget.by.isEmpty) IconButton(tooltip: 'إلقاءات القرّاء', onPressed: () => push(context, const VoicesListScreen()), icon: const Icon(Icons.mic_none_rounded)),
              if (widget.by.isEmpty && Voices.available && Voices.reviewer) IconButton(tooltip: 'مراجعة الإلقاءات', onPressed: () => push(context, const VoiceReviewScreen()), icon: const Icon(Icons.fact_check_outlined)),
            ]),
            floatingActionButton: mineOnly && list.isNotEmpty
                ? Padding(
                    padding: const EdgeInsets.only(bottom: 90),
                    child: FloatingActionButton.extended(
                      onPressed: () => push(context, RecitalScreen(recital: list.first, queue: list)),
                      icon: const Icon(Icons.play_arrow_rounded),
                      label: const Text('شغّل القائمة متتابعة'),
                    ),
                  )
                : null,
            body: Column(children: [
              if (widget.by.isNotEmpty) _about(context, r),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: TextField(
                  decoration: const InputDecoration(prefixIcon: Icon(Icons.search_rounded), hintText: 'ابحث بمطلع القصيدة أو اسم الشاعر'),
                  onChanged: (v) => setState(() => q = v),
                ),
              ),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(children: [
                  ListenableBuilder(
                    listenable: Playlist.i,
                    builder: (context, _) => Padding(
                      padding: const EdgeInsetsDirectional.only(end: 8),
                      child: FilterChip(avatar: const Icon(Icons.queue_music_rounded, size: 18), label: Text('قائمتي (${Ar.num(Playlist.i.ids.length)})'), selected: mineOnly, onSelected: (v) => setState(() => mineOnly = v)),
                    ),
                  ),
                  for (final (v, t) in const [('', 'الكل'), ('n', 'أسامة النهاري'), ('w', 'أسامة الواعظ')])
                    if (widget.by.isEmpty)
                    Padding(
                      padding: const EdgeInsetsDirectional.only(end: 8),
                      child: ChoiceChip(label: Text(t), selected: by == v && !removed, onSelected: (_) => setState(() {
                            by = v;
                            removed = false;
                          })),
                    ),
                  Padding(
                    padding: const EdgeInsetsDirectional.only(end: 8),
                    child: FilterChip(label: const Text('لها نص'), selected: withText, onSelected: (v) => setState(() => withText = v)),
                  ),
                  if (Recitals.canApprove && r.waiting.isNotEmpty)
                    Padding(
                      padding: const EdgeInsetsDirectional.only(end: 8),
                      child: FilterChip(avatar: const Icon(Icons.fact_check_outlined, size: 18), label: Text('مراجعة التوقيت (${Ar.num(r.waiting.length)})'), selected: review, onSelected: (v) => setState(() => review = v)),
                    ),
                  if (!Recitals.canApprove && mine.isNotEmpty)
                    Padding(
                      padding: const EdgeInsetsDirectional.only(end: 8),
                      child: FilterChip(label: Text('توقيتي المنتظر (${Ar.num(mine.length)})'), selected: review, onSelected: (v) => setState(() => review = v)),
                    ),
                  if (dev && r.hidden.isNotEmpty)
                    ChoiceChip(label: Text('المخفية (${Ar.num(r.hidden.length)})'), selected: removed, onSelected: (_) => setState(() => removed = !removed)),
                  if (dev)
                    Padding(
                      padding: const EdgeInsetsDirectional.only(start: 8),
                      child: ActionChip(
                        avatar: Icon(removed ? Icons.visibility_outlined : Icons.visibility_off_outlined, size: 18),
                        label: Text(removed ? 'أظهر كل هذه' : 'أخفِ كل هذه'),
                        onPressed: () async {
                          final ok = await r.setAllHidden(by, !removed);
                          if (context.mounted) toast(context, !ok ? 'تغيّر عندك فقط: تحقّق من الإنترنت' : (removed ? 'ظهرت للقرّاء' : 'أُخفيت عن القرّاء'));
                        },
                      ),
                    ),
                ]),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 4),
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Text('${Ar.num(list.length)} تسجيلاً · تُشغَّل من يوتيوب، وتحتاج اتصالاً بالإنترنت', style: TextStyle(fontSize: 13, color: C.muted(context))),
                ),
              ),
              Expanded(
                child: r.all.isEmpty
                    ? const Center(child: CircularProgressIndicator())
                    : list.isEmpty
                        ? EmptyNote(Icons.graphic_eq_rounded, mineOnly ? 'قائمتك فارغة. اضغط علامة الإضافة بجانب أي تسجيل ليدخل قائمتك، ثم شغّلها متتابعة.' : 'لا تسجيل بهذا البحث.')
                        : ListView.builder(
                            padding: pagePad(context, const EdgeInsets.fromLTRB(16, 4, 16, 140)),
                            itemCount: list.length,
                            itemBuilder: (context, i) {
                              final x = list[i];
                              return Padding(
                                padding: const EdgeInsets.only(bottom: 8),
                                child: SoftCard(
                                  onTap: () => push(context, RecitalScreen(recital: x, review: review && Recitals.canApprove, queue: mineOnly ? list : const [])),
                                  padding: const EdgeInsets.all(12),
                                  child: Row(children: [
                                    const RoundIcon(Icons.play_arrow_rounded, size: 44),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                        Text(x.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontFamily: verseFont, fontSize: 19, height: 1.5, color: C.ink(context))),
                                        Text(
                                          [if (x.poetLine.isNotEmpty) x.poetLine, 'إلقاء ${x.reciter}', if (x.length.isNotEmpty) x.length].join(' · '),
                                          style: TextStyle(fontSize: 13, color: C.muted(context)),
                                        ),
                                      ]),
                                    ),
                                    if (r.qasidaOf(x) != null) Padding(padding: const EdgeInsetsDirectional.only(start: 4), child: Icon(Icons.article_outlined, size: 18, color: C.accent(context))),
                                    if (r.times.containsKey(x.id)) Padding(padding: const EdgeInsetsDirectional.only(start: 4), child: Icon(Icons.timer_outlined, size: 18, color: C.accent(context))),
                                    ListenableBuilder(
                                      listenable: Playlist.i,
                                      builder: (context, _) => IconButton(
                                        tooltip: Playlist.i.has(x.id) ? 'أخرجه من قائمتي' : 'أضفه إلى قائمتي',
                                        onPressed: () => Playlist.i.toggle(x.id),
                                        icon: Icon(Playlist.i.has(x.id) ? Icons.playlist_add_check_rounded : Icons.playlist_add_rounded, color: Playlist.i.has(x.id) ? C.accent(context) : C.muted(context)),
                                      ),
                                    ),
                                    if (dev)
                                      IconButton(
                                        tooltip: removed ? 'أظهره للقرّاء' : 'أخفِه عن القرّاء',
                                        onPressed: () async {
                                          final ok = await r.setHidden(x.id, !removed);
                                          if (context.mounted) toast(context, !ok ? 'تغيّر عندك فقط: تحقّق من الإنترنت' : (removed ? 'ظهر للقرّاء' : 'أُخفي عن القرّاء'));
                                        },
                                        icon: Icon(removed ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                                      ),
                                  ]),
                                ),
                              );
                            },
                          ),
              ),
            ]),
          );
        },
      );
}

/// One recording: the player, and under it the poem's text when the app holds it. The hemistich
/// being recited is lit, and a tap on any hemistich starts the recording from it.
class RecitalScreen extends StatefulWidget {
  final Recital recital;

  /// Opened from «مراجعة التوقيت»: plays the waiting timing and shows what it changes.
  final bool review;

  /// «قائمتي»: when this recording ends the next one of the list starts by itself.
  final List<Recital> queue;

  /// Opened from a shared link: starts at this hemistich.
  final int? startAt;

  /// «إلقاء اليوم»: starts by itself, and begins again when it ends, until the page is left.
  final bool loop;
  const RecitalScreen({super.key, required this.recital, this.review = false, this.queue = const [], this.startAt, this.loop = false});
  @override
  State<RecitalScreen> createState() => _RecitalScreenState();
}

class _RecitalScreenState extends State<RecitalScreen> {
  late final YoutubePlayerController _c = YoutubePlayerController.fromVideoId(
    videoId: widget.recital.id,
    autoPlay: widget.loop,
    params: const YoutubePlayerParams(origin: 'https://www.youtube-nocookie.com', showFullscreenButton: false),
  );
  Timer? _tick;
  int _ms = 0;
  bool _moved = false;

  Recital? get _next {
    final i = widget.queue.indexWhere((x) => x.id == widget.recital.id);
    return i >= 0 && i + 1 < widget.queue.length ? widget.queue[i + 1] : null;
  }

  /// A verse with the voice that recites it, as a link that opens the recording at that verse.
  void _share(int i) {
    final v = _verseOf[i];
    final first = _verseOf.indexOf(v);
    final r = widget.recital;
    Share.share('${_lines[v].where((h) => h.trim().isNotEmpty).join('\n')}\n\n${r.poet.isNotEmpty ? '${r.poet} · ' : ''}بصوت ${r.reciter}\nاستمع إليه من هنا:\nhttps://muntaqayat.com/#/r/${r.id}/$first');
  }

  // The whole poem when the app holds it; otherwise the selection that opens with the same hemistich.
  late final Qasida? _q = Recitals.i.qasidaOf(widget.recital);
  late final (Poem, int)? _hit = _q == null ? Recitals.i.poemOf(widget.recital) : null;
  late final List<List<String>> _lines = _q != null ? _q!.lines : [if (_hit != null) ..._hit!.$1.lines.skip(_hit!.$2)];

  // The hemistichs in order, and the verse each belongs to.
  late final List<String> _parts = [
    for (final l in _lines)
      for (final h in l)
        if (h.trim().isNotEmpty) h
  ];
  late final List<int> _verseOf = [
    for (var v = 0; v < _lines.length; v++)
      for (final h in _lines[v])
        if (h.trim().isNotEmpty) v
  ];

  // a hemistich or a verse played again and again: from … to (milliseconds)
  (int, int)? _loop;
  final _open = <int>{}; // verses whose commentary is unfolded

  // timing by hand
  bool _editing = false;
  List<int> _t = [];

  Map<String, dynamic>? get _wait => Recitals.i.pending[widget.recital.id];
  List<int> get _live => Recitals.i.times[widget.recital.id] ?? const [];
  bool get _reviewing => widget.review && _wait != null;
  List<int> get _times => _editing ? _t : (_reviewing ? Recitals._nums(_wait!['t']) : _live);

  @override
  void initState() {
    super.initState();
    Recitals.i.load();
    if (widget.startAt != null) Future.delayed(const Duration(milliseconds: 2500), () => mounted ? _seek(widget.startAt!) : null);
    _tick = Timer.periodic(const Duration(milliseconds: 200), (_) async {
      try {
        final n = _next;
        if (n != null && !_moved && _c.value.playerState == PlayerState.ended) {
          _moved = true;
          if (mounted) Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => RecitalScreen(recital: n, queue: widget.queue)));
          return;
        }
        if (widget.loop && n == null && _c.value.playerState == PlayerState.ended) {
          _c.seekTo(seconds: 0, allowSeekAhead: true);
          _c.playVideo();
          return;
        }
        final s = await _c.currentTime;
        final ms = (s * 1000).round();
        final l = _loop;
        if (l != null && (ms >= l.$2 || ms < l.$1 - 400)) {
          _c.seekTo(seconds: l.$1 / 1000, allowSeekAhead: true);
          return;
        }
        if (mounted && ms != _ms) setState(() => _ms = ms);
      } catch (_) {}
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    _c.close();
    super.dispose();
  }

  /// The hemistich recited at this moment (-1 before the first one).
  int get _now {
    final t = _times;
    var at = -1;
    for (var i = 0; i < t.length && i < _parts.length; i++) {
      if (_ms + 150 >= t[i]) at = i;
    }
    return at;
  }

  Future<void> _seek(int i) async {
    final t = _times;
    if (i >= t.length) return;
    await _c.seekTo(seconds: t[i] / 1000, allowSeekAhead: true);
    _c.playVideo();
  }

  /// Where the hemistich [i] ends: the start of the next one, or the end of the recording.
  int _endOf(int i) {
    final t = _times;
    if (i + 1 < t.length) return t[i + 1];
    return widget.recital.seconds > 0 ? widget.recital.seconds * 1000 : t[i] + 15000;
  }

  /// What a tap on a timed hemistich offers: from here to the end, or this part again and again.
  void _choose(int i) {
    final v = _verseOf[i];
    final first = _verseOf.indexOf(v), last = _verseOf.lastIndexOf(v);
    final t = _times;
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (s) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: Text(_parts[i], textAlign: TextAlign.center, style: TextStyle(fontFamily: verseFont, fontSize: 20, height: 1.6, color: C.ink(s))),
          ),
          ListTile(
            leading: const Icon(Icons.play_arrow_rounded),
            title: const Text('استمع من هنا'),
            subtitle: const Text('إلى آخر القصيدة'),
            onTap: () {
              Navigator.pop(s);
              setState(() => _loop = null);
              _seek(i);
            },
          ),
          ListTile(
            leading: const Icon(Icons.repeat_one_rounded),
            title: const Text('كرّر هذا الشطر'),
            onTap: () {
              Navigator.pop(s);
              setState(() => _loop = (t[i], _endOf(i)));
              _seek(i);
            },
          ),
          ListTile(
            leading: const Icon(Icons.ios_share_rounded),
            title: const Text('شارك هذا البيت بصوته'),
            subtitle: const Text('رابط يفتح التسجيل عند هذا البيت'),
            onTap: () {
              Navigator.pop(s);
              _share(i);
            },
          ),
          if (last < t.length && last > first)
            ListTile(
              leading: const Icon(Icons.repeat_rounded),
              title: const Text('كرّر هذا البيت'),
              onTap: () {
                Navigator.pop(s);
                setState(() => _loop = (t[first], _endOf(last)));
                _seek(first);
              },
            ),
          const SizedBox(height: 8),
        ]),
      ),
    );
  }

  /// A first guess for every hemistich: the time of the recording shared out by the length of
  /// each one. It starts where the first hemistich was timed by hand (or a little after the
  /// beginning), and the developer then moves what is early or late.
  Future<void> _spread() async {
    var total = widget.recital.seconds * 1000;
    if (total <= 0) {
      try {
        total = ((await _c.duration) * 1000).round();
      } catch (_) {}
    }
    if (total <= 0 || _parts.isEmpty) {
      if (mounted) toast(context, 'شغّل التسجيل أولاً حتى تُعرف مدّته');
      return;
    }
    final start = _t.isNotEmpty ? _t.first : min(3000, total ~/ 30);
    final end = total - min(2000, total ~/ 40);
    final w = [for (final h in _parts) max(4, Ar.norm(h).replaceAll(' ', '').length)];
    final sum = w.fold<int>(0, (a, b) => a + b);
    var acc = 0;
    final t = <int>[];
    for (final x in w) {
      t.add(start + ((end - start) * acc / sum).round());
      acc += x;
    }
    setState(() => _t = t);
    if (mounted) toast(context, 'وُزّع الوقت تقديراً. استمع وعدّل ما تقدّم أو تأخّر ثم احفظ.');
  }

  String _clock(int ms) => '${ms ~/ 60000}:${((ms % 60000) / 1000).toStringAsFixed(2).padLeft(5, '0')}';

  @override
  Widget build(BuildContext context) {
    final r = widget.recital;
    final now = _now;
    final timed = _times.isNotEmpty;
    return Scaffold(
      appBar: AppBar(title: Text(r.title, maxLines: 1, overflow: TextOverflow.ellipsis), actions: [
        if (Voices.available && _lines.isNotEmpty)
          IconButton(
            tooltip: 'سجّل إلقاءك لهذه القصيدة',
            onPressed: () {
              _c.pauseVideo();
              push(context, VoiceRecordScreen(voiceKey: 'r${r.id}', title: r.title, poet: r.poet, lines: _lines));
            },
            icon: const Icon(Icons.mic_none_rounded),
          ),
        ListenableBuilder(
          listenable: Playlist.i,
          builder: (context, _) => IconButton(
            tooltip: Playlist.i.has(r.id) ? 'أخرجه من قائمتي' : 'أضفه إلى قائمتي',
            onPressed: () {
              Playlist.i.toggle(r.id);
              toast(context, Playlist.i.has(r.id) ? 'أُضيف إلى قائمتك' : 'أُخرج من قائمتك');
            },
            icon: Icon(Playlist.i.has(r.id) ? Icons.playlist_add_check_rounded : Icons.playlist_add_rounded),
          ),
        ),
      ]),
      body: Column(children: [
        YoutubePlayer(controller: _c, aspectRatio: 16 / 9),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
          child: Row(children: [
            Expanded(
              child: InkWell(
                onTap: () => push(context, RecitersScreen(by: r.by)),
                child: Text([if (r.poet.isNotEmpty) r.poet, 'إلقاء ${r.reciter} ‹'].join(' · '), style: TextStyle(fontWeight: FontWeight.w700, color: C.accent(context))),
              ),
            ),
            if (_next != null) Padding(padding: const EdgeInsetsDirectional.only(end: 6), child: Text('التالي: ${_next!.title}', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: C.muted(context)))),
            if (Recitals.canTime && _parts.isNotEmpty)
              TextButton.icon(
                onPressed: () => setState(() {
                  _editing = !_editing;
                  // a supervisor goes on from what he sent, the others from what readers have now
                  if (_editing) _t = _wait != null && (_wait!['uid'] == Cloud.i.uid || Recitals.canApprove) ? Recitals._nums(_wait!['t']) : [..._live];
                }),
                icon: Icon(_editing ? Icons.close_rounded : Icons.timer_outlined, size: 18),
                label: Text(_editing ? 'أغلق التوقيت' : 'وقّت الأشطر'),
              ),
          ]),
        ),
        if (_q != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: Text('${Ar.num(_q!.lines.length)} بيتاً${_q!.checked ? '' : (Recitals.i.qasaid.contains(_q) ? ' · تحتاج مقابلة أخيرة' : ' · لم تُظهرها للقرّاء بعد: يراها المشرفون فقط')}\n${_q!.source}', style: TextStyle(fontSize: 12.5, height: 1.6, color: C.muted(context))),
            ),
          ),
        if (_loop != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: ActionChip(avatar: const Icon(Icons.repeat_rounded, size: 18), label: const Text('يتكرّر الآن · أوقف التكرار'), onPressed: () => setState(() => _loop = null)),
          ),
        if (_editing) _timingBar(context),
        if (_reviewing && !_editing) _reviewBar(context),
        if (!_reviewing && !_editing && _wait != null && _wait!['uid'] == Cloud.i.uid)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
            child: Text(
              '${_wait!['note'] ?? ''}'.isEmpty ? 'توقيتك أُرسل وينتظر الاعتماد.' : 'رُدّ توقيتك: ${_wait!['note']}. عدّله من «وقّت الأشطر» ثم احفظ.',
              style: TextStyle(height: 1.6, color: '${_wait!['note'] ?? ''}'.isEmpty ? C.accent(context) : const Color(0xFFB3261E)),
            ),
          ),
        Expanded(
          child: _parts.isEmpty
              ? Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text('نص هذه القصيدة ليس في التطبيق بعد. تستمع إليها هنا، ويُضاف نصها لاحقاً.', textAlign: TextAlign.center, style: TextStyle(height: 1.8, color: C.muted(context))),
                )
              : ListView.builder(
                  padding: pagePad(context, const EdgeInsets.fromLTRB(16, 4, 16, 140)),
                  itemCount: _parts.length + 1,
                  itemBuilder: (context, i) {
                    if (i == 0) {
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Text(
                          _editing
                              ? 'شغّل التسجيل، واضغط «وقّت هنا» عند أول كل شطر. أو وقّت الشطر الأول وحده ثم «وزّع تلقائياً»، وعدّل بالأزرار الصغيرة واحفظ.'
                              : timed
                                  ? 'اضغط على أي شطر: استمع منه إلى الآخر، أو كرّره، أو كرّر بيته.'
                                  : _q != null
                                      ? 'نص القصيدة كاملاً. لم تُوقَّت أشطرها بعد، فالضغط عليها لا يحرّك التسجيل.'
                                      : 'نص القصيدة كما في التطبيق. قد يقرأ الملقي أبياتاً ليست هنا.',
                          style: TextStyle(fontSize: 13, height: 1.6, color: C.muted(context)),
                        ),
                      );
                    }
                    final n = i - 1;
                    final lit = n == now && timed;
                    final has = n < _times.length;
                    final verse = _verseOf[n];
                    final lastOfVerse = n + 1 >= _parts.length || _verseOf[n + 1] != verse;
                    final note = lastOfVerse ? _q?.notes[verse] : null;
                    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                     InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: _editing ? (has ? () => _seek(n) : null) : (has ? () => _choose(n) : null),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        margin: EdgeInsets.only(bottom: lastOfVerse && note == null ? 12 : 2),
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(color: lit ? C.accent(context).withValues(alpha: 0.14) : Colors.transparent, borderRadius: BorderRadius.circular(12)),
                        child: Row(children: [
                          Expanded(
                            child: Align(
                              alignment: lastOfVerse && n > 0 && _verseOf[n - 1] == verse ? AlignmentDirectional.centerEnd : AlignmentDirectional.centerStart,
                              child: lit
                                  ? Builder(builder: (context) {
                                      // word by word: the words already said are in the full colour, the rest wait
                                      final words = _parts[n].split(' ');
                                      final from = _times[n], to = _endOf(n);
                                      final k = to <= from ? words.length : (((_ms - from) / (to - from)) * words.length).floor().clamp(0, words.length - 1);
                                      return Text.rich(
                                        TextSpan(children: [
                                          for (var w = 0; w < words.length; w++)
                                            TextSpan(text: '${words[w]}${w + 1 < words.length ? ' ' : ''}', style: TextStyle(color: w <= k ? C.accent(context) : C.accent(context).withValues(alpha: 0.38))),
                                        ]),
                                        style: TextStyle(fontFamily: verseFont, fontSize: 21, height: 1.7, fontWeight: FontWeight.w700),
                                      );
                                    })
                                  : Text(_parts[n], style: TextStyle(fontFamily: verseFont, fontSize: 21, height: 1.7, fontWeight: FontWeight.w400, color: C.ink(context))),
                            ),
                          ),
                          if (_reviewing && !_editing && has)
                            Builder(builder: (_) {
                              final was = n < _live.length ? _live[n] : null;
                              final now2 = _times[n];
                              if (was == now2) return const SizedBox.shrink();
                              return Text(
                                was == null ? 'جديد ${_clock(now2)}' : '${_clock(was)} ← ${_clock(now2)}',
                                textDirection: TextDirection.ltr,
                                style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: Color(0xFFB3261E)),
                              );
                            }),
                          if (_editing && has) ...[
                            IconButton(visualDensity: VisualDensity.compact, tooltip: 'أبكر بعُشر ثانية', onPressed: () => setState(() => _t[n] = _t[n] < 100 ? 0 : _t[n] - 100), icon: const Icon(Icons.remove_rounded, size: 18)),
                            Text(_clock(_times[n]), textDirection: TextDirection.ltr, style: TextStyle(fontSize: 12, color: C.muted(context))),
                            IconButton(visualDensity: VisualDensity.compact, tooltip: 'أبعد بعُشر ثانية', onPressed: () => setState(() => _t[n] = _t[n] + 100), icon: const Icon(Icons.add_rounded, size: 18)),
                          ],
                        ]),
                      ),
                     ),
                      if (note != null)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                          child: InkWell(
                            onTap: () => setState(() => _open.contains(verse) ? _open.remove(verse) : _open.add(verse)),
                            child: Text(
                              _open.contains(verse) ? '$note\n— ${_q!.notesFrom}' : 'الشرح ⌄',
                              style: TextStyle(fontSize: _open.contains(verse) ? 14.5 : 12.5, height: 1.8, color: _open.contains(verse) ? C.ink(context) : C.accent(context)),
                            ),
                          ),
                        ),
                    ]);
                  },
                ),
        ),
      ]),
    );
  }

  Widget _timingBar(BuildContext context) => Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(12, 6, 12, 8),
        decoration: BoxDecoration(color: C.card(context), border: Border(bottom: BorderSide(color: C.line(context)))),
        child: Wrap(spacing: 8, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
          FilledButton.icon(
            onPressed: _t.length >= _parts.length
                ? null
                : () async {
                    final s = await _c.currentTime;
                    setState(() => _t.add((s * 1000).round()));
                  },
            icon: const Icon(Icons.touch_app_rounded, size: 18),
            label: Text(_t.length >= _parts.length ? 'اكتملت الأشطر' : 'وقّت هنا: الشطر ${Ar.num(_t.length + 1)}'),
          ),
          OutlinedButton.icon(
            onPressed: _spread,
            icon: const Icon(Icons.auto_fix_high_rounded, size: 18),
            label: const Text('وزّع تلقائياً'),
          ),
          OutlinedButton(onPressed: _t.isEmpty ? null : () => setState(() => _t.removeLast()), child: const Text('تراجع')),
          OutlinedButton(onPressed: _t.isEmpty ? null : () => setState(() => _t.clear()), child: const Text('امسح الكل')),
          FilledButton.tonal(
            onPressed: () async {
              // each hemistich must start after the one before it
              for (var i = 1; i < _t.length; i++) {
                if (_t[i] < _t[i - 1]) _t[i] = _t[i - 1];
              }
              final r = await Recitals.i.saveTimes(widget.recital.id, _t);
              if (!context.mounted) return;
              toast(context, r == 'live' ? 'حُفظ التوقيت عند الجميع' : (r == 'wait' ? 'أُرسل توقيتك، ويظهر للقرّاء بعد اعتماده' : 'لم يُحفظ: تحقّق من الإنترنت أو من صلاحيتك'));
              if (r != 'fail') setState(() => _editing = false);
            },
            child: const Text('احفظ'),
          ),
          Text('الآن ${_clock(_ms)}', textDirection: TextDirection.ltr, style: TextStyle(fontSize: 12.5, color: C.muted(context))),
        ]),
      );
}

extension on _RecitalScreenState {
  /// The developer's bar over a waiting timing: who sent it, how much it changes, accept or send back.
  Widget _reviewBar(BuildContext context) {
    final w = _wait!;
    final t = _times;
    var changed = 0;
    for (var i = 0; i < t.length; i++) {
      if (i >= _live.length || _live[i] != t[i]) changed++;
    }
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 8),
      decoration: BoxDecoration(color: C.card(context), border: Border(bottom: BorderSide(color: C.line(context)))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(
          'توقيت من ${w['by'] ?? 'مشرف'} · ${Ar.num(t.length)} شطراً${_live.isEmpty ? ' (أول توقيت للقصيدة)' : ' · تغيّر منها ${Ar.num(changed)}، وهي المعلَّمة بالأحمر'}',
          style: TextStyle(height: 1.6, color: C.ink(context)),
        ),
        const SizedBox(height: 6),
        Wrap(spacing: 8, runSpacing: 6, children: [
          FilledButton.icon(
            onPressed: () async {
              final ok = await Recitals.i.decide(widget.recital.id, accept: true);
              if (!context.mounted) return;
              toast(context, ok ? 'اعتُمد وظهر للقرّاء' : 'تعذّر');
              if (ok) Navigator.pop(context);
            },
            icon: const Icon(Icons.check_rounded, size: 18),
            label: const Text('اعتمده'),
          ),
          OutlinedButton(
            onPressed: () async {
              final c = TextEditingController();
              final note = await showDialog<String>(
                context: context,
                builder: (d) => AlertDialog(
                  title: const Text('ملاحظتك للمشرف'),
                  content: TextField(controller: c, autofocus: true, minLines: 2, maxLines: 4, decoration: const InputDecoration(hintText: 'مثلاً: الشطر الخامس متأخر')),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(d), child: const Text('إلغاء')),
                    FilledButton(onPressed: () => Navigator.pop(d, c.text.trim()), child: const Text('ردّه')),
                  ],
                ),
              );
              if (note == null) return;
              final ok = await Recitals.i.decide(widget.recital.id, accept: false, note: note);
              if (!context.mounted) return;
              toast(context, ok ? 'رُدّ إليه مع ملاحظتك' : 'تعذّر');
              if (ok) Navigator.pop(context);
            },
            child: const Text('ردّه بملاحظة'),
          ),
        ]),
      ]),
    );
  }
}

/// «استمع» on a poem's page: a coloured bar over the verses, one for each reciter who recorded
/// the poem, with the length of the recording and a moving sign that there is a voice to hear.
class ListenBar extends StatelessWidget {
  final Poem poem;
  const ListenBar({super.key, required this.poem});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([Recitals.i, Voices.i]),
        builder: (context, _) {
          final l = Recitals.i.forPoem(poem);
          // readers' accepted recitations of this piece, or of the poem a recording recites
          final mine = Voices.i.forKeys({'p${poem.id}', for (final r in l) 'r${r.id}'});
          if (l.isEmpty && mine.isEmpty) return const SizedBox.shrink();
          return Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: Column(children: [
              for (final r in l)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: ListenStrip(title: 'استمع بصوت ${r.reciter}', sub: r.seconds <= 0 ? '' : (r.seconds < 60 ? 'أقل من دقيقة' : '${r.length} دقيقة'), onTap: () => push(context, RecitalScreen(recital: r))),
                ),
              for (final v in mine)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: ListenStrip(title: 'استمع بصوت ${v.name}', sub: v.seconds < 60 ? 'من إلقاء القرّاء' : '${v.length} دقيقة · من إلقاء القرّاء', onTap: () => push(context, VoicePlayScreen(voice: v))),
                ),
            ]),
          );
        },
      );
}

const listenA = Color(0xFF0E7C7B), listenB = Color(0xFF14506E);

class ListenStrip extends StatefulWidget {
  final String title, sub;
  final VoidCallback onTap;
  const ListenStrip({super.key, required this.title, required this.sub, required this.onTap});
  @override
  State<ListenStrip> createState() => _ListenStripState();
}

class _ListenStripState extends State<ListenStrip> with SingleTickerProviderStateMixin {
  late final AnimationController _a = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400))..repeat();

  @override
  void dispose() {
    _a.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final mins = widget.sub;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: widget.onTap,
        child: Ink(
          padding: const EdgeInsets.fromLTRB(12, 10, 14, 10),
          decoration: BoxDecoration(
            gradient: const LinearGradient(colors: [listenA, listenB], begin: AlignmentDirectional.centerStart, end: AlignmentDirectional.centerEnd),
            borderRadius: BorderRadius.circular(18),
            boxShadow: [BoxShadow(color: listenA.withValues(alpha: 0.28), blurRadius: 12, offset: const Offset(0, 4))],
          ),
          child: Row(children: [
            AnimatedBuilder(
              animation: _a,
              builder: (context, child) {
                final t = Curves.easeInOut.transform(_a.value < 0.5 ? _a.value * 2 : (1 - _a.value) * 2);
                return Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.white,
                    boxShadow: [BoxShadow(color: Colors.white.withValues(alpha: 0.55 * (1 - t)), blurRadius: 2, spreadRadius: 9 * t)],
                  ),
                  child: child,
                );
              },
              child: const Icon(Icons.play_arrow_rounded, color: listenB, size: 30),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(widget.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800, color: Colors.white)),
                if (mins.isNotEmpty) Text(mins, style: const TextStyle(fontSize: 12.5, color: Colors.white70)),
              ]),
            ),
            // the little bars that rise and fall, as on a playing recording
            AnimatedBuilder(
              animation: _a,
              builder: (context, _) => Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                for (var k = 0; k < 4; k++)
                  Container(
                    width: 3.5,
                    height: 7 + 15 * (0.5 + 0.5 * sin(2 * pi * (_a.value + k * 0.23))),
                    margin: const EdgeInsets.symmetric(horizontal: 1.5),
                    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(2)),
                  ),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

/// «قائمتي»: the recordings a reader gathered to hear one after another. Kept on the phone alone.
class Playlist extends ChangeNotifier {
  Playlist._();
  static final i = Playlist._();
  List<String> ids = [];
  SharedPreferences? _p;

  Future<void> load() async {
    if (_p != null) return;
    _p = await SharedPreferences.getInstance();
    ids = _p!.getStringList('playlist') ?? [];
    notifyListeners();
  }

  bool has(String id) => ids.contains(id);

  void toggle(String id) {
    has(id) ? ids.remove(id) : ids.add(id);
    _p?.setStringList('playlist', ids);
    notifyListeners();
  }

  /// In the order the reader added them.
  List<Recital> of(Recitals r) {
    final by = {for (final x in r.shown) x.id: x};
    return [for (final id in ids) if (by[id] != null) by[id]!];
  }
}

/// A shared link to a recording: the list of recordings is read first, then the recording opens.
class RecitalLink extends StatelessWidget {
  final String id;
  final int at;
  final Widget home;
  const RecitalLink({super.key, required this.id, required this.at, required this.home});
  @override
  Widget build(BuildContext context) => FutureBuilder<void>(
        future: Recitals.i.load(),
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) return const Scaffold(body: Center(child: CircularProgressIndicator()));
          final r = Recitals.i.shown.where((x) => x.id == id).firstOrNull;
          return r == null ? home : RecitalScreen(recital: r, startAt: at);
        },
      );
}
