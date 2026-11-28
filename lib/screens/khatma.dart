import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data.dart';
import '../main.dart' show openPoem;
import '../services/likes.dart';
import '../ui.dart';
import 'lists.dart';
import 'recitals.dart';

/// «ختمة الشعر»: one recorded poem a week, a part of it each day, heard and learnt by heart.
/// Everything is kept on the phone: the poem in hand, the parts done, and the poems finished.
class Khatma extends ChangeNotifier {
  Khatma._();
  static final i = Khatma._();
  SharedPreferences? _p;

  String rid = ''; // the recording of the poem in hand
  int startDay = 0;
  Set<int> done = {};
  List<Map<String, dynamic>> finished = [];

  static int get today => DateTime.now().millisecondsSinceEpoch ~/ 86400000;

  Future<void> load() async {
    if (_p != null) return;
    _p = await SharedPreferences.getInstance();
    try {
      final j = jsonDecode(_p!.getString('khatma') ?? '{}') as Map<String, dynamic>;
      rid = '${j['rid'] ?? ''}';
      startDay = (j['start'] ?? 0) as int;
      done = {for (final x in j['done'] as List? ?? const []) x as int};
      finished = [for (final x in j['finished'] as List? ?? const []) Map<String, dynamic>.from(x as Map)];
    } catch (_) {}
    notifyListeners();
  }

  void _save() {
    _p?.setString('khatma', jsonEncode({'rid': rid, 'start': startDay, 'done': done.toList(), 'finished': finished}));
    notifyListeners();
  }

  void start(Recital r) {
    rid = r.id;
    startDay = today;
    done = {};
    _save();
  }

  void leave() {
    rid = '';
    done = {};
    _save();
  }

  /// Marks a part as learnt; the seventh closes the poem and writes it among the finished.
  bool mark(int part, int parts, Recital r) {
    done.add(part);
    final all = done.length >= parts;
    if (all) {
      finished.insert(0, {'t': r.title, 'p': r.poet, 'at': DateTime.now().millisecondsSinceEpoch, 'days': today - startDay + 1});
      rid = '';
      done = {};
    }
    _save();
    return all;
  }
}

class KhatmaScreen extends StatefulWidget {
  const KhatmaScreen({super.key});
  @override
  State<KhatmaScreen> createState() => _KhatmaScreenState();
}

class _KhatmaScreenState extends State<KhatmaScreen> {
  final k = Khatma.i;
  String q = '';

  @override
  void initState() {
    super.initState();
    k.load();
    Recitals.i.load();
  }

  /// The verses of a recording's poem, when the app holds them.
  static List<List<String>> linesOf(Recital r) {
    final w = Recitals.i.qasidaOf(r);
    if (w != null) return w.lines;
    final h = Recitals.i.poemOf(r);
    return h == null ? const [] : h.$1.lines.skip(h.$2).toList();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([k, Recitals.i]),
        builder: (context, _) {
          final cur = Recitals.i.shown.where((x) => x.id == k.rid).firstOrNull;
          return Scaffold(
            appBar: AppBar(title: const Text('ختمة الشعر')),
            body: cur == null ? _pick(context) : _plan(context, cur),
          );
        },
      );

