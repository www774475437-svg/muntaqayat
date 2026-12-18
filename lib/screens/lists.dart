import 'package:flutter/material.dart';

import '../data.dart';
import '../main.dart';
import '../services/cloud.dart';
import '../ui.dart';
import 'qasaid.dart';
import 'shawahid.dart';
import 'recitals.dart';

void openList(BuildContext context, String title, List<Poem> poems, {String? subtitle}) {
  Navigator.of(context).push(MaterialPageRoute(builder: (_) => PoemListScreen(title: title, poems: poems, subtitle: subtitle)));
}

void openPoet(BuildContext context, String name) {
  Navigator.of(context).push(MaterialPageRoute(builder: (_) => PoetScreen(name: name)));
}

void push(BuildContext context, Widget page) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));

class PoemListScreen extends StatelessWidget {
  final String title;
  final String? subtitle;
  final List<Poem> poems;
  const PoemListScreen({super.key, required this.title, required this.poems, this.subtitle});
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: poems.isEmpty
          ? const EmptyNote(Icons.menu_book_outlined, 'لا يوجد شيء هنا بعد.')
          : ListView(padding: pagePad(context, const EdgeInsets.only(bottom: 40)), children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 14),
                child: Text(subtitle ?? Ar.selections(poems.length), style: TextStyle(fontSize: 15, color: C.muted(context))),
              ),
              TwoColumns(poems: poems, onTap: (p) => openPoem(context, p)),
            ]),
    );
  }
}

class PoetScreen extends StatefulWidget {
  final String name;
  const PoetScreen({super.key, required this.name});
  @override
  State<PoetScreen> createState() => _PoetScreenState();
}

class _PoetScreenState extends State<PoetScreen> {
  late String _name = widget.name;
  String get name => _name;

  /// 0 = everything mixed, 1 = his poems, 2 = what the scholars cited of him; and how many show so far.
  int tab = 0, limit = 40;

