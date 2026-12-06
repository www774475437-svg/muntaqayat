import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data.dart';
import '../main.dart';
import '../services/cloud.dart';
import '../ui.dart';
import 'lists.dart';
import 'recitals.dart';
import 'shawahid.dart';

/// The small «جديد» beside a thing added lately: it stays two weeks from the day the reader first met it.
class NewTag extends StatelessWidget {
  final String id;
  const NewTag(this.id, {super.key});
  @override
  Widget build(BuildContext context) => !Store.i.isNew(id)
      ? const SizedBox.shrink()
      : Container(
          margin: const EdgeInsetsDirectional.only(start: 6),
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
          decoration: BoxDecoration(color: const Color(0xFFB3261E), borderRadius: BorderRadius.circular(8)),
          child: const Text('جديد', style: TextStyle(fontSize: 10.5, height: 1.4, color: Colors.white, fontWeight: FontWeight.w700)),
        );
}

/// «المخفيات»: everything hidden from the readers in one page, with a tab for each place it was
/// hidden from, and «أظهر» to bring it back. For the developer and «إخفاء» supervisors.
class HiddenScreen extends StatefulWidget {
  const HiddenScreen({super.key});
  @override
  State<HiddenScreen> createState() => _HiddenScreenState();
}

class _HiddenScreenState extends State<HiddenScreen> {
  int tab = 0;
  String q = '';
  static const tabs = ['مختارات الكتاب', 'خارج الكتاب', 'الشواهد', 'كتب الشعر', 'القرّاء', 'بإخفاء المشرفين'];

