import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;

import '../data.dart';
import '../ui.dart';
import 'lists.dart' show push;

/// «ميزان الذهب في صناعة شعر العرب» للسيد أحمد الهاشمي: the whole book, split into its parts,
/// and the sixteen meters with their examples and scansion tables.
class Arud {
  static Future<Map<String, dynamic>>? _f;
  static Future<Map<String, dynamic>> load() =>
      _f ??= rootBundle.loadString('assets/data/arud.json').then((t) => jsonDecode(t) as Map<String, dynamic>);

  static List<Map<String, dynamic>> groups(Map<String, dynamic> d) => (d['groups'] as List).cast<Map<String, dynamic>>();
  static List<Map<String, dynamic>> units(Map<String, dynamic> g) => (g['units'] as List).cast<Map<String, dynamic>>();

  /// Every lesson of the book in reading order.
  static List<Map<String, dynamic>> all(Map<String, dynamic> d) => [for (final g in groups(d)) ...units(g)];

  /// The sixteen meters only.
  static List<Map<String, dynamic>> meters(Map<String, dynamic> d) => all(d).where((u) => u['bahr'] != null).toList();

  static String textOf(Map<String, dynamic> u) {
    final b = StringBuffer(u['t'] as String);
    for (final x in (u['b'] as List)) {
      final l = x as List;
      if (l[0] == 't') continue;
      for (var i = 1; i < l.length; i++) {
        b.write(' ');
        b.write(l[i]);
      }
    }
    return Ar.plain(b.toString());
  }
}

const _bookBrown = Color(0xFF6B3F2A);

/// A faint ornament of small rings, drawn by the app itself.
class _Ornament extends CustomPainter {
  final Color color;
  _Ornament(this.color);
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = color;
    const step = 26.0;
    var row = 0;
    for (var y = 0.0; y < size.height + step; y += step * 0.75) {
      final shift = row.isOdd ? step / 2 : 0.0;
      for (var x = -step; x < size.width + step; x += step) {
        final c = Offset(x + shift, y);
        canvas.drawCircle(c, 10, p);
        canvas.drawCircle(c, 5, p);
      }
      row++;
    }
  }

  @override
  bool shouldRepaint(covariant _Ornament old) => old.color != color;
}

/// The slim band under «العصور» that opens the book.
class ArudBanner extends StatelessWidget {
  const ArudBanner({super.key});
  @override
  Widget build(BuildContext context) {
    final dark = C.dark(context);
    final ink = dark ? C.accent(context) : _bookBrown;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
      child: Material(
        color: dark ? C.card(context) : const Color(0xFFF3EDE0),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22), side: BorderSide(color: C.line(context))),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => push(context, const ArudScreen()),
          child: CustomPaint(
            painter: _Ornament(dark ? Colors.white.withValues(alpha: 0.05) : Colors.white.withValues(alpha: 0.75)),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
              child: Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.center, children: [
                    Text('ميزان الذهب في صناعة شعر العرب',
                        textAlign: TextAlign.center, style: TextStyle(fontFamily: 'ReemKufi', fontSize: 21, fontWeight: FontWeight.w700, color: ink, height: 1.4)),
                    const SizedBox(height: 2),
                    Text('العَروض والقافية وفنون الشعر · السيد أحمد الهاشمي',
                        textAlign: TextAlign.center, style: TextStyle(fontSize: 13, color: ink.withValues(alpha: 0.8))),
                  ]),
                ),
                Icon(Icons.chevron_left_rounded, color: ink),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

Widget _loading(BuildContext context, String title) => Scaffold(appBar: AppBar(title: Text(title)), body: const Center(child: CircularProgressIndicator()));

/// The whole book, part by part, with a search box.
class ArudScreen extends StatefulWidget {
  const ArudScreen({super.key});
  @override
  State<ArudScreen> createState() => _ArudScreenState();
}

class _ArudScreenState extends State<ArudScreen> {
  String _q = '';
  final Map<String, String> _texts = {};