  /// The developer or a supervisor corrects the poet's name, era, year of death and a word about him;
  /// it changes on every page where he appears, for every reader.
  Future<void> _editInfo(BuildContext context, Poet? poet) async {
    final n = TextEditingController(text: name);
    final era = TextEditingController(text: poet?.era ?? '');
    final death = TextEditingController(text: poet?.death ?? '');
    final bio = TextEditingController(text: poet?.bio ?? '');
    final edited = Store.i.edits.containsKey('pi:${Library.origNameOf(name)}');
    final r = await showGlassSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (c) => Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, MediaQuery.viewInsetsOf(c).bottom + 24),
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('معلومات الشاعر', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: C.ink(c))),
            const SizedBox(height: 4),
            Text('ما تغيّره هنا يتغيّر في صفحته وتحت أبياته وفي العصور والبحث والخريطة عند كل القرّاء. والاسم الجديد ينقل إليه كل قطعه.', style: TextStyle(fontSize: 13.5, height: 1.6, color: C.muted(c))),
            const SizedBox(height: 12),
            TextField(controller: n, decoration: const InputDecoration(labelText: 'اسم الشاعر')),
            const SizedBox(height: 8),
            TextField(controller: era, decoration: const InputDecoration(labelText: 'العصر')),
            Wrap(spacing: 6, children: [
              for (final e in Library.eras) ActionChip(visualDensity: VisualDensity.compact, label: Text(e), onPressed: () => era.text = e),
            ]),
            const SizedBox(height: 8),
            TextField(controller: death, decoration: const InputDecoration(labelText: 'الوفاة', hintText: 'مثلاً: ٣٥٧هـ، أو نحو ١٠ ق هـ')),
            const SizedBox(height: 8),
            TextField(controller: bio, minLines: 2, maxLines: 6, decoration: const InputDecoration(labelText: 'نبذة عنه')),
            const SizedBox(height: 16),
            FilledButton(onPressed: () => Navigator.pop(c, 'save'), child: const Text('احفظ للجميع')),
            if (edited) TextButton(onPressed: () => Navigator.pop(c, 'undo'), child: const Text('أرجِع ما كان في التطبيق')),
          ]),
        ),
      ),
    );
    if (r == null) return;
    final orig = Library.origNameOf(name);
    final ok = r == 'undo'
        ? await Cloud.i.setPoetInfo(name)
        : await Cloud.i.setPoetInfo(name, name: n.text, era: era.text, death: death.text, bio: bio.text);
    if (!context.mounted) return;
    toast(context, ok ? 'حُفظ، ويراه القرّاء' : 'تعذّر الحفظ. تحقّق من الإنترنت.');
    if (ok) setState(() => _name = r == 'undo' ? orig : (n.text.trim().isEmpty ? name : n.text.trim()));
  }

  /// 0: the best-known first, then as in the book; 1: shortest; 2: longest; 3: by the rhyme letter.
  int order = 0;
  static const _orders = [(0, 'الأشهر أولاً'), (1, 'الأقصر أولاً'), (2, 'الأطول أولاً'), (3, 'بالقافية')];

  /// The purpose (a chapter of the book, or the diwan) chosen in the chips; empty for all.
  String purpose = '';
  bool bioOpen = false;
  @override
  void initState() {
    super.initState();
    Recitals.i.load();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: Listenable.merge([Store.i, Recitals.i]), builder: (context, _) => _build(context));

  Widget _build(BuildContext context) {
    final poet = Library.poetByName[name];
    final poems = Library.ofPoet(name);
    {
      // stable: the best-known lead, the rest keep the book's order
      final f = [for (final p in poems) if (p.famous) p], r = [for (final p in poems) if (!p.famous) p];
      poems
        ..clear()
        ..addAll(f)
        ..addAll(r);
    }
    // What was shown of him from the citations and the books of verse counts with the book's selections.
    final shown = name == 'بلا نسبة' ? const <Shahid>[] : Library.shawahid.where((x) => x.poet == name && !x.own && x.shown).toList();
    final verses = poems.fold<int>(0, (s, p) => s + p.verseCount) + shown.fold<int>(0, (s, x) => s + x.lines.length);
    final follows = Store.i.follows(name);
    // his poems (the book's selections and his diwans), the verses marked best known («الاقتباسات»),
    // and what the scholars cited of his verse («الشواهد»)
    final mine = name == 'بلا نسبة' ? const <Poem>[] : [for (final p in Library.shownPieces) if (p.poet == name) p];
    bool isCited(Poem p) => !(Library.shahidOf(p.shahidId)?.fromBook ?? true);
    final qasaid = [...poems, for (final p in mine) if (!isCited(p)) p];
    final cited = [for (final p in mine) if (isCited(p)) p];
    // (the piece, the verse when it is one verse quoted, the kind: 0 poem, 1 quote, 2 cited)
    final qi = [for (final p in qasaid) (p, 0, 0)];
    final ui = [
      for (final p in qasaid)
        for (var v = 1; v <= p.lines.length; v++)
          if (Store.i.famous.contains('p:${p.id}:$v') && !p.gone(v)) (p, v, 1)
    ];
    final ci = [for (final p in cited) (p, 0, 2)];
    // «الكل» mixes them: a quote or a cited verse after every few poems, so no kind is buried
    final mixed = <(Poem, int, int)>[];
    final extra = [...ui, ...ci];
    for (var i = 0, c = 0; i < qi.length || c < extra.length;) {
      for (var k = 0; k < 3 && i < qi.length; k++) {
        mixed.add(qi[i++]);
      }
      if (c < extra.length) mixed.add(extra[c++]);
    }
    final kinds = [qi, ui, ci].where((x) => x.isNotEmpty).length;
    final tabs = [
      (0, 'الكل', mixed.length),
      if (kinds > 1 && qi.isNotEmpty) (1, 'القصائد', qi.length),
      if (kinds > 1 && ui.isNotEmpty) (2, 'الاقتباسات', ui.length),
      if (kinds > 1 && ci.isNotEmpty) (3, 'الشواهد', ci.length),
    ];
    final now = tabs.any((t) => t.$1 == tab) ? tab : 0;
    final inTab = now == 1 ? qi : (now == 2 ? ui : (now == 3 ? ci : mixed));
    // the purposes found in this tab, the most used first
    final counts = <String, int>{};
    for (final it in inTab) {
      final g = _purposeOf(it.$1);
      if (g.isNotEmpty && it.$3 != 2) counts[g] = (counts[g] ?? 0) + 1;
    }
    final short = inTab.where((it) => it.$2 == 0 && it.$1.verseCount <= 4).length;
    final chips = [
      for (final e in (counts.entries.toList()..sort((a, b) => b.value.compareTo(a.value))).take(14)) e.key,
      if (short > 0 && short < inTab.length) _short,
    ];
    final pick = chips.contains(purpose) ? purpose : '';
    final list = [
      for (final it in inTab)
        if (pick.isEmpty || (pick == _short ? it.$2 == 0 && it.$1.verseCount <= 4 : it.$3 != 2 && _purposeOf(it.$1) == pick)) it
    ];
    if (order == 1) list.sort((a, b) => a.$1.verseCount.compareTo(b.$1.verseCount));
    if (order == 2) list.sort((a, b) => b.$1.verseCount.compareTo(a.$1.verseCount));
    if (order == 3) list.sort((a, b) => a.$1.rhyme.compareTo(b.$1.rhyme));
    final part = list.take(limit).toList();
    return Scaffold(
      appBar: AppBar(actions: [
        IconButton(tooltip: 'قصائده بطاقات', onPressed: () => push(context, QasaidScreen(poet: name)), icon: const Icon(Icons.view_quilt_outlined)),
        if (name != 'بلا نسبة' && Cloud.i.canPoetInfo)
          IconButton(tooltip: 'عدّل معلومات الشاعر', onPressed: () => _editInfo(context, poet), icon: const Icon(Icons.edit_note_rounded)),
      ]),
      body: ListView(padding: pagePad(context, const EdgeInsets.only(bottom: 40)), children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Row(children: [
            Avatar(poet?.initial ?? '؟', size: 76),
            const SizedBox(width: 16),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(name, style: TextStyle(fontSize: 23, fontWeight: FontWeight.w700, color: C.ink(context))),
                const SizedBox(height: 6),
                Text([
                  if ((poet?.era ?? '').isNotEmpty) 'العصر: ${poet!.era}',
                  if ((poet?.death ?? '').isNotEmpty) 'الوفاة: ${poet!.death}',
                ].join(' · '), style: TextStyle(fontSize: 15, color: C.muted(context))),
              ]),
            ),
          ]),
        ),
        if (Cloud.i.canReview) _reviewBar(context),
        const SizedBox(height: 18),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(children: [
            _stat(context, Ar.num(qasaid.length), 'قصيدة'),
            const SizedBox(width: 10),
            _stat(context, Ar.num(ui.length + ci.length), 'اقتباس وشاهد'),
            const SizedBox(width: 10),
            _stat(context, Ar.num(verses), 'بيتاً'),
          ]),
        ),
        if ((poet?.bio ?? '').isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
            // two lines of his life, and the rest on «اقرأ المزيد», so his verse is near the top
            child: bioOpen
                ? SelectableText(poet!.bio, style: TextStyle(fontSize: 16.5, height: 1.9, color: C.ink(context)))
                : InkWell(
                    onTap: () => setState(() => bioOpen = true),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(poet!.bio, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 16.5, height: 1.9, color: C.ink(context))),
                      if (poet.bio.length > 90) Text('اقرأ المزيد', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: C.accent(context))),
                    ]),
                  ),
          ),
        if ((poet?.sources ?? const []).isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Container(
              decoration: BoxDecoration(color: C.card(context), borderRadius: BorderRadius.circular(18), border: Border.all(color: C.line(context))),
              clipBehavior: Clip.antiAlias,
              child: Theme(
                data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
                child: ExpansionTile(
                  title: Text('المصادر', style: TextStyle(fontSize: 15.5, color: C.muted(context))),
                  childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                  expandedCrossAxisAlignment: CrossAxisAlignment.start,
                  expandedAlignment: AlignmentDirectional.centerStart,
                  children: [
                    for (final src in poet!.sources)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: Text(src, style: TextStyle(fontSize: 14.5, height: 1.6, color: C.muted(context))),
                      ),
                  ],
                ),
              ),
            ),
          ),
        if (Recitals.i.ofPoet(name).isNotEmpty) ...[
          const SectionTitle('قصائده بصوت القرّاء'),
          for (final r in Recitals.i.ofPoet(name))
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: SoftCard(
                padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
                onTap: () => push(context, RecitalScreen(recital: r)),
                child: Row(children: [
                  Icon(Icons.graphic_eq_rounded, color: C.accent(context)),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(r.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontFamily: verseFont, fontSize: 18, height: 1.6, color: C.ink(context))),
                      Text(['إلقاء ${r.reciter}', if (r.length.isNotEmpty) r.length].join(' · '), style: TextStyle(fontSize: 13, color: C.muted(context))),
                    ]),
                  ),
                  Icon(Icons.play_circle_outline_rounded, color: C.muted(context)),
                ]),
              ),
            ),
        ],
        if (name != 'بلا نسبة')
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
            child: Row(children: [
              Expanded(
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: follows ? C.soft(context) : C.accent(context),
                    foregroundColor: follows ? C.ink(context) : Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                  onPressed: () => Store.i.toggleFollow(name),
                  icon: Icon(follows ? Icons.check_rounded : Icons.person_add_alt_rounded),
                  label: Text(follows ? 'في «شعراؤك»' : 'أضِف إلى «شعراؤك»', style: const TextStyle(fontSize: 16)),
                ),
              ),
              const SizedBox(width: 10),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 14)),
                onPressed: () => showGlassSheet(
                  context: context,
                  showDragHandle: true,
                  builder: (_) => const Padding(
                    padding: EdgeInsets.fromLTRB(24, 0, 24, 40),
                    child: Text(
                      'سيرة الشاعر المفصّلة — مولده ووفاته وبلده ونبذة عنه — تُضاف قريباً بإذن الله.',
                      style: TextStyle(fontSize: 17, height: 1.7),
                    ),
                  ),
                ),
                icon: const Icon(Icons.badge_outlined),
                label: const Text('السيرة', style: TextStyle(fontSize: 16)),
              ),
            ]),
          ),
        // Everything of his in one place: the whole, his poems, the quoted verses, what the scholars cited.
        const SizedBox(height: 18),
        if (tabs.length > 1)
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 16),
            decoration: BoxDecoration(border: Border(bottom: BorderSide(color: C.line(context), width: 1.5))),
            child: Row(children: [
              for (final (i, t, n) in tabs)
                Expanded(
                  child: InkWell(
                    onTap: () => setState(() {
                      tab = i;
                      limit = 40;
                    }),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 11),
                      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: now == i ? C.accent(context) : Colors.transparent, width: 2.5))),
                      child: Column(children: [
                        Text(t, maxLines: 1, style: TextStyle(fontSize: 16, fontWeight: now == i ? FontWeight.w800 : FontWeight.w500, color: now == i ? C.accent(context) : C.muted(context))),
                        Text(Ar.num(n), style: TextStyle(fontSize: 12, color: C.muted(context))),
                      ]),
                    ),
                  ),
                ),
            ]),
          )
        else
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Text(ci.isNotEmpty && qi.isEmpty ? 'مما استشهد به العلماء من شعره' : 'شعره', style: TextStyle(fontSize: 21, fontWeight: FontWeight.w700, color: C.ink(context))),
          ),
        if (chips.length > 1)
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Row(children: [
              for (final g in ['', ...chips])
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 8),
                  child: ChoiceChip(
                    label: Text(g.isEmpty ? 'الكل' : g),
                    selected: pick == g,
                    onSelected: (_) => setState(() {
                      purpose = g;
                      limit = 40;
                    }),
                  ),
                ),
            ]),
          ),
        if (inTab.length > 2)
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
              child: PopupMenuButton<int>(
                initialValue: order,
                onSelected: (v) => setState(() => order = v),
                itemBuilder: (_) => [for (final (i, t) in _orders) PopupMenuItem(value: i, child: Text(t))],
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                  decoration: BoxDecoration(borderRadius: BorderRadius.circular(10), border: Border.all(color: C.line(context))),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Text(_orders[order].$2, style: TextStyle(fontSize: 14.5, color: C.ink(context))),
                    const SizedBox(width: 4),
                    Icon(Icons.expand_more_rounded, size: 20, color: C.muted(context)),
                  ]),
                ),
              ),
            ),
          ),
        if (list.isEmpty)
          const Padding(padding: EdgeInsets.all(30), child: EmptyNote(Icons.inbox_outlined, 'لا شيء هنا بعد.'))
        else
          for (final it in part) _row(context, it.$1, it.$2, it.$3),
        if (list.length > limit)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
            child: OutlinedButton.icon(
              onPressed: () => setState(() => limit += 60),
              icon: const Icon(Icons.expand_more_rounded),
              label: Text('اعرض المزيد (بقي ${Ar.num(list.length - limit)})'),
            ),
          ),
      ]),
    );
  }

  static const _short = 'قصيرة';

  /// What a piece is about: its chapter in the book, or the diwan it stands in.
  static String _purposeOf(Poem p) => p.fromShahid ? (Library.shahidOf(p.shahidId)?.diwan ?? '') : p.chapterName;

  /// A line without its marks, for a title.
  static String _plain(String s) => s.replaceAll(RegExp('[\u064B-\u0652\u0670\u0640]'), '');

  /// One row of the poet's page: the title, the first verse under it, then a small line
  /// (purpose, rhyme, how many verses). A quoted verse stands alone, larger. A tap opens the whole poem.
  Widget _row(BuildContext context, Poem p, int v, int kind) {
    final verse = v > 0 ? p.lines[v - 1] : p.firstVerse;
    final g = _purposeOf(p);
    final meta = [
      if (kind == 1) 'اقتباس',
      if (kind == 2) p.chapterName else if (g.isNotEmpty) g,
      if (p.rhyme.isNotEmpty) 'قافية ${p.rhyme}',
      if (kind != 1) Ar.verses(p.verseCount),
    ].join(' · ');
    return InkWell(
      onTap: () => openPoem(context, p),
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 20),
        padding: const EdgeInsets.symmetric(vertical: 16),
        decoration: BoxDecoration(border: Border(bottom: BorderSide(color: C.line(context)))),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (kind != 1)
            Row(children: [
              Flexible(
                child: Text(p.title.isNotEmpty ? p.title : _plain(verse.first),
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontFamily: verseFont, fontSize: 22, fontWeight: FontWeight.w700, height: 1.5, color: C.ink(context))),
              ),
              if (p.famous)
                const Padding(
                  padding: EdgeInsetsDirectional.only(start: 6),
                  child: Icon(Icons.military_tech_rounded, size: 18, color: Color(0xFFB8860B)),
                ),
            ])
          else
            Icon(Icons.format_quote_rounded, size: 22, color: C.accent(context)),
          for (final (i, h) in verse.indexed)
            Padding(
              padding: EdgeInsetsDirectional.only(start: i == 1 && kind == 1 ? 26 : 0),
              child: Text(Store.i.show(h),
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontFamily: verseFont, fontSize: kind == 1 ? 21 : 17.5, height: 1.75, color: kind == 1 ? C.ink(context) : C.muted(context))),
            ),
          const SizedBox(height: 6),
          Text(meta, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w500, color: C.accent(context))),
        ]),
      ),
    );
  }

  static const _doubts = ['بذاءة', 'عُري أو غزل فاحش', 'كفر أو مخالفة للعقيدة', 'هجاء وسبّ', 'نسبته غير ثابتة', 'خطأ في النص', 'مخالفة لسياستنا'];

  /// Seen by the developer and whoever he gave «مراجعة القصائد»: the poet's pieces sorted by review.
  /// A reader sees every piece as an ordinary one.
  Widget _reviewBar(BuildContext context) {
    final mine = ReviewListScreen.piecesOf(name);
    bool gone(Poem p) => ReviewListScreen.isHidden(p);
    final groups = <String, List<Poem>>{
      'غير مراجَع': [for (final p in mine) if (!gone(p) && Store.i.reviewOf(p).isEmpty) p],
      'موثوق': [for (final p in mine) if (!gone(p) && Store.i.reviewOf(p) == 'ok') p],
      'مشكوك فيه': [for (final p in mine) if (!gone(p) && Store.i.reviewOf(p).startsWith('doubt')) p],
      'المخفي': [for (final p in mine) if (gone(p)) p],
    };
    const colors = {'غير مراجَع': Color(0xFFB7791F), 'موثوق': Color(0xFF2F6B4F), 'مشكوك فيه': Color(0xFFB3261E), 'المخفي': Color(0xFF6B6B6B)};
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: C.card(context), borderRadius: BorderRadius.circular(20), border: Border.all(color: C.line(context))),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(Icons.fact_check_outlined, size: 19, color: C.accent(context)),
            const SizedBox(width: 6),
            Expanded(child: Text('المراجعة (لا يراها القرّاء)', style: TextStyle(fontWeight: FontWeight.w800, color: C.ink(context)))),
          ]),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final g in groups.entries)
              ActionChip(
                backgroundColor: colors[g.key]!.withValues(alpha: 0.10),
                side: BorderSide(color: colors[g.key]!.withValues(alpha: 0.45)),
                label: Text('${g.key} ${Ar.num(g.value.length)}', style: TextStyle(fontWeight: FontWeight.w700, color: colors[g.key])),
                onPressed: g.value.isEmpty ? null : () => push(context, ReviewListScreen(poet: name, title: g.key)),
              ),
          ]),
        ]),
      ),
    );
  }

  Widget _stat(BuildContext context, String n, String label) => Expanded(
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 14),
          decoration: BoxDecoration(color: C.card(context), borderRadius: BorderRadius.circular(20), border: Border.all(color: C.line(context))),
          child: Column(children: [
            Text(n, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: C.accent(context))),
            Text(label, style: TextStyle(fontSize: 13.5, color: C.muted(context))),
          ]),
        ),
      );
}

