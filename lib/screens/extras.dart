import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data.dart';
import '../main.dart';
import '../ui.dart';
import 'lists.dart';
import 'mutun.dart';
import 'poem.dart';

// ------------------------------------------------------------ أمثال من الشعر

/// Verses that became proverbs, from two classical collections.
class AmthalScreen extends StatefulWidget {
  const AmthalScreen({super.key});
  @override
  State<AmthalScreen> createState() => _AmthalScreenState();
}

class _AmthalScreenState extends State<AmthalScreen> {
  static List<List<dynamic>>? _all; // [poet, first, second, source]
  String q = '';
  String? poet;

  @override
  void initState() {
    super.initState();
    if (_all == null) {
      rootBundle.loadString('assets/data/amthal.json').then((raw) {
        _all = [for (final x in jsonDecode(raw) as List) x as List<dynamic>];
        if (mounted) setState(() {});
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final all = _all;
    if (all == null) return Scaffold(appBar: AppBar(title: const Text('أمثال من الشعر')), body: const Center(child: CircularProgressIndicator()));
    final counts = <String, int>{};
    for (final x in all) {
      final p = x[0] as String;
      if (p.isNotEmpty) counts[p] = (counts[p] ?? 0) + 1;
    }
    final top = counts.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    final nq = Ar.norm(q);
    final rows = [
      for (final x in all)
        if ((poet == null || x[0] == poet) && (nq.isEmpty || Ar.norm('${x[1]} ${x[2]}').contains(nq))) x
    ];
    return Scaffold(
      appBar: AppBar(title: const Text('أمثال من الشعر')),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: TextField(
            onChanged: (v) => setState(() => q = v),
            decoration: InputDecoration(
              hintText: 'ابحث في ${Ar.num(all.length)} بيتاً سائراً',
              prefixIcon: const Icon(Icons.search_rounded),
              filled: true,
              fillColor: C.card(context),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
          child: Text('النص غير مشكول كما في المصدر، وما لم يُذكر قائله كُتب تحته «لم يُنسب في المصدر».', style: TextStyle(fontSize: 12.5, color: C.muted(context))),
        ),
        SizedBox(
          height: 42,
          child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 12), children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 3),
              child: ChoiceChip(label: const Text('الكل'), selected: poet == null, onSelected: (_) => setState(() => poet = null)),
            ),
            for (final e in top.take(40))
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 3),
                child: ChoiceChip(label: Text('${e.key} ${Ar.num(e.value)}'), selected: poet == e.key, onSelected: (_) => setState(() => poet = e.key)),
              ),
          ]),
        ),
        Expanded(
          child: ListView.builder(
            padding: pagePad(context, const EdgeInsets.fromLTRB(14, 10, 14, 40)),
            itemCount: rows.length + 1,
            itemBuilder: (context, i) {
              if (i == 0) {
                return Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Text(
                    'من كتابَي «التمثيل والمحاضرة» للثعالبي و«الأمثال السائرة من شعر المتنبي» للصاحب بن عبّاد، بنصّ المكتبة الشاملة بلا تشكيل. نُقلت آلياً، وقد يقع في نسبة بعضها خطأ.',
                    style: TextStyle(fontSize: 13, height: 1.6, color: C.muted(context)),
                  ),
                );
              }
              final x = rows[i - 1];
              final line = [x[1] as String, x[2] as String];
              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: SoftCard(
                  padding: const EdgeInsets.fromLTRB(14, 10, 4, 8),
                  child: Row(children: [
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        VerseLines(line, size: 22),
                        const SizedBox(height: 4),
                        Text((x[0] as String).isNotEmpty ? x[0] as String : 'لم يُنسب في المصدر', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: (x[0] as String).isNotEmpty ? C.accent(context) : C.muted(context))),
                        if (x.length > 3 && '${x[3]}'.isNotEmpty) Text('${x[3]}', style: TextStyle(fontSize: 12.5, height: 1.5, color: C.muted(context))),
                      ]),
                    ),
                    IconButton(onPressed: () => copySheet(context, [line], poet: x[0] as String), icon: Icon(Icons.copy_rounded, size: 19, color: C.muted(context))),
                    IconButton(
                      onPressed: () => Share.share('${line[0]}\n${line[1]}\n\n${(x[0] as String).isNotEmpty ? x[0] : 'لم يُنسب في المصدر'} — منتقيات الشعر'),
                      icon: Icon(Icons.ios_share_rounded, size: 19, color: C.muted(context)),
                    ),
                  ]),
                ),
              );
            },
          ),
        ),
      ]),
    );
  }
}

