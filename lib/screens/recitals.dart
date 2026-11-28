import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:youtube_player_iframe/youtube_player_iframe.dart';

import '../data.dart';
import '../services/cloud.dart';
import '../ui.dart';
import 'lists.dart';

/// One recorded recitation of a poem (played from its own YouTube video).
class Recital {
  final String id, title, poet, by;
  final int seconds;
  const Recital(this.id, this.title, this.poet, this.by, this.seconds);

  String get reciter => by == 'n' ? 'أسامة النهاري' : 'أسامة الواعظ';
  String get length => seconds <= 0 ? '' : '${Ar.num(seconds ~/ 60)}:${Ar.num(seconds % 60).padLeft(2, '٠')}';
}

/// «القرّاء»: the recordings of the reciters, what the developer took out of them, and the
/// moment each hemistich starts (set by hand by the developer or a «توقيت» supervisor).
/// The list ships with the app; the removals and the timings live in one record for every reader.
class Recitals extends ChangeNotifier {
  Recitals._();
  static final i = Recitals._();

  List<Recital> all = [];
  Set<String> hidden = {};

  /// Video → the start of each hemistich in milliseconds, in the poem's order.
  Map<String, List<int>> times = {};

  bool _loaded = false;
  int _cloudAt = 0;
  Map<String, (Poem, int)>? _byOpening;

  static DocumentReference<Map<String, dynamic>> get _doc => FirebaseFirestore.instance.collection('config').doc('recitals');

  static bool get canTime => Cloud.i.can('توقيت');

  List<Recital> get shown => [for (final r in all) if (!hidden.contains(r.id)) r];

  Future<void> load() async {
    if (!_loaded) {
      _loaded = true;
      try {
        final j = jsonDecode(await rootBundle.loadString('assets/data/recitals.json')) as List;
        all = [for (final x in j) Recital('${x['id']}', '${x['t']}', '${x['p'] ?? ''}', '${x['by']}', (x['d'] ?? 0) as int)];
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
        (await SharedPreferences.getInstance()).setString('recitals', jsonEncode({'hidden': hidden.toList(), 'times': {for (final e in times.entries) e.key: e.value.join(',')}}));
        notifyListeners();
      }
    } catch (_) {}
  }

  void _read(Map<String, dynamic> j) {
    hidden = {for (final x in j['hidden'] as List? ?? const []) '$x'};
    times = {
      for (final e in (j['times'] as Map? ?? const {}).entries)
        '${e.key}': [for (final t in '${e.value}'.split(',')) if (int.tryParse(t) != null) int.parse(t)],
    };
  }

