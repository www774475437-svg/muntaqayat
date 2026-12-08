import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data.dart';
import '../main.dart';
import '../services/cloud.dart';
import '../ui.dart';
import 'cloud_ui.dart' show ago;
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
                  if (Store.i.developer) HiddenByLine(key) else if (s.modHidden.contains(key)) Text('أخفاه مشرف', style: TextStyle(fontSize: 12.5, color: C.muted(context))),
                  Row(children: [
                    Expanded(child: Text('${p.poet} · ${p.chapterName}', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, color: C.muted(context)))),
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
                    : ListView.builder(padding: pagePad(context, const EdgeInsets.fromLTRB(12, 8, 12, 40)), itemCount: rows.length, itemBuilder: (_, i) => rows[i]),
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
        body: ListView(padding: pagePad(context, const EdgeInsets.fromLTRB(16, 0, 16, 40)), children: [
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
      body: ListView(padding: pagePad(context, const EdgeInsets.only(bottom: 40)), children: [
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
                : ListView(padding: pagePad(context, const EdgeInsets.only(top: 4, bottom: 40)), children: [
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
                  padding: pagePad(context, const EdgeInsets.symmetric(horizontal: 22, vertical: 70)),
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

// ------------------------------------------------------------ the marks of a piece

const _red = Color(0xFFB3261E);

/// The marks under a piece's name: «من الكتاب» and «من خارج الكتاب» (the developer's eyes only), «موثّق»,
/// the attribution mark, and the red marks («حرف ناقص»…). Whoever may change a mark taps it.
class PieceMarks extends StatelessWidget {
  final Poem p;

  /// On cards: the red marks alone.
  final bool redOnly;
  const PieceMarks(this.p, {super.key, this.redOnly = false});
  @override
  Widget build(BuildContext context) {
    final k = Cloud.i;
    final flags = p.flags;
    final kids = <Widget>[
      if (!redOnly && p.fromBook) const MarkBadge.book(),
      if (!redOnly && p.anyVerified) const MarkBadge.verified(),
      if (!redOnly && p.status.isNotEmpty) GestureDetector(onTap: k.canStatus ? () => statusSheet(context, p) : null, child: StatusBadge(p.status)),
      if (!redOnly && p.status.isEmpty && k.canStatus) ActionChip(visualDensity: VisualDensity.compact, avatar: const Icon(Icons.add_rounded, size: 16), label: const Text('علامة النسبة'), onPressed: () => statusSheet(context, p)),
      if (!redOnly && p.src == 'add' && Store.i.developer) const Tag('من خارج الكتاب'),
      for (final m in flags) GestureDetector(onTap: k.canTag ? () => tagsSheet(context, p) : null, child: MarkChips([m], big: !redOnly)),
      if (!redOnly && k.canTag) ActionChip(visualDensity: VisualDensity.compact, avatar: const Icon(Icons.edit_rounded, size: 15, color: _red), label: Text(flags.isEmpty ? 'أضف علامة' : 'عدّل العلامات'), onPressed: () => tagsSheet(context, p)),
    ];
    if (kids.isEmpty) return const SizedBox.shrink();
    return Wrap(spacing: 6, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: kids);
  }
}

String _title(Poem p) => '${p.poet}: ${p.firstVerse.first}';

/// The red marks of one piece: ready ones, or any word; shown to every reader the moment they are saved.
Future<void> tagsSheet(BuildContext context, Poem p) => showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _TagsSheet(
        title: 'علامات هذا المقطع',
        hint: 'ما تختاره يظهر بالأحمر عند كل القرّاء فوراً. احذف العلامة حين يُصلَح ما تدلّ عليه.',
        now: p.flags,
        ready: const ['حرف ناقص', 'بلا تشكيل', 'تشكيل ناقص', 'يحتاج مقابلة بالديوان', 'فيه سقط', 'كلمة مشكوك فيها', 'وزن مختلّ', 'يحتاج مراجعة'],
        edited: p.flagsEdited,
        save: (v) => Cloud.i.setTags(p.tagKey, _title(p), v, before: p.flags),
      ),
    );

/// The attribution mark of one piece.
Future<void> statusSheet(BuildContext context, Poem p) => showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _TagsSheet(
        title: 'علامة النسبة',
        hint: 'اختر واحدة، أو اكتب ما تراه. تتغيّر عند كل القرّاء فوراً.',
        now: [if (p.status.isNotEmpty) p.status],
        ready: const ['ثابت', 'يُنسب', 'مختلَف في نسبتها', 'مشكوك في نسبتها', 'بلا نسبة'],
        edited: p.statusEdited,
        one: true,
        save: (v) => Cloud.i.setTags(p.statusKey, _title(p), v, before: [p.status]),
      ),
    );

class _TagsSheet extends StatefulWidget {
  final String title, hint;
  final List<String> now, ready;
  final bool edited, one;
  final Future<bool> Function(List<String>?) save;
  const _TagsSheet({required this.title, required this.hint, required this.now, required this.ready, required this.edited, required this.save, this.one = false});
  @override
  State<_TagsSheet> createState() => _TagsSheetState();
}

class _TagsSheetState extends State<_TagsSheet> {
  late final List<String> tags = [...widget.now];
  final t = TextEditingController();
  bool busy = false;

  void _add(String v) {
    if (v.isEmpty || tags.contains(v)) return;
    setState(() {
      if (widget.one) tags.clear();
      tags.add(v);
      t.clear();
    });
  }

  Future<void> _save(List<String>? v) async {
    setState(() => busy = true);
    final ok = await widget.save(v);
    if (!mounted) return;
    Navigator.pop(context);
    toast(context, ok ? 'حُفظ، ويظهر للجميع الآن' : 'تعذّر الحفظ، تحقّق من الإنترنت');
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.fromLTRB(18, 0, 18, 18 + MediaQuery.of(context).viewInsets.bottom),
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(widget.title, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: C.ink(context))),
            const SizedBox(height: 4),
            Text(widget.hint, style: TextStyle(color: C.muted(context), height: 1.6)),
            const SizedBox(height: 12),
            if (tags.isEmpty) Text('لا علامة الآن.', style: TextStyle(color: C.muted(context))),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final x in tags) InputChip(label: Text(x == 'ثابت' ? 'ثابت النسبة' : x), onDeleted: () => setState(() => tags.remove(x)), deleteIconColor: _red),
            ]),
            const SizedBox(height: 14),
            Text('جاهزة', style: TextStyle(fontWeight: FontWeight.w700, color: C.accent(context))),
            const SizedBox(height: 6),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final x in widget.ready)
                if (!tags.contains(x)) ActionChip(label: Text(x == 'ثابت' ? 'ثابت النسبة' : x), onPressed: () => _add(x)),
            ]),
            const SizedBox(height: 14),
            Row(children: [
              Expanded(child: TextField(controller: t, maxLength: 30, decoration: const InputDecoration(hintText: 'أو اكتب من عندك', counterText: ''))),
              const SizedBox(width: 8),
              FilledButton.tonal(onPressed: () => _add(t.text.trim()), child: const Text('أضف')),
            ]),
            const SizedBox(height: 16),
            Row(children: [
              Expanded(child: FilledButton(onPressed: busy ? null : () => _save(tags), child: const Text('حفظ'))),
              if (widget.edited) ...[
                const SizedBox(width: 8),
                OutlinedButton(onPressed: busy ? null : () => _save(null), child: const Text('أعدها كما كانت')),
              ],
            ]),
          ]),
        ),
      );
}

