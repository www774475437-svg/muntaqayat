import 'dart:math';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../data.dart';
import '../main.dart' show shellTab;
import '../services/cloud.dart';
import '../ui.dart';
import 'cloud_ui.dart';
import 'devplus.dart';
import 'golden.dart';
import 'lists.dart';
import 'vault.dart';
import 'majlis.dart';
import 'majlis_plus.dart';
import 'medals.dart';
import 'poem.dart';
import 'sharh.dart';
import 'shawahid.dart';

// «قوافي»: the middle tab. A wall of verses that scrolls one page at a time:
// verses quoted from the library and poems the members wrote themselves.
// Poetry only (no prose), no comments, no pictures.

String _since(int ms) {
  final d = DateTime.fromMillisecondsSinceEpoch(ms);
  return '${Hijri.gMonths[d.month - 1]} ${Ar.num(d.year)}';
}

int _n(dynamic v) => v is num ? (v < 0 ? 0 : v.toInt()) : 0;

const meters = [
  'الطويل', 'المديد', 'البسيط', 'الوافر', 'الكامل', 'الهزج', 'الرجز', 'الرمل', //
  'السريع', 'المنسرح', 'الخفيف', 'المضارع', 'المقتضب', 'المجتث', 'المتقارب', 'المتدارك',
];

const purposes = [
  'الحكمة', 'الزهد والرقائق', 'المدح', 'الرثاء', 'الفخر والحماسة', 'الوصف', //
  'الإخوانيات', 'الحنين والوطن', 'الشكوى', 'النصيحة', 'الاعتذار', 'المناسبات',
];

const countries = [
  ('🇸🇦', 'السعودية'), ('🇾🇪', 'اليمن'), ('🇪🇬', 'مصر'), ('🇸🇾', 'سوريا'), ('🇮🇶', 'العراق'), //
  ('🇯🇴', 'الأردن'), ('🇵🇸', 'فلسطين'), ('🇱🇧', 'لبنان'), ('🇰🇼', 'الكويت'), ('🇦🇪', 'الإمارات'),
  ('🇶🇦', 'قطر'), ('🇧🇭', 'البحرين'), ('🇴🇲', 'عُمان'), ('🇸🇩', 'السودان'), ('🇱🇾', 'ليبيا'),
  ('🇹🇳', 'تونس'), ('🇩🇿', 'الجزائر'), ('🇲🇦', 'المغرب'), ('🇲🇷', 'موريتانيا'), ('🇸🇴', 'الصومال'),
  ('🇹🇷', 'تركيا'), ('🇺🇸', 'أمريكا'), ('🇬🇧', 'بريطانيا'), ('🌍', 'بلد آخر'),
];

String flagOf(String country) => countries.where((c) => c.$2 == country).map((c) => c.$1).firstOrNull ?? '';

// ------------------------------------------------------------ marks and badges

/// «gold» for the developer, «blue» for a subscriber.
String markOf(Map u) {
  final g = u['grants'];
  if (g is Map && g['dev'] == true) return 'gold';
  return Cloud.isPlus(u) ? 'blue' : '';
}

List<String> titlesOf(Map u) {
  final g = u['grants'];
  return g is Map && g['titles'] is List ? [for (final t in g['titles'] as List) '$t'] : [];
}

/// The verification mark beside a name: golden for the developer, blue for subscribers.
class VerifiedMark extends StatelessWidget {
  final String kind;
  final double size;
  const VerifiedMark(this.kind, {super.key, this.size = 18});
  @override
  Widget build(BuildContext context) {
    if (kind != 'gold' && kind != 'blue') return const SizedBox.shrink();
    final gold = kind == 'gold';
    return Tooltip(
      message: gold ? 'حساب المطوّر' : 'مشترك',
      child: Padding(
        padding: const EdgeInsetsDirectional.only(start: 4),
        child: ShaderMask(
          shaderCallback: (r) => LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: gold ? const [Color(0xFFFFE08A), Color(0xFFD4A72C), Color(0xFF9C7314)] : const [Color(0xFF6CC4FF), Color(0xFF1D9BF0), Color(0xFF0F6FB8)],
          ).createShader(r),
          child: Icon(Icons.verified_rounded, size: size, color: Colors.white),
        ),
      ),
    );
  }
}

/// A name followed by its mark, on one line.
class MarkedName extends StatelessWidget {
  final String name;
  final String mark;
  final TextStyle style;

  /// The badges the developer gave this writer, drawn small after the mark.
  final dynamic titles;
  const MarkedName(this.name, this.mark, {super.key, required this.style, this.titles});
  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        Flexible(child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: style)),
        VerifiedMark(mark, size: (style.fontSize ?? 16) * 0.85),
        MiniTitles(titles, size: ((style.fontSize ?? 16) * 0.8).clamp(13, 18).toDouble()),
      ]);
}

/// The badge of those who registered first: bronze, unlike the gold, blue and supervisor marks.
const earlyTitle = 'من الأوائل';
const bronze = Color(0xFFCD7F32);

/// A writer's badges as small icons beside his name (the first registrants' one in bronze).
/// A tap on an icon says which badge it is.
class MiniTitles extends StatelessWidget {
  final dynamic titles;
  final double size;
  const MiniTitles(this.titles, {super.key, this.size = 15});
  @override
  Widget build(BuildContext context) {
    final list = titles is List ? [for (final t in titles as List) '$t'] : const <String>[];
    if (list.isEmpty) return const SizedBox.shrink();
    // the bronze badge first, then at most three more
    final shown = [if (list.contains(earlyTitle)) earlyTitle, ...list.where((t) => t != earlyTitle && t != 'تحت التجربة')].take(4);
    return Row(mainAxisSize: MainAxisSize.min, children: [
      for (final t in shown)
        Padding(
          padding: const EdgeInsetsDirectional.only(start: 4),
          child: Tooltip(
            message: t,
            triggerMode: TooltipTriggerMode.tap,
            child: Icon(titlePresets[t] ?? Icons.workspace_premium_rounded, size: size, color: t == earlyTitle ? bronze : const Color(0xFFB08A3E)),
          ),
        ),
    ]);
  }
}

/// Badges the developer gives («الشارح», «المقتبس»…).
const titlePresets = {
  'من الأوائل': Icons.looks_one_rounded,
  'الشارح': Icons.menu_book_rounded,
  'المقتبس': Icons.format_quote_rounded,
  'شاعر موثّق': Icons.history_edu_rounded,
  'الناقد': Icons.rate_review_outlined,
  'الراوية': Icons.record_voice_over_outlined,
  'المحقّق': Icons.fact_check_outlined,
  'المعلّم': Icons.school_outlined,
  'المشرف': Icons.admin_panel_settings_outlined,
  'صديق التطبيق': Icons.handshake_outlined,
  'النابغة': Icons.military_tech_rounded,
  'المحرّر': Icons.edit_note_rounded,
  'المصحّح': Icons.rule_rounded,
  'المراقب': Icons.visibility_outlined,
  'الكاشف': Icons.search_rounded,
  'المشكِّل': Icons.spellcheck_rounded,
  'الموثِّق': Icons.source_outlined,
  'الحافظ': Icons.workspace_premium_outlined,
  'تحت التجربة': Icons.hourglass_bottom_rounded,
};

class TitleBadge extends StatelessWidget {
  final String title;
  const TitleBadge(this.title, {super.key});
  @override
  Widget build(BuildContext context) {
    final early = title == earlyTitle;
    final gold = early ? bronze : const Color(0xFFD9B45A);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: const LinearGradient(colors: [Color(0xFF2A211A), Color(0xFF3B2E22)]),
        border: Border.all(color: gold, width: 1.2),
        boxShadow: [BoxShadow(color: gold.withValues(alpha: 0.25), blurRadius: 8)],
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(titlePresets[title] ?? Icons.workspace_premium_rounded, size: 15, color: gold),
        const SizedBox(width: 5),
        Text(title, style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: early ? const Color(0xFFF0C9A0) : const Color(0xFFF3DFA6))),
      ]),
    );
  }
}

/// The colours a reader may choose for his monogram (no pictures in the app).
const inks = [
  Color(0xFF8C4A2F), Color(0xFFB08A3E), Color(0xFF2F6B4F), Color(0xFF23395B), //
  Color(0xFF5B2A4E), Color(0xFF1E1B16), Color(0xFF7A2626), Color(0xFF3E5C66),
];
const inkNames = ['حِنّاء', 'ذهب', 'زمرّد', 'ليل', 'شفق', 'حِبر', 'عقيق', 'رماد البحر'];

/// The first letter of the name, written large in ruqʿa inside rings.
class Monogram extends StatelessWidget {
  final String name;
  final int hue;
  final int points;
  final double size;

  /// The member's account: when he has an accepted picture, it fills the circle in place of the letter.
  final String uid;
  const Monogram({super.key, required this.name, this.hue = 0, this.points = 0, this.size = 44, this.uid = ''});

  static String letter(String name) {
    var n = name.trim();
    if (n.startsWith('ال') && n.length > 2) n = n.substring(2);
    return n.isEmpty ? 'ق' : String.fromCharCode(n.runes.first);
  }

  @override
  Widget build(BuildContext context) {
    final ink = inks[hue.clamp(0, inks.length - 1)];
    final ring = Majlis.rankColors[Majlis.rankIndex(Majlis.levelOf(points))];
    return Container(
      width: size,
      height: size,
      padding: EdgeInsets.all(size * 0.045),
      decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: ring, width: max(1.2, size * 0.035))),
      child: Container(
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(colors: [Color.lerp(ink, Colors.white, 0.18)!, ink], center: const Alignment(-0.3, -0.4), radius: 1.1),
          boxShadow: [BoxShadow(color: ink.withValues(alpha: 0.35), blurRadius: size * 0.18, offset: Offset(0, size * 0.06))],
        ),
        child: _face(),
      ),
    );
  }

  Widget _letter() => Padding(
        padding: EdgeInsets.only(bottom: size * 0.08),
        child: Text(letter(name), style: TextStyle(fontFamily: 'ArefRuqaa', fontSize: size * 0.5, height: 1, fontWeight: FontWeight.w700, color: const Color(0xFFFBF3DF))),
      );

  /// The accepted picture if there is one (from the storage repository's list: no database read), else the letter.
  Widget _face() {
    if (uid.isEmpty || uid == 'null' || !Vault.backgrounds) return _letter();
    if (uid == Vault.ownUid && Vault.ownBytes != null) {
      return ClipOval(child: Image.memory(Vault.ownBytes!, width: size, height: size, fit: BoxFit.cover, gaplessPlayback: true));
    }
    return FutureBuilder<Map<String, dynamic>>(
      future: Vault.index(),
      initialData: Vault.indexNow,
      builder: (context, snap) {
        final v = snap.data?[uid];
        if (v == null) return _letter();
        // kept on the phone once fetched: a new picture has a new address, so the old one is never shown again
        return ClipOval(
          child: CachedNetworkImage(
            imageUrl: Vault.fileUrl(uid, v),
            width: size,
            height: size,
            fit: BoxFit.cover,
            fadeInDuration: const Duration(milliseconds: 150),
            errorWidget: (_, __, ___) => _letter(),
            placeholder: (_, __) => _letter(),
          ),
        );
      },
    );
  }
}

// ------------------------------------------------------------ the items on the wall

class WallItem {
  final Doc? post; // a published post
  final Poem? poem; // a verse from the library
  final int verse;
  const WallItem.post(Doc this.post)
      : poem = null,
        verse = 0;
  const WallItem.library(Poem this.poem, this.verse) : post = null;

  bool get own => post?['kind'] == 'own';
  /// A verse a scholar cited is not one of the library's poems, so it has no poem page to open.
  bool get cited => poem != null && poem!.cite.isNotEmpty;
  Poem? get source => cited ? null : (poem ?? (post == null || own ? null : Library.byId[_n(post!['poem'])]));
  String get key => post != null ? 'p${post!['id']}' : 'l${poem!.id}:$verse';

  /// The verses shown on the page.
  List<List<String>> get lines {
    if (own) {
      return [
        for (final l in post!['lines'] as List? ?? [])
          if (l is Map) [for (final h in ['${l['a'] ?? ''}', '${l['b'] ?? ''}']) if (h.trim().isNotEmpty) h]
      ];
    }
    if (post != null) {
      return [
        <String>['${post!['a']}', if ('${post!['b'] ?? ''}'.isNotEmpty) '${post!['b']}'],
        // the verses after the first, when several were quoted in a row
        for (final l in post!['more'] as List? ?? const [])
          if (l is Map && '${l['a'] ?? ''}'.trim().isNotEmpty) <String>['${l['a']}', if ('${l['b'] ?? ''}'.isNotEmpty) '${l['b']}'],
      ];
    }
    final p = poem!;
    final out = <List<String>>[p.lines[verse]];
    if (verse + 1 < p.lines.length && !p.gone(verse + 2) && p.lines[verse].length > 1) out.add(p.lines[verse + 1]);
    return out;
  }