  /// Developer: takes a recording out of the list for every reader, or brings it back.
  Future<bool> setHidden(String id, bool on) async {
    on ? hidden.add(id) : hidden.remove(id);
    notifyListeners();
    try {
      await _doc.set({'hidden': on ? FieldValue.arrayUnion([id]) : FieldValue.arrayRemove([id])}, SetOptions(merge: true));
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Saves the hemistich timings of one recording for every reader.
  Future<bool> saveTimes(String id, List<int> t) async {
    times[id] = [...t];
    notifyListeners();
    try {
      await _doc.set({'times': {id: t.join(',')}}, SetOptions(merge: true));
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
  const RecitersScreen({super.key});
  @override
  State<RecitersScreen> createState() => _RecitersScreenState();
}

class _RecitersScreenState extends State<RecitersScreen> {
  String q = '';
  String by = '';
  bool removed = false;

  @override
  void initState() {
    super.initState();
    Recitals.i.load();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Recitals.i,
        builder: (context, _) {
          final r = Recitals.i;
          final dev = Cloud.i.isDev;
          final k = Ar.norm(q.trim());
          final list = [
            for (final x in (removed ? r.all.where((x) => r.hidden.contains(x.id)) : r.shown))
              if ((by.isEmpty || x.by == by) && (k.isEmpty || Ar.norm(x.title).contains(k) || Ar.norm(x.poet).contains(k))) x
          ];
          return Scaffold(
            appBar: AppBar(title: const Text('القرّاء')),
            body: Column(children: [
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
                  for (final (v, t) in const [('', 'الكل'), ('n', 'أسامة النهاري'), ('w', 'أسامة الواعظ')])
                    Padding(
                      padding: const EdgeInsetsDirectional.only(end: 8),
                      child: ChoiceChip(label: Text(t), selected: by == v && !removed, onSelected: (_) => setState(() {
                            by = v;
                            removed = false;
                          })),
                    ),
                  if (dev && r.hidden.isNotEmpty)
                    ChoiceChip(label: Text('المحذوفة (${Ar.num(r.hidden.length)})'), selected: removed, onSelected: (_) => setState(() => removed = !removed)),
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
                        ? const EmptyNote(Icons.graphic_eq_rounded, 'لا تسجيل بهذا البحث.')
                        : ListView.builder(
                            padding: const EdgeInsets.fromLTRB(16, 4, 16, 140),
                            itemCount: list.length,
                            itemBuilder: (context, i) {
                              final x = list[i];
                              return Padding(
                                padding: const EdgeInsets.only(bottom: 8),
                                child: SoftCard(
                                  onTap: () => push(context, RecitalScreen(recital: x)),
                                  padding: const EdgeInsets.all(12),
                                  child: Row(children: [
                                    const RoundIcon(Icons.play_arrow_rounded, size: 44),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                        Text(x.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontFamily: verseFont, fontSize: 19, height: 1.5, color: C.ink(context))),
                                        Text(
                                          [if (x.poet.isNotEmpty) x.poet, 'إلقاء ${x.reciter}', if (x.length.isNotEmpty) x.length].join(' · '),
                                          style: TextStyle(fontSize: 13, color: C.muted(context)),
                                        ),
                                      ]),
                                    ),
                                    if (r.times.containsKey(x.id)) Padding(padding: const EdgeInsetsDirectional.only(start: 4), child: Icon(Icons.timer_outlined, size: 18, color: C.accent(context))),
                                    if (dev)
                                      IconButton(
                                        tooltip: removed ? 'أعده' : 'احذفه من القائمة',
                                        onPressed: () async {
                                          final ok = await r.setHidden(x.id, !removed);
                                          if (context.mounted) toast(context, !ok ? 'تغيّر عندك فقط: تحقّق من الإنترنت' : (removed ? 'أُعيد' : 'حُذف عند الجميع'));
                                        },
                                        icon: Icon(removed ? Icons.restore_rounded : Icons.delete_outline_rounded),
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
  const RecitalScreen({super.key, required this.recital});
  @override
  State<RecitalScreen> createState() => _RecitalScreenState();
}

class _RecitalScreenState extends State<RecitalScreen> {
  late final YoutubePlayerController _c = YoutubePlayerController.fromVideoId(
    videoId: widget.recital.id,
    params: const YoutubePlayerParams(showFullscreenButton: false),
  );
  Timer? _tick;
  int _ms = 0;

  // The hemistichs of the poem in order, from the line the recording opens with.
  late final (Poem, int)? _hit = Recitals.i.poemOf(widget.recital);
  late final List<String> _parts = [
    if (_hit != null)
      for (final l in _hit!.$1.lines.skip(_hit!.$2))
        for (final h in l)
          if (h.trim().isNotEmpty) h
  ];

  // timing by hand
  bool _editing = false;
  List<int> _t = [];

  List<int> get _times => _editing ? _t : (Recitals.i.times[widget.recital.id] ?? const []);

  @override
  void initState() {
    super.initState();
    Recitals.i.load();
    _tick = Timer.periodic(const Duration(milliseconds: 200), (_) async {
      try {
        final s = await _c.currentTime;
        final ms = (s * 1000).round();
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

  String _clock(int ms) => '${ms ~/ 60000}:${((ms % 60000) / 1000).toStringAsFixed(2).padLeft(5, '0')}';

  @override
  Widget build(BuildContext context) {
    final r = widget.recital;
    final now = _now;
    final timed = _times.isNotEmpty;
    return Scaffold(
      appBar: AppBar(title: Text(r.title, maxLines: 1, overflow: TextOverflow.ellipsis)),
      body: Column(children: [
        YoutubePlayer(controller: _c, aspectRatio: 16 / 9),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
          child: Row(children: [
            Expanded(
              child: Text([if (r.poet.isNotEmpty) r.poet, 'إلقاء ${r.reciter}'].join(' · '), style: TextStyle(fontWeight: FontWeight.w700, color: C.accent(context))),
            ),
            if (Recitals.canTime && _parts.isNotEmpty)
              TextButton.icon(
                onPressed: () => setState(() {
                  _editing = !_editing;
                  if (_editing) _t = [...(Recitals.i.times[r.id] ?? const [])];
                }),
                icon: Icon(_editing ? Icons.close_rounded : Icons.timer_outlined, size: 18),
                label: Text(_editing ? 'أغلق التوقيت' : 'وقّت الأشطر'),
              ),
          ]),
        ),
        if (_editing) _timingBar(context),
        Expanded(
          child: _parts.isEmpty
              ? Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text('نص هذه القصيدة ليس في التطبيق بعد. تستمع إليها هنا، ويُضاف نصها لاحقاً.', textAlign: TextAlign.center, style: TextStyle(height: 1.8, color: C.muted(context))),
                )
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 140),
                  itemCount: _parts.length + 1,
                  itemBuilder: (context, i) {
                    if (i == 0) {
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Text(
                          _editing
                              ? 'شغّل التسجيل، واضغط «وقّت هنا» عند أول كل شطر. ثم عدّل بالأزرار الصغيرة واحفظ.'
                              : timed
                                  ? 'اضغط على أي شطر ليبدأ التسجيل منه.'
                                  : 'نص القصيدة كما في التطبيق. قد يقرأ الملقي أبياتاً ليست هنا.',
                          style: TextStyle(fontSize: 13, height: 1.6, color: C.muted(context)),
                        ),
                      );
                    }
                    final n = i - 1;
                    final lit = n == now && timed;
                    final has = n < _times.length;
                    return InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: has ? () => _seek(n) : null,
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        margin: EdgeInsets.only(bottom: n.isOdd ? 12 : 2),
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(color: lit ? C.accent(context).withValues(alpha: 0.14) : Colors.transparent, borderRadius: BorderRadius.circular(12)),
                        child: Row(children: [
                          Expanded(
                            child: Align(
                              alignment: n.isOdd ? AlignmentDirectional.centerEnd : AlignmentDirectional.centerStart,
                              child: Text(_parts[n], style: TextStyle(fontFamily: verseFont, fontSize: 21, height: 1.7, fontWeight: lit ? FontWeight.w700 : FontWeight.w400, color: lit ? C.accent(context) : C.ink(context))),
                            ),
                          ),
                          if (_editing && has) ...[
                            IconButton(visualDensity: VisualDensity.compact, tooltip: 'أبكر بعُشر ثانية', onPressed: () => setState(() => _t[n] = _t[n] < 100 ? 0 : _t[n] - 100), icon: const Icon(Icons.remove_rounded, size: 18)),
                            Text(_clock(_times[n]), textDirection: TextDirection.ltr, style: TextStyle(fontSize: 12, color: C.muted(context))),
                            IconButton(visualDensity: VisualDensity.compact, tooltip: 'أبعد بعُشر ثانية', onPressed: () => setState(() => _t[n] = _t[n] + 100), icon: const Icon(Icons.add_rounded, size: 18)),
                          ],
                        ]),
                      ),
                    );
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
          OutlinedButton(onPressed: _t.isEmpty ? null : () => setState(() => _t.removeLast()), child: const Text('تراجع')),
          OutlinedButton(onPressed: _t.isEmpty ? null : () => setState(() => _t.clear()), child: const Text('امسح الكل')),
          FilledButton.tonal(
            onPressed: () async {
              // each hemistich must start after the one before it
              for (var i = 1; i < _t.length; i++) {
                if (_t[i] < _t[i - 1]) _t[i] = _t[i - 1];
              }
              final ok = await Recitals.i.saveTimes(widget.recital.id, _t);
              if (!context.mounted) return;
              toast(context, ok ? 'حُفظ التوقيت عند الجميع' : 'حُفظ عندك فقط: تحقّق من الإنترنت أو من صلاحيتك');
              if (ok) setState(() => _editing = false);
            },
            child: const Text('احفظ'),
          ),
          Text('الآن ${_clock(_ms)}', textDirection: TextDirection.ltr, style: TextStyle(fontSize: 12.5, color: C.muted(context))),
        ]),
      );
}

/// «استمع» on a poem's page: shown only when one of the reciters recorded it.
class ListenButton extends StatelessWidget {
  final Poem poem;
  const ListenButton({super.key, required this.poem});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Recitals.i,
        builder: (context, _) {
          final l = Recitals.i.forPoem(poem);
          if (l.isEmpty) return const SizedBox.shrink();
          return IconButton(
            tooltip: 'استمع: إلقاء ${l.first.reciter}',
            icon: const Icon(Icons.headphones_rounded),
            onPressed: () {
              if (l.length == 1) return push(context, RecitalScreen(recital: l.first));
              showModalBottomSheet<void>(
                context: context,
                showDragHandle: true,
                builder: (s) => SafeArea(
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    for (final r in l)
                      ListTile(
                        leading: const Icon(Icons.play_arrow_rounded),
                        title: Text('إلقاء ${r.reciter}'),
                        subtitle: Text(r.length),
                        onTap: () {
                          Navigator.pop(s);
                          push(context, RecitalScreen(recital: r));
                        },
                      ),
                  ]),
                ),
              );
            },
          );
        },
      );
}
