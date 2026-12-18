import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart' show LatLng;

import '../data.dart';
import '../services/cloud.dart';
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
      (m[poetPlace[p.name] ?? poetPlace[Library.origNameOf(p.name)] ?? ''] ??= []).add(p);
    }
    return m;
  }
}

class MapPlace {
  final String id, name;
  final Offset at;
  final bool big;
  const MapPlace(this.id, this.name, this.at, this.big);

  // The places were laid out on the app's own drawing (tool/map/build_map.py); this turns them back
  // into the earth's longitude and latitude for the real map.
  static final double _k = math.cos(30 * math.pi / 180);
  LatLng get point => LatLng(45.0 - at.dy / 100, at.dx / (_k * 100) - 11.0);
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

/// The real map under the poets: OpenStreetMap's own tiles from the internet, with the place names in
/// Arabic where the land is Arab; nothing of it costs a read of the database. At night the same tiles
/// are turned dark (grey, inverted) instead of asking another source for a dark map.
Widget _tiles(BuildContext context) {
  final layer = TileLayer(
    urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
    userAgentPackageName: 'com.muntaqayat.muntaqayat',
    maxNativeZoom: 18,
  );
  if (!C.dark(context)) return layer;
  return ColorFiltered(
    colorFilter: const ColorFilter.matrix(<double>[
      -0.2126, -0.7152, -0.0722, 0, 255,
      -0.2126, -0.7152, -0.0722, 0, 255,
      -0.2126, -0.7152, -0.0722, 0, 255,
      0, 0, 0, 1, 0,
    ]),
    child: layer,
  );
}

/// From al-Andalus to Khurasan, from the Black Sea to Yemen.
final _world = LatLngBounds(const LatLng(12.0, -10.0), const LatLng(43.0, 64.0));

/// A homeland on the map: a round mark sized by how many poets it holds, the number in it, the name under it.
Widget _pin(BuildContext context, MapPlace p, int n, {bool small = false, VoidCallback? onTap}) {
  final r = small ? 7.0 + math.min(6.0, math.sqrt(n) * 1.6) : 15.0 + math.min(14.0, math.sqrt(n) * 3.6);
  final accent = C.accent(context);
  final mark = Container(
    width: r * 2,
    height: r * 2,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color.lerp(accent, Colors.white, 0.15)!, Color.lerp(accent, Colors.black, 0.2)!]),
      border: Border.all(color: Colors.white, width: small ? 1.5 : 2.5),
      boxShadow: const [BoxShadow(color: Color(0x55000000), blurRadius: 6, offset: Offset(0, 2))],
    ),
    child: small ? null : Text(Ar.num(n), style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: r * 0.72)),
  );
  if (small) return mark;
  return GestureDetector(
    onTap: onTap,
    child: Column(mainAxisSize: MainAxisSize.min, children: [
      mark,
      const SizedBox(height: 2),
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
        decoration: BoxDecoration(color: C.card(context).withValues(alpha: 0.92), borderRadius: BorderRadius.circular(9), boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 4)]),
        child: Text(p.name, maxLines: 1, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: C.ink(context))),
      ),
    ]),
  );
}