/// A simple list of tappable rows with a count on the left.
class CountList extends StatelessWidget {
  final String title;
  final String? intro;
  final List<(String, int, VoidCallback)> rows;
  final bool searchable;
  const CountList({super.key, required this.title, required this.rows, this.intro, this.searchable = false});
  @override
  Widget build(BuildContext context) => _CountListBody(title: title, rows: rows, intro: intro, searchable: searchable);
}

class _CountListBody extends StatefulWidget {
  final String title;
  final String? intro;
  final List<(String, int, VoidCallback)> rows;
  final bool searchable;
  const _CountListBody({required this.title, required this.rows, this.intro, required this.searchable});
  @override
  State<_CountListBody> createState() => _CountListBodyState();
}

class _CountListBodyState extends State<_CountListBody> {
  String q = '';
  @override
  Widget build(BuildContext context) {
    final rows = q.isEmpty ? widget.rows : widget.rows.where((r) => Ar.norm(r.$1).contains(Ar.norm(q))).toList();
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: ListView(padding: pagePad(context, const EdgeInsets.fromLTRB(16, 0, 16, 40)), children: [
        if (widget.intro != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 0, 4, 14),
            child: Text(widget.intro!, style: TextStyle(fontSize: 15, color: C.muted(context), height: 1.6)),
          ),
        if (widget.searchable)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: TextField(
              onChanged: (v) => setState(() => q = v),
              decoration: InputDecoration(
                hintText: 'ابحث في القائمة',
                prefixIcon: const Icon(Icons.search_rounded),
                filled: true,
                fillColor: C.card(context),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(18), borderSide: BorderSide(color: C.line(context))),
                enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(18), borderSide: BorderSide(color: C.line(context))),
              ),
            ),
          ),
        Container(
          decoration: BoxDecoration(color: C.card(context), borderRadius: BorderRadius.circular(24), border: Border.all(color: C.line(context))),
          child: Column(children: [
            for (var i = 0; i < rows.length; i++) ...[
              if (i > 0) Divider(height: 1, indent: 18, endIndent: 18, color: C.line(context)),
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 2),
                title: Text(rows[i].$1, style: TextStyle(fontSize: 17, color: C.ink(context))),
                trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                  Text(Ar.num(rows[i].$2), style: TextStyle(fontSize: 15, color: C.muted(context))),
                  Icon(Icons.chevron_left_rounded, color: C.muted(context)),
                ]),
                onTap: rows[i].$3,
              ),
            ],
          ]),
        ),
      ]),
    );
  }
}

