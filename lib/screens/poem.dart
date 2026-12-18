import 'forum.dart';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../data.dart';
import '../main.dart';
import '../services/cloud.dart';
import '../services/explain.dart';
import '../services/likes.dart';
import 'devplus.dart' show SuggestedScreen;
import '../ui.dart';
import 'cloud_ui.dart';
import 'extras.dart';
import 'golden.dart' show reportDialog;
import 'sharh.dart';
import 'plus.dart';
import 'lists.dart';
import 'edit.dart';
import 'recitals.dart' show ListenBar;
import 'voices.dart';
import 'newstuff.dart';

const siteUrl = 'https://muntaqayat.com/';

/// The link sent when a piece is shared: its own page on the site, which shows in WhatsApp and X as a
/// picture of the verse. Pieces without a page there (a scholar's citation the developer showed) keep the old link.
String poemLink(Poem p) {
  final page = !p.fromShahid || (Library.shahidOf(p.shahidId)?.pub ?? false);
  return page ? '${siteUrl}s/p/${p.id}.html' : '$siteUrl#/p/${p.id}';
}

/// The copy layout used in the channel: each verse on two lines (the second
/// indented), «..» between verses, and «،.🪶» at the very end.
String formatVerses(List<List<String>> lines, {bool mark = true}) {
  const rlm = '\u200F';
  final verses = [
    for (final l in lines)
      l.length > 1 ? '$rlm${l[0].trim()}\n         $rlm${l[1].trim()}' : '$rlm${l[0].trim()}',
  ];
  var text = verses.join('\n..\n').trimRight();
  text = text.replaceFirst(RegExp(r'[،,.\s]+$'), '');
  return mark ? '$text،.🪶' : text;
}

/// For WhatsApp: no hidden direction marks or indentation, a blank line
/// between verses and «،.🪶» at the end.
String formatWhatsApp(List<List<String>> lines) {
  var text = [for (final l in lines) l.map((h) => h.trim()).join('\n')].join('\n\n').trimRight();
  text = text.replaceFirst(RegExp(r'[،,.\s]+$'), '');
  return '$text،.🪶';
}

/// One copy for everyone, in the channel layout. The closing mark «،.🪶» is kept
/// unless the subscriber removed it in Settings (stored on the account).
/// The line under a copied verse: the poet and the year he died, as «ابن نباتة السعدي 'تـ٤٠٥ھ'».
/// Empty for a verse with no known poet, or when the reader switched it off in Settings.
String poetLine(String poet, String death) {
  final name = poet.trim();
  if (!Store.i.copyPoet || name.isEmpty || name == 'بلا نسبة') return '';
  final d = death.trim().replaceAll('هـ', 'ھ');
  return d.isEmpty ? name : "$name 'تـ$d'";
}

void copyVerses(BuildContext context, List<List<String>> lines, {Poem? of, String poet = '', String death = ''}) {
  final by = of != null ? poetLine(of.poet, of.death) : poetLine(poet, death.isNotEmpty ? death : (Library.poetByName[poet.trim()]?.death ?? ''));
  final text = formatVerses(lines, mark: !Cloud.i.noMark);
  Clipboard.setData(ClipboardData(text: by.isEmpty ? text : '$text\n\n\u200F$by'));
  final what = lines.length > 1 ? Ar.verses(lines.length) : 'البيت';
  toast(context, 'تمّ نسخ $what');
}

/// Copy directly: one action, no platform names.
void copySheet(BuildContext context, List<List<String>> lines, {Poem? of, String poet = ''}) => copyVerses(context, lines, of: of, poet: poet);

/// «اقتبسه في صفحتي»: the reader first marks what he quotes, here in the same page — one verse,
/// or a few verses that follow one another — and only then is it published.
Future<void> quoteSheet(BuildContext context, Poem p, int verse) async {
  if (verse < 0 || verse >= p.lines.length) return;
  if (!await needAccount(context, 'تنشر البيت في صفحتك وقسم «الاقتباسات» (عشرة في اليوم).') || !context.mounted) return;
  const most = 4;
  var lo = verse, hi = verse;
  var note = '';
  var placed = false;
  final shown = [
    for (var i = 0; i < p.lines.length; i++)
      if (!p.gone(i + 1)) i
  ];
  final keys = {for (final i in shown) i: GlobalKey()};
  final r = await showModalBottomSheet<(int, int)>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (c) => StatefulBuilder(
      builder: (c, set) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          final k = keys[verse]?.currentContext;
          if (k != null && !placed) {
            placed = true;
            Scrollable.ensureVisible(k, alignment: 0.3);
          }
        });
        void tap(int i) => set(() {
              note = '';
              if (i == lo - 1 || i == hi + 1) {
                if (hi - lo + 1 >= most) {
                  note = 'أكثر ما يُقتبس ${Ar.verses(most)} متتالية.';
                } else {
                  if (i < lo) {
                    lo = i;
                  } else {
                    hi = i;
                  }
                }
              } else if (i == lo && hi > lo) {
                lo++;
              } else if (i == hi && hi > lo) {
                hi--;
              } else if (i < lo || i > hi) {
                // not next to what is marked: the choice starts again from this verse
                note = 'الأبيات المقتبسة متتالية: بدأ الاختيار من هذا البيت.';
                lo = hi = i;
              }
            });
        final n = hi - lo + 1;
        return SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(c).height * 0.82),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('اختر ما تقتبسه', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 6),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(color: C.soft(c), borderRadius: BorderRadius.circular(14)),
                    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Icon(Icons.touch_app_outlined, size: 20, color: C.accent(c)),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'البيت الذي ضغطته محدَّد. اقتبسه وحده، أو اضغط البيت الذي قبله أو بعده لتضمّه إليه (حتى ${Ar.verses(most)} متتالية). واضغط طرف المحدَّد لتُخرجه.',
                          style: TextStyle(fontSize: 14, height: 1.55, color: C.ink(c)),
                        ),
                      ),
                    ]),
                  ),
                  if (note.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(note, style: const TextStyle(fontSize: 13.5, color: Color(0xFFB3261E))),
                    ),
                ]),
              ),
              Flexible(
                child: SingleChildScrollView(
                  padding: pagePad(context, const EdgeInsets.fromLTRB(14, 0, 14, 8)),
                  child: Column(children: [
                    for (final i in shown)
                      Padding(
                        key: keys[i],
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Material(
                          color: i >= lo && i <= hi ? C.accent(c).withValues(alpha: 0.13) : Colors.transparent,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                            side: BorderSide(color: i >= lo && i <= hi ? C.accent(c) : C.line(c), width: i >= lo && i <= hi ? 1.6 : 1),
                          ),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(16),
                            onTap: () => tap(i),
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                              child: Row(children: [
                                Expanded(child: VerseLines(p.lines[i], size: 19)),
                                Icon(i >= lo && i <= hi ? Icons.check_circle_rounded : Icons.radio_button_unchecked, color: i >= lo && i <= hi ? C.accent(c) : C.muted(c)),
                              ]),
                            ),
                          ),
                        ),
                      ),
                  ]),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14)),
                  onPressed: () => Navigator.pop(c, (lo, n)),
                  icon: const Icon(Icons.format_quote_rounded),
                  label: Text(n == 1 ? 'اقتبس هذا البيت' : 'اقتبس ${Ar.verses(n)}', style: const TextStyle(fontSize: 17)),
                ),
              ),
            ]),
          ),
        );
      },
    ),
  );
  if (r == null || !context.mounted) return;
  final err = await Cloud.i.publishQuote(p, r.$1, count: r.$2);
  if (context.mounted) toast(context, err ?? 'نُشر اقتباسك في صفحتك');
}

class PoemScreen extends StatefulWidget {
  final Poem poem;
  final bool fromLink;
  const PoemScreen({super.key, required this.poem, this.fromLink = false});
  @override
  State<PoemScreen> createState() => _PoemScreenState();
}

class _PoemScreenState extends State<PoemScreen> {
  Poem get p => widget.poem;

  bool _same(Poem a, Poem b) => a.fromShahid == b.fromShahid && (a.fromShahid ? a.shahidId == b.shahidId : a.id == b.id);