/// A small pencil beside a name at the top of a page, for whoever may edit it.
class EditPencil extends StatelessWidget {
  final VoidCallback onTap;
  final bool edited;
  const EditPencil({super.key, required this.onTap, this.edited = false});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsetsDirectional.only(start: 8),
        child: Material(
          color: C.soft(context),
          shape: const CircleBorder(),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onTap,
            child: Tooltip(
              message: edited ? 'تحرير (معدَّل)' : 'تحرير: النص والتشكيل واسم الشاعر',
              child: Padding(padding: const EdgeInsets.all(8), child: Icon(Icons.edit_rounded, size: 19, color: edited ? _red : C.accent(context))),
            ),
          ),
        ),
      );
}

/// A line no one can remove, at the top of a page where messages are read by others.
class RedLine extends StatelessWidget {
  final String text;
  const RedLine(this.text, {super.key});
  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        margin: const EdgeInsets.fromLTRB(12, 4, 12, 6),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(color: const Color(0x14B3261E), borderRadius: BorderRadius.circular(14), border: Border.all(color: _red.withValues(alpha: 0.6))),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Padding(padding: EdgeInsets.only(top: 2), child: Icon(Icons.visibility_rounded, size: 17, color: _red)),
          const SizedBox(width: 8),
          Expanded(child: Text(text, style: const TextStyle(fontSize: 13.5, height: 1.6, color: _red, fontWeight: FontWeight.w700))),
        ]),
      );
}

/// Under a hidden verse, for the developer alone: who hid it and when.
class HiddenByLine extends StatelessWidget {
  final String keyName;
  const HiddenByLine(this.keyName, {super.key});
  @override
  Widget build(BuildContext context) {
    final (who, at) = Cloud.i.hiddenBy(keyName);
    return Padding(
      padding: const EdgeInsetsDirectional.only(start: 30, top: 2),
      child: Text('أخفاه $who${at > 0 ? ' · ${ago(at)}' : ''}', style: const TextStyle(fontSize: 12.5, color: _red, fontWeight: FontWeight.w700)),
    );
  }
}
