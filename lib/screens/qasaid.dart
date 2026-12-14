import 'package:flutter/material.dart';

import '../data.dart';
import '../main.dart' show openPoem;
import '../ui.dart';

/// «القصائد»: every poem and piece as a card that shows its finest verse (the one marked best known,
/// else its first full verse), the poet, its chapter and how many verses; filters along the top
/// (era, poet, chapter, rhyme) and the cards grouped by era. A tap opens the whole poem.
class QasaidScreen extends StatefulWidget {
  final String poet;
  const QasaidScreen({super.key, this.poet = ''});
  @override
  State<QasaidScreen> createState() => _QasaidScreenState();
}

class _QasaidScreenState extends State<QasaidScreen> {
  String era = '', poet = '', chapter = '', rhyme = '';
  int sort = 0; // 0 by era, 1 the longest first, 2 the best known first

  @override
  void initState() {
    super.initState();
    poet = widget.poet;
  }

  /// The verse a card shows: the best-known one, else the first full verse.
  static List<String> best(Poem p) {
    for (var v = 1; v <= p.lines.length; v++) {
      if (Store.i.famous.contains('p:${p.id}:$v') && !p.gone(v)) return p.lines[v - 1];
    }
    return p.firstVerse;
  }

  List<Poem> get _all => [
        for (final p in Library.wide)
          if (p.lines.isNotEmpty && (era.isEmpty || p.era == era) && (poet.isEmpty || p.poet == poet) && (chapter.isEmpty || p.chapterName == chapter) && (rhyme.isEmpty || p.rhyme == rhyme)) p
      ];

