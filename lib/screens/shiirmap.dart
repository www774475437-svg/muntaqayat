import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;

import '../data.dart';
import '../ui.dart';
import 'lists.dart';

/// «خريطة الشعر»: the Arab lands and al-Andalus drawn by the app itself (coastlines from
/// Natural Earth, public domain), each poet at his homeland. Built by tool/map/build_map.py.
class MapData {
  static MapData? _i;
  static Future<MapData>? _job;

  final double w, h;
  final Path land;
  final List<Path> rivers;
  final List<(String, Offset)> regions;
  final List<MapPlace> places;
  final Map<String, String> poetPlace;
  MapData._(this.w, this.h, this.land, this.rivers, this.regions, this.places, this.poetPlace);

  static Future<MapData> load() => _job ??= _read();

  static Future<MapData> _read() async {
    if (_i != null) return _i!;
    final j = jsonDecode(await rootBundle.loadString('assets/data/map.json')) as Map<String, dynamic>;
    Path line(List r, {bool close = false}) {
      final p = Path();
      for (var i = 0; i + 1 < r.length; i += 2) {
        final x = (r[i] as num).toDouble(), y = (r[i + 1] as num).toDouble();
        i == 0 ? p.moveTo(x, y) : p.lineTo(x, y);
      }
      if (close) p.close();
      return p;
    }

    final land = Path()..fillType = PathFillType.evenOdd;
    for (final poly in j['land'] as List) {
      for (final ring in poly as List) {
        land.addPath(line(ring as List, close: true), Offset.zero);
      }
    }
    final poets = Map<String, String>.from(j['poets'] as Map);
    final places = [
      for (final p in j['places'] as List)
        MapPlace('${p['id']}', '${p['name']}', Offset((p['x'] as num).toDouble(), (p['y'] as num).toDouble()), p['big'] == 1),
    ];
    return _i = MapData._(
      (j['w'] as num).toDouble(),
      (j['h'] as num).toDouble(),
      land,
      [for (final r in j['rivers'] as List) line(r as List)],
      [for (final r in j['regions'] as List) ('${r['name']}', Offset((r['x'] as num).toDouble(), (r['y'] as num).toDouble()))],
      places,
      poets,
    );
  }

  /// The poets shown in the app now, by place; a poet with no known place is under ''.
  Map<String, List<Poet>> byPlace([String era = '']) {
    final m = <String, List<Poet>>{};
    for (final p in Library.poets) {
      if (p.count <= 0 || p.name == 'بلا نسبة') continue;
      if (era.isNotEmpty && p.era != era) continue;
      (m[poetPlace[p.name] ?? ''] ??= []).add(p);
    }
    return m;
  }
}

class MapPlace {
  final String id, name;
  final Offset at;
  final bool big;
  const MapPlace(this.id, this.name, this.at, this.big);
}

/// A poet's name short enough for the map: «المتنبي», «أبو تمام», «ابن زيدون».
String _short(String n) {
  final w = n.replaceAll(' رضي الله عنه', '').replaceAll(' رضي الله عنها', '').split(' ');
  if (w.length <= 2) return w.join(' ');
  const lead = {'أبو', 'ابن', 'أبي', 'ذو', 'عبد', 'الإمام', 'بهاء', 'صفي', 'لسان', 'سبط', 'مجنون', 'امرؤ', 'الشريف', 'القاضي', 'الشاب'};
  const more = {'أبي', 'عبد', 'قيم'};
  int take;
  if (w[1] == 'بن' || w[1] == 'بنت') {
    take = 3;
  } else if (lead.contains(w.first)) {
    take = lead.contains(w[1]) || more.contains(w[1]) ? 3 : 2;
    if (w.first == 'عبد' && w.length >= 4 && w[2] == 'بن') take = 4;
  } else {
    take = w.first.startsWith('ال') ? 1 : 2;
  }
  if (take == 3 && w.length > 3 && more.contains(w[2])) take = 4;
  return w.take(take).join(' ');
}