  /// Under the verses: where this piece belongs (its chapter, its rhyme, short pieces), each opening
  /// the pieces like it, then the poet's piece before it and the one after it.
  List<Widget> _around(BuildContext context) {
    final all = Library.wide;
    final mine = p.unattributed ? const <Poem>[] : [for (final x in all) if (x.poet == p.poet) x];
    final at = mine.indexWhere((x) => _same(x, p));
    final links = <(String, List<Poem> Function())>[
      if (!p.fromShahid) (p.chapterName, () => [for (final x in all) if (!x.fromShahid && x.chapter == p.chapter) x]),
      if (p.rhyme.isNotEmpty) ('قافية ${p.rhyme}', () => [for (final x in all) if (x.rhyme == p.rhyme) x]),
      if (p.era.isNotEmpty) (p.era, () => [for (final x in all) if (x.era == p.era) x]),
      if (p.verseCount <= 4) ('مقاطع قصيرة', () => [for (final x in all) if (x.verseCount <= 4) x]),
    ];
    Widget near(String label, IconData icon, Poem x) => Expanded(
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: () => Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => PoemScreen(poem: x))),
            child: Container(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
              decoration: BoxDecoration(color: C.card(context), borderRadius: BorderRadius.circular(16), border: Border.all(color: C.line(context))),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Icon(icon, size: 17, color: C.accent(context)),
                  const SizedBox(width: 4),
                  Text(label, style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: C.accent(context))),
                ]),
                const SizedBox(height: 2),
                Text(x.title.isNotEmpty ? x.title : Store.i.show(x.firstVerse.first),
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontFamily: verseFont, fontSize: 17, height: 1.7, color: C.ink(context))),
              ]),
            ),
          ),
        );
    return [
      if (links.isNotEmpty)
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 20, 18, 0),
          child: Wrap(spacing: 8, runSpacing: 8, children: [
            for (final (t, f) in links)
              ActionChip(label: Text(t), onPressed: () => openList(context, t, f())),
          ]),
        ),
      if (at >= 0 && mine.length > 1)
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 14, 18, 0),
          child: Row(children: [
            if (at > 0) near('السابقة', Icons.keyboard_double_arrow_right_rounded, mine[at - 1]) else const Spacer(),
            const SizedBox(width: 10),
            if (at < mine.length - 1) near('التالية', Icons.keyboard_double_arrow_left_rounded, mine[at + 1]) else const Spacer(),
          ]),
        ),
    ];
  }
  final Set<int> _sel = {}; // verses selected by long-press, for sharing

  // the whole piece explained by the machine: asked once, then kept with the piece on this phone
  String? _sharh;
  bool _sharhBusy = false, _sharhFailed = false;

  Future<void> _askSharh() async {
    setState(() {
      _sharhBusy = true;
      _sharhFailed = false;
    });
    final r = await Explain.poem('poem:${p.id}', p.shown, title: p.title);
    if (!mounted) return;
    setState(() {
      _sharhBusy = false;
      _sharh = r;
      _sharhFailed = r == null;
    });
  }

  Widget _sharhCard(BuildContext context) => Container(
        margin: const EdgeInsets.fromLTRB(18, 14, 18, 0),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: C.card(context), borderRadius: BorderRadius.circular(20), border: Border.all(color: C.line(context))),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Icon(Icons.lightbulb_rounded, size: 20, color: C.accent(context)),
            const SizedBox(width: 8),
            Text(p.lines.length > 1 ? 'شرح القطعة' : 'شرح البيت', style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w700, color: C.ink(context))),
          ]),
          const SizedBox(height: 4),
          Text('شرح بالذكاء الاصطناعي، قد يخطئ، وهو تحت مراجعة المطوّر', style: TextStyle(fontSize: 12.5, color: C.muted(context))),
          const SizedBox(height: 10),
          if (_sharh != null)
            SelectableText(_sharh!, style: TextStyle(fontSize: 16.5, height: 1.85, color: C.ink(context)))
          else ...[
            FilledButton.tonalIcon(
              onPressed: _sharhBusy ? null : _askSharh,
              icon: _sharhBusy ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.lightbulb_rounded, size: 18),
              label: Text(_sharhBusy ? 'جارٍ الشرح…' : 'اشرحها: المعنى العام وغريب الألفاظ'),
            ),
            if (_sharhFailed) Padding(padding: const EdgeInsets.only(top: 8), child: Text('تعذّر الشرح الآن، حاول لاحقاً.', style: TextStyle(color: C.muted(context)))),
          ],
        ]),
      );

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final first = (Store.i.reads[p.id] ?? 0) == 0;
      Store.i.opened(p.id);
      LikeCounts.i.seeViews('${p.id}', first: first);
    });
    Gharib.load().then((_) {
      if (mounted) setState(() {});
    });
    Explain.saved('poem:${p.id}').then((t) {
      if (mounted && t != null) setState(() => _sharh = t);
    });
  }

  void _back() {
    final nav = Navigator.of(context);
    if (nav.canPop()) {
      nav.pop();
    } else {
      nav.pushReplacement(MaterialPageRoute(builder: (_) => const Shell()));
    }
  }

  @override
  Widget build(BuildContext context) {
    final related = Library.related(p);
    final breaks = p.fromShahid ? (Library.shahidOf(p.shahidId)?.breaks ?? const <int>[]) : const <int>[];
    final meta = [
      if (p.era.isNotEmpty) p.era,
      if (p.death.isNotEmpty) 'تُوفي ${p.death}',
      if (p.rhyme.isNotEmpty) 'القافية: ${p.rhyme}',
      p.chapterName,
    ].join(' · ');
    LikeCounts.i.watch('${p.id}');
    return ListenableBuilder(listenable: Listenable.merge([Store.i, LikeCounts.i]), builder: (context, _) => Scaffold(
      body: SafeArea(
        bottom: false,
        child: ListView(padding: pagePad(context, const EdgeInsets.only(bottom: 60)), children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 8, 14, 6),
            child: Row(children: [
              _circle(context, Icons.arrow_forward_rounded, _back),
              const Spacer(),
              Container(
                decoration: BoxDecoration(
                  color: C.bar(context),
                  borderRadius: BorderRadius.circular(30),
                  boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.07), blurRadius: 14, offset: const Offset(0, 4))],
                ),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  IconButton(
                    onPressed: () => Store.i.toggleLike(p.id),
                    icon: Icon(Store.i.liked(p.id) ? Icons.thumb_up_alt_rounded : Icons.thumb_up_alt_outlined, color: Store.i.liked(p.id) ? C.accent(context) : C.ink(context)),
                  ),
                  if (LikeCounts.i.count('${p.id}') > 0)
                    Padding(
                      padding: const EdgeInsetsDirectional.only(end: 6),
                      child: Text(Ar.num(LikeCounts.i.count('${p.id}')), style: TextStyle(fontSize: 14, color: C.muted(context))),
                    ),
                  IconButton(
                    tooltip: 'نسخ المقطع كاملاً',
                    onPressed: () => copySheet(context, p.shown, of: p),
                    icon: Icon(Icons.copy_all_rounded, color: C.ink(context)),
                  ),
                  IconButton(onPressed: () => shareSheet(context, p, p.firstVerse), icon: Icon(Icons.ios_share_rounded, color: C.ink(context))),
                  IconButton(onPressed: () => _more(context), icon: Icon(Icons.more_horiz_rounded, color: C.ink(context))),
                  IconButton(onPressed: () => _font(context), icon: Text('أء', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w700, color: C.ink(context)))),
                ]),
              ),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(22, 18, 22, 0),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              ListenBar(poem: p),
              if (p.title.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Text(p.title, style: TextStyle(fontFamily: verseFont, fontSize: 24, fontWeight: FontWeight.w700, height: 1.5, color: C.accent(context))),
                ),
              Row(children: [
                Flexible(
                  child: InkWell(
                    onTap: () => openPoet(context, p.poet),
                    child: Text(p.poet,
                        style: TextStyle(
                          fontSize: 20,
                          color: C.accent(context),
                          decoration: TextDecoration.underline,
                          decorationStyle: TextDecorationStyle.dashed,
                          decorationColor: C.accent(context).withValues(alpha: 0.5),
                        )),
                  ),
                ),
                // «تحرير» beside the name, for the developer and the editing supervisors
                if (Cloud.i.canEditPoems) EditPencil(edited: Store.i.edits.containsKey('p:${p.id}'), onTap: () => push(context, EditPieceScreen.poem(p))),
              ]),
              const SizedBox(height: 6),
              Text([Ar.verses(p.verseCount), if (LikeCounts.i.views('${p.id}') > 0) '${Ar.num(LikeCounts.i.views('${p.id}'))} مشاهدة'].join(' · '),
                  style: TextStyle(fontSize: 15.5, color: C.muted(context))),
              const SizedBox(height: 4),
              Text(meta, style: TextStyle(fontSize: 14.5, color: C.muted(context), height: 1.5)),

                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: PieceMarks(p),
                ),
              if (p.poetNote.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(p.poetNote, style: TextStyle(fontSize: 14, color: C.accent(context))),
                ),
              if (Store.i.noteOf(p.id).isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: SoftCard(
                    padding: const EdgeInsets.all(12),
                    onTap: () => _note(context),
                    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Icon(Icons.edit_note_rounded, color: C.accent(context)),
                      const SizedBox(width: 8),
                      Expanded(child: Text(Store.i.noteOf(p.id), style: TextStyle(fontSize: 15, height: 1.6, color: C.ink(context)))),
                    ]),
                  ),
                ),
              Divider(height: 30, color: C.line(context)),
            ]),
          ),
          // Long-press to select any part of the verses; tap a verse for its actions.
          SelectionArea(
            child: Column(children: [
              for (var i = 0; i < p.lines.length; i++) ...[
                if (i > 0 && breaks.contains(i))
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Text('•  •  •', textAlign: TextAlign.center, style: TextStyle(fontSize: 18, color: C.muted(context))),
                  ),
                if (!p.deletedVerse(i + 1) && (!p.hiddenVerse(i + 1) || Cloud.i.modCan('إخفاء')))
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onLongPress: () => setState(() => _sel.contains(i) ? _sel.remove(i) : _sel.add(i)),
                    onTap: () => _verseActions(context, p.lines[i], i + 1),
                    child: Opacity(
                      opacity: p.hiddenVerse(i + 1) ? 0.4 : 1,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(18, 10, 6, 14),
                        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          if (_sel.contains(i)) Padding(padding: const EdgeInsetsDirectional.only(end: 6, top: 6), child: Icon(Icons.check_circle_rounded, color: C.accent(context), size: 20)),
                          Expanded(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                              VerseLines(p.lines[i], size: 27, number: p.lines.length > 1 ? i + 1 : null, gharib: p.fromShahid ? const {} : Gharib.of(p.id, i + 1)),
                              VerseNotes('p:${p.id}', i + 1),
                              if (Store.i.developer && p.hiddenVerse(i + 1)) HiddenByLine('p:${p.id}:${i + 1}'),
                            ]),
                          ),
                          if (!Store.i.developer && p.verifiedVerse(i + 1))
                            const Padding(
                              padding: EdgeInsets.only(top: 10),
                              child: Tooltip(message: 'بيت موثّق', child: Icon(Icons.verified_rounded, size: 19, color: verifiedBlue)),
                            ),
                          if (Store.i.famous.contains('p:${p.id}:${i + 1}'))
                            const Padding(
                              padding: EdgeInsets.only(top: 10),
                              child: Tooltip(message: 'من أشهر أبياته', child: Icon(Icons.military_tech_rounded, size: 20, color: Color(0xFFB8860B))),
                            ),
                          if (Store.i.developer || Cloud.i.modCan('توثيق')) VerifyButton('p:${p.id}:${i + 1}', what: 'هذا البيت'),
                          if (Cloud.i.modCan('إخفاء')) ...[
                            IconButton(
                              tooltip: p.hiddenVerse(i + 1) ? 'إظهار البيت' : 'إخفاء البيت',
                              visualDensity: VisualDensity.compact,
                              onPressed: () {
                                final h = !p.hiddenVerse(i + 1);
                                // What the developer hid himself, a supervisor does not bring back.
                                if (!h && !Store.i.developer && !Store.i.modHidden.contains('p:${p.id}:${i + 1}')) {
                                  toast(context, 'هذا البيت أخفاه المطوّر');
                                  return;
                                }
                                Store.i.setHidden('p:${p.id}:${i + 1}', h);
                                toast(context, h ? 'أُخفي البيت عن القرّاء' : 'عاد البيت ظاهراً');
                              },
                              icon: Icon(p.hiddenVerse(i + 1) ? Icons.visibility_off_rounded : Icons.visibility_outlined, size: 19, color: C.muted(context)),
                            ),
                          ],
                          IconButton(
                            tooltip: 'نسخ البيت',
                            visualDensity: VisualDensity.compact,
                            onPressed: () => copySheet(context, [p.lines[i]], of: p),
                            icon: Icon(Icons.copy_rounded, size: 18, color: C.muted(context)),
                          ),
                        ]),
                      ),
                    ),
                  ),
              ],
            ]),
          ),
          if (p.lines.length > 1)
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 4, 18, 0),
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 13)),
                onPressed: () => copySheet(context, p.shown, of: p),
                icon: const Icon(Icons.copy_all_rounded),
                label: Text('نسخ الأبيات كلها (${Ar.verses(p.shown.length)})', style: const TextStyle(fontSize: 16)),
              ),
            ),
          ..._around(context),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 22, 18, 0),
            child: Row(children: [
              ActionChip(
                avatar: Icon(Icons.lightbulb_rounded, size: 18, color: C.accent(context)),
                label: const Text('الشرح'),
                onPressed: () => explainSheet(context, p),
              ),
              const SizedBox(width: 8),
              ActionChip(
                avatar: Icon(Icons.school_outlined, size: 18, color: C.accent(context)),
                label: const Text('وضع الحفظ'),
                onPressed: () => push(context, MemorizeScreen(poem: p)),
              ),
            ]),
          ),
          _sharhCard(context),
          if (Store.i.developer) _review(context),
          if (!Store.i.developer && Cloud.i.modCan('إخفاء'))
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 18, 18, 0),
              child: Wrap(spacing: 8, runSpacing: 8, children: [
                OutlinedButton.icon(
          style: OutlinedButton.styleFrom(foregroundColor: const Color(0xFFB3261E)),
          onPressed: () => _hideAll(context),
          icon: Icon(p.allGone ? Icons.visibility_outlined : Icons.visibility_off_outlined, size: 18),
          label: Text(p.allGone ? 'أظهر القطعة للقرّاء' : (p.lines.length > 1 ? 'أخفِ القطعة كلها عن القرّاء' : 'أخفِ هذا البيت عن القرّاء')),
        ),
                OutlinedButton.icon(onPressed: () => push(context, const HiddenScreen()), icon: const Icon(Icons.inventory_2_outlined, size: 18), label: const Text('المخفيات')),
              ]),
            ),
          if (!Store.i.developer && Cloud.i.canEditPoems)
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 18, 18, 0),
              child: OutlinedButton.icon(
                onPressed: () => push(context, EditPieceScreen.poem(p)),
                icon: const Icon(Icons.edit_rounded, size: 18),
                label: const Text('تحرير (للمشرف): النص والتشكيل واسم الشاعر'),
              ),
            ),
          if (related.isNotEmpty) ...[
            SectionTitle('من الباب نفسه', onMore: () => openList(context, p.chapterName, Library.ofChapter(p.chapter))),
            TwoColumns(poems: related, onTap: (x) => openPoem(context, x)),
          ],
        ]),
      ),
    ));
  }

  Widget _review(BuildContext context) {
    final ok = Store.i.isReviewed(p.id);
    return Container(
      margin: const EdgeInsets.fromLTRB(18, 18, 18, 0),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: ok ? const Color(0x1A2F6B4F) : const Color(0x1AB3261E),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: ok ? const Color(0xFF2F6B4F) : const Color(0xFFB3261E)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('للمطوّر فقط — المراجعة (صفحة ${Ar.num(p.page)} من الكتاب)', style: const TextStyle(fontWeight: FontWeight.w700)),
        if (p.flags.isNotEmpty) Text('ملاحظات الاستخراج: ${p.flags.join('، ')}', style: TextStyle(color: C.muted(context))),
        const SizedBox(height: 8),
        FilledButton.icon(
          style: FilledButton.styleFrom(backgroundColor: ok ? const Color(0xFF2F6B4F) : C.accent(context)),
          onPressed: () => Store.i.toggleReviewed(p.id),
          icon: Icon(ok ? Icons.verified_rounded : Icons.check_rounded),
          label: Text(ok ? 'تمّ التحقق ✓ (اضغط للإلغاء)' : 'تمّ التحقق من هذا المقطع'),
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: () => push(context, EditPieceScreen.poem(p)),
          icon: const Icon(Icons.edit_rounded, size: 18),
          label: Text(Store.i.edits.containsKey('p:${p.id}') ? 'تحرير (معدَّل)' : 'تحرير: النص والتشكيل واسم الشاعر'),
        ),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 8, children: [
          OutlinedButton.icon(
          style: OutlinedButton.styleFrom(foregroundColor: const Color(0xFFB3261E)),
          onPressed: () => _hideAll(context),
          icon: Icon(p.allGone ? Icons.visibility_outlined : Icons.visibility_off_outlined, size: 18),
          label: Text(p.allGone ? 'أظهر القطعة للقرّاء' : (p.lines.length > 1 ? 'أخفِ القطعة كلها عن القرّاء' : 'أخفِ هذا البيت عن القرّاء')),
        ),
          OutlinedButton.icon(onPressed: () => push(context, const HiddenScreen()), icon: const Icon(Icons.inventory_2_outlined, size: 18), label: const Text('المخفيات')),
        ]),
      ]),
    );
  }

  /// Hides the whole piece from the readers (it goes to «المخفيات»), or brings it back.
  Future<void> _hideAll(BuildContext context) async {
    final show = p.allGone;
    final keys = [
      for (var v = 1; v <= p.lines.length; v++)
        if (!p.deletedVerse(v) && p.hiddenVerse(v) == show && (Store.i.developer || !show || Store.i.modHidden.contains('p:${p.id}:$v'))) 'p:${p.id}:$v'
    ];
    if (keys.isEmpty) {
      toast(context, show ? 'هذه القطعة أخفاها المطوّر' : 'لا شيء يُخفى');
      return;
    }
    if (!show) {
      final yes = await showDialog<bool>(
        context: context,
        builder: (d) => AlertDialog(
          title: const Text('إخفاء القطعة'),
          content: const Text('تختفي عن القرّاء كلهم وتبقى في «المخفيات»، وتُرجعها من هناك متى شئت. أتخفيها؟'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('لا')),
            FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('أخفِها')),
          ],
        ),
      );
      if (yes != true || !context.mounted) return;
    }
    Store.i.setHiddenMany(keys, !show);
    if (context.mounted) toast(context, show ? 'عادت القطعة ظاهرة للقرّاء' : 'أُخفيت القطعة، وهي في «المخفيات»');
  }

  Widget _circle(BuildContext context, IconData icon, VoidCallback onTap) => Material(
        color: C.bar(context),
        shape: const CircleBorder(),
        elevation: 3,
        shadowColor: Colors.black26,
        child: InkWell(customBorder: const CircleBorder(), onTap: onTap, child: SizedBox(width: 52, height: 52, child: Icon(icon, color: C.ink(context)))),
      );

  void _verseActions(BuildContext context, List<String> line, [int verse = 0]) {
    showGlassSheet(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Padding(padding: const EdgeInsets.fromLTRB(22, 0, 22, 12), child: VerseLines(line, size: 21)),
          if (verse > 0 && Cloud.i.canVerseNotes)
            ListTile(
              leading: const Icon(Icons.spellcheck_rounded),
              title: const Text('غريب الألفاظ والنطق على الوزن'),
              subtitle: const Text('تكتب معاني الكلمات الغريبة، وكيف يُنطق البيت'),
              onTap: () {
                Navigator.pop(c);
                editVerseNotes(context, 'p:${p.id}', verse, line);
              },
            ),
          ListTile(
            leading: const Icon(Icons.translate_rounded),
            title: const Text('معاني كلمات البيت'),
            onTap: () {
              Navigator.pop(c);
              wordMeanings(context, line);
            },
          ),
          if (p.lines.length > 1)
            ListTile(
              leading: const Icon(Icons.copy_all_rounded),
              title: Text('نسخ المقطع كاملاً (${Ar.verses(p.lines.length)})'),
              onTap: () {
                Navigator.pop(c);
                copySheet(context, p.shown, of: p);
              },
            ),
          ListTile(
            leading: const Icon(Icons.copy_rounded),
            title: const Text('نسخ هذا البيت وحده'),
            onTap: () {
              Navigator.pop(c);
              copySheet(context, [line], of: p);
            },
          ),
          ListTile(
            leading: const Icon(Icons.format_quote_rounded),
            title: const Text('اقتبسه في صفحتي'),
            onTap: () {
              Navigator.pop(c);
              quoteSheet(context, p, p.lines.indexWhere((l) => l[0] == line[0]));
            },
          ),
          if (Forum.i.visible)
            ListTile(
              leading: const Icon(Icons.forum_outlined),
              title: const Text('أرسله إلى المنتدى'),
              onTap: () {
                Navigator.pop(c);
                final i = p.lines.indexWhere((l) => l[0] == line[0]);
                if (i >= 0) Navigator.of(context).push(MaterialPageRoute(builder: (_) => ForumScreen(poem: p, verse: i)));
              },
            ),
          ListTile(
            leading: const Icon(Icons.image_outlined),
            title: const Text('مشاركة البيت صورة'),
            onTap: () {
              Navigator.pop(c);
              shareSheet(context, p, line);
            },
          ),
          ListTile(
            leading: const Icon(Icons.rule_rounded),
            title: const Row(mainAxisSize: MainAxisSize.min, children: [Text('خطأ في هذا البيت؟'), NewTag('fixverse')]),
            subtitle: const Text('أرسل التصحيح، فيصل إلى مشرف التحرير'),
            onTap: () {
              Navigator.pop(c);
              suggest(context, 'تصحيح في المقطع رقم ${p.id} (${p.poet})، البيت «${line.join(' … ')}»:\n', poem: p.id);
            },
          ),
          ListTile(
            leading: const Icon(Icons.fullscreen_rounded),
            title: const Row(mainAxisSize: MainAxisSize.min, children: [Text('اعرضه بخط كبير'), NewTag('big')]),
            subtitle: const Text('على الشاشة كلها، للإلقاء أو التصوير'),
            onTap: () {
              Navigator.pop(c);
              Navigator.of(context).push(MaterialPageRoute(builder: (_) => BigVerseScreen(lines: [line], poet: p.unattributed ? '' : p.poet)));
            },
          ),
          if (Cloud.i.modCan('أشهر الأبيات') && !p.unattributed)
            Builder(builder: (_) {
              final v = p.lines.indexWhere((l) => l[0] == line[0]) + 1;
              final on = Store.i.famous.contains('p:${p.id}:$v');
              return ListTile(
                leading: Icon(on ? Icons.military_tech_rounded : Icons.military_tech_outlined, color: const Color(0xFFB8860B)),
                title: Text(on ? 'انزع علامة «أشهر أبياته»' : 'علّمه «أشهر أبيات الشاعر»'),
                subtitle: const Text('يتقدّم صفحة الشاعر، وعليه علامة صغيرة في كل مكان'),
                onTap: () {
                  Navigator.pop(c);
                  if (v > 0) Store.i.toggleFamous('p:${p.id}:$v');
                },
              );
            }),
          ListTile(
            leading: const Icon(Icons.bookmark_add_outlined),
            title: const Text('حفظ في مجموعة'),
            onTap: () {
              Navigator.pop(c);
              collectionSheet(context, p);
            },
          ),
        ]),
      ),
    );
  }

  /// The ⋯ menu: a card that opens in place, under the button.
  void _more(BuildContext context) {
    HapticFeedback.selectionClick();
    final liked = Store.i.liked(p.id);
    final note = Store.i.noteOf(p.id);
    final cols = Store.i.collections.keys.toList();
    showGeneralDialog(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'إغلاق',
      barrierColor: Colors.black.withValues(alpha: 0.18),
      transitionDuration: const Duration(milliseconds: 260),
      pageBuilder: (_, __, ___) => const SizedBox.shrink(),
      transitionBuilder: (c, anim, _, __) {
        final t = Curves.easeOutBack.transform(anim.value);
        Widget row(IconData icon, String text, VoidCallback onTap, {Color? color, bool faint = false}) => InkWell(
              onTap: () {
                Navigator.pop(c);
                onTap();
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 13),
                child: Row(children: [
                  Icon(icon, size: 24, color: color ?? (faint ? C.muted(c) : C.ink(c))),
                  const SizedBox(width: 14),
                  Expanded(child: Text(text, style: TextStyle(fontSize: 17, height: 1.35, color: color ?? (faint ? C.muted(c) : C.ink(c))))),
                ]),
              ),
            );
        Widget line() => Divider(height: 14, indent: 20, endIndent: 20, color: C.line(c));
        return SafeArea(
          child: Align(
            alignment: AlignmentDirectional.topEnd,
            child: Padding(
              padding: const EdgeInsetsDirectional.only(top: 62, end: 14, start: 60),
              child: Opacity(
                opacity: anim.value.clamp(0.0, 1.0),
                child: Transform.scale(
                  scale: 0.7 + 0.3 * t,
                  alignment: AlignmentDirectional.topEnd.resolve(Directionality.of(c)),
                  child: Material(
                    color: C.bar(c),
                    elevation: 18,
                    shadowColor: Colors.black38,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(30), side: BorderSide(color: C.line(c))),
                    clipBehavior: Clip.antiAlias,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 330),
                      child: SingleChildScrollView(
                        padding: pagePad(context, const EdgeInsets.symmetric(vertical: 10)),
                        child: Column(mainAxisSize: MainAxisSize.min, children: [
                          row(Icons.copy_all_rounded, 'نسخ المقطع كاملاً', () => copySheet(context, p.shown, of: p)),
                          row(Icons.check_circle_outline_rounded, 'تحديد الأبيات', () => toast(context, 'اضغط مطوّلاً على كل بيت تريده، ثم زر المشاركة أسفل الشاشة')),
                          row(Icons.image_outlined, 'مشاركة صورة', () => shareSheet(context, p, p.firstVerse)),
                          row(Icons.link_rounded, 'مشاركة الرابط', () => Share.share('${formatVerses(p.shown, mark: !Cloud.i.noMark)}\n\n${poemLink(p)}')),
                          line(),
                          row(Icons.edit_note_rounded, note.isEmpty ? 'إضافة ملاحظة على المقطع' : 'ملاحظتك على المقطع', () => _note(context)),
                          if (cols.isEmpty)
                            row(Icons.create_new_folder_outlined, 'لا مجموعات بعد. أنشئ واحدة', () => collectionSheet(context, p), faint: true)
                          else
                            row(Icons.bookmark_add_outlined, 'حفظ في مجموعة', () => collectionSheet(context, p)),
                          row(Icons.school_outlined, 'احفظه غيباً', () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => MemorizeScreen(poem: p)))),
                          if (Voices.available) row(Icons.mic_none_rounded, 'سجّل إلقاءك لهذه الأبيات', () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => VoiceRecordScreen(voiceKey: 'p${p.id}', title: p.lines.first.first, poet: p.poet, lines: p.lines)))),
                          row(Icons.menu_book_outlined, Cloud.i.hasTitle('الشارح') ? 'شروح القرّاء، واكتب شرحك' : 'شروح القرّاء', () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => PoemSharhScreen(poem: p)))),
                          if (Cloud.i.hasTitle('المشكِّل')) row(Icons.spellcheck_rounded, 'اقترح ضبطاً للتشكيل', () => reportDialog(context, 'ضبط التشكيل', 'المقطع رقم ${p.id}')),
                          if (Cloud.i.hasTitle('الموثِّق')) row(Icons.source_outlined, 'أضف مصدر البيت', () => reportDialog(context, 'مصدر البيت', 'المقطع رقم ${p.id}')),
                          if (Cloud.i.hasTitle('المحرّر')) row(Icons.edit_note_rounded, 'اقترح تصحيحاً للنص', () => reportDialog(context, 'تصحيح النص', 'المقطع رقم ${p.id}')),
                          line(),
                          if (liked)
                            row(Icons.remove_circle_outline_rounded, 'إزالة من الإعجاب', () => Store.i.toggleLike(p.id), color: const Color(0xFFD9534F))
                          else
                            row(Icons.thumb_up_alt_outlined, 'أعجبني', () => Store.i.toggleLike(p.id)),
                          line(),
                          row(Icons.rule_rounded, 'اقترح تصحيحاً', () => suggest(context, 'تصحيح في المقطع رقم ${p.id} (${p.poet}):\n', poem: p.id)),
                        ]),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  void _note(BuildContext context) {
    final c = TextEditingController(text: Store.i.noteOf(p.id));
    showGlassSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (b) => Padding(
        padding: EdgeInsets.fromLTRB(18, 0, 18, 18 + MediaQuery.viewInsetsOf(b).bottom),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('ملاحظتك على المقطع', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: C.ink(b))),
          const SizedBox(height: 4),
          Text('لا يراها غيرك، وتبقى في جوالك.', style: TextStyle(color: C.muted(b))),
          const SizedBox(height: 10),
          TextField(
            controller: c,
            autofocus: true,
            minLines: 3,
            maxLines: 7,
            decoration: InputDecoration(filled: true, fillColor: C.card(b), border: OutlineInputBorder(borderRadius: BorderRadius.circular(14))),
          ),
          const SizedBox(height: 10),
          FilledButton(
            onPressed: () {
              Store.i.setNote(p.id, c.text);
              Navigator.pop(b);
            },
            child: const Text('حفظ'),
          ),
        ]),
      ),
    );
  }

  void _font(BuildContext context) {
    showGlassSheet(
      context: context,
      showDragHandle: true,
      builder: (c) => ListenableBuilder(
        listenable: Store.i,
        builder: (c, _) => Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 34),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Row(children: [
              const Text('حجم الخط', style: TextStyle(fontSize: 16)),
              Expanded(
                child: Slider(value: Store.i.fontScale, min: 0.8, max: 1.5, divisions: 7, onChanged: Store.i.setFontScale),
              ),
            ]),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('إظهار التشكيل'),
              value: Store.i.tashkeel,
              onChanged: Store.i.setTashkeel,
            ),
          ]),
        ),
      ),
    );
  }
}