  Widget _pick(BuildContext context) {
    final key = Ar.norm(q.trim());
    final list = [
      for (final r in Recitals.i.shown)
        if (linesOf(r).length >= 4 && (key.isEmpty || Ar.norm('${r.title} ${r.poet}').contains(key))) r
    ];
    return ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 140), children: [
      SoftCard(
        child: Text(
          'اختر قصيدة مسموعة، فيقسمها التطبيق على سبعة أيام: كل يوم مقطع تسمعه وتكرّره حتى تحفظه. إذا أتممت السبعة كُتبت القصيدة في ختماتك.',
          style: TextStyle(fontSize: 15.5, height: 1.8, color: C.ink(context)),
        ),
      ),
      if (k.finished.isNotEmpty) ...[
        const SizedBox(height: 14),
        Text('ختماتك (${Ar.num(k.finished.length)})', style: TextStyle(fontWeight: FontWeight.w800, color: C.ink(context))),
        const SizedBox(height: 6),
        for (final f in k.finished)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Row(children: [
              const Icon(Icons.workspace_premium_rounded, color: Color(0xFFB08A3E)),
              const SizedBox(width: 8),
              Expanded(child: Text('${f['t']}${'${f['p'] ?? ''}'.isEmpty ? '' : ' · ${f['p']}'}', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: C.ink(context)))),
              Text('في ${Ar.num((f['days'] ?? 7) as int)} يوماً', style: TextStyle(fontSize: 12.5, color: C.muted(context))),
            ]),
          ),
      ],
      const SizedBox(height: 14),
      TextField(decoration: const InputDecoration(prefixIcon: Icon(Icons.search_rounded), hintText: 'ابحث بمطلع القصيدة أو اسم الشاعر'), onChanged: (v) => setState(() => q = v)),
      const SizedBox(height: 10),
      if (Recitals.i.all.isEmpty) const Center(child: Padding(padding: EdgeInsets.all(24), child: CircularProgressIndicator())),
      for (final r in list)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: SoftCard(
            padding: const EdgeInsets.all(12),
            onTap: () => k.start(r),
            child: Row(children: [
              const RoundIcon(Icons.flag_outlined, size: 44),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(r.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontFamily: verseFont, fontSize: 19, height: 1.5, color: C.ink(context))),
                  Text([if (r.poet.isNotEmpty) r.poet, Ar.verses(linesOf(r).length), 'إلقاء ${r.reciter}'].join(' · '), style: TextStyle(fontSize: 13, color: C.muted(context))),
                ]),
              ),
            ]),
          ),
        ),
    ]);
  }

  Widget _plan(BuildContext context, Recital r) {
    final lines = linesOf(r);
    if (lines.isEmpty) return Center(child: TextButton(onPressed: k.leave, child: const Text('نص القصيدة لم يعد ظاهراً. اختر قصيدة أخرى')));
    final parts = lines.length < 7 ? lines.length : 7;
    final per = (lines.length / parts).ceil();
    final day = (Khatma.today - k.startDay).clamp(0, parts - 1);
    return ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 140), children: [
      SoftCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(r.title, style: TextStyle(fontFamily: verseFont, fontSize: 21, height: 1.6, color: C.ink(context))),
          Text([if (r.poet.isNotEmpty) r.poet, Ar.verses(lines.length), 'إلقاء ${r.reciter}'].join(' · '), style: TextStyle(color: C.muted(context))),
          const SizedBox(height: 12),
          ClipRRect(borderRadius: BorderRadius.circular(8), child: LinearProgressIndicator(value: k.done.length / parts, minHeight: 9)),
          const SizedBox(height: 6),
          Text('حفظت ${Ar.num(k.done.length)} من ${Ar.num(parts)} مقاطع · اليوم ${Ar.num(day + 1)}', style: TextStyle(fontSize: 13, color: C.muted(context))),
          const SizedBox(height: 8),
          Wrap(spacing: 8, children: [
            OutlinedButton.icon(onPressed: () => push(context, RecitalScreen(recital: r)), icon: const Icon(Icons.headphones_rounded, size: 18), label: const Text('استمع إليها كاملة')),
            TextButton(
              onPressed: () async {
                final ok = await showDialog<bool>(
                  context: context,
                  builder: (d) => AlertDialog(
                    title: const Text('ترك هذه القصيدة؟'),
                    content: const Text('يُمحى ما حفظته منها، وتختار قصيدة أخرى.'),
                    actions: [TextButton(onPressed: () => Navigator.pop(d), child: const Text('لا')), FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('اتركها'))],
                  ),
                );
                if (ok == true) k.leave();
              },
              child: const Text('اختر قصيدة أخرى'),
            ),
          ]),
        ]),
      ),
      for (var p = 0; p < parts; p++)
        Builder(builder: (context) {
          final from = p * per, to = (from + per).clamp(0, lines.length);
          if (from >= lines.length) return const SizedBox.shrink();
          final isDone = k.done.contains(p);
          final open = p == day || (!isDone && p < day) || p == k.done.length;
          // the hemistich the part starts at, for «استمع»
          var h = 0;
          for (var v = 0; v < from; v++) {
            h += lines[v].where((x) => x.trim().isNotEmpty).length;
          }
          return Padding(
            padding: const EdgeInsets.only(top: 10),
            child: SoftCard(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Icon(isDone ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded, color: isDone ? const Color(0xFF2E7D32) : C.muted(context)),
                  const SizedBox(width: 8),
                  Expanded(child: Text('اليوم ${Ar.num(p + 1)} · الأبيات ${Ar.num(from + 1)} إلى ${Ar.num(to)}', style: TextStyle(fontWeight: FontWeight.w800, color: C.ink(context)))),
                ]),
                if (open || isDone) ...[
                  const SizedBox(height: 8),
                  for (var v = from; v < to; v++) Padding(padding: const EdgeInsets.only(bottom: 8), child: VerseLines(lines[v], size: 20)),
                  Wrap(spacing: 8, children: [
                    OutlinedButton.icon(
                      onPressed: () => push(context, RecitalScreen(recital: r, startAt: (Recitals.i.times[r.id]?.length ?? 0) > h ? h : null)),
                      icon: const Icon(Icons.play_arrow_rounded, size: 18),
                      label: const Text('استمع'),
                    ),
                    if (!isDone)
                      FilledButton(
                        onPressed: () {
                          final all = k.mark(p, parts, r);
                          toast(context, all ? 'بارك الله فيك. أتممت القصيدة، وكُتبت في ختماتك.' : 'أحسنت. إلى المقطع التالي.');
                        },
                        child: const Text('حفظتُ هذا المقطع'),
                      ),
                  ]),
                ],
              ]),
            ),
          );
        }),
    ]);
  }
}