class _MapPainter extends CustomPainter {
  final MapData d;
  final Map<String, List<Poet>> by;
  final TransformationController? ctl;
  final bool dark, small;
  final Color accent, ink, muted;
  _MapPainter(this.d, this.by, this.ctl, {required this.dark, required this.accent, required this.ink, required this.muted, this.small = false}) : super(repaint: ctl);

  void _text(Canvas c, String s, Offset at, double size, Color color, {bool bold = false, bool above = false, String? family}) {
    final t = TextPainter(
      text: TextSpan(text: s, style: TextStyle(fontSize: size, color: color, fontWeight: bold ? FontWeight.w700 : FontWeight.w500, fontFamily: family, height: 1.15)),
      textDirection: TextDirection.rtl,
      textAlign: TextAlign.center,
    )..layout();
    t.paint(c, Offset(at.dx - t.width / 2, above ? at.dy - t.height : at.dy));
  }

  @override
  void paint(Canvas canvas, Size size) {
    final k = size.width / d.w;
    // how far the reader has zoomed, 1 = the whole map's height fills the screen's height
    final z = ctl?.value.getMaxScaleOnAxis() ?? 1.0;
    final u = 1 / z; // one screen pixel, in this canvas
    // the sea: a calm wash, lighter toward the top
    canvas.drawRect(
        Offset.zero & size,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: dark ? const [Color(0xFF111B2E), Color(0xFF0B1220)] : const [Color(0xFFE3EEF1), Color(0xFFCFDFE6)],
          ).createShader(Offset.zero & size));
    canvas.save();
    canvas.scale(k);
    // a soft shore under the land, then the land itself
    canvas.drawPath(
        d.land,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = (small ? 3 : 5) * u / k
          ..color = (dark ? Colors.black : const Color(0xFF7FA3B5)).withValues(alpha: 0.22)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, 3 * u / k));
    canvas.drawPath(d.land, Paint()..color = dark ? const Color(0xFF2A261F) : const Color(0xFFF7F0DF));
    canvas.drawPath(
        d.land,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = (small ? 0.6 : 0.9) * u / k
          ..color = accent.withValues(alpha: 0.45));
    final river = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 1.1 * u / k
      ..color = dark ? const Color(0xFF3F5F86) : const Color(0xFF9DBED3);
    for (final r in d.rivers) {
      canvas.drawPath(r, river);
    }
    canvas.restore();

    if (z < 2.4 && !small) {
      for (final (name, at) in d.regions) {
        _text(canvas, name, at * k, 16 * u, muted.withValues(alpha: 0.42), family: 'ReemKufi');
      }
    }
    // Each homeland is a bubble as big as its poets are many, biggest drawn last so it stays on top.
    final places = [for (final p in d.places) if ((by[p.id] ?? const []).isNotEmpty) p]..sort((a, b) => by[a.id]!.length.compareTo(by[b.id]!.length));
    final paper = dark ? const Color(0xFF0E1626) : Colors.white;
    final taken = <Rect>[];
    for (final p in places) {
      final list = by[p.id]!;
      final at = p.at * k;
      final n = list.length;
      final r = (small ? 1.6 + math.sqrt(n) * 0.9 : 5.0 + math.sqrt(n) * 2.1).clamp(0.0, small ? 9.0 : 22.0) * u;
      canvas.drawCircle(at, r + (small ? 1.5 : 4) * u, Paint()..color = accent.withValues(alpha: 0.16));
      canvas.drawCircle(at, r, Paint()..color = accent.withValues(alpha: small ? 0.85 : 0.92));
      if (small) continue;
      canvas.drawCircle(
          at,
          r,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.6 * u
            ..color = paper);
      if (n > 1 && r >= 8 * u) {
        final t = TextPainter(text: TextSpan(text: Ar.num(n), style: TextStyle(fontSize: math.min(r * 0.95, 13 * u), color: Colors.white, fontWeight: FontWeight.w800, height: 1)), textDirection: TextDirection.rtl)..layout();
        t.paint(canvas, at - Offset(t.width / 2, t.height / 2));
      }
    }
    // Names from the biggest homeland down; a name that would sit on another is left for a closer zoom.
    if (!small) {
      for (final p in places.reversed) {
        final list = by[p.id]!;
        final at = p.at * k;
        final r = (5.0 + math.sqrt(list.length) * 2.1).clamp(0.0, 22.0) * u;
        if (!(p.big || z >= 1.5 || list.length >= 6)) continue;
        final style = TextStyle(fontSize: 13.5 * u, fontWeight: FontWeight.w700, height: 1.15);
        final t = TextPainter(text: TextSpan(text: p.name, style: style.copyWith(color: ink)), textDirection: TextDirection.rtl)..layout();
        final box = Rect.fromLTWH(at.dx - t.width / 2, at.dy - r - 3 * u - t.height, t.width, t.height).inflate(2 * u);
        if (taken.any(box.overlaps)) continue;
        taken.add(box);
        // a halo of the paper's colour keeps the name readable over coast and rivers
        (TextPainter(
                text: TextSpan(
                    text: p.name,
                    style: style.copyWith(
                        foreground: Paint()
                          ..style = PaintingStyle.stroke
                          ..strokeWidth = 3.2 * u
                          ..strokeJoin = StrokeJoin.round
                          ..color = paper.withValues(alpha: 0.9))),
                textDirection: TextDirection.rtl)
              ..layout())
            .paint(canvas, box.topLeft.translate(2 * u, 2 * u));
        t.paint(canvas, box.topLeft.translate(2 * u, 2 * u));
        if (z >= 3.2) {
          final shown = list.take(z >= 6 ? 12 : 4).map((e) => _short(e.name)).toList();
          if (list.length > shown.length) shown.add('+${Ar.num(list.length - shown.length)}');
          _text(canvas, shown.join('\n'), at.translate(0, r + 3 * u), 11.5 * u, ink.withValues(alpha: 0.85));
        }
      }
    }
  }

  @override
  bool shouldRepaint(_MapPainter o) => o.dark != dark || !identical(o.by, by) || o.accent != accent;
}

