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
  Map<String, List<Poet>> byPlace() {
    final m = <String, List<Poet>>{};
    for (final p in Library.poets) {
      if (p.count <= 0 || p.name == 'بلا نسبة') continue;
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
    canvas.drawRect(Offset.zero & size, Paint()..color = dark ? const Color(0xFF0E1626) : const Color(0xFFD6E3E8));
    canvas.save();
    canvas.scale(k);
    canvas.drawPath(d.land, Paint()..color = dark ? const Color(0xFF2B2720) : const Color(0xFFF4ECD8));
    canvas.drawPath(
        d.land,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = (small ? 0.8 : 1.1) * u / k
          ..color = accent.withValues(alpha: 0.55));
    final river = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2 * u / k
      ..color = dark ? const Color(0xFF3F5F86) : const Color(0xFF8FB3CC);
    for (final r in d.rivers) {
      canvas.drawPath(r, river);
    }
    canvas.restore();

    if (z < 2.4 || small) {
      for (final (name, at) in d.regions) {
        _text(canvas, name, at * k, (small ? 11 : 17) * u, muted.withValues(alpha: small ? 0.9 : 0.55), family: 'ReemKufi');
      }
    }
    final dot = Paint()..color = accent;
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5 * u
      ..color = dark ? const Color(0xFF0E1626) : Colors.white;
    for (final p in d.places) {
      final list = by[p.id];
      if (list == null || list.isEmpty) continue;
      final at = p.at * k;
      final r = (small ? 2.2 : (p.big ? 5.5 : 4.0)) * u;
      canvas.drawCircle(at, r, dot);
      if (small) continue;
      canvas.drawCircle(at, r, ring);
      if (p.big || z >= 1.5) {
        _text(canvas, list.length > 1 ? '${p.name} · ${Ar.num(list.length)}' : p.name, at.translate(0, -r - 2 * u), 13.5 * u, ink, bold: true, above: true);
      }
      if (z >= 3.2) {
        final shown = list.take(z >= 6 ? 12 : 4).map((e) => _short(e.name)).toList();
        if (list.length > shown.length) shown.add('+${Ar.num(list.length - shown.length)}');
        _text(canvas, shown.join('\n'), at.translate(0, r + 2 * u), 11.5 * u, ink.withValues(alpha: 0.85));
      }
    }
  }

  @override
  bool shouldRepaint(_MapPainter o) => o.dark != dark || o.by != by || o.accent != accent;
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
          return Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
            child: Material(
              color: C.card(context),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22), side: BorderSide(color: C.line(context))),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () => push(context, const MapScreen()),
                child: Stack(children: [
                  AspectRatio(
                    aspectRatio: d.w / d.h,
                    child: CustomPaint(
                      painter: _MapPainter(d, d.byPlace(), null, dark: C.dark(context), accent: C.accent(context), ink: C.ink(context), muted: C.muted(context), small: true),
                    ),
                  ),
                  PositionedDirectional(
                    bottom: 10,
                    start: 12,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                      decoration: BoxDecoration(color: C.card(context).withValues(alpha: 0.92), borderRadius: BorderRadius.circular(16), border: Border.all(color: C.line(context))),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        Icon(Icons.map_outlined, size: 18, color: C.accent(context)),
                        const SizedBox(width: 6),
                        Text('خريطة الشعر', style: TextStyle(fontFamily: 'ReemKufi', fontSize: 17, fontWeight: FontWeight.w700, color: C.accent(context))),
                      ]),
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

  @override
  void initState() {
    super.initState();
    MapData.load().then((v) {
      if (!mounted) return;
      setState(() {
        d = v;
        by = v.byPlace();
      });
    });
  }

  @override
  void dispose() {
    ctl.dispose();
    super.dispose();
  }

  /// Opens on the Arabian peninsula with Iraq and the Levant around it.
  void _start(Size view, Size child) {
    if (_view != null) return;
    _view = view;
    final d = this.d!;
    final k = child.width / d.w;
    // Najd's dot is the middle of the first view
    final c = d.places.firstWhere((p) => p.id == 'najd', orElse: () => d.places.first).at * k;
    final s = math.max(view.width / (child.width * 0.42), view.height / child.height);
    final tx = view.width / 2 - c.dx * s, ty = view.height / 2 - (c.dy - child.height * 0.06) * s;
    ctl.value = _fit(tx, ty, s, view, child);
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
        if (unknown.isNotEmpty)
          TextButton(
            onPressed: () => _sheet('غير محدّد', unknown, note: 'شعراء لم يُتحقَّق من موطنهم بعد، فلم يوضعوا على الخريطة'),
            child: Text('غير محدّد · ${Ar.num(unknown.length)}'),
          ),
      ]),
      body: d == null
          ? const Center(child: CircularProgressIndicator())
          : LayoutBuilder(builder: (context, box) {
              final view = box.biggest;
              final child = Size(view.height * d.w / d.h, view.height);
              _min = math.min(1.0, view.width / child.width);
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted && _view == null) setState(() => _start(view, child));
              });
              return Stack(children: [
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
                    child: Text('كبّر لترى الأسماء · اضغط النقطة لتفتح شعراءها', style: TextStyle(fontSize: 12.5, color: C.muted(context))),
                  ),
                ),
              ]);
            }),
    );
  }
}