  @override
  void initState() {
    super.initState();
    Recitals.i.load();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([Store.i, Recitals.i]),
        builder: (context, _) {
          final s = Store.i;
          final c = Cloud.i;
          final k = Ar.norm(q.trim());
          bool hit(String t) => k.isEmpty || Ar.norm(t).contains(k);
          // verses, by place
          final verses = <int, List<(Poem, int)>>{0: [], 1: [], 5: []};
          for (final p in Library.all) {
            if (p.fromShahid) continue;
            for (var v = 1; v <= p.lines.length; v++) {
              if (!p.hiddenVerse(v) || p.deletedVerse(v)) continue;
              verses[p.fromBook ? 0 : 1]!.add((p, v));
              if (s.modHidden.contains('p:${p.id}:$v')) verses[5]!.add((p, v));
            }
          }
          final sh = [for (final x in Library.shawahid) if (x.hidden && !x.fromBook) x];
          final bk = [for (final x in Library.shawahid) if (x.hidden && x.fromBook) x];
          final rec = [for (final r in Recitals.i.all) if (!Recitals.i.shownIds.contains(r.id)) r];
          final counts = [verses[0]!.length, verses[1]!.length, sh.length, bk.length, rec.length, verses[5]!.length];
          final canVerse = c.modCan('إخفاء');
          final canPiece = c.isDev || c.can('شواهد') || c.can('كتب الشعر');

          Widget verseRow((Poem, int) x) {
            final (p, v) = x;
            final key = 'p:${p.id}:$v';
            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: SoftCard(
                padding: const EdgeInsets.fromLTRB(12, 10, 6, 6),
                onTap: () => openPoem(context, p),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  VerseLines(p.lines[v - 1], size: 19),
                  Row(children: [
                    Expanded(child: Text('${p.poet} · ${p.chapterName}${s.modHidden.contains(key) ? ' · أخفاه مشرف' : ''}', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, color: C.muted(context)))),
                    if (canVerse) TextButton(onPressed: () => s.setHidden(key, false), child: const Text('أظهر')),
                    if (canVerse && p.lines.length > 1 && p.allGone)
                      TextButton(onPressed: () => s.setHiddenMany([for (var i = 1; i <= p.lines.length; i++) if (p.hiddenVerse(i)) 'p:${p.id}:$i'], false), child: const Text('أظهر القطعة كلها')),
                  ]),
                ]),
              ),
            );
          }

          Widget pieceRow(Shahid x) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: SoftCard(
                  padding: const EdgeInsets.fromLTRB(12, 10, 6, 6),
                  onTap: () => push(context, ShahidPieceScreen(piece: x)),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    VerseLines(x.lines.first, size: 19),
                    Row(children: [
                      Expanded(child: Text('${x.poet.isEmpty ? x.scholar : x.poet} · ${x.book} · ${Ar.verses(x.lines.length)}', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, color: C.muted(context)))),
                      if (canPiece) TextButton(onPressed: () => c.setShahid(x.id, 0), child: const Text('إلى المسودة')),
                      if (canPiece) TextButton(onPressed: () => c.setShahid(x.id, 1), child: const Text('أظهر')),
                    ]),
                  ]),
                ),
              );

          Widget recRow(Recital r) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: SoftCard(
                  padding: const EdgeInsets.fromLTRB(12, 8, 6, 8),
                  child: Row(children: [
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(r.title, style: TextStyle(fontFamily: verseFont, fontSize: 18, color: C.ink(context))),
                        Text('${r.poet.isEmpty ? '' : '${r.poet} · '}${r.reciter}', style: TextStyle(fontSize: 13, color: C.muted(context))),
                      ]),
                    ),
                    if (Recitals.canHide) TextButton(onPressed: () => Recitals.i.setHidden(r.id, false), child: const Text('أظهر')),
                  ]),
                ),
              );

          final rows = <Widget>[
            if (tab == 0 || tab == 1 || tab == 5)
              for (final x in verses[tab]!)
                if (hit('${x.$1.poet} ${x.$1.lines[x.$2 - 1].join(' ')}')) verseRow(x),
            if (tab == 2 || tab == 3)
              for (final x in (tab == 2 ? sh : bk))
                if (hit('${x.poet} ${x.scholar} ${x.book} ${x.lines.first.join(' ')}')) pieceRow(x),
            if (tab == 4)
              for (final r in rec)
                if (hit('${r.title} ${r.poet} ${r.reciter}')) recRow(r),
          ];
          return Scaffold(
            appBar: AppBar(title: const Text('المخفيات')),
            body: Column(children: [
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Row(children: [
                  for (var i = 0; i < tabs.length; i++)
                    Padding(
                      padding: const EdgeInsetsDirectional.only(end: 6),
                      child: ChoiceChip(label: Text('${tabs[i]} ${Ar.num(counts[i])}'), selected: tab == i, onSelected: (_) => setState(() => tab = i)),
                    ),
                ]),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
                child: TextField(
                  decoration: InputDecoration(prefixIcon: const Icon(Icons.search_rounded), hintText: 'ابحث في المخفيات', isDense: true, border: OutlineInputBorder(borderRadius: BorderRadius.circular(14))),
                  onChanged: (v) => setState(() => q = v),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Text('ما هنا لا يراه القرّاء. اضغط السطر لتفتحه، و«أظهر» ليعود إليهم.', style: TextStyle(fontSize: 13, color: C.muted(context))),
              ),
              Expanded(
                child: rows.isEmpty
                    ? const EmptyNote(Icons.visibility_off_outlined, 'لا شيء مخفي هنا.')
                    : ListView.builder(padding: const EdgeInsets.fromLTRB(12, 8, 12, 40), itemCount: rows.length, itemBuilder: (_, i) => rows[i]),
              ),
            ]),
          );
        },
      );
}

/// «أبيات المناسبات»: the reader picks an occasion and reads verses for it, ready to copy.
/// Nothing here is written anew: each occasion opens chapters of the book as they stand.
class OccasionsScreen extends StatelessWidget {
  const OccasionsScreen({super.key});