/// يعرض لكل بيت زرّ «اشرح البيت» يطلب الشرح من الذكاء الاصطناعي (فايربيس).
void explainSheet(BuildContext context, Poem p) {
  showGlassSheet(
    context: context,
    isScrollControlled: true,
    builder: (b) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 14, 18, 18),
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Text('شرح الأبيات', textAlign: TextAlign.center, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            Text('شرح آلي تحت مراجعة المطوّر', textAlign: TextAlign.center, style: TextStyle(fontSize: 13, color: C.muted(b))),
            const SizedBox(height: 12),
            for (var i = 0; i < p.lines.length; i++)
              _ExplainRow(id: '${p.id}:$i', verse: p.lines[i]),
          ]),
        ),
      ),
    ),
  );
}

class _ExplainRow extends StatefulWidget {
  const _ExplainRow({required this.id, required this.verse});
  final String id;
  final List<String> verse;
  @override
  State<_ExplainRow> createState() => _ExplainRowState();
}

class _ExplainRowState extends State<_ExplainRow> {
  bool _busy = false;
  String? _text;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    Explain.saved(widget.id).then((t) {
      if (mounted && t != null) setState(() => _text = t);
    });
  }

  Future<void> _ask() async {
    setState(() {
      _busy = true;
      _failed = false;
    });
    final r = await Explain.verse(widget.id, widget.verse);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _text = r;
      _failed = r == null;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(widget.verse.join('   '), style: const TextStyle(fontSize: 16, height: 1.8)),
        const SizedBox(height: 6),
        if (_text == null)
          OutlinedButton.icon(
            onPressed: _busy ? null : _ask,
            icon: _busy
                ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.lightbulb_rounded),
            label: Text(_busy ? 'جارٍ الشرح…' : 'اشرح البيت'),
          ),
        if (_failed)
          Text('تعذّر الشرح الآن، حاول لاحقاً.', style: TextStyle(color: C.muted(context))),
        if (_text != null)
          Text(_text!, style: const TextStyle(fontSize: 16, height: 1.8)),
      ]),
    );
  }
}