// ------------------------------------------------------------ حِكَم قصيرة للحالات

/// One-verse selections, ready to copy or share as a picture.
class HikamScreen extends StatefulWidget {
  const HikamScreen({super.key});
  @override
  State<HikamScreen> createState() => _HikamScreenState();
}

class _HikamScreenState extends State<HikamScreen> {
  late List<Poem> items = Library.poems.where((p) => p.shown.length == 1 && p.shown.first.length == 2).toList()..shuffle();
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: const Text('حِكَم قصيرة للحالات'),
          actions: [IconButton(tooltip: 'غيّر الترتيب', onPressed: () => setState(() => items.shuffle()), icon: const Icon(Icons.shuffle_rounded))],
        ),
        body: ListView.builder(
          padding: pagePad(context, const EdgeInsets.fromLTRB(14, 0, 14, 40)),
          itemCount: items.length + 1,
          itemBuilder: (context, i) {
            if (i == 0) {
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Text('${Ar.verses(items.length)} مفردة، كل بيت قائم بنفسه: انسخه لحالتك أو شاركه صورة.', style: TextStyle(color: C.muted(context))),
              );
            }
            final p = items[i - 1];
            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: SoftCard(
                padding: const EdgeInsets.fromLTRB(14, 10, 4, 6),
                onTap: () => openPoem(context, p),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  VerseLines(p.shown.first, size: 21),
                  Row(children: [
                    Expanded(child: Text('${p.poet} · ${p.chapterName}', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, color: C.accent(context)))),
                    IconButton(tooltip: 'نسخ', onPressed: () => copySheet(context, p.shown, of: p), icon: Icon(Icons.copy_rounded, size: 19, color: C.muted(context))),
                    IconButton(tooltip: 'صورة', onPressed: () => shareSheet(context, p, p.shown.first), icon: Icon(Icons.image_outlined, size: 20, color: C.muted(context))),
                  ]),
                ]),
              ),
            );
          },
        ),
      );
}

// ------------------------------------------------------------ رحلة العصور

int _year(String death) {
  const d = '٠١٢٣٤٥٦٧٨٩';
  final m = RegExp('[٠-٩]+').firstMatch(death);
  if (m == null) return -1;
  return int.parse(m.group(0)!.split('').map((c) => d.indexOf(c)).join());
}

/// A timeline from the Jahiliyya to the modern age, poet by poet.
class ErasJourneyScreen extends StatelessWidget {
  const ErasJourneyScreen({super.key});
  static const about = {
    'جاهلي': 'قبل الإسلام: المعلّقات وشعر الفروسية والحكمة.',
    'مخضرم': 'أدركوا الجاهلية والإسلام.',
    'صدر الإسلام': 'عصر النبوة والخلافة الراشدة.',
    'أموي': '٤١ – ١٣٢هـ: النقائض والغزل العذري.',
    'عباسي': '١٣٢ – ٦٥٦هـ: أزهى عصور الشعر.',
    'أندلسي': 'شعر الأندلس: الطبيعة والحنين ورثاء المدن.',
    'أيوبي': 'القرنان السادس والسابع.',
    'مملوكي': '٦٤٨ – ٩٢٣هـ.',
    'عثماني': 'من القرن العاشر إلى الثالث عشر.',
    'حديث': 'عصر الإحياء وما بعده.',
  };
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('رحلة العصور')),
        body: ListView(padding: pagePad(context, const EdgeInsets.fromLTRB(16, 0, 16, 40)), children: [
          for (final era in Library.eras)
            if (Library.namedPoets.any((p) => p.era == era)) ...[
              Padding(
                padding: const EdgeInsets.only(top: 14, bottom: 6),
                child: Row(children: [
                  Container(width: 16, height: 16, decoration: BoxDecoration(color: C.accent(context), shape: BoxShape.circle)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('العصر ال$era', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: C.ink(context))),
                      Text(about[era] ?? '', style: TextStyle(fontSize: 13.5, color: C.muted(context))),
                    ]),
                  ),
                ]),
              ),
              for (final p in (Library.namedPoets.where((p) => p.era == era).toList()..sort((a, b) => _year(a.death).compareTo(_year(b.death)))))
                IntrinsicHeight(
                  child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Padding(
                      padding: const EdgeInsetsDirectional.only(start: 7, end: 17),
                      child: Container(width: 2, color: C.line(context)),
                    ),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: SoftCard(
                          padding: const EdgeInsets.all(12),
                          onTap: () => openPoet(context, p.name),
                          child: Row(children: [
                            Avatar(p.initial, size: 42),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Text(p.name, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: C.ink(context))),
                                Text([if (p.death.isNotEmpty) 'ت ${p.death}', Ar.selections(p.count)].join(' · '), style: TextStyle(fontSize: 13, color: C.muted(context))),
                              ]),
                            ),
                          ]),
                        ),
                      ),
                    ),
                  ]),
                ),
            ],
        ]),
      );
}