  String get poet => own ? '${post!['name']}' : (post != null ? '${post!['poet']}' : poem!.poet);
}

/// A poem written by a member, as a [Poem] so the share card can draw it.
Poem asPoem(Doc post, List<List<String>> lines) => Poem.fromJson({
      'id': 0,
      'ch': 0,
      'sec': 0,
      'page': 0,
      'lines': lines,
      'notes': <String>[],
      'poet': '${post['name']}',
      'flags': <String>[],
      'src': 'member',
    });

/// A verse a scholar cited, as a [Poem] for the feed, carrying who cited it and where.
Poem shahidPoem(Shahid x, int n) => Poem.fromJson({
      'id': -1 - n,
      'ch': 0,
      'sec': 0,
      'page': 0,
      'lines': x.lines,
      'notes': <String>[],
      'poet': x.poet.isEmpty ? 'بلا نسبة' : x.poet,
      'flags': <String>[],
      'src': 'shahid',
      'cite': x.citeLine,
      'citeScholar': x.scholar,
    });

/// Open the page of the member who wrote or quoted the post.
void openMember(BuildContext context, {required String uid, required String name, String publicId = ''}) =>
    push(context, MemberScreen(uid: uid, name: name, publicId: publicId));

// ------------------------------------------------------------ the tab

class QawafiScreen extends StatefulWidget {
  const QawafiScreen({super.key});
  @override
  State<QawafiScreen> createState() => _QawafiScreenState();
}

class _QawafiScreenState extends State<QawafiScreen> {
  static const filters = ['استكشف', 'أشعار الأعضاء', 'اقتباسات', 'أتابعهم'];
  int filter = 0;
  String purpose = '';
  bool loading = true;
  List<Doc> posts = [];
  List<WallItem> items = [];
  final _rnd = Random();
  final _seen = <String>{};
  // What the reader already passed, on any day: kept on the phone, so «استكشف» brings what is
  // new to him, and an old page comes back only now and then.
  List<String> _passedList = [];
  Set<String> _passed = {};
  SharedPreferences? _prefs;
  PageController _page = PageController();

  bool _old(String key) => _passed.contains(key) && _rnd.nextInt(12) != 0;

  void _pass(int i) {
    if (i < 0 || i >= items.length) return;
    final k = items[i].key;
    if (!_passed.add(k)) return;
    _passedList.add(k);
    if (_passedList.length > 6000) {
      _passedList = _passedList.sublist(_passedList.length - 5000);
      _passed = _passedList.toSet();
    }
    _prefs?.setStringList('wallPassed', _passedList);
  }

  bool _started = false, _fetched = false;

  // Where the reader stands in the feed, and the pull that renews it from its first page.
  int _at = 0;
  double _pull = 0;
  int _lastFetch = 0;

  /// Renews the feed: new posts are read from the server at most once a minute (to spare the
  /// reads); within that minute the feed is only dealt again from what the phone holds.
  Future<void> _renew() async {
    if (loading) return;
    HapticFeedback.mediumImpact();
    final now = DateTime.now().millisecondsSinceEpoch;
    final fresh = now - _lastFetch > 60000;
    if (fresh) _lastFetch = now;
    _pull = 0;
    _at = 0;
    // a new controller, so the renewed feed opens on its first page
    final old = _page;
    _page = PageController();
    await _load(refresh: fresh);
    old.dispose();
  }

  /// A pull down on the first page renews the feed.
  bool _onScroll(ScrollNotification n) {
    if (n.metrics.axis != Axis.vertical || n.depth != 0) return false;
    if (_at != 0) return false;
    if (n is OverscrollNotification && n.overscroll < 0 && n.dragDetails != null) {
      _pull -= n.overscroll;
    } else if (n is ScrollUpdateNotification && n.dragDetails != null && n.metrics.pixels < n.metrics.minScrollExtent) {
      _pull = n.metrics.minScrollExtent - n.metrics.pixels;
    } else if (n is ScrollEndNotification) {
      _pull = 0;
    }
    if (_pull > 70) _renew();
    return false;
  }

  @override
  void initState() {
    super.initState();
    shellTab.addListener(_visit);
    Cloud.i.addListener(_cloud);
    _visit();
  }

  /// The wall is read from the server only when the reader opens the tab.
  void _visit() {
    if (shellTab.value == 2 && !_started) {
      _started = true;
      _load();
    }
  }

  void _cloud() {
    if (_started && !_fetched && Cloud.i.ready && mounted) _load();
  }

  @override
  void dispose() {
    shellTab.removeListener(_visit);
    Cloud.i.removeListener(_cloud);
    _page.dispose();
    super.dispose();
  }

  Future<void> _load({bool refresh = false}) async {
    setState(() => loading = true);
    if (_prefs == null) {
      _prefs = await SharedPreferences.getInstance();
      _passedList = _prefs!.getStringList('wallPassed') ?? [];
      _passed = _passedList.toSet();
    }
    if (Cloud.i.ready) _fetched = true;
    posts = await Cloud.i.wall(refresh: refresh);
    if (!mounted) return;
    _rebuild();
    setState(() => loading = false);
  }

  /// One verse from the library, never twice in a session.
  WallItem? _libraryVerse() {
    // Now and then a verse a scholar cited, of those the developer chose to show.
    if (purpose.isEmpty && Store.i.shShown.isNotEmpty && _rnd.nextInt(4) == 0) {
      final sh = Library.shawahid;
      for (var tries = 0; tries < 12; tries++) {
        final n = _rnd.nextInt(sh.length);
        if (!sh[n].shown || sh[n].lines.isEmpty) continue;
        final it = WallItem.library(shahidPoem(sh[n], n), 0);
        if (_old(it.key)) continue;
        if (_seen.add(it.key)) return it;
      }
    }
    final all = Library.poems;
    if (all.isEmpty) return null;
    for (var tries = 0; tries < 80; tries++) {
      final p = all[_rnd.nextInt(all.length)];
      if (p.lines.isEmpty) continue;
      var v = _rnd.nextInt(p.lines.length);
      if (v.isOdd && p.lines.length > 1) v--;
      if (p.gone(v + 1)) continue;
      if (purpose.isNotEmpty && !_fits(p)) continue;
      final it = WallItem.library(p, v);
      // when he has passed nearly everything, the old returns rather than an empty wall
      if (tries < 60 && _old(it.key)) continue;
      if (_seen.add(it.key)) return it;
    }
    return null;
  }

  bool _fits(Poem p) {
    final want = Ar.norm(purpose.split(' ').first.replaceFirst('ال', ''));
    return Ar.norm(p.chapterName).contains(want);
  }

  bool _keep(Doc d) {
    final own = d['kind'] == 'own';
    if (Cloud.i.hiddenAuthors.contains('${d['uid']}')) return false;
    if (filter == 1 && !own) return false;
    if (filter == 2 && own) return false;
    if (filter == 3) {
      final f = List<String>.from(Cloud.i.profile['following'] as List? ?? []);
      if (!f.contains(d['uid']) && !Cloud.i.following.containsKey('${d['publicId']}')) return false;
    }
    if (purpose.isNotEmpty) {
      if (own) return d['purpose'] == purpose;
      final p = Library.byId[_n(d['poem'])];
      return p != null && _fits(p);
    }
    return true;
  }

  // Members' posts are spread out: the same member never comes twice running, and when many
  // members post he comes back only after some thirty to fifty others. Every renewal deals a
  // new order, so a post does not keep its place.
  final _lastOf = <String, int>{};
  int _dealt = 0;

  /// The posts in the order they are shown; a null is a place for a verse from the library,
  /// put in when only members who posted a moment ago are left.
  List<Doc?> _spread(List<Doc> src) {
    final byUid = <String, List<Doc>>{};
    final at = <Doc, int>{};
    for (var i = 0; i < src.length; i++) {
      at[src[i]] = i;
      byUid.putIfAbsent('${src[i]['uid']}', () => []).add(src[i]);
    }
    final names = {..._lastOf.keys, ...byUid.keys}.length;
    var gap = filter == 3 ? min(2, names - 1) : min(30 + _rnd.nextInt(21), names - 1);
    if (gap < 0) gap = 0;
    final out = <Doc?>[];
    var left = src.length, idle = 0;
    String? prev;
    while (left > 0) {
      final ready = [
        for (final e in byUid.entries)
          if (e.value.isNotEmpty && _dealt - (_lastOf[e.key] ?? -100000) > gap) e.key
      ];
      String? who;
      if (ready.isNotEmpty) {
        // the newer posts first, with a little chance among the newest few
        ready.sort((a, b) => at[byUid[a]!.first]!.compareTo(at[byUid[b]!.first]!));
        who = ready[_rnd.nextInt(min(4, ready.length))];
      } else if (idle < 6) {
        out.add(null);
        _dealt++;
        idle++;
        continue;
      } else {
        // only the same few remain: the one who waited longest, and not the last one if another is left
        final rest = [for (final e in byUid.entries) if (e.value.isNotEmpty) e.key]
          ..sort((a, b) => (_lastOf[a] ?? 0).compareTo(_lastOf[b] ?? 0));
        who = rest.firstWhere((k) => k != prev, orElse: () => rest.first);
      }
      idle = 0;
      out.add(byUid[who]!.removeAt(0));
      _lastOf[who] = _dealt++;
      prev = who;
      left--;
    }
    return out;
  }

  void _rebuild() {
    _seen.clear();
    _lastOf.clear();
    _dealt = 0;
    final out = <WallItem>[];
    final mix = filter == 0 || filter == 2;
    final dealt = _spread([
      for (final d in posts)
        if (_keep(d) && !(filter == 0 && _old('p${d['id']}'))) d
    ]);
    var n = 0;
    for (final d in dealt) {
      if (d == null) {
        if (mix) {
          final l = _libraryVerse();
          if (l != null) out.add(l);
        }
        continue;
      }
      out.add(WallItem.post(d));
      if (mix && (n++).isOdd) {
        final l = _libraryVerse();
        if (l != null) out.add(l);
      }
    }
    if (mix) _more(out, 24);
    items = out;
    _at = 0;
    if (_page.hasClients) _page.jumpToPage(0);
  }

  void _more(List<WallItem> into, int n) {
    for (var i = 0; i < n; i++) {
      final l = _libraryVerse();
      if (l != null) into.add(l);
    }
  }

  Future<void> _onPage(int i) async {
    if ((i >= 3) != (_at >= 3)) {
      setState(() => _at = i);
    } else {
      _at = i;
    }
    // the page he left is one he has seen
    _pass(i - 1);
    if (i < items.length - 6) return;
    final before = posts.length;
    if (!Cloud.i.wallEnd && Cloud.i.ready) {
      posts = await Cloud.i.wall(more: true);
      if (!mounted) return;
    }
    setState(() {
      final mix = filter == 0 || filter == 2;
      final dealt = _spread([
        for (final d in posts.skip(before))
          if (_keep(d) && !(filter == 0 && _old('p${d['id']}'))) d
      ]);
      for (final d in dealt) {
        if (d != null) {
          items.add(WallItem.post(d));
        } else if (mix) {
          final l = _libraryVerse();
          if (l != null) items.add(l);
        }
      }
      if (mix) _more(items, 16);
    });
  }

  void _setFilter(int f) {
    if (f == filter && purpose.isEmpty) return;
    HapticFeedback.selectionClick();
    setState(() {
      filter = f;
      _page.dispose();
      _page = PageController();
      _rebuild();
    });
  }