Widget erasScreen(BuildContext context) {
  final counts = <String, int>{};
  for (final p in Library.wide) {
    if (p.era.isNotEmpty) counts[p.era] = (counts[p.era] ?? 0) + 1;
  }
  final rows = [
    for (final e in Library.eras)
      if ((counts[e] ?? 0) > 0) (e == 'صدر الإسلام' ? 'عصر صدر الإسلام' : 'العصر ال${e == 'حديث' ? 'حديث' : e}', counts[e]!, () => openList(context, 'العصر: $e', Library.ofEra(e))),
  ];
  final unknown = Library.noEra;
  if (unknown.isNotEmpty) rows.add(('لا يُعرف عصره', unknown.length, () => openList(context, 'لا يُعرف عصره', Library.noEra)));
  return CountList(title: 'العصور', intro: 'من العصر الجاهلي إلى العصر الحديث، مرتّبة على التاريخ.', rows: rows);
}

Widget poetsScreen(BuildContext context) {
  final rows = [
    for (final p in Library.namedPoets) (p.name, Library.countOf(p), () => openPoet(context, p.name)),
  ]..sort((a, b) => b.$2.compareTo(a.$2));
  final un = Library.poetByName['بلا نسبة'];
  if (un != null) rows.add(('أبيات بلا نسبة', Library.countOf(un), () => openPoet(context, 'بلا نسبة')));
  return CountList(title: 'الشعراء', intro: 'مرتّبون على عدد مختاراتهم في الكتاب.', rows: rows, searchable: true);
}