// ------------------------------------------------------------ قصائد لها قصة

class _Story {
  final String title, poet, text, source;
  final String? matn;
  const _Story(this.title, this.poet, this.text, this.source, {this.matn});
}

const _stories = [
  _Story('«بانت سعاد» وعفو النبي ﷺ', 'كعب بن زهير',
      'كان كعب قد قال شعراً أهدر النبي صلى الله عليه وسلم به دمه. فلما ضاقت به الأرض قدم المدينة متخفياً، وجاء إلى النبي صلى الله عليه وسلم فأسلم واستأمنه، ثم أنشده لاميته التي أولها «بانت سعاد»، فعفا عنه. ويُروى أنه كساه بردته، ولذلك عُرفت بقصيدة البردة.',
      'السيرة النبوية لابن هشام'),
  _Story('عينية أبي ذؤيب في بنيه', 'أبو ذؤيب',
      'يُروى أن أبا ذؤيب هلك له خمسة بنين في عام واحد بالطاعون، وكانوا رجالاً لهم بأس. فقال عينيته المشهورة يرثيهم ويتصبّر، وفيها أبياته السائرة في المنية والتجلّد للشامتين. وعدّها العلماء بالشعر من أجود المراثي.',
      'الشعر والشعراء لابن قتيبة'),
  _Story('أبيات خُبيب قبل قتله', 'خُبيب',
      'أُسر خُبيب بن عدي رضي الله عنه يوم الرَّجيع وبيع بمكة. فلما خرجوا به من الحرم ليقتلوه استأذنهم أن يصلي ركعتين، فكان أول من سنّ الركعتين عند القتل، ثم قال أبياته وهو يُقدَّم للقتل.',
      'صحيح البخاري، والسيرة النبوية لابن هشام'),
  _Story('الخنساء وأخوها صخر', 'الخنساء',
      'كان صخر أخو الخنساء لأبيها، وكان حليماً جواداً محبوباً في قومه، وكان يواسيها بماله. جُرح في غزاة فمرض طويلاً ثم مات، فرثته الخنساء سنين طويلة حتى صار رثاؤها مضرب المثل.',
      'الشعر والشعراء لابن قتيبة'),
  _Story('رسالة ابن المبارك إلى الفُضيل', 'عبد الله بن المبارك',
      'كان ابن المبارك مرابطاً في الثغر يجاهد، والفضيل بن عياض مجاوراً بمكة يتعبّد. فكتب إليه ابن المبارك أبياته «يا عابد الحرمين» يذكر فضل الجهاد. فلما قرأها الفضيل بكى وقال: صدق أبو عبد الرحمن ونصحني.',
      'سير أعلام النبلاء للذهبي',
      matn: 'mubarak'),
  _Story('المعتمد بن عبّاد في أغمات', 'المعتمد',
      'كان المعتمد ملك إشبيلية، فخلعه المرابطون وحملوه أسيراً إلى أغمات بالمغرب. ودخل عليه بناته يوم عيد في ثياب رثّة وقد صرن يغزلن للناس بالأجرة، فقال أبياته التي أولها «فيما مضى كنتَ بالأعياد مسروراً».',
      'وفيات الأعيان لابن خلكان'),
  _Story('الحطيئة في سجن عمر', 'الحطيئة',
      'هجا الحطيئة الزبرقان بن بدر، فشكاه إلى عمر بن الخطاب رضي الله عنه فحبسه. فأرسل الحطيئة إلى عمر أبياتاً يستعطفه بصغاره، فرقّ له وأطلقه، وأخذ عليه ألا يهجو أحداً من المسلمين.',
      'الشعر والشعراء لابن قتيبة'),
  _Story('متمِّم يرثي أخاه مالكاً', 'متمم',
      'قُتل مالك بن نويرة في حروب الردة، فرثاه أخوه متمِّم بمراثٍ صارت مثلاً في رثاء الإخوة. ويُروى أن عمر بن الخطاب رضي الله عنه قال له: لو كنت أقول الشعر لرثيت أخي زيداً كما رثيت أخاك.',
      'طبقات فحول الشعراء لابن سلّام'),
  _Story('وفاء السموأل', 'السموأل',
      'يُروى أن امرأ القيس أودع السموأل دروعاً له حين قصد قيصر. فجاء ملك يطلبها، فتحصّن السموأل في حصنه الأبلق، فأخذ الملك ابناً له خارج الحصن وهدّده بقتله إن لم يسلّم الدروع. فأبى أن يخون أمانته فقُتل ابنه وهو ينظر، فضُرب به المثل: «أوفى من السموأل».',
      'الأغاني لأبي الفرج الأصفهاني'),
  _Story('حاتم يخاطب ماويّة', 'حاتم الطائي',
      'كانت ماويّة امرأة حاتم تلومه على إتلاف ماله في الضيفان والسائلين. فقال قصيدته التي يخاطبها فيها: إن المال يذهب ويجيء، ولا يبقى منه إلا الذكر الحسن.',
      'الشعر والشعراء لابن قتيبة'),
];