  Future<void> _pickPurpose() async {
    final r = await showGlassSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Text('الغرض', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
            const SizedBox(height: 12),
            Wrap(spacing: 8, runSpacing: 8, children: [
              ChoiceChip(label: const Text('كل الأغراض'), selected: purpose.isEmpty, onSelected: (_) => Navigator.pop(c, '')),
              for (final p in purposes) ChoiceChip(label: Text(p), selected: purpose == p, onSelected: (_) => Navigator.pop(c, p)),
            ]),
          ]),
        ),
      ),
    );
    if (r == null || !mounted) return;
    setState(() {
      purpose = r;
      _page.dispose();
      _page = PageController();
      _rebuild();
    });
  }

  Future<void> _publish() async {
    HapticFeedback.selectionClick();
    final r = await showGlassSheet<int>(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Text('انشر في «قوافي»', style: TextStyle(fontSize: 21, fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            Text('شعر فقط: لا نثر ولا صور.', style: TextStyle(color: C.muted(c))),
            const SizedBox(height: 16),
            _choice(c, Icons.edit_note_rounded, 'من شعري', 'قصيدة أو أبيات كتبتها أنت (قصيدتان في اليوم)', () => Navigator.pop(c, 0)),
            const SizedBox(height: 10),
            if (Store.i.feature('pubOwn')) ...[
              _choice(c, Icons.inventory_2_outlined, 'مسودّاتي', Store.i.drafts.isEmpty ? 'ما كتبته وحفظته قبل نشره' : '${Ar.num(Store.i.drafts.length)} محفوظة عندك', () => Navigator.pop(c, 2)),
              const SizedBox(height: 10),
            ],
            _choice(c, Icons.format_quote_rounded, 'اقتباس من المنتقيات', 'بيت من شعر التطبيق يظهر في صفحتك (عشرة في اليوم)', () => Navigator.pop(c, 1)),
          ]),
        ),
      ),
    );
    if (r == null || !mounted) return;
    if (r == 0 && !Store.i.feature('pubOwn') || r == 1 && !Store.i.feature('pubQuote')) {
      toast(context, 'النشر متوقف الآن من المطوّر.');
      return;
    }
    if (!await needAccount(context, 'تنشر شعرك واقتباساتك فتظهر في صفحتك وفي «قوافي».') || !mounted) return;
    await push2(context, r == 0 ? const PublishOwnScreen() : (r == 2 ? const DraftsScreen() : const QuotePickerScreen()));
    if (!mounted) return;
    posts = await Cloud.i.wall();
    if (mounted) setState(_rebuild);
  }

  Widget _choice(BuildContext c, IconData icon, String title, String sub, VoidCallback onTap) => Material(
        color: C.card(c),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20), side: BorderSide(color: C.line(c))),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(children: [
              Icon(icon, size: 30, color: C.accent(c)),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(title, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: C.ink(c))),
                  Text(sub, style: TextStyle(fontSize: 13.5, color: C.muted(c))),
                ]),
              ),
            ]),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    return Scaffold(
      body: NotificationListener<ScrollNotification>(
        // the sideways filters must not shrink the bottom bar
        onNotification: (n) => n.metrics.axis == Axis.horizontal,
        child: Stack(children: [
          Positioned.fill(
            child: loading
                ? const Center(child: CircularProgressIndicator())
                : items.isEmpty
                    ? Center(
                        child: EmptyNote(
                            Icons.history_edu_rounded, filter == 3 ? 'لا شيء ممن تتابعهم بعد. تابع القرّاء من صفحاتهم.' : 'لا شعر هنا بعد. كن أول من ينشر.'))
                    : NotificationListener<ScrollNotification>(
                        onNotification: _onScroll,
                        child: PageView.builder(
                          controller: _page,
                          scrollDirection: Axis.vertical,
                          itemCount: items.length,
                          onPageChanged: _onPage,
                          itemBuilder: (context, i) => WallPage(
                            key: ValueKey(items[i].key),
                            item: items[i],
                            onGone: () => setState(() => items.removeAt(i)),
                          ),
                        ),
                      ),
          ),
          // far down the feed: one tap goes back to the top and renews it
          if (!loading && items.isNotEmpty && _at >= 3)
            Positioned(
              top: top + 62,
              left: 0,
              right: 0,
              child: Center(
                child: Material(
                  color: C.accent(context),
                  elevation: 5,
                  shadowColor: Colors.black38,
                  shape: const StadiumBorder(),
                  child: InkWell(
                    customBorder: const StadiumBorder(),
                    onTap: _renew,
                    child: const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 18, vertical: 9),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        Icon(Icons.arrow_upward_rounded, size: 18, color: Colors.white),
                        SizedBox(width: 6),
                        Text('منشورات جديدة', style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: Colors.white)),
                      ]),
                    ),
                  ),
                ),
              ),
            ),
          // the filters along the top
          Positioned(
            top: top + 8,
            left: 0,
            right: 0,
            child: SizedBox(
              height: 44,
              child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 12), children: [
                _pill(context, 'انشر', on: true, icon: Icons.edit_rounded, onTap: _publish),
                const SizedBox(width: 8),
                for (var i = 0; i < filters.length; i++) ...[
                  _pill(context, filters[i], selected: filter == i, onTap: () => _setFilter(i)),
                  const SizedBox(width: 8),
                ],
                _pill(context, purpose.isEmpty ? 'الغرض' : purpose, selected: purpose.isNotEmpty, icon: Icons.tune_rounded, onTap: _pickPurpose),
                const SizedBox(width: 8),
                _pill(context, '', icon: Icons.refresh_rounded, onTap: _renew),
                const SizedBox(width: 8),
                ListenableBuilder(
                  listenable: Cloud.i,
                  builder: (context, _) => GestureDetector(
                    onTap: () async {
                      if (!await needAccount(context, 'صفحتك فيها شعرك واقتباساتك ومن يتابعك.') || !context.mounted) return;
                      final c = Cloud.i;
                      openMember(context, uid: c.uid, name: c.name, publicId: c.publicId);
                    },
                    child: Monogram(name: Cloud.i.signedIn ? Cloud.i.name : 'ق', hue: _n(Cloud.i.profile['hue']), points: _n(Cloud.i.profile['points']), size: 42, uid: Cloud.i.signedIn ? '${Cloud.i.uid}' : ''),
                  ),
                ),
              ]),
            ),
          ),
        ]),
      ),
    );
  }

  Widget _pill(BuildContext context, String text, {bool selected = false, bool on = false, IconData? icon, required VoidCallback onTap}) {
    final bg = on ? C.accent(context) : (selected ? C.ink(context) : C.bar(context).withValues(alpha: 0.9));
    final fg = on || selected ? (on ? Colors.white : C.bg(context)) : C.ink(context);
    return Material(
      color: bg,
      shape: StadiumBorder(side: BorderSide(color: on || selected ? Colors.transparent : C.line(context))),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: text.isEmpty ? 10 : 16),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            if (icon != null) Icon(icon, size: 18, color: fg),
            if (icon != null && text.isNotEmpty) const SizedBox(width: 6),
            if (text.isNotEmpty) Text(text, style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: fg)),
          ]),
        ),
      ),
    );
  }
}

Future<void> push2(BuildContext context, Widget page) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));

// ------------------------------------------------------------ one page of the wall

class WallPage extends StatefulWidget {
  final WallItem item;
  final VoidCallback onGone;
  const WallPage({super.key, required this.item, required this.onGone});
  @override
  State<WallPage> createState() => _WallPageState();
}