void _soon(BuildContext context, String text) {
  showGlassSheet(
    context: context,
    showDragHandle: true,
    builder: (_) => Padding(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 40),
      child: Text(text, style: const TextStyle(fontSize: 17, height: 1.7)),
    ),
  );
}

/// Send a suggestion or a correction to the developer from inside the app: it reaches his messages.
void suggest(BuildContext context, String start, {int? poem}) {
  final isVerse = start.startsWith('اقتراح');
  final text = TextEditingController();
  final poet = TextEditingController();
  var sending = false;
  showGlassSheet(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (sheet) => StatefulBuilder(
      builder: (sheet, setSheet) {
        final q = Ar.plain(poet.text.trim());
        final names = !isVerse || q.length < 2
            ? const <String>[]
            : [for (final x in Library.poets) if (Ar.plain(x.name).contains(q) && x.name != poet.text.trim()) x.name].take(6).toList();
        return Padding(
          padding: EdgeInsets.fromLTRB(20, 0, 20, MediaQuery.of(sheet).viewInsets.bottom + 24),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(isVerse ? 'اقترح بيتاً أو قصيدة' : 'اقترح تصحيحاً', style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            Text(isVerse ? 'اكتب الأبيات مشكولة ما أمكن، واسم شاعرها. تصل إلى المطوّر داخل التطبيق.' : 'اكتب البيت كما تراه صحيحاً، أو ما رأيته من خطأ في النص أو التشكيل أو اسم الشاعر. يصل إلى المطوّر داخل التطبيق.',
                style: TextStyle(fontSize: 14.5, height: 1.6, color: C.muted(context))),
            const SizedBox(height: 12),
            if (isVerse) ...[
              TextField(
                controller: poet,
                onChanged: (_) => setSheet(() {}),
                decoration: const InputDecoration(labelText: 'اسم الشاعر', border: OutlineInputBorder()),
              ),
              if (names.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Wrap(spacing: 6, runSpacing: 6, children: [
                    for (final n in names)
                      ActionChip(
                        label: Text(n),
                        onPressed: () => setSheet(() {
                          poet.text = n;
                        }),
                      ),
                  ]),
                ),
              const SizedBox(height: 10),
            ],
            TextField(
              controller: text,
              minLines: 3,
              maxLines: 8,
              maxLength: 1500,
              decoration: InputDecoration(labelText: isVerse ? 'الأبيات' : 'التصحيح', alignLabelWithHint: true, border: const OutlineInputBorder()),
            ),
            const SizedBox(height: 6),
            FilledButton(
              onPressed: sending
                  ? null
                  : () async {
                      if (text.text.trim().isEmpty) {
                        toast(context, isVerse ? 'اكتب الأبيات أولاً.' : 'اكتب التصحيح أولاً.');
                        return;
                      }
                      setSheet(() => sending = true);
                      final body = isVerse ? 'اقتراح بيت أو قصيدة\nالشاعر: ${poet.text.trim().isEmpty ? 'لم يُذكر' : poet.text.trim()}\n\n${text.text.trim()}' : '$start${text.text.trim()}';
                      final err = await Cloud.i.sendMessage(body, kind: isVerse ? 'suggest' : 'fix', extra: poem == null ? null : {'poem': poem});
                      if (!sheet.mounted) return;
                      if (err == null) {
                        Navigator.pop(sheet);
                        if (context.mounted) toast(context, 'وصل إلى المطوّر. جزاك الله خيراً.');
                      } else {
                        setSheet(() => sending = false);
                        if (context.mounted) toast(context, err);
                      }
                    },
              child: Text(sending ? 'يُرسل…' : 'إرسال'),
            ),
            if (isVerse)
              TextButton(
                onPressed: () {
                  Navigator.pop(sheet);
                  push(context, const SuggestedScreen());
                },
                child: const Text('الأبيات المقترحة: ما قُبل من اقتراحات القرّاء'),
              ),
          ]),
        );
      },
    ),
  );
}