class StoriesScreen extends StatelessWidget {
  const StoriesScreen({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('قصائد لها قصة')),
        body: ListView(padding: pagePad(context, const EdgeInsets.fromLTRB(16, 0, 16, 40)), children: [
          for (final s in _stories)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: SoftCard(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(s.title, style: TextStyle(fontSize: 19, fontWeight: FontWeight.w700, color: C.ink(context))),
                  const SizedBox(height: 6),
                  Text(s.text, style: TextStyle(fontSize: 15.5, height: 1.85, color: C.ink(context))),
                  const SizedBox(height: 6),
                  Text('المصدر: ${s.source}', style: TextStyle(fontSize: 13, color: C.muted(context))),
                  const SizedBox(height: 8),
                  Builder(builder: (context) {
                    final poems = Library.poems.where((p) => Ar.plain(p.poet).contains(Ar.plain(s.poet))).toList();
                    final matn = s.matn == null ? null : Library.mutun.where((m) => m.id == s.matn && m.ready).firstOrNull;
                    return Wrap(spacing: 8, children: [
                      if (matn != null) OutlinedButton.icon(onPressed: () => push(context, MatnScreen(matn: matn)), icon: const Icon(Icons.menu_book_rounded, size: 18), label: const Text('اقرأ القصيدة')),
                      if (poems.isNotEmpty) OutlinedButton.icon(onPressed: () => openPoet(context, poems.first.poet), icon: const Icon(Icons.person_outline_rounded, size: 18), label: const Text('شعره في التطبيق')),
                    ]);
                  }),
                ]),
              ),
            ),
          Text('القصص مختصرة من كتب الأدب والسير المذكورة، بصياغة التطبيق.', style: TextStyle(fontSize: 13, color: C.muted(context))),
        ]),
      );
}

// ------------------------------------------------------------ بيت وجوابه