Widget rhymesScreen(BuildContext context) {
  final counts = <String, int>{};
  for (final p in Library.wide) {
    if (p.rhyme.isNotEmpty) counts[p.rhyme] = (counts[p.rhyme] ?? 0) + 1;
  }
  const order = 'ءابتثجحخدذرزسشصضطظعغفقكلمنهوي';
  final keys = counts.keys.toList()..sort((a, b) => order.indexOf(a).compareTo(order.indexOf(b)));
  return Scaffold(
    appBar: AppBar(title: const Text('القوافي')),
    body: ListView(padding: pagePad(context, const EdgeInsets.fromLTRB(16, 0, 16, 40)), children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(4, 0, 4, 16),
        child: Text('على حرف الرويّ في آخر البيت (تقريبي).', style: TextStyle(fontSize: 15, color: C.muted(context))),
      ),
      GridView.count(
        crossAxisCount: 4,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
        children: [
          for (final k in keys)
            SoftCard(
              padding: const EdgeInsets.all(6),
              onTap: () => openList(context, 'قافية $k', Library.ofRhyme(k)),
              child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                Text(k, style: TextStyle(fontFamily: verseFont, fontSize: 30, color: C.accent(context), height: 1.3)),
                Text(Ar.num(counts[k]!), style: TextStyle(fontSize: 13, color: C.muted(context))),
              ]),
            ),
        ],
      ),
    ]),
  );
}