/// «قصيدة الغد»: readers choose between three verses, and the one with most votes is «اختيار القرّاء»
/// of the next day. A vote leaves the phone with the likes, in the same three-hour batch.
/// The developer stopped voting for everyone; the page still shows the verses.
const votingOpen = false;

class VoteScreen extends StatefulWidget {
  const VoteScreen({super.key});
  @override
  State<VoteScreen> createState() => _VoteScreenState();
}

class _VoteScreenState extends State<VoteScreen> {
  static int get _day => DateTime.now().toUtc().millisecondsSinceEpoch ~/ 86400000;
  SharedPreferences? _p;
  Map<String, int>? _was; // yesterday's count

  /// The three verses offered on [day], the same on every phone.
  static List<Poem> offered(int day) {
    final full = Library.all.where((p) => p.lines.isNotEmpty && p.lines.first.length == 2 && p.flags.isEmpty).toList();
    if (full.length < 3) return full;
    final out = <Poem>[];
    for (var k = 0; out.length < 3 && k < 12; k++) {
      final p = full[(day * 101 + k * 7919) % full.length];
      if (!out.contains(p)) out.add(p);
    }
    return out;
  }

  static String _id(int day, Poem p) => 'v${day}_${p.id}';

  @override
  void initState() {
    super.initState();
    for (final p in offered(_day)) {
      LikeCounts.i.watch(_id(_day, p));
    }
    _load();
  }