  /// (name, icon, the book's chapters that serve it)
  static const occasions = <(String, IconData, List<String>)>[
    ('العزاء والمواساة', Icons.volunteer_activism_outlined, ['الرثاء والتأبين', 'الصبر والجلد', 'الرضا بالقضاء والقدر']),
    ('الزواج', Icons.favorite_border_rounded, ['الزواج والمودة', 'الوفاء بين الزوجين']),
    ('الشكر والامتنان', Icons.handshake_outlined, ['الشكر والجحود', 'الإحسان إلى الناس']),
    ('الاعتذار', Icons.undo_rounded, ['الندم والاعتذار', 'العفو والصفح']),
    ('النجاح والتخرّج', Icons.school_outlined, ['طلب العلم', 'الجد والاجتهاد', 'الهمة وعلو الطموح']),
    ('الصديق', Icons.people_outline_rounded, ['الأخوة والصداقة', 'الصديق الوفي']),
    ('الوداع والسفر', Icons.flight_takeoff_rounded, ['الرحيل والفراق', 'الصحبة والفراق', 'الاغتراب والبعد عن الأهل']),
    ('الشوق', Icons.mail_outline_rounded, ['الاشتياق والحنين', 'الغربة والحنين إلى الوطن']),
    ('المريض والمبتلى', Icons.healing_outlined, ['الشدائد والابتلاء', 'الفرج بعد الشدة', 'التوكل على الله']),
    ('الأم والأبناء', Icons.family_restroom_rounded, ['الأمومة وتربية الأبناء']),
    ('العتاب', Icons.chat_bubble_outline_rounded, ['العتاب والهجر']),
    ('الكرم والضيافة', Icons.local_cafe_outlined, ['الكرم والجود']),
    ('النصيحة', Icons.lightbulb_outline_rounded, ['الحكمة والتجارب', 'اختيار الصاحب']),
    ('المدح والثناء', Icons.workspace_premium_outlined, ['المدح والثناء']),
  ];

  static List<Poem> poemsOf(List<String> names) {
    final ids = <int>{
      for (var i = 0; i < Library.chapters.length; i++)
        if (names.contains(Library.chapters[i].name)) i
    };
    return [for (final p in Library.poems) if (!p.fromShahid && ids.contains(p.chapter)) p];
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('أبيات المناسبات')),
        body: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 40), children: [
          Text('اختر المناسبة، فتجد أبياتها من الكتاب جاهزة للنسخ والمشاركة.', style: TextStyle(height: 1.6, color: C.muted(context))),
          const SizedBox(height: 10),
          for (final (name, icon, chapters) in occasions)
            Builder(builder: (context) {
              final n = poemsOf(chapters).length;
              if (n == 0) return const SizedBox.shrink();
              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: SoftCard(
                  padding: const EdgeInsets.all(14),
                  onTap: () => push(context, _OccasionScreen(name: name, chapters: chapters)),
                  child: Row(children: [
                    Icon(icon, color: C.accent(context)),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(name, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: C.ink(context))),
                        Text(chapters.join(' · '), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, color: C.muted(context))),
                      ]),
                    ),
                    Text(Ar.num(n), style: TextStyle(color: C.muted(context))),
                    Icon(Icons.chevron_left_rounded, color: C.muted(context)),
                  ]),
                ),
              );
            }),
        ]),
      );
}

class _OccasionScreen extends StatefulWidget {
  final String name;
  final List<String> chapters;
  const _OccasionScreen({required this.name, required this.chapters});
  @override
  State<_OccasionScreen> createState() => _OccasionScreenState();
}