/// «خريطة الشعر» in «تصفّح»: the real map with the homelands marked; a tap opens the whole map.
/// The developer (and a supervisor given «ترتيب الأزرار») sees it even when hidden, with a switch under it.
class MapBanner extends StatelessWidget {
  const MapBanner({super.key});
  @override
  Widget build(BuildContext context) => FutureBuilder<MapData>(
        future: MapData.load(),
        builder: (context, s) {
          final d = s.data;
          if (d == null) return const SizedBox.shrink();
          final shown = Store.i.feature('map');
          final staff = Store.i.developer || Cloud.i.modCan('ترتيب الأزرار');
          if (!shown && !staff) return const SizedBox.shrink();
          final by = d.byPlace();
          final nPlaces = by.keys.where((k) => k.isNotEmpty).length;
          final nPoets = by.entries.where((e) => e.key.isNotEmpty).fold<int>(0, (a, e) => a + e.value.length);
          final places = [for (final p in d.places) if ((by[p.id] ?? const []).isNotEmpty) p];
          return Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Opacity(
                opacity: shown ? 1 : 0.55,
                child: Material(
                  color: C.card(context),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24), side: BorderSide(color: C.line(context))),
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
                      AspectRatio(
                        aspectRatio: 2.2,
                        child: IgnorePointer(
                          child: FlutterMap(
                            options: MapOptions(
                              initialCenter: const LatLng(27.5, 27.0),
                              initialZoom: 2.6,
                              initialCameraFit: CameraFit.bounds(bounds: LatLngBounds(const LatLng(14.0, -8.0), const LatLng(40.0, 58.0))),
                              interactionOptions: const InteractionOptions(flags: InteractiveFlag.none),
                            ),
                            children: [
                              _tiles(context),
                              MarkerLayer(markers: [
                                for (final p in places) Marker(point: p.point, width: 30, height: 30, child: _pin(context, p, by[p.id]!.length, small: true)),
                              ]),
                            ],
                          ),
                        ),
                      ),
                    ]),
                  ),
                ),
              ),
              if (staff)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Row(children: [
                    Icon(shown ? Icons.visibility_rounded : Icons.visibility_off_rounded, size: 18, color: shown ? bookGreen : const Color(0xFFB3261E)),
                    const SizedBox(width: 6),
                    Expanded(child: Text(shown ? 'الخريطة مُظهرة للقرّاء' : 'الخريطة مخفية عن القرّاء (تراها أنت)', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: shown ? bookGreen : const Color(0xFFB3261E)))),
                    TextButton(onPressed: () => Store.i.setFeature('map', !shown), child: Text(shown ? 'أخفِها' : 'أظهِرها')),
                  ]),
                ),
            ]),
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
  final mc = MapController();
  MapData? d;
  Map<String, List<Poet>> by = {};
  String era = '';
  List<String> eras = const [];
  double zoom = 4;

  void _setEra(String e) => setState(() {
        era = e;
        by = d!.byPlace(e);
      });

  /// Glides to one homeland and opens its poets.
  void _goTo(MapPlace p) {
    mc.move(p.point, math.max(zoom, 6.5));
    if ((by[p.id] ?? const []).isNotEmpty) _sheet(p.name, by[p.id]!);
  }

  /// Every homeland, the fullest first: a list for whoever prefers names to dots.
  void _placesSheet() {
    final d = this.d!;
    final list = [for (final p in d.places) if ((by[p.id] ?? const []).isNotEmpty) p]..sort((a, b) => by[b.id]!.length.compareTo(by[a.id]!.length));
    showGlassSheet<void>(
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
    final pick = await showGlassSheet<Poet>(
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
    mc.dispose();
    super.dispose();
  }

  void _sheet(String title, List<Poet> list, {String? note}) {
    final sorted = [...list]..sort((a, b) => b.count.compareTo(a.count));
    showGlassSheet<void>(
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

  @override
  Widget build(BuildContext context) {
    final d = this.d;
    final unknown = by[''] ?? const <Poet>[];
    final places = d == null ? const <MapPlace>[] : [for (final p in d.places) if ((by[p.id] ?? const []).isNotEmpty) p];
    // the fullest homelands are drawn last, so they stand on top where two are close
    places.sort((a, b) => by[a.id]!.length.compareTo(by[b.id]!.length));
    final glass = C.card(context).withValues(alpha: 0.9);
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        title: const Text('خريطة الشعر'),
        actions: [
          if (d != null) IconButton.filledTonal(tooltip: 'ابحث عن شاعر', onPressed: _search, icon: const Icon(Icons.search_rounded)),
          if (d != null) IconButton.filledTonal(tooltip: 'المواطن', onPressed: _placesSheet, icon: const Icon(Icons.format_list_bulleted_rounded)),
          if (unknown.isNotEmpty)
            IconButton.filledTonal(
              tooltip: 'غير محدّد · ${Ar.num(unknown.length)}',
              onPressed: () => _sheet('غير محدّد', unknown, note: 'شعراء لم يُتحقَّق من موطنهم بعد، فلم يوضعوا على الخريطة'),
              icon: const Icon(Icons.help_outline_rounded),
            ),
          const SizedBox(width: 6),
        ],
      ),
      body: d == null
          ? const Center(child: CircularProgressIndicator())
          : Stack(children: [
              FlutterMap(
                mapController: mc,
                options: MapOptions(
                  // a start inside the bounds below, before the fit to the Arab lands is worked out
                  initialCenter: const LatLng(27.5, 27.0),
                  initialZoom: 3.6,
                  initialCameraFit: CameraFit.bounds(bounds: _world, padding: const EdgeInsets.fromLTRB(10, 110, 10, 60)),
                  minZoom: 2.5,
                  maxZoom: 13,
                  cameraConstraint: CameraConstraint.containCenter(bounds: LatLngBounds(const LatLng(5, -15), const LatLng(48, 70))),
                  onMapReady: () => mc.fitCamera(CameraFit.bounds(bounds: _world, padding: const EdgeInsets.fromLTRB(10, 110, 10, 60))),
                  interactionOptions: const InteractionOptions(flags: InteractiveFlag.all & ~InteractiveFlag.rotate),
                  onPositionChanged: (cam, _) {
                    if ((cam.zoom - zoom).abs() > 0.4) setState(() => zoom = cam.zoom);
                  },
                ),
                children: [
                  _tiles(context),
                  MarkerLayer(markers: [
                    for (final p in places)
                      Marker(
                        point: p.point,
                        width: 120,
                        height: 82,
                        alignment: const Alignment(0, 0.32),
                        child: _pin(context, p, by[p.id]!.length, onTap: () => _sheet(p.name, by[p.id]!)),
                      ),
                  ]),
                  const RichAttributionWidget(
                    alignment: AttributionAlignment.bottomLeft,
                    showFlutterMapAttribution: false,
                    attributions: [TextSourceAttribution('OpenStreetMap'), TextSourceAttribution('CARTO')],
                  ),
                ],
              ),
              // the eras along the top: «كل العصور» shows everyone, one era shows its poets alone
              Positioned(
                top: MediaQuery.of(context).padding.top + kToolbarHeight + 4,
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
                          backgroundColor: glass,
                          elevation: 3,
                        ),
                      ),
                  ]),
                ),
              ),
              PositionedDirectional(
                end: 12,
                bottom: 40 + MediaQuery.of(context).padding.bottom,
                child: Column(children: [
                  FloatingActionButton.small(heroTag: 'mapIn', onPressed: () => mc.move(mc.camera.center, mc.camera.zoom + 1), child: const Icon(Icons.add_rounded)),
                  const SizedBox(height: 8),
                  FloatingActionButton.small(heroTag: 'mapOut', onPressed: () => mc.move(mc.camera.center, mc.camera.zoom - 1), child: const Icon(Icons.remove_rounded)),
                  const SizedBox(height: 8),
                  FloatingActionButton.small(heroTag: 'mapAll', tooltip: 'الخريطة كلها', onPressed: () => mc.fitCamera(CameraFit.bounds(bounds: _world, padding: const EdgeInsets.fromLTRB(10, 110, 10, 60))), child: const Icon(Icons.public_rounded)),
                ]),
              ),
              PositionedDirectional(
                start: 12,
                bottom: 40 + MediaQuery.of(context).padding.bottom,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                  decoration: BoxDecoration(color: glass, borderRadius: BorderRadius.circular(14), boxShadow: const [BoxShadow(color: Color(0x22000000), blurRadius: 8)]),
                  child: Text('${Ar.num(by.entries.where((e) => e.key.isNotEmpty).fold<int>(0, (a, e) => a + e.value.length))} شاعراً · اضغط الدائرة لتفتح شعراءها', style: TextStyle(fontSize: 12.5, color: C.muted(context))),
                ),
              ),
            ]),
    );
  }
}