  Future<void> _load() async {
    final p = await SharedPreferences.getInstance();
    _p = p;
    // yesterday's result is read once in the day and kept
    final key = 'voteWas:${_day - 1}';
    final kept = p.getString(key);
    if (kept != null) {
      _was = {for (final e in (jsonDecode(kept) as Map).entries) '${e.key}': (e.value as num).toInt()};
    } else {
      final ids = [for (final x in offered(_day - 1)) _id(_day - 1, x)];
      final r = await LikeCounts.i.read(ids);
      if (r != null) {
        _was = r;
        p.setString(key, jsonEncode(r));
        for (final k in p.getKeys().where((k) => k.startsWith('voteWas:') && k != key).toList()) {
          p.remove(k);
        }
      }
    }
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final voted = _p?.getString('voted:$_day');
    final now = offered(_day);
    final before = offered(_day - 1);
    Poem? winner;
    var best = 0;
    for (final x in before) {
      final n = _was?[_id(_day - 1, x)] ?? 0;
      if (n > best) {
        best = n;
        winner = x;
      }
    }
    return Scaffold(
      appBar: AppBar(title: const Text('قصيدة الغد')),
      body: ListenableBuilder(
        listenable: LikeCounts.i,
        builder: (context, _) => ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 140), children: [
          Text('اختيار القرّاء اليوم', style: TextStyle(fontWeight: FontWeight.w800, color: C.ink(context))),
          const SizedBox(height: 8),
          SoftCard(
            onTap: winner == null ? null : () => openPoem(context, winner!),
            child: winner == null
                ? Text(_was == null ? 'يحتاج اتصالاً بالإنترنت ليظهر.' : 'لم يصوّت أحد أمس. صوّت اليوم ليظهر اختيار القرّاء غداً.', style: TextStyle(height: 1.7, color: C.muted(context)))
                : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    VerseLines(winner.firstVerse, size: 22),
                    const SizedBox(height: 6),
                    Text('${winner.poet} · ${Ar.num(best)} صوتاً', style: TextStyle(color: C.accent(context))),
                  ]),
          ),
          const SizedBox(height: 22),
          Text('صوّت لقصيدة الغد', style: TextStyle(fontWeight: FontWeight.w800, color: C.ink(context))),
          Text(votingOpen ? 'صوت واحد في اليوم. الأصوات تُجمع مع الإعجابات كل ثلاث ساعات، فيتأخر ظهور العدد قليلاً.' : 'التصويت موقوف الآن. هذه أبيات مرشّحة تقرؤها.', style: TextStyle(fontSize: 13, height: 1.6, color: C.muted(context))),
          const SizedBox(height: 8),
          for (final x in now)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: SoftCard(
                onTap: () => openPoem(context, x),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  VerseLines(x.firstVerse, size: 21),
                  const SizedBox(height: 6),
                  Row(children: [
                    Expanded(child: Text(x.poet, style: TextStyle(color: C.muted(context)))),
                    if (voted != null) Padding(padding: const EdgeInsetsDirectional.only(end: 8), child: Text('${Ar.num(LikeCounts.i.count(_id(_day, x)) < 0 ? 0 : LikeCounts.i.count(_id(_day, x)))} صوتاً', style: TextStyle(color: C.accent(context)))),
                    voted == _id(_day, x)
                        ? const Icon(Icons.how_to_vote_rounded, color: Color(0xFF2E7D32))
                        : FilledButton.tonal(
                            onPressed: !votingOpen || voted != null || _p == null
                                ? null
                                : () {
                                    LikeCounts.i.add(_id(_day, x), true);
                                    _p!.setString('voted:$_day', _id(_day, x));
                                    setState(() {});
                                    toast(context, 'سُجّل صوتك');
                                  },
                            child: const Text('صوّت'),
                          ),
                  ]),
                ]),
              ),
            ),
        ]),
      ),
    );
  }
}

/// Under «بيت اليوم» on the first page: today's recitation, and the part of the khatma in hand.
class TodayCards extends StatefulWidget {
  const TodayCards({super.key});
  @override
  State<TodayCards> createState() => _TodayCardsState();
}

class _TodayCardsState extends State<TodayCards> {
  @override
  void initState() {
    super.initState();
    Khatma.i.load();
    Recitals.i.load();
  }

  /// A different recording every day, the same for everyone; those with their text come first.
  static Recital? ofDay() {
    final all = Recitals.i.shown;
    if (all.isEmpty) return null;
    final withText = [for (final r in all) if (Recitals.i.times.containsKey(r.id) || Recitals.i.qasaid.any((q) => q.rec.contains(r.id))) r];
    final list = withText.length >= 7 ? withText : all;
    return list[(Khatma.today * 17) % list.length];
  }