void collectionSheet(BuildContext context, Poem p) {
  showGlassSheet(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (c) => ListenableBuilder(
      listenable: Store.i,
      builder: (c, _) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Text('حفظ في مجموعة', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          for (final name in Store.i.collections.keys)
            CheckboxListTile(
              title: Text(name),
              subtitle: Text(Ar.selections(Store.i.collections[name]!.length)),
              value: Store.i.collections[name]!.contains(p.id),
              onChanged: (_) => Store.i.toggleIn(name, p.id),
            ),
          ListTile(
            leading: const Icon(Icons.add_rounded),
            title: const Text('مجموعة جديدة'),
            onTap: () async {
              final name = await askName(c, 'اسم المجموعة', 'مثلاً: أبيات الحكمة');
              if (name != null && !Store.i.canCreateCollection) {
                if (context.mounted) toast(context, Store.i.plusVisible ? 'المجاني مجموعتان، وفي كل واحدة ٦٠٠ مقطع. المشترك بلا حد.' : 'الحد مجموعتان، وفي كل واحدة ٦٠٠ مقطع.');
              } else if (name != null) {
                Store.i.createCollection(name);
                Store.i.toggleIn(name, p.id);
              }
            },
          ),
          const SizedBox(height: 12),
        ]),
      ),
    ),
  );
}