class _WallPageState extends State<WallPage> with TickerProviderStateMixin {
  late final AnimationController _in = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100))..forward();
  late final AnimationController _burst = AnimationController(vsync: this, duration: const Duration(milliseconds: 760));
  late final AnimationController _pulse = AnimationController(vsync: this, duration: const Duration(milliseconds: 520));
  Offset? _tapAt;
  WallItem get it => widget.item;

  @override
  void dispose() {
    _in.dispose();
    _burst.dispose();
    _pulse.dispose();
    super.dispose();
  }

  bool get liked {
    if (it.post != null) return Cloud.i.likedQuotes.contains(it.post!['id']);
    return Store.i.liked(it.poem!.id);
  }

  int get likes => it.post != null ? _n(it.post!['likes']) : 0;

  Future<void> _like({bool fromTap = false}) async {
    if (fromTap && liked) {
      _burst.forward(from: 0);
      return;
    }
    HapticFeedback.lightImpact();
    if (it.post != null) {
      if (!await needAccount(context)) return;
      await Cloud.i.likeQuote(it.post!);
    } else {
      Store.i.toggleLike(it.poem!.id);
    }
    if (liked) _burst.forward(from: 0);
    _pulse.forward(from: 0);
    if (mounted) setState(() {});
  }

  void _share() {
    final lines = it.lines;
    final src = it.source;
    if (src != null) {
      push(context, ShareCardScreen(poem: src, lines: lines));
    } else if (it.post != null) {
      push(context, ShareCardScreen(poem: asPoem(it.post!, lines), lines: lines.take(3).toList()));
    }
  }

  void _openAuthor() {
    final p = it.post;
    if (p != null) {
      openMember(context, uid: '${p['uid']}', name: '${p['name']}', publicId: '${p['publicId'] ?? ''}');
    } else if (it.poem != null && !it.poem!.unattributed) {
      push(context, PoetScreen(name: it.poem!.poet));
    }
  }

  /// «إبلاغ»: the reader chooses why, and may add a word.
  Future<void> _report() async {
    final p = it.post;
    if (!await needAccount(context) || !mounted) return;
    const reasons = ['ليس شعراً، بل كلام عادي', 'مسيء ومخالف', 'غزل فاحش', 'غير مرغوب فيه', 'أشياء أخرى'];
    var reason = reasons.first;
    final note = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => StatefulBuilder(
        builder: (d, set) => AlertDialog(
          title: const Text('لماذا تبلّغ عنه؟'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Wrap(spacing: 6, runSpacing: 6, children: [
                for (final r in reasons) ChoiceChip(label: Text(r), selected: reason == r, onSelected: (_) => set(() => reason = r)),
              ]),
              const SizedBox(height: 10),
              TextField(controller: note, maxLength: 200, decoration: const InputDecoration(hintText: 'توضيح (اختياري)')),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(d), child: const Text('إلغاء')),
            FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('أرسل البلاغ')),
          ],
        ),
      ),
    );
    if (ok != true || !mounted) return;
    final why = '$reason${note.text.trim().isEmpty ? '' : ': ${note.text.trim()}'}';
    final sent = p != null
        ? await Cloud.i.report(it.own ? 'قصيدة عضو' : 'اقتباس', '${p['id']}', '$why\n${p['name']}: ${p['a'] ?? p['title'] ?? ''}', ofUid: '${p['uid']}')
        : await Cloud.i.report('بيت من المنتقيات', '${it.poem!.id}', '$why\n${it.poet}: ${it.lines.isEmpty ? '' : it.lines.first.join(' ')}');
    if (mounted) toast(context, sent ? 'وصل بلاغك إلى المشرفين' : 'تعذّر الإرسال');
  }

  void _more() {
    final c = Cloud.i;
    final p = it.post;
    final mine = p != null && p['uid'] == c.uid;
    final src = it.source;
    final pid = '${p?['publicId'] ?? ''}';
    final following = c.following.containsKey(pid);
    Widget row(BuildContext s, IconData icon, String text, VoidCallback onTap, {Color? color}) => ListTile(
          dense: true,
          leading: Icon(icon, color: color),
          title: Text(text, style: TextStyle(fontSize: 16, color: color)),
          onTap: () {
            Navigator.pop(s);
            onTap();
          },
        );
    showGlassSheet(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (s) => SafeArea(
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            if (!mine) ...[
              row(s, Icons.flag_outlined, 'إبلاغ', _report, color: const Color(0xFFB3261E)),
              const Divider(height: 8),
            ],
            if (p != null && !mine) ...[
              row(s, Icons.person_outline_rounded, 'صفحة ${p['name']}', _openAuthor),
              if (pid.isNotEmpty)
                row(s, following ? Icons.person_remove_outlined : Icons.person_add_alt_1_outlined, following ? 'إلغاء متابعته' : 'تابعه', () async {
                  if (!await needAccount(context) || !mounted) return;
                  c.follow(pid, '${p['name']}', !following, ofUid: '${p['uid']}');
                  toast(context, following ? 'أُلغيت المتابعة' : 'صرت تتابعه');
                }),
              const Divider(height: 8),
            ],
            row(s, Icons.image_outlined, 'مشاركة صورة', _share),
            row(s, Icons.link_rounded, 'مشاركة النص', () => Share.share('${formatVerses(it.lines, mark: !c.noMark)}\n— ${it.poet}${src == null ? '' : '\n\n${poemLink(src)}'}')),
            row(s, Icons.copy_rounded, 'نسخ', () => copyVerses(context, it.lines, of: src, poet: it.own ? '' : it.poet)),
            if (src != null || it.own) row(s, Icons.menu_book_outlined, 'افتح القصيدة', _read),
            if (src != null && !src.unattributed) row(s, Icons.history_edu_rounded, 'صفحة الشاعر ${src.poet}', () => push(context, PoetScreen(name: src.poet))),
            if (src != null) row(s, Icons.bookmark_add_outlined, 'حفظ في مجموعة', () => collectionSheet(context, src)),
            if (src != null)
              row(s, Icons.format_quote_rounded, 'اقتبسه في صفحتي', () => quoteSheet(context, src, it.poem != null ? it.verse : _n(p?['v']))),
            if (p != null && !mine) ...[
              const Divider(height: 8),
              row(s, Icons.visibility_off_outlined, 'لا تُظهر لي منشورات ${p['name']}', () {
                c.hideAuthor('${p['uid']}', true);
                toast(context, 'لن تظهر لك منشوراته. تُرجعها من صفحته.');
                widget.onGone();
              }),
            ],
            if (p != null && !it.own && !mine && c.can('تعديل الاقتباسات'))
              row(s, Icons.edit_note_rounded, 'صحّح نصّه (إشراف)', () async {
                final t = TextEditingController(text: [for (final l in it.lines) l.join('\n')].join('\n\n'));
                final r = await showDialog<String>(
                  context: context,
                  builder: (d) => AlertDialog(
                    title: const Text('تصحيح الاقتباس'),
                    content: SingleChildScrollView(
                      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('كل بيت في سطرين (الصدر ثم العجز)، وبين كل بيتين سطر فارغ.', style: TextStyle(fontSize: 13.5, color: C.muted(d))),
                        const SizedBox(height: 8),
                        TextField(controller: t, maxLines: null, minLines: 3, style: const TextStyle(fontFamily: verseFont, fontSize: 19, height: 1.7)),
                      ]),
                    ),
                    actions: [
                      TextButton(onPressed: () => Navigator.pop(d), child: const Text('إلغاء')),
                      FilledButton(onPressed: () => Navigator.pop(d, t.text), child: const Text('احفظ')),
                    ],
                  ),
                );
                if (r == null || !mounted) return;
                final lines = <List<String>>[
                  for (final b in r.trim().split(RegExp(r'\n\s*\n')))
                    if (b.trim().isNotEmpty) [for (final h in b.split('\n')) if (h.trim().isNotEmpty) h.trim()].take(2).toList()
                ];
                final ok = await c.editQuote(p, lines);
                if (!mounted) return;
                if (ok) setState(() {});
                toast(context, ok ? 'صُحّح الاقتباس' : 'تعذّر الحفظ');
              }),
            if (p != null && !mine && c.can('إخفاء الاقتباسات'))
              row(s, p['modHidden'] == true ? Icons.visibility_outlined : Icons.visibility_off_outlined, p['modHidden'] == true ? 'أظهِره في «قوافي» (إشراف)' : 'أخفِه من «قوافي» بلا حذف (إشراف)', () async {
                final on = p['modHidden'] != true;
                final ok = await c.modHideQuote(p, on);
                if (!mounted) return;
                toast(context, ok ? (on ? 'أُخفي من «قوافي»' : 'عاد إلى «قوافي»') : 'تعذّر ذلك');
                if (ok && on) widget.onGone();
              }),
            if (p != null && (mine || c.can('مراجعة')))
              row(s, Icons.delete_outline_rounded, mine ? 'احذف منشوري' : 'احذفه (إشراف)', () async {
                final ok = await c.deleteQuote('${p['id']}');
                if (!mounted) return;
                toast(context, ok ? 'حُذف' : 'تعذّر الحذف');
                if (ok) widget.onGone();
              }, color: const Color(0xFFB3261E)),
            const SizedBox(height: 8),
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final lines = it.lines;
    final own = it.own;
    final p = it.post;
    final dark = C.dark(context);
    final paper = own ? (dark ? const Color(0xFF1F1A12) : const Color(0xFFFBF3DF)) : C.bg(context);
    final count = lines.length;
    final many = count > 4;
    final size = count <= 1 ? 27.0 : count <= 2 ? 25.0 : count <= 4 ? 22.0 : 20.0;
    final bottom = MediaQuery.paddingOf(context).bottom;
    return ListenableBuilder(
      listenable: Listenable.merge([Cloud.i, Store.i]),
      builder: (context, _) => GestureDetector(
        onDoubleTapDown: (d) {
          _tapAt = d.localPosition;
        },
        onDoubleTap: () => _like(fromTap: true),
        // Holding the card opens the same options as the three dots, as in TikTok.
        onLongPress: () {
          HapticFeedback.mediumImpact();
          _more();
        },
        // A swipe from the like side (towards the right) opens the page of whoever posted it,
        // or the poet's page for a verse from the book. A swipe to the left moves to the next
        // tab of the bottom bar, and wraps around.
        onHorizontalDragEnd: (d) {
          final v = d.primaryVelocity ?? 0;
          if (v > 250) {
            // your own post opens your own account tab; someone else's opens their page
            if (it.post != null && it.post!['uid'] == Cloud.i.uid) {
              shellTab.value = 3;
            } else {
              _openAuthor();
            }
          } else if (v < -250) {
            shellTab.value = (shellTab.value + 1) % 4;
          }
        },
        child: Container(
          color: paper,
          child: Stack(children: [
            // a quiet ornament behind the verses
            Positioned.fill(child: IgnorePointer(child: CustomPaint(painter: _Ornament(C.accent(context).withValues(alpha: dark ? 0.07 : 0.06))))),
            // the verses
            Positioned.fill(
              child: Padding(
                padding: EdgeInsets.fromLTRB(28, MediaQuery.paddingOf(context).top + 70, 28, 210 + bottom),
                child: Center(
                  child: SingleChildScrollView(
                    physics: many ? const ClampingScrollPhysics() : const NeverScrollableScrollPhysics(),
                    child: Padding(
                      padding: const EdgeInsetsDirectional.only(end: 46),
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        if (own && '${p!['title'] ?? ''}'.isNotEmpty) ...[
                          Text('«${p['title']}»', textAlign: TextAlign.center, style: TextStyle(fontSize: 15, color: C.accent(context), fontWeight: FontWeight.w700)),
                          const SizedBox(height: 14),
                        ],
                        for (var i = 0; i < lines.length && i < (many ? 8 : 4); i++)
                          _reveal(
                            i,
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 4),
                              child: Column(children: [
                                for (final h in lines[i])
                                  Text(Store.i.show(h),
                                      textAlign: TextAlign.center,
                                      style: TextStyle(fontFamily: verseFont, fontSize: size * Store.i.fontScale, height: 1.85, color: C.ink(context))),
                              ]),
                            ),
                          ),
                        if (lines.length > (many ? 8 : 4))
                          TextButton(onPressed: _read, child: Text('بقية القصيدة (${Ar.verses(lines.length)})')),
                      ]),
                    ),
                  ),
                ),
              ),
            ),
            // a small thumb that pops up where the double tap landed, sways once or twice and fades
            Positioned.fill(
              child: IgnorePointer(
                child: AnimatedBuilder(
                  animation: _burst,
                  builder: (context, _) {
                    final t = _burst.value;
                    if (t == 0 || t == 1) return const SizedBox();
                    final screen = MediaQuery.sizeOf(context);
                    final at = _tapAt ?? Offset(screen.width / 2, screen.height / 2);
                    final pop = Curves.easeOutBack.transform(min(1.0, t / 0.3));
                    final sway = sin(t * pi * 4) * 0.16 * (1 - t);
                    final fade = t < 0.6 ? 1.0 : max(0.0, 1 - (t - 0.6) / 0.4);
                    return Stack(children: [
                      Positioned(
                        left: at.dx - 28,
                        top: at.dy - 28,
                        child: Opacity(
                          opacity: min(1.0, fade),
                          child: Transform.rotate(
                            angle: sway,
                            child: Transform.scale(
                              scale: 0.3 + 0.7 * pop,
                              child: Container(
                                width: 56,
                                height: 56,
                                decoration: BoxDecoration(
                                  color: const Color(0xFFB3261E),
                                  shape: BoxShape.circle,
                                  boxShadow: const [BoxShadow(color: Color(0x55000000), blurRadius: 10, offset: Offset(0, 3))],
                                ),
                                child: const Icon(Icons.thumb_up_alt_rounded, size: 26, color: Colors.white),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ]);
                  },
                ),
              ),
            ),
            // the actions on the side
            PositionedDirectional(
              end: 8,
              bottom: 205 + bottom,
              child: Column(children: [
                _act(liked ? Icons.thumb_up_alt_rounded : Icons.thumb_up_alt_outlined, p != null ? Ar.num(likes) : '', _like,
                    color: liked ? const Color(0xFFB3261E) : null, pulse: _pulse, onLabel: p == null ? null : () => likersSheet(context, p)),
                _act(Icons.image_outlined, 'صورة', _share),
                _act(Icons.copy_rounded, 'نسخ', () => copyVerses(context, lines, of: it.source, poet: it.own ? '' : it.poet)),
                if (it.source != null) _act(Icons.menu_book_outlined, 'القصيدة', _read),
                _act(Icons.more_horiz_rounded, '', _more),
              ]),
            ),
            // who wrote it and where it comes from
            PositionedDirectional(
              start: 20,
              end: 20,
              bottom: 108 + bottom,
              child: _footer(context),
            ),
          ]),
        ),
      ),
    );
  }

  void _read() {
    final src = it.source;
    if (src != null) {
      push(context, PoemScreen(poem: src));
    } else if (it.own) {
      push(context, OwnPoemScreen(post: it.post!));
    }
  }

  Widget _reveal(int i, Widget child) => AnimatedBuilder(
        animation: _in,
        builder: (context, c) {
          final t = Curves.easeOutCubic.transform(((_in.value - i * 0.12) / 0.5).clamp(0.0, 1.0));
          return Opacity(opacity: t, child: Transform.translate(offset: Offset(0, 14 * (1 - t)), child: c));
        },
        child: child,
      );

  Widget _act(IconData icon, String label, VoidCallback onTap, {Color? color, Animation<double>? pulse, VoidCallback? onLabel}) => Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: Column(children: [
            pulse == null
                ? Icon(icon, size: 29, color: color ?? C.ink(context).withValues(alpha: 0.78))
                : AnimatedBuilder(
                    animation: pulse,
                    builder: (context, child) {
                      final t = pulse.value;
                      // a small pop, then a light sway that dies out
                      return Transform.rotate(
                        angle: sin(t * pi * 2) * 0.14 * (1 - t),
                        child: Transform.scale(scale: 1 + 0.26 * sin(t * pi), child: child),
                      );
                    },
                    child: Icon(icon, size: 29, color: color ?? C.ink(context).withValues(alpha: 0.78)),
                  ),
            if (label.isNotEmpty)
              GestureDetector(
                onTap: onLabel,
                behavior: HitTestBehavior.opaque,
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: onLabel == null ? 0 : 10, vertical: onLabel == null ? 0 : 3),
                  child: Text(label, style: TextStyle(fontSize: onLabel == null ? 11.5 : 13, color: C.muted(context), decoration: onLabel == null ? null : TextDecoration.underline)),
                ),
              ),
          ]),
        ),
      );

  Widget _footer(BuildContext context) {
    final p = it.post;
    final src = it.source;
    final tags = <String>[
      if (it.own && '${p!['meter'] ?? ''}'.isNotEmpty) '${p['meter']}',
      if (it.own && '${p!['purpose'] ?? ''}'.isNotEmpty) '${p['purpose']}',
      if (src != null && src.era.isNotEmpty) src.era,
      if (src != null) src.chapterName,
    ];
    return Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
      Row(children: [
        if (p != null) ...[
          GestureDetector(
            onTap: () => openMember(context, uid: '${p['uid']}', name: '${p['name']}', publicId: '${p['publicId'] ?? ''}'),
            child: Monogram(name: '${p['name']}', size: 34, hue: _n(p['hue']), uid: '${p['uid'] ?? ''}'),
          ),
          const SizedBox(width: 10),
        ],
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            GestureDetector(
              onTap: () {
                if (it.own) {
                  openMember(context, uid: '${p!['uid']}', name: '${p['name']}', publicId: '${p['publicId'] ?? ''}');
                } else {
                  push(context, PoetScreen(name: it.poet));
                }
              },
              child: MarkedName(it.poet, it.own ? '${p!['mark'] ?? ''}' : '', titles: it.own ? p!['titles'] : null,
                  style: TextStyle(fontFamily: verseFont, fontSize: 21, fontWeight: FontWeight.w700, color: C.ink(context))),
            ),
            if (it.cited)
              GestureDetector(
                onTap: () => openShawahid(context, it.poem!.citeScholar),
                child: Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(it.poem!.cite, style: TextStyle(fontSize: 14, color: C.accent(context), fontWeight: FontWeight.w600)),
                ),
              ),
            if (p != null && !it.own)
              GestureDetector(
                onTap: () => openMember(context, uid: '${p['uid']}', name: '${p['name']}', publicId: '${p['publicId'] ?? ''}'),
                child: MarkedName('اقتبسه ${p['name']} · ${ago(p['at'])}', '${p['mark'] ?? ''}', titles: p['titles'],
                    style: TextStyle(fontSize: 13, color: C.accent(context), fontWeight: FontWeight.w700)),
              )
            else if (it.own)
              Text('من شعره · ${ago(p!['at'])}', style: TextStyle(fontSize: 13, color: C.accent(context), fontWeight: FontWeight.w700))
            else
              Text('من المنتقيات', style: TextStyle(fontSize: 13, color: C.accent(context), fontWeight: FontWeight.w700)),
          ]),
        ),
      ]),
      if (tags.isNotEmpty) ...[
        const SizedBox(height: 8),
        Wrap(spacing: 6, runSpacing: 6, children: [for (final t in tags.take(3)) Tag(t)]),
      ],
    ]);
  }
}

/// A faint eight-pointed star behind the verses.
class _Ornament extends CustomPainter {
  final Color color;
  _Ornament(this.color);
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;
    final c = Offset(size.width / 2, size.height * 0.44);
    final r = min(size.width, size.height) * 0.42;
    for (final rot in [0.0, pi / 4]) {
      final path = Path();
      for (var i = 0; i < 4; i++) {
        final a = rot + pi / 4 + i * pi / 2;
        final pt = c + Offset(cos(a) * r, sin(a) * r);
        i == 0 ? path.moveTo(pt.dx, pt.dy) : path.lineTo(pt.dx, pt.dy);
      }
      path.close();
      canvas.drawPath(path, paint);
    }
    canvas.drawCircle(c, r * 0.86, paint);
    canvas.drawCircle(c, r * 0.80, paint..strokeWidth = 0.8);
  }

  @override
  bool shouldRepaint(_Ornament old) => old.color != color;
}