class ChaptersScreen extends StatelessWidget {
  final int? section;
  const ChaptersScreen({super.key, this.section});
  @override
  Widget build(BuildContext context) {
    final counts = <int, int>{};
    for (final p in Library.poems) {
      counts[p.chapter] = (counts[p.chapter] ?? 0) + 1;
    }
    return Scaffold(
      appBar: AppBar(title: Text(section == null ? 'الأبواب' : Library.sections[section!])),
      body: ListView(padding: pagePad(context, const EdgeInsets.fromLTRB(16, 0, 16, 40)), children: [
        for (var s = 0; s < Library.sections.length; s++)
          if (section == null || section == s) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(6, 10, 6, 10),
              child: Text(s == 2 ? Library.sections[s] : 'القسم ${s == 0 ? 'الأول' : 'الثاني'}: ${Library.sections[s]}',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: C.accent(context))),
            ),
            Container(
              margin: const EdgeInsets.only(bottom: 16),
              decoration: BoxDecoration(color: C.card(context), borderRadius: BorderRadius.circular(24), border: Border.all(color: C.line(context))),
              child: Column(children: [
                for (final c in Library.chapters.where((c) => c.section == s)) ...[
                  ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 18),
                    title: Text(c.name, style: TextStyle(fontSize: 17, color: C.ink(context))),
                    trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                      Text(Ar.num(counts[c.index] ?? 0), style: TextStyle(fontSize: 15, color: C.muted(context))),
                      Icon(Icons.chevron_left_rounded, color: C.muted(context)),
                    ]),
                    onTap: () => openList(context, c.name, Library.ofChapter(c.index)),
                  ),
                  Divider(height: 1, indent: 18, endIndent: 18, color: C.line(context)),
                ],
              ]),
            ),
          ],
      ]),
    );
  }
}

/// «ديوان العلماء والصحابة»: the names the developer placed in each part. Whatever is shown
/// under such a name (in the book, or shown from «كتب الشعر» and the citations) is reached
/// from here and from the poet's own page alike, with nothing to move by hand.
class DiwanScreen extends StatelessWidget {
  const DiwanScreen({super.key});

  static const parts = [('sahaba', 'الصحابة رضي الله عنهم'), ('ulama', 'العلماء')];

  /// What readers can see under each name.
  static Map<String, int> _counts() {
    final c = <String, int>{};
    for (final p in Library.poems) {
      c[p.poet] = (c[p.poet] ?? 0) + 1;
    }
    for (final x in Library.shawahid) {
      if (!x.shown) continue;
      final n = x.own ? x.scholar : x.poet;
      if (n.isNotEmpty) c[n] = (c[n] ?? 0) + 1;
    }
    return c;
  }

  static void _open(BuildContext context, String name) {
    final asPoet = Library.ofPoet(name).isNotEmpty || Library.shawahid.any((x) => !x.own && x.poet == name && x.shown);
    if (!asPoet && Library.shawahid.any((x) => x.own && x.scholar == name)) {
      openShawahid(context, name, own: true);
    } else {
      openPoet(context, name);
    }
  }