Future<String?> askName(BuildContext context, String title, String hint) {
  final ctl = TextEditingController();
  return showDialog<String>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(title),
      content: TextField(controller: ctl, autofocus: true, decoration: InputDecoration(hintText: hint)),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c), child: const Text('إلغاء')),
        FilledButton(
          onPressed: () => Navigator.pop(c, ctl.text.trim().isEmpty ? null : ctl.text.trim()),
          child: const Text('حفظ'),
        ),
      ],
    ),
  );
}

// ---------------------------------------------------------------- sharing

class _Style {
  final String name;
  final Color bg, ink, mark;
  const _Style(this.name, this.bg, this.ink, this.mark);
}

const _styles = [
  _Style('ورق', Color(0xFFF7F4EE), Color(0xFF1E1B16), Color(0xFF8C4A2F)),
  _Style('ليل', Color(0xFF15181F), Color(0xFFF1EBDF), Color(0xFFD9B26A)),
  _Style('زمرد', Color(0xFF123B33), Color(0xFFF4EFE3), Color(0xFFE2C27A)),
  _Style('عقيق', Color(0xFF5B1F1F), Color(0xFFF7EDE3), Color(0xFFF0C48A)),
  _Style('شفق', Color(0xFF3B2A4A), Color(0xFFF6EEF8), Color(0xFFE8B4C8)),
  _Style('بحري', Color(0xFF0E2A3A), Color(0xFFEAF3F6), Color(0xFF8FD3E0)),
  _Style('زيتوني', Color(0xFF26301F), Color(0xFFF2F0E4), Color(0xFFC9B77A)),
  _Style('نيلي', Color(0xFF1B2140), Color(0xFFEEF0FA), Color(0xFFB7BEE8)),
  _Style('أبيض', Color(0xFFFFFFFF), Color(0xFF111111), Color(0xFF555555)),
  _Style('بيج', Color(0xFFC8B89A), Color(0xFF1B2A8C), Color(0xFF1B2A8C)),
  _Style('أسود', Color(0xFF0B0B0D), Color(0xFFFFFFFF), Color(0xFFBDBDBD)),
];

void shareSheet(BuildContext context, Poem p, List<String> line) => shareLines(context, p, [line]);

void shareLines(BuildContext context, Poem p, List<List<String>> lines) {
  Navigator.of(context).push(MaterialPageRoute(fullscreenDialog: true, builder: (_) => ShareCardScreen(poem: p, lines: lines)));
}

class ShareCardScreen extends StatefulWidget {
  final Poem poem;
  final List<List<String>> lines;
  const ShareCardScreen({super.key, required this.poem, required this.lines});
  @override
  State<ShareCardScreen> createState() => _ShareCardScreenState();
}

/// Shapes of the card: (name, width ÷ height).
const _cardShapes = [('مربع', 1.0), ('ستوري', 9 / 16), ('طولي', 4 / 5), ('A4', 1 / 1.414), ('أفقي', 1102 / 573)];

/// Colors offered for the verse text; null = the theme's own color.
const _inkChoices = <Color?>[null, Color(0xFF1B1B1B), Color(0xFF4A2C1A), Color(0xFF0F3D2E), Color(0xFF1B2A5C), Color(0xFF5C1A1A), Color(0xFF8A6A2E), Color(0xFFFFFFFF)];

/// Fonts of the card: (name, family in pubspec).
const _cardFonts = [('أميري', 'Amiri'), ('رقعة', 'ArefRuqaa'), ('نستعليق', 'NotoNastaliq'), ('كوفي', 'ReemKufi')];

/// Removes the tashkeel (harakat) from a text.
String plainText(String t) => t.replaceAll(RegExp('[\\u064B-\\u065F\\u0670]'), '');

class _ShareCardScreenState extends State<ShareCardScreen> {
  final _key = GlobalKey();
  int style = _styles.indexWhere((x) => x.name == 'ليل');
  int shape = 4; // أفقي
  int font = 1; // رقعة
  Color? inkColor; // null = the style's own text color
  Offset _off = Offset.zero; // dragged position of the verse, as a fraction of the card
  Size _box = Size.zero;
  bool tashkeel = true;
  bool frame = true;
  bool busy = false;
  bool shared = false; // the move arrows disappear after sharing

  Future<void> _share() async {
    setState(() => busy = true);
    try {
      final b = _key.currentContext!.findRenderObject() as RenderRepaintBoundary;
      final img = await b.toImage(pixelRatio: 3);
      final data = await img.toByteData(format: ui.ImageByteFormat.png);
      final bytes = data!.buffer.asUint8List();
      await Share.shareXFiles(
        [XFile.fromData(bytes, mimeType: 'image/png', name: 'muntaqayat-${widget.poem.id}.png')],
        text: '${widget.poem.poet} — منتقيات الشعر\n${poemLink(widget.poem)}',
      );
      if (mounted) setState(() => shared = true);
    } catch (e) {
      if (mounted) toast(context, 'تعذّرت المشاركة');
    }
    if (mounted) setState(() => busy = false);
  }

  String _t(String x) => tashkeel ? x : plainText(x);