// ------------------------------------------------------------ a member's poem, whole

class OwnPoemScreen extends StatelessWidget {
  final Doc post;
  const OwnPoemScreen({super.key, required this.post});
  @override
  Widget build(BuildContext context) {
    final it = WallItem.post(post);
    final lines = it.lines;
    return ListenableBuilder(
      listenable: Cloud.i,
      builder: (context, _) {
        final liked = Cloud.i.likedQuotes.contains(post['id']);
        return Scaffold(
          appBar: AppBar(title: Text('${post['title'] ?? ''}'.isEmpty ? 'قصيدة' : '${post['title']}')),
          body: ListView(padding: pagePad(context, const EdgeInsets.fromLTRB(18, 4, 18, 60)), children: [
            InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: () => openMember(context, uid: '${post['uid']}', name: '${post['name']}', publicId: '${post['publicId'] ?? ''}'),
              child: Row(children: [
                Monogram(name: '${post['name']}', hue: _n(post['hue']), size: 46, uid: '${post['uid'] ?? ''}'),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    MarkedName('${post['name']}', '${post['mark'] ?? ''}', titles: post['titles'],
                        style: TextStyle(fontFamily: verseFont, fontSize: 21, fontWeight: FontWeight.w700, color: C.ink(context))),
                    Text(ago(post['at']), style: TextStyle(color: C.muted(context))),
                  ]),
                ),
              ]),
            ),
            const SizedBox(height: 10),
            Wrap(spacing: 6, runSpacing: 6, children: [
              if ('${post['meter'] ?? ''}'.isNotEmpty) Tag('بحر ${post['meter']}'),
              if ('${post['purpose'] ?? ''}'.isNotEmpty) Tag('${post['purpose']}'),
              Tag(Ar.verses(lines.length)),
            ]),
            const SizedBox(height: 16),
            for (var i = 0; i < lines.length; i++) ...[
              VerseLines(lines[i], size: 22),
              if (i < lines.length - 1) Center(child: Text('..', style: TextStyle(fontSize: 20, color: C.accent(context)))),
            ],
            const SizedBox(height: 18),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              IconButton(
                onPressed: () async {
                  if (await needAccount(context)) Cloud.i.likeQuote(post);
                },
                icon: Icon(liked ? Icons.thumb_up_alt_rounded : Icons.thumb_up_alt_outlined, color: liked ? const Color(0xFFB3261E) : null),
              ),
              InkWell(
                onTap: () => likersSheet(context, post),
                borderRadius: BorderRadius.circular(8),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                  child: Text(Ar.num(_n(post['likes'])), style: TextStyle(color: C.muted(context), decoration: TextDecoration.underline)),
                ),
              ),
              const SizedBox(width: 12),
              IconButton(tooltip: 'نسخ القصيدة', onPressed: () => copyVerses(context, lines), icon: const Icon(Icons.copy_rounded)),
              IconButton(
                tooltip: 'صورة',
                onPressed: () => push(context, ShareCardScreen(poem: asPoem(post, lines), lines: lines.take(3).toList())),
                icon: const Icon(Icons.image_outlined),
              ),
            ]),
          ]),
        );
      },
    );
  }
}

// ------------------------------------------------------------ publishing one's own poetry

class PublishOwnScreen extends StatefulWidget {
  /// A draft from «مسودّاتي» to go on with, or null for a new poem.
  final Map<String, dynamic>? draft;
  const PublishOwnScreen({super.key, this.draft});
  @override
  State<PublishOwnScreen> createState() => _PublishOwnScreenState();
}

/// «مسودّاتي»: what the reader wrote and kept. It follows the developer's switch for
/// members publishing their own poetry: with that off, nobody reaches this page.
class DraftsScreen extends StatelessWidget {
  const DraftsScreen({super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Store.i,
        builder: (context, _) {
          final d = Store.i.drafts;
          return Scaffold(
            appBar: AppBar(title: const Text('مسودّاتي')),
            floatingActionButton: FloatingActionButton.extended(
              onPressed: () => push2(context, const PublishOwnScreen()),
              icon: const Icon(Icons.edit_note_rounded),
              label: const Text('قصيدة جديدة'),
            ),
            body: d.isEmpty
                ? const EmptyNote(Icons.edit_note_rounded, 'لا مسودّات بعد. اكتب قصيدتك واضغط «احفظ مسودّة»، ثم انشرها متى شئت.')
                : ListView(padding: pagePad(context, const EdgeInsets.fromLTRB(16, 0, 16, 110)), children: [
                    Text('محفوظة عندك، لا يراها أحد حتى تنشرها.', style: TextStyle(color: C.muted(context))),
                    const SizedBox(height: 8),
                    for (final x in d)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: SoftCard(
                          padding: const EdgeInsets.fromLTRB(16, 12, 6, 12),
                          onTap: () => push2(context, PublishOwnScreen(draft: x)),
                          child: Row(children: [
                            Expanded(
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                if ('${x['title'] ?? ''}'.isNotEmpty) Text('${x['title']}', style: TextStyle(fontFamily: verseFont, fontSize: 20, fontWeight: FontWeight.w700, color: C.ink(context))),
                                Text(_first(x), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontFamily: verseFont, fontSize: 18, height: 1.7, color: C.ink(context))),
                                Text('${Ar.verses((x['lines'] as List? ?? []).length)}  ·  ${ago(x['at'])}', style: TextStyle(fontSize: 13, color: C.muted(context))),
                              ]),
                            ),
                            IconButton(
                              tooltip: 'احذف المسودّة',
                              icon: Icon(Icons.delete_outline_rounded, color: C.muted(context)),
                              onPressed: () async {
                                final ok = await showDialog<bool>(
                                  context: context,
                                  builder: (c) => AlertDialog(
                                    title: const Text('حذف المسودّة؟'),
                                    actions: [
                                      TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('إلغاء')),
                                      FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('حذف')),
                                    ],
                                  ),
                                );
                                if (ok == true) Store.i.deleteDraft(_n(x['at']));
                              },
                            ),
                          ]),
                        ),
                      ),
                  ]),
          );
        },
      );

  static String _first(Map<String, dynamic> x) {
    final l = x['lines'] as List? ?? [];
    if (l.isEmpty || l.first is! List || (l.first as List).isEmpty) return '(بلا أبيات)';
    return '${(l.first as List).first}';
  }
}

class _PublishOwnScreenState extends State<PublishOwnScreen> {
  final title = TextEditingController();
  final rows = <(TextEditingController, TextEditingController)>[(TextEditingController(), TextEditingController())];
  String meter = '';
  String purpose = '';
  bool pledge = false;
  bool busy = false;
  int? draftAt;

  @override
  void initState() {
    super.initState();
    final d = widget.draft;
    if (d == null) return;
    draftAt = d['at'] is num ? (d['at'] as num).toInt() : null;
    title.text = '${d['title'] ?? ''}';
    meter = '${d['meter'] ?? ''}';
    purpose = '${d['purpose'] ?? ''}';
    final l = d['lines'] as List? ?? [];
    if (l.isNotEmpty) {
      for (final r in rows) {
        r.$1.dispose();
        r.$2.dispose();
      }
      rows
        ..clear()
        ..addAll([
          for (final x in l)
            if (x is List) (TextEditingController(text: x.isNotEmpty ? '${x[0]}' : ''), TextEditingController(text: x.length > 1 ? '${x[1]}' : ''))
        ]);
      if (rows.isEmpty) rows.add((TextEditingController(), TextEditingController()));
    }
  }

  /// Keeps what is written so far, complete or not, on the phone.
  void _saveDraft() {
    final lines = [
      for (final r in rows)
        if (r.$1.text.trim().isNotEmpty || r.$2.text.trim().isNotEmpty) [r.$1.text.trim(), r.$2.text.trim()]
    ];
    if (lines.isEmpty && title.text.trim().isEmpty) {
      toast(context, 'اكتب شيئاً أولاً.');
      return;
    }
    draftAt = Store.i.saveDraft({'title': title.text.trim(), 'lines': lines, 'meter': meter, 'purpose': purpose}, at: draftAt);
    toast(context, 'حُفظت في «مسودّاتي»');
  }

  @override
  void dispose() {
    title.dispose();
    for (final r in rows) {
      r.$1.dispose();
      r.$2.dispose();
    }
    super.dispose();
  }

  Future<void> _send() async {
    final lines = [
      for (final r in rows)
        if (r.$1.text.trim().isNotEmpty) [r.$1.text.trim(), if (r.$2.text.trim().isNotEmpty) r.$2.text.trim()]
    ];
    String? err;
    if (lines.isEmpty) {
      err = 'اكتب بيتاً واحداً على الأقل.';
    } else if (lines.any((l) => l.length < 2)) {
      err = 'لكل بيت شطران: أكمل العجز في كل بيت.';
    } else if (!pledge) {
      err = 'أقرّ أولاً بأن الشعر لك.';
    }
    if (err != null) {
      toast(context, err);
      return;
    }
    setState(() => busy = true);
    final r = await Cloud.i.publishOwn(title: title.text, lines: lines, meter: meter, purpose: purpose);
    if (!mounted) return;
    setState(() => busy = false);
    toast(context, r ?? 'نُشرت قصيدتك');
    if (r == null) {
      if (draftAt != null) Store.i.deleteDraft(draftAt!);
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final left = Cloud.i.ownLeft;
    return Scaffold(
      appBar: AppBar(title: const Text('انشر من شعرك'), actions: [
        TextButton.icon(onPressed: _saveDraft, icon: const Icon(Icons.save_outlined, size: 20), label: const Text('احفظ مسودّة')),
      ]),
      body: ListView(padding: pagePad(context, const EdgeInsets.fromLTRB(18, 4, 18, 120)), children: [
        Text('شعر فقط، كتبته أنت. بقي لك اليوم ${Ar.num(left < 0 ? 0 : left)} من ${Cloud.i.ownMax == 2 ? 'قصيدتين' : '${Ar.num(Cloud.i.ownMax > 9 ? 9 : Cloud.i.ownMax)} قصائد'}.', style: TextStyle(color: C.muted(context), height: 1.6)),
        const SizedBox(height: 14),
        TextField(controller: title, maxLength: 40, decoration: const InputDecoration(labelText: 'عنوان القصيدة (اختياري)')),
        const SizedBox(height: 6),
        for (var i = 0; i < rows.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: SoftCard(
              padding: const EdgeInsets.fromLTRB(14, 6, 14, 10),
              child: Column(children: [
                Row(children: [
                  Text('البيت ${Ar.num(i + 1)}', style: TextStyle(fontWeight: FontWeight.w700, color: C.accent(context))),
                  const Spacer(),
                  if (rows.length > 1)
                    IconButton(
                      tooltip: 'احذف البيت',
                      onPressed: () => setState(() => rows.removeAt(i)),
                      icon: Icon(Icons.close_rounded, color: C.muted(context)),
                    ),
                ]),
                TextField(
                  controller: rows[i].$1,
                  maxLength: 90,
                  style: const TextStyle(fontFamily: verseFont, fontSize: 19),
                  decoration: const InputDecoration(hintText: 'الصدر', counterText: ''),
                ),
                TextField(
                  controller: rows[i].$2,
                  maxLength: 90,
                  style: const TextStyle(fontFamily: verseFont, fontSize: 19),
                  decoration: const InputDecoration(hintText: 'العجز', counterText: ''),
                ),
              ]),
            ),
          ),
        if (rows.length < 60)
          OutlinedButton.icon(
            onPressed: () => setState(() => rows.add((TextEditingController(), TextEditingController()))),
            icon: const Icon(Icons.add_rounded),
            label: const Text('أضف بيتاً'),
          ),
        const SizedBox(height: 16),
        Text('البحر', style: TextStyle(fontWeight: FontWeight.w700, color: C.ink(context))),
        const SizedBox(height: 6),
        Wrap(spacing: 6, runSpacing: 6, children: [
          ChoiceChip(label: const Text('لا أدري'), selected: meter.isEmpty, onSelected: (_) => setState(() => meter = '')),
          for (final m in meters) ChoiceChip(label: Text(m), selected: meter == m, onSelected: (_) => setState(() => meter = m)),
        ]),
        const SizedBox(height: 16),
        Text('الغرض', style: TextStyle(fontWeight: FontWeight.w700, color: C.ink(context))),
        const SizedBox(height: 6),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final m in purposes) ChoiceChip(label: Text(m), selected: purpose == m, onSelected: (_) => setState(() => purpose = purpose == m ? '' : m)),
        ]),
        const SizedBox(height: 14),
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          value: pledge,
          onChanged: (v) => setState(() => pledge = v ?? false),
          title: const Text('أقرّ أن هذا الشعر لي، وأنه خالٍ مما يخالف الشرع والأدب.'),
          subtitle: const Text('يراجع المشرفون ما يُنشر، ويُحذف المخالف.'),
        ),
        const SizedBox(height: 10),
        FilledButton.icon(
          style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 16)),
          onPressed: busy ? null : _send,
          icon: const Icon(Icons.send_rounded),
          label: Text(busy ? 'جارٍ النشر…' : 'انشر', style: const TextStyle(fontSize: 17)),
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14)),
          onPressed: _saveDraft,
          icon: const Icon(Icons.save_outlined),
          label: const Text('احفظ مسودّة وانشرها لاحقاً', style: TextStyle(fontSize: 16)),
        ),
      ]),
    );
  }
}