  /// Developer: where this name goes.
  static void choose(BuildContext context, String name) {
    final now = Store.i.diwanOf(name);
    showGlassSheet(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
            child: Text(name, textAlign: TextAlign.center, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: C.ink(context))),
          ),
          for (final (key, title) in parts)
            ListTile(
              leading: Icon(now == key ? Icons.check_circle_rounded : Icons.add_circle_outline_rounded, color: C.accent(context)),
              title: Text(now == key ? 'هو في «$title»' : 'أضفه إلى «$title»'),
              onTap: () {
                Navigator.pop(c);
                if (now == key) return;
                Store.i.setDiwan(name, key);
                toast(context, 'أُضيف إلى «$title»');
              },
            ),
          if (now != null)
            ListTile(
              leading: const Icon(Icons.remove_circle_outline_rounded),
              title: const Text('أخرجه من الديوان'),
              onTap: () {
                Navigator.pop(c);
                Store.i.setDiwan(name, null);
                toast(context, 'أُخرج من الديوان');
              },
            ),
          const SizedBox(height: 12),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Store.i,
        builder: (context, _) {
          final dev = Store.i.developer;
          final counts = _counts();
          final chapterCounts = <int, int>{};
          for (final p in Library.poems) {
            chapterCounts[p.chapter] = (chapterCounts[p.chapter] ?? 0) + 1;
          }
          final chapters = Library.chapters.where((c) => c.section == 2).toList();
          return Scaffold(
            appBar: AppBar(title: const Text('ديوان العلماء والصحابة')),
            body: ListView(padding: pagePad(context, const EdgeInsets.fromLTRB(16, 0, 16, 40)), children: [
              if (dev)
                Padding(
                  padding: const EdgeInsets.only(bottom: 14),
                  child: SoftCard(
                    onTap: () => push(context, const DiwanPickScreen()),
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                    child: Row(children: [
                      Icon(Icons.person_search_rounded, color: C.accent(context)),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('أضف اسماً إلى الديوان', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: C.ink(context))),
                          Text('ابحث عن الاسم ثم اختر: الصحابة أو العلماء (للمطوّر)', style: TextStyle(fontSize: 13.5, color: C.muted(context))),
                        ]),
                      ),
                      Icon(Icons.chevron_left_rounded, color: C.muted(context)),
                    ]),
                  ),
                ),
              for (final (key, title) in parts) ..._part(context, title, Store.i.diwan[key]!, counts, dev),
              if (chapters.isNotEmpty) ...[
                _head(context, 'مختارات الديوان'),
                _box(context, [
                  for (final c in chapters)
                    ListTile(
                      contentPadding: const EdgeInsets.symmetric(horizontal: 18),
                      title: Text(c.name, style: TextStyle(fontSize: 17, color: C.ink(context))),
                      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                        Text(Ar.num(chapterCounts[c.index] ?? 0), style: TextStyle(fontSize: 15, color: C.muted(context))),
                        Icon(Icons.chevron_left_rounded, color: C.muted(context)),
                      ]),
                      onTap: () => openList(context, c.name, Library.ofChapter(c.index)),
                    ),
                ]),
              ],
            ]),
          );
        },
      );

  /// Readers see a name once something of his is shown; the developer sees every name he added.
  List<Widget> _part(BuildContext context, String title, List<String> names, Map<String, int> counts, bool dev) {
    final list = [
      for (final n in names)
        if (dev || (counts[n] ?? 0) > 0) n
    ];
    if (list.isEmpty) return const [];
    return [
      _head(context, title),
      _box(context, [
        for (final n in list)
          ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 18),
            title: Text(n, style: TextStyle(fontSize: 17, color: C.ink(context))),
            subtitle: (counts[n] ?? 0) == 0 ? Text('لم يُظهَر من شعره شيء بعد، فلا يراه القرّاء', style: TextStyle(fontSize: 13, color: C.muted(context))) : null,
            trailing: Row(mainAxisSize: MainAxisSize.min, children: [
              Text(Ar.num(counts[n] ?? 0), style: TextStyle(fontSize: 15, color: C.muted(context))),
              Icon(Icons.chevron_left_rounded, color: C.muted(context)),
            ]),
            onTap: () => _open(context, n),
            onLongPress: dev ? () => choose(context, n) : null,
          ),
      ]),
    ];
  }

  Widget _head(BuildContext context, String title) => Padding(
        padding: const EdgeInsets.fromLTRB(6, 10, 6, 10),
        child: Text(title, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: C.accent(context))),
      );

  Widget _box(BuildContext context, List<Widget> rows) => Container(
        margin: const EdgeInsets.only(bottom: 16),
        decoration: BoxDecoration(color: C.card(context), borderRadius: BorderRadius.circular(24), border: Border.all(color: C.line(context))),
        clipBehavior: Clip.antiAlias,
        child: Column(children: [
          for (var i = 0; i < rows.length; i++) ...[
            if (i > 0) Divider(height: 1, indent: 18, endIndent: 18, color: C.line(context)),
            rows[i],
          ],
        ]),
      );
}

/// Developer: every name the app knows (poets of the book, of «كتب الشعر» and of the
/// citations, and the scholars with verse of their own). A tap puts the name in the diwan.
class DiwanPickScreen extends StatefulWidget {
  const DiwanPickScreen({super.key});
  @override
  State<DiwanPickScreen> createState() => _DiwanPickState();
}

class _DiwanPickState extends State<DiwanPickScreen> {
  String q = '';
  late final List<String> names = () {
    final s = <String>{
      for (final p in Library.poets) p.name,
      for (final x in Library.shawahid)
        if (x.own) x.scholar else if (x.poet.isNotEmpty) x.poet,
    }..remove('بلا نسبة');
    return s.toList()..sort((a, b) => Ar.norm(a).compareTo(Ar.norm(b)));
  }();

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Store.i,
        builder: (context, _) {
          final k = Ar.norm(q);
          final list = k.isEmpty ? names : names.where((n) => Ar.norm(n).contains(k)).toList();
          return Scaffold(
            appBar: AppBar(title: const Text('أضف اسماً إلى الديوان')),
            body: Column(children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                child: TextField(
                  autofocus: true,
                  onChanged: (v) => setState(() => q = v),
                  decoration: InputDecoration(
                    hintText: 'ابحث عن شاعر أو عالم',
                    prefixIcon: const Icon(Icons.search_rounded),
                    filled: true,
                    fillColor: C.card(context),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(18), borderSide: BorderSide(color: C.line(context))),
                    enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(18), borderSide: BorderSide(color: C.line(context))),
                  ),
                ),
              ),
              Expanded(
                child: list.isEmpty
                    ? Center(child: Text('لا يوجد هذا الاسم في التطبيق', style: TextStyle(color: C.muted(context))))
                    : ListView.builder(
                        padding: pagePad(context, const EdgeInsets.only(bottom: 40)),
                        itemCount: list.length,
                        itemBuilder: (context, i) {
                          final part = Store.i.diwanOf(list[i]);
                          return ListTile(
                            contentPadding: const EdgeInsets.symmetric(horizontal: 22),
                            title: Text(list[i], style: TextStyle(fontSize: 17, color: C.ink(context))),
                            trailing: part == null
                                ? Icon(Icons.add_rounded, color: C.muted(context))
                                : Text(part == 'sahaba' ? 'الصحابة' : 'العلماء', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: C.accent(context))),
                            onTap: () => DiwanScreen.choose(context, list[i]),
                          );
                        },
                      ),
              ),
            ]),
          );
        },
      );
}


/// One of a poet's review lists, with the choices beside each piece: trusted, doubtful (with why), not reviewed.
class ReviewListScreen extends StatelessWidget {
  final String poet, title;
  const ReviewListScreen({super.key, required this.poet, required this.title});