  @override
  Widget build(BuildContext context) {
    final s = _styles[style];
    final ratio = _cardShapes[shape].$2;
    final count = widget.lines.length;
    final many = count > 2;
    final size = count == 1 ? 34.0 : count == 2 ? 30.0 : count == 3 ? 26.0 : 20.0;
    final canMove = !many;
    final fam = _cardFonts[font].$2;
    final lastVerse = count - 1;
    // the verses in the layout of the copied text: first hemistich, second indented, «..» between verses
    final verses = <Widget>[];
    for (var vi = 0; vi <= lastVerse; vi++) {
      final line = widget.lines[vi];
      verses.add(Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        for (var hi = 0; hi < line.length; hi++)
          Padding(
            padding: EdgeInsetsDirectional.only(start: hi == 1 ? size * 2 : 0, top: 4, bottom: 4),
            child: Text(_t(line[hi].trim()),
                textAlign: TextAlign.start,
                style: TextStyle(fontFamily: fam, fontSize: size, height: 1.7, fontWeight: FontWeight.w700, color: inkColor ?? s.ink)),
          ),
      ]));
      if (vi < lastVerse) {
        // On the picture the verses are parted by space only; the copied text keeps its «..».
        verses.add(SizedBox(height: size * 0.6));
      }
    }
    return Scaffold(
      appBar: AppBar(title: const Text('مشاركة صورة')),
      body: ListView(padding: pagePad(context, const EdgeInsets.all(18)), children: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: AspectRatio(
              aspectRatio: ratio,
              child: Stack(children: [
                Positioned.fill(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onPanUpdate: canMove
                        ? (d) {
                            if (_box.isEmpty) return;
                            setState(() => _off = Offset(0, (_off.dy + d.delta.dy / _box.height).clamp(-0.5, 0.5)));
                          }
                        : null,
                    child: RepaintBoundary(
                      key: _key,
                      child: Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(color: s.bg, borderRadius: BorderRadius.circular(24)),
                        child: Container(
                          // a clip needs a decoration to follow: without the frame there is none to clip to
                          clipBehavior: frame ? Clip.hardEdge : Clip.none,
                          decoration: frame
                              ? BoxDecoration(border: Border.all(color: s.mark, width: 1.4), borderRadius: BorderRadius.circular(18))
                              : null,
                          padding: const EdgeInsets.all(6),
                          child: Container(
                            decoration: frame
                                ? BoxDecoration(border: Border.all(color: s.mark.withValues(alpha: 0.35), width: 0.8), borderRadius: BorderRadius.circular(14))
                                : null,
                            padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 22),
                            child: LayoutBuilder(
                              builder: (context, c) {
                                _box = Size(c.maxWidth, c.maxHeight);
                                return SizedBox(
                                  width: c.maxWidth,
                                  height: c.maxHeight,
                                  child: Transform.translate(
                                    offset: Offset(_off.dx * c.maxWidth, _off.dy * c.maxHeight),
                                    child: FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: IntrinsicWidth(
                                        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
                                          ...verses,
                                          const SizedBox(height: 14),
                                          // the poet's name and the app mark side by side, small and elegant
                                          Row(mainAxisAlignment: MainAxisAlignment.start, children: [
                                            Text(widget.poem.poet,
                                                style: TextStyle(fontFamily: fam, fontSize: 13, fontWeight: FontWeight.w700, color: s.mark)),
                                            const SizedBox(width: 10),
                                            Container(
                                              width: 34,
                                              height: 34,
                                              alignment: Alignment.center,
                                              decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: s.mark, width: 1)),
                                              child: Text('منتقيات\nالشعر',
                                                  textAlign: TextAlign.center,
                                                  style: TextStyle(fontFamily: verseFont, fontSize: 7.5, height: 1.2, fontWeight: FontWeight.w700, color: s.mark)),
                                            ),
                                          ]),
                                        ]),
                                      ),
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                if (canMove && !shared) ...[
                  Positioned(top: 4, left: 0, right: 0, child: Icon(Icons.keyboard_arrow_up_rounded, size: 34, color: s.mark.withValues(alpha: 0.7))),
                  Positioned(bottom: 4, left: 0, right: 0, child: Icon(Icons.keyboard_arrow_down_rounded, size: 34, color: s.mark.withValues(alpha: 0.7))),
                ],
              ]),
            ),
          ),
        ),
        const SizedBox(height: 20),
        Wrap(alignment: WrapAlignment.center, spacing: 10, runSpacing: 8, children: [
          for (var i = 0; i < _cardShapes.length; i++)
            ChoiceChip(label: Text(_cardShapes[i].$1), selected: shape == i, onSelected: (_) => setState(() => shape = i)),
        ]),
        const SizedBox(height: 14),
        Wrap(alignment: WrapAlignment.center, spacing: 10, runSpacing: 8, children: [
          for (var i = 0; i < _cardFonts.length; i++)
            ChoiceChip(label: Text(_cardFonts[i].$1), selected: font == i, onSelected: (_) => setState(() => font = i)),
        ]),
        const SizedBox(height: 14),
        Wrap(alignment: WrapAlignment.center, spacing: 10, runSpacing: 8, children: [
          for (var i = 0; i < _styles.length; i++)
            ChoiceChip(
              label: Text(_styles[i].name),
              selected: style == i,
              avatar: CircleAvatar(backgroundColor: _styles[i].bg, radius: 9),
              onSelected: (_) => setState(() => style = i),
            ),
        ]),
        const SizedBox(height: 14),
        const Text('لون الخط', textAlign: TextAlign.center),
        const SizedBox(height: 8),
        Wrap(alignment: WrapAlignment.center, spacing: 12, runSpacing: 10, children: [
          for (final c in _inkChoices)
            GestureDetector(
              onTap: () => setState(() => inkColor = c),
              child: Container(
                width: 34,
                height: 34,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: c ?? _styles[style].ink,
                  border: Border.all(
                    color: inkColor == c ? const Color(0xFFB3261E) : const Color(0xFFBDBDBD),
                    width: inkColor == c ? 2.4 : 1,
                  ),
                ),
                child: c == null ? const Text('أ', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700)) : null,
              ),
            ),
        ]),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('التشكيل'),
          subtitle: const Text('أطفئه لعرض البيت بدون حركات'),
          value: tashkeel,
          onChanged: (v) => setState(() => tashkeel = v),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('الإطار'),
          value: frame,
          onChanged: (v) => setState(() => frame = v),
        ),
        const SizedBox(height: 10),
        FilledButton.icon(
          style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 16)),
          onPressed: busy ? null : _share,
          icon: const Icon(Icons.ios_share_rounded),
          label: Text(busy ? 'جارٍ التجهيز…' : 'مشاركة', style: const TextStyle(fontSize: 17)),
        ),
      ]),
    );
  }
}

// ---------------------------------------------------------------- memorizing

/// Hides the second hemistich until the reader taps it.
class MemorizeScreen extends StatefulWidget {
  final Poem poem;
  const MemorizeScreen({super.key, required this.poem});
  @override
  State<MemorizeScreen> createState() => _MemorizeScreenState();
}

class _MemorizeScreenState extends State<MemorizeScreen> {
  final shown = <int>{};
  @override
  Widget build(BuildContext context) {
    final lines = widget.poem.lines;
    return Scaffold(
      appBar: AppBar(title: const Text('وضع الحفظ')),
      body: ListView(padding: pagePad(context, const EdgeInsets.fromLTRB(18, 0, 18, 40)), children: [
        Text('اقرأ الشطر الأول وحاول تذكّر الثاني، ثم اضغط عليه لتراه.', style: TextStyle(fontSize: 15, color: C.muted(context), height: 1.6)),
        const SizedBox(height: 14),
        for (var i = 0; i < lines.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 18),
            child: lines[i].length < 2
                ? VerseLines(lines[i], size: 24)
                : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Text(Store.i.show(lines[i][0]), style: TextStyle(fontFamily: verseFont, fontSize: 24 * Store.i.fontScale, height: 1.9)),
                    GestureDetector(
                      onTap: () => setState(() => shown.contains(i) ? shown.remove(i) : shown.add(i)),
                      child: Padding(
                        padding: const EdgeInsetsDirectional.only(start: 38),
                        child: shown.contains(i)
                            ? Text(Store.i.show(lines[i][1]), style: TextStyle(fontFamily: verseFont, fontSize: 24 * Store.i.fontScale, height: 1.9, color: C.accent(context)))
                            : Container(
                                height: 44,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(color: C.soft(context), borderRadius: BorderRadius.circular(14)),
                                child: Text('اضغط لإظهار الشطر الثاني', style: TextStyle(color: C.muted(context))),
                              ),
                      ),
                    ),
                  ]),
          ),
        OutlinedButton(
          onPressed: () => setState(() => shown.length == lines.length ? shown.clear() : shown.addAll(List.generate(lines.length, (i) => i))),
          child: Text(shown.length == lines.length ? 'إخفاء الكل' : 'إظهار الكل'),
        ),
      ]),
    );
  }
}