// ------------------------------------------------------------ the member's page

class MemberScreen extends StatefulWidget {
  final String uid;
  final String name;
  final String publicId;
  const MemberScreen({super.key, required this.uid, required this.name, this.publicId = ''});
  @override
  State<MemberScreen> createState() => _MemberScreenState();
}

class _MemberScreenState extends State<MemberScreen> {
  Doc? user;
  List<Doc> posts = [];
  bool loading = true;
  int tab = 0; // 0 his poetry, 1 his quotes; on one's own page also 2 achievements, 3 account
  int sort = 0; // 0 newest, 1 most liked
  Future<int>? followers;
  int followersN = 0;

  bool get mine => widget.uid == Cloud.i.uid && Cloud.i.signedIn;

  @override
  void initState() {
    super.initState();
    if (mine) tab = 3; // one's own page opens on «حسابي»: nothing to press first
    _load();
  }

  Future<void> _load() async {
    final c = Cloud.i;
    final r = await Future.wait([c.userByUid(widget.uid), c.quotes(of: widget.uid)]);
    if (!mounted) return;
    setState(() {
      user = r[0] as Doc?;
      posts = r[1] as List<Doc>;
      loading = false;
      followers = c.signedIn ? c.followersCount(widget.uid) : null;
      followers?.then((v) {
        if (mounted) setState(() => followersN = v);
      });
      if (!mine && posts.where((p) => p['kind'] == 'own').isEmpty) tab = 1;
    });
  }