  @override
  Widget build(BuildContext context) => FutureBuilder<Map<String, dynamic>>(
        future: Arud.load(),
        builder: (context, snap) {
          if (!snap.hasData) return _loading(context, 'ميزان الذهب');
          final d = snap.data!;
          final all = Arud.all(d);
          final q = Ar.plain(_q.trim());
          return Scaffold(
            appBar: AppBar(title: const Text('ميزان الذهب')),
            body: ListView(padding: pagePad(context, const EdgeInsets.fromLTRB(16, 0, 16, 120)), children: [
              SoftCard(
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Text('ميزان الذهب في صناعة شعر العرب',
                      textAlign: TextAlign.center, style: TextStyle(fontFamily: 'ReemKufi', fontSize: 22, fontWeight: FontWeight.w700, color: C.accent(context), height: 1.5)),
                  const SizedBox(height: 4),
                  Text('تأليف السيد أحمد الهاشمي', textAlign: TextAlign.center, style: TextStyle(fontSize: 15, color: C.muted(context))),
                  const SizedBox(height: 10),
                  Text('كتاب يعلّمك وزن الشعر العربي: مقدمات العَروض، ثم البحور الستة عشر بأمثلتها وتقطيعها، ثم القافية، ثم فنون الشعر.',
                      textAlign: TextAlign.center, style: TextStyle(fontSize: 15, height: 1.7, color: C.ink(context))),
                ]),
              ),
              const SizedBox(height: 12),
              TextField(
                onChanged: (v) => setState(() => _q = v),
                decoration: InputDecoration(
                  hintText: 'ابحث في الكتاب',
                  prefixIcon: const Icon(Icons.search_rounded),
                  filled: true,
                  fillColor: C.card(context),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(18), borderSide: BorderSide(color: C.line(context))),
                  focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(18), borderSide: BorderSide(color: C.accent(context))),
                ),
              ),
              if (q.length >= 2) ...[
                const SizedBox(height: 12),
                ..._results(context, all, q),
              ] else
                for (final g in Arud.groups(d)) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(4, 22, 4, 10),
                    child: Text(g['t'] as String, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: C.ink(context))),
                  ),
                  if (Arud.units(g).any((u) => u['bahr'] != null)) ...[
                    _MetersGrid(Arud.units(g).where((u) => u['bahr'] != null).toList(), all, examples: false),
                    const SizedBox(height: 10),
                    _unitsCard(context, Arud.units(g).where((u) => u['bahr'] == null).toList(), all),
                  ] else
                    _unitsCard(context, Arud.units(g), all),
                ],
            ]),
          );
        },
      );

  List<Widget> _results(BuildContext context, List<Map<String, dynamic>> all, String q) {
    final hits = <Map<String, dynamic>>[];
    for (final u in all) {
      final t = _texts.putIfAbsent(u['t'] as String, () => Arud.textOf(u));
      if (t.contains(q)) hits.add(u);
    }
    if (hits.isEmpty) return [Padding(padding: const EdgeInsets.all(24), child: Text('لا نتائج', textAlign: TextAlign.center, style: TextStyle(color: C.muted(context))))];
    return [_unitsCard(context, hits, all)];
  }
}

Widget _unitsCard(BuildContext context, List<Map<String, dynamic>> units, List<Map<String, dynamic>> all) => SoftCard(
      padding: EdgeInsets.zero,
      child: Column(children: [
        for (var i = 0; i < units.length; i++) ...[
          if (i > 0) Divider(height: 1, indent: 18, endIndent: 18, color: C.line(context)),
          InkWell(
            onTap: () => push(context, ArudUnitScreen(all, all.indexOf(units[i]))),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 15),
              child: Row(children: [
                Expanded(child: Text(units[i]['t'] as String, style: TextStyle(fontSize: 16.5, height: 1.5, color: C.ink(context)))),
                Icon(Icons.chevron_left_rounded, color: C.muted(context)),
              ]),
            ),
          ),
        ],
      ]),
    );