/// «بيت وجوابه»: the opening verses of a poem and of the poem that answered it,
/// taken as they stand from «شرح نقائض جرير والفرزدق», with the book's own gloss.
class AnswersScreen extends StatefulWidget {
  const AnswersScreen({super.key});
  @override
  State<AnswersScreen> createState() => _AnswersState();
}

class _AnswersState extends State<AnswersScreen> {
  static Map<String, dynamic>? _data;
  @override
  void initState() {
    super.initState();
    if (_data == null) {
      rootBundle.loadString('assets/data/answers.json').then((raw) {
        _data = jsonDecode(raw) as Map<String, dynamic>;
        if (mounted) setState(() {});
      });
    }
  }

  List<List<String>> _lines(List v) => [
        for (final x in v) [for (final h in (x as Map)['l'] as List) h as String]
      ];
  String _place(List v) {
    final f = v.first as Map;
    return '(${Ar.num(int.tryParse(f['vol'] as String) ?? 1)}/${Ar.num(int.tryParse(f['page'] as String) ?? 0)})';
  }

  bool _glossed(List v) => v.any((x) => ((x as Map)['c'] as String).isNotEmpty);

  void _gloss(BuildContext context, Map<String, dynamic> p) {
    final book = _data!['book'] as String;
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (b) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.of(b).size.height * 0.8),
          child: ListView(shrinkWrap: true, padding: const EdgeInsets.fromLTRB(18, 0, 18, 22), children: [
            Text('شرح النقيضة', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: C.ink(b))),
            Text('بنصّه من «$book» لأبي عبيدة.', style: TextStyle(fontSize: 13, color: C.muted(b))),
            for (final x in [...p['av'] as List, ...p['bv'] as List])
              if (((x as Map)['c'] as String).isNotEmpty) ...[
                const SizedBox(height: 14),
                VerseLines([for (final h in x['l'] as List) h as String], size: 19),
                const SizedBox(height: 4),
                Text(x['c'] as String, style: TextStyle(fontSize: 15.5, height: 1.8, color: C.ink(b))),
                Text('(${Ar.num(int.tryParse(x['vol'] as String) ?? 1)}/${Ar.num(int.tryParse(x['page'] as String) ?? 0)})', style: TextStyle(fontSize: 13, color: C.muted(b))),
              ],
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final d = _data;
    final pairs = d == null ? const [] : d['pairs'] as List;
    return Scaffold(
      appBar: AppBar(title: const Text('بيت وجوابه')),
      body: ListView(padding: pagePad(context, const EdgeInsets.fromLTRB(16, 0, 16, 40)), children: [
        Text('النقائض: قصيدة قالها شاعر، فنقضها آخر على وزنها وقافيتها.', style: TextStyle(color: C.muted(context), height: 1.6)),
        const SizedBox(height: 10),
        for (final raw in pairs)
          Builder(builder: (context) {
            final p = raw as Map<String, dynamic>;
            final av = p['av'] as List, bv = p['bv'] as List;
            final matla = p['matla'] == true;
            return Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: SoftCard(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${p['a']} و${p['b']}', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: C.ink(context))),
                  const SizedBox(height: 8),
                  Text(matla ? 'قال ${p['a']}، ومطلع قصيدته:' : 'قال ${p['a']}:', style: TextStyle(color: C.accent(context), fontWeight: FontWeight.w700)),
                  for (final l in _lines(av)) Padding(padding: const EdgeInsets.only(bottom: 4), child: VerseLines(l, size: 21)),
                  const SizedBox(height: 6),
                  Row(children: [
                    Icon(Icons.subdirectory_arrow_left_rounded, color: C.muted(context)),
                    Expanded(child: Text(matla ? 'فأجابه ${p['b']}، ومطلع نقيضته:' : 'فأجابه ${p['b']}:', style: TextStyle(color: C.accent(context), fontWeight: FontWeight.w700))),
                  ]),
                  for (final l in _lines(bv)) Padding(padding: const EdgeInsets.only(bottom: 4), child: VerseLines(l, size: 21)),
                  const SizedBox(height: 4),
                  Text('«${d!['book']}» ${_place(av)} و${_place(bv)}', style: TextStyle(fontSize: 13, color: C.muted(context))),
                  Row(children: [
                    if (_glossed(av) || _glossed(bv))
                      TextButton.icon(onPressed: () => _gloss(context, p), icon: const Icon(Icons.menu_book_outlined, size: 18), label: const Text('شرح النقيضة')),
                    const Spacer(),
                    IconButton(onPressed: () => copySheet(context, [..._lines(av), ..._lines(bv)]), icon: Icon(Icons.copy_rounded, size: 19, color: C.muted(context))),
                  ]),
                ]),
              ),
            );
          }),
        if (d != null) Text('من «${d['book']}» ل${d['author']}، ${d['ed']}.', style: TextStyle(fontSize: 13, color: C.muted(context))),
      ]),
    );
  }
}