/// The map drawn in the «تصفّح» page, after «ميزان الذهب»; a tap opens the full map.
class MapBanner extends StatelessWidget {
  const MapBanner({super.key});
  @override
  Widget build(BuildContext context) => FutureBuilder<MapData>(
        future: MapData.load(),
        builder: (context, s) {
          final d = s.data;
          if (d == null) return const SizedBox.shrink();
          final by = d.byPlace();
          final nPlaces = by.keys.where((k) => k.isNotEmpty).length;
          final nPoets = by.entries.where((e) => e.key.isNotEmpty).fold<int>(0, (a, e) => a + e.value.length);
          return Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
            child: Material(
              color: C.card(context),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22), side: BorderSide(color: C.line(context))),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () => push(context, const MapScreen()),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Padding(
                    padding: const EdgeInsetsDirectional.fromSTEB(16, 12, 10, 10),
                    child: Row(children: [
                      RoundIcon(Icons.map_outlined, size: 40),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('خريطة الشعر', style: TextStyle(fontFamily: 'ReemKufi', fontSize: 19, fontWeight: FontWeight.w700, color: C.ink(context))),
                          Text('${Ar.num(nPoets)} شاعراً في ${Ar.num(nPlaces)} موطناً، من نجد إلى الأندلس', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, color: C.muted(context))),
                        ]),
                      ),
                      Icon(Icons.chevron_left_rounded, color: C.muted(context)),
                    ]),
                  ),
                  // the middle band of the map only, so the card stays slim
                  ClipRect(
                    child: AspectRatio(
                      aspectRatio: 2.6,
                      child: FittedBox(
                        fit: BoxFit.cover,
                        alignment: const Alignment(0.25, -0.15),
                        child: SizedBox(
                          width: d.w,
                          height: d.h,
                          child: CustomPaint(painter: _MapPainter(d, by, null, dark: C.dark(context), accent: C.accent(context), ink: C.ink(context), muted: C.muted(context), small: true)),
                        ),
                      ),
                    ),
                  ),
                ]),
              ),
            ),
          );
        },
      );
}