/// Two columns of meter cards.
class _MetersGrid extends StatelessWidget {
  final List<Map<String, dynamic>> meters;
  final List<Map<String, dynamic>> all;
  final bool examples;
  const _MetersGrid(this.meters, this.all, {required this.examples});
  @override
  Widget build(BuildContext context) {
    Widget card(Map<String, dynamic> u) {
      final b = u['bahr'] as Map<String, dynamic>;
      final feet = (b['f'] as List).map((x) => (x as List)[0] as String).join(' ');
      return SoftCard(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        onTap: () => push(context, ArudUnitScreen(all, all.indexOf(u), examplesOnly: examples)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Container(
              width: 30,
              height: 30,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: C.soft(context), shape: BoxShape.circle),
              child: Text(Ar.num(b['i'] as int), style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: C.accent(context))),
            ),
            const SizedBox(width: 10),
            Expanded(child: Text(b['name'] as String, style: TextStyle(fontFamily: verseFont, fontSize: 21, fontWeight: FontWeight.w700, color: C.ink(context), height: 1.4))),
          ]),
          const SizedBox(height: 6),
          Text(feet, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontFamily: verseFont, fontSize: 14.5, height: 1.6, color: C.muted(context))),
        ]),
      );
    }

    return Column(children: [
      for (var i = 0; i < meters.length; i += 2)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: IntrinsicHeight(
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Expanded(child: card(meters[i])),
              const SizedBox(width: 10),
              Expanded(child: i + 1 < meters.length ? card(meters[i + 1]) : const SizedBox()),
            ]),
          ),
        ),
    ]);
  }
}

/// «البحور»: the sixteen meters, each opening its examples only.
class BuhurScreen extends StatelessWidget {
  const BuhurScreen({super.key});
  @override
  Widget build(BuildContext context) => FutureBuilder<Map<String, dynamic>>(
        future: Arud.load(),
        builder: (context, snap) {
          if (!snap.hasData) return _loading(context, 'البحور');
          final d = snap.data!;
          final all = Arud.all(d);
          return Scaffold(
            appBar: AppBar(title: const Text('البحور')),
            body: ListView(padding: pagePad(context, const EdgeInsets.fromLTRB(16, 0, 16, 120)), children: [
              Text('بحور الشعر الستة عشر: وزن كل بحر، وأمثلته، وتقطيع أبياته.', style: TextStyle(fontSize: 15, color: C.muted(context), height: 1.6)),
              const SizedBox(height: 14),
              _MetersGrid(Arud.meters(d), all, examples: true),
              const SizedBox(height: 6),
              SoftCard(
                onTap: () => push(context, const ArudScreen()),
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                child: Row(children: [
                  Icon(Icons.menu_book_outlined, color: C.accent(context)),
                  const SizedBox(width: 12),
                  Expanded(child: Text('الأمثلة من كتاب «ميزان الذهب» — افتح الكتاب كاملاً', style: TextStyle(fontSize: 15.5, height: 1.5, color: C.ink(context)))),
                  Icon(Icons.chevron_left_rounded, color: C.muted(context)),
                ]),
              ),
            ]),
          );
        },
      );
}

/// One lesson. For a meter opened from «البحور» only its examples are shown.
class ArudUnitScreen extends StatefulWidget {
  final List<Map<String, dynamic>> all;
  final int index;
  final bool examplesOnly;
  const ArudUnitScreen(this.all, this.index, {super.key, this.examplesOnly = false});
  @override
  State<ArudUnitScreen> createState() => _ArudUnitScreenState();
}

class _ArudUnitScreenState extends State<ArudUnitScreen> {
  int _seg = 0;

  static String _kind(String heading) {
    final h = Ar.plain(heading);
    if (h.contains('ملخص') || h.contains('خلاصة')) return 'الملخّص';
    if (h.contains('اسئلة') || h.contains('أسئلة') || h.contains('مسائل')) return 'الأسئلة';
    if (h.contains('تطبيق')) return 'التطبيق';
    return '';
  }