  /// A filter's sheet: each choice with how many poems it holds, «الكل» first.
  Future<void> _pick(String title, Iterable<String> Function(Poem) values, String now, void Function(String) set) async {
    final counts = <String, int>{};
    for (final p in Library.wide) {
      for (final v in values(p)) {
        if (v.trim().isNotEmpty) counts[v] = (counts[v] ?? 0) + 1;
      }
    }
    final keys = counts.keys.toList()..sort((a, b) => counts[b]!.compareTo(counts[a]!));
    final r = await showGlassSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (c) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.6,
        maxChildSize: 0.92,
        builder: (c, sc) => ListView(controller: sc, padding: pagePad(c, const EdgeInsets.fromLTRB(16, 0, 16, 30)), children: [
          Text(title, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: C.accent(c))),
          ListTile(contentPadding: EdgeInsets.zero, title: const Text('الكل'), trailing: now.isEmpty ? Icon(Icons.check_rounded, color: C.accent(c)) : null, onTap: () => Navigator.pop(c, '')),
          for (final k in keys)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(k),
              subtitle: Text('${Ar.num(counts[k]!)} قصيدة'),
              trailing: now == k ? Icon(Icons.check_rounded, color: C.accent(c)) : null,
              onTap: () => Navigator.pop(c, k),
            ),
        ]),
      ),
    );
    if (r != null) setState(() => set(r));
  }

  Widget _chip(String label, String now, VoidCallback onTap) {
    final on = now.isNotEmpty;
    return Padding(
      padding: const EdgeInsetsDirectional.only(end: 8),
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: on ? C.accent(context) : C.card(context),
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: on ? C.accent(context) : C.line(context)),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Text(on ? now : label, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: on ? Colors.white : C.ink(context))),
            const SizedBox(width: 4),
            Icon(Icons.expand_more_rounded, size: 18, color: on ? Colors.white : C.muted(context)),
          ]),
        ),
      ),
    );
  }

  Widget _card(Poem p) {
    final v = best(p);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: C.card(context),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22), side: BorderSide(color: C.line(context))),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => openPoem(context, p),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (p.title.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Text(p.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: C.accent(context))),
                ),
              for (final h in v) Text(h, style: TextStyle(fontFamily: verseFont, fontSize: 17.5, height: 1.75, color: C.ink(context))),
              const SizedBox(height: 8),
              Text.rich(TextSpan(children: [
                TextSpan(text: p.poet, style: TextStyle(fontWeight: FontWeight.w800, color: C.ink(context))),
                if (p.chapterName.isNotEmpty) TextSpan(text: ' · ${p.chapterName}', style: TextStyle(color: C.muted(context))),
              ]), maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13)),
              const SizedBox(height: 2),
              Row(children: [
                Text(p.lines.length == 1 ? 'بيت واحد' : Ar.verses(p.lines.length), style: TextStyle(fontSize: 12.5, color: C.muted(context))),
                const Spacer(),
                if (p.famous) const Icon(Icons.military_tech_rounded, size: 16, color: Color(0xFFB8860B)),
              ]),
            ]),
          ),
        ),
      ),
    );
  }

  /// Two columns that fill each other's gaps, as cards of different heights do in a wall.
  Widget _wall(List<Poem> list) {
    final a = <Poem>[], b = <Poem>[];
    var ha = 0, hb = 0;
    for (final p in list) {
      final h = 3 + best(p).length;
      if (ha <= hb) {
        a.add(p);
        ha += h;
      } else {
        b.add(p);
        hb += h;
      }
    }
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Expanded(child: Column(children: [for (final p in a) _card(p)])),
      const SizedBox(width: 10),
      Expanded(child: Column(children: [for (final p in b) _card(p)])),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final list = _all;
    if (sort == 1) list.sort((x, y) => y.lines.length.compareTo(x.lines.length));
    if (sort == 2) list.sort((x, y) => (y.famous ? 1 : 0).compareTo(x.famous ? 1 : 0));
    final groups = <String, List<Poem>>{};
    if (sort == 0) {
      for (final e in Library.eras) {
        groups[e] = [];
      }
      for (final p in list) {
        (groups[p.era.isEmpty ? 'لا يُعرف عصره' : p.era] ??= []).add(p);
      }
      groups.removeWhere((k, v) => v.isEmpty);
    }
    return Scaffold(
      appBar: AppBar(title: Text(widget.poet.isEmpty ? 'القصائد' : 'قصائد ${widget.poet}')),
      body: ListView(padding: pagePad(context, const EdgeInsets.fromLTRB(16, 0, 16, 140)), children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(children: [
            _chip('العصر', era, () => _pick('العصر', (p) => [p.era], era, (v) => era = v)),
            if (widget.poet.isEmpty) _chip('الشاعر', poet, () => _pick('الشاعر', (p) => [p.poet], poet, (v) => poet = v)),
            _chip('الغرض', chapter, () => _pick('الغرض', (p) => [p.chapterName], chapter, (v) => chapter = v)),
            _chip('القافية', rhyme, () => _pick('القافية', (p) => [p.rhyme], rhyme, (v) => rhyme = v)),
          ]),
        ),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(child: Text('${Ar.num(list.length)} قصيدة', style: TextStyle(fontSize: 17, color: C.muted(context)))),
          PopupMenuButton<int>(
            initialValue: sort,
            onSelected: (v) => setState(() => sort = v),
            itemBuilder: (_) => const [
              PopupMenuItem(value: 0, child: Text('حسب العصر')),
              PopupMenuItem(value: 1, child: Text('الأطول أولاً')),
              PopupMenuItem(value: 2, child: Text('الأشهر أولاً')),
            ],
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Text(const ['حسب العصر', 'الأطول أولاً', 'الأشهر أولاً'][sort], style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: C.accent(context))),
              Icon(Icons.expand_more_rounded, color: C.accent(context)),
            ]),
          ),
        ]),
        const SizedBox(height: 8),
        if (list.isEmpty) const EmptyNote(Icons.filter_alt_off_outlined, 'لا قصائد بهذا الاختيار.'),
        if (sort == 0)
          for (final e in groups.entries) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 14, 4, 10),
              child: Text.rich(TextSpan(children: [
                TextSpan(text: e.key, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: C.ink(context))),
                TextSpan(text: '  ${Ar.num(e.value.length)}', style: TextStyle(fontSize: 17, color: C.muted(context))),
              ])),
            ),
            _wall(e.value.take(400).toList()),
          ]
        else
          _wall(list.take(600).toList()),
      ]),
    );
  }
}