class MapScreen extends StatefulWidget {
  const MapScreen({super.key});
  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> {
  final ctl = TransformationController();
  MapData? d;
  Map<String, List<Poet>> by = {};
  Size? _view;
  String era = '';
  List<String> eras = const [];
  Size _v = Size.zero, _c = Size.zero;

  void _setEra(String e) => setState(() {
        era = e;
        by = d!.byPlace(e);
      });

  /// Glides to one homeland and opens its poets.
  void _goTo(MapPlace p) {
    final k = _c.width / d!.w;
    final at = p.at * k;
    final n = math.max(ctl.value.getMaxScaleOnAxis(), 3.4);
    ctl.value = _fit(_v.width / 2 - at.dx * n, _v.height * 0.4 - at.dy * n, n, _v, _c);
    if ((by[p.id] ?? const []).isNotEmpty) _sheet(p.name, by[p.id]!);
  }

  /// Every homeland, the fullest first: a list for whoever prefers names to dots.
  void _placesSheet() {
    final d = this.d!;
    final list = [for (final p in d.places) if ((by[p.id] ?? const []).isNotEmpty) p]..sort((a, b) => by[b.id]!.length.compareTo(by[a.id]!.length));
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (c) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.6,
        maxChildSize: 0.9,
        builder: (c, sc) => ListView(controller: sc, padding: pagePad(context, const EdgeInsets.fromLTRB(16, 0, 16, 30)), children: [
          Text('المواطن', style: TextStyle(fontFamily: 'ReemKufi', fontSize: 22, fontWeight: FontWeight.w700, color: C.accent(c))),
          Text(era.isEmpty ? 'كل العصور' : era, style: TextStyle(fontSize: 14, color: C.muted(c))),
          for (final p in list)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: CircleAvatar(backgroundColor: C.soft(c), child: Text(Ar.num(by[p.id]!.length), style: TextStyle(color: C.accent(c), fontWeight: FontWeight.w700))),
              title: Text(p.name, style: const TextStyle(fontSize: 16.5)),
              subtitle: Text(by[p.id]!.take(3).map((e) => _short(e.name)).join('، '), maxLines: 1, overflow: TextOverflow.ellipsis),
              onTap: () {
                Navigator.pop(c);
                _goTo(p);
              },
            ),
        ]),
      ),
    );
  }

  /// Type a poet's name: the map goes to his homeland.
  Future<void> _search() async {
    final d = this.d!;
    final all = [for (final l in d.byPlace().entries) if (l.key.isNotEmpty) ...l.value];
    final ctlQ = TextEditingController();
    final pick = await showModalBottomSheet<Poet>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (c) => StatefulBuilder(builder: (c, set) {
        final q = Ar.plain(ctlQ.text.trim());
        final hits = q.isEmpty ? const <Poet>[] : [for (final p in all) if (Ar.plain(p.name).contains(q)) p].take(12).toList();
        return Padding(
          padding: EdgeInsets.fromLTRB(16, 0, 16, MediaQuery.of(c).viewInsets.bottom + 20),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: ctlQ, autofocus: true, onChanged: (_) => set(() {}), decoration: const InputDecoration(hintText: 'اسم الشاعر', prefixIcon: Icon(Icons.search_rounded))),
            for (final p in hits) ListTile(contentPadding: EdgeInsets.zero, title: Text(p.name), subtitle: Text(p.era), onTap: () => Navigator.pop(c, p)),
          ]),
        );
      }),
    );
    if (pick == null || !mounted) return;
    if (era.isNotEmpty && pick.era != era) _setEra('');
    final id = d.poetPlace[pick.name];
    final place = d.places.where((p) => p.id == id);
    if (place.isNotEmpty) _goTo(place.first);
  }

  @override
  void initState() {
    super.initState();
    MapData.load().then((v) {
      if (!mounted) return;
      setState(() {
        d = v;
        by = v.byPlace();
        // the eras in the order the library keeps them, each only if it has poets on the map
        final seen = <String>[];
        for (final p in Library.poets) {
          if (p.era.isNotEmpty && !seen.contains(p.era) && v.poetPlace.containsKey(p.name) && p.count > 0) seen.add(p.era);
        }
        eras = seen;
      });
    });
  }

  @override
  void dispose() {
    ctl.dispose();
    super.dispose();
  }

    void _start(Size view, Size child) {
    if (_view != null) return;
    _view = view;
    // The first look shows every homeland at once, from the Gulf to al-Andalus.
    final s = math.max(view.width / child.width, _min);
    ctl.value = _fit(view.width / 2 - child.width / 2 * s, view.height / 2 - child.height / 2 * s, s, view, child);
  }

  /// The view at scale [s] moved by (tx, ty), kept inside the map's edges.
  Matrix4 _fit(double tx, double ty, double s, Size view, Size child) {
    final lx = view.width - child.width * s, ly = view.height - child.height * s;
    final x = lx >= 0 ? lx / 2 : tx.clamp(lx, 0.0).toDouble();
    final y = ly >= 0 ? ly / 2 : ty.clamp(ly, 0.0).toDouble();
    return Matrix4.diagonal3Values(s, s, 1)..setTranslationRaw(x, y, 0);
  }

  void _tap(Offset local, Size child) {
    final d = this.d!;
    final k = child.width / d.w;
    final z = ctl.value.getMaxScaleOnAxis();
    final at = ctl.toScene(local);
    MapPlace? best;
    var bd = 30 / z;
    for (final p in d.places) {
      if ((by[p.id] ?? const []).isEmpty) continue;
      final dist = (p.at * k - at).distance;
      if (dist < bd) {
        bd = dist;
        best = p;
      }
    }
    if (best != null) _sheet(best.name, by[best.id]!);
  }

  void _sheet(String title, List<Poet> list, {String? note}) {
    final sorted = [...list]..sort((a, b) => b.count.compareTo(a.count));
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (c) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: sorted.length > 5 ? 0.6 : 0.42,
        maxChildSize: 0.9,
        builder: (c, sc) => ListView(controller: sc, padding: pagePad(context, const EdgeInsets.fromLTRB(16, 0, 16, 30)), children: [
          Text(title, style: TextStyle(fontFamily: 'ReemKufi', fontSize: 22, fontWeight: FontWeight.w700, color: C.accent(c))),
          Text(note ?? '${Ar.num(sorted.length)} من الشعراء', style: TextStyle(fontSize: 14, color: C.muted(c), height: 1.6)),
          const SizedBox(height: 6),
          for (final p in sorted)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: CircleAvatar(backgroundColor: C.soft(c), child: Text(p.initial, style: TextStyle(color: C.accent(c), fontWeight: FontWeight.w700))),
              title: Text(p.name, style: const TextStyle(fontSize: 16.5)),
              subtitle: Text([if (p.era.isNotEmpty) p.era, if (p.death.isNotEmpty) 'ت ${p.death}'].join(' · ')),
              trailing: const Icon(Icons.chevron_left_rounded),
              onTap: () => openPoet(context, p.name),
            ),
        ]),
      ),
    );
  }

  void _zoom(double f, Size view, Size child) {
    final z = ctl.value.getMaxScaleOnAxis();
    final n = (z * f).clamp(_min, 14.0).toDouble();
    final c = ctl.toScene(Offset(view.width / 2, view.height / 2));
    ctl.value = _fit(view.width / 2 - c.dx * n, view.height / 2 - c.dy * n, n, view, child);
  }

  double _min = 0.3;

  @override
  Widget build(BuildContext context) {
    final d = this.d;
    final unknown = by[''] ?? const <Poet>[];
    return Scaffold(
      appBar: AppBar(title: const Text('خريطة الشعر'), actions: [
        if (d != null) IconButton(tooltip: 'ابحث عن شاعر', onPressed: _search, icon: const Icon(Icons.search_rounded)),
        if (d != null) IconButton(tooltip: 'المواطن', onPressed: _placesSheet, icon: const Icon(Icons.format_list_bulleted_rounded)),
        if (unknown.isNotEmpty)
          IconButton(
            tooltip: 'غير محدّد · ${Ar.num(unknown.length)}',
            onPressed: () => _sheet('غير محدّد', unknown, note: 'شعراء لم يُتحقَّق من موطنهم بعد، فلم يوضعوا على الخريطة'),
            icon: const Icon(Icons.help_outline_rounded),
          ),
      ]),
      body: d == null
          ? const Center(child: CircularProgressIndicator())
          : LayoutBuilder(builder: (context, box) {
              final view = box.biggest;
              final child = Size(view.height * d.w / d.h, view.height);
              _min = math.min(1.0, view.width / child.width);
              _v = view;
              _c = child;
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted && _view == null) setState(() => _start(view, child));
              });
              return Stack(children: [
                // the sea goes on behind the map's own edges
                Positioned.fill(child: ColoredBox(color: C.dark(context) ? const Color(0xFF0E1626) : const Color(0xFFD9E7EC))),
                GestureDetector(
                  onTapUp: (e) => _tap(e.localPosition, child),
                  child: InteractiveViewer(
                    transformationController: ctl,
                    constrained: false,
                    minScale: _min,
                    maxScale: 14,
                    child: SizedBox(
                      width: child.width,
                      height: child.height,
                      child: CustomPaint(
                        painter: _MapPainter(d, by, ctl, dark: C.dark(context), accent: C.accent(context), ink: C.ink(context), muted: C.muted(context)),
                      ),
                    ),
                  ),
                ),
                // the eras along the top: «الكل» shows everyone, one era shows its poets alone
                Positioned(
                  top: 8,
                  left: 0,
                  right: 0,
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Row(children: [
                      for (final e in ['', ...eras])
                        Padding(
                          padding: const EdgeInsetsDirectional.only(end: 8),
                          child: ChoiceChip(
                            label: Text(e.isEmpty ? 'كل العصور' : e),
                            selected: era == e,
                            onSelected: (_) => _setEra(e),
                            backgroundColor: C.card(context).withValues(alpha: 0.94),
                          ),
                        ),
                    ]),
                  ),
                ),
                PositionedDirectional(
                  end: 12,
                  bottom: 28 + MediaQuery.of(context).padding.bottom,
                  child: Column(children: [
                    FloatingActionButton.small(heroTag: 'mapIn', onPressed: () => _zoom(1.6, view, child), child: const Icon(Icons.add_rounded)),
                    const SizedBox(height: 8),
                    FloatingActionButton.small(heroTag: 'mapOut', onPressed: () => _zoom(1 / 1.6, view, child), child: const Icon(Icons.remove_rounded)),
                  ]),
                ),
                PositionedDirectional(
                  start: 12,
                  bottom: 28 + MediaQuery.of(context).padding.bottom,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                    decoration: BoxDecoration(color: C.card(context).withValues(alpha: 0.9), borderRadius: BorderRadius.circular(14)),
                    child: Text('${Ar.num(by.entries.where((e) => e.key.isNotEmpty).fold<int>(0, (a, e) => a + e.value.length))} شاعراً · اضغط الدائرة لتفتح شعراءها', style: TextStyle(fontSize: 12.5, color: C.muted(context))),
                  ),
                ),
              ]);
            }),
    );
  }
}