  @override
  Widget build(BuildContext context) {
    final u = widget.all[widget.index];
    final bahr = u['bahr'] as Map<String, dynamic>?;
    final blocks = (u['b'] as List).cast<List>();
    // Split the lesson into its parts: the lesson, its summary, questions and exercises.
    final names = <String>['الشرح'];
    final parts = <List<List>>[[]];
    var cur = 0;
    for (final b in blocks) {
      if (b[0] == 'h' && bahr != null) {
        final k = _kind(b[1] as String);
        if (k.isNotEmpty) {
          final at = names.indexOf(k);
          if (at >= 0) {
            cur = at;
            parts[at].add(b);
          } else {
            names.add(k);
            parts.add([]);
            cur = parts.length - 1;
          }
          continue;
        }
      }
      parts[cur].add(b);
    }
    final ex = widget.examplesOnly && bahr != null;
    final seg = ex ? 0 : (_seg < parts.length ? _seg : 0);
    var shown = parts[seg];
    if (ex) {
      shown = [
        for (final b in shown)
          if (b[0] == 'v' || b[0] == 't' || (b[0] == 'p' && ((b[1] as String).contains('مثال') || (b[1] as String).startsWith('تقطيع') || (b[1] as String).trimRight().endsWith(':')))) b
      ];
    }
    final notes = ex ? const <List>[] : ((u['n'] as List?) ?? const []).cast<List>();
    final scale = Store.i.fontScale / 0.8;
    return Scaffold(
      appBar: AppBar(title: Text(bahr != null ? 'بحر ${bahr['name']}' : u['t'] as String)),
      body: ListView(padding: pagePad(context, const EdgeInsets.fromLTRB(16, 0, 16, 120)), children: [
        if (bahr != null) _bahrHead(context, bahr),
        if (bahr == null)
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 4, 4, 12),
            child: Text(u['t'] as String, style: TextStyle(fontSize: 21, fontWeight: FontWeight.w700, height: 1.5, color: C.ink(context))),
          ),
        if (!ex && parts.length > 1)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Wrap(spacing: 8, runSpacing: 8, children: [
              for (var i = 0; i < names.length; i++)
                ChoiceChip(
                  label: Text(names[i]),
                  selected: seg == i,
                  onSelected: (_) => setState(() => _seg = i),
                ),
            ]),
          ),
        const SizedBox(height: 8),
        for (final b in shown) _block(context, b, scale),
        if (notes.isNotEmpty && seg == 0) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 22, 4, 6),
            child: Text('الحواشي', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: C.accent(context))),
          ),
          for (final n in notes)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                SizedBox(width: 34, child: Text('[${n[0]}]', style: TextStyle(fontSize: 14, color: C.accent(context), height: 1.9))),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    for (var i = 1; i < n.length; i++) _block(context, n[i] as List, scale * 0.92),
                  ]),
                ),
              ]),
            ),
        ],
        if (ex) ...[
          const SizedBox(height: 14),
          SoftCard(
            onTap: () => push(context, ArudUnitScreen(widget.all, widget.index)),
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
            child: Row(children: [
              Icon(Icons.menu_book_outlined, color: C.accent(context)),
              const SizedBox(width: 12),
              Expanded(child: Text('الدرس كاملاً: الشرح والملخّص والأسئلة', style: TextStyle(fontSize: 15.5, color: C.ink(context)))),
              Icon(Icons.chevron_left_rounded, color: C.muted(context)),
            ]),
          ),
        ] else ...[
          const SizedBox(height: 20),
          Row(children: [
            if (widget.index > 0)
              Expanded(child: _nav(context, 'السابق', widget.all[widget.index - 1]['t'] as String, widget.index - 1))
            else
              const Expanded(child: SizedBox()),
            const SizedBox(width: 10),
            if (widget.index + 1 < widget.all.length)
              Expanded(child: _nav(context, 'التالي', widget.all[widget.index + 1]['t'] as String, widget.index + 1))
            else
              const Expanded(child: SizedBox()),
          ]),
        ],
      ]),
    );
  }

  Widget _nav(BuildContext context, String label, String title, int to) => SoftCard(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        onTap: () => Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => ArudUnitScreen(widget.all, to))),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: TextStyle(fontSize: 13, color: C.accent(context))),
          Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 14.5, color: C.ink(context))),
        ]),
      );

  Widget _bahrHead(BuildContext context, Map<String, dynamic> b) {
    final feet = (b['f'] as List).cast<List>();
    final key = (b['key'] as List?)?.cast<String>();
    Widget foot(List f) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(color: C.soft(context), borderRadius: BorderRadius.circular(14)),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(f[0] as String, style: TextStyle(fontFamily: verseFont, fontSize: 17, height: 1.5, color: C.ink(context))),
            const SizedBox(height: 4),
            Row(mainAxisSize: MainAxisSize.min, children: [
              for (final ch in (f[1] as String).split(''))
                Container(
                  width: 9,
                  height: 9,
                  margin: const EdgeInsets.symmetric(horizontal: 1.5),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: ch == '/' ? C.accent(context) : Colors.transparent,
                    border: Border.all(color: C.accent(context), width: 1.4),
                  ),
                ),
            ]),
          ]),
        );
    return SoftCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('وزن الشطر', style: TextStyle(fontSize: 14, color: C.muted(context))),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 8, children: [for (final f in feet) foot(f)]),
        const SizedBox(height: 8),
        Row(children: [
          Container(width: 9, height: 9, decoration: BoxDecoration(shape: BoxShape.circle, color: C.accent(context))),
          Text('  متحرّك    ', style: TextStyle(fontSize: 12.5, color: C.muted(context))),
          Container(width: 9, height: 9, decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: C.accent(context), width: 1.4))),
          Text('  ساكن', style: TextStyle(fontSize: 12.5, color: C.muted(context))),
        ]),
        if (key != null && key.length == 2) ...[
          Divider(height: 26, color: C.line(context)),
          Text('مفتاح البحر (لصفيّ الدين الحِلّي)', style: TextStyle(fontSize: 14, color: C.muted(context))),
          VerseLines(key, size: 21),
        ],
        if ((b['sum'] as String? ?? '').isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(b['sum'] as String, style: TextStyle(fontSize: 14.5, height: 1.8, color: C.ink(context))),
        ],
      ]),
    );
  }

  Widget _block(BuildContext context, List b, double scale) {
    switch (b[0] as String) {
      case 'h':
        return Padding(
          padding: const EdgeInsets.fromLTRB(2, 18, 2, 6),
          child: Text(b[1] as String, style: TextStyle(fontSize: 17.5 * scale, fontWeight: FontWeight.w700, height: 1.6, color: C.accent(context))),
        );
      case 'v':
        return Container(
          margin: const EdgeInsets.symmetric(vertical: 5),
          padding: const EdgeInsets.fromLTRB(14, 4, 14, 4),
          decoration: BoxDecoration(
            color: C.card(context),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: C.line(context)),
          ),
          child: VerseLines([b[1] as String, b[2] as String], size: 21),
        );
      case 't':
        return _table(context, (b[1] as List).map((r) => (r as List).cast<String>()).toList(), scale);
      default:
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 2),
          child: Text(b[1] as String, style: TextStyle(fontSize: 16.5 * scale, height: 1.9, color: C.ink(context))),
        );
    }
  }

  /// A scansion table (the verse's pieces over their feet) is drawn as two rows of small tiles,
  /// one row per hemistich; any other table is drawn as a plain grid.
  Widget _table(BuildContext context, List<List<String>> rows, double scale) {
    final n = rows.first.length;
    final scan = rows.length == 2 && rows[1].length == n && n >= 2 && n <= 8;
    if (scan) {
      Widget tile(int i) => Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
            decoration: BoxDecoration(color: C.soft(context), borderRadius: BorderRadius.circular(12)),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(rows[0][i], style: TextStyle(fontFamily: verseFont, fontSize: 17 * scale, height: 1.6, color: C.ink(context))),
              Text(rows[1][i], style: TextStyle(fontFamily: verseFont, fontSize: 14 * scale, height: 1.6, color: C.accent(context))),
            ]),
          );
      final half = n.isEven && n >= 4 ? n ~/ 2 : n;
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Wrap(spacing: 6, runSpacing: 6, children: [for (var i = 0; i < half; i++) tile(i)]),
          if (half < n) ...[
            const SizedBox(height: 6),
            Padding(
              padding: const EdgeInsetsDirectional.only(start: 22),
              child: Wrap(spacing: 6, runSpacing: 6, children: [for (var i = half; i < n; i++) tile(i)]),
            ),
          ],
        ]),
      );
    }
    var cols = 0;
    for (final r in rows) {
      if (r.length > cols) cols = r.length;
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Table(
          defaultColumnWidth: const IntrinsicColumnWidth(),
          border: TableBorder.all(color: C.line(context), borderRadius: BorderRadius.circular(10)),
          children: [
            for (final r in rows)
              TableRow(children: [
                for (var i = 0; i < cols; i++)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                    child: Text(i < r.length ? r[i] : '', textAlign: TextAlign.center, style: TextStyle(fontFamily: verseFont, fontSize: 15.5 * scale, height: 1.6, color: C.ink(context))),
                  ),
              ]),
          ],
        ),
      ),
    );
  }
}