class _OccasionScreenState extends State<_OccasionScreen> {
  bool sure = true; // only what stands in the book or carries the blue mark
  @override
  Widget build(BuildContext context) {
    var poems = OccasionsScreen.poemsOf(widget.chapters);
    if (sure) poems = [for (final p in poems) if (p.fromBook || p.anyVerified) p];
    return Scaffold(
      appBar: AppBar(title: Text(widget.name)),
      body: ListView(padding: const EdgeInsets.only(bottom: 40), children: [
        SwitchListTile(
          title: const Text('الموثّق فقط'),
          subtitle: const Text('ما في الكتاب أو عليه العلامة الزرقاء'),
          value: sure,
          onChanged: (v) => setState(() => sure = v),
        ),
        if (poems.isEmpty) const EmptyNote(Icons.inbox_outlined, 'لا أبيات هنا بعد.'),
        for (final p in poems)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
            child: SoftCard(
              padding: const EdgeInsets.fromLTRB(14, 10, 6, 6),
              onTap: () => openPoem(context, p),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                for (final l in p.shown.take(3)) VerseLines(l, size: 19),
                Row(children: [
                  Expanded(child: Text('${p.poet} · ${p.chapterName}', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, color: C.muted(context)))),
                  IconButton(
                    tooltip: 'نسخ',
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: '${[for (final l in p.shown) l.join('\n')].join('\n')}\n\n${p.poet}'));
                      toast(context, 'نُسخ');
                    },
                    icon: const Icon(Icons.copy_rounded, size: 20),
                  ),
                ]),
              ]),
            ),
          ),
      ]),
    );
  }
}

/// «سجلّ قراءتي»: the poems the reader opened lately, the newest first. Kept on his phone only.
class ReadLogScreen extends StatelessWidget {
  const ReadLogScreen({super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Store.i,
        builder: (context, _) {
          final poems = [
            for (final id in Store.i.readLog)
              if (Library.byId[int.tryParse(id) ?? -1] case final Poem p when !p.allGone) p
          ];
          return Scaffold(
            appBar: AppBar(title: const Text('سجلّ قراءتي'), actions: [
              if (poems.isNotEmpty) TextButton(onPressed: Store.i.clearReadLog, child: const Text('امسح')),
            ]),
            body: poems.isEmpty
                ? const EmptyNote(Icons.history_rounded, 'ما تفتحه من القصائد يظهر هنا لترجع إليه.')
                : ListView(padding: const EdgeInsets.only(top: 4, bottom: 40), children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
                      child: Text('آخر ${Ar.num(poems.length)} قصيدة فتحتَها، والأحدث أولاً. محفوظ في هاتفك وحده.', style: TextStyle(color: C.muted(context))),
                    ),
                    TwoColumns(poems: poems, onTap: (p) => openPoem(context, p)),
                  ]),
          );
        },
      );
}

/// A verse on the whole screen in large letters: for reciting it or photographing it.
/// A tap closes it; the two buttons make the letters larger or smaller.
class BigVerseScreen extends StatefulWidget {
  final List<List<String>> lines;
  final String poet;
  const BigVerseScreen({super.key, required this.lines, required this.poet});
  @override
  State<BigVerseScreen> createState() => _BigVerseScreenState();
}

class _BigVerseScreenState extends State<BigVerseScreen> {
  double size = 34;
  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: C.bg(context),
        body: SafeArea(
          child: Stack(children: [
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => Navigator.pop(context),
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 70),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    for (final l in widget.lines)
                      for (final h in l)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: Text(Store.i.show(h), textAlign: TextAlign.center, style: TextStyle(fontFamily: verseFont, fontSize: size, height: 1.9, color: C.ink(context))),
                        ),
                    const SizedBox(height: 18),
                    if (widget.poet.isNotEmpty) Text(widget.poet, style: TextStyle(fontSize: size * 0.5, color: C.accent(context))),
                  ]),
                ),
              ),
            ),
            PositionedDirectional(
              top: 6,
              start: 6,
              child: IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close_rounded)),
            ),
            PositionedDirectional(
              top: 6,
              end: 6,
              child: Row(children: [
                IconButton(tooltip: 'صغّر', onPressed: () => setState(() => size = (size - 4).clamp(22, 72)), icon: const Icon(Icons.text_decrease_rounded)),
                IconButton(tooltip: 'كبّر', onPressed: () => setState(() => size = (size + 4).clamp(22, 72)), icon: const Icon(Icons.text_increase_rounded)),
              ]),
            ),
          ]),
        ),
      );
}