  Doc get u => mine ? {...Cloud.i.profile, 'uid': Cloud.i.uid} : (user ?? {});
  String get name => '${u['name'] ?? widget.name}'.trim().isEmpty ? widget.name : '${u['name'] ?? widget.name}';
  String get publicId => '${u['publicId'] ?? widget.publicId}';

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([Cloud.i, Store.i]),
        builder: (context, _) {
          final c = Cloud.i;
          final own = posts.where((p) => p['kind'] == 'own').toList();
          final quotes = posts.where((p) => p['kind'] != 'own').toList();
          final likes = posts.fold<int>(0, (a, p) => a + _n(p['likes']));
          return Scaffold(
            appBar: AppBar(title: Text(name), actions: [
              IconButton(
                tooltip: 'المزيد',
                icon: const Icon(Icons.more_horiz_rounded),
                onPressed: () => _menu(context),
              ),
            ]),
            body: loading
                ? const Center(child: CircularProgressIndicator())
                : ListView(padding: pagePad(context, const EdgeInsets.fromLTRB(16, 0, 16, 120)), children: [
                    VaultBanner(uid: widget.uid),
                    _head(context),
                    const SizedBox(height: 14),
                    _stats(context, own.length, quotes.length, likes),
                    const SizedBox(height: 10),
                    MedalsRow(
                      name: name,
                      counts: medalCounts(user: u, own: own.length, quotes: quotes.length, likes: likes, followers: followersN),
                    ),
                    // the developer and the supervisors manage the member from his own page
                    if (!mine && user != null && (c.isDev || c.canManage)) ...[
                      const SizedBox(height: 12),
                      UserScreen(user: user!, embedded: true),
                    ],
                    const SizedBox(height: 12),
                    _favVerse(context),
                    _fingerprint(context, own, quotes),
                    const SizedBox(height: 10),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(children: [
                        if (mine) ...[
                          _tabBtn(context, 'حسابي', 3),
                          const SizedBox(width: 8),
                        ],
                        _tabBtn(context, '${mine ? 'ديواني' : 'ديوانه'} ${Ar.num(own.length)}', 0),
                        const SizedBox(width: 8),
                        _tabBtn(context, '${mine ? 'اقتباساتي' : 'اقتباساته'} ${Ar.num(quotes.length)}', 1),
                        if (mine) ...[
                          const SizedBox(width: 8),
                          _tabBtn(context, 'إنجازاتي', 2),
                        ],
                      ]),
                    ),
                    if (tab < 2) Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: PopupMenuButton<int>(
                        tooltip: 'الترتيب',
                        initialValue: sort,
                        onSelected: (v) => setState(() => sort = v),
                        itemBuilder: (_) => const [PopupMenuItem(value: 0, child: Text('الأحدث')), PopupMenuItem(value: 1, child: Text('الأكثر إعجاباً'))],
                        child: Padding(
                          padding: const EdgeInsets.all(8),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            Icon(Icons.sort_rounded, color: C.muted(context)),
                            const SizedBox(width: 4),
                            Text(sort == 0 ? 'الأحدث' : 'الأكثر إعجاباً', style: TextStyle(color: C.muted(context))),
                          ]),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    if (mine && tab == 2)
                      const MyAchievements()
                    else if (mine && tab == 3)
                      const MyAccount()
                    else
                      ..._list(context, tab == 0 ? own : quotes),
                    if (!c.signedIn) ...[
                      const SizedBox(height: 16),
                      Text('ادخل بحسابك لترى المتابِعين وتفاصيل الصفحة كاملة.', textAlign: TextAlign.center, style: TextStyle(color: C.muted(context))),
                    ],
                  ]),
          );
        },
      );

  Widget _head(BuildContext context) {
    final c = Cloud.i;
    final country = '${u['country'] ?? ''}';
    final bio = '${u['bio'] ?? ''}';
    final poets = List<String>.from(u['favPoets'] as List? ?? []);
    final following = c.following.containsKey(publicId);
    final joined = u['joined'];
    return Column(children: [
      const SizedBox(height: 8),
      Monogram(name: name, hue: _n(u['hue']), points: _n(u['points']), size: 118, uid: widget.uid),
      const SizedBox(height: 12),
      MarkedName(name, markOf(u), style: TextStyle(fontFamily: verseFont, fontSize: 32, fontWeight: FontWeight.w700, color: C.ink(context), height: 1.3)),
      if (titlesOf(u).isNotEmpty) ...[
        const SizedBox(height: 8),
        Wrap(alignment: WrapAlignment.center, spacing: 6, runSpacing: 6, children: [for (final t in titlesOf(u)) TitleBadge(t)]),
      ],
      if (Cloud.i.hiddenAuthors.contains(widget.uid))
        TextButton.icon(onPressed: () => Cloud.i.hideAuthor(widget.uid, false), icon: const Icon(Icons.visibility_outlined, size: 18), label: const Text('أظهر منشوراته لي من جديد')),
      if (titlesOf(u).contains('الشارح'))
        TextButton.icon(onPressed: () => push(context, SharhListScreen(uid: widget.uid, name: name)), icon: const Icon(Icons.menu_book_rounded, size: 18), label: const Text('شروحه للأبيات')),
      if (widget.uid != Cloud.i.uid) Padding(padding: const EdgeInsets.fromLTRB(16, 10, 16, 0), child: GoldenCompare(uid: widget.uid, name: name)),
      const SizedBox(height: 4),
      Wrap(alignment: WrapAlignment.center, crossAxisAlignment: WrapCrossAlignment.center, spacing: 12, children: [
        if (country.isNotEmpty) Text('${flagOf(country)} $country', style: TextStyle(fontSize: 16, color: C.muted(context))),
        if (publicId.isNotEmpty)
          InkWell(
            onTap: () {
              Clipboard.setData(ClipboardData(text: publicId));
              toast(context, 'نُسخ الرقم الشخصي');
            },
            child: Text('#$publicId', style: TextStyle(fontSize: 16, color: C.muted(context))),
          ),
      ]),
      if (bio.isNotEmpty) ...[
        const SizedBox(height: 10),
        Text(bio, textAlign: TextAlign.center, style: TextStyle(fontFamily: verseFont, fontSize: 19, height: 1.7, color: C.ink(context))),
      ],
      if (poets.isNotEmpty) ...[
        const SizedBox(height: 10),
        Wrap(alignment: WrapAlignment.center, crossAxisAlignment: WrapCrossAlignment.center, children: [
          Text('شعرائي: ', style: TextStyle(fontSize: 16, color: C.muted(context))),
          for (var i = 0; i < poets.length; i++) ...[
            InkWell(
              onTap: () => push(context, PoetScreen(name: poets[i])),
              child: Text(poets[i], style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w700, color: C.ink(context))),
            ),
            if (i < poets.length - 1) Text(' · ', style: TextStyle(color: C.muted(context))),
          ],
        ]),
      ],
      const SizedBox(height: 10),
      Wrap(alignment: WrapAlignment.center, crossAxisAlignment: WrapCrossAlignment.center, spacing: 8, runSpacing: 6, children: [
        if (posts.any((p) => p['kind'] == 'own')) _badge(context, Icons.history_edu_rounded, 'شاعر', const Color(0xFFB08A3E)),
        if (Cloud.isPlus(u)) _badge(context, Icons.workspace_premium_outlined, 'مشترك', const Color(0xFF2F6B4F)),
        if (u['points'] != null) RankBadge(_n(u['points']), small: true),
        if (joined is num)
          Text('عضو منذ ${_since(joined.toInt())}', style: TextStyle(fontSize: 13.5, color: C.muted(context))),
      ]),
      const SizedBox(height: 14),
      Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        if (mine)
          FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: C.ink(context), foregroundColor: C.bg(context), padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 14)),
            onPressed: () async {
              await push2(context, const EditMemberScreen());
              if (mounted) setState(() {});
            },
            icon: const Icon(Icons.edit_outlined),
            label: const Text('حرّر صفحتك', style: TextStyle(fontSize: 16.5)),
          )
        else
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: following ? C.soft(context) : C.ink(context),
              foregroundColor: following ? C.ink(context) : C.bg(context),
              padding: const EdgeInsets.symmetric(horizontal: 40, vertical: 14),
            ),
            onPressed: () async {
              if (!await needAccount(context, 'تتابع القرّاء فيظهر شعرهم في «أتابعهم».')) return;
              c.follow(publicId, name, !following, ofUid: widget.uid);
              setState(() => followers = c.followersCount(widget.uid));
              followers?.then((v) {
                if (mounted) setState(() => followersN = v);
              });
            },
            child: Text(following ? 'تتابعه' : 'متابعة', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
          ),
        const SizedBox(width: 10),
        IconButton.filledTonal(
          tooltip: 'شارك الصفحة',
          onPressed: () => Share.share('صفحة $name في «منتقيات الشعر»\nرقمه الشخصي: $publicId\n$siteUrl'),
          icon: const Icon(Icons.ios_share_rounded),
        ),
        if (!mine && (c.isDev || c.can('رسائل'))) ...[
          const SizedBox(width: 10),
          IconButton.filledTonal(
            tooltip: 'راسله',
            onPressed: () async {
              final user = await c.userByUid(widget.uid);
              if (!context.mounted) return;
              if (user == null) {
                toast(context, 'تعذّر فتح المحادثة. تحقّق من الإنترنت.');
                return;
              }
              final all = await c.messagesOf(widget.uid);
              if (!context.mounted) return;
              push(context, DevChatScreen(msgs: all, user: user));
            },
            icon: const Icon(Icons.forum_outlined),
          ),
        ],
      ]),
    ]);
  }

  Widget _badge(BuildContext context, IconData icon, String t, Color col) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(color: col.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(20), border: Border.all(color: col, width: 1.1)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 14, color: col),
          const SizedBox(width: 4),
          Text(t, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: col)),
        ]),
      );

  Widget _stats(BuildContext context, int own, int quotes, int likes) {
    final c = Cloud.i;
    Widget cell(Widget n, String label, [VoidCallback? onTap]) => Expanded(
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Column(children: [n, const SizedBox(height: 2), Text(label, style: TextStyle(fontSize: 13, color: C.muted(context)))]),
            ),
          ),
        );
    final st = TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: C.ink(context));
    final fol = List<String>.from(u['following'] as List? ?? []);
    return SoftCard(
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
      child: Row(children: [
        cell(Text(Ar.num(own), style: st), 'القصائد', () => setState(() => tab = 0)),
        cell(Text(Ar.num(quotes), style: st), 'الاقتباسات', () => setState(() => tab = 1)),
        cell(
          followers == null ? Text('—', style: st) : FutureBuilder<int>(future: followers, builder: (_, s) => Text(Ar.num(s.data ?? 0), style: st)),
          'المتابِعون',
          c.signedIn ? () => push(context, FollowListScreen(title: 'متابِعو $name', load: () => c.followers(widget.uid))) : null,
        ),
        cell(Text(Ar.num(fol.length), style: st), 'يتابع', c.signedIn ? () => push(context, FollowListScreen(title: 'يتابعهم $name', load: () => c.usersByUid(fol))) : null),
        cell(Text(Ar.num(likes), style: st), 'الإعجابات'),
      ]),
    );
  }

  Widget _favVerse(BuildContext context) {
    final f = u['favVerse'];
    if (f is! Map || '${f['a'] ?? ''}'.isEmpty) return const SizedBox();
    final line = <String>['${f['a']}', if ('${f['b'] ?? ''}'.isNotEmpty) '${f['b']}'];
    final poem = Library.byId[_n(f['poem'])];
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: SoftCard(
        onTap: poem == null ? null : () => push(context, PoemScreen(poem: poem)),
        child: Column(children: [
          Text('بيتي المفضّل', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: C.accent(context))),
          const SizedBox(height: 6),
          for (final h in line)
            Text(Store.i.show(h), textAlign: TextAlign.center, style: TextStyle(fontFamily: verseFont, fontSize: 23 * Store.i.fontScale, height: 1.8, color: C.ink(context))),
          const SizedBox(height: 4),
          Text('${f['poet'] ?? ''}', style: TextStyle(color: C.muted(context))),
        ]),
      ),
    );
  }

  /// «بصمته الشعرية»: what the page tells about the reader's taste.
  Widget _fingerprint(BuildContext context, List<Doc> own, List<Doc> quotes) {
    String top(Iterable<String> xs) {
      final m = <String, int>{};
      for (final x in xs) {
        if (x.trim().isNotEmpty) m[x] = (m[x] ?? 0) + 1;
      }
      if (m.isEmpty) return '';
      return (m.entries.toList()..sort((a, b) => b.value.compareTo(a.value))).first.key;
    }

    final quoted = [for (final q in quotes) Library.byId[_n(q['poem'])]].whereType<Poem>().toList();
    final meter = top(own.map((p) => '${p['meter'] ?? ''}'));
    final purpose = top(own.map((p) => '${p['purpose'] ?? ''}'));
    final poet = top(quoted.map((p) => p.poet).where((x) => x != 'بلا نسبة'));
    final era = top(quoted.map((p) => p.era));
    final eras = <String, int>{};
    for (final p in quoted) {
      if (p.era.isNotEmpty) eras[p.era] = (eras[p.era] ?? 0) + 1;
    }
    final cells = [
      if (meter.isNotEmpty) ('يكتب على', meter),
      if (purpose.isNotEmpty) ('أغراضه', purpose),
      if (poet.isNotEmpty) ('شاعره الأقرب', poet),
      if (era.isNotEmpty) ('عصره الأقرب', era),
    ];
    if (cells.isEmpty) return const SizedBox();
    final total = eras.values.fold<int>(0, (a, b) => a + b);
    final sorted = eras.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    const shades = [Color(0xFF8C4A2F), Color(0xFFB08A3E), Color(0xFF7B746A), Color(0xFFB9B1A4), Color(0xFFD8D1C4)];
    return SoftCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Icon(Icons.fingerprint_rounded, color: C.accent(context)),
          const SizedBox(width: 6),
          Text('بصمته الشعرية', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: C.ink(context))),
        ]),
        const SizedBox(height: 10),
        Wrap(runSpacing: 14, children: [
          for (final c in cells)
            FractionallySizedBox(
              widthFactor: 0.5,
              child: Column(children: [
                Text(c.$1, style: TextStyle(fontSize: 13.5, color: C.muted(context))),
                const SizedBox(height: 2),
                Text(c.$2, textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontFamily: verseFont, fontSize: 22, color: C.ink(context))),
              ]),
            ),
        ]),
        if (total > 0) ...[
          const SizedBox(height: 14),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: SizedBox(
              height: 10,
              child: Row(children: [
                for (var i = 0; i < sorted.length && i < 5; i++) Expanded(flex: max(1, sorted[i].value * 100 ~/ total), child: ColoredBox(color: shades[i])),
              ]),
            ),
          ),
          const SizedBox(height: 8),
          Wrap(alignment: WrapAlignment.center, spacing: 12, runSpacing: 4, children: [
            for (var i = 0; i < sorted.length && i < 5; i++)
              Row(mainAxisSize: MainAxisSize.min, children: [
                Container(width: 9, height: 9, decoration: BoxDecoration(color: shades[i], shape: BoxShape.circle)),
                const SizedBox(width: 4),
                Text('${Ar.num(sorted[i].value * 100 ~/ total)}٪ ${sorted[i].key}', style: TextStyle(fontSize: 12.5, color: C.muted(context))),
              ]),
          ]),
          const SizedBox(height: 2),
          Text('من عصور ما اقتبسه', textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: C.muted(context))),
        ],
      ]),
    );
  }

  Widget _tabBtn(BuildContext context, String t, int i) {
    final on = tab == i;
    return Material(
      color: on ? C.accent(context) : C.soft(context),
      shape: const StadiumBorder(),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: () => setState(() => tab = i),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
          child: Text(t, style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700, color: on ? Colors.white : C.ink(context))),
        ),
      ),
    );
  }

  List<Widget> _list(BuildContext context, List<Doc> list) {
    if (list.isEmpty) {
      return [
        EmptyNote(tab == 0 ? Icons.history_edu_rounded : Icons.format_quote_rounded,
            tab == 0 ? (mine ? 'لم تنشر من شعرك بعد. انشر من «قوافي».' : 'لم ينشر من شعره بعد.') : (mine ? 'لم تقتبس بعد.' : 'لا اقتباسات بعد.')),
      ];
    }
    final l = [...list];
    if (sort == 1) l.sort((a, b) => _n(b['likes']).compareTo(_n(a['likes'])));
    return [
      for (final p in l)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: _card(context, p),
        ),
    ];
  }

  Widget _card(BuildContext context, Doc p) {
    final it = WallItem.post(p);
    final lines = it.lines;
    final own = it.own;
    return SoftCard(
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 12),
      onTap: () {
        if (own) {
          push(context, OwnPoemScreen(post: p));
        } else if (it.source != null) {
          push(context, PoemScreen(poem: it.source!));
        }
      },
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (own && '${p['title'] ?? ''}'.isNotEmpty)
          Text('${p['title']}', style: TextStyle(fontFamily: verseFont, fontSize: 21, fontWeight: FontWeight.w700, color: C.ink(context))),
        if (lines.isNotEmpty) Text(Store.i.show(lines.first.first), style: TextStyle(fontFamily: verseFont, fontSize: own ? 18 : 21, height: 1.8, color: own ? C.muted(context) : C.ink(context))),
        if (!own && lines.isNotEmpty && lines.first.length > 1)
          Text(Store.i.show(lines.first[1]), style: TextStyle(fontFamily: verseFont, fontSize: 21, height: 1.8, color: C.ink(context))),
        if (!own)
          for (final l in lines.skip(1))
            for (final h in l) Text(Store.i.show(h), style: TextStyle(fontFamily: verseFont, fontSize: 21, height: 1.8, color: C.ink(context))),
        const SizedBox(height: 4),
        Row(children: [
          if (p['hidden'] == true || p['modHidden'] == true)
            Container(
              margin: const EdgeInsetsDirectional.only(end: 8),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(color: C.soft(context), borderRadius: BorderRadius.circular(20), border: Border.all(color: C.line(context))),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(Icons.visibility_off_outlined, size: 14, color: C.muted(context)),
                const SizedBox(width: 4),
                Text(p['modHidden'] == true ? 'أخفاه الإشراف' : 'مخفي', style: TextStyle(fontSize: 12.5, color: C.muted(context))),
              ]),
            ),
          Expanded(
            child: Text(
              [
                if (own) Ar.verses(lines.length) else '${p['poet']}',
                if (own && '${p['meter'] ?? ''}'.isNotEmpty) '${p['meter']}',
                ago(p['at']),
              ].join('  ·  '),
              style: TextStyle(fontSize: 13, color: C.muted(context)),
            ),
          ),
          const Icon(Icons.thumb_up_alt_rounded, size: 16, color: Color(0xFFB3261E)),
          const SizedBox(width: 3),
          Text(Ar.num(_n(p['likes'])), style: const TextStyle(color: Color(0xFFB3261E))),
          if (mine)
            InkWell(
              borderRadius: BorderRadius.circular(20),
              onTap: () => _mineMenu(context, p),
              child: Padding(
                padding: const EdgeInsetsDirectional.only(start: 10, top: 4, bottom: 4),
                child: Icon(Icons.more_horiz_rounded, color: C.muted(context)),
              ),
            ),
        ]),
      ]),
    );
  }

  /// What the owner does with one of his own posts: hide it from everyone, show it again, or delete it.
  void _mineMenu(BuildContext context, Doc p) {
    final own = p['kind'] == 'own';
    final hidden = p['hidden'] == true;
    showGlassSheet(
      context: context,
      showDragHandle: true,
      builder: (s) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          if (!own)
            ListTile(
              leading: Icon(hidden ? Icons.visibility_outlined : Icons.visibility_off_outlined),
              title: Text(hidden ? 'أظهِره للناس' : 'أخفِه عن الناس'),
              subtitle: Text(hidden ? 'يعود إلى صفحتك وإلى «قوافي»' : 'يبقى عندك هنا وحدك، ولا يراه غيرك'),
              onTap: () async {
                Navigator.pop(s);
                final ok = await Cloud.i.setQuoteHidden(p, !hidden);
                if (!mounted) return;
                if (ok && p['id'] != null) {
                  setState(() {});
                }
                toast(this.context, ok ? (hidden ? 'ظهر اقتباسك للناس' : 'أُخفي اقتباسك عن الناس') : 'تعذّر ذلك. تحقّق من الإنترنت.');
              },
            ),
          ListTile(
            leading: const Icon(Icons.delete_outline_rounded, color: Color(0xFFB3261E)),
            title: Text(own ? 'احذف منشوري' : 'احذف اقتباسي', style: const TextStyle(color: Color(0xFFB3261E))),
            subtitle: const Text('يُحذف نهائياً ولا يرجع'),
            onTap: () async {
              Navigator.pop(s);
              final yes = await showDialog<bool>(
                context: this.context,
                builder: (d) => AlertDialog(
                  title: const Text('حذف نهائي'),
                  content: const Text('يُحذف من صفحتك ومن «قوافي» ولا يمكن إرجاعه. أتحذفه؟'),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('لا')),
                    FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('احذف')),
                  ],
                ),
              );
              if (yes != true) return;
              final ok = await Cloud.i.deleteQuote('${p['id']}');
              if (!mounted) return;
              if (ok) setState(() => posts.removeWhere((x) => x['id'] == p['id']));
              toast(this.context, ok ? 'حُذف' : 'تعذّر الحذف. تحقّق من الإنترنت.');
            },
          ),
        ]),
      ),
    );
  }

  Future<void> _grantTitles(BuildContext context) async {
    final chosen = [...titlesOf(u)];
    final custom = TextEditingController();
    final saved = await showGlassSheet<List<String>>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (s) => StatefulBuilder(
        builder: (s, set) => Padding(
          padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(s).bottom),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('شارات $name', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            Text('تظهر في صفحته تحت اسمه، وعلى ما ينشره بعد الآن. لا يقدر على تغييرها إلا أنت.', style: TextStyle(color: C.muted(s), height: 1.5)),
            const SizedBox(height: 12),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final t in {...titlePresets.keys, ...chosen})
                FilterChip(
                  avatar: Icon(titlePresets[t] ?? Icons.workspace_premium_rounded, size: 18),
                  label: Text(t),
                  selected: chosen.contains(t),
                  onSelected: (on) => set(() => on ? chosen.add(t) : chosen.remove(t)),
                ),
            ]),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(child: TextField(controller: custom, maxLength: 20, decoration: const InputDecoration(hintText: 'شارة أخرى تكتبها', counterText: ''))),
              IconButton(
                onPressed: () {
                  final t = custom.text.trim();
                  if (t.isNotEmpty && !chosen.contains(t)) set(() => chosen.add(t));
                  custom.clear();
                },
                icon: const Icon(Icons.add_circle_outline_rounded),
              ),
            ]),
            const SizedBox(height: 12),
            FilledButton(onPressed: () => Navigator.pop(s, chosen), child: const Text('احفظ الشارات')),
          ]),
        ),
      ),
    );
    custom.dispose();
    if (saved == null || !mounted) return;
    final ok = await Cloud.i.setTitles(widget.uid, saved);
    if (!mounted) return;
    if (ok) {
      setState(() {
        if (mine) {
          Cloud.i.profile['grants'] = {...Cloud.i.grants, 'titles': saved};
        } else if (user != null) {
          user!['grants'] = {...(user!['grants'] as Map? ?? {}), 'titles': saved};
        }
      });
    }
    toast(this.context, ok ? 'حُفظت الشارات' : 'تعذّر الحفظ');
  }

  void _menu(BuildContext context) {
    final c = Cloud.i;
    showGlassSheet(
      context: context,
      showDragHandle: true,
      builder: (s) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          if (publicId.isNotEmpty)
            ListTile(
              leading: const Icon(Icons.tag_rounded),
              title: Text('انسخ الرقم الشخصي ($publicId)'),
              onTap: () {
                Navigator.pop(s);
                Clipboard.setData(ClipboardData(text: publicId));
                toast(context, 'نُسخ');
              },
            ),
          if (mine)
            ListTile(
              leading: const Icon(Icons.manage_accounts_outlined),
              title: const Text('حسابي وتسجيل الخروج'),
              onTap: () {
                Navigator.pop(s);
                setState(() => tab = 3);
              },
            ),
          if (!mine)
            ListTile(
              leading: const Icon(Icons.block_rounded),
              title: Text(c.isBlocked(widget.uid) ? 'ارفع الحجب عنه' : 'احجب هذا المستخدم'),
              subtitle: Text(c.isBlocked(widget.uid) ? 'ترى ما يكتبه من جديد' : 'لا ترى رسائله ولا اقتباساته ولا قصائده، ويُبلَّغ المشرفون'),
              onTap: () async {
                Navigator.pop(s);
                final was = c.isBlocked(widget.uid);
                was ? await c.unblockUser(widget.uid) : await c.blockUser(widget.uid, name);
                if (context.mounted) toast(context, was ? 'رُفع الحجب' : 'حُجب. ترفع الحجب من حسابك ← «المحجوبون».');
              },
            ),
          if (!mine && user != null)
            ListTile(
              leading: const Icon(Icons.flag_outlined),
              title: const Text('إبلاغ عن الصفحة'),
              onTap: () async {
                Navigator.pop(s);
                final ok = await c.report('اسم', publicId, name, ofUid: widget.uid);
                if (context.mounted) toast(context, ok ? 'وصل بلاغك إلى المشرفين' : 'تعذّر الإرسال');
              },
            ),
          if ((c.isDev || c.can('شارات')) && (mine || user != null))
            ListTile(
              leading: const Icon(Icons.workspace_premium_outlined, color: Color(0xFFB08A3E)),
              title: const Text('امنحه شارات'),
              subtitle: const Text('الشارح، المقتبس، شاعر موثّق… أو شارة تكتبها'),
              onTap: () {
                Navigator.pop(s);
                _grantTitles(context);
              },
            ),
          if (c.isDev && Store.i.developer && !mine)
            ListTile(
              leading: const Icon(Icons.add_moderator_outlined),
              title: Text(c.mods.containsKey(widget.uid) ? 'صلاحياته في الإشراف' : 'اجعله مشرفاً'),
              subtitle: const Text('تحرير الأبيات، الإخفاء، الشواهد… تختار له'),
              onTap: () {
                Navigator.pop(s);
                push(context, ModPermsScreen(uid: widget.uid, name: name));
              },
            ),
          if (!mine && user != null && c.canManage)
            ListTile(
              leading: const Icon(Icons.admin_panel_settings_outlined),
              title: const Text('الإشراف وتفاصيل الحساب'),
              onTap: () {
                Navigator.pop(s);
                push(context, UserScreen(user: user!, admin: true));
              },
            ),
          const SizedBox(height: 8),
        ]),
      ),
    );
  }
}