  Widget _card(BuildContext context, IconData icon, String head, String title, String sub, VoidCallback onTap) => Expanded(
        child: SoftCard(
          padding: const EdgeInsets.all(14),
          onTap: onTap,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              RoundIcon(icon, size: 38),
              const SizedBox(width: 8),
              Expanded(child: Text(head, style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800, color: C.accent(context)))),
            ]),
            const SizedBox(height: 8),
            Text(title, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontFamily: verseFont, fontSize: 17, height: 1.5, color: C.ink(context))),
            Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: C.muted(context))),
          ]),
        ),
      );

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([Recitals.i, Khatma.i]),
        builder: (context, _) {
          final r = ofDay();
          if (r == null) return const SizedBox.shrink();
          final k = Khatma.i;
          final cur = Recitals.i.shown.where((x) => x.id == k.rid).firstOrNull;
          return Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
            child: IntrinsicHeight(
              child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                _card(context, Icons.play_arrow_rounded, 'إلقاء اليوم', r.title, 'بصوت ${r.reciter}${r.length.isEmpty ? '' : ' · ${r.length}'}', () => push(context, RecitalScreen(recital: r, loop: true))),
                const SizedBox(width: 10),
                cur == null
                    ? _card(context, Icons.flag_outlined, 'ختمة الشعر', 'ابدأ ختمتك', 'قصيدة مسموعة كل أسبوع', () => push(context, const KhatmaScreen()))
                    : _card(context, Icons.flag_outlined, 'ختمتك', cur.title, 'حفظت ${Ar.num(k.done.length)} مقاطع · أكمل اليوم', () => push(context, const KhatmaScreen())),
              ]),
            ),
          );
        },
      );
}

/// Developer: the verses of the coming days, to read ahead and take out what does not suit.
class UpcomingDaysScreen extends StatelessWidget {
  const UpcomingDaysScreen({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('أبيات الأيام القادمة')),
        body: ListenableBuilder(
          listenable: Store.i,
          builder: (context, _) {
            final now = DateTime.now();
            final skip = Store.i.daySkip;
            return ListView.builder(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 140),
              itemCount: 201 + (skip.isEmpty ? 0 : 1),
              itemBuilder: (context, i) {
                if (i == 0) {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Text('بيت اليوم وبيت الذهب لمئتَي يوم قادمة. ما لا يناسب اضغط «أبعده»، فيأخذ يومَه البيتُ الذي بعده عند كل القرّاء، بلا قراءات زائدة.${skip.isEmpty ? '' : '\nأبعدتَ ${Ar.num(skip.length)} بيتاً.'}', style: TextStyle(height: 1.7, color: C.muted(context))),
                  );
                }
                if (i == 201) {
                  return TextButton(onPressed: () => Store.i.setDaySkip({}), child: const Text('أرجِع كل ما أبعدتُه'));
                }
                final day = now.add(Duration(days: i - 1));
                final p = Library.poemOfDay(day);
                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: SoftCard(
                    padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
                    onTap: () => openPoem(context, p),
                    child: Row(children: [
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(i == 1 ? 'اليوم' : (i == 2 ? 'غداً' : 'بعد ${Ar.num(i - 1)} يوماً · ${Ar.num(day.day)}/${Ar.num(day.month)}'), style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: C.accent(context))),
                          VerseLines(p.firstVerse, size: 18),
                          Text(p.poet, style: TextStyle(fontSize: 12.5, color: C.muted(context))),
                        ]),
                      ),
                      TextButton(
                        onPressed: () {
                          Store.i.setDaySkip({...skip, p.id});
                          toast(context, 'أُبعد، وحلّ محله البيت الذي بعده');
                        },
                        child: const Text('أبعده', style: TextStyle(color: Color(0xFFB3261E))),
                      ),
                    ]),
                  ),
                );
              },
            );
          },
        ),
      );
}