/// Settings → «إزالة الإضافات»: shows a sample verse with the closing mark.
/// Only subscribers can switch the mark off; others are sent to the subscription.
class RemoveMarkScreen extends StatelessWidget {
  const RemoveMarkScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final candidates = Library.poems.where((p) => p.lines.isNotEmpty && p.lines.first.length > 1).toList();
    final sample = candidates.isEmpty ? null : candidates.first;
    final lines = sample == null ? const <List<String>>[] : [sample.lines.first];
    return ListenableBuilder(
      listenable: Cloud.i,
      builder: (context, _) {
        final plus = Cloud.i.plus;
        return Scaffold(
          appBar: AppBar(title: const Text('إزالة الإضافات')),
          body: ListView(padding: pagePad(context, const EdgeInsets.all(16)), children: [
            Text('عند النسخ تُضاف الفاصلة والنقطة والريشة في آخر النص، كما في المثال.',
                style: TextStyle(fontSize: 15, color: C.ink(context))),
            const SizedBox(height: 12),
            if (lines.isNotEmpty)
              SoftCard(
                padding: const EdgeInsets.all(14),
                child: SelectableText(formatVerses(lines, mark: true), style: const TextStyle(fontSize: 20, height: 1.8)),
              ),
            const SizedBox(height: 10),
            ListenableBuilder(
              listenable: Store.i,
              builder: (context, _) => SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('نسخ اسم الشاعر وسنة وفاته'),
                subtitle: Text(sample == null || poetLine(sample.poet, sample.death).isEmpty
                    ? 'يُكتب تحت البيت المنسوخ اسم شاعره وسنة وفاته'
                    : 'يُكتب تحت البيت المنسوخ: ${poetLine(sample.poet, sample.death)}'),
                value: Store.i.copyPoet,
                onChanged: Store.i.setCopyPoet,
              ),
            ),
            const SizedBox(height: 6),
            if (plus)
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('إزالة الفاصلة والنقطة والريشة'),
                subtitle: const Text('للمشترك فقط'),
                value: Cloud.i.noMark,
                onChanged: (v) async {
                  final ok = await Cloud.i.setNoMark(v);
                  if (context.mounted) toast(context, ok ? 'تم الحفظ' : 'تعذّر الحفظ، تحقّق من الإنترنت');
                },
              )
            else
              FilledButton(
                onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const PlusScreen())),
                child: const Text('اشترك لإزالتها'),
              ),
          ]),
        );
      },
    );
  }
}

/// Under a verse: its hard words, each a small chip that tells its meaning, and how the verse is read on
/// its meter. Written by the developer or a supervisor given «غريب الألفاظ»; nothing when the verse has none.
class VerseNotes extends StatelessWidget {
  final String piece;
  final int verse;
  const VerseNotes(this.piece, this.verse, {super.key});

  @override
  Widget build(BuildContext context) {
    final n = Store.i.verseNote(piece, verse);
    final words = [for (final x in n['g'] as List? ?? const []) if (x is List && x.isNotEmpty) ['${x.first}', x.length > 1 ? '${x[1]}' : '']];
    final say = '${n['w'] ?? ''}';
    if (words.isEmpty && say.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (words.isNotEmpty)
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final w in words)
              InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () => showDialog(
                  context: context,
                  builder: (d) => AlertDialog(
                    title: Text(w[0], style: const TextStyle(fontFamily: verseFont, fontSize: 24)),
                    content: Text(w[1].isEmpty ? 'لم يُكتب معناها بعد.' : w[1], style: const TextStyle(fontSize: 17, height: 1.7)),
                    actions: [TextButton(onPressed: () => Navigator.pop(d), child: const Text('حسناً'))],
                  ),
                ),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(color: C.accent(context).withValues(alpha: 0.08), borderRadius: BorderRadius.circular(14), border: Border.all(color: C.accent(context).withValues(alpha: 0.3))),
                  child: Text.rich(TextSpan(children: [
                    TextSpan(text: w[0], style: TextStyle(fontFamily: verseFont, fontSize: 16, fontWeight: FontWeight.w700, color: C.accent(context))),
                    if (w[1].isNotEmpty) TextSpan(text: '  ${w[1].length > 34 ? '${w[1].substring(0, 34)}…' : w[1]}', style: TextStyle(fontSize: 13, color: C.ink(context))),
                  ])),
                ),
              ),
          ]),
        if (say.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text.rich(TextSpan(children: [
              TextSpan(text: 'يُنطق على الوزن: ', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: C.muted(context))),
              TextSpan(text: say, style: TextStyle(fontFamily: verseFont, fontSize: 17, color: C.ink(context))),
            ])),
          ),
      ]),
    );
  }
}

/// The editor of a verse's notes: hard words with their meanings, and its reading on the meter.
Future<void> editVerseNotes(BuildContext context, String piece, int verse, List<String> line) async {
  final n = Store.i.verseNote(piece, verse);
  final rows = <(TextEditingController, TextEditingController)>[
    for (final x in n['g'] as List? ?? const [])
      if (x is List && x.isNotEmpty) (TextEditingController(text: '${x.first}'), TextEditingController(text: x.length > 1 ? '${x[1]}' : '')),
  ];
  if (rows.isEmpty) rows.add((TextEditingController(), TextEditingController()));
  final say = TextEditingController(text: '${n['w'] ?? ''}');
  final r = await showGlassSheet<String>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (c) => StatefulBuilder(
      builder: (c, set) => Padding(
        padding: EdgeInsets.fromLTRB(18, 0, 18, MediaQuery.viewInsetsOf(c).bottom + 20),
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            VerseLines(line, size: 20),
            const SizedBox(height: 10),
            Text('غريب الألفاظ', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: C.accent(c))),
            Text('الكلمة كما في البيت، ومعناها. تظهر تحت البيت لكل القرّاء.', style: TextStyle(fontSize: 13, color: C.muted(c))),
            for (var i = 0; i < rows.length; i++)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Row(children: [
                  SizedBox(width: 110, child: TextField(controller: rows[i].$1, style: const TextStyle(fontFamily: verseFont, fontSize: 17), decoration: const InputDecoration(hintText: 'الكلمة', isDense: true))),
                  const SizedBox(width: 8),
                  Expanded(child: TextField(controller: rows[i].$2, minLines: 1, maxLines: 3, decoration: const InputDecoration(hintText: 'معناها', isDense: true))),
                  IconButton(visualDensity: VisualDensity.compact, onPressed: () => set(() => rows.removeAt(i)), icon: const Icon(Icons.close_rounded, size: 18)),
                ]),
              ),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(onPressed: () => set(() => rows.add((TextEditingController(), TextEditingController()))), icon: const Icon(Icons.add_rounded), label: const Text('كلمة أخرى')),
            ),
            const SizedBox(height: 6),
            Text('النطق على الوزن', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: C.accent(c))),
            Text('يُكتب البيت كما يُنطق في العَروض، مثل: «وَمُعْتَرِضُ تْرُكِ عْتِمَادَ مَقَالِهِي».', style: TextStyle(fontSize: 13, color: C.muted(c))),
            Row(children: [
              Expanded(child: TextField(controller: say, minLines: 1, maxLines: 3, style: const TextStyle(fontFamily: verseFont, fontSize: 18), decoration: const InputDecoration(isDense: true))),
              TextButton(onPressed: () => set(() => say.text = line.join('   ')), child: const Text('انسخ البيت')),
            ]),
            const SizedBox(height: 14),
            FilledButton(onPressed: () => Navigator.pop(c, 'save'), child: const Text('احفظ للجميع')),
            if (n.isNotEmpty) TextButton(onPressed: () => Navigator.pop(c, 'clear'), child: const Text('احذف ملاحظات هذا البيت', style: TextStyle(color: Color(0xFFB3261E)))),
          ]),
        ),
      ),
    ),
  );
  if (r == null) return;
  final ok = r == 'clear'
      ? await Cloud.i.setVerseNote(piece, verse)
      : await Cloud.i.setVerseNote(piece, verse, words: [for (final x in rows) [x.$1.text, x.$2.text]], say: say.text);
  if (context.mounted) toast(context, ok ? 'حُفظ، ويراه القرّاء تحت البيت' : 'تعذّر الحفظ. تحقّق من الإنترنت.');
}