// ------------------------------------------------------------ editing one's page

class EditMemberScreen extends StatefulWidget {
  const EditMemberScreen({super.key});
  @override
  State<EditMemberScreen> createState() => _EditMemberScreenState();
}

class _EditMemberScreenState extends State<EditMemberScreen> {
  final c = Cloud.i;
  late final name = TextEditingController(text: c.name);
  late final bio = TextEditingController(text: '${c.profile['bio'] ?? ''}');
  late String country = '${c.profile['country'] ?? ''}';
  late List<String> poets = List<String>.from(c.profile['favPoets'] as List? ?? []);
  late Map? fav = c.profile['favVerse'] as Map?;
  late int hue = _n(c.profile['hue']);
  bool busy = false;

  @override
  void dispose() {
    name.dispose();
    bio.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => busy = true);
    var ok = true;
    if (name.text.trim() != c.name && name.text.trim().isNotEmpty) ok = await c.setName(name.text.trim());
    ok = await c.setProfile({
          'bio': bio.text.trim(),
          'country': country,
          'favPoets': poets,
          'favVerse': fav ?? {},
          'hue': hue,
        }) &&
        ok;
    if (!mounted) return;
    setState(() => busy = false);
    toast(context, ok ? 'حُفظت صفحتك' : 'تعذّر الحفظ. تحقّق من الإنترنت.');
    if (ok) Navigator.pop(context);
  }

  Future<void> _pickPoet() async {
    final r = await Navigator.of(context).push<String>(MaterialPageRoute(builder: (_) => const _PoetPicker()));
    if (r != null && !poets.contains(r)) setState(() => poets = [...poets, r].take(3).toList());
  }

  Future<void> _pickVerse() async {
    final r = await Navigator.of(context).push<Map>(MaterialPageRoute(builder: (_) => const _VersePicker()));
    if (r != null) setState(() => fav = r);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('حرّر صفحتك')),
      body: ListView(padding: pagePad(context, const EdgeInsets.fromLTRB(18, 4, 18, 60)), children: [
        Center(
          child: GestureDetector(
            onTap: !Vault.backgrounds
                ? null
                : () async {
                    await push2(context, const MyBackgroundScreen());
                    if (mounted) setState(() {});
                  },
            child: Stack(clipBehavior: Clip.none, children: [
              Monogram(name: name.text.isEmpty ? c.name : name.text, hue: hue, points: _n(c.profile['points']), size: 104, uid: '${c.uid}'),
              if (Vault.backgrounds)
                PositionedDirectional(
                  bottom: 0,
                  end: 0,
                  child: Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(color: C.accent(context), shape: BoxShape.circle, border: Border.all(color: C.bg(context), width: 2)),
                    child: const Icon(Icons.add_a_photo_outlined, size: 16, color: Colors.white),
                  ),
                ),
            ]),
          ),
        ),
        const SizedBox(height: 8),
        Text(Vault.backgrounds ? 'اضغط الدائرة لتضيف صورتك. وإلى أن تُقبل يظهر حرف اسمك الأول، فاختر لونه.' : 'حرف اسمك الأول يُكتب بخط الرقعة، فاختر لونه.', textAlign: TextAlign.center, style: TextStyle(color: C.muted(context))),
        if (Vault.backgrounds)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: OutlinedButton.icon(
              onPressed: () => push(context, const MyBackgroundScreen()),
              icon: const Icon(Icons.wallpaper_rounded, size: 18),
              label: Text(Cloud.i.isStaff ? 'صورتك: أضفها أو غيّرها (تظهر فوراً في الدائرة وأعلى صفحتك)' : 'صورتك: أضفها أو غيّرها (تظهر في الدائرة وأعلى صفحتك بعد مراجعة المشرف)'),
            ),
          ),
        const SizedBox(height: 10),
        Wrap(alignment: WrapAlignment.center, spacing: 8, runSpacing: 8, children: [
          for (var i = 0; i < inks.length; i++)
            ChoiceChip(
              avatar: CircleAvatar(backgroundColor: inks[i], radius: 9),
              label: Text(inkNames[i]),
              selected: hue == i,
              onSelected: (_) => setState(() => hue = i),
            ),
        ]),
        const SizedBox(height: 18),
        TextField(controller: name, maxLength: 20, onChanged: (_) => setState(() {}), decoration: const InputDecoration(labelText: 'اسمك الظاهر للناس')),
        TextField(
          controller: bio,
          maxLength: 120,
          minLines: 2,
          maxLines: 3,
          decoration: const InputDecoration(labelText: 'نبذة قصيرة أو بيت تحبه'),
        ),
        const SizedBox(height: 8),
        Text('بلدك', style: TextStyle(fontWeight: FontWeight.w700, color: C.ink(context))),
        const SizedBox(height: 6),
        Wrap(spacing: 6, runSpacing: 6, children: [
          ChoiceChip(label: const Text('لا أذكره'), selected: country.isEmpty, onSelected: (_) => setState(() => country = '')),
          for (final x in countries) ChoiceChip(label: Text('${x.$1} ${x.$2}'), selected: country == x.$2, onSelected: (_) => setState(() => country = x.$2)),
        ]),
        const SizedBox(height: 18),
        Text('شعرائي (ثلاثة على الأكثر)', style: TextStyle(fontWeight: FontWeight.w700, color: C.ink(context))),
        const SizedBox(height: 6),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final p in poets) InputChip(label: Text(p), onDeleted: () => setState(() => poets = [...poets]..remove(p))),
          if (poets.length < 3) ActionChip(avatar: const Icon(Icons.add_rounded, size: 18), label: const Text('أضف شاعراً'), onPressed: _pickPoet),
        ]),
        const SizedBox(height: 18),
        Text('بيتي المفضّل', style: TextStyle(fontWeight: FontWeight.w700, color: C.ink(context))),
        const SizedBox(height: 6),
        if (fav != null && '${fav!['a'] ?? ''}'.isNotEmpty)
          SoftCard(
            padding: const EdgeInsets.all(14),
            onTap: _pickVerse,
            child: Column(children: [
              VerseLines(['${fav!['a']}', if ('${fav!['b'] ?? ''}'.isNotEmpty) '${fav!['b']}'], size: 18),
              Text('${fav!['poet'] ?? ''}', style: TextStyle(color: C.muted(context))),
            ]),
          )
        else
          OutlinedButton.icon(onPressed: _pickVerse, icon: const Icon(Icons.format_quote_rounded), label: const Text('اختر بيتاً من المنتقيات')),
        const SizedBox(height: 24),
        FilledButton(
          style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 16)),
          onPressed: busy ? null : _save,
          child: Text(busy ? 'جارٍ الحفظ…' : 'احفظ', style: const TextStyle(fontSize: 17)),
        ),
      ]),
    );
  }
}

class _PoetPicker extends StatefulWidget {
  const _PoetPicker();
  @override
  State<_PoetPicker> createState() => _PoetPickerState();
}

class _PoetPickerState extends State<_PoetPicker> {
  String q = '';
  @override
  Widget build(BuildContext context) {
    final n = Ar.norm(q);
    final list = Library.namedPoets.where((p) => n.isEmpty || Ar.norm(p.name).contains(n)).take(80).toList();
    return Scaffold(
      appBar: AppBar(title: const Text('اختر شاعراً')),
      body: ListView(padding: pagePad(context, const EdgeInsets.fromLTRB(16, 4, 16, 40)), children: [
        TextField(
          autofocus: true,
          decoration: const InputDecoration(hintText: 'ابحث باسم الشاعر', prefixIcon: Icon(Icons.search_rounded)),
          onChanged: (v) => setState(() => q = v),
        ),
        const SizedBox(height: 8),
        for (final p in list)
          ListTile(
            title: Text(p.name, style: const TextStyle(fontWeight: FontWeight.w700)),
            subtitle: Text([p.era, p.death].where((x) => x.isNotEmpty).join(' · ')),
            onTap: () => Navigator.pop(context, p.name),
          ),
      ]),
    );
  }
}

class _VersePicker extends StatefulWidget {
  const _VersePicker();
  @override
  State<_VersePicker> createState() => _VersePickerState();
}

class _VersePickerState extends State<_VersePicker> {
  String q = '';
  @override
  Widget build(BuildContext context) {
    final n = Ar.norm(q);
    final found = <(Poem, int)>[];
    final pool = n.length < 2 ? Library.poems.where((p) => Store.i.likes.contains(p.id)).followedBy(Library.poems.take(30)) : Library.poems;
    for (final p in pool) {
      for (var i = 0; i < p.lines.length && found.length < 80; i++) {
        if (p.gone(i + 1)) continue;
        if (n.length < 2 ? i < 1 : (Ar.norm(p.lines[i].join(' ')).contains(n) || (Ar.norm(p.poet).contains(n) && i < 2))) found.add((p, i));
      }
      if (found.length >= 80) break;
    }
    return Scaffold(
      appBar: AppBar(title: const Text('اختر بيتك المفضّل')),
      body: ListView(padding: pagePad(context, const EdgeInsets.fromLTRB(16, 4, 16, 40)), children: [
        TextField(
          autofocus: true,
          decoration: const InputDecoration(hintText: 'ابحث بكلمة من البيت أو باسم الشاعر', prefixIcon: Icon(Icons.search_rounded)),
          onChanged: (v) => setState(() => q = v),
        ),
        const SizedBox(height: 10),
        for (final (p, i) in found)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: SoftCard(
              padding: const EdgeInsets.all(12),
              onTap: () => Navigator.pop(context, {
                'a': p.lines[i][0],
                'b': p.lines[i].length > 1 ? p.lines[i][1] : '',
                'poet': p.poet,
                'poem': p.id,
              }),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                VerseLines(p.lines[i], size: 18),
                Text(p.poet, style: TextStyle(fontSize: 13, color: C.accent(context))),
              ]),
            ),
          ),
      ]),
    );
  }
}