/// One «بيت وجوابه» on the first page, another each day; a tap opens them all.
class AnswerOfDay extends StatefulWidget {
  const AnswerOfDay({super.key});
  @override
  State<AnswerOfDay> createState() => _AnswerOfDayState();
}

class _AnswerOfDayState extends State<AnswerOfDay> {
  @override
  void initState() {
    super.initState();
    if (_AnswersState._data == null) {
      rootBundle.loadString('assets/data/answers.json').then((raw) {
        _AnswersState._data = jsonDecode(raw) as Map<String, dynamic>;
        if (mounted) setState(() {});
      }).catchError((_) {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final pairs = (_AnswersState._data?['pairs'] as List?) ?? const [];
    if (pairs.isEmpty) return const SizedBox.shrink();
    final now = DateTime.now();
    final p = pairs[(DateTime(now.year, now.month, now.day).difference(DateTime(2024)).inDays * 7) % pairs.length] as Map<String, dynamic>;
    final matla = p['matla'] == true;
    List<List<String>> lines(List v) => [
          for (final x in v) [for (final h in (x as Map)['l'] as List) h as String]
        ];
    void open() => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const AnswersScreen()));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SectionTitle('بيت وجوابه', onMore: open),
      SoftCard(
        margin: const EdgeInsets.symmetric(horizontal: 16),
        onTap: open,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(matla ? 'قال ${p['a']}، ومطلع قصيدته:' : 'قال ${p['a']}:', style: TextStyle(color: C.accent(context), fontWeight: FontWeight.w700)),
          for (final l in lines(p['av'] as List)) Padding(padding: const EdgeInsets.only(bottom: 4), child: VerseLines(l, size: 21)),
          const SizedBox(height: 6),
          Row(children: [
            Icon(Icons.subdirectory_arrow_left_rounded, color: C.muted(context)),
            Expanded(child: Text(matla ? 'فأجابه ${p['b']}، ومطلع نقيضته:' : 'فأجابه ${p['b']}:', style: TextStyle(color: C.accent(context), fontWeight: FontWeight.w700))),
          ]),
          for (final l in lines(p['bv'] as List)) Padding(padding: const EdgeInsets.only(bottom: 4), child: VerseLines(l, size: 21)),
        ]),
      ),
    ]);
  }
}

// ------------------------------------------------------------ معاني الغريب

/// The words of a verse: tap one to look it up in the dictionary.
void wordMeanings(BuildContext context, List<String> line) {
  final words = <String>[];
  for (final w in line.join(' ').split(' ')) {
    final c = w.replaceAll(RegExp(r'[؟?!.،,:؛«»"()\[\]…*]'), '');
    if (Ar.plain(c).length > 2 && !words.contains(c)) words.add(c);
  }
  showModalBottomSheet(
    context: context,
    showDragHandle: true,
    builder: (b) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 0, 18, 22),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('معاني كلمات البيت', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: C.ink(b))),
          Text('اضغط الكلمة فيُفتح معناها في المعجم (يحتاج إنترنت).', style: TextStyle(color: C.muted(b))),
          const SizedBox(height: 12),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final w in words)
              ActionChip(
                label: Text(w, style: const TextStyle(fontFamily: verseFont, fontSize: 20)),
                onPressed: () => launchUrl(Uri.parse('https://www.almaany.com/ar/dict/ar-ar/${Uri.encodeComponent(Ar.plain(w))}/'), mode: LaunchMode.externalApplication),
              ),
          ]),
        ]),
      ),
    ),
  );
}