  /// Everything of the poet the reviewer sorts: what readers see, and what was put away.
  static List<Poem> piecesOf(String poet) => [
        for (final p in [...Library.all, ...Library.shownPieces]) if (p.poet == poet) p,
        for (final x in Library.shawahid) if (x.pub && x.hidden && x.poet == poet) Poem.ofShahid(x),
      ];

  /// A piece of a whole diwan that the developer put away.
  static bool _away(Poem p) => p.fromShahid && (Library.shahidOf(p.shahidId)?.pub ?? false) && Store.i.shHidden.contains(p.shahidId);
  static bool _whole(Poem p) => p.fromShahid && (Library.shahidOf(p.shahidId)?.pub ?? false);
  static bool isHidden(Poem p) => p.allGone || _away(p);

  bool _in(Poem p) {
    final r = Store.i.reviewOf(p);
    final gone = isHidden(p);
    return switch (title) {
      'المخفي' => gone,
      'موثوق' => !gone && r == 'ok',
      'مشكوك فيه' => !gone && r.startsWith('doubt'),
      _ => !gone && r.isEmpty,
    };
  }

  Future<void> _show(BuildContext context, Poem p, bool on) async {
    final ok = await Cloud.i.setShahid(p.shahidId, on ? 0 : -1);
    if (context.mounted) toast(context, ok ? (on ? 'أُظهرت للقرّاء' : 'أُخفيت عن القرّاء') : 'تعذّر الحفظ. تحقّق من الإنترنت.');
  }

  Future<void> _set(BuildContext context, Poem p, String state) async {
    final ok = await Cloud.i.setReview(p, state);
    if (context.mounted) toast(context, ok ? 'حُفظ' : 'تعذّر الحفظ. تحقّق من الإنترنت.');
  }

  Future<void> _doubt(BuildContext context, Poem p) async {
    final other = TextEditingController();
    final why = await showGlassSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (c) => Padding(
        padding: EdgeInsets.fromLTRB(18, 0, 18, MediaQuery.viewInsetsOf(c).bottom + 20),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('لماذا هي مشكوك فيها؟', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: C.ink(c))),
          const SizedBox(height: 10),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final d in _PoetScreenState._doubts) ActionChip(label: Text(d), onPressed: () => Navigator.pop(c, d)),
          ]),
          const SizedBox(height: 10),
          Row(children: [
            Expanded(child: TextField(controller: other, decoration: const InputDecoration(hintText: 'سبب آخر تكتبه'))),
            IconButton.filled(onPressed: () => Navigator.pop(c, other.text.trim()), icon: const Icon(Icons.check_rounded)),
          ]),
        ]),
      ),
    );
    if (why != null && why.isNotEmpty && context.mounted) await _set(context, p, 'doubt|$why');
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Store.i,
        builder: (context, _) {
          final list = [for (final p in piecesOf(poet)) if (_in(p)) p];
          return Scaffold(
            appBar: AppBar(title: Text('$title · ${Ar.num(list.length)}')),
            body: list.isEmpty
                ? const EmptyNote(Icons.inbox_outlined, 'لا شيء في هذه القائمة.')
                : ListView(padding: pagePad(context, const EdgeInsets.fromLTRB(16, 0, 16, 140)), children: [
                    for (final p in list)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: SoftCard(
                          padding: const EdgeInsets.fromLTRB(14, 10, 14, 8),
                          onTap: () => openPoem(context, p),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            if (p.title.isNotEmpty) Text(p.title, style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800, color: C.accent(context))),
                            VerseLines(p.firstVerse, size: 18),
                            Text('${Ar.verses(p.lines.length)}${p.chapterName.isEmpty ? '' : ' · ${p.chapterName}'}', style: TextStyle(fontSize: 12.5, color: C.muted(context))),
                            if (Store.i.reviewOf(p).startsWith('doubt|'))
                              Text('السبب: ${Store.i.reviewOf(p).substring(6)}', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Color(0xFFB3261E))),
                            const SizedBox(height: 4),
                            Wrap(spacing: 6, children: [
                              if (title != 'موثوق') TextButton.icon(onPressed: () => _set(context, p, 'ok'), icon: const Icon(Icons.verified_outlined, size: 18), label: const Text('موثوق'), style: TextButton.styleFrom(foregroundColor: const Color(0xFF2F6B4F))),
                              if (title != 'مشكوك فيه') TextButton.icon(onPressed: () => _doubt(context, p), icon: const Icon(Icons.report_gmailerrorred_rounded, size: 18), label: const Text('مشكوك فيه'), style: TextButton.styleFrom(foregroundColor: const Color(0xFFB3261E))),
                              if (title == 'موثوق' || title == 'مشكوك فيه') TextButton.icon(onPressed: () => _set(context, p, ''), icon: const Icon(Icons.undo_rounded, size: 18), label: const Text('غير مراجَع')),
                              if (_whole(p) && title != 'المخفي') TextButton.icon(onPressed: () => _show(context, p, false), icon: const Icon(Icons.visibility_off_outlined, size: 18), label: const Text('أخفِها'), style: TextButton.styleFrom(foregroundColor: const Color(0xFF6B6B6B))),
                              if (_away(p)) TextButton.icon(onPressed: () => _show(context, p, true), icon: const Icon(Icons.visibility_outlined, size: 18), label: const Text('أظهرها')),
                              if (!_away(p)) TextButton.icon(onPressed: () => openPoem(context, p), icon: const Icon(Icons.open_in_new_rounded, size: 18), label: Text(title == 'المخفي' ? 'افتحها لإظهارها' : 'افتحها')),
                            ]),
                          ]),
                        ),
                      ),
                  ]),
          );
        },
      );
}
