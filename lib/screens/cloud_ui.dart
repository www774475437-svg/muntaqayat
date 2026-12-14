import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data.dart';
import '../services/cloud.dart';
import '../services/device.dart';
import '../ui.dart';
import 'boards.dart';
import 'golden.dart';
import 'group_challenge.dart';
import 'lists.dart';
import 'khatma.dart' show UpcomingDaysScreen;
import 'vault.dart';
import 'voices.dart';
import 'modchat.dart';
import 'newstuff.dart' show RedLine;
import 'recitals.dart';
import 'majlis.dart';
import 'majlis_plus.dart';
import 'mutun.dart';
import 'poem.dart';
import 'chatinfo.dart';
import 'voicenote.dart';
import 'qawafi.dart' show titlePresets, earlyTitle, bronze, MemberScreen, DraftsScreen, Monogram;
import 'sharh.dart';
import 'shawahid.dart' show ShahidPieceScreen;
import 'pics.dart';
import 'devplus.dart';
import 'forum.dart' show ForumScreen, Forum;

// Screens that talk to the server: accounts, quotes, tests by number,
// messages, reports, subscribers and statistics.

Widget _section(BuildContext context, String t) => Padding(
      padding: const EdgeInsets.fromLTRB(4, 18, 4, 8),
      child: Text(t, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: C.accent(context))),
    );

Widget _row(BuildContext context, IconData icon, String title, String sub, VoidCallback onTap) => Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: SoftCard(
        onTap: onTap,
        padding: const EdgeInsets.all(14),
        child: Row(children: [
          RoundIcon(icon, size: 46),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w700, color: C.ink(context))),
              if (sub.isNotEmpty) Text(sub, style: TextStyle(fontSize: 13.5, color: C.muted(context), height: 1.5)),
            ]),
          ),
          Icon(Icons.chevron_left_rounded, color: C.muted(context)),
        ]),
      ),
    );

int _n(dynamic v) => v is num ? (v < 0 ? 0 : v.toInt()) : 0;

/// A member in «الإحصائيات»: when he signed up in orange-red, his last visit in green, to tell them apart at a glance.
Widget _member(BuildContext context, Doc u, IconData icon, String title, String why, VoidCallback onTap) {
  final joined = _dateOf(u['joined']).isEmpty ? 'قبل ${Ar.num(Store.today - _n(u['joinedDay']))} يوماً' : '${_dateOf(u['joined'])} (${ago(u['joined'])})';
  return Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: SoftCard(
      onTap: onTap,
      padding: const EdgeInsets.all(14),
      child: Row(children: [
        RoundIcon(icon, size: 46),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w700, color: C.ink(context))),
            Text('سجّل: $joined', style: const TextStyle(fontSize: 13.5, height: 1.5, fontWeight: FontWeight.w600, color: Color(0xFFD9541E))),
            Text('آخر اتصال: ${_lastSeen(u)}', style: const TextStyle(fontSize: 13.5, height: 1.5, fontWeight: FontWeight.w600, color: Color(0xFF2E8B57))),
            if (why.isNotEmpty) Text(why, style: TextStyle(fontSize: 13, color: C.muted(context), height: 1.5)),
          ]),
        ),
        Icon(Icons.chevron_left_rounded, color: C.muted(context)),
      ]),
    ),
  );
}

String ago(dynamic ms) {
  if (ms is! num) return '';
  final d = DateTime.now().difference(DateTime.fromMillisecondsSinceEpoch(ms.toInt()));
  if (d.inMinutes < 2) return 'الآن';
  if (d.inHours < 1) return 'قبل ${Ar.num(d.inMinutes)} دقيقة';
  if (d.inDays < 1) return 'قبل ${Ar.num(d.inHours)} ساعة';
  return 'قبل ${Ar.num(d.inDays)} يوماً';
}

/// Asks the reader to sign in with Google when a feature needs an account.
Future<bool> needAccount(BuildContext context, [String why = '']) async {
  if (Cloud.i.signedIn) return true;
  final go = await showGlassSheet<String>(
    context: context,
    showDragHandle: true,
    builder: (c) => Padding(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 36),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Text('ادخل بحسابك', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        Text('${why.isEmpty ? '' : '$why\n\n'}تدخل ${Cloud.onApple ? 'بحساب Apple أو جوجل' : 'بحساب جوجل'} بضغطة واحدة، فيكون لك رقم شخصي ثابت من سبعة أرقام. لا نطلب كلمة مرور، ولا يظهر بريدك لأحد من القرّاء.',
            style: const TextStyle(fontSize: 16, height: 1.7)),
        const SizedBox(height: 16),
        if (Cloud.onApple) ...[
          FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: Colors.black, foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(vertical: 14)),
            onPressed: () => Navigator.pop(c, 'apple'),
            icon: const Icon(Icons.apple, size: 24),
            label: const Text('ادخل بحساب Apple', style: TextStyle(fontSize: 17)),
          ),
          const SizedBox(height: 10),
        ],
        FilledButton.icon(
          style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14)),
          onPressed: () => Navigator.pop(c, 'google'),
          icon: const Icon(Icons.login_rounded),
          label: const Text('ادخل بحساب جوجل', style: TextStyle(fontSize: 17)),
        ),
      ]),
    ),
  );
  if (go == null || !context.mounted) return false;
  final err = await Cloud.i.signIn(apple: go == 'apple');
  if (!context.mounted) return false;
  if (err != null) {
    toast(context, err);
    return false;
  }
  toast(context, 'أهلاً بك. رقمك الشخصي: ${Cloud.i.publicId}');
  return true;
}

// ------------------------------------------------------------ profile

/// Old way in. The one personal page is [MemberScreen]: the reader's own page holds his
/// numbers, achievements and account as well. With no account, he is asked to sign in.
class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Cloud.i,
        builder: (context, _) {
          final c = Cloud.i;
          if (c.signedIn) return MemberScreen(uid: c.uid, name: c.name, publicId: c.publicId);
          return Scaffold(
            appBar: AppBar(title: const Text('صفحتك الشخصية')),
            body: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                const Center(child: RoundIcon(Icons.person_rounded, size: 84)),
                const SizedBox(height: 14),
                Text('ادخل بحسابك لتكون لك صفحة شخصية برقم ثابت: ديوانك واقتباساتك وأوسمتك ومتابعوك.',
                    textAlign: TextAlign.center, style: TextStyle(fontSize: 16.5, height: 1.7, color: C.muted(context))),
                const SizedBox(height: 18),
                FilledButton.icon(
                  style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14)),
                  onPressed: () => needAccount(context),
                  icon: const Icon(Icons.login_rounded),
                  label: Text(Cloud.signInLabel, style: const TextStyle(fontSize: 17)),
                ),
              ]),
            ),
          );
        },
      );
}

/// «إنجازاتي» in the reader's own page: بيوت الذهب, his numbers and what he memorized.
class MyAchievements extends StatelessWidget {
  const MyAchievements({super.key});

  Widget _stat(BuildContext context, String n, String label) => Expanded(
        child: Column(children: [
          Text(n, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: C.accent(context))),
          Text(label, textAlign: TextAlign.center, style: TextStyle(fontSize: 12.5, color: C.muted(context))),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final s = Store.i, c = Cloud.i;
    final memo = s.memorized.values.fold<int>(0, (a, b) => a + b.length);
    final joined = c.profile['joined'];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SoftCard(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 6),
        child: Row(children: [
          _stat(context, Ar.num(_n(c.profile['points'])), 'نقطة'),
          _stat(context, Ar.num(memo), 'بيتاً حفظه'),
          _stat(context, Ar.num(_n(c.profile['streak'])), 'يوماً متتالياً'),
          _stat(context, Ar.num(s.days.length), 'يوماً'),
          _stat(context, Ar.num(s.likes.length), 'إعجاب'),
        ]),
      ),
      const SizedBox(height: 10),
      const GoldenSummary(),
      const SizedBox(height: 10),
      _row(context, Icons.map_outlined, 'خريطة قراءتي', 'قرأت ${Ar.num(ReadingMapScreen.percent())}٪ من الكتاب', () => push(context, const ReadingMapScreen())),
      _row(context, Icons.bookmark_border_rounded, 'المحفوظات', 'حفظت ${Ar.verses(memo)}', () => push(context, const MutunScreen())),
      _row(context, Icons.people_outline_rounded, 'شعرائي', '${Ar.num(s.followed.length)} من الشعراء تتابعهم', () => push(context, const MyPoetsScreen())),
      if (c.hasTitle('الشارح')) _row(context, Icons.menu_book_rounded, 'شروحي', 'ما شرحته من الأبيات', () => push(context, SharhListScreen(uid: c.uid, name: c.name))),
      _row(context, Icons.workspace_premium_outlined, 'اطلب شارة', 'الشارح، المقتبس، شاعر موثّق…', () => requestBadge(context)),
      if (joined is num)
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text('سجّلت ${ago(joined)}. تُحدَّث الأرقام على الخادم مرة في اليوم.', textAlign: TextAlign.center, style: TextStyle(color: C.muted(context), fontSize: 13.5)),
        ),
    ]);
  }
}

/// «خريطة قراءتي»: how much of every chapter of the book the reader has opened.
class ReadingMapScreen extends StatelessWidget {
  const ReadingMapScreen({super.key});

  static int percent() {
    final all = Library.poems.length;
    if (all == 0) return 0;
    return Library.poems.where((p) => (Store.i.reads[p.id] ?? 0) > 0).length * 100 ~/ all;
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Store.i,
        builder: (context, _) {
          final r = Store.i.reads;
          final all = Library.poems.length;
          final done = Library.poems.where((p) => (r[p.id] ?? 0) > 0).length;
          final bySection = <int, List<Chapter>>{};
          for (final c in Library.chapters) {
            bySection.putIfAbsent(c.section, () => []).add(c);
          }
          return Scaffold(
            appBar: AppBar(title: const Text('خريطة قراءتي')),
            body: ListView(padding: pagePad(context, const EdgeInsets.fromLTRB(16, 0, 16, 40)), children: [
              SoftCard(
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Text('قرأت ${Ar.num(done)} من ${Ar.num(all)} مقطعاً', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: C.ink(context))),
                  const SizedBox(height: 10),
                  LinearProgressIndicator(value: all == 0 ? 0 : done / all, minHeight: 10, borderRadius: BorderRadius.circular(6)),
                  const SizedBox(height: 6),
                  Text('${Ar.num(all == 0 ? 0 : done * 100 ~/ all)}٪ من «${Library.book}». يُحسب المقطع مقروءاً إذا فتحته.', style: TextStyle(fontSize: 13.5, color: C.muted(context))),
                ]),
              ),
              for (final e in bySection.entries) ...[
                if (e.key >= 0 && e.key < Library.sections.length) _section(context, Library.sections[e.key]),
                for (final c in e.value) _chapter(context, c, r),
              ],
            ]),
          );
        },
      );

  Widget _chapter(BuildContext context, Chapter c, Map<int, int> r) {
    final list = Library.ofChapter(c.index);
    if (list.isEmpty) return const SizedBox.shrink();
    final done = list.where((p) => (r[p.id] ?? 0) > 0).length;
    final full = done == list.length;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: SoftCard(
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
        onTap: () => openList(context, c.name, list),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(child: Text(c.name, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: C.ink(context)))),
            if (full) const Icon(Icons.check_circle_rounded, size: 18, color: bookGreen),
            const SizedBox(width: 6),
            Text('${Ar.num(done)} / ${Ar.num(list.length)}', style: TextStyle(fontSize: 13.5, color: C.muted(context))),
          ]),
          const SizedBox(height: 8),
          LinearProgressIndicator(value: done / list.length, minHeight: 6, borderRadius: BorderRadius.circular(4), color: full ? bookGreen : null),
        ]),
      ),
    );
  }
}

/// «حسابي» in the reader's own page: whom he follows, his page's background, signing out.
class MyAccount extends StatelessWidget {
  const MyAccount({super.key});

  @override
  Widget build(BuildContext context) {
    final c = Cloud.i;
    void home() => Navigator.of(context).popUntil((r) => r.isFirst);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (c.banned || c.suspended || c.warns.isNotEmpty) ...[
        SoftCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(c.banned ? 'حسابك محظور عن النشر' : (c.suspended ? 'حسابك موقوف مؤقتاً عن النشر' : 'وصلك إنذار'), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: Color(0xFFB3261E))),
            if ((c.banned || c.suspended) && c.blockReason.isNotEmpty) Text('السبب: ${c.blockReason}', style: TextStyle(height: 1.6, color: C.ink(context))),
            for (final w in c.warns.reversed.take(3)) Text('• ${w['text']} (${ago(w['at'])})', style: TextStyle(height: 1.6, color: C.ink(context))),
            TextButton(onPressed: () => push(context, const MessageDevScreen()), child: const Text('راسل المطوّر للمراجعة')),
          ]),
        ),
        const SizedBox(height: 10),
      ],
      _row(context, Icons.people_outline_rounded, 'من أتابعهم', 'ابحث عن أي شخص برقمه الشخصي', () => push(context, const FollowingScreen())),
      if (Store.i.feature('pubOwn')) _row(context, Icons.inventory_2_outlined, 'مسودّاتي', 'شعرك المحفوظ عندك قبل نشره', () => push(context, const DraftsScreen())),
      if (c.blocked.isNotEmpty) _row(context, Icons.block_rounded, 'المحجوبون', 'من حجبتهم: لا ترى ما يكتبون', () => push(context, const BlockedUsersScreen())),
      _row(context, Icons.graphic_eq_rounded, 'القرّاء', 'قصائد بإلقاء أسامة النهاري وأسامة الواعظ', () => push(context, const RecitersScreen())),
      if (Vault.backgrounds) _row(context, Icons.wallpaper_rounded, 'صورتي', 'صورة من جهازك تظهر في دائرتك وأعلى صفحتك', () => push(context, const MyBackgroundScreen())),
      if (Cloud.i.isDev || Cloud.i.modCan('بيت اليوم')) _row(context, Icons.event_note_outlined, 'أبيات الأيام القادمة', 'راجع بيت اليوم لمئتَي يوم، وأبعد ما لا يناسب', () => push(context, const UpcomingDaysScreen())),
      if (Voices.available && Voices.reviewer) _row(context, Icons.mic_none_rounded, 'مراجعة الإلقاءات', 'ما أرسله القرّاء من إلقائهم وينتظر القبول', () => push(context, const VoiceReviewScreen())),
      if (Vault.backgrounds && Vault.reviewer) _row(context, Icons.image_search_outlined, 'مراجعة الصور', 'خلفيات القرّاء التي تنتظر القبول', () => push(context, const PendingBackgroundsScreen())),
      if (c.isStaff) _row(context, Icons.groups_2_outlined, 'رسائل المشرفين', 'حديث المطوّر والمشرفين فيما بينهم', () => push(context, const ModChatScreen())),
      _row(context, Icons.mark_email_unread_outlined, 'راسلنا', '', () => push(context, const MessageDevScreen())),
      Wrap(spacing: 6, runSpacing: 6, children: [
        if (c.isDev) const Tag('حساب المطوّر'),
        if (c.plus) const Tag('مشترك'),
      ]),
      const SizedBox(height: 10),
      OutlinedButton.icon(
        style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14)),
        onPressed: () async {
          final ok = await showDialog<bool>(
            context: context,
            builder: (d) => AlertDialog(
              title: const Text('تسجيل الخروج'),
              content: const Text('تخرج من حسابك على هذا الجهاز. إعجاباتك ومجموعاتك تبقى في الجهاز.'),
              actions: [
                TextButton(onPressed: () => Navigator.pop(d), child: const Text('إلغاء')),
                FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('اخرج')),
              ],
            ),
          );
          if (ok != true) return;
          await c.signOut();
          if (!context.mounted) return;
          toast(context, 'خرجت من حسابك');
          home();
        },
        icon: const Icon(Icons.logout_rounded),
        label: const Text('تسجيل الخروج', style: TextStyle(fontSize: 16.5)),
      ),
      const SizedBox(height: 4),
      TextButton.icon(
        onPressed: () async {
          // the developer's own account holds the app's settings: it is never deleted from here
          if (c.isDev) {
            toast(context, 'هذا حساب المطوّر، ولا يُحذف من هنا. جرّب الحذف بحساب آخر.');
            return;
          }
          final ok = await showDialog<bool>(
            context: context,
            builder: (d) => AlertDialog(
              title: const Text('حذف الحساب'),
              content: const Text('يُحذف حسابك الآن وكل ما فيه على الخادم: اسمك ورقمك الشخصي ونقاطك وما نشرته وخلفيتك، ولا يُسترجع. وما قد يبقى من أثر (كرسائلك إلى المطوّر) يُزال خلال ثلاثين يوماً. ما في جوالك من إعجابات ومجموعات يبقى في الجوال.'),
              actions: [
                TextButton(onPressed: () => Navigator.pop(d), child: const Text('إلغاء')),
                FilledButton(onPressed: () => Navigator.pop(d, true), style: FilledButton.styleFrom(backgroundColor: const Color(0xFFB3261E)), child: const Text('احذف حسابي')),
              ],
            ),
          );
          if (ok != true) return;
          final done = await c.requestDeletion();
          if (!context.mounted) return;
          toast(context, done ? 'حُذف حسابك، وخرجت منه' : 'تعذّر الحذف. تحقّق من الإنترنت وحاول مرة أخرى.');
          if (done) home();
        },
        icon: const Icon(Icons.delete_forever_outlined, color: Color(0xFFB3261E)),
        label: const Text('احذف حسابي', style: TextStyle(color: Color(0xFFB3261E))),
      ),
    ]);
  }
}

/// «من أتابعهم» and the search by personal number.
class FollowingScreen extends StatefulWidget {
  const FollowingScreen({super.key});
  @override
  State<FollowingScreen> createState() => _FollowingScreenState();
}

class _FollowingScreenState extends State<FollowingScreen> {
  final ctl = TextEditingController();
  bool busy = false;

  Future<void> _find([String? id]) async {
    id ??= ctl.text.trim();
    if (id.length != 7) {
      toast(context, 'الرقم الشخصي سبعة أرقام');
      return;
    }
    if (!await needAccount(context, 'البحث بالرقم الشخصي يحتاج حساباً.')) return;
    setState(() => busy = true);
    final u = await Cloud.i.findUser(id);
    if (!mounted) return;
    setState(() => busy = false);
    if (u == null) {
      toast(context, 'لا يوجد حساب بهذا الرقم');
      return;
    }
    push(context, UserScreen(user: u));
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Cloud.i,
        builder: (context, _) {
          final f = Cloud.i.following;
          return Scaffold(
            appBar: AppBar(title: const Text('من أتابعهم')),
            body: ListView(padding: pagePad(context, const EdgeInsets.fromLTRB(16, 8, 16, 40)), children: [
              Row(children: [
                Expanded(
                  child: TextField(
                    controller: ctl,
                    keyboardType: TextInputType.number,
                    maxLength: 7,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: const InputDecoration(hintText: 'الرقم الشخصي، مثل: 1234567', counterText: ''),
                    onSubmitted: (_) => _find(),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton(onPressed: busy ? null : _find, child: Text(busy ? '…' : 'بحث')),
              ]),
              const SizedBox(height: 14),
              if (f.isEmpty) const EmptyNote(Icons.people_outline_rounded, 'لم تتابع أحداً بعد. ابحث برقم شخصي ثم اضغط «تابعه».'),
              for (final e in f.entries) _row(context, Icons.person_outline_rounded, e.value, 'رقمه: ${e.key}', () => _find(e.key)),
            ]),
          );
        },
      );
}

/// Another reader's page.
/// Opens, for the developer or a supervisor, everything he may do to one reader:
/// powers, badges, warning, suspension, ban and subscription.
Future<void> openUserAdmin(BuildContext context, String uid) async {
  final u = await Cloud.i.userByUid(uid);
  if (!context.mounted) return;
  if (u == null) {
    toast(context, 'تعذّر فتح حسابه. تحقّق من الإنترنت.');
    return;
  }
  push(context, UserScreen(user: u, admin: true));
}

class UserScreen extends StatefulWidget {
  final Doc user;

  /// Only the supervision card, opened from a conversation or a forum message.
  final bool admin;

  /// The supervision card alone, without a page around it: it stands inside the member's own page.
  final bool embedded;
  const UserScreen({super.key, required this.user, this.admin = false, this.embedded = false});
  @override
  State<UserScreen> createState() => _UserScreenState();
}

class _UserScreenState extends State<UserScreen> {
  Doc get user => widget.user;
  String get uid => '${user['uid']}';
  late final Future<int> followers = Cloud.i.followersCount(uid);

  Future<void> _plus(bool on, String kind) async {
    final ok = await Cloud.i.setPlus(uid, on, kind: kind);
    if (ok) {
      setState(() {
        user['plus'] = on;
        if (on) user['plusKind'] = kind;
      });
    }
    if (mounted) toast(context, !ok ? 'تعذّر' : (on ? 'صار مشتركاً ($kind)' : 'أُلغي اشتراكه'));
  }

  Future<String?> _reason(String title, {String hint = 'السبب (يراه صاحب الحساب)'}) async {
    // a supervisor: within his daily limit, and never without a reason
    if (!Cloud.i.isDev && !Cloud.i.dangerOk()) {
      toast(context, Cloud.i.limitNote);
      return null;
    }
    final r = await _askReason(title, hint);
    if (r != null && r.isEmpty && !Cloud.i.isDev) {
      if (mounted) toast(context, 'اكتب السبب أولاً: يراه المطوّر في سجلّ المشرفين.');
      return null;
    }
    return r;
  }

  Future<String?> _askReason(String title, String hint) {
    final t = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text(title),
        content: TextField(controller: t, minLines: 2, maxLines: 5, autofocus: true, decoration: InputDecoration(hintText: hint)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(d, t.text.trim()), child: const Text('تأكيد')),
        ],
      ),
    );
  }

  Map get g => (user['grants'] as Map?) ?? {};
  List<String> get _titles => [for (final t in g['titles'] as List? ?? const []) '$t'];

  Future<void> _setTitles(List<String> t) async {
    final had = _titles.contains(earlyTitle);
    final ok = await Cloud.i.setTitles(uid, t, before: _titles);
    if (ok) _g('titles', t);
    // the early-member badge comes with a word from the developer, in the bell and in his messages
    if (ok && !had && t.contains(earlyTitle)) {
      await Cloud.i.inboxSend(uid, 'ميّزك أبو عبد الرحمن أحمد الأثري، وأضاف لك شارة «من الأوائل» البرونزية؛ لأنك من أوائل من سجّلوا في «منتقيات الشعر». تظهر الشارة بجانب اسمك في صفحتك وفي المنتدى وفي اقتباساتك. شكراً لك على سبقك.');
    }
    if (mounted) toast(context, ok ? 'حُفظت الشارات' : 'تعذّر الحفظ');
  }

  /// The badges sheet: the ready ones as chips, or one he writes.
  Future<void> _pickTitles() async {
    final chosen = [..._titles];
    final custom = TextEditingController();
    final saved = await showGlassSheet<List<String>>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (s) => StatefulBuilder(
        builder: (s, set) => Padding(
          padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(s).bottom),
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text('شارات ${user['name'] ?? 'قارئ'}', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
              const SizedBox(height: 4),
              Text('تظهر تحت اسمه في صفحته، وبجانب اسمه في المنتدى والاقتباسات والتحديات.', style: TextStyle(color: C.muted(s), height: 1.5)),
              const SizedBox(height: 12),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final t in {...titlePresets.keys, ...chosen})
                  FilterChip(
                    avatar: Icon(titlePresets[t] ?? Icons.workspace_premium_rounded, size: 18, color: t == earlyTitle ? bronze : null),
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
      ),
    );
    if (saved != null && mounted) await _setTitles(saved);
  }
  // the warning / suspension / ban buttons stay folded behind one button
  bool _tools = false;
  void _g(String k, dynamic v) => setState(() => user['grants'] = {...g, k: v});

  Widget _moderation(BuildContext context) {
    final c = Cloud.i;
    final banned = user['banned'] == true;
    final until = _n(g['until']);
    final suspended = until > DateTime.now().millisecondsSinceEpoch;
    final device = '${user['device'] ?? ''}';
    final devBanned = c.bannedDevices.contains(device);
    final warns = [for (final w in g['warns'] as List? ?? []) w as Map];
    Widget b(String t, VoidCallback f) => OutlinedButton(onPressed: f, child: Text(t));
    return SoftCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('الإشراف', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: C.ink(context))),
        const SizedBox(height: 4),
        Text(
          banned
              ? 'محظور الحساب ${ago(g['at'])}${'${g['reason'] ?? ''}'.isEmpty ? '' : ' · السبب: ${g['reason']}'}'
              : suspended
                  ? 'موقوف مؤقتاً: بقي ${Ar.num(((until - DateTime.now().millisecondsSinceEpoch) / 86400000).ceil())} يوماً${'${g['reason'] ?? ''}'.isEmpty ? '' : ' · السبب: ${g['reason']}'}'
                  : 'لا حظر عليه.',
          style: TextStyle(height: 1.6, color: banned || suspended ? const Color(0xFFB3261E) : C.muted(context)),
        ),
        if (devBanned) const Text('هاتفه محظور.', style: TextStyle(color: Color(0xFFB3261E))),
        if (g['noMsg'] == true) const Text('مراسلته للمطوّر موقوفة.', style: TextStyle(color: Color(0xFFB3261E))),
        if (g['noBg'] == true) const Text('ممنوع من إضافة الخلفيات.', style: TextStyle(color: Color(0xFFB3261E))),
        for (final w in warns.reversed.take(5)) Text('• إنذار ${ago(w['at'])}: ${w['text']}', style: TextStyle(height: 1.6, color: C.ink(context))),
        const SizedBox(height: 8),
        if (c.isDev)
          SizedBox(
            width: double.infinity,
            child: FilledButton.tonalIcon(
              onPressed: () => push(context, ModPermsScreen(uid: uid, name: '${user['name'] ?? 'قارئ'}')),
              icon: const Icon(Icons.admin_panel_settings_outlined),
              label: Text(c.mods.containsKey(uid) ? 'صلاحياته في الإشراف' : 'اجعله مشرفاً وحدّد صلاحياته'),
            ),
          ),
        if (c.isDev) ...[
          SizedBox(
            width: double.infinity,
            child: FilledButton.tonalIcon(
              style: FilledButton.styleFrom(foregroundColor: bronze),
              onPressed: () => _setTitles(_titles.contains(earlyTitle) ? (_titles..remove(earlyTitle)) : [earlyTitle, ..._titles]),
              icon: const Icon(Icons.looks_one_rounded),
              label: Text(_titles.contains(earlyTitle) ? 'انزع شارة «من الأوائل»' : 'امنحه شارة «من الأوائل» (البرونزية)'),
            ),
          ),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: _pickTitles,
              icon: const Icon(Icons.workspace_premium_outlined),
              label: Text(_titles.isEmpty ? 'امنحه شارات' : 'شاراته: ${_titles.join('، ')}'),
            ),
          ),
        ],
        SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            onPressed: () => setState(() => _tools = !_tools),
            icon: Icon(_tools ? Icons.expand_less_rounded : Icons.expand_more_rounded),
            label: Text(_tools ? 'أخفِ الأزرار' : 'الإنذار والإيقاف والحظر والخلفية والاشتراك'),
          ),
        ),
        if (_tools)
        Wrap(spacing: 8, runSpacing: 4, children: [
          if (c.can('حظر') || c.can('إيقاف')) ...[
            b('إنذار', () async {
              final r = await _reason('إنذار مكتوب', hint: 'خالفتَ في كذا…');
              if (r == null || r.isEmpty) return;
              final ok = await c.warnUser(uid, r, name: '${user['name'] ?? ''}');
              if (ok) _g('warns', [...warns, {'text': r, 'at': DateTime.now().millisecondsSinceEpoch}]);
              if (context.mounted) toast(context, ok ? 'وصله الإنذار' : 'تعذّر');
            }),
            if (!suspended)
              for (final d in const [3, 7, 30])
                b('إيقاف ${Ar.num(d)} أيام', () async {
                  final r = await _reason('إيقاف مؤقت ${Ar.num(d)} أيام');
                  if (r == null) return;
                  final ok = await c.suspendUser(uid, d, r, name: '${user['name'] ?? ''}');
                  if (ok) {
                    _g('until', DateTime.now().millisecondsSinceEpoch + d * 86400000);
                    _g('reason', r);
                  }
                  if (context.mounted) toast(context, ok ? 'أُوقف مؤقتاً' : 'تعذّر');
                })
            else
              b('ارفع الإيقاف', () async {
                if (await c.suspendUser(uid, 0, '', name: '${user['name'] ?? ''}')) _g('until', 0);
              }),
            if (c.can('حظر')) b(banned ? 'ارفع حظر الحساب' : 'احظر الحساب', () async {
              final r = banned ? '' : await _reason('حظر الحساب');
              if (r == null) return;
              final ok = await c.banUser(uid, !banned, r, name: '${user['name'] ?? ''}');
              if (ok) {
                setState(() => user['banned'] = !banned);
                _g('reason', r);
                _g('at', DateTime.now().millisecondsSinceEpoch);
              }
              if (context.mounted) toast(context, !ok ? 'تعذّر' : (banned ? 'رُفع الحظر' : 'حُظر الحساب'));
            }),
            if (device.isNotEmpty && c.isDev)
              b(devBanned ? 'ارفع حظر الهاتف' : 'احظر هاتفه', () {
                c.banDevice(device, !devBanned);
                setState(() {});
              }),
            if (c.isDev) b(g['noMsg'] == true ? 'اسمح بمراسلتي' : 'امنع مراسلتي', () async {
              final on = g['noMsg'] != true;
              if (await c.setNoMsg(uid, on)) _g('noMsg', on);
            }),
          ],
          if (c.can('حذف خلفية'))
            b('احذف خلفيته', () async {
              final ok = await Vault.removeOf(uid);
              if (context.mounted) toast(context, ok ? 'حُذفت خلفيته' : 'تعذّر الحذف');
            }),
          if (c.can('منع من الخلفيات'))
            b(g['noBg'] == true ? 'اسمح له بالخلفيات' : 'امنعه من الخلفيات', () async {
              final on = g['noBg'] != true;
              final ok = on ? await c.setNoBg(uid, true) : await Vault.allow(uid);
              if (ok) _g('noBg', on);
              if (context.mounted) toast(context, !ok ? 'تعذّر' : (on ? 'مُنع من الخلفيات' : 'سُمح له بالخلفيات'));
            }),
          if (c.isDev) ...[
            if ((user['plusKind'] == 'مدفوع' || user['paid'] is Map) && Cloud.isPlus(user))
              const Padding(padding: EdgeInsets.symmetric(vertical: 10), child: Text('اشتراكه مدفوع: لا يُلغى.'))
            else if (Cloud.isPlus(user))
              b('ألغِ اشتراك الهدية', () => _plus(false, ''))
            else ...[
              b('اشتراك هدية منّي', () => _plus(true, 'هدية')),
              b('اشتراك مدفوع', () => _plus(true, 'مدفوع')),
            ],
          ],
        ]),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final id = '${user['publicId']}', name = '${user['name'] ?? 'قارئ'}';
    // one page for a member wherever he is opened from: the full page of «قوافي», with the supervision inside it
    if (!widget.admin && !widget.embedded) return MemberScreen(uid: uid, name: name, publicId: id == 'null' ? '' : id);
    if (widget.embedded) {
      return ListenableBuilder(listenable: Cloud.i, builder: (context, _) => _moderation(context));
    }
    return ListenableBuilder(
      listenable: Cloud.i,
      builder: (context, _) {
        final c = Cloud.i;
        final following = c.following.containsKey(id);
        final mine = uid == c.uid;
        if (widget.admin) {
          return Scaffold(
            appBar: AppBar(title: Text('إدارة: $name')),
            body: ListView(padding: pagePad(context, const EdgeInsets.fromLTRB(16, 0, 16, 140)), children: [
              Text('رقمه: $id', style: TextStyle(color: C.muted(context))),
              const SizedBox(height: 8),
              _moderation(context),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: () => push(context, UserScreen(user: user)),
                icon: const Icon(Icons.person_outline_rounded),
                label: const Text('صفحته كاملة'),
              ),
            ]),
          );
        }
        return Scaffold(
          appBar: AppBar(title: Text(name), actions: [
            if (!mine)
              IconButton(
                tooltip: 'إبلاغ',
                icon: const Icon(Icons.flag_outlined),
                onPressed: () async {
                  final ok = await c.report('اسم', id, name, ofUid: uid);
                  if (context.mounted) toast(context, ok ? 'وصل بلاغك إلى المطوّر' : 'تعذّر الإرسال');
                },
              ),
          ]),
          body: ListView(padding: pagePad(context, const EdgeInsets.fromLTRB(16, 0, 16, 40)), children: [
            SoftCard(
              child: Column(children: [
                Container(
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: Majlis.rankColors[Majlis.rankIndex(Majlis.levelOf(_n(user['points'])))], width: 3)),
                  child: const RoundIcon(Icons.person_rounded, size: 64),
                ),
                const SizedBox(height: 6),
                Text(name, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: C.ink(context))),
                Text('رقمه الشخصي: $id', style: TextStyle(color: C.muted(context))),
                const SizedBox(height: 6),
                Wrap(spacing: 6, runSpacing: 6, alignment: WrapAlignment.center, children: [
                  RankBadge(_n(user['points'])),
                  if (Cloud.isPlus(user)) Tag('مشترك${c.isDev ? ' · ${user['plusKind'] ?? 'هدية'}' : ''}'),
                  if (user['banned'] == true) const Tag('محظور عن النشر'),
                ]),
                const SizedBox(height: 12),
                Row(children: [
                  Expanded(
                    child: InkWell(
                      onTap: () => push(context, FollowListScreen(title: 'متابِعو $name', load: () => c.followers(uid))),
                      child: Column(children: [
                        FutureBuilder<int>(future: followers, builder: (_, s) => Text(Ar.num(s.data ?? 0), style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: C.ink(context)))),
                        Text('المتابِعون', style: TextStyle(fontSize: 13, color: C.muted(context))),
                      ]),
                    ),
                  ),
                  Expanded(
                    child: InkWell(
                      onTap: () => push(context, FollowListScreen(title: 'يتابعهم $name', load: () => c.usersByUid(List<String>.from(user['following'] as List? ?? [])))),
                      child: Column(children: [
                        Text(Ar.num((user['following'] as List? ?? []).length), style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: C.ink(context))),
                        Text('يتابع', style: TextStyle(fontSize: 13, color: C.muted(context))),
                      ]),
                    ),
                  ),
                  Expanded(
                    child: Column(children: [
                      Text(Ar.num(_n(user['poets'])), style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: C.ink(context))),
                      Text('الشعراء', style: TextStyle(fontSize: 13, color: C.muted(context))),
                    ]),
                  ),
                ]),
                const SizedBox(height: 10),
                Text('${Ar.num(_n(user['points']))} نقطة · حفظ ${Ar.verses(_n(user['memo']))} · ${Ar.num(_n(user['streak']))} يوماً متتالياً',
                    textAlign: TextAlign.center, style: TextStyle(color: C.muted(context))),
                if (!mine) ...[
                  const SizedBox(height: 10),
                  Wrap(spacing: 8, runSpacing: 4, alignment: WrapAlignment.center, children: [
                    following
                        ? OutlinedButton(onPressed: () => c.follow(id, name, false, ofUid: uid), child: const Text('ألغِ المتابعة'))
                        : FilledButton(onPressed: () => c.follow(id, name, true, ofUid: uid), child: const Text('تابعه')),
                    // on the developer's own page: what is written from here reaches him alone
                    if (uid == c.devUid && c.devUid.isNotEmpty && !c.isDev)
                      FilledButton.tonalIcon(onPressed: () => push(context, const MessageDevScreen(private: true)), icon: const Icon(Icons.lock_person_outlined, size: 18), label: const Text('راسله شخصياً')),
                    if (Store.i.feature('duel'))
                      OutlinedButton.icon(
                        onPressed: () async {
                          final picks = Majlis.pick();
                          final duel = await c.newDuel(user, picks);
                          if (!context.mounted) return;
                          if (duel == null) {
                            toast(context, 'تعذّر إنشاء المبارزة');
                            return;
                          }
                          push(context, ChallengeScreen(picks: picks, duel: duel));
                        },
                        icon: const Icon(Icons.sports_kabaddi_rounded),
                        label: const Text('بارزه'),
                      ),
                    if (c.isDev)
                      OutlinedButton.icon(
                        onPressed: () => push(context, DevChatScreen(msgs: const [], user: user)),
                        icon: const Icon(Icons.forum_outlined),
                        label: const Text('راسله'),
                      ),
                  ]),
                ],
              ]),
            ),
            if (!mine && c.canManage) ...[const SizedBox(height: 10), _moderation(context)],
            _section(context, 'اقتباساته'),
            QuotesList(of: uid),
          ]),
        );
      },
    );
  }
}

/// A list of readers (followers, following…): every name opens its page.
class FollowListScreen extends StatelessWidget {
  final String title;
  final Future<List<Doc>> Function() load;
  const FollowListScreen({super.key, required this.title, required this.load});
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(title)),
        body: FutureBuilder<List<Doc>>(
          future: load(),
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
            final list = snap.data ?? [];
            if (list.isEmpty) return const EmptyNote(Icons.people_outline_rounded, 'لا أحد هنا بعد.');
            return ListView(padding: pagePad(context, const EdgeInsets.fromLTRB(16, 0, 16, 40)), children: [
              for (final u in list)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: SoftCard(
                    padding: const EdgeInsets.all(12),
                    onTap: () => push(context, UserScreen(user: u)),
                    child: Row(children: [
                      Monogram(name: '${u['name'] ?? 'قارئ'}', uid: '${u['uid'] ?? ''}', points: _n(u['points']), hue: _n(u['hue']), size: 44),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('${u['name'] ?? 'قارئ'}', style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w700, color: C.ink(context))),
                          Text('رقمه: ${u['publicId']}', style: TextStyle(fontSize: 12.5, color: C.muted(context))),
                        ]),
                      ),
                      RankBadge(_n(u['points']), small: true),
                    ]),
                  ),
                ),
            ]);
          },
        ),
      );
}

/// The poets the reader follows.
class MyPoetsScreen extends StatelessWidget {
  const MyPoetsScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final names = Store.i.followed.toList()..sort();
    return Scaffold(
      appBar: AppBar(title: const Text('شعرائي')),
      body: names.isEmpty
          ? const EmptyNote(Icons.person_search_outlined, 'لم تتابع شاعراً بعد. افتح صفحة أي شاعر واضغط «متابعة».')
          : ListView(padding: pagePad(context, const EdgeInsets.fromLTRB(16, 0, 16, 40)), children: [
              for (final n in names) _row(context, Icons.history_edu_rounded, n, '', () => push(context, PoetScreen(name: n))),
            ]),
    );
  }
}

/// «المبارزات»: the same five verses for two; the higher score wins.
/// The five verses of a duel, in order.
List<(Poem, int)> duelPicks(Doc d) => [
      for (final k in d['picks'] as List? ?? [])
        if (Library.byId[int.tryParse('$k'.split(':').first)] != null) (Library.byId[int.parse('$k'.split(':').first)]!, int.parse('$k'.split(':').last))
    ];

/// The other person in a duel, from my side.
String duelOtherUid(Doc d) => d['teacher'] == Cloud.i.uid ? '${(d['students'] as List? ?? ['']).first}' : '${d['teacher']}';

bool duelHasUid(Doc d, String uid) => d['teacher'] == uid || (d['students'] as List? ?? []).contains(uid);

/// Plays each duel one after another. Moving from one person's challenge to the next happens here.
Future<void> playDuels(BuildContext context, List<Doc> list) async {
  for (final d in list) {
    final picks = duelPicks(d);
    if (picks.length != 5) continue;
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => ChallengeScreen(picks: picks, duel: '${d['id']}')));
    if (!context.mounted) return;
  }
}

class DuelsScreen extends StatefulWidget {
  const DuelsScreen({super.key});
  @override
  State<DuelsScreen> createState() => _DuelsScreenState();
}

class _DuelsScreenState extends State<DuelsScreen> {
  Future<List<Doc>> job = Cloud.i.duels();
  final _player = AudioPlayer();

  @override
  void initState() {
    super.initState();
    // A short chime on entering the arena.
    _player.play(AssetSource('sounds/enter.wav'), volume: 0.5).catchError((_) {});
  }

  @override
  void dispose() {
    _player.dispose();
    super.dispose();
  }

  List<(Poem, int)> _picks(Doc d) => [
        for (final k in d['picks'] as List? ?? [])
          if (Library.byId[int.tryParse('$k'.split(':').first)] != null) (Library.byId[int.parse('$k'.split(':').first)]!, int.parse('$k'.split(':').last))
      ];

  /// Counts my wins once for the «الغالب» medal.
  void _countWins(List<Doc> list) {
    final m = Store.i.majlis;
    final counted = [...(m['duelsCounted'] as List? ?? [])];
    var wins = 0;
    for (final d in list) {
      final r = d['results'] as Map? ?? {};
      if (r.length < 2 || counted.contains(d['id'])) continue;
      final mine = _n((r[Cloud.i.uid] as Map?)?['r']);
      final other = r.entries.where((e) => e.key != Cloud.i.uid).map((e) => _n((e.value as Map)['r'])).fold(0, (a, b) => a > b ? a : b);
      counted.add(d['id']);
      if (mine > other) wins++;
    }
    if (counted.length != (m['duelsCounted'] as List? ?? []).length) {
      m['duelsCounted'] = counted.length > 200 ? counted.sublist(counted.length - 200) : counted;
      final st = Map<String, dynamic>.from(Majlis.st);
      st['duelWins'] = _n(st['duelWins']) + wins;
      m['st'] = st;
      Store.i.saveMajlis();
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('المبارزات'), actions: [
          IconButton(tooltip: 'المتصدرون', onPressed: () => push(context, const BoardsScreen()), icon: const Icon(Icons.emoji_events_outlined)),
          IconButton(onPressed: () => setState(() => job = Cloud.i.duels()), icon: const Icon(Icons.refresh_rounded)),
        ]),
        body: !Cloud.i.signedIn
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    const Text('المبارزة تحتاج حساباً، لتتحدى صديقك برقمه الشخصي.', textAlign: TextAlign.center),
                    const SizedBox(height: 10),
                    FilledButton(
                      onPressed: () async {
                        if (await needAccount(context) && mounted) setState(() => job = Cloud.i.duels());
                      },
                      child: Text(Cloud.signInLabel),
                    ),
                  ]),
                ),
              )
            : FutureBuilder<List<Doc>>(
                future: job,
                builder: (context, snap) {
                  if (snap.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
                  final list = snap.data ?? [];
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    _countWins(list);
                    _publish(list);
                  });
                  return ListView(padding: pagePad(context, const EdgeInsets.fromLTRB(16, 0, 16, 40)), children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 20),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(22),
                        gradient: const LinearGradient(colors: [Color(0xFF2A211A), Color(0xFF4A3622)], begin: Alignment.topRight, end: Alignment.bottomLeft),
                        border: Border.all(color: const Color(0xFFD9B45A)),
                      ),
                      child: Row(children: [
                        const Icon(Icons.sports_kabaddi_rounded, size: 40, color: Color(0xFFD9B45A)),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            const Text('ساحة المبارزات', style: TextStyle(fontFamily: 'ArefRuqaa', fontSize: 26, fontWeight: FontWeight.w700, color: Color(0xFFF3DFA6))),
                            Text('تحدَّ صديقاً، أو نازل الجميع في تحدي الأسبوع والجمعة.', style: TextStyle(fontSize: 13.5, height: 1.6, color: Colors.white.withValues(alpha: 0.8))),
                          ]),
                        ),
                      ]),
                    ),
                    const SizedBox(height: 12),
                    const GroupChallenges(),
                    const SizedBox(height: 12),
                    SoftCard(
                      padding: const EdgeInsets.all(14),
                      child: Text('لتبارز صديقاً: افتح «من أتابعهم» من صفحتك، ابحث برقمه الشخصي، ثم اضغط «بارزه». تلعبان الأبيات الخمسة نفسها.', style: TextStyle(height: 1.7, color: C.ink(context))),
                    ),
                    const SizedBox(height: 6),
                    TextButton.icon(onPressed: () => push(context, const FollowingScreen()), icon: const Icon(Icons.search_rounded), label: const Text('ابحث برقم شخصي')),
                    _statsCard(context, list),
                    if (_pending(list).isNotEmpty) ...[
                      _section(context, 'تحديات تنتظر ردّك (${Ar.num(_pending(list).length)})'),
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: FilledButton.icon(
                          icon: const Icon(Icons.play_arrow_rounded),
                          label: const Text('ابدأ كل التحديات'),
                          onPressed: () async {
                            await playDuels(context, _pending(list));
                            if (mounted) setState(() => job = Cloud.i.duels());
                          },
                        ),
                      ),
                      for (final d in _pending(list)) _card(context, d),
                    ],
                    if (list.isEmpty) const EmptyNote(Icons.sports_kabaddi_rounded, 'لا مبارزات بعد.'),
                    for (final d in list.where((d) => !_pending(list).contains(d))) _card(context, d),
                  ]);
                },
              ),
      );

  /// Publishes my duel totals for the board: challenges sent, finished, and won.
  void _publish(List<Doc> list) {
    final me = Cloud.i.uid;
    var sent = 0, done = 0, won = 0;
    for (final d in list) {
      final r = d['results'] as Map? ?? {};
      final mine = r[me] as Map?;
      if (d['teacher'] == me) {
        sent++;
      }
      if (mine == null) continue;
      done++;
      final others = r.entries.where((e) => e.key != me).toList();
      if (others.isEmpty) continue;
      if (_n(mine['r']) > _n((others.first.value as Map)['r'])) won++;
    }
    Cloud.i.publishStats({'duelSent': sent, 'duelDone': done, 'duelWon': won});
  }

  /// Challenges sent to me that I have not played yet, shown first.
  List<Doc> _pending(List<Doc> list) => [
        for (final d in list)
          if (d['teacher'] != Cloud.i.uid && (d['results'] as Map? ?? {})[Cloud.i.uid] == null) d
      ];

  /// My numbers: how many challenges I sent and finished, my wins and losses,
  /// and the win rate among the finished ones. A duel counts only when both finished.
  Widget _statsCard(BuildContext context, List<Doc> list) {
    final me = Cloud.i.uid;
    var sent = 0, sentDone = 0, played = 0, won = 0, lost = 0, waiting = 0, both = 0;
    for (final d in list) {
      final r = d['results'] as Map? ?? {};
      final mine = r[me] as Map?;
      if (d['teacher'] == me) {
        sent++;
        if (mine != null) sentDone++;
      } else if (mine == null) {
        waiting++;
      }
      if (mine == null) continue;
      played++;
      final others = r.entries.where((e) => e.key != me).toList();
      if (others.isEmpty) continue;
      final a = _n(mine['r']), b = _n((others.first.value as Map)['r']);
      both++;
      if (a > b) won++;
      if (a < b) lost++;
    }
    int pct(int a, int b) => b == 0 ? 0 : (a * 100 / b).round();
    final finished = both;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SoftCard(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('إحصائياتك', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: C.ink(context))),
          const SizedBox(height: 8),
          Text('أرسلتَ ${Ar.num(sent)} تحدياً، أنجزتَ ${Ar.num(sentDone)} منها (${Ar.num(pct(sentDone, sent))}٪)', style: TextStyle(height: 1.7, color: C.ink(context))),
          Text('فزتَ في ${Ar.num(won)}، وخسرتَ في ${Ar.num(lost)}، ونسبة فوزك ${Ar.num(pct(won, finished))}٪ من المكتملة', style: TextStyle(height: 1.7, color: C.ink(context))),
          if (waiting > 0) Text('لديك ${Ar.num(waiting)} تحدياً بانتظار ردّك', style: TextStyle(height: 1.7, color: C.accent(context), fontWeight: FontWeight.w700)),
          if (both > 0) ...[
            const SizedBox(height: 10),
            WinBar(won: won, lost: lost, tied: both - won - lost),
          ],
        ]),
      ),
      const SizedBox(height: 6),
    ]);
  }

  Widget _card(BuildContext context, Doc d) {
    final me = Cloud.i.uid;
    final iStarted = d['teacher'] == me;
    final r = d['results'] as Map? ?? {};
    final mine = r[me] as Map?;
    final otherE = r.entries.where((e) => e.key != me).toList();
    final other = otherE.isEmpty ? null : otherE.first.value as Map;
    final otherName = iStarted ? '${d['oppName'] ?? 'صاحبك'}' : '${d['teacherName'] ?? 'صاحبك'}';
    final picks = _picks(d);
    String verdict() {
      if (mine == null) return iStarted ? 'لم تُكمل تحديك بعد' : 'بانتظار ردّك: العب لترى النتيجة';
      if (other == null) return 'أكملتَ. ننتظر $otherName';
      final a = _n(mine['r']), b = _n(other['r']);
      return a > b ? 'فزتَ على $otherName' : (a == b ? 'تعادلتما' : 'فاز $otherName');
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: SoftCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(
              child: InkWell(
                onTap: () => push(context, DuelPersonScreen(uid: duelOtherUid(d), name: otherName, publicId: '${iStarted ? d['oppPublicId'] ?? '' : d['teacherPublicId'] ?? ''}')),
                child: Text(
                  'مع $otherName${(iStarted ? d['oppPublicId'] : d['teacherPublicId']) == null ? '' : '  ·  ${(iStarted ? d['oppPublicId'] : d['teacherPublicId'])}'}',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: C.ink(context)),
                ),
              ),
            ),
            Text(ago(d['at']), style: TextStyle(fontSize: 12, color: C.muted(context))),
          ]),
          Text(verdict(), style: TextStyle(color: C.accent(context), fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(
              child: Column(children: [
                ShapeBadge(size: 64, fraction: mine == null ? 0 : _n(mine['r']) / 100, seed: '${d['id']}'.hashCode),
                const Text('أنت'),
              ]),
            ),
            Expanded(
              child: Column(children: [
                // The other side stays hidden until I have played.
                ShapeBadge(size: 64, fraction: mine == null || other == null ? 0 : _n(other['r']) / 100, seed: '${d['id']}'.hashCode),
                Text(otherName, maxLines: 1, overflow: TextOverflow.ellipsis),
              ]),
            ),
          ]),
          if (mine == null && picks.length == 5) ...[
            const SizedBox(height: 8),
            FilledButton(
              onPressed: () async {
                await Navigator.of(context).push(MaterialPageRoute(builder: (_) => ChallengeScreen(picks: picks, duel: '${d['id']}')));
                if (mounted) setState(() => job = Cloud.i.duels());
              },
              child: const Text('العب المبارزة'),
            ),
          ],
        ]),
      ),
    );
  }
}

/// A person's page in duels: the challenges between us, who won how many,
/// their pending challenges to me, and follow.
class DuelPersonScreen extends StatefulWidget {
  final String uid, name, publicId;
  const DuelPersonScreen({super.key, required this.uid, required this.name, required this.publicId});
  @override
  State<DuelPersonScreen> createState() => _DuelPersonScreenState();
}

class _DuelPersonScreenState extends State<DuelPersonScreen> {
  late Future<List<Doc>> job = Cloud.i.duels();

  @override
  Widget build(BuildContext context) {
    final title = widget.name.isEmpty ? widget.publicId : widget.name;
    return ListenableBuilder(
      listenable: Cloud.i,
      builder: (context, _) => Scaffold(
        appBar: AppBar(title: Text(title)),
        body: FutureBuilder<List<Doc>>(
          future: job,
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
            final me = Cloud.i.uid;
            final between = <Doc>[for (final d in snap.data ?? <Doc>[]) if (duelHasUid(d, widget.uid)) d];
            var won = 0, lost = 0, tied = 0, pendingToMe = 0;
            for (final d in between) {
              final r = d['results'] as Map? ?? {};
              final a = r[me] as Map?;
              final b = r[widget.uid] as Map?;
              if (a == null && d['teacher'] != me) pendingToMe++;
              if (a == null || b == null) continue;
              final x = _n(a['r']), y = _n(b['r']);
              if (x > y) won++;
              if (x < y) lost++;
              if (x == y) tied++;
            }
            final pending = <Doc>[for (final d in between) if (d['teacher'] != me && (d['results'] as Map? ?? {})[me] == null) d];
            final following = Cloud.i.following.containsKey(widget.publicId);
            return ListView(padding: pagePad(context, const EdgeInsets.fromLTRB(16, 8, 16, 40)), children: [
              SoftCard(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(title, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: C.ink(context))),
                  if (widget.publicId.isNotEmpty) Text('رقمه: ${widget.publicId}', style: TextStyle(color: C.muted(context))),
                  const SizedBox(height: 10),
                  Text('المكتملة بينكما: فزتَ في ${Ar.num(won)}، وفاز في ${Ar.num(lost)}، وتعادلتما في ${Ar.num(tied)}', style: TextStyle(height: 1.7, color: C.ink(context))),
                  if (won + lost + tied > 0) ...[
                    const SizedBox(height: 8),
                    WinBar(won: won, lost: lost, tied: tied),
                  ],
                  if (pendingToMe > 0) Text('لديك ${Ar.num(pendingToMe)} تحدياً بانتظار ردّك منه', style: TextStyle(height: 1.7, color: C.accent(context), fontWeight: FontWeight.w700)),
                ]),
              ),
              const SizedBox(height: 10),
              if (pending.isNotEmpty)
                FilledButton.icon(
                  icon: const Icon(Icons.play_arrow_rounded),
                  label: Text('ابدأ تحدياته (${Ar.num(pending.length)})'),
                  onPressed: () async {
                    await playDuels(context, pending);
                    if (mounted) setState(() => job = Cloud.i.duels());
                  },
                ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                icon: Icon(following ? Icons.person_remove_outlined : Icons.person_add_alt_1_outlined),
                label: Text(following ? 'إلغاء الصداقة' : 'صادقه'),
                onPressed: widget.publicId.isEmpty
                    ? null
                    : () {
                        Cloud.i.follow(widget.publicId, widget.name, !following, ofUid: widget.uid);
                        setState(() {});
                      },
              ),
              const SizedBox(height: 16),
              for (final d in between) _card(context, d),
              if (between.isEmpty) const EmptyNote(Icons.sports_kabaddi_rounded, 'لا تحديات بينكما بعد.'),
            ]);
          },
        ),
      ),
    );
  }

  Widget _card(BuildContext context, Doc d) {
    final r = d['results'] as Map? ?? {};
    final mine = r[Cloud.i.uid] as Map?;
    final other = r[widget.uid] as Map?;
    String verdict() {
      if (mine == null && d['teacher'] != Cloud.i.uid) return 'بانتظار ردّك';
      if (mine == null) return 'لم تُكمل تحديك بعد';
      if (other == null) return 'أكملتَ. ننتظره';
      final a = _n(mine['r']), b = _n(other['r']);
      return a > b ? 'فزتَ' : (a == b ? 'تعادلتما' : 'فاز ${widget.name}');
    }

    final picks = duelPicks(d);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: SoftCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text(verdict(), style: TextStyle(fontWeight: FontWeight.w700, color: C.accent(context)))),
            Text(ago(d['at']), style: TextStyle(fontSize: 12, color: C.muted(context))),
          ]),
          if (mine == null && d['teacher'] != Cloud.i.uid && picks.length == 5) ...[
            const SizedBox(height: 8),
            FilledButton(
              onPressed: () async {
                await Navigator.of(context).push(MaterialPageRoute(builder: (_) => ChallengeScreen(picks: picks, duel: '${d['id']}')));
                if (mounted) setState(() => job = Cloud.i.duels());
              },
              child: const Text('العب المبارزة'),
            ),
          ],
        ]),
      ),
    );
  }
}

// ------------------------------------------------------------ quotes

/// «الاقتباسات»: verses published by readers.
class QuotesScreen extends StatefulWidget {
  final String? of;
  final String title;
  const QuotesScreen({super.key, this.of, this.title = 'الاقتباسات'});
  @override
  State<QuotesScreen> createState() => _QuotesScreenState();
}

class _QuotesScreenState extends State<QuotesScreen> {
  var _k = 0;
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(widget.title), actions: [
          IconButton(tooltip: 'تحديث', onPressed: () => setState(() => _k++), icon: const Icon(Icons.refresh_rounded)),
        ]),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: () async {
            if (!await needAccount(context, 'تنشر حتى عشرة اقتباسات في اليوم.') || !context.mounted) return;
            await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const QuotePickerScreen()));
            if (mounted) setState(() {});
          },
          icon: const Icon(Icons.add_rounded),
          label: const Text('انشر اقتباساً'),
        ),
        body: ListView(padding: pagePad(context, const EdgeInsets.fromLTRB(16, 0, 16, 100)), children: [
          if (widget.of == null)
            Text('أبيات ينشرها القرّاء، يُعجب بها الناس ويشاركونها. اضغط اسم صاحبها لترى اقتباساته.', style: TextStyle(color: C.muted(context), height: 1.6)),
          const SizedBox(height: 12),
          QuotesList(key: ValueKey(_k), of: widget.of, refresh: _k > 0),
        ]),
      );
}

class QuotesList extends StatefulWidget {
  final String? of;
  final bool refresh;
  const QuotesList({super.key, this.of, this.refresh = false});
  @override
  State<QuotesList> createState() => _QuotesListState();
}

class _QuotesListState extends State<QuotesList> {
  late final Future<List<Doc>> job = Cloud.i.quotes(of: widget.of, refresh: widget.refresh);
  @override
  Widget build(BuildContext context) => FutureBuilder<List<Doc>>(
        future: job,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) return const Padding(padding: EdgeInsets.all(30), child: Center(child: CircularProgressIndicator()));
          final list = snap.data ?? [];
          if (list.isEmpty) return const EmptyNote(Icons.format_quote_rounded, 'لا اقتباسات بعد. كن أول من ينشر بيتاً.');
          return ListenableBuilder(
            listenable: Cloud.i,
            builder: (context, _) => Column(children: [
              for (final q in list) _card(context, q, list),
            ]),
          );
        },
      );

  Widget _card(BuildContext context, Doc q, List<Doc> list) {
    final c = Cloud.i;
    final liked = c.likedQuotes.contains(q['id']);
    final mine = q['uid'] == c.uid;
    final poem = Library.byId[_n(q['poem'])];
    final line = <String>['${q['a']}', if ('${q['b']}'.isNotEmpty) '${q['b']}'];
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: SoftCard(
        onTap: poem == null ? null : () => push(context, PoemScreen(poem: poem)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Monogram(name: '${q['name'] ?? ''}', uid: '${q['uid'] ?? ''}', hue: _n(q['hue']), size: 36),
            const SizedBox(width: 8),
            Expanded(
              child: InkWell(
                onTap: () async {
                  if (!await needAccount(context) || !context.mounted) return;
                  final u = await c.findUser('${q['publicId']}');
                  if (u != null && context.mounted) push(context, UserScreen(user: u));
                },
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${q['name']}', style: TextStyle(fontWeight: FontWeight.w700, color: C.ink(context))),
                  Text(ago(q['at']), style: TextStyle(fontSize: 12, color: C.muted(context))),
                ]),
              ),
            ),
            if (mine || c.isDev)
              IconButton(
                tooltip: 'حذف',
                onPressed: () async {
                  final ok = await c.deleteQuote('${q['id']}');
                  if (ok && mounted) setState(() => list.remove(q));
                },
                icon: Icon(Icons.delete_outline_rounded, color: C.muted(context)),
              )
            else
              IconButton(
                tooltip: 'إبلاغ',
                onPressed: () async {
                  if (!await needAccount(context)) return;
                  final ok = await c.report('اقتباس', '${q['id']}', '${q['name']}: ${q['a']}', ofUid: '${q['uid']}');
                  if (context.mounted) toast(context, ok ? 'وصل بلاغك إلى المطوّر' : 'تعذّر الإرسال');
                },
                icon: Icon(Icons.flag_outlined, color: C.muted(context)),
              ),
          ]),
          VerseLines(line, size: 20),
          Row(children: [
            IconButton(
              onPressed: () async {
                if (await needAccount(context)) c.likeQuote(q);
              },
              icon: Icon(liked ? Icons.thumb_up_alt_rounded : Icons.thumb_up_alt_outlined, color: liked ? const Color(0xFFB3261E) : null),
            ),
            InkWell(
              onTap: () => likersSheet(context, q),
              borderRadius: BorderRadius.circular(8),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                child: Text(Ar.num(_n(q['likes'])), style: TextStyle(color: C.muted(context), decoration: TextDecoration.underline)),
              ),
            ),
            IconButton(
              tooltip: 'نسخ',
              onPressed: () {
                Clipboard.setData(ClipboardData(text: '${Store.i.show(line.join('\n'))}\n— ${q['poet']}'));
                toast(context, 'نُسخ البيت');
              },
              icon: const Icon(Icons.copy_rounded),
            ),
            const Spacer(),
            Text('${q['poet']}', style: TextStyle(color: C.muted(context))),
          ]),
        ]),
      ),
    );
  }
}

/// Choose a verse to publish.
class QuotePickerScreen extends StatefulWidget {
  const QuotePickerScreen({super.key});
  @override
  State<QuotePickerScreen> createState() => _QuotePickerScreenState();
}

class _QuotePickerScreenState extends State<QuotePickerScreen> {
  String q = '';
  @override
  Widget build(BuildContext context) {
    final n = Ar.norm(q);
    final liked = Library.poems.where((p) => Store.i.likes.contains(p.id));
    final found = n.length < 2
        ? [...liked, ...Library.poems.where((p) => !Store.i.likes.contains(p.id)).take(40)]
        : Library.poems.where((p) => Ar.norm(p.poet).contains(n) || p.lines.any((l) => Ar.norm(l.join(' ')).contains(n))).take(60).toList();
    return Scaffold(
      appBar: AppBar(title: const Text('اختر بيتاً لتنشره')),
      body: ListView(padding: pagePad(context, const EdgeInsets.fromLTRB(16, 8, 16, 40)), children: [
        TextField(
          decoration: const InputDecoration(hintText: 'ابحث بكلمة من البيت أو باسم الشاعر', prefixIcon: Icon(Icons.search_rounded)),
          onChanged: (v) => setState(() => q = v),
        ),
        const SizedBox(height: 6),
        Text('بقي لك اليوم ${Ar.num(Cloud.i.quotesLeft < 0 ? 0 : Cloud.i.quotesLeft)} من ١٠. اضغط البيت لتنشره.', style: TextStyle(color: C.muted(context))),
        const SizedBox(height: 10),
        for (final p in found)
          for (var i = 0; i < p.lines.length && i < (n.length < 2 ? 2 : 40); i++)
            if (!p.gone(i + 1) && (n.length < 2 || Ar.norm(p.lines[i].join(' ')).contains(n) || Ar.norm(p.poet).contains(n) && i < 2))
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: SoftCard(
                  padding: const EdgeInsets.all(12),
                  onTap: () async {
                    final err = await Cloud.i.publishQuote(p, i);
                    if (!context.mounted) return;
                    toast(context, err ?? 'نُشر اقتباسك');
                    if (err == null) Navigator.pop(context);
                  },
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

// ------------------------------------------------------------ tests by personal number

const modeNames = {TestMode.all: 'يكتب الأبيات كلها', TestMode.alternate: 'بيت ظاهر وبيت مخفي', TestMode.half: 'شطر ظاهر وشطر مخفي'};

/// What the student sees: «لديك اختبار».
class StudentTestsScreen extends StatefulWidget {
  const StudentTestsScreen({super.key});
  @override
  State<StudentTestsScreen> createState() => _StudentTestsScreenState();
}

class _StudentTestsScreenState extends State<StudentTestsScreen> {
  Future<List<Doc>> job = Cloud.i.myTests();
  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Cloud.i,
        builder: (context, _) {
          final c = Cloud.i;
          return Scaffold(
            appBar: AppBar(title: const Text('اختباراتي'), actions: [
              IconButton(tooltip: 'تحديث', onPressed: () => setState(() => job = c.myTests()), icon: const Icon(Icons.refresh_rounded)),
            ]),
            body: ListView(padding: pagePad(context, const EdgeInsets.fromLTRB(16, 0, 16, 40)), children: [
              if (!c.signedIn)
                SoftCard(
                  child: Column(children: [
                    const Text('ادخل بحسابك ليصلك اختبار معلّمك برقمك الشخصي.', textAlign: TextAlign.center),
                    const SizedBox(height: 10),
                    FilledButton(
                      onPressed: () async {
                        if (await needAccount(context) && mounted) setState(() => job = c.myTests());
                      },
                      child: Text(Cloud.signInLabel),
                    ),
                  ]),
                )
              else ...[
                SoftCard(
                  padding: const EdgeInsets.all(14),
                  child: Text('رقمك الشخصي: ${c.publicId}\nأعطه معلّمك ليرسل لك الاختبار.', style: TextStyle(fontSize: 16, height: 1.7, color: C.ink(context))),
                ),
                const SizedBox(height: 10),
                FutureBuilder<List<Doc>>(
                  future: job,
                  builder: (context, snap) {
                    if (snap.connectionState != ConnectionState.done) return const Padding(padding: EdgeInsets.all(30), child: Center(child: CircularProgressIndicator()));
                    final list = snap.data ?? [];
                    if (list.isEmpty) return const EmptyNote(Icons.assignment_outlined, 'لا اختبارات الآن. حين يرسل لك معلّمك اختباراً يظهر هنا «لديك اختبار».');
                    return Column(children: [for (final t in list) _test(context, t)]);
                  },
                ),
              ],
              const SizedBox(height: 10),
              SoftCard(
                padding: const EdgeInsets.all(14),
                child: Text(
                  'للطالب:\n'
                  '١. أعطِ معلّمك رقمك الشخصي من صفحتك.\n'
                  '٢. حين يصلك الاختبار افتحه واكتب ما حفظت في الخانات.\n'
                  '٣. اضغط «تحقّق» فتظهر نتيجتك، وتصل معلّمك مباشرة.',
                  style: TextStyle(fontSize: 15, height: 1.7, color: C.ink(context)),
                ),
              ),
            ]),
          );
        },
      );

  Widget _test(BuildContext context, Doc t) {
    final matn = Library.mutun.where((m) => m.id == t['matn']).firstOrNull;
    final from = _n(t['from']), to = _n(t['to']);
    final res = (t['results'] as Map?)?[Cloud.i.uid] as Map?;
    final mode = TestMode.values[_n(t['mode']).clamp(0, TestMode.values.length - 1).toInt()];
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: SoftCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text(res == null ? 'لديك اختبار' : 'اختبار أدّيته', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: C.accent(context)))),
            Text(ago(t['at']), style: TextStyle(fontSize: 12.5, color: C.muted(context))),
          ]),
          Text('${t['title']} · من البيت ${Ar.num(from)} إلى ${Ar.num(to)}', style: TextStyle(fontSize: 16, color: C.ink(context))),
          Text('المعلّم: ${t['teacherName']} · ${modeNames[mode]}', style: TextStyle(color: C.muted(context))),
          if (res != null) Text('نتيجتك: ${Ar.num(_n(res['r']))} كلمة صحيحة من ${Ar.num(_n(res['t']))}', style: TextStyle(color: C.ink(context), fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          if (matn == null || from < 1 || to > matn.lines.length)
            Text('حدّث التطبيق لتفتح هذا الاختبار.', style: TextStyle(color: C.muted(context)))
          else
            FilledButton.icon(
              onPressed: () async {
                await Navigator.of(context).push(MaterialPageRoute(
                    builder: (_) => WritingTestScreen(matn: matn, verses: [for (var i = from; i <= to; i++) i], mode: mode, cloudTest: '${t['id']}')));
                if (mounted) setState(() => job = Cloud.i.myTests());
              },
              icon: const Icon(Icons.edit_note_rounded),
              label: Text(res == null ? 'ابدأ الاختبار' : 'أعد الاختبار'),
            ),
        ]),
      ),
    );
  }
}

/// The teacher: results of the tests sent by personal number.
class SentTestsScreen extends StatefulWidget {
  const SentTestsScreen({super.key});
  @override
  State<SentTestsScreen> createState() => _SentTestsScreenState();
}

class _SentTestsScreenState extends State<SentTestsScreen> {
  Future<List<Doc>> job = Cloud.i.sentTests();
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('نتائج طلابي'), actions: [
          IconButton(tooltip: 'تحديث', onPressed: () => setState(() => job = Cloud.i.sentTests()), icon: const Icon(Icons.refresh_rounded)),
        ]),
        body: FutureBuilder<List<Doc>>(
          future: job,
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
            final list = snap.data ?? [];
            if (list.isEmpty) return const EmptyNote(Icons.assignment_outlined, 'لم ترسل اختباراً بالأرقام بعد.');
            return ListView(padding: pagePad(context, const EdgeInsets.fromLTRB(16, 0, 16, 40)), children: [
              for (final t in list)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: SoftCard(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('${t['title']} · من ${Ar.num(_n(t['from']))} إلى ${Ar.num(_n(t['to']))}', style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w700, color: C.ink(context))),
                      Text('${ago(t['at'])} · أُرسل إلى ${Ar.num((t['students'] as List? ?? []).length)} طالب', style: TextStyle(color: C.muted(context))),
                      const Divider(),
                      if ((t['results'] as Map? ?? {}).isEmpty) Text('لم يختبر أحد بعد.', style: TextStyle(color: C.muted(context))),
                      for (final r in (t['results'] as Map? ?? {}).values)
                        InkWell(
                          onTap: () => push(context, TestErrorsScreen(result: Map<String, dynamic>.from(r as Map), title: '${t['title']}')),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 6),
                            child: Row(children: [
                              Expanded(child: Text('${(r as Map)['name']} · ${r['publicId']}', style: TextStyle(color: C.ink(context)))),
                              Text('${Ar.num(_n(r['r']))} من ${Ar.num(_n(r['t']))}', style: TextStyle(fontWeight: FontWeight.w700, color: C.accent(context))),
                              Icon(Icons.chevron_left_rounded, size: 18, color: C.muted(context)),
                            ]),
                          ),
                        ),
                    ]),
                  ),
                ),
            ]);
          },
        ),
      );
}

// ------------------------------------------------------------ messages to the developer

/// One line of a conversation.
class _Msg {
  final bool staff;
  final String text, re, role, by;
  final int at;

  /// The stored message this bubble comes from, and (for a reply) the reply's own time inside it.
  final Doc? doc;
  final int replyAt;

  /// Red lines the developer alone reads: who deleted it, who rewrote it and what it said.
  final String delNote, edNote;
  const _Msg(this.staff, this.text, this.at, {this.re = '', this.role = 'dev', this.by = '', this.doc, this.replyAt = 0, this.delNote = '', this.edNote = ''});
}

String _whoDid(Map x) => x['r'] == 'dev' ? 'المطوّر' : x['r'] == 'me' ? 'المرسِل' : 'المشرف ${ModsScreen.nameOf('${x['u'] ?? ''}')}';

/// One conversation as bubbles, oldest first. The developer sees deleted messages too, each with its red line;
/// supervisors and the reader do not see them at all.
List<_Msg> _thread(List<Doc> msgs, [List inbox = const []]) {
  final all = Cloud.i.isDev;
  final out = <_Msg>[
    // What the developer wrote first (and his warnings).
    for (final x in inbox) _Msg(true, '${(x as Map)['text']}', _n(x['at']))
  ];
  for (final m in msgs) {
    if (m['gone'] is Map && !all) continue;
    final del = m['del'], ed = m['ed'];
    if (del is! Map || all) {
      out.add(_Msg(false, '${m['text']}', _n(m['at']),
          re: '${m['re'] ?? ''}',
          doc: m,
          delNote: del is Map ? 'حذفها ${_whoDid(del)} · ${ago(del['at'])}' : '',
          edNote: ed is Map ? (all ? 'عدّلها ${_whoDid(ed)} · ${ago(ed['at'])}\nكانت: ${ed['was']}' : 'معدَّلة') : ''));
    }
    final r = m['replies'];
    final rdel = m['rdel'] as Map? ?? const {}, red = m['red'] as Map? ?? const {};
    if (r is List && r.isNotEmpty) {
      for (final x in r) {
        final at = _n((x as Map)['at']);
        final d = rdel['$at'], e = red['$at'];
        if (d is Map && !all) continue;
        out.add(_Msg(true, '${x['text']}', at,
            re: '${x['re'] ?? ''}',
            role: '${x['r'] ?? 'dev'}',
            by: '${x['u'] ?? ''}',
            doc: m,
            replyAt: at,
            delNote: d is Map ? 'حذفها ${_whoDid(d)} · ${ago(d['at'])}' : '',
            edNote: e is Map ? (all ? 'عدّلها ${_whoDid(e)} · ${ago(e['at'])}\nكانت: ${e['was']}' : 'معدَّلة') : ''));
      }
    } else if ('${m['reply'] ?? ''}'.isNotEmpty) {
      out.add(_Msg(true, '${m['reply']}', _n(m['replyAt'])));
    }
  }
  out.sort((a, b) => a.at.compareTo(b.at));
  return out;
}

/// A conversation's messages as its own page lists them.
List<ChatItem> _chatItems(List<_Msg> t, String other) => [
      for (final m in t)
        if (m.delNote.isEmpty)
          ChatItem(
            name: m.staff ? (m.role == 'mod' ? 'المشرف' : 'المطوّر') : other,
            text: Pics.idIn(m.text) != null ? '' : m.text,
            pic: Pics.idIn(m.text) ?? '',
            at: m.at,
            forwarded: (m.doc?['tod'] as List? ?? const []).isNotEmpty && !m.staff,
          ),
    ];

String _short(String t) {
  final x = Pics.idIn(t) != null ? 'صورة' : t.replaceAll('\n', ' ').trim();
  return x.length > 90 ? '${x.substring(0, 90)}…' : x;
}

class _Bubbles extends StatefulWidget {
  final List<_Msg> items;

  /// True when the developer or a supervisor is the one looking.
  final bool dev;

  /// «ردّ» under a message: the writer answers that very message.
  final void Function(String quoted)? onReply;

  /// After a message was rewritten, deleted or passed on: the page draws itself again.
  final VoidCallback? onChanged;

  /// Which conversation this is, and what it is called: kept with what the reader saves from it.
  final String chat, title;
  const _Bubbles(this.items, {this.dev = false, this.onReply, this.onChanged, this.chat = 'dm', this.title = 'الرسائل'});
  @override
  State<_Bubbles> createState() => _BubblesState();
}

class _BubblesState extends State<_Bubbles> {
  final _keys = <int, GlobalKey>{};
  int? _lit;

  /// Tapping a quoted message goes to the message itself and lights it for a moment.
  void _jump(String quoted) {
    final i = widget.items.indexWhere((m) => _short(m.text) == quoted);
    final ctx = i < 0 ? null : _keys[i]?.currentContext;
    if (ctx == null) return;
    Scrollable.ensureVisible(ctx, duration: const Duration(milliseconds: 350), alignment: 0.3);
    setState(() => _lit = i);
    Future.delayed(const Duration(milliseconds: 1400), () {
      if (mounted) setState(() => _lit = null);
    });
  }

  /// What the one looking may do with this bubble.
  /// The reader: his own message, for five minutes. A supervisor: any message. The developer: everything.
  bool _canAct(_Msg m) {
    if (m.doc == null) return false;
    if (m.delNote.isNotEmpty) return Cloud.i.isDev;
    if (widget.dev) return true;
    return !m.staff && DateTime.now().millisecondsSinceEpoch - m.at < 5 * 60000;
  }

  Future<void> _menu(_Msg m) async {
    final k = Cloud.i;
    final deleted = m.delNote.isNotEmpty;
    final pic = Pics.idIn(m.text) != null;
    final can = _canAct(m);
    final item = ChatItem(name: m.staff ? (m.role == 'mod' ? 'المشرف' : 'المطوّر') : widget.title, text: pic ? '' : m.text, pic: Pics.idIn(m.text) ?? '', at: m.at);
    final kept = await SavedMsgs.has(widget.chat, item);
    if (!mounted) return;
    final act = await showGlassSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          if (!deleted) ListTile(leading: Icon(kept ? Icons.bookmark_remove_outlined : Icons.bookmark_add_outlined), title: Text(kept ? 'أزلها من المحفوظات' : 'احفظ'), onTap: () => Navigator.pop(c, 'save')),
          if (deleted && can) ListTile(leading: const Icon(Icons.restore_rounded), title: const Text('أرجِع الرسالة'), onTap: () => Navigator.pop(c, 'undo')),
          if (!deleted && !pic && can) ListTile(leading: const Icon(Icons.edit_outlined), title: const Text('تعديل'), onTap: () => Navigator.pop(c, 'edit')),
          if (!deleted && can) ListTile(leading: const Icon(Icons.delete_outline_rounded, color: Color(0xFFB3261E)), title: const Text('حذف', style: TextStyle(color: Color(0xFFB3261E))), onTap: () => Navigator.pop(c, 'del')),
          if (!deleted && can && widget.dev && !k.isDev && m.doc!['pv'] != true)
            ListTile(leading: const Icon(Icons.forward_to_inbox_outlined), title: const Text('حوِّلها إلى المطوّر'), onTap: () => Navigator.pop(c, 'up')),
          if (!deleted) ListTile(leading: const Icon(Icons.copy_rounded), title: const Text('نسخ'), onTap: () => Navigator.pop(c, 'copy')),
        ]),
      ),
    );
    if (act == null || !mounted) return;
    var ok = true;
    if (act == 'save') {
      await saveMessage(context, widget.chat, widget.title, item);
      return;
    }
    if (act == 'copy') {
      await Clipboard.setData(ClipboardData(text: m.text));
      if (mounted) toast(context, 'نُسخت');
      return;
    } else if (act == 'undo') {
      ok = await k.softDeleteMsg(m.doc!, replyAt: m.replyAt, undo: true);
    } else if (act == 'del') {
      ok = await k.softDeleteMsg(m.doc!, replyAt: m.replyAt);
    } else if (act == 'edit' || act == 'up') {
      final ctl = TextEditingController(text: act == 'edit' ? m.text : '');
      final t = await showDialog<String>(
        context: context,
        builder: (d) => AlertDialog(
          title: Text(act == 'edit' ? 'تعديل الرسالة' : 'حوِّلها إلى المطوّر'),
          content: TextField(controller: ctl, autofocus: true, minLines: 1, maxLines: 6, decoration: InputDecoration(hintText: act == 'edit' ? '' : 'ما تقوله للمطوّر (اختياري)')),
          actions: [
            TextButton(onPressed: () => Navigator.pop(d), child: const Text('إلغاء')),
            FilledButton(onPressed: () => Navigator.pop(d, ctl.text), child: Text(act == 'edit' ? 'احفظ' : 'حوِّل')),
          ],
        ),
      );
      if (t == null || !mounted) return;
      ok = act == 'edit' ? await k.editMsg(m.doc!, t, replyAt: m.replyAt) : await k.sendUpMsg(m.doc!, m.text, t);
    }
    if (!mounted) return;
    toast(
        context,
        !ok
            ? (widget.dev ? 'تعذّر' : 'تعذّر: يُعدَّل ويُحذف خلال خمس دقائق من الإرسال فقط')
            : act == 'del'
                ? 'حُذفت'
                : act == 'up'
                    ? 'وصلت المطوّر'
                    : act == 'undo'
                        ? 'أُرجعت'
                        : 'عُدّلت');
    widget.onChanged?.call();
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final dev = widget.dev;
    return SingleChildScrollView(
      reverse: true,
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
      child: Column(children: [
        for (var i = 0; i < widget.items.length; i++)
          () {
            final m = widget.items[i];
            final mine = m.staff == dev;
            // The reader sees who answered by his place only; the supervisor's name is the developer's to see.
            final who = !m.staff
                ? ''
                : dev
                    ? (m.role == 'mod' ? (Cloud.i.isDev ? 'المشرف ${ModsScreen.nameOf(m.by)}' : 'مشرف') : 'المطوّر')
                    : (m.role == 'mod' ? 'المشرف' : 'المطوّر');
            return Align(
              key: _keys.putIfAbsent(i, () => GlobalKey()),
              alignment: mine ? AlignmentDirectional.centerStart : AlignmentDirectional.centerEnd,
              child: Column(crossAxisAlignment: mine ? CrossAxisAlignment.start : CrossAxisAlignment.end, mainAxisSize: MainAxisSize.min, children: [
                GestureDetector(
                  onLongPress: m.doc == null && m.delNote.isEmpty ? null : () => _menu(m),
                  child: Opacity(
                    opacity: m.delNote.isNotEmpty ? 0.55 : 1,
                    child: AnimatedContainer(
                  duration: const Duration(milliseconds: 250),
                  constraints: const BoxConstraints(maxWidth: 420),
                  padding: const EdgeInsets.fromLTRB(14, 10, 14, 8),
                  decoration: BoxDecoration(
                    color: mine ? C.accent(context) : C.card(context),
                    border: _lit == i ? Border.all(color: const Color(0xFFB8860B), width: 2.4) : (mine ? null : Border.all(color: C.line(context))),
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                    if (who.isNotEmpty && (!mine || m.role == 'mod')) Text(who, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: mine ? Colors.white70 : (m.role == 'mod' ? const Color(0xFF2E8B57) : C.accent(context)))),
                    if (m.re.isNotEmpty)
                      GestureDetector(
                        onTap: () => _jump(m.re),
                        child: Container(
                          margin: const EdgeInsets.only(bottom: 6, top: 2),
                          padding: const EdgeInsets.fromLTRB(8, 4, 8, 4),
                          decoration: BoxDecoration(
                            color: (mine ? Colors.white : C.accent(context)).withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(8),
                            border: BorderDirectional(start: BorderSide(color: mine ? Colors.white : C.accent(context), width: 3)),
                          ),
                          child: Text(m.re, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, height: 1.5, color: mine ? Colors.white : C.muted(context))),
                        ),
                      ),
                    if (Pics.idIn(m.text) != null)
                      SizedBox(width: 240, child: PicView(Pics.idIn(m.text)!))
                    else
                      LinkText(m.text, style: TextStyle(fontSize: 16.5, height: 1.6, color: mine ? Colors.white : C.ink(context)), linkColor: mine ? Colors.white : null),
                    Text(ago(m.at), style: TextStyle(fontSize: 11, color: mine ? Colors.white70 : C.muted(context))),
                  ]),
                ))),
                if (m.delNote.isNotEmpty) Padding(padding: const EdgeInsets.symmetric(horizontal: 8), child: Text(m.delNote, style: const TextStyle(fontSize: 12.5, height: 1.5, fontWeight: FontWeight.w700, color: Color(0xFFB3261E)))),
                if (m.edNote.isNotEmpty)
                  Container(
                    constraints: const BoxConstraints(maxWidth: 420),
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: Text(m.edNote, style: TextStyle(fontSize: 12.5, height: 1.5, fontWeight: FontWeight.w700, color: Cloud.i.isDev ? const Color(0xFFB3261E) : C.muted(context))),
                  ),
                Row(mainAxisSize: MainAxisSize.min, children: [
                  if (widget.onReply != null && m.delNote.isEmpty)
                    InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: () => widget.onReply!(_short(m.text)),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        child: Text('ردّ', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: C.accent(context))),
                      ),
                    ),
                  if (_canAct(m))
                    InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: () => _menu(m),
                      child: Padding(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3), child: Icon(Icons.menu_rounded, size: 17, color: C.accent(context))),
                    ),
                ]),
                const SizedBox(height: 6),
              ]),
            );
          }(),
      ]),
    );
  }
}

/// The message being answered, shown over the writing line until sent or dropped.
class _ReplyingTo extends StatelessWidget {
  final String text;
  final VoidCallback onDrop;
  const _ReplyingTo(this.text, this.onDrop);
  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.fromLTRB(12, 0, 12, 0),
        padding: const EdgeInsetsDirectional.fromSTEB(10, 4, 0, 4),
        decoration: BoxDecoration(color: C.soft(context), borderRadius: BorderRadius.circular(12), border: BorderDirectional(start: BorderSide(color: C.accent(context), width: 3))),
        child: Row(children: [
          Expanded(child: Text('ردّاً على: $text', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, color: C.muted(context)))),
          IconButton(visualDensity: VisualDensity.compact, onPressed: onDrop, icon: const Icon(Icons.close_rounded, size: 18)),
        ]),
      );
}

class _ChatInput extends StatelessWidget {
  final TextEditingController ctl;
  final bool busy;
  final String hint;
  final VoidCallback onSend;

  /// A small control shown beside the send button.
  final Widget? extra;
  /// Shows the small arrow of the saved replies above the writing line.
  final bool quick;

  /// Sends a picture, when pictures are offered here.
  final VoidCallback? onPic;
  final VoidCallback? onVoice;
  const _ChatInput({required this.ctl, required this.busy, required this.hint, required this.onSend, this.extra, this.quick = false, this.onPic, this.onVoice});
  @override
  Widget build(BuildContext context) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            if (quick) QuickReplies(ctl: ctl),
            _row(context),
          ]),
        ),
      );

  Widget _row(BuildContext context) => Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            if (onPic != null)
              IconButton(tooltip: 'أرسل صورة', onPressed: busy ? null : onPic, icon: Icon(Icons.add_photo_alternate_outlined, color: C.accent(context))),
            Expanded(
              child: TextField(
                controller: ctl,
                minLines: 1,
                maxLines: 5,
                decoration: InputDecoration(
                  hintText: hint,
                  filled: true,
                  fillColor: C.card(context),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(22), borderSide: BorderSide(color: C.line(context))),
                ),
              ),
            ),
            const SizedBox(width: 8),
            if (extra != null) ...[extra!, const SizedBox(width: 4)],
            if (onVoice != null) IconButton(tooltip: 'تسجيل صوتي', onPressed: busy ? null : onVoice, icon: Icon(Icons.mic_none_rounded, color: C.accent(context))),
            IconButton.filled(onPressed: busy ? null : onSend, icon: const Icon(Icons.send_rounded)),
          ]);
}

/// «ردود جاهزة»: a small arrow above the writing line. The replies are kept on this phone,
/// and the one tapped is placed in the writing box.
class QuickReplies extends StatelessWidget {
  final TextEditingController ctl;
  const QuickReplies({super.key, required this.ctl});

  static const _key = 'quickReplies';
  static const _first = ['وعليكم السلام ورحمة الله وبركاته', 'جزاك الله خيراً', 'وصلت رسالتك، وسأنظر فيها بإذن الله.', 'تمّ بحمد الله.'];
  static Future<List<String>> _load() async => (await SharedPreferences.getInstance()).getStringList(_key) ?? [..._first];
  static Future<void> _save(List<String> l) async => (await SharedPreferences.getInstance()).setStringList(_key, l);

  @override
  Widget build(BuildContext context) => InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => _open(context),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.keyboard_arrow_up_rounded, size: 20, color: C.muted(context)),
            Text('ردود جاهزة', style: TextStyle(fontSize: 12.5, color: C.muted(context))),
          ]),
        ),
      );

  Future<void> _open(BuildContext context) async {
    var list = await _load();
    if (!context.mounted) return;
    Future<String?> ask(BuildContext c, String start) {
      final t = TextEditingController(text: start);
      return showDialog<String>(
        context: c,
        builder: (d) => AlertDialog(
          title: const Text('ردّ جاهز'),
          content: TextField(controller: t, autofocus: true, minLines: 2, maxLines: 6),
          actions: [
            TextButton(onPressed: () => Navigator.pop(d), child: const Text('إلغاء')),
            FilledButton(onPressed: () => Navigator.pop(d, t.text.trim()), child: const Text('حفظ')),
          ],
        ),
      );
    }

    showGlassSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheet) => StatefulBuilder(
        builder: (sheet, set) => SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.of(sheet).size.height * 0.7),
            child: ListView(shrinkWrap: true, padding: const EdgeInsets.fromLTRB(12, 0, 12, 16), children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                child: Text('ردود جاهزة', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: C.ink(context))),
              ),
              for (var i = 0; i < list.length; i++)
                ListTile(
                  title: Text(list[i], style: const TextStyle(height: 1.6)),
                  onTap: () {
                    ctl.text = ctl.text.trim().isEmpty ? list[i] : '${ctl.text.trim()} ${list[i]}';
                    ctl.selection = TextSelection.collapsed(offset: ctl.text.length);
                    Navigator.pop(sheet);
                  },
                  trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                    IconButton(
                      tooltip: 'عدّل',
                      icon: const Icon(Icons.edit_outlined, size: 20),
                      onPressed: () async {
                        final v = await ask(sheet, list[i]);
                        if (v == null || v.isEmpty) return;
                        list = [...list]..[i] = v;
                        await _save(list);
                        set(() {});
                      },
                    ),
                    IconButton(
                      tooltip: 'احذف',
                      icon: const Icon(Icons.delete_outline_rounded, size: 20),
                      onPressed: () async {
                        list = [...list]..removeAt(i);
                        await _save(list);
                        set(() {});
                      },
                    ),
                  ]),
                ),
              ListTile(
                leading: Icon(Icons.add_rounded, color: C.accent(context)),
                title: Text('أضف ردّاً', style: TextStyle(color: C.accent(context))),
                onTap: () async {
                  final v = await ask(sheet, '');
                  if (v == null || v.isEmpty) return;
                  list = [...list, v];
                  await _save(list);
                  set(() {});
                },
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

/// The reader's conversation with the developer.
class MessageDevScreen extends StatefulWidget {
  /// True for «راسل مطوّر التطبيق شخصياً»: what is written here reaches the developer alone.
  final bool private;
  const MessageDevScreen({super.key, this.private = false});
  @override
  State<MessageDevScreen> createState() => _MessageDevScreenState();
}

class _MessageDevScreenState extends State<MessageDevScreen> {
  final c = TextEditingController();
  List<Doc>? msgs;
  bool busy = false;
  String re = '';
  bool get pv => widget.private;

  @override
  void initState() {
    super.initState();
    _load();
    SharedPreferences.getInstance().then((p) {
      final key = pv ? 'dmDraft' : 'msgDraft', d = p.getString(key) ?? '';
      if (mounted && d.isNotEmpty && c.text.isEmpty) c.text = d;
      c.addListener(() => p.setString(key, c.text));
    });
  }

  Future<void> _load() async {
    await Cloud.i.refreshProfile();
    final m = await Cloud.i.myMessages(private: pv);
    Cloud.i.noteMsgSeen();
    if (mounted) setState(() => msgs = m);
  }

  Future<void> _send() async {
    if (!await needAccount(context, 'لتصلك الردود في حسابك.')) return;
    final maint = '${Forum.i.state['maint'] ?? ''}';
    if (maint.isNotEmpty && !Cloud.i.isDev) {
      if (mounted) toast(context, maint);
      return;
    }
    setState(() => busy = true);
    final err = await Cloud.i.sendMessage(c.text, private: pv, re: re);
    if (err == null) {
      c.clear();
      re = '';
      await _load();
    }
    if (!mounted) return;
    setState(() => busy = false);
    if (err != null) toast(context, err);
  }

  /// One picture a day unless the developer raised it. It is sent as a message of its own.
  Future<void> _sendPic() async {
    final k = Cloud.i;
    if (k.picLimit <= 0) {
      toast(context, 'إرسال الصور موقوف لك.');
      return;
    }
    setState(() => busy = true);
    final id = await Pics.pickAndUploadDm(context, k.uid);
    String? err;
    if (id != null) {
      err = await k.sendMessage(Pics.mark(id), kind: 'pic', private: pv);
      if (err == null) {
        await _load();
      } else {
        await Pics.delete(id);
      }
    }
    if (!mounted) return;
    setState(() => busy = false);
    if (err != null) toast(context, err);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Cloud.i,
        builder: (context, _) {
          final k = Cloud.i;
          final left = k.messagesLeft < 0 ? 0 : k.messagesLeft;
          final inbox = pv ? const [] : (k.grants['inbox'] as List? ?? []);
          return Scaffold(
            appBar: AppBar(
                title: InkWell(
                  onTap: () => push(context, ChatInfoScreen(title: pv ? 'المطوّر شخصياً' : 'راسلنا', chat: pv ? 'me:pv' : 'me', items: _chatItems(_thread(msgs ?? const [], inbox), k.name))),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [Flexible(child: Text(pv ? 'راسل المطوّر شخصياً' : 'راسلنا')), const SizedBox(width: 4), const Icon(Icons.info_outline_rounded, size: 18)]),
                ),
                actions: [
              IconButton(tooltip: 'تحديث', onPressed: _load, icon: const Icon(Icons.refresh_rounded)),
              if (!pv)
                PopupMenuButton<int>(
                  tooltip: 'المزيد',
                  icon: const Icon(Icons.menu_rounded),
                  onSelected: (_) => push(context, const MessageDevScreen(private: true)),
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 1, child: Row(children: [Icon(Icons.lock_person_outlined, size: 20), SizedBox(width: 10), Text('راسل مطوّر التطبيق شخصياً')])),
                  ],
                ),
            ]),
            body: Column(children: [
              // stays at the top, whatever is written or deleted below it
              RedLine(pv
                  ? 'هذه المحادثة بينك وبين مطوّر التطبيق وحده، لا يقرؤها أحد من المشرفين.'
                  : 'يقرأ هذه الرسائل المطوّر والمشرفون ويردّون عليها، فالتزم الأدب وعدم المخالفة. ولمراسلة المطوّر وحده اضغط ☰ في الأعلى.'),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Text(
                  !k.signedIn
                      ? 'ثلاث رسائل في اليوم مجاناً، وعشرون للمشتركين. يصلك الرد هنا.'
                      : k.isDev
                          ? 'أنت المطوّر. رسائل القرّاء في «خانة المطوّر».'
                          : k.plus
                              ? 'أنت مشترك: بقي لك اليوم ${Ar.num(left)} من ٢٠ رسالة.'
                              : 'المجاني ثلاث رسائل في اليوم (بقي ${Ar.num(left)})، وللمشتركين عشرون. يصلك الرد هنا.',
                  style: TextStyle(color: C.muted(context), height: 1.6),
                ),
              ),
              Expanded(
                child: !k.signedIn
                    ? const EmptyNote(Icons.forum_outlined, 'اكتب رسالتك في الأسفل. سنطلب منك الدخول بحسابك ليصلك الرد.')
                    : msgs == null
                        ? const Center(child: CircularProgressIndicator())
                        : msgs!.isEmpty && inbox.isEmpty
                            ? const EmptyNote(Icons.forum_outlined, 'لا رسائل بعد. اكتب رسالتك في الأسفل.')
                            : _Bubbles(_thread(msgs!, inbox), onReply: (q) => setState(() => re = q), onChanged: () => setState(() {}), chat: pv ? 'me:pv' : 'me', title: pv ? 'المطوّر شخصياً' : 'راسلنا'),
              ),
              if (re.isNotEmpty) _ReplyingTo(re, () => setState(() => re = '')),
              _ChatInput(ctl: c, busy: busy, hint: pv ? 'اكتب رسالتك للمطوّر' : 'اكتب رسالتك', onSend: _send, onPic: k.signedIn && !k.isDev ? _sendPic : null),
            ]),
          );
        },
      );
}

/// «فحص الاختبار»: what one student wrote in each verse he missed, beside the correct text.
class TestErrorsScreen extends StatelessWidget {
  final Map<String, dynamic> result;
  final String title;
  const TestErrorsScreen({super.key, required this.result, required this.title});
  @override
  Widget build(BuildContext context) {
    final r = _n(result['r']), t = _n(result['t']);
    final errors = [for (final e in result['errors'] as List? ?? const []) if (e is Map) e];
    return Scaffold(
      appBar: AppBar(title: Text('فحص اختبار ${result['name'] ?? ''}')),
      body: ListView(padding: pagePad(context, const EdgeInsets.fromLTRB(16, 8, 16, 40)), children: [
        SoftCard(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: C.ink(context))),
            const SizedBox(height: 4),
            Text('${Ar.num(r)} كلمة صحيحة من ${Ar.num(t)} · ${Ar.num(t == 0 ? 0 : (r * 100 / t).round())}٪ · ${ago(result['at'])}', style: TextStyle(color: C.muted(context))),
            const SizedBox(height: 8),
            WinBar(won: r, lost: t - r, tied: 0, labels: const ('صحيح', 'خطأ أو ناقص', '')),
          ]),
        ),
        const SizedBox(height: 12),
        if (result['errors'] == null)
          const EmptyNote(Icons.fact_check_outlined, 'هذا الاختبار أُرسل قبل إضافة مواضع الخطأ، فلا تفاصيل له.')
        else if (errors.isEmpty)
          const EmptyNote(Icons.verified_outlined, 'لم يخطئ في شيء.')
        else ...[
          Text('مواضع الخطأ: ${Ar.num(errors.length)} بيتاً', style: TextStyle(fontWeight: FontWeight.w700, color: C.accent(context))),
          const SizedBox(height: 8),
          for (final e in errors)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: SoftCard(
                padding: const EdgeInsets.all(14),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('البيت ${Ar.num(_n(e['v']))}', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: C.muted(context))),
                  const SizedBox(height: 4),
                  Text('كتب: ${'${e['w'] ?? ''}'.isEmpty ? '— (تركه فارغاً)' : e['w']}', style: const TextStyle(fontSize: 16, height: 1.7, color: Color(0xFFB3261E))),
                  Text('الصحيح: ${e['c'] ?? ''}', style: const TextStyle(fontSize: 16, height: 1.7, color: Color(0xFF2F6B4F))),
                ]),
              ),
            ),
        ],
      ]),
    );
  }
}

// ------------------------------------------------------------ developer lists

class _DevList extends StatefulWidget {
  final String title, empty;
  final IconData icon;
  final Future<List<Doc>> Function() load;
  final Widget Function(BuildContext, Doc, VoidCallback reload) item;
  const _DevList({required this.title, required this.empty, required this.icon, required this.load, required this.item});
  @override
  State<_DevList> createState() => _DevListState();
}

class _DevListState extends State<_DevList> {
  late Future<List<Doc>> job = widget.load();
  void reload() => setState(() => job = widget.load());
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(widget.title), actions: [IconButton(onPressed: reload, icon: const Icon(Icons.refresh_rounded))]),
        body: !Cloud.i.isDev
            ? const EmptyNote(Icons.lock_outline_rounded, 'ادخل بحساب المطوّر (www774475437@gmail.com) من «صفحتك الشخصية» لتظهر هذه القائمة.')
            : FutureBuilder<List<Doc>>(
                future: job,
                builder: (context, snap) {
                  if (snap.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
                  final list = snap.data ?? [];
                  if (list.isEmpty) return EmptyNote(widget.icon, widget.empty);
                  return ListView(padding: pagePad(context, const EdgeInsets.fromLTRB(16, 0, 16, 40)), children: [for (final x in list) widget.item(context, x, reload)]);
                },
              ),
      );
}

Future<void> _openUser(BuildContext context, String publicId) async {
  final u = await Cloud.i.findUser(publicId);
  if (u != null && context.mounted) push(context, UserScreen(user: u));
}

/// The developer: one row for each reader, newest first.
class DevMessagesScreen extends StatefulWidget {
  const DevMessagesScreen({super.key});
  @override
  State<DevMessagesScreen> createState() => _DevMessagesScreenState();
}

class _DevMessagesScreenState extends State<DevMessagesScreen> {
  List<Doc>? all;

  @override
  void initState() {
    super.initState();
    _load();
  }

  /// The correctors' supervisor sees the corrections only.
  bool get _full => Cloud.i.isDev || Cloud.i.can('رسائل');
  late String _tab = _full ? 'الكل' : 'التصحيح';
  static const _kinds = {'الاقتراحات': 'suggest', 'التصحيح': 'fix', 'الاختبارات': 'test', 'الصور': 'pic'};
  static const _tags = ['سؤال', 'شكوى', 'اقتراح', 'تصحيح', 'مهم'];
  final _q = TextEditingController();

  Future<void> _load() async {
    final m = _full ? await Cloud.i.allMessages() : await Cloud.i.fixMessages();
    // what readers wrote to the developer himself: one more read, his alone
    if (Cloud.i.isDev) m.addAll(await Cloud.i.privateMessages());
    if (_full) Cloud.i.cleanDmPics();
    if (mounted) setState(() => all = m);
  }

  @override
  Widget build(BuildContext context) {
    final by = <String, List<Doc>>{};
    for (final m in all ?? <Doc>[]) {
      by.putIfAbsent('${m['uid']}${m['pv'] == true ? ':pv' : ''}', () => []).add(m);
    }
    for (final l in by.values) {
      l.sort((a, b) => _n(b['at']).compareTo(_n(a['at'])));
    }
    final me = Cloud.i.myModKey;
    // a conversation the developer handed to a supervisor: to whom, with what word, and whether he answered
    Map? fwOf(List<Doc> c) {
      for (final m in c) {
        if (m['fw'] is Map) return m['fw'] as Map;
      }
      return null;
    }

    bool fwAnswered(List<Doc> c) {
      final f = fwOf(c);
      if (f == null) return false;
      return c.any((m) => (m['replies'] as List? ?? const []).any((r) => r is Map && r['u'] == f['to'] && _n(r['at']) >= _n(f['at'])));
    }

    bool fwMine(List<Doc> c) => fwOf(c)?['to'] == me;
    // Each list is newest first, as the server returned it. A pinned conversation stays on top.
    bool gone(List<Doc> c) => c.every((m) => m['gone'] is Map);
    int pinOf(List<Doc> c) => c.fold(0, (a, m) => _n(m['pin']) > a ? _n(m['pin']) : a);
    String tagOf(List<Doc> c) => c.map((m) => '${m['tag'] ?? ''}').firstWhere((t) => t.isNotEmpty, orElse: () => '');
    bool sentUp(List<Doc> c) => c.any((m) => (m['tod'] as List? ?? const []).isNotEmpty);
    final q = Ar.plain(_q.text.trim());
    final chats = [
      for (final c in by.values)
        if (_thread(c).isNotEmpty && (q.isEmpty || c.any((m) => Ar.plain('${m['text']} ${m['name']} ${m['publicId']} ${m['reply'] ?? ''}').contains(q)))) c
    ]..sort((a, b) {
        final p = pinOf(b).compareTo(pinOf(a));
        return p != 0 ? p : _n(b.first['at']).compareTo(_n(a.first['at']));
      });
    bool waiting(List<Doc> c) => !gone(c) && _thread(c).last.staff == false;
    // a reader left a whole day without an answer
    bool late(List<Doc> c) => waiting(c) && DateTime.now().millisecondsSinceEpoch - _thread(c).last.at > 86400000;
    final nWait = chats.where(waiting).length;
    bool inTab(List<Doc> c, String tab) =>
        tab == 'المحذوفة'
            ? gone(c)
            : !gone(c) &&
        (tab == 'الكل' ||
        (_tags.contains(tab) ? tagOf(c) == tab : false) ||
        (tab == 'حوّلها مشرف' ? sentUp(c) : false) ||
        (tab == 'ينتظر ردّي'
            ? waiting(c)
            : tab == 'شخصية'
                ? c.first['pv'] == true
                : tab == 'المحوَّلة'
                    ? (Cloud.i.isDev ? fwOf(c) != null : fwMine(c))
                    : c.any((m) => m['kind'] == _kinds[tab])));
    final shown = [for (final c in chats) if (inTab(c, _tab)) c];
    final tabs = _full
        ? ['الكل', 'ينتظر ردّي', if (Cloud.i.isDev) 'شخصية', if (Cloud.i.isDev) 'حوّلها مشرف', 'المحوَّلة', ..._kinds.keys, for (final t in _tags) if (chats.any((c) => tagOf(c) == t)) t, if (Cloud.i.isDev) 'المحذوفة']
        : ['التصحيح', 'ينتظر ردّي'];
    String last(List<Doc> c) {
      final t = _thread(c).isEmpty ? '' : _thread(c).last.text;
      return Pics.idIn(t) != null ? 'صورة' : t;
    }

    return Scaffold(
      appBar: AppBar(title: Text(_full ? 'الرسائل' : 'التصحيح'), actions: [IconButton(onPressed: _load, icon: const Icon(Icons.refresh_rounded))]),
      body: !(_full || Cloud.i.can('تصحيح'))
          ? const EmptyNote(Icons.lock_outline_rounded, 'ادخل بحساب المطوّر من «صفحتك الشخصية» لتظهر الرسائل.')
          : all == null
              ? const Center(child: CircularProgressIndicator())
              : chats.isEmpty
                  ? const EmptyNote(Icons.mark_email_unread_outlined, 'لا رسائل بعد.')
                  : ListView(padding: pagePad(context, const EdgeInsets.fromLTRB(16, 0, 16, 40)), children: [
                      TextField(
                        controller: _q,
                        onChanged: (_) => setState(() {}),
                        decoration: InputDecoration(
                          hintText: 'ابحث في الرسائل: كلمة أو اسم أو رقم',
                          prefixIcon: const Icon(Icons.search_rounded),
                          isDense: true,
                          filled: true,
                          fillColor: C.card(context),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(22), borderSide: BorderSide(color: C.line(context))),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text('${Ar.num(chats.where((c) => !gone(c)).length)} محادثة · ${Ar.num(nWait)} تنتظر ردّك', style: TextStyle(color: C.muted(context))),
                      const SizedBox(height: 8),
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(children: [
                          for (final t in tabs)
                            Padding(
                              padding: const EdgeInsetsDirectional.only(end: 8),
                              child: ChoiceChip(
                                label: Text(() {
                                  final n = chats.where((c) => inTab(c, t)).length;
                                  return t == 'الكل' || n == 0 ? t : '$t ${Ar.num(n)}';
                                }()),
                                selected: _tab == t,
                                onSelected: (_) => setState(() => _tab = t),
                              ),
                            ),
                        ]),
                      ),
                      const SizedBox(height: 10),
                      if (shown.isEmpty) Padding(padding: const EdgeInsets.only(top: 50), child: Text('لا شيء هنا.', textAlign: TextAlign.center, style: TextStyle(color: C.muted(context)))),
                      for (final c in shown)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: SoftCard(
                            padding: const EdgeInsets.all(14),
                            onTap: () async {
                              await Navigator.of(context).push(MaterialPageRoute(builder: (_) => DevChatScreen(msgs: c)));
                              _load();
                            },
                            child: Row(children: [
                              // the circle opens his page; the rest of the row opens the conversation
                              GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onTap: () => _openUser(context, '${c.first['publicId']}'),
                                child: Padding(padding: const EdgeInsets.all(4), child: Monogram(name: '${c.first['name'] ?? ''}', uid: '${c.first['uid'] ?? ''}', hue: _n(c.first['hue']), size: 46)),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                  Row(children: [
                                    if (pinOf(c) > 0) Padding(padding: const EdgeInsetsDirectional.only(end: 4), child: Icon(Icons.push_pin_rounded, size: 16, color: C.accent(context))),
                                    Expanded(child: Text('${c.first['name']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w700, color: C.ink(context)))),
                                    if (tagOf(c).isNotEmpty) Padding(padding: const EdgeInsetsDirectional.only(end: 6), child: Tag(tagOf(c))),
                                    Text(ago(c.first['at']), style: TextStyle(fontSize: 12, color: C.muted(context))),
                                  ]),
                                  Text(last(c), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: C.muted(context))),
                                  Text('رقمه: ${c.first['publicId']} · ${Ar.num(c.length)} رسالة', style: TextStyle(fontSize: 12, color: C.muted(context))),
                                  if (c.first['pv'] == true) const Text('شخصية: لك وحدك', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF1D7BD8))),
                                  if (late(c)) const Text('ينتظر منذ أكثر من يوم', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: Color(0xFFB3261E))),
                                  if (Cloud.i.isDev && sentUp(c)) const Text('حوّلها مشرف إليك', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: Color(0xFFD9541E))),
                                  if (gone(c)) Text('حذفها ${_whoDid(c.first['gone'] as Map)} · ${ago((c.first['gone'] as Map)['at'])}', style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: Color(0xFFB3261E))),
                                  if (fwOf(c) != null && (Cloud.i.isDev || fwMine(c)))
                                    Text(
                                      Cloud.i.isDev
                                          ? 'حُوّلت إلى ${fwOf(c)!['toName']} · ${fwAnswered(c) ? 'ردّ عليها' : 'لم يردّ بعد'}'
                                          : 'محوَّلة إليك${'${fwOf(c)!['note'] ?? ''}'.isEmpty ? '' : ': ${fwOf(c)!['note']}'}',
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: fwAnswered(c) ? const Color(0xFF2E8B57) : const Color(0xFFD9541E)),
                                    ),
                                ]),
                              ),
                              if (waiting(c)) ...[const SizedBox(width: 8), const Tag('ينتظر ردّك')],
                            ]),
                          ),
                        ),
                    ]),
    );
  }
}

/// The developer's conversation with one reader.
class DevChatScreen extends StatefulWidget {
  final List<Doc> msgs;

  /// The reader's account, when the developer starts the conversation from his page.
  final Doc? user;
  const DevChatScreen({super.key, required this.msgs, this.user});
  @override
  State<DevChatScreen> createState() => _DevChatScreenState();
}

class _DevChatScreenState extends State<DevChatScreen> {
  final c = TextEditingController();
  bool busy = false;
  late Doc? user = widget.user;
  late List inbox = [...((widget.user?['grants'] as Map?)?['inbox'] as List? ?? [])];
  late List<Doc> msgs = widget.msgs;
  String re = '';

  /// A conversation the reader opened with the developer himself.
  bool get pv => msgs.isNotEmpty && msgs.first['pv'] == true;
  Map? get _fw {
    for (final m in msgs) {
      if (m['fw'] is Map) return m['fw'] as Map;
    }
    return null;
  }

  /// The developer hands this conversation to one supervisor of «رسائل», with a word on what to do.
  Future<void> _forward() async {
    final k = Cloud.i;
    final list = [for (final key in k.mods.keys) if (k.permsOf(key).contains('رسائل')) key];
    if (list.isEmpty) {
      toast(context, 'لا مشرف عنده صلاحية «رسائل» بعد');
      return;
    }
    String? to;
    final note = TextEditingController(text: 'تصرّف معه');
    const ready = ['تصرّف معه', 'تحدّث معه', 'أجبه عن سؤاله', 'تحقّق من كلامه وأخبرني'];
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => StatefulBuilder(
        builder: (d, set) => AlertDialog(
          title: const Text('حوِّل المحادثة إلى مشرف'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              for (final key in list)
                RadioListTile<String>(dense: true, contentPadding: EdgeInsets.zero, value: key, groupValue: to, onChanged: (v) => set(() => to = v), title: Text(ModsScreen.nameOf(key))),
              const SizedBox(height: 6),
              Wrap(spacing: 6, runSpacing: 6, children: [for (final r in ready) ActionChip(label: Text(r), onPressed: () => set(() => note.text = r))]),
              const SizedBox(height: 8),
              TextField(controller: note, maxLength: 120, decoration: const InputDecoration(labelText: 'ما تقوله للمشرف', counterText: '')),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('إلغاء')),
            FilledButton(onPressed: to == null ? null : () => Navigator.pop(d, true), child: const Text('حوِّل')),
          ],
        ),
      ),
    );
    if (ok != true || to == null || !mounted) return;
    final done = await k.forwardChat(msgs.first, to!, ModsScreen.nameOf(to!), note.text);
    if (!mounted) return;
    setState(() {});
    toast(context, done ? 'حُوّلت إلى ${ModsScreen.nameOf(to!)}، وتظهر عنده «محوَّلة إليك»' : 'تعذّر التحويل');
  }

  bool get _pinned => msgs.any((m) => _n(m['pin']) > 0);
  bool get _gone => msgs.isNotEmpty && msgs.every((m) => m['gone'] is Map);
  String get _uidOf => '${user?['uid'] ?? (msgs.isEmpty ? '' : msgs.first['uid'])}';
  List<Doc> _notes = [];

  Future<void> _loadNotes() async {
    if (_uidOf.isEmpty || pv) return;
    final n = await Cloud.i.staffNotes(_uidOf);
    if (mounted) setState(() => _notes = n);
  }

  Future<void> _chatMenu(String v) async {
    final k = Cloud.i;
    if (v == 'pin') {
      final on = !_pinned;
      for (final m in msgs) {
        if (_n(m['pin']) > 0) await k.pinChat(m, false);
      }
      if (on) await k.pinChat(msgs.first, true);
    } else if (v == 'tag') {
      final t = await showDialog<String>(
        context: context,
        builder: (d) => SimpleDialog(title: const Text('وسم المحادثة'), children: [
          for (final t in const ['سؤال', 'شكوى', 'اقتراح', 'تصحيح', 'مهم']) SimpleDialogOption(onPressed: () => Navigator.pop(d, t), child: Text(t)),
          SimpleDialogOption(onPressed: () => Navigator.pop(d, ''), child: const Text('بلا وسم')),
        ]),
      );
      if (t == null) return;
      for (final m in msgs) {
        if ('${m['tag'] ?? ''}'.isNotEmpty) await k.tagChat(m, '');
      }
      if (t.isNotEmpty) await k.tagChat(msgs.first, t);
    } else if (v == 'note') {
      final ctl = TextEditingController();
      final t = await showDialog<String>(
        context: context,
        builder: (d) => AlertDialog(
          title: const Text('ملاحظة عن القارئ'),
          content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('يراها المطوّر والمشرفون فوق محادثته، ومعها اسم كاتبها. القارئ لا يراها.'),
            TextField(controller: ctl, autofocus: true, maxLength: 200, minLines: 1, maxLines: 4),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(d), child: const Text('إلغاء')),
            FilledButton(onPressed: () => Navigator.pop(d, ctl.text), child: const Text('احفظ')),
          ],
        ),
      );
      if (t == null || t.trim().isEmpty) return;
      await k.addStaffNote(_uidOf, t);
      await _loadNotes();
    } else if (v == 'trash' || v == 'restore') {
      await k.trashChat(msgs, undo: v == 'restore');
      if (mounted) toast(context, v == 'trash' ? 'نُقلت إلى «المحذوفة»، وتستطيع استعادتها' : 'استُعيدت');
      if (v == 'trash' && mounted) Navigator.pop(context);
    } else if (v == 'erase') {
      final yes = await showDialog<bool>(
        context: context,
        builder: (d) => AlertDialog(
          title: const Text('حذف نهائي؟'),
          content: const Text('تُمحى المحادثة كلها ولا يمكن استعادتها بعد ذلك.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('إلغاء')),
            FilledButton(style: FilledButton.styleFrom(backgroundColor: const Color(0xFFB3261E)), onPressed: () => Navigator.pop(d, true), child: const Text('احذف نهائياً')),
          ],
        ),
      );
      if (yes != true) return;
      for (final m in msgs) {
        await k.deleteMessage('${m['id']}', private: m['pv'] == true);
      }
      if (mounted) Navigator.pop(context);
    }
    if (mounted) setState(() {});
  }

  /// Whether the reader has opened his messages since the last answer (he sends it with his usual upload).
  String get _seenLine {
    final seen = _n(user?['msgSeen']);
    final t = _thread(msgs, inbox);
    if (seen <= 0 || t.isEmpty || !t.last.staff) return '';
    return seen >= t.last.at ? 'قرأ الردّ · ${ago(seen)}' : 'لم يفتح رسائله منذ آخر ردّ';
  }

  String get name => '${user?['name'] ?? (msgs.isEmpty ? 'قارئ' : msgs.first['name'])}';
  String get publicId => '${user?['publicId'] ?? (msgs.isEmpty ? '' : msgs.first['publicId'])}';

  @override
  void initState() {
    super.initState();
    final uidOf = user?['uid'];
    _loadNotes();
    if (msgs.isEmpty && uidOf != null) {
      Cloud.i.messagesOf('$uidOf').then((m) {
        if (mounted && m.isNotEmpty) setState(() => msgs = m);
      });
    }
    if (user == null && publicId.isNotEmpty) {
      Cloud.i.findUser(publicId).then((u) {
        if (mounted && u != null) {
          setState(() {
            user = u;
            inbox = [...((u['grants'] as Map?)?['inbox'] as List? ?? [])];
          });
        }
      });
    }
  }

  int? get _limit => ((user?['grants'] as Map?)?['msgLimit'] as num?)?.toInt();
  int get _shownLimit => _limit ?? (Cloud.isPlus(user ?? const {}) ? 20 : 3);
  int get _testLimit => ((user?['grants'] as Map?)?['testLimit'] as num?)?.toInt() ?? 1;
  int get _picLimit => ((user?['grants'] as Map?)?['picLimit'] as num?)?.toInt() ?? 1;

  /// Beside the send button: how many messages this reader may send each day.
  Widget _limitButton(BuildContext context) => InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () async {
          var n = _shownLimit;
          var pics = _picLimit;
          var tests = _testLimit;
          final r = await showDialog<int?>(
            context: context,
            builder: (d) => StatefulBuilder(
              builder: (d, set) => AlertDialog(
                title: const Text('رسائله كل يوم'),
                content: Column(mainAxisSize: MainAxisSize.min, children: [
                  const Text('كم رسالة يستطيع هذا القارئ أن يرسلها لك في اليوم؟'),
                  const SizedBox(height: 12),
                  Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    IconButton.outlined(onPressed: n > 0 ? () => set(() => n--) : null, icon: const Icon(Icons.remove_rounded)),
                    Padding(padding: const EdgeInsets.symmetric(horizontal: 18), child: Text(Ar.num(n), style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800))),
                    IconButton.outlined(onPressed: n < 200 ? () => set(() => n++) : null, icon: const Icon(Icons.add_rounded)),
                  ]),
                  const Divider(height: 28),
                  const Text('وكم صورة في اليوم؟'),
                  const SizedBox(height: 12),
                  Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    IconButton.outlined(onPressed: pics > 0 ? () => set(() => pics--) : null, icon: const Icon(Icons.remove_rounded)),
                    Padding(padding: const EdgeInsets.symmetric(horizontal: 18), child: Text(Ar.num(pics), style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800))),
                    IconButton.outlined(onPressed: pics < 50 ? () => set(() => pics++) : null, icon: const Icon(Icons.add_rounded)),
                  ]),
                  const Divider(height: 28),
                  const Text('وكم اختباراً بالأرقام يرسل لطلابه في اليوم؟'),
                  const SizedBox(height: 12),
                  Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    IconButton.outlined(onPressed: tests > 0 ? () => set(() => tests--) : null, icon: const Icon(Icons.remove_rounded)),
                    Padding(padding: const EdgeInsets.symmetric(horizontal: 18), child: Text(Ar.num(tests), style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800))),
                    IconButton.outlined(onPressed: tests < 100 ? () => set(() => tests++) : null, icon: const Icon(Icons.add_rounded)),
                  ]),
                ]),
                actions: [
                  TextButton(onPressed: () => Navigator.pop(d, -1), child: const Text('الافتراضي')),
                  FilledButton(onPressed: () => Navigator.pop(d, n), child: const Text('حفظ')),
                ],
              ),
            ),
          );
          if (r == null || user == null) return;
          var ok = await Cloud.i.setMsgLimit('${user!['uid']}', r < 0 ? null : r);
          if (ok && (r < 0 || pics != _picLimit)) ok = await Cloud.i.setPicLimit('${user!['uid']}', r < 0 ? null : pics);
          if (ok && (r < 0 || tests != _testLimit)) ok = await Cloud.i.setTestLimit('${user!['uid']}', r < 0 ? null : tests);
          if (!mounted) return;
          if (!ok) {
            toast(context, 'تعذّر الحفظ');
            return;
          }
          setState(() {
            final g = Map<String, dynamic>.from(user!['grants'] as Map? ?? {});
            if (r < 0) {
              g.remove('msgLimit');
              g.remove('picLimit');
              g.remove('testLimit');
            } else {
              g['msgLimit'] = r;
              g['picLimit'] = pics;
              g['testLimit'] = tests;
            }
            user!['grants'] = g;
          });
          toast(context, r < 0 ? 'رجع الحدّ إلى الافتراضي' : 'يستطيع الآن ${Ar.num(r)} رسالة و${Ar.num(pics)} صورة و${Ar.num(tests)} اختباراً كل يوم');
        },
        child: Tooltip(
          message: 'عدد رسائله كل يوم',
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
            decoration: BoxDecoration(border: Border.all(color: C.line(context)), borderRadius: BorderRadius.circular(18)),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(Icons.mark_chat_unread_outlined, size: 18, color: C.muted(context)),
              const SizedBox(width: 4),
              Text(Ar.num(_shownLimit), style: TextStyle(fontWeight: FontWeight.w800, color: C.ink(context))),
            ]),
          ),
        ),
      );

  Future<void> _sendPic() async {
    final to = '${user?['uid'] ?? (msgs.isEmpty ? '' : msgs.first['uid'])}';
    if (to.isEmpty) return;
    setState(() => busy = true);
    final id = await Pics.pickAndUploadDm(context, to);
    if (!mounted) return;
    setState(() => busy = false);
    if (id != null) await _send(Pics.mark(id));
  }

  Future<void> _sendVoice() async {
    final to = '${user?['uid'] ?? (msgs.isEmpty ? '' : msgs.first['uid'])}';
    if (to.isEmpty || busy) return;
    final id = await VoiceNotes.recordAndUpload(context, 'dm', to: to);
    if (id != null && mounted) await _send(Pics.mark(id));
  }

  Future<void> _send([String? ready]) async {
    final text = ready ?? c.text.trim();
    if (text.isEmpty) return;
    setState(() => busy = true);
    final now = DateTime.now().millisecondsSinceEpoch;
    bool ok;
    if (msgs.isNotEmpty) {
      // The reply hangs on the reader's latest message (the list is newest first).
      final last = msgs.first;
      ok = await Cloud.i.reply('${last['id']}', text, private: pv, re: ready == null ? re : '', to: name);
      if (ok) {
        last['replies'] = [
          ...(last['replies'] as List? ?? []),
          {'text': text, 'at': now, 'r': Cloud.i.isDev ? 'dev' : 'mod', if (!Cloud.i.isDev) 'u': Cloud.i.myModKey, if (ready == null && re.isNotEmpty) 're': re}
        ];
      }
    } else {
      ok = user != null && await Cloud.i.inboxSend('${user!['uid']}', text);
      if (ok) inbox.add({'text': text, 'at': now});
    }
    if (!mounted) return;
    setState(() {
      busy = false;
      if (ok && ready == null) {
        c.clear();
        re = '';
      }
    });
    if (!ok) toast(context, 'تعذّر الإرسال');
  }

  /// The reader's latest suggestion of a verse, when he has one: (poet, verses, message).
  final _existsMemo = <String, bool>{};
  (String, String, Doc)? get _suggestion {
    for (final m in msgs.take(1)) {
      if (m['kind'] != 'suggest' || (m['replies'] as List? ?? const []).isNotEmpty) continue;
      final t = '${m['text']}';
      final at = t.indexOf('\n\n');
      final poet = RegExp(r'الشاعر: (.*)').firstMatch(t)?.group(1)?.trim() ?? '';
      return (poet == 'لم يُذكر' ? '' : poet, at < 0 ? t : t.substring(at + 2).trim(), m);
    }
    return null;
  }

  /// The reader asked for more tests by numbers today, and no answer yet.
  bool get _askedTests => msgs.isNotEmpty && msgs.first['kind'] == 'test' && (msgs.first['replies'] as List? ?? const []).isEmpty;

  Widget _testBar(BuildContext context) {
    final to = '${user?['uid'] ?? msgs.first['uid']}';
    Future<void> give(int n) async {
      final ok = await Cloud.i.setTestLimit(to, n);
      if (!mounted) return;
      if (!ok) {
        toast(context, 'تعذّر المنح');
        return;
      }
      if (user != null) {
        setState(() => user!['grants'] = {...Map<String, dynamic>.from(user!['grants'] as Map? ?? {}), 'testLimit': n});
      }
      await _send('صار لك ${Ar.num(n)} اختبارات بالأرقام كل يوم. أغلق التطبيق وافتحه ليصلك ذلك.');
    }

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 4),
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
      decoration: BoxDecoration(color: C.card(context), borderRadius: BorderRadius.circular(16), border: Border.all(color: C.line(context))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('يطلب اختبارات أكثر لطلابه (له الآن ${Ar.num(_testLimit)} في اليوم)', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: C.accent(context))),
        Wrap(spacing: 4, children: [
          for (final n in const [3, 5, 10]) TextButton(onPressed: busy ? null : () => give(n), child: Text('أعطه ${Ar.num(n)} في اليوم')),
        ]),
      ]),
    );
  }

  /// The reader's latest correction of a poem, when he has one.
  Doc? get _fix {
    for (final m in msgs.take(1)) {
      if (m['kind'] == 'fix' && (m['replies'] as List? ?? const []).isEmpty) return m;
    }
    return null;
  }

  Widget _fixBar(BuildContext context) {
    final m = _fix!;
    final poem = Library.byId[_n(m['poem'])];
    final uidOf = '${m['uid']}';
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 4),
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
      decoration: BoxDecoration(color: C.card(context), borderRadius: BorderRadius.circular(16), border: Border.all(color: C.line(context))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('اقتراح تصحيح', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: C.accent(context))),
        Wrap(spacing: 4, children: [
          if (poem != null) TextButton(onPressed: () => push(context, PoemScreen(poem: poem)), child: const Text('افتح القصيدة: عدّل ووثّق')),
          TextButton(onPressed: busy ? null : () => _send('صُحّح. جزاك الله خيراً على تنبيهك.'), child: const Text('صُحّح، اشكره')),
          if (Cloud.i.isDev)
            TextButton(
              onPressed: busy
                  ? null
                  : () async {
                      final u = user ?? await Cloud.i.userByUid(uidOf);
                      if (u == null || !mounted) return;
                      final titles = [...((u['grants'] as Map?)?['titles'] as List? ?? const []).map((e) => '$e')];
                      if (titles.contains('المصحّح')) {
                        toast(context, 'يحمل شارة «المصحّح» من قبل');
                        return;
                      }
                      final ok = await Cloud.i.setTitles(uidOf, [...titles, 'المصحّح']);
                      if (!mounted) return;
                      toast(context, ok ? 'مُنح شارة «المصحّح»' : 'تعذّر المنح');
                      if (ok) await _send('مُنحتَ شارة «المصحّح» شكراً لتصحيحاتك.');
                    },
              child: const Text('امنحه شارة «المصحّح»'),
            ),
        ]),
      ]),
    );
  }

  Widget _suggestBar(BuildContext context) {
    final sg = _suggestion!;
    final first = Ar.plain(sg.$2.split('\n').first.trim());
    final exists = _existsMemo.putIfAbsent(first, () => first.length >= 8 && Library.poems.any((p) => p.lines.any((l) => Ar.plain(l.join(' ')).contains(first))));
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 4),
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
      decoration: BoxDecoration(color: C.card(context), borderRadius: BorderRadius.circular(16), border: Border.all(color: C.line(context))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(exists ? 'اقتراح بيت · يبدو أنه موجود في التطبيق' : 'اقتراح بيت', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: exists ? const Color(0xFFB3261E) : C.accent(context))),
        Wrap(spacing: 4, children: [
          TextButton(
            onPressed: busy
                ? null
                : () async {
                    final r = await acceptSuggestionDialog(context, poet: sg.$1, text: sg.$2);
                    if (r == null || !mounted) return;
                    final ok = await Cloud.i.addSuggested(poet: r.$1, text: r.$2, by: '${sg.$3['uid']}', byName: '${sg.$3['name']}');
                    if (!mounted) return;
                    if (!ok) {
                      toast(context, 'تعذّر الحفظ');
                      return;
                    }
                    await _send('قُبل اقتراحك وأُضيف إلى «الأبيات المقترحة». جزاك الله خيراً.');
                  },
            child: const Text('اقبل وانقله'),
          ),
          TextButton(onPressed: busy ? null : () => _send('نرجو أن تشكّل الأبيات، ثم تعيد إرسالها. جزاك الله خيراً.'), child: const Text('أعده للتشكيل')),
        ]),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: InkWell(
            onTap: () => push(context, ChatInfoScreen(title: name, chat: 'dm:$publicId', items: _chatItems(_thread(msgs, inbox), name))),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(mainAxisSize: MainAxisSize.min, children: [Flexible(child: Text(name, overflow: TextOverflow.ellipsis)), const SizedBox(width: 4), const Icon(Icons.info_outline_rounded, size: 17)]),
              Text('رقمه: $publicId', style: TextStyle(fontSize: 12.5, color: C.muted(context))),
            ]),
          ),
          actions: [
            if (Cloud.i.isDev && msgs.isNotEmpty && !pv) IconButton(tooltip: 'حوِّل إلى مشرف', onPressed: _forward, icon: const Icon(Icons.forward_to_inbox_outlined)),
            if (Cloud.i.isDev && (user != null || msgs.isNotEmpty))
              IconButton(
                tooltip: 'ملاحظتي الخاصة عنه',
                onPressed: () => devNoteDialog(context, '${user?['uid'] ?? msgs.first['uid']}', name),
                icon: const Icon(Icons.sticky_note_2_outlined),
              ),
            if (user != null && Cloud.i.canManage)
              IconButton(
                tooltip: 'إدارته: الحظر والصلاحيات والشارات',
                onPressed: () => push(context, UserScreen(user: user!, admin: true)),
                icon: const Icon(Icons.menu_rounded),
              ),
            IconButton(
              tooltip: 'صفحته',
              onPressed: () => user != null ? push(context, UserScreen(user: user!)) : _openUser(context, publicId),
              icon: const Icon(Icons.badge_outlined),
            ),
            if (msgs.isNotEmpty)
              PopupMenuButton<String>(
                tooltip: 'خيارات المحادثة',
                icon: const Icon(Icons.more_vert_rounded),
                onSelected: _chatMenu,
                itemBuilder: (_) => [
                  PopupMenuItem(value: 'pin', child: Text(_pinned ? 'ألغِ التثبيت' : 'ثبّتها في أعلى الرسائل')),
                  const PopupMenuItem(value: 'tag', child: Text('وسم المحادثة')),
                  const PopupMenuItem(value: 'note', child: Text('ملاحظة عن القارئ (لا يراها)')),
                  if (Cloud.i.isDev && !_gone) const PopupMenuItem(value: 'trash', child: Text('احذف المحادثة', style: TextStyle(color: Color(0xFFB3261E)))),
                  if (Cloud.i.isDev && _gone) const PopupMenuItem(value: 'restore', child: Text('استعِد المحادثة')),
                  if (Cloud.i.isDev && _gone) const PopupMenuItem(value: 'erase', child: Text('احذفها نهائياً', style: TextStyle(color: Color(0xFFB3261E)))),
                ],
              ),
          ],
        ),
        body: Column(children: [
          if (pv) const RedLine('محادثة شخصية: كتبها لك وحدك، ولا يراها أحد من المشرفين.'),
          if (!Cloud.i.isDev) const RedLine('المطوّر يرى هذه المحادثة وكل ما تكتبه فيها، وما تحذفه أو تعدّله يبقى ظاهراً عنده باسمك. والقارئ يرى ردّك باسم «المشرف» لا باسمك.'),
          if (_gone) const RedLine('هذه المحادثة في «المحذوفة». استعِدها من ⋮ في الأعلى.'),
          for (final n in _notes)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.fromLTRB(12, 0, 12, 6),
              padding: const EdgeInsetsDirectional.fromSTEB(12, 6, 4, 6),
              decoration: BoxDecoration(color: const Color(0x14B8860B), borderRadius: BorderRadius.circular(14), border: Border.all(color: const Color(0xFFB8860B))),
              child: Row(children: [
                Expanded(child: Text('${n['t']}\nكتبها ${n['by']} · ${ago(n['at'])}', style: TextStyle(fontSize: 13.5, height: 1.6, color: C.ink(context)))),
                if (Cloud.i.isDev || n['u'] == Cloud.i.myModKey)
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.close_rounded, size: 18),
                    onPressed: () async {
                      await Cloud.i.addStaffNote(_uidOf, '', remove: n);
                      _loadNotes();
                    },
                  ),
              ]),
            ),
          for (final m in msgs)
            for (final x in (Cloud.i.isDev ? (m['tod'] as List? ?? const []) : const []))
              Container(
                width: double.infinity,
                margin: const EdgeInsets.fromLTRB(12, 0, 12, 6),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(color: const Color(0x14D9541E), borderRadius: BorderRadius.circular(14), border: Border.all(color: const Color(0xFFD9541E))),
                child: Text('حوّل إليك المشرف ${ModsScreen.nameOf('${(x as Map)['u']}')} هذه الرسالة · ${ago(x['at'])}\n«${_short('${x['text']}')}»${'${x['note'] ?? ''}'.isEmpty ? '' : '\nيقول: ${x['note']}'}',
                    style: const TextStyle(fontSize: 13.5, height: 1.6, fontWeight: FontWeight.w700, color: Color(0xFFD9541E))),
              ),
          if (_fw != null && (Cloud.i.isDev || _fw!['to'] == Cloud.i.myModKey))
            Container(
              width: double.infinity,
              margin: const EdgeInsets.fromLTRB(12, 0, 12, 6),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(color: const Color(0x14D9541E), borderRadius: BorderRadius.circular(14), border: Border.all(color: const Color(0xFFD9541E))),
              child: Text(
                Cloud.i.isDev ? 'حوّلتَها إلى ${_fw!['toName']} · ${ago(_fw!['at'])}${'${_fw!['note'] ?? ''}'.isEmpty ? '' : '\nقلت له: ${_fw!['note']}'}' : 'حوّلها المطوّر إليك · ${ago(_fw!['at'])}${'${_fw!['note'] ?? ''}'.isEmpty ? '' : '\nيقول لك: ${_fw!['note']}'}',
                style: const TextStyle(fontSize: 13.5, height: 1.6, fontWeight: FontWeight.w700, color: Color(0xFFD9541E)),
              ),
            ),
          Expanded(
            child: msgs.isEmpty && inbox.isEmpty
                ? const EmptyNote(Icons.forum_outlined, 'اكتب له أول رسالة. تصله في «راسلنا».')
                : _Bubbles(_thread(msgs, inbox), dev: true, onReply: msgs.isEmpty ? null : (q) => setState(() => re = q), onChanged: () => setState(() {}), chat: 'dm:$publicId', title: name),
          ),
          if (_seenLine.isNotEmpty) Padding(padding: const EdgeInsets.only(bottom: 2), child: Text(_seenLine, style: TextStyle(fontSize: 12.5, color: C.muted(context)))),
          if (re.isNotEmpty) _ReplyingTo(re, () => setState(() => re = '')),
          if (Cloud.i.isDev && _suggestion != null) _suggestBar(context),
          if (_fix != null) _fixBar(context),
          if (Cloud.i.isDev && _askedTests) _testBar(context),
          _ChatInput(ctl: c, busy: busy, hint: 'اكتب رسالتك له', onSend: _send, quick: true, onPic: _sendPic, onVoice: VoiceNotes.canSend ? _sendVoice : null, extra: user == null ? null : _limitButton(context)),
        ]),
      );
}

/// The developer and supervisors: banned, suspended and warned readers.
class ModerationScreen extends StatefulWidget {
  const ModerationScreen({super.key});
  @override
  State<ModerationScreen> createState() => _ModerationScreenState();
}

class _ModerationScreenState extends State<ModerationScreen> {
  int tab = 0;
  late Future<List<Doc>> job = Cloud.i.flagged(0);
  void _load() => setState(() => job = Cloud.i.flagged(tab));
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('المخالفون'), actions: [IconButton(onPressed: _load, icon: const Icon(Icons.refresh_rounded))]),
        body: !Cloud.i.can('حظر')
            ? const EmptyNote(Icons.lock_outline_rounded, 'هذه القائمة للمطوّر ومشرفي الحظر.')
            : Column(children: [
                SegmentedButton<int>(
                  showSelectedIcon: false,
                  segments: const [
                    ButtonSegment(value: 0, label: Text('المحظورون')),
                    ButtonSegment(value: 1, label: Text('الموقوفون مؤقتاً')),
                    ButtonSegment(value: 2, label: Text('المنذَرون')),
                  ],
                  selected: {tab},
                  onSelectionChanged: (v) {
                    tab = v.first;
                    _load();
                  },
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                  child: Text('افتح أي اسم لترى متى ولماذا، ولتنذره أو توقفه أو تحظر حسابه أو هاتفه، أو ترفع ذلك. والمحظور يستطيع مراسلتك للمراجعة ما لم تمنعه.',
                      style: TextStyle(fontSize: 13.5, height: 1.6, color: C.muted(context))),
                ),
                Expanded(
                  child: FutureBuilder<List<Doc>>(
                    future: job,
                    builder: (context, snap) {
                      if (snap.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
                      final list = snap.data ?? [];
                      if (list.isEmpty) return const EmptyNote(Icons.verified_user_outlined, 'لا أحد في هذه القائمة.');
                      return ListView(padding: pagePad(context, const EdgeInsets.fromLTRB(16, 8, 16, 40)), children: [
                        for (final u in list)
                          _row(
                            context,
                            tab == 0 ? Icons.block_rounded : (tab == 1 ? Icons.timer_outlined : Icons.warning_amber_rounded),
                            '${u['name']} · ${u['publicId']}',
                            tab == 2
                                ? '${Ar.num(_n((u['grants'] as Map?)?['nWarn']))} إنذاراً · آخرها: ${((u['grants'] as Map?)?['warns'] as List? ?? [{}]).last['text'] ?? ''}'
                                : '${ago((u['grants'] as Map?)?['at'])} · السبب: ${(u['grants'] as Map?)?['reason'] ?? 'لم يُذكر'}',
                            () async {
                              await Navigator.of(context).push(MaterialPageRoute(builder: (_) => UserScreen(user: u)));
                              _load();
                            },
                          ),
                      ]);
                    },
                  ),
                ),
              ]),
      );
}

/// The developer adds supervisors by email or number, and opens each to choose what he may do.
class ModsScreen extends StatelessWidget {
  const ModsScreen({super.key});
  static const perms = ['حظر', 'إيقاف', 'بلاغات', 'رسائل', 'تصحيح', 'مراجعة', 'صور', 'منع من الخلفيات', 'حذف خلفية', 'توقيت', 'توقيت موثّق', 'إلقاء', 'توثيق', 'تحرير', 'تحرير المختارات', 'تحرير الشواهد', 'متون', 'إخفاء', 'تعديل الاقتباسات', 'إخفاء الاقتباسات', 'شارات', 'سجلّ المشرفين', 'القرّاء', 'أشهر الأبيات', 'علامات الأبيات', 'علامة النسبة', 'بيت اليوم', 'ترتيب الأزرار', 'معلومات الشعراء', 'غريب الألفاظ', 'تسجيل صوتي', 'مراجعة القصائد'];

  /// Every power a supervisor can be given.
  static List<String> get allPerms => [...perms, 'شواهد', for (final s in Library.shawahidScholars) 'شواهد: $s', 'كتب الشعر', 'منتدى'];

  /// What each power lets him do, in a few words.
  static const about = {
    'تحرير': 'يعدّل الأبيات ويضيف ويحذف ويرتّب، وينقل القطعة إلى شاعر آخر',
    'إخفاء': 'يخفي بيتاً أو قطعة كاملة عن القرّاء، ويفتح «المخفيات» ويعيد ما أخفاه',
    'توثيق': 'يضع العلامة الزرقاء',
    'شواهد': 'يُظهر ويخفي شواهد العلماء كلهم',
    'كتب الشعر': 'يُظهر ويخفي أشعار الدواوين',
    'حظر': 'يحظر الحسابات',
    'إيقاف': 'ينذر ويوقف مؤقتاً',
    'بلاغات': 'يقرأ البلاغات',
    'رسائل': 'يقرأ الرسائل ويرد',
    'تصحيح': 'مشرف المصحّحين: يقرأ ما اقترحه القرّاء من تصحيح ويرد عليهم',
    'مراجعة': 'يحذف الاقتباسات المخالفة',
    'صور': 'مشرف الصور: يقبل خلفيات القرّاء أو يرفضها',
    'منع من الخلفيات': 'يمنع قارئاً من إضافة الخلفيات، ويرفع المنع',
    'حذف خلفية': 'يحذف خلفية أي قارئ من صفحته',
    'توقيت': 'يوقّت أشطر القصائد، ولا يظهر توقيته حتى تعتمده',
    'توقيت موثّق': 'يوقّت الأشطر ويظهر توقيته فوراً، ويعتمد توقيت غيره',
    'إلقاء': 'يراجع إلقاءات القرّاء المرسلة: يقبلها أو يردّها',
    'منتدى': 'يدير المنتدى',
    'متون': 'يحرّر المنظومات والمتون: يعدّل أبياتها ويشكّلها ويضيف ويرتّب',
    'تحرير المختارات': 'يعدّل أبيات مختارات الكتاب وحدها (نصّها وتشكيلها واسم شاعرها)',
    'تحرير الشواهد': 'يعدّل أبيات شواهد العلماء والدواوين وحدها',
    'تعديل الاقتباسات': 'يصحّح نص اقتباس قارئ في «قوافي»',
    'إخفاء الاقتباسات': 'يخفي اقتباساً من «قوافي» بلا حذف، ويعيده',
    'شارات': 'يمنح القرّاء الشارات وينزعها',
    'سجلّ المشرفين': 'يرى ما صنعه المشرفون كلهم',
    'القرّاء': 'يُظهر تسجيلات القرّاء ويخفيها',
    'أشهر الأبيات': 'يضع علامة «أشهر أبياته» على بيت الشاعر وينزعها',
    'علامات الأبيات': 'يضيف العلامات الحمراء («حرف ناقص»، «بلا تشكيل»…) ويعدّلها ويحذفها',
    'علامة النسبة': 'يغيّر علامة النسبة («ثابت النسبة»، «يُنسب»…) أو يحذفها',
    'مراجعة القصائد': 'يرى في أعلى صفحة الشاعر قوائم «غير مراجَع» و«موثوق» و«مشكوك فيه» و«المخفي»، وينقل القصيدة بينها',
    'تسجيل صوتي': 'يرسل تسجيلاً صوتياً في المحادثات والمنتدى ورسائل المشرفين',
    'غريب الألفاظ': 'يكتب تحت البيت معاني كلماته الغريبة، وكيف يُنطق على الوزن',
    'معلومات الشعراء': 'يصحّح اسم الشاعر وعصره وتاريخ وفاته ونبذته، فيتغيّر ذلك في كل مكان',
    'ترتيب الأزرار': 'يرتّب أزرار «تصفّح» ويخفيها ويغيّر أحجامها، ويُظهر «خريطة الشعر» ويخفيها',
    'بيت اليوم': 'يرى زرَّي «غيّر بيت اليوم» و«الأيام القادمة» تحت بيت الذهب، ويُبعد ما لا يناسب',
  };

  static String nameOf(String key) => key.contains('@') ? key : '${Cloud.i.modNames[key] ?? 'مشرف من صفحته'}';

  /// One line about a supervisor's state: stopped, ended, until when, his templates, his limit.
  static String stateOf(String key) {
    final c = Cloud.i;
    final parts = <String>[];
    if (c.modsStopped) parts.add('موقوف مع الجميع');
    final e = c.expiryOf(key);
    if (e != null) parts.add(c.expired(key) ? 'انتهت مدته' : 'حتى ${_date(e)}');
    final t = c.templatesOf(key);
    if (t.isNotEmpty) parts.add('القوالب: ${t.join('، ')}');
    final own = (c.mods[key] as List? ?? []).length;
    if (own > 0) parts.add('${Ar.num(own)} صلاحيات خاصة');
    final l = c.limitOf(key);
    if (l != null) parts.add('حدّه ${Ar.num(l)} في اليوم');
    if (c.reviewOf(key)) parts.add('تحريره ينتظر موافقتك');
    return parts.isEmpty ? 'لا صلاحيات بعد' : parts.join(' · ');
  }

  static String _date(int ms) {
    final d = DateTime.fromMillisecondsSinceEpoch(ms);
    return '${Ar.num(d.day)}/${Ar.num(d.month)}/${Ar.num(d.year)}';
  }

  Future<void> _add(BuildContext context) async {
    final t = TextEditingController();
    final v = await showDialog<String>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('بريد المشرف أو رقمه الشخصي'),
        content: TextField(controller: t, keyboardType: TextInputType.emailAddress, textDirection: TextDirection.ltr, decoration: const InputDecoration(hintText: 'name@gmail.com أو 1234567')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(d, t.text.trim()), child: const Text('أضف')),
        ],
      ),
    );
    if (v == null || v.isEmpty || !context.mounted) return;
    if (v.contains('@')) {
      Cloud.i.setMod(v, const []);
      push(context, ModPermsScreen(uid: v.toLowerCase(), name: v));
    } else if (RegExp(r'^[0-9]{7}$').hasMatch(v)) {
      final u = await Cloud.i.findUser(v);
      if (!context.mounted) return;
      if (u == null) {
        toast(context, 'لا حساب بهذا الرقم.');
      } else {
        Cloud.i.setMod('${u['uid']}', const [], name: '${u['name'] ?? ''}');
        push(context, ModPermsScreen(uid: '${u['uid']}', name: '${u['name'] ?? ''}'));
      }
    } else {
      toast(context, 'اكتب بريداً أو رقماً من سبعة أرقام.');
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Cloud.i,
        builder: (context, _) {
          final mods = Cloud.i.mods;
          return Scaffold(
            appBar: AppBar(title: const Text('المشرفون')),
            floatingActionButton: FloatingActionButton.extended(onPressed: () => _add(context), icon: const Icon(Icons.person_add_alt_rounded), label: const Text('أضف مشرفاً')),
            body: ListView(padding: pagePad(context, const EdgeInsets.fromLTRB(16, 0, 16, 100)), children: [
              const ModsStopCard(),
              const SizedBox(height: 10),
              Row(children: [
                Expanded(child: _quick(context, Icons.dashboard_customize_outlined, 'قوالب الصلاحيات', () => push(context, const ModTemplatesScreen()))),
                const SizedBox(width: 8),
                Expanded(child: _quick(context, Icons.history_rounded, 'سجلّ المشرفين', () => push(context, const ModLogScreen()))),
                const SizedBox(width: 8),
                Expanded(child: _quick(context, Icons.groups_2_outlined, 'رسائلهم', () => push(context, const ModChatScreen()))),
              ]),
              const SizedBox(height: 12),
              Text('اضغط على أي مشرف لتختار له قالباً أو صلاحيات، ومدته، وحدّه اليومي، وترى سجلّه وحده.', style: TextStyle(color: C.muted(context), height: 1.6)),
              const SizedBox(height: 10),
              if (mods.isEmpty) const EmptyNote(Icons.admin_panel_settings_outlined, 'لا مشرفين بعد.'),
              for (final key in mods.keys)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: SoftCard(
                    padding: const EdgeInsets.all(12),
                    onTap: () => push(context, ModPermsScreen(uid: key, name: nameOf(key))),
                    child: Row(children: [
                      Icon(Icons.shield_outlined, color: Cloud.i.permsOf(key).isEmpty ? const Color(0xFFB3261E) : C.accent(context)),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(nameOf(key), textDirection: key.contains('@') ? TextDirection.ltr : null, style: TextStyle(fontWeight: FontWeight.w700, color: C.ink(context))),
                          Text(stateOf(key), style: TextStyle(fontSize: 13, height: 1.5, color: C.muted(context))),
                        ]),
                      ),
                      IconButton(tooltip: 'سجلّه', onPressed: () => push(context, ModLogScreen(who: key, whoName: nameOf(key))), icon: const Icon(Icons.history_rounded)),
                      Icon(Icons.chevron_left_rounded, color: C.muted(context)),
                    ]),
                  ),
                ),
            ]),
          );
        },
      );

  static Widget _quick(BuildContext context, IconData icon, String t, VoidCallback onTap) => SoftCard(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
        onTap: onTap,
        child: Column(children: [
          Icon(icon, color: C.accent(context)),
          const SizedBox(height: 4),
          Text(t, textAlign: TextAlign.center, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: C.ink(context))),
        ]),
      );
}

/// The red emergency switch: every supervisor stops at once, and comes back at once.
class ModsStopCard extends StatelessWidget {
  const ModsStopCard({super.key});
  static const red = Color(0xFFB3261E);
  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Cloud.i,
        builder: (context, _) {
          final on = Cloud.i.modsStopped;
          return Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: red.withValues(alpha: on ? 0.16 : 0.07), borderRadius: BorderRadius.circular(16), border: Border.all(color: red.withValues(alpha: 0.5))),
            child: Row(children: [
              const Icon(Icons.emergency_outlined, color: red, size: 30),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(on ? 'المشرفون جميعاً موقوفون الآن' : 'زر الطوارئ', style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w700, color: red)),
                  Text(on ? 'لا يستطيع أحد منهم شيئاً حتى تعيدهم.' : 'يوقف صلاحيات المشرفين كلهم في لحظة، لو سُرق حساب أو بدأ تخريب.', style: TextStyle(fontSize: 13, height: 1.5, color: C.muted(context))),
                ]),
              ),
              FilledButton(
                style: FilledButton.styleFrom(backgroundColor: on ? bookGreen : red),
                onPressed: () async {
                  if (!on) {
                    final yes = await showDialog<bool>(
                      context: context,
                      builder: (d) => AlertDialog(
                        title: const Text('إيقاف كل المشرفين'),
                        content: const Text('تتوقف صلاحياتهم كلها الآن، وتبقى أسماؤهم وقوالبهم كما هي لتعيدهم بضغطة. أتوقفهم؟'),
                        actions: [
                          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('لا')),
                          FilledButton(style: FilledButton.styleFrom(backgroundColor: red), onPressed: () => Navigator.pop(d, true), child: const Text('أوقفهم')),
                        ],
                      ),
                    );
                    if (yes != true) return;
                  }
                  Cloud.i.setModx('stop', on ? null : true);
                  if (context.mounted) toast(context, on ? 'عاد المشرفون إلى صلاحياتهم.' : 'أُوقف المشرفون جميعاً.');
                },
                child: Text(on ? 'أعِدهم' : 'أوقف الجميع'),
              ),
            ]),
          );
        },
      );
}

/// Named sets of powers («مشرف متون»، «مشرف منتدى»…): edit one and every supervisor holding it follows.
class ModTemplatesScreen extends StatelessWidget {
  const ModTemplatesScreen({super.key});

  static Future<String?> _name(BuildContext context, {String initial = ''}) {
    final t = TextEditingController(text: initial);
    return showDialog<String>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('اسم القالب'),
        content: TextField(controller: t, autofocus: true, decoration: const InputDecoration(hintText: 'مشرف المتون')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(d, t.text.trim()), child: const Text('حفظ')),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Cloud.i,
        builder: (context, _) {
          final t = Cloud.i.templates;
          return Scaffold(
            appBar: AppBar(title: const Text('قوالب الصلاحيات')),
            floatingActionButton: FloatingActionButton.extended(
              onPressed: () async {
                final n = await _name(context);
                if (n == null || n.isEmpty || !context.mounted) return;
                Cloud.i.setModxOf('tpl', n, t[n] ?? <String>[]);
                push(context, ModTemplateScreen(name: n));
              },
              icon: const Icon(Icons.add_rounded),
              label: const Text('قالب جديد'),
            ),
            body: ListView(padding: pagePad(context, const EdgeInsets.fromLTRB(16, 0, 16, 100)), children: [
              Text('القالب مجموعة صلاحيات باسم. أعطه لأي مشرف من صفحته، ومعه صلاحيات أخرى إن شئت. وإذا عدّلت القالب تغيّر عند كل من يحمله.',
                  style: TextStyle(color: C.muted(context), height: 1.6)),
              const SizedBox(height: 10),
              if (t.isEmpty) const EmptyNote(Icons.dashboard_customize_outlined, 'لا قوالب بعد.'),
              for (final e in t.entries)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: SoftCard(
                    padding: const EdgeInsets.all(12),
                    onTap: () => push(context, ModTemplateScreen(name: e.key)),
                    child: Row(children: [
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(e.key, style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w700, color: C.ink(context))),
                          Text(e.value.isEmpty ? 'لا صلاحيات فيه بعد' : e.value.join('، '), style: TextStyle(fontSize: 13, height: 1.5, color: C.muted(context))),
                          Text('يحمله ${Ar.num(Cloud.i.mods.keys.where((k) => Cloud.i.templatesOf(k).contains(e.key)).length)}', style: TextStyle(fontSize: 12.5, color: C.accent(context))),
                        ]),
                      ),
                      Icon(Icons.chevron_left_rounded, color: C.muted(context)),
                    ]),
                  ),
                ),
            ]),
          );
        },
      );
}

class ModTemplateScreen extends StatelessWidget {
  final String name;
  const ModTemplateScreen({super.key, required this.name});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Cloud.i,
        builder: (context, _) {
          final mine = Cloud.i.templates[name] ?? const <String>[];
          return Scaffold(
            appBar: AppBar(title: Text('قالب «$name»'), actions: [
              IconButton(
                tooltip: 'غيّر الاسم',
                onPressed: () async {
                  final n = await ModTemplatesScreen._name(context, initial: name);
                  if (n == null || n.isEmpty || n == name || !context.mounted) return;
                  final c = Cloud.i;
                  c.setModxOf('tpl', n, mine);
                  for (final k in c.mods.keys) {
                    final t = c.templatesOf(k);
                    if (t.contains(name)) c.setModxOf('mt', k, [for (final x in t) x == name ? n : x]);
                  }
                  c.setModxOf('tpl', name, null);
                  Navigator.pop(context);
                },
                icon: const Icon(Icons.drive_file_rename_outline_rounded),
              ),
              IconButton(
                tooltip: 'احذف القالب',
                onPressed: () {
                  final c = Cloud.i;
                  for (final k in c.mods.keys) {
                    final t = c.templatesOf(k);
                    if (t.contains(name)) c.setModxOf('mt', k, t..remove(name));
                  }
                  c.setModxOf('tpl', name, null);
                  Navigator.pop(context);
                  toast(context, 'حُذف القالب، ونُزع ممن كان يحمله.');
                },
                icon: const Icon(Icons.delete_outline_rounded),
              ),
            ]),
            body: ListView(padding: pagePad(context, const EdgeInsets.fromLTRB(16, 0, 16, 40)), children: [
              for (final p in ModsScreen.allPerms)
                SwitchListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                  title: Text(p),
                  subtitle: ModsScreen.about[p] == null ? null : Text(ModsScreen.about[p]!),
                  value: mine.contains(p),
                  onChanged: (on) => Cloud.i.setModxOf('tpl', name, on ? [...mine, p] : [for (final x in mine) if (x != p) x]),
                ),
            ]),
          );
        },
      );
}

/// One supervisor, all in one page: templates and powers, how long, his daily limit,
/// whether his edits wait for you, your note about him, and his own log.
class ModPermsScreen extends StatelessWidget {
  final String uid, name;
  const ModPermsScreen({super.key, required this.uid, required this.name});

  Widget _head(BuildContext context, String t) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 18, 4, 6),
        child: Text(t, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: C.accent(context))),
      );

  Future<void> _pick<T>(BuildContext context, String title, List<(String, T?)> options, void Function(T?) done) async {
    final r = await showModalBottomSheet<(String, T?)>(
      context: context,
      builder: (c) => SafeArea(
        child: ListView(shrinkWrap: true, children: [
          Padding(padding: const EdgeInsets.all(16), child: Text(title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700))),
          for (final o in options) ListTile(title: Text(o.$1), onTap: () => Navigator.pop(c, o)),
        ]),
      ),
    );
    if (r != null) done(r.$2);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Cloud.i,
        builder: (context, _) {
          final c = Cloud.i;
          final key = uid.contains('@') ? uid.toLowerCase() : uid;
          final mine = [for (final x in (c.mods[key] as List? ?? const [])) '$x'];
          final isMod = c.mods.containsKey(key);
          final tpls = c.templates;
          final held = c.templatesOf(key);
          final fromTpl = {for (final n in held) ...?tpls[n]};
          final exp = c.expiryOf(key);
          final lim = c.limitOf(key);
          final now = DateTime.now().millisecondsSinceEpoch;
          void ensure() {
            if (!isMod) c.setMod(key, const [], name: name);
          }

          return Scaffold(
            appBar: AppBar(title: const Text('المشرف')),
            body: ListView(padding: pagePad(context, const EdgeInsets.fromLTRB(16, 0, 16, 40)), children: [
              Text(name, textDirection: name.contains('@') ? TextDirection.ltr : null, style: TextStyle(fontSize: 21, fontWeight: FontWeight.w700, color: C.ink(context))),
              const SizedBox(height: 4),
              Text(isMod ? ModsScreen.stateOf(key) : 'ليس مشرفاً بعد. اختر قالباً أو صلاحية ليصير مشرفاً.', style: TextStyle(color: C.muted(context), height: 1.6)),
              const SizedBox(height: 10),
              Wrap(spacing: 8, runSpacing: 8, children: [
                FilledButton.tonalIcon(onPressed: () => push(context, ModLogScreen(who: key, whoName: name)), icon: const Icon(Icons.history_rounded), label: const Text('كل ما صنعه')),
                if (!key.contains('@')) OutlinedButton.icon(onPressed: () => push(context, MemberScreen(uid: key, name: name)), icon: const Icon(Icons.person_outline_rounded), label: const Text('صفحته')),
              ]),
              _head(context, 'القوالب'),
              Wrap(spacing: 6, runSpacing: 4, children: [
                for (final n in tpls.keys)
                  FilterChip(
                    label: Text(n),
                    selected: held.contains(n),
                    onSelected: (on) {
                      ensure();
                      c.setModxOf('mt', key, on ? [...held, n] : [for (final x in held) if (x != n) x]);
                    },
                  ),
                ActionChip(avatar: const Icon(Icons.edit_outlined, size: 18), label: const Text('القوالب وتعديلها'), onPressed: () => push(context, const ModTemplatesScreen())),
              ]),
              _head(context, 'المدة والحدّ'),
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                leading: const Icon(Icons.timer_outlined),
                title: const Text('مدة الإشراف'),
                subtitle: Text(exp == null ? 'دائم حتى تنزعه' : (exp < now ? 'انتهت، ولا يستطيع شيئاً' : 'تنتهي وحدها في ${ModsScreen._date(exp)}')),
                onTap: () => _pick<int>(context, 'مدة الإشراف', [
                  ('دائم', null),
                  ('أسبوع', now + 7 * 86400000),
                  ('شهر', now + 30 * 86400000),
                  ('ثلاثة أشهر', now + 90 * 86400000),
                  ('سنة', now + 365 * 86400000),
                ], (v) {
                  ensure();
                  c.setModxOf('exp', key, v);
                }),
              ),
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                leading: const Icon(Icons.speed_rounded),
                title: const Text('الحدّ اليومي للحظر والإيقاف والحذف'),
                subtitle: Text(lim == null ? 'بلا حدّ' : '${Ar.num(lim)} في اليوم، وما زاد يمتنع حتى الغد'),
                onTap: () => _pick<int>(context, 'الحدّ اليومي', [('بلا حدّ', null), for (final n in const [3, 5, 10, 20, 50]) ('${Ar.num(n)} في اليوم', n)], (v) => c.setModxOf('lim', key, v)),
              ),
              SwitchListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                secondary: const Icon(Icons.hourglass_top_rounded),
                title: const Text('تحريره ينتظر موافقتك'),
                subtitle: const Text('لا يظهر ما يعدّله في الأبيات حتى توافق عليه من «سجلّ المشرفين» (تبويب «بانتظارك»). جرّبه مدة ثم أطلق يده.'),
                value: c.reviewOf(key),
                onChanged: (on) {
                  final l = [for (final x in c.modx['rev'] as List? ?? []) '$x'];
                  on ? l.add(key) : l.remove(key);
                  c.setModx('rev', l.toSet().toList());
                },
              ),
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                leading: const Icon(Icons.sticky_note_2_outlined),
                title: const Text('ملاحظتك عنه (لا يراها غيرك)'),
                subtitle: Text('${(c.modx['note'] as Map?)?[key] ?? 'لا ملاحظة'}'),
                onTap: () async {
                  final t = TextEditingController(text: '${(c.modx['note'] as Map?)?[key] ?? ''}');
                  final v = await showDialog<String>(
                    context: context,
                    builder: (d) => AlertDialog(
                      title: const Text('ملاحظة عن المشرف'),
                      content: TextField(controller: t, minLines: 2, maxLines: 6),
                      actions: [
                        TextButton(onPressed: () => Navigator.pop(d), child: const Text('إلغاء')),
                        FilledButton(onPressed: () => Navigator.pop(d, t.text.trim()), child: const Text('حفظ')),
                      ],
                    ),
                  );
                  if (v != null) c.setModxOf('note', key, v.isEmpty ? null : v);
                },
              ),
              _head(context, 'صلاحيات زيادة على القوالب'),
              for (final p in ModsScreen.allPerms)
                SwitchListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                  title: Text(p),
                  subtitle: Text([if (fromTpl.contains(p)) 'من القالب', if (ModsScreen.about[p] != null) ModsScreen.about[p]!].join(' — ')),
                  value: mine.contains(p) || fromTpl.contains(p),
                  onChanged: fromTpl.contains(p) && !mine.contains(p)
                      ? null
                      : (on) {
                          final l = [...mine];
                          on ? l.add(p) : l.remove(p);
                          c.setMod(key, l, name: name);
                        },
                ),
              if (isMod) ...[
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(foregroundColor: const Color(0xFFB3261E)),
                  onPressed: () {
                    c.setMod(key, null);
                    for (final part in const ['mt', 'exp', 'lim', 'note']) {
                      c.setModxOf(part, key, null);
                    }
                    toast(context, 'أُزيل من المشرفين');
                    Navigator.pop(context);
                  },
                  icon: const Icon(Icons.person_remove_outlined),
                  label: const Text('أزله من المشرفين'),
                ),
              ],
            ]),
          );
        },
      );
}

/// «سجلّ المشرفين»: tabs by kind (تعديل، إخفاء، حذف، حظر…), a search, each supervisor's own page,
/// before and after for each edit, and «إرجاع» for the developer. [who] shows one supervisor only;
/// [mine] is a supervisor's own page «سجلّي».
class ModLogScreen extends StatefulWidget {
  final String? who, whoName;
  final bool mine;
  const ModLogScreen({super.key, this.who, this.whoName, this.mine = false});
  @override
  State<ModLogScreen> createState() => _ModLogScreenState();
}

class _ModLogScreenState extends State<ModLogScreen> {
  late Future<List<Doc>> job = _fetch();
  String who = '', tab = 'الكل', q = '';
  static const red = Color(0xFFB3261E);
  static const tabs = ['الكل', 'بانتظارك', 'تعديل', 'إخفاء', 'حذف', 'حظر', 'شارات', 'المُرجَع', 'أخرى'];

  Future<List<Doc>> _fetch() => widget.mine ? Cloud.i.myModLog() : Cloud.i.modLog();

  bool _isWho(Doc x, String key) => key.contains('@') ? '${x['email'] ?? ''}'.toLowerCase() == key.toLowerCase() : '${x['uid']}' == key;

  /// The page of what a line of the log is about: the poem, the scholar's piece, the poem for
  /// memorizing, or the reader — so a tap opens what the supervisor changed.
  static Widget? target(String key) {
    final k = key.split(':');
    if (k.length < 2) return null;
    switch (k[0]) {
      case 'p':
        final p = Library.byId[int.tryParse(k[1]) ?? -1];
        return p == null ? null : PoemScreen(poem: p);
      case 's':
        final x = Library.shahidOf(key.substring(2));
        return x == null ? null : ShahidPieceScreen(piece: x);
      case 'm':
        final id = key.substring(2);
        for (final m in Library.mutun) {
          if (m.id == id) return MatnScreen(matn: m);
        }
        return null;
      case 'q':
        return k.length > 2 && k[2].isNotEmpty ? MemberScreen(uid: k[2], name: '') : null;
      case 'u':
        return MemberScreen(uid: k[1], name: '');
      case 'msg':
      case 'pm':
        return _ThreadLoader(id: k[1], private: k[0] == 'pm');
      case 'r':
        return const DevReportsScreen();
    }
    return null;
  }

  static Object? _json(Object? t) {
    try {
      return t == null ? null : jsonDecode('$t');
    } catch (_) {
      return null;
    }
  }

  String _name(Doc x) => '${x['name'] ?? ''}'.isEmpty ? '${x['email'] ?? x['uid']}' : '${x['name']}';

  Widget _verses(BuildContext context, String title, Object? v, Color color) {
    List<List<String>> lines = [];
    String poet = '';
    if (v is Map) {
      lines = Store.linesOf(v['lines']) ?? [];
      poet = '${v['poet'] ?? ''}';
    } else if (v is List) {
      return Text('$title: ${v.join('، ')}', style: TextStyle(color: color));
    }
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(12), border: Border.all(color: color.withValues(alpha: 0.4))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title, style: TextStyle(fontWeight: FontWeight.w700, color: color)),
        if (v == null) Text('النص الأصلي كما في الكتاب', style: TextStyle(color: C.muted(context))),
        if (poet.isNotEmpty) Text('الشاعر: $poet', style: TextStyle(color: C.ink(context))),
        for (var i = 0; i < lines.length; i++) Padding(padding: const EdgeInsets.only(top: 4), child: Text('${Ar.num(i + 1)}. ${lines[i].join('   …   ')}', style: TextStyle(fontFamily: verseFont, fontSize: 16.5, height: 1.6, color: C.ink(context)))),
      ]),
    );
  }

  static String _tagsText(Object? t) => t is List && t.isNotEmpty ? t.join('، ') : 'بلا علامة';

  /// In a few words, what a line of the log changed (shown under it in the list).
  static String summary(Doc x) {
    final b = _json(x['b']), a = _json(x['a']);
    if (a is Map && a['r'] is Map) {
      final r = a['r'] as Map;
      return ['${r['verdict']}'.isEmpty ? 'ملاحظة' : 'الحكم: ${r['verdict']}', if ('${r['note']}'.isNotEmpty) 'ملاحظته: ${r['note']}'].join(' · ');
    }
    if (b is Map && b['ch'] is List) return 'غيّر ${Ar.num((b['ch'] as List).length)} بيتاً';
    if ((b is Map && b.containsKey('tags')) || (a is Map && a.containsKey('tags'))) {
      return 'العلامات: ${_tagsText(b is Map ? b['tags'] : null)} ← ${_tagsText(a is Map ? a['tags'] : null)}';
    }
    if (b is Map && b.containsKey('state')) return 'كان ${_state(b['state'])}';
    if (b is Map || a is Map) {
      final bl = b is Map ? (Store.linesOf(b['lines']) ?? const <List<String>>[]) : const <List<String>>[];
      final al = a is Map ? (Store.linesOf(a['lines']) ?? const <List<String>>[]) : const <List<String>>[];
      final bp = b is Map ? '${b['poet'] ?? ''}' : '', ap = a is Map ? '${a['poet'] ?? ''}' : '';
      final parts = <String>[];
      if (ap.isNotEmpty && ap != bp && !ap.startsWith('{')) parts.add(bp.isEmpty ? 'نسبه إلى $ap' : 'نقله من $bp إلى $ap');
      if (b != null && al.isNotEmpty) {
        final ch = Cloud.changedVerses(bl, al);
        if (ch.isNotEmpty) parts.add('غيّر ${Ar.num(ch.length)} بيتاً');
      }
      return parts.join(' · ');
    }
    if (b is String && a is String) return 'عدّل نصّ الرسالة';
    return '';
  }

  static String _state(Object? s) => s is num ? (s > 0 ? 'ظاهراً' : (s < 0 ? 'مخفياً' : 'في المسودة')) : 'في المسودة';

  /// What changed, in detail: verse by verse before and after, a move from one poet to another,
  /// the marks, a message's words, or how a report was settled.
  List<Widget> _changes(BuildContext context, Doc x, Object? b, Object? a) {
    Widget box(String title, List<Widget> kids, Color color) => Container(
          width: double.infinity,
          margin: const EdgeInsets.only(top: 10),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: color.withValues(alpha: 0.07), borderRadius: BorderRadius.circular(14), border: Border.all(color: color.withValues(alpha: 0.35))),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: TextStyle(fontWeight: FontWeight.w700, color: color)),
            const SizedBox(height: 4),
            ...kids,
          ]),
        );
    Widget line(String label, String text, Color color, {bool verse = false, bool strike = false}) => Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text.rich(TextSpan(children: [
            TextSpan(text: '$label: ', style: TextStyle(fontWeight: FontWeight.w700, color: color)),
            TextSpan(text: text.isEmpty ? '—' : text, style: TextStyle(fontFamily: verse ? verseFont : null, fontSize: verse ? 16.5 : 15, height: 1.6, color: C.ink(context), decoration: strike ? TextDecoration.lineThrough : null, decorationColor: red)),
          ])),
        );
    Widget verseChange(List ch) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          for (final c in ch)
            if (c is List && c.length == 3)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${'${c[1]}'.isEmpty ? 'أُضيف' : ('${c[2]}'.isEmpty ? 'حُذف' : 'عُدّل')} البيت ${Ar.num(c[0] is num ? (c[0] as num).toInt() : 0)}', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: C.muted(context))),
                  if ('${c[1]}'.isNotEmpty) line('قبل', '${c[1]}', red, verse: true, strike: '${c[2]}'.isEmpty),
                  if ('${c[2]}'.isNotEmpty) line('بعد', '${c[2]}', bookGreen, verse: true),
                ]),
              ),
        ]);

    // a report: what was reported, by whom, and how it was settled
    if (a is Map && a['r'] is Map) {
      final r = a['r'] as Map;
      final by = r['reporters'] is List ? (r['reporters'] as List).join('، ') : '';
      return [
        box('البلاغ', [
          if ('${r['kind']}'.isNotEmpty) line('نوعه', '${r['kind']}', C.accent(context)),
          if ('${r['target']}'.isNotEmpty) line('على', '${r['target']}', C.accent(context)),
          if ('${r['text']}'.isNotEmpty) line('النص المبلَّغ عنه', '${r['text']}', C.accent(context)),
          if (by.isNotEmpty) line('المبلِّغ', by, C.accent(context)),
        ], C.accent(context)),
        box('ما صنعه المشرف', [
          line('الحكم', '${r['verdict']}'.isEmpty ? 'ملاحظة بلا حكم' : '${r['verdict']}', bookGreen),
          if ('${r['note']}'.isNotEmpty) line('ملاحظته', '${r['note']}', bookGreen),
          line('البلاغ', r['closed'] == true ? 'نُقل إلى الأرشيف' : 'بقي مفتوحاً', bookGreen),
        ], bookGreen),
      ];
    }
    // a poem for memorizing: the verses that changed
    if (b is Map && b['ch'] is List) {
      final ch = b['ch'] as List;
      return [box(ch.isEmpty ? 'لم يتغيّر بيت' : 'ما تغيّر (${Ar.num(ch.length)} بيتاً)', [verseChange(ch)], C.accent(context))];
    }
    // the red marks or the attribution mark
    if ((b is Map && b.containsKey('tags')) || (a is Map && a.containsKey('tags'))) {
      return [
        box('العلامات', [
          line('قبل', _tagsText(b is Map ? b['tags'] : null), red),
          line('بعد', _tagsText(a is Map ? a['tags'] : null), bookGreen),
        ], C.accent(context)),
      ];
    }
    // a piece shown, hidden or put back in the draft
    if (b is Map && b.containsKey('state')) {
      return [box('الحال', [line('كان', _state(b['state']), red), line('صار', '${x['what']}', bookGreen)], C.accent(context))];
    }
    // a message's words
    if (b is String || a is String) {
      return [box('نصّ الرسالة', [line('قبل', '${b ?? ''}', red), line('بعد', '${a ?? ''}', bookGreen)], C.accent(context))];
    }
    // the badges before
    if (b is List) return [box('قبل', [Text(b.isEmpty ? 'بلا شارات' : b.join('، '))], red)];
    // a correction of verses or of the poet
    if (b is Map || a is Map || x.containsKey('a')) {
      final bl = b is Map ? (Store.linesOf(b['lines']) ?? const <List<String>>[]) : const <List<String>>[];
      final al = a is Map ? (Store.linesOf(a['lines']) ?? const <List<String>>[]) : const <List<String>>[];
      final bp = b is Map ? '${b['poet'] ?? ''}' : '', ap = a is Map ? '${a['poet'] ?? ''}' : '';
      final info = ap.startsWith('{') || bp.startsWith('{');
      final out = <Widget>[];
      if (info) {
        // a poet's own details
        Map m(String t) {
          try {
            return t.isEmpty ? const {} : jsonDecode(t) as Map;
          } catch (_) {
            return const {};
          }
        }

        final mb = m(bp), ma = m(ap);
        out.add(box('معلومات الشاعر', [
          for (final f in const [('name', 'الاسم'), ('era', 'العصر'), ('death', 'الوفاة'), ('bio', 'النبذة')])
            if ('${mb[f.$1] ?? ''}' != '${ma[f.$1] ?? ''}') ...[
              line('${f.$2} قبل', '${mb[f.$1] ?? 'كما في التطبيق'}', red),
              line('${f.$2} بعد', '${ma[f.$1] ?? 'كما في التطبيق'}', bookGreen),
            ],
        ], C.accent(context)));
        return out;
      }
      final moves = <Widget>[
        if (ap != bp && ap.isNotEmpty) line('الشاعر', bp.isEmpty ? 'نسبه إلى «$ap»' : 'نقله من «$bp» إلى «$ap»', bookGreen),
        if (ap != bp && ap.isEmpty && bp.isNotEmpty && a != null) line('الشاعر', 'أرجعه من «$bp» إلى ما في الأصل', bookGreen),
      ];
      final ch = b == null || al.isEmpty ? const <List<Object>>[] : Cloud.changedVerses(bl, al);
      if (moves.isNotEmpty || ch.isNotEmpty) {
        out.add(box('ما الذي تغيّر', [...moves, if (ch.isNotEmpty) verseChange(ch)], C.accent(context)));
      }
      out.add(Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          tilePadding: EdgeInsets.zero,
          initiallyExpanded: moves.isEmpty && ch.isEmpty,
          title: Text('النص كاملاً قبل وبعد', style: TextStyle(fontSize: 15, color: C.muted(context))),
          children: [
            if (x.containsKey('b')) _verses(context, 'قبل', b, red),
            if (x.containsKey('a')) _verses(context, 'بعد', a, bookGreen),
          ],
        ),
      ));
      return out;
    }
    return const [];
  }

  Future<void> _open(Doc x) async {
    final c = Cloud.i;
    final dev = c.isDev;
    final t = target('${x['key'] ?? ''}');
    final b = _json(x['b']), a = _json(x['a']);
    final undone = x['undone'] is Map ? x['undone'] as Map : null;
    await showGlassSheet(
      context: context,
      isScrollControlled: true,
      builder: (sheet) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.75,
        builder: (context, sc) => ListView(controller: sc, padding: pagePad(context, const EdgeInsets.fromLTRB(18, 18, 18, 30)), children: [
          Text('${_name(x)} — ${x['what']}', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: Cloud.logDanger(x) ? red : C.ink(context))),
          Text(ago(x['at']), style: TextStyle(color: C.muted(context))),
          if ('${x['target'] ?? ''}'.isNotEmpty) Text('على: ${x['target']}', style: TextStyle(color: C.ink(context))),
          if ('${x['text'] ?? ''}'.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text('${x['text']}', style: TextStyle(fontSize: 16, color: C.ink(context)))),
          if (undone != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text('أُرجع ${ago(undone['at'])}${'${undone['why'] ?? ''}'.isEmpty ? '' : ' — السبب: ${undone['why']}'}', style: const TextStyle(color: red, fontWeight: FontWeight.w700)),
            ),
          ..._changes(context, x, b, a),
          const SizedBox(height: 14),
          Wrap(spacing: 8, runSpacing: 8, children: [
            if (t != null)
              FilledButton.tonalIcon(onPressed: () {
                Navigator.pop(sheet);
                push(this.context, t);
              }, icon: const Icon(Icons.open_in_new_rounded), label: Text('${x['key']}'.startsWith('msg:') || '${x['key']}'.startsWith('pm:') ? 'افتح المحادثة' : '${x['key']}'.startsWith('r:') ? 'افتح البلاغات' : 'افتح ما عُدّل')),
            if (!widget.mine && widget.who == null)
              OutlinedButton.icon(onPressed: () {
                Navigator.pop(sheet);
                final k = '${x['uid']}';
                push(this.context, ModLogScreen(who: k, whoName: _name(x)));
              }, icon: const Icon(Icons.person_search_outlined), label: const Text('كل ما صنعه هذا المشرف')),
            if (dev && x['pend'] == true)
              FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: bookGreen),
                onPressed: () async {
                  final ok = await c.approveMod(x);
                  if (!sheet.mounted) return;
                  Navigator.pop(sheet);
                  if (mounted) {
                    toast(this.context, ok ? 'وافقتَ، وظهر للقرّاء.' : 'تعذّر.');
                    setState(() {});
                  }
                },
                icon: const Icon(Icons.check_rounded),
                label: const Text('وافق وأظهره'),
              ),
            if (dev && undone == null)
              FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: red),
                onPressed: () async {
                  final why = await _askWhy(x['pend'] == true ? 'ترفض هذا التحرير؟' : 'إرجاع ما صنعه');
                  if (why == null) return;
                  final err = await c.undoMod(x, why);
                  if (!sheet.mounted) return;
                  Navigator.pop(sheet);
                  if (mounted) {
                    toast(this.context, err ?? (x['pend'] == true ? 'رُفض.' : 'أُرجع كما كان.'));
                    setState(() {});
                  }
                },
                icon: const Icon(Icons.undo_rounded),
                label: Text(x['pend'] == true ? 'ارفضه' : 'إرجاع'),
              ),
          ]),
        ]),
      ),
    );
  }

  Future<String?> _askWhy(String title) {
    final t = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text(title),
        content: TextField(controller: t, minLines: 1, maxLines: 4, decoration: const InputDecoration(hintText: 'السبب (يراه المشرف في «سجلّي»، ويجوز تركه)')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(d, t.text.trim()), child: const Text('تأكيد')),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: Text(widget.mine ? 'سجلّي' : (widget.who != null ? 'سجلّ ${widget.whoName ?? ''}' : 'سجلّ المشرفين')),
          actions: [IconButton(onPressed: () => setState(() => job = _fetch()), icon: const Icon(Icons.refresh_rounded))],
        ),
        body: !widget.mine && !Cloud.i.canSeeLog
            ? const EmptyNote(Icons.lock_outline_rounded, 'هذه الصفحة للمطوّر.')
            : FutureBuilder<List<Doc>>(
                future: job,
                builder: (context, snap) {
                  if (!snap.hasData) return const Center(child: CircularProgressIndicator());
                  var all = snap.data!;
                  if (widget.who != null) all = [for (final x in all) if (_isWho(x, widget.who!)) x];
                  if (all.isEmpty) return EmptyNote(Icons.history_rounded, widget.mine ? 'لم تصنع شيئاً بعد.' : 'لا شيء في السجلّ بعد.');
                  final counts = <String, int>{};
                  final names = <String, String>{};
                  for (final x in all) {
                    final u = '${x['uid']}';
                    counts[u] = (counts[u] ?? 0) + 1;
                    names[u] = _name(x);
                  }
                  String kindOf(Doc x) => x['undone'] != null ? 'المُرجَع' : Cloud.logKind(x);
                  final byTab = <String, int>{};
                  for (final x in all) {
                    final k = kindOf(x);
                    byTab[k] = (byTab[k] ?? 0) + 1;
                  }
                  final words = q.trim();
                  final list = [
                    for (final x in all)
                      if ((who.isEmpty || '${x['uid']}' == who) &&
                          (tab == 'الكل' || kindOf(x) == tab) &&
                          (words.isEmpty || '${x['name']} ${x['what']} ${x['text']} ${x['target'] ?? ''} ${x['a'] ?? ''}'.contains(words)))
                        x
                  ];
                  final today = DateTime.now();
                  final start = DateTime(today.year, today.month, today.day).millisecondsSinceEpoch;
                  final todayN = all.where((x) => ((x['at'] ?? 0) as num) >= start).length;
                  final dangerN = all.where((x) => ((x['at'] ?? 0) as num) >= start && Cloud.logDanger(x)).length;
                  return ListView(padding: pagePad(context, const EdgeInsets.fromLTRB(16, 0, 16, 40)), children: [
                    if (widget.who != null && Cloud.i.isDev)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: SoftCard(
                          padding: const EdgeInsets.all(12),
                          onTap: () => push(context, ModPermsScreen(uid: widget.who!, name: widget.whoName ?? '')),
                          child: Row(children: [
                            const Icon(Icons.manage_accounts_outlined),
                            const SizedBox(width: 10),
                            Expanded(child: Text(ModsScreen.stateOf(widget.who!), style: TextStyle(height: 1.5, color: C.ink(context)))),
                            Icon(Icons.chevron_left_rounded, color: C.muted(context)),
                          ]),
                        ),
                      ),
                    Row(children: [
                      Expanded(child: _stat(context, Ar.num(all.length), 'في السجلّ', C.accent(context))),
                      const SizedBox(width: 8),
                      Expanded(child: _stat(context, Ar.num(todayN), 'اليوم', C.accent(context))),
                      const SizedBox(width: 8),
                      Expanded(child: _stat(context, Ar.num(dangerN), 'خطير اليوم', red)),
                    ]),
                    const SizedBox(height: 8),
                    _statsCard(context, who.isEmpty ? all : [for (final x in all) if ('${x['uid']}' == who) x], names, perPerson: widget.who == null && !widget.mine && who.isEmpty),
                    const SizedBox(height: 10),
                    TextField(
                      decoration: InputDecoration(prefixIcon: const Icon(Icons.search_rounded), hintText: 'ابحث باسم أو كلمة من البيت', isDense: true, border: OutlineInputBorder(borderRadius: BorderRadius.circular(14))),
                      onChanged: (v) => setState(() => q = v),
                    ),
                    const SizedBox(height: 8),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(children: [
                        for (final t in tabs)
                          if (t == 'الكل' || (byTab[t] ?? 0) > 0)
                            Padding(
                              padding: const EdgeInsetsDirectional.only(end: 6),
                              child: ChoiceChip(
                                label: Text('$t ${Ar.num(t == 'الكل' ? all.length : byTab[t]!)}', style: TextStyle(color: (t == 'حذف' || t == 'حظر' || t == 'بانتظارك') ? red : null)),
                                selected: tab == t,
                                onSelected: (_) => setState(() => tab = t),
                              ),
                            ),
                      ]),
                    ),
                    if (widget.who == null && !widget.mine && counts.length > 1) ...[
                      const SizedBox(height: 4),
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(children: [
                          Padding(padding: const EdgeInsetsDirectional.only(end: 6), child: ChoiceChip(avatar: const Icon(Icons.groups_outlined, size: 18), label: const Text('كل المشرفين'), selected: who.isEmpty, onSelected: (_) => setState(() => who = ''))),
                          for (final u in counts.keys)
                            Padding(
                              padding: const EdgeInsetsDirectional.only(end: 6),
                              child: ChoiceChip(label: Text('${names[u]} ${Ar.num(counts[u]!)}'), selected: who == u, onSelected: (_) => setState(() => who = u)),
                            ),
                        ]),
                      ),
                    ],
                    const SizedBox(height: 10),
                    if (list.isEmpty) const EmptyNote(Icons.filter_alt_off_outlined, 'لا شيء هنا.'),
                    for (final x in list) _line(context, x),
                  ]);
                },
              ),
      );

  Widget _stat(BuildContext context, String n, String label, Color color) => SoftCard(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Column(children: [
          Text(n, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: color)),
          Text(label, style: TextStyle(fontSize: 12.5, color: C.muted(context))),
        ]),
      );

  /// The numbers of the log: what kind of work, how many verses changed, the moves, the reports and how
  /// they were settled, what was taken back, the busy days — and, for all, each supervisor side by side.
  Widget _statsCard(BuildContext context, List<Doc> all, Map<String, String> names, {bool perPerson = false}) {
    final now = DateTime.now().millisecondsSinceEpoch;
    const day = 86400000;
    var verses = 0, moves = 0, undone = 0, week = 0, reports = 0, msgs = 0;
    final verdicts = <String, int>{}, whats = <String, int>{}, days = <String>{};
    final per = <String, List<int>>{}; // uid → [all, week, undone, verses]
    for (final x in all) {
      final at = ((x['at'] ?? 0) as num).toInt();
      final d = DateTime.fromMillisecondsSinceEpoch(at);
      days.add('${d.year}-${d.month}-${d.day}');
      final w = '${x['what']}';
      whats[w] = (whats[w] ?? 0) + 1;
      final inWeek = now - at < 7 * day;
      if (inWeek) week++;
      if (x['undone'] != null) undone++;
      if (w.startsWith('بلاغ')) {
        reports++;
        final v = w.replaceFirst('بلاغ: ', '');
        verdicts[v] = (verdicts[v] ?? 0) + 1;
      }
      if (w.contains('رسالة')) msgs++;
      final b = _json(x['b']), a = _json(x['a']);
      var n = 0;
      if (b is Map && b['ch'] is List) n = (b['ch'] as List).length;
      if (b is Map && a is Map && b['ch'] == null) {
        n = Cloud.changedVerses(Store.linesOf(b['lines']) ?? const [], Store.linesOf(a['lines']) ?? const []).length;
        final bp = '${b['poet'] ?? ''}', ap = '${a['poet'] ?? ''}';
        if (ap.isNotEmpty && bp.isNotEmpty && ap != bp && !ap.startsWith('{') && !ap.startsWith('[')) moves++;
      }
      verses += n;
      final u = '${x['uid']}';
      final p = per.putIfAbsent(u, () => [0, 0, 0, 0]);
      p[0]++;
      if (inWeek) p[1]++;
      if (x['undone'] != null) p[2]++;
      p[3] += n;
    }
    final top = whats.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    Widget cell(String n, String label) => Expanded(
          child: Column(children: [
            Text(n, style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: C.accent(context))),
            Text(label, textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: C.muted(context))),
          ]),
        );
    return Container(
      decoration: BoxDecoration(color: C.card(context), borderRadius: BorderRadius.circular(18), border: Border.all(color: C.line(context))),
      clipBehavior: Clip.antiAlias,
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          leading: Icon(Icons.insights_rounded, color: C.accent(context)),
          title: const Text('إحصائيات مفصّلة', style: TextStyle(fontWeight: FontWeight.w700)),
          subtitle: Text('${Ar.num(week)} هذا الأسبوع · ${Ar.num(verses)} بيتاً عُدّل', style: TextStyle(fontSize: 12.5, color: C.muted(context))),
          childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
          children: [
            Row(children: [cell(Ar.num(verses), 'بيتاً عُدّل'), cell(Ar.num(moves), 'نقلاً بين الشعراء'), cell(Ar.num(reports), 'بلاغاً عولج')]),
            const SizedBox(height: 10),
            Row(children: [cell(Ar.num(msgs), 'عملاً في الرسائل'), cell(Ar.num(undone), 'أُرجع'), cell(Ar.num(days.length), 'يوم عمل')]),
            if (verdicts.isNotEmpty) ...[
              const SizedBox(height: 12),
              Align(alignment: AlignmentDirectional.centerStart, child: Text('البلاغات: ${verdicts.entries.map((e) => '${e.key} ${Ar.num(e.value)}').join(' · ')}', style: TextStyle(fontSize: 13.5, color: C.ink(context)))),
            ],
            if (top.isNotEmpty) ...[
              const SizedBox(height: 10),
              Align(alignment: AlignmentDirectional.centerStart, child: Text('أكثر ما صُنع:', style: TextStyle(fontWeight: FontWeight.w700, color: C.ink(context)))),
              for (final e in top.take(6))
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Row(children: [
                    Expanded(child: Text(e.key, style: TextStyle(color: C.ink(context)))),
                    Text(Ar.num(e.value), style: TextStyle(fontWeight: FontWeight.w700, color: C.accent(context))),
                  ]),
                ),
            ],
            if (perPerson && per.length > 1) ...[
              const SizedBox(height: 12),
              Align(alignment: AlignmentDirectional.centerStart, child: Text('المشرفون جنباً إلى جنب:', style: TextStyle(fontWeight: FontWeight.w700, color: C.ink(context)))),
              for (final e in (per.entries.toList()..sort((a, b) => b.value[0].compareTo(a.value[0]))))
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Row(children: [
                    Expanded(child: Text(names[e.key] ?? 'مشرف', style: TextStyle(color: C.ink(context)))),
                    Text('${Ar.num(e.value[0])} عملاً · ${Ar.num(e.value[1])} هذا الأسبوع · ${Ar.num(e.value[3])} بيتاً${e.value[2] > 0 ? ' · أُرجع ${Ar.num(e.value[2])}' : ''}', style: TextStyle(fontSize: 12.5, color: C.muted(context))),
                  ]),
                ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _line(BuildContext context, Doc x) {
    final danger = Cloud.logDanger(x);
    final undone = x['undone'] != null;
    final pend = x['pend'] == true;
    final color = undone ? C.muted(context) : (danger || pend ? red : C.accent(context));
    final icon = switch (Cloud.logKind(x)) {
      'تعديل' => Icons.edit_note_rounded,
      'إخفاء' => Icons.visibility_off_outlined,
      'حذف' => Icons.delete_outline_rounded,
      'حظر' => Icons.block_rounded,
      'شارات' => Icons.workspace_premium_outlined,
      'بانتظارك' => Icons.hourglass_top_rounded,
      _ => Icons.history_rounded,
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Container(
        decoration: danger && !undone ? BoxDecoration(borderRadius: BorderRadius.circular(18), border: Border.all(color: red.withValues(alpha: 0.55))) : null,
        child: SoftCard(
          padding: const EdgeInsets.all(12),
          onTap: () => _open(x),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(icon, color: color),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(widget.mine ? '${x['what']}' : '${_name(x)} — ${x['what']}',
                    style: TextStyle(fontWeight: FontWeight.w700, color: danger || pend ? red : C.ink(context), decoration: undone ? TextDecoration.lineThrough : null)),
                if ('${x['target'] ?? ''}'.isNotEmpty) Text('على: ${x['target']}', style: TextStyle(fontSize: 13.5, color: C.ink(context))),
                if ('${x['text'] ?? ''}'.isNotEmpty) Text('${x['text']}', maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontFamily: verseFont, fontSize: 16, color: C.ink(context))),
                if (summary(x).isNotEmpty) Text(summary(x), maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, color: C.accent(context))),
                Row(children: [
                  Text(ago(x['at']), style: TextStyle(fontSize: 12.5, color: C.muted(context))),
                  if (undone) Text('  ·  أُرجع${'${(x['undone'] as Map)['why'] ?? ''}'.isEmpty ? '' : ': ${(x['undone'] as Map)['why']}'}', style: const TextStyle(fontSize: 12.5, color: red)),
                  if (x.containsKey('a')) Text('  ·  قبل وبعد', style: TextStyle(fontSize: 12.5, color: C.accent(context))),
                ]),
              ]),
            ),
            Icon(Icons.chevron_left_rounded, size: 20, color: C.muted(context)),
          ]),
        ),
      ),
    );
  }
}

/// The developer's notifications: today's dangerous acts of the supervisors (in red) and a line per supervisor.
class ModDangerCard extends StatefulWidget {
  const ModDangerCard({super.key});
  @override
  State<ModDangerCard> createState() => _ModDangerCardState();
}

class _ModDangerCardState extends State<ModDangerCard> {
  late final Future<List<Doc>> job = Cloud.i.modLogToday();
  static const red = Color(0xFFB3261E);
  @override
  Widget build(BuildContext context) => FutureBuilder<List<Doc>>(
        future: job,
        builder: (context, snap) {
          final all = snap.data ?? const <Doc>[];
          if (all.isEmpty) return const SizedBox.shrink();
          final danger = [for (final x in all) if (Cloud.logDanger(x)) x];
          final per = <String, int>{};
          for (final x in all) {
            final n = '${x['name'] ?? ''}'.isEmpty ? '${x['email'] ?? ''}' : '${x['name']}';
            per[n] = (per[n] ?? 0) + 1;
          }
          final waiting = all.where((x) => x['pend'] == true).length;
          return Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(color: red.withValues(alpha: danger.isEmpty ? 0.03 : 0.07), borderRadius: BorderRadius.circular(18), border: Border.all(color: red.withValues(alpha: 0.45))),
              child: InkWell(
                onTap: () => push(context, const ModLogScreen()),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    const Icon(Icons.shield_outlined, color: red),
                    const SizedBox(width: 8),
                    const Expanded(child: Text('المشرفون اليوم', style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w700, color: red))),
                    Icon(Icons.chevron_left_rounded, color: C.muted(context)),
                  ]),
                  const SizedBox(height: 4),
                  Text([for (final e in per.entries) '${e.key}: ${Ar.num(e.value)}'].join(' · '), style: TextStyle(fontSize: 13.5, height: 1.6, color: C.ink(context))),
                  if (waiting > 0) Text('${Ar.num(waiting)} تحرير ينتظر موافقتك', style: const TextStyle(fontWeight: FontWeight.w700, color: red)),
                  for (final x in danger.take(5))
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text('• ${x['name']} — ${x['what']}${'${x['target'] ?? ''}'.isEmpty ? '' : ' (${x['target']})'}${'${x['text'] ?? ''}'.isEmpty ? '' : ': ${x['text']}'}',
                          maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13.5, color: red)),
                    ),
                ]),
              ),
            ),
          );
        },
      );
}

/// «البلاغات» in three parts: the open reports, the readers whose reports are
/// muted (with what they reported), and the archive of closed reports.
class DevReportsScreen extends StatefulWidget {
  const DevReportsScreen({super.key});
  @override
  State<DevReportsScreen> createState() => _DevReportsScreenState();
}

class _DevReportsScreenState extends State<DevReportsScreen> {
  late Future<List<Doc>> job = Cloud.i.reports();
  void reload() => setState(() => job = Cloud.i.reports());

  /// The branch shown: all, poetry, the forum, quotes, people, or the rest.
  String _branch = 'الكل';
  static const _branches = ['الكل', 'الشعر', 'المنتدى', 'الاقتباسات', 'الأشخاص', 'أخرى'];
  static String _branchOf(Doc r) {
    final k = '${r['kind'] ?? ''}';
    if (k.contains('بيت') || k.contains('قصيد') || k.contains('شعر')) return 'الشعر';
    if (k.contains('منتدى')) return 'المنتدى';
    if (k.contains('اقتباس')) return 'الاقتباسات';
    if (k == 'اسم' || k.contains('حجب') || k.contains('شخص') || k.contains('خلفية')) return 'الأشخاص';
    return 'أخرى';
  }

  /// The same thing reported more than once becomes one card that lists everyone who reported it.
  static List<Doc> _merged(List<Doc> l) {
    final seen = <String, Doc>{};
    final out = <Doc>[];
    for (final r in l) {
      final target = '${r['target'] ?? ''}';
      final key = target.isEmpty ? 'id:${r['id']}' : '${r['kind']}|$target';
      final first = seen[key];
      if (first == null) {
        final c = Map<String, dynamic>.from(r);
        c['_ids'] = <String>['${r['id']}'];
        c['_by'] = <Doc>[r];
        seen[key] = c;
        out.add(c);
      } else {
        (first['_ids'] as List).add('${r['id']}');
        if (!(first['_by'] as List).any((x) => '${(x as Map)['by']}' == '${r['by']}')) (first['_by'] as List).add(r);
      }
    }
    return out;
  }

  Future<void> _closeAll(Doc r, {bool closed = true}) async {
    for (final id in (r['_ids'] as List? ?? ['${r['id']}'])) {
      await Cloud.i.closeReport('$id', closed: closed);
    }
  }

  /// Opens what was reported: the poem, the member's page, or the full text with a way to its place.
  void _openTarget(BuildContext context, Doc r) {
    final branch = _branchOf(r);
    final of = '${r['ofUid'] ?? ''}';
    if (branch == 'الشعر') {
      final poem = Library.byId[int.tryParse('${r['target']}') ?? -1];
      if (poem != null) {
        push(context, PoemScreen(poem: poem));
        return;
      }
    }
    if (branch == 'الأشخاص' && of.isNotEmpty) {
      push(context, MemberScreen(uid: of, name: '${r['text'] ?? ''}'.split('\n').first, publicId: ''));
      return;
    }
    showGlassSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheet) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('بلاغ عن ${r['kind']}', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: C.accent(context))),
            const SizedBox(height: 10),
            Flexible(child: SingleChildScrollView(child: SelectableText('${r['text']}', style: TextStyle(fontSize: 17, height: 1.8, color: C.ink(context))))),
            const SizedBox(height: 14),
            if (branch == 'المنتدى')
              FilledButton.tonal(
                onPressed: () {
                  Navigator.pop(sheet);
                  push(context, const ForumScreen());
                },
                child: const Text('افتح المنتدى'),
              ),
            if (of.isNotEmpty)
              TextButton(
                onPressed: () {
                  Navigator.pop(sheet);
                  push(context, MemberScreen(uid: of, name: '', publicId: ''));
                },
                child: const Text('افتح صفحة صاحبه'),
              ),
          ]),
        ),
      ),
    );
  }

  Future<void> _settleAll(Doc r, String? verdict, {String? note, bool close = true}) async {
    for (final id in (r['_ids'] as List? ?? ['${r['id']}'])) {
      await Cloud.i.settleReport('$id', verdict: verdict, note: note, close: close);
    }
    Cloud.i.logMod('بلاغ: ${verdict ?? 'ملاحظة'}', 'r:${r['id']}', note ?? '${r['kind']}', target: '${r['text'] ?? ''}'.split('\n').first, after: {
      'r': {
        'kind': '${r['kind'] ?? ''}',
        'text': '${r['text'] ?? ''}'.length > 400 ? '${'${r['text']}'.substring(0, 400)}…' : '${r['text'] ?? ''}',
        'target': '${r['target'] ?? ''}',
        'reporters': [for (final x in (r['_by'] as List? ?? [r]).cast<Map>()) '${x['byName'] ?? ''}'].where((n) => n.isNotEmpty).toList(),
        'verdict': verdict ?? '',
        'note': note ?? '',
        'closed': close,
      }
    });
  }

  /// Every reader who reported this one thing.
  List<String> _reporters(Doc r) => [
        for (final x in (r['_by'] as List? ?? [r]).cast<Map>())
          if ('${x['by'] ?? ''}'.isNotEmpty) '${x['by']}'
      ];

  Future<String?> _ask(BuildContext context, String title, {List<String> presets = const [], String hint = ''}) {
    final ctl = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text(title),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (presets.isNotEmpty)
              Wrap(spacing: 6, runSpacing: 6, children: [
                for (final p in presets) ActionChip(label: Text(p), onPressed: () => ctl.text = p),
              ]),
            const SizedBox(height: 8),
            TextField(controller: ctl, minLines: 2, maxLines: 5, decoration: InputDecoration(hintText: hint.isEmpty ? 'اكتب هنا' : hint)),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(d, ctl.text.trim()), child: const Text('تم')),
        ],
      ),
    );
  }

  static const _reasons = ['ألفاظ لا تليق', 'سبّ أو تجريح', 'نشر روابط أو أرقام', 'كلام خارج موضوع الشعر', 'نسبة خاطئة متعمَّدة', 'تكرار وإزعاج', 'انتحال اسم غيره'];

  /// «خيارات أكثر»: everything the developer and the report supervisors can do with one report.
  void _more(BuildContext context, Doc r, int tab) {
    final of = '${r['ofUid'] ?? ''}';
    final owner = () {
      final t = '${r['text'] ?? ''}';
      final i = t.lastIndexOf('صاحبها:');
      return i < 0 ? '' : t.substring(i + 'صاحبها:'.length).trim();
    }();
    final canBan = Cloud.i.can('حظر');
    void done(String msg) {
      reload();
      if (context.mounted) toast(context, msg);
    }

    Widget head(BuildContext c, String t) => Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 4),
          child: Text(t, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: C.accent(c))),
        );
    Widget row(BuildContext sheet, IconData icon, String t, Future<void> Function() go, {Color? color}) => ListTile(
          leading: Icon(icon, color: color),
          title: Text(t, style: TextStyle(color: color)),
          onTap: () async {
            Navigator.pop(sheet);
            await go();
          },
        );

    showGlassSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheet) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.7,
        maxChildSize: 0.95,
        builder: (c, scroll) => ListView(controller: scroll, padding: pagePad(c, EdgeInsets.zero), children: [
          head(c, 'البلاغ نفسه'),
          row(sheet, Icons.open_in_new_rounded, 'افتح ما بُلّغ عنه', () async => _openTarget(context, r)),
          if (tab != 2) ...[
            row(sheet, Icons.task_alt_rounded, 'عولج (إلى الأرشيف)', () async {
              await _settleAll(r, 'عولج');
              done('عولج');
            }, color: const Color(0xFF2F6B4F)),
            row(sheet, Icons.do_not_disturb_on_outlined, 'لا مخالفة فيه (إلى الأرشيف)', () async {
              await _settleAll(r, 'لا مخالفة');
              done('حُفظ: لا مخالفة');
            }),
            row(sheet, Icons.hourglass_top_rounded, 'قيد النظر (يبقى في القائمة)', () async {
              await _settleAll(r, 'قيد النظر', close: false);
              done('عُلّم: قيد النظر');
            }),
          ],
          row(sheet, Icons.sticky_note_2_outlined, 'أضف ملاحظة للمشرفين', () async {
            final n = await _ask(context, 'ملاحظة على البلاغ', hint: 'يراها المطوّر والمشرفون هنا');
            if (n == null || n.isEmpty) return;
            await _settleAll(r, null, note: n, close: false);
            done('حُفظت الملاحظة');
          }),
          row(sheet, Icons.copy_rounded, 'انسخ نصّ البلاغ', () async {
            await Clipboard.setData(ClipboardData(text: '${r['text'] ?? ''}'));
            if (context.mounted) toast(context, 'نُسخ');
          }),
          if (of.isNotEmpty) ...[
            head(c, owner.isEmpty ? 'صاحب ما بُلّغ عنه' : 'صاحبه: $owner'),
            row(sheet, Icons.person_outline_rounded, 'افتح صفحته', () async => push(context, MemberScreen(uid: of, name: owner, publicId: ''))),
            if (canBan)
            row(sheet, Icons.mail_outline_rounded, 'راسله تنبيهاً لطيفاً', () async {
              final t = await _ask(context, 'رسالة إلى صاحبه', presets: const ['نرجو مراعاة آداب المنتدى، بارك الله فيك.', 'حُذف ما كتبتَ لمخالفته شروط التطبيق.']);
              if (t == null || t.isEmpty) return;
              final ok = await Cloud.i.inboxSend(of, t);
              done(ok ? 'وصلته الرسالة' : 'تعذّر');
            }),
            if (canBan) ...[
              row(sheet, Icons.report_gmailerrorred_rounded, 'أنذره إنذاراً مكتوباً', () async {
                final t = await _ask(context, 'سبب الإنذار', presets: _reasons);
                if (t == null || t.isEmpty) return;
                final ok = await Cloud.i.warnUser(of, t, name: owner);
                if (ok) await _settleAll(r, 'أُنذر صاحبه', note: t);
                done(ok ? 'أُنذر، وعولج البلاغ' : 'تعذّر');
              }, color: const Color(0xFFD9541E)),
              for (final d in const [1, 3, 7, 30])
                row(sheet, Icons.timer_outlined, 'أوقفه ${d == 1 ? 'يوماً' : d == 7 ? 'أسبوعاً' : d == 30 ? 'شهراً' : '${Ar.num(d)} أيام'}', () async {
                  final t = await _ask(context, 'سبب الإيقاف', presets: _reasons);
                  if (t == null || t.isEmpty) return;
                  final ok = await Cloud.i.suspendUser(of, d, t, name: owner);
                  if (ok) await _settleAll(r, 'أوقف صاحبه $d يوم', note: t);
                  done(ok ? 'أوقف، وعولج البلاغ' : 'تعذّر');
                }, color: const Color(0xFFD9541E)),
              row(sheet, Icons.block_rounded, 'احظره نهائياً', () async {
                final t = await _ask(context, 'سبب الحظر', presets: _reasons);
                if (t == null || t.isEmpty) return;
                final ok = await Cloud.i.banUser(of, true, t, name: owner);
                if (ok) await _settleAll(r, 'حُظر صاحبه', note: t);
                done(ok ? 'حُظر، وعولج البلاغ' : 'تعذّر');
              }, color: const Color(0xFFB3261E)),
            ],
          ],
          if (canBan && _reporters(r).isNotEmpty) ...[
            head(c, 'المبلِّغ'),
            row(sheet, Icons.favorite_border_rounded, 'اشكره: عولج بلاغك', () async {
              for (final u in _reporters(r)) {
                await Cloud.i.inboxSend(u, 'جزاك الله خيراً على بلاغك، وقد عولج.');
              }
              done('وصلهم الشكر');
            }, color: const Color(0xFF2F6B4F)),
            row(sheet, Icons.info_outline_rounded, 'أخبره: لم نجد فيه مخالفة', () async {
              for (final u in _reporters(r)) {
                await Cloud.i.inboxSend(u, 'نظرنا في بلاغك فلم نجد فيه مخالفة، وجزاك الله خيراً على حرصك.');
              }
              await _settleAll(r, 'لا مخالفة');
              done('أُخبر، ونُقل البلاغ إلى الأرشيف');
            }),
            row(sheet, Icons.mail_outline_rounded, 'راسله برسالة تكتبها', () async {
              final t = await _ask(context, 'رسالة إلى المبلِّغ');
              if (t == null || t.isEmpty) return;
              for (final u in _reporters(r)) {
                await Cloud.i.inboxSend(u, t);
              }
              done('وصلته الرسالة');
            }),
            if (canBan)
              row(sheet, Icons.report_gmailerrorred_rounded, 'أنذره: بلاغات كاذبة', () async {
                for (final u in _reporters(r)) {
                  await Cloud.i.warnUser(u, 'كثرة البلاغات الكاذبة');
                }
                await _settleAll(r, 'بلاغ كاذب');
                done('أُنذر المبلِّغ');
              }, color: const Color(0xFFD9541E)),
          ],
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => DefaultTabController(
        length: 3,
        child: Scaffold(
          appBar: AppBar(
            title: const Text('البلاغات'),
            actions: [IconButton(onPressed: reload, icon: const Icon(Icons.refresh_rounded))],
            bottom: const TabBar(tabs: [Tab(text: 'البلاغات'), Tab(text: 'محظورو الإبلاغ'), Tab(text: 'الأرشيف')]),
          ),
          body: !(Cloud.i.can('حظر') || Cloud.i.can('بلاغات'))
              ? const EmptyNote(Icons.lock_outline_rounded, 'هذه الصفحة للمطوّر ومشرفي الحظر والبلاغات.')
              : FutureBuilder<List<Doc>>(
                  future: job,
                  builder: (context, snap) {
                    if (snap.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
                    final all = snap.data ?? <Doc>[];
                    final muted = Cloud.i.mutedReporters;
                    bool trusted(Doc r) => (r['byTitles'] as List? ?? const []).any((t) => t == 'الكاشف' || t == 'المراقب');
                    final open = <Doc>[
                      for (final r in all) if (r['closed'] != true && !muted.contains('${r['by']}') && trusted(r)) r,
                      for (final r in all) if (r['closed'] != true && !muted.contains('${r['by']}') && !trusted(r)) r,
                    ];
                    final fromMuted = <Doc>[for (final r in all) if (r['closed'] != true && muted.contains('${r['by']}')) r];
                    final archive = <Doc>[for (final r in all) if (r['closed'] == true) r];
                    Widget list(List<Doc> l, String empty, int tab) {
                      final merged = _merged(l);
                      final shown = _branch == 'الكل' ? merged : [for (final r in merged) if (_branchOf(r) == _branch) r];
                      return ListView(padding: const EdgeInsets.fromLTRB(16, 10, 16, 120), children: [
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(children: [
                            for (final b in _branches)
                              Padding(
                                padding: const EdgeInsetsDirectional.only(end: 8),
                                child: ChoiceChip(
                                  label: Text(() {
                                    final n = b == 'الكل' ? merged.length : merged.where((r) => _branchOf(r) == b).length;
                                    return n == 0 ? b : '$b ${Ar.num(n)}';
                                  }()),
                                  selected: _branch == b,
                                  onSelected: (_) => setState(() => _branch = b),
                                ),
                              ),
                          ]),
                        ),
                        if (tab == 0 && shown.length > 1)
                          Align(
                            alignment: AlignmentDirectional.centerEnd,
                            child: TextButton.icon(
                              onPressed: () async {
                                final yes = await showDialog<bool>(
                                  context: context,
                                  builder: (d) => AlertDialog(
                                    content: Text('أنقل ${Ar.num(shown.length)} بلاغاً${_branch == 'الكل' ? '' : ' من «$_branch»'} إلى الأرشيف؟'),
                                    actions: [
                                      TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('لا')),
                                      FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('نعم')),
                                    ],
                                  ),
                                );
                                if (yes != true) return;
                                for (final r in shown) {
                                  await _closeAll(r);
                                }
                                reload();
                              },
                              icon: const Icon(Icons.archive_outlined, size: 18),
                              label: const Text('أرشف كل ما هنا'),
                            ),
                          ),
                        const SizedBox(height: 10),
                        if (shown.isEmpty) Padding(padding: const EdgeInsets.only(top: 60), child: EmptyNote(Icons.flag_outlined, empty)),
                        for (final r in shown) _item(context, r, tab),
                      ]);
                    }
                    return TabBarView(children: [
                      list(open, 'لا بلاغات.', 0),
                      list(fromMuted, 'لا بلاغات ممن حظرت بلاغاتهم.', 1),
                      list(archive, 'الأرشيف فارغ.', 2),
                    ]);
                  },
                ),
        ),
      );

  static const _kindColors = {'اقتباس': Color(0xFF8E44AD), 'منتدى': Color(0xFF1D7BD8), 'بيت': Color(0xFF2F6B4F), 'اسم': Color(0xFFD9541E), 'شرح': Color(0xFF00838F)};
  static const _byColor = Color(0xFF1D7BD8), _msgColor = Color(0xFFB3261E);

  /// The report as it was written: the reporter's own words, then «– الرسالة: …» (what he reported)
  /// and «– صاحبها: …» (whose it is), each shown in a colour of its own.
  Widget _body(BuildContext context, Doc r) {
    final text = '${r['text']}';
    final mi = text.indexOf('– الرسالة:'), oi = text.lastIndexOf('– صاحبها:');
    Widget box(String label, String v, Color c) => Container(
          width: double.infinity,
          margin: const EdgeInsets.only(top: 6),
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(color: c.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(12), border: BorderDirectional(start: BorderSide(color: c, width: 4))),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: c)),
            Text(v, maxLines: 8, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 16, height: 1.6, color: C.ink(context))),
          ]),
        );
    if (mi < 0) {
      // a quote, a verse, a name: «صاحبه: نصّه»
      final ci = text.indexOf(': ');
      if (ci > 0 && ci < 40) {
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          box('المبلَّغ عنه — ${text.substring(0, ci)}', text.substring(ci + 2), _msgColor),
        ]);
      }
      return box('المبلَّغ عنه', text, _msgColor);
    }
    final why = text.substring(0, mi).trim();
    final msg = text.substring(mi + '– الرسالة:'.length, oi > mi ? oi : text.length).trim();
    final owner = oi > mi ? text.substring(oi + '– صاحبها:'.length).trim() : '';
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (why.isNotEmpty) box('سبب البلاغ (كلام المبلِّغ)', why, _byColor),
      box(owner.isEmpty ? 'الرسالة المبلَّغ عنها' : 'الرسالة المبلَّغ عنها — صاحبها: $owner', msg, _msgColor),
    ]);
  }

  Widget _item(BuildContext context, Doc r, int tab) {
    final by = '${r['by'] ?? ''}';
    final kc = _kindColors['${r['kind']}'] ?? C.accent(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: SoftCard(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
              decoration: BoxDecoration(color: kc, borderRadius: BorderRadius.circular(20)),
              child: Text('${r['kind']}', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Colors.white)),
            ),
            const SizedBox(width: 8),
            Expanded(child: Text(ago(r['at']), style: TextStyle(fontSize: 13, color: C.muted(context)))),
            if ((r['_ids'] as List? ?? const []).length > 1)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(color: const Color(0x1AB3261E), borderRadius: BorderRadius.circular(20), border: Border.all(color: _msgColor)),
                child: Text('بُلّغ عنه ${Ar.num((r['_ids'] as List).length)}', style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: _msgColor)),
              ),
          ]),
          InkWell(
            onTap: () => _openTarget(context, r),
            borderRadius: BorderRadius.circular(10),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(child: _body(context, r)),
                Padding(padding: const EdgeInsets.only(top: 6), child: Icon(Icons.open_in_new_rounded, size: 17, color: C.muted(context))),
              ]),
            ),
          ),
          Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: [
            const Padding(padding: EdgeInsets.only(top: 6), child: Text('المبلِّغ: ', style: TextStyle(fontWeight: FontWeight.w700, color: _byColor))),
            for (final x in (r['_by'] as List? ?? [r]).cast<Map>())
              InkWell(
                onTap: '${x['by'] ?? ''}'.isEmpty ? null : () => push(context, MemberScreen(uid: '${x['by']}', name: '${x['byName'] ?? ''}', publicId: '')),
                borderRadius: BorderRadius.circular(8),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(4, 6, 4, 2),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                    decoration: BoxDecoration(color: _byColor.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(20), border: Border.all(color: _byColor.withValues(alpha: 0.6))),
                    child: Text('${'${x['byName'] ?? ''}'.isEmpty ? 'بلا اسم' : x['byName']}${(x['byTitles'] as List? ?? const []).isEmpty ? '' : ' (${(x['byTitles'] as List).join('، ')})'}',
                        style: const TextStyle(fontWeight: FontWeight.w700, color: _byColor)),
                  ),
                ),
              ),
          ]),
          if ('${r['verdict'] ?? ''}'.isNotEmpty || '${r['note'] ?? ''}'.isNotEmpty)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.only(top: 8),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(color: C.accent(context).withValues(alpha: 0.08), borderRadius: BorderRadius.circular(12)),
              child: Text([
                if ('${r['verdict'] ?? ''}'.isNotEmpty) 'الحكم: ${r['verdict']}',
                if ('${r['note'] ?? ''}'.isNotEmpty) 'ملاحظة: ${r['note']}',
                if ('${r['handledBy'] ?? ''}'.isNotEmpty) 'بيد: ${r['handledBy']} · ${ago(r['handledAt'])}',
              ].join('\n'), style: TextStyle(fontSize: 14, height: 1.6, color: C.ink(context))),
            ),
          Wrap(spacing: 4, children: [
            if (tab != 2 && r['kind'] == 'اقتباس')
              TextButton(
                onPressed: () async {
                  await Cloud.i.deleteQuote('${r['target']}');
                  await _closeAll(r);
                  reload();
                },
                child: const Text('احذف الاقتباس'),
              ),
            if (tab != 2 && '${r['ofUid'] ?? ''}'.isNotEmpty)
              TextButton(
                onPressed: () async {
                  final ok = await Cloud.i.setBanned('${r['ofUid']}', true);
                  if (context.mounted) toast(context, ok ? 'حُظر صاحبه عن النشر' : 'تعذّر');
                },
                child: const Text('احظر صاحبه'),
              ),
            if (tab == 0 && by.isNotEmpty)
              TextButton(
                onPressed: () {
                  Cloud.i.muteReporter(by, true);
                  toast(context, 'لن تظهر بلاغاته هنا بعد الآن');
                  setState(() {});
                },
                child: const Text('احظر بلاغاته'),
              ),
            if (tab == 1) ...[
              TextButton(
                onPressed: () {
                  Cloud.i.muteReporter(by, false);
                  toast(context, 'عادت بلاغاته إلى القائمة');
                  setState(() {});
                },
                child: const Text('ارفع الحظر عن بلاغاته'),
              ),
              TextButton(
                onPressed: () async {
                  final ok = await Cloud.i.setBanned(by, true);
                  if (context.mounted) toast(context, ok ? 'حُظر المبلِّغ نهائياً' : 'تعذّر');
                },
                child: const Text('احظره نهائياً'),
              ),
            ],
            if (tab != 2) ...[
              TextButton(
                onPressed: () async {
                  await _settleAll(r, 'عولج');
                  reload();
                  if (context.mounted) toast(context, 'عولج، ونُقل إلى الأرشيف');
                },
                child: const Text('عولج'),
              ),
              TextButton(
                onPressed: () async {
                  await _closeAll(r);
                  reload();
                },
                child: const Text('إلى الأرشيف'),
              ),
            ],
            TextButton.icon(
              onPressed: () => _more(context, r, tab),
              icon: const Icon(Icons.more_horiz_rounded, size: 18),
              label: const Text('خيارات أكثر'),
            ),
            if (tab == 2) ...[
              TextButton(
                onPressed: () async {
                  await _closeAll(r, closed: false);
                  reload();
                },
                child: const Text('أعد فتحه'),
              ),
              TextButton(
                onPressed: () async {
                  for (final id in (r['_ids'] as List? ?? ['${r['id']}'])) {
                    await Cloud.i.deleteReport('$id');
                  }
                  reload();
                },
                child: const Text('احذفه نهائياً'),
              ),
            ],
          ]),
        ]),
      ),
    );
  }
}

/// «الشارات وأصحابها»: choose a badge and see everyone who carries it.
class BadgeHoldersScreen extends StatefulWidget {
  const BadgeHoldersScreen({super.key});
  @override
  State<BadgeHoldersScreen> createState() => _BadgeHoldersScreenState();
}

class _BadgeHoldersScreenState extends State<BadgeHoldersScreen> {
  String title = titlePresets.keys.first;
  late Future<List<Doc>> job = Cloud.i.usersWithTitle(title);

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('الشارات وأصحابها')),
        body: ListView(padding: pagePad(context, const EdgeInsets.fromLTRB(16, 8, 16, 40)), children: [
          Text('تمنح الشارة من صفحة القارئ: افتح صفحته ثم «الشارات».', style: TextStyle(height: 1.7, color: C.muted(context))),
          const SizedBox(height: 10),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final t in titlePresets.keys)
              ChoiceChip(
                label: Text(t),
                selected: title == t,
                onSelected: (_) => setState(() {
                  title = t;
                  job = Cloud.i.usersWithTitle(t);
                }),
              ),
          ]),
          const SizedBox(height: 14),
          FutureBuilder<List<Doc>>(
            future: job,
            builder: (context, snap) {
              if (snap.connectionState != ConnectionState.done) return const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()));
              final list = snap.data ?? <Doc>[];
              if (list.isEmpty) return EmptyNote(Icons.workspace_premium_outlined, 'لم تمنح شارة «$title» لأحد بعد.');
              return Column(children: [
                for (final x in list)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: SoftCard(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      onTap: () => push(context, MemberScreen(uid: '${x['id']}', name: '${x['name'] ?? ''}', publicId: '${x['publicId'] ?? ''}')),
                      child: Row(children: [
                        Expanded(child: Text('${x['name'] ?? ''}'.trim().isEmpty ? '${x['publicId'] ?? ''}' : '${x['name']}', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: C.ink(context)))),
                        Text('${x['publicId'] ?? ''}', style: TextStyle(fontSize: 13, color: C.muted(context))),
                      ]),
                    ),
                  ),
              ]);
            },
          ),
        ]),
      );
}

class DevOrdersScreen extends StatelessWidget {
  const DevOrdersScreen({super.key});
  @override
  Widget build(BuildContext context) => _DevList(
        title: 'طلبات تصميم الكتب',
        empty: 'لا طلبات بعد.',
        icon: Icons.auto_stories_outlined,
        load: Cloud.i.orders,
        item: (context, o, reload) => Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: SoftCard(
            padding: const EdgeInsets.all(14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(child: Text('${o['name']} · ${o['publicId']}', style: TextStyle(fontWeight: FontWeight.w700, color: C.ink(context)))),
                Tag('${o['status']}'),
              ]),
              Text(ago(o['at']), style: TextStyle(fontSize: 12, color: C.muted(context))),
              if ('${o['note'] ?? ''}'.isNotEmpty) SelectableText('${o['note']}', style: TextStyle(height: 1.6, color: C.ink(context))),
              Wrap(spacing: 4, children: [
                for (final s in const ['دفع', 'قيد التصميم', 'سُلّم'])
                  TextButton(
                    onPressed: () async {
                      await Cloud.i.setOrderStatus('${o['id']}', s);
                      reload();
                    },
                    child: Text(s),
                  ),
                TextButton(onPressed: () => _openUser(context, '${o['publicId']}'), child: const Text('صفحته')),
              ]),
            ]),
          ),
        ),
      );
}

/// The developer: subscribers, sorted by how they subscribed.
class SubscribersScreen extends StatefulWidget {
  const SubscribersScreen({super.key});
  @override
  State<SubscribersScreen> createState() => _SubscribersScreenState();
}

class _SubscribersScreenState extends State<SubscribersScreen> {
  List<Doc>? now, former, store;
  int tab = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final a = await Cloud.i.subscribers(), b = await Cloud.i.formerSubscribers(), st = await Cloud.i.storeSubscribers();
    if (mounted) {
      setState(() {
        now = a;
        former = b;
        store = st;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final all = now ?? <Doc>[];
    final paid = all.where((u) => u['plusKind'] == 'مدفوع').toList();
    final gift = all.where((u) => u['plusKind'] != 'مدفوع').toList();
    final list = [all, gift, paid, former ?? <Doc>[]][tab];
    Widget stat(String n, String label) => Expanded(
          child: Column(children: [
            Text(n, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: C.accent(context))),
            Text(label, textAlign: TextAlign.center, style: TextStyle(fontSize: 12.5, color: C.muted(context))),
          ]),
        );
    return Scaffold(
      appBar: AppBar(title: const Text('المشتركون'), actions: [IconButton(onPressed: _load, icon: const Icon(Icons.refresh_rounded))]),
      body: !Cloud.i.isDev
          ? const EmptyNote(Icons.lock_outline_rounded, 'ادخل بحساب المطوّر من «صفحتك الشخصية» لتظهر القائمة.')
          : now == null
              ? const Center(child: CircularProgressIndicator())
              : ListView(padding: pagePad(context, const EdgeInsets.fromLTRB(16, 0, 16, 40)), children: [
                  SoftCard(
                    child: Row(children: [
                      stat(Ar.num(all.length), 'كل المشتركين'),
                      stat(Ar.num(gift.length), 'هدية منك'),
                      stat(Ar.num(paid.length), 'بالمال'),
                      stat(Ar.num((former ?? []).length), 'انتهى اشتراكهم'),
                    ]),
                  ),
                  const SizedBox(height: 10),
                  _StoreSubs(list: store ?? const []),
                  const SizedBox(height: 14),
                  Text('الهدايا والاشتراك اليدوي', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: C.accent(context))),
                  const SizedBox(height: 6),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: SegmentedButton<int>(
                      showSelectedIcon: false,
                      segments: const [
                        ButtonSegment(value: 0, label: Text('الكل')),
                        ButtonSegment(value: 1, label: Text('هدية منك')),
                        ButtonSegment(value: 2, label: Text('بالمال')),
                        ButtonSegment(value: 3, label: Text('انتهى')),
                      ],
                      selected: {tab},
                      onSelectionChanged: (v) => setState(() => tab = v.first),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text('لتضيف مشتركاً: افتح صفحته (من رسائله، أو ابحث برقمه في «من أتابعهم») ثم اضغط «اشتراك هدية منّي» أو «اشتراك مدفوع». ولإلغائه اضغط «ألغِ اشتراكه» في صفحته.',
                      style: TextStyle(color: C.muted(context), height: 1.6)),
                  const SizedBox(height: 10),
                  if (list.isEmpty) const EmptyNote(Icons.workspace_premium_outlined, 'لا أحد في هذه القائمة.'),
                  for (final u in list)
                    _row(
                      context,
                      Icons.workspace_premium_outlined,
                      '${u['name']} · ${u['publicId']}',
                      tab == 3
                          ? 'انتهى اشتراكه ${ago(u['plusEnded'])} · كان ${u['plusKind'] ?? 'هدية'}'
                          : '${u['plusKind'] ?? 'هدية'} · اشترك ${ago(u['plusAt'])} · آخر دخول: ${u['lastDay'] == Store.today ? 'اليوم' : 'قبل ${Ar.num(Store.today - _n(u['lastDay']))} يوماً'}',
                      () async {
                        await Navigator.of(context).push(MaterialPageRoute(builder: (_) => UserScreen(user: u)));
                        _load();
                      },
                    ),
                ]),
    );
  }
}

class StatsScreen extends StatefulWidget {
  const StatsScreen({super.key});
  @override
  State<StatsScreen> createState() => _StatsScreenState();
}

String _dateOf(dynamic ms) {
  if (ms is! num) return '';
  final d = DateTime.fromMillisecondsSinceEpoch(ms.toInt());
  return '${Ar.num(d.year)}/${Ar.num(d.month)}/${Ar.num(d.day)}';
}

/// When the reader was last seen: the exact time when known, otherwise the day.
String _lastSeen(Doc u) {
  if (u['lastAt'] is num) return ago(u['lastAt']);
  final d = u['lastDay'];
  if (d is! num) return 'غير معروف';
  final n = Store.today - d.toInt();
  return n <= 0 ? 'اليوم' : 'قبل ${Ar.num(n)} يوماً';
}

class _StatsScreenState extends State<StatsScreen> {
  late final Future<List<int>?> job = Cloud.i.stats();
  // 0 = newest first, 1 = last seen, 2 = most distinguished
  int tab = 0;
  int limit = 100;
  List<Doc>? people;

  static const _fields = ['joined', 'lastDay', 'points'];

  /// Readers the developer already welcomed (remembered on this phone).
  Set<String> _welcomed = {};

  @override
  void initState() {
    super.initState();
    _load();
    SharedPreferences.getInstance().then((p) {
      if (mounted) setState(() => _welcomed = (p.getStringList('welcomed') ?? []).toSet());
    });
  }

  /// «رحّب بالعضو الجديد»: a welcome that lands in his messages from the developer.
  Future<void> _welcome(Doc u) async {
    final id = '${u['uid'] ?? u['id']}';
    final ok = await Cloud.i.inboxSend(id, 'أهلاً بك يا ${u['name'] ?? ''} في «منتقيات الشعر». يسعدنا انضمامك، وإن احتجت شيئاً فاكتب لنا هنا.');
    if (!mounted) return;
    if (!ok) {
      toast(context, 'تعذّر الإرسال');
      return;
    }
    setState(() => _welcomed = {..._welcomed, id});
    (await SharedPreferences.getInstance()).setStringList('welcomed', _welcomed.toList());
    if (mounted) toast(context, 'وصله ترحيبك في «راسلنا»');
  }

  Future<void> _load() async {
    setState(() => people = null);
    var l = await Cloud.i.members(_fields[tab], limit: limit);
    if (tab == 1) {
      // inside one day, the exact last visit decides
      l = [...l]..sort((a, b) {
          final c = _n(b['lastDay']).compareTo(_n(a['lastDay']));
          return c != 0 ? c : _n(b['lastAt']).compareTo(_n(a['lastAt']));
        });
    }
    if (mounted) setState(() => people = l);
  }

  /// Why a reader counts as distinguished: how much he takes part.
  String _why(Doc u) {
    final parts = <String>[
      'نقاط ${Ar.num(_n(u['points']))}',
      if (_n(u['days']) > 0) '${Ar.num(_n(u['days']))} يوماً',
      if (_n(u['streak']) > 1) 'تتابع ${Ar.num(_n(u['streak']))}',
      if (_n(u['memo']) > 0) 'حفظ ${Ar.num(_n(u['memo']))}',
      if (_n(u['likes']) > 0) 'إعجابات ${Ar.num(_n(u['likes']))}',
      if (_n(u['poets']) > 0) 'شعراء ${Ar.num(_n(u['poets']))}',
    ];
    return parts.join(' · ');
  }

  Widget _stat(BuildContext context, String label, int v) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(children: [
          Expanded(child: Text(label, style: TextStyle(fontSize: 16, color: C.ink(context)))),
          Text(Ar.num(v), style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: C.accent(context))),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final list = people;
    return Scaffold(
      appBar: AppBar(title: const Text('الإحصائيات'), actions: [IconButton(onPressed: _load, icon: const Icon(Icons.refresh_rounded))]),
      body: ListView(padding: pagePad(context, const EdgeInsets.fromLTRB(16, 0, 16, 140)), children: [
        FutureBuilder<(int, int, int)?>(
          future: Device.downloads(),
          builder: (context, snap) {
            final d = snap.data;
            return SoftCard(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('تحميلات ملف التطبيق (APK)', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: C.ink(context))),
                const SizedBox(height: 8),
                if (snap.connectionState != ConnectionState.done)
                  const LinearProgressIndicator()
                else if (d == null)
                  Text('تظهر في تطبيق الجوال (لا في الموقع)، وتحتاج اتصالاً بالإنترنت.', style: TextStyle(color: C.muted(context)))
                else ...[
                  Text('كل التحميلات: ${Ar.num(d.$1)}', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: C.accent(context))),
                  Text('تحميلات آخر نسخة (${Ar.num(d.$3)}): ${Ar.num(d.$2)}', style: TextStyle(color: C.ink(context))),
                ],
              ]),
            );
          },
        ),
        const SizedBox(height: 10),
        SoftCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('أصحاب الحسابات', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: C.ink(context))),
            const SizedBox(height: 6),
            FutureBuilder<List<int>?>(
              future: job,
              builder: (context, snap) {
                if (snap.connectionState != ConnectionState.done) return const LinearProgressIndicator();
                final v = snap.data;
                if (v == null) return Text('ادخل بحساب المطوّر من «صفحتك الشخصية» لتظهر الأرقام.', style: TextStyle(color: C.muted(context)));
                int at(int i) => i < v.length ? v[i] : 0;
                return Column(children: [
                  _stat(context, 'كل من سجّل', at(0)),
                  const Divider(height: 14),
                  _stat(context, 'دخلوا اليوم', at(1)),
                  _stat(context, 'دخلوا هذا الأسبوع', at(2)),
                  _stat(context, 'دخلوا آخر ٣٠ يوماً', at(5)),
                  const Divider(height: 14),
                  _stat(context, 'سجّلوا اليوم', at(6)),
                  _stat(context, 'سجّلوا هذا الأسبوع', at(3)),
                  _stat(context, 'سجّلوا آخر ٣٠ يوماً', at(7)),
                  const Divider(height: 14),
                  _stat(context, 'المشتركون', at(4)),
                ]);
              },
            ),
            const SizedBox(height: 6),
            Text('تُحسب ممن دخل بحسابه فقط. الزوّار بلا حساب لا يُعدّون هنا.', style: TextStyle(color: C.muted(context), height: 1.6)),
          ]),
        ),
        if (Cloud.i.isDev) ...[
          const SizedBox(height: 14),
          Text('المسجّلون', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w700, color: C.ink(context))),
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: SegmentedButton<int>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(value: 0, label: Text('الأحدث تسجيلاً')),
                ButtonSegment(value: 1, label: Text('آخر اتصال')),
                ButtonSegment(value: 2, label: Text('المتميزون')),
              ],
              selected: {tab},
              onSelectionChanged: (v) {
                tab = v.first;
                limit = 100;
                _load();
              },
            ),
          ),
          const SizedBox(height: 6),
          Text(
            tab == 0
                ? 'من سجّل حديثاً أولاً، مع تاريخ تسجيله.'
                : tab == 1
                    ? 'من دخل قبل قليل أولاً، ومتى كان آخر اتصال له.'
                    : 'مرتّبون بنقاطهم، والمتميز هو الأكثر مشاركة: نقاط وأياماً وحفظاً وإعجابات.',
            style: TextStyle(color: C.muted(context), height: 1.6),
          ),
          const SizedBox(height: 10),
          if (list == null)
            const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()))
          else if (list.isEmpty)
            const EmptyNote(Icons.people_outline_rounded, 'لا أحد في هذه القائمة بعد.')
          else ...[
            for (var i = 0; i < list.length; i++) ...[
              if (tab == 0 && !_welcomed.contains('${list[i]['uid'] ?? list[i]['id']}') && Store.today - _n(list[i]['joinedDay']) <= 7)
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: TextButton.icon(
                    style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
                    onPressed: () => _welcome(list[i]),
                    icon: const Icon(Icons.waving_hand_outlined, size: 18),
                    label: Text('رحّب بـ${list[i]['name'] ?? 'العضو الجديد'}'),
                  ),
                ),
              _member(
                context,
                list[i],
                tab == 2 && i < 10 && _n(list[i]['points']) > 0 ? Icons.military_tech_rounded : (Cloud.isPlus(list[i]) ? Icons.workspace_premium_outlined : Icons.person_outline_rounded),
                '${tab == 2 ? '${Ar.num(i + 1)}. ' : ''}${list[i]['name'] ?? ''} · ${list[i]['publicId'] ?? ''}${tab == 2 && i < 10 && _n(list[i]['points']) > 0 ? ' · متميز' : ''}',
                _why(list[i]),
                () async {
                  await Navigator.of(context).push(MaterialPageRoute(builder: (_) => UserScreen(user: list[i])));
                },
              ),
            ],
            if (list.length >= limit)
              Center(
                child: TextButton.icon(
                  onPressed: () {
                    limit += 100;
                    _load();
                  },
                  icon: const Icon(Icons.expand_more_rounded),
                  label: const Text('عرض المزيد'),
                ),
              ),
          ],
        ],
      ]),
    );
  }
}

/// The members this reader blocked, with a button to let each one back.
class BlockedUsersScreen extends StatelessWidget {
  const BlockedUsersScreen({super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Cloud.i,
        builder: (context, _) {
          final b = Cloud.i.blocked;
          return Scaffold(
            appBar: AppBar(title: const Text('المحجوبون')),
            body: b.isEmpty
                ? const EmptyNote(Icons.block_rounded, 'لم تحجب أحداً.')
                : ListView(padding: pagePad(context, const EdgeInsets.fromLTRB(16, 0, 16, 140)), children: [
                    Text('لا ترى رسائلهم في المنتدى ولا اقتباساتهم ولا قصائدهم. ارفع الحجب لتراها من جديد.', style: TextStyle(color: C.muted(context), height: 1.6)),
                    const SizedBox(height: 10),
                    for (final e in b.entries)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: SoftCard(
                          padding: const EdgeInsets.all(12),
                          child: Row(children: [
                            const RoundIcon(Icons.person_off_outlined, size: 44),
                            const SizedBox(width: 12),
                            Expanded(child: Text(e.value.isEmpty ? 'قارئ' : e.value, style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w700, color: C.ink(context)))),
                            OutlinedButton(onPressed: () => Cloud.i.unblockUser(e.key), child: const Text('ارفع الحجب')),
                          ]),
                        ),
                      ),
                  ]),
          );
        },
      );
}

/// Shown instead of the app when the developer banned this phone.
class BlockedScreen extends StatelessWidget {
  const BlockedScreen({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              const Icon(Icons.block_rounded, size: 64, color: Color(0xFFB3261E)),
              const SizedBox(height: 14),
              const Text('حُظر هذا الجهاز من «منتقيات الشعر»', textAlign: TextAlign.center, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              Text('إن رأيت أن الحظر خطأ فراسل المطوّر في تيليجرام: t.me/alhsaar4', textAlign: TextAlign.center, style: TextStyle(height: 1.7, color: C.muted(context))),
            ]),
          ),
        ),
      );
}


/// Opens the conversation a logged reply belongs to.
class _ThreadLoader extends StatelessWidget {
  final String id;
  final bool private;
  const _ThreadLoader({required this.id, this.private = false});
  @override
  Widget build(BuildContext context) => FutureBuilder<List<Doc>>(
        future: Cloud.i.threadOf(id, private: private),
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) return const Scaffold(body: Center(child: CircularProgressIndicator()));
          final l = snap.data ?? const <Doc>[];
          if (l.isEmpty) {
            return Scaffold(appBar: AppBar(), body: const EmptyNote(Icons.forum_outlined, 'لم أجد هذه المحادثة: لعلها حُذفت، أو ليست لك صلاحية رسائل القرّاء.'));
          }
          return DevChatScreen(msgs: l);
        },
      );
}


/// Subscribers through Apple and Google: who, monthly or yearly, since when, until when, still on or ended.
class _StoreSubs extends StatefulWidget {
  final List<Doc> list;
  const _StoreSubs({required this.list});
  @override
  State<_StoreSubs> createState() => _StoreSubsState();
}

class _StoreSubsState extends State<_StoreSubs> {
  int tab = 0; // 0 on now, 1 monthly, 2 yearly, 3 ended
  static int _n(Object? v) => v is num ? v.toInt() : 0;
  static Map _p(Doc u) => u['paid'] is Map ? u['paid'] as Map : const {};
  static bool _year(Doc u) => '${_p(u)['plan'] ?? ''}'.contains('year') || _n(_p(u)['until']) - _n(_p(u)['at']) > 60 * 86400000;
  static bool _ios(Doc u) => '${_p(u)['store'] ?? ''}' == 'apple' || '${_p(u)['store'] ?? ''}'.contains('ios');

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now().millisecondsSinceEpoch;
    final all = widget.list;
    final on = [for (final u in all) if (_n(_p(u)['until']) > now) u];
    final off = [for (final u in all) if (_n(_p(u)['until']) <= now) u];
    final monthly = [for (final u in on) if (!_year(u)) u];
    final yearly = [for (final u in on) if (_year(u)) u];
    final ios = on.where(_ios).length;
    final week = all.where((u) => now - _n(_p(u)['since'] ?? _p(u)['at']) < 7 * 86400000).length;
    // What the stores keep: 15% for small developers and for subscriptions; the rest reaches you.
    final gross = monthly.length * 1.99 + yearly.length * 11.99 / 12;
    final net = gross * 0.85;
    final list = [on, monthly, yearly, off][tab];
    Widget stat(String n, String label, [Color? c]) => Expanded(
          child: Column(children: [
            Text(n, style: TextStyle(fontSize: 21, fontWeight: FontWeight.w800, color: c ?? C.accent(context))),
            Text(label, textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: C.muted(context))),
          ]),
        );
    String day(Object? ms) {
      if (ms is! num) return '—';
      final d = DateTime.fromMillisecondsSinceEpoch(ms.toInt());
      return '${Ar.num(d.year)}/${Ar.num(d.month)}/${Ar.num(d.day)}';
    }

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text('اشتراكات المتجر (أبل وجوجل)', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: C.accent(context))),
      const SizedBox(height: 6),
      SoftCard(
        child: Column(children: [
          Row(children: [
            stat(Ar.num(on.length), 'مشترك الآن', const Color(0xFF2F6B4F)),
            stat(Ar.num(monthly.length), 'شهري'),
            stat(Ar.num(yearly.length), 'سنوي'),
            stat(Ar.num(off.length), 'انتهى', const Color(0xFFB3261E)),
          ]),
          const SizedBox(height: 10),
          Row(children: [
            stat(Ar.num(ios), 'من الآيفون'),
            stat(Ar.num(on.length - ios), 'من أندرويد'),
            stat(Ar.num(week), 'جديد هذا الأسبوع'),
            stat('${net.toStringAsFixed(2)} \$', 'يصلك في الشهر تقريباً', const Color(0xFF2F6B4F)),
          ]),
        ]),
      ),
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Text('الرقم الأخير تقدير بعد عمولة المتجر (١٥٪)، قبل الضرائب. والدقيق في App Store Connect وPlay Console.',
            style: TextStyle(fontSize: 12.5, height: 1.5, color: C.muted(context))),
      ),
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: SegmentedButton<int>(
          showSelectedIcon: false,
          segments: [
            ButtonSegment(value: 0, label: Text('الآن ${Ar.num(on.length)}')),
            ButtonSegment(value: 1, label: Text('شهري ${Ar.num(monthly.length)}')),
            ButtonSegment(value: 2, label: Text('سنوي ${Ar.num(yearly.length)}')),
            ButtonSegment(value: 3, label: Text('انتهى ${Ar.num(off.length)}')),
          ],
          selected: {tab},
          onSelectionChanged: (v) => setState(() => tab = v.first),
        ),
      ),
      const SizedBox(height: 8),
      if (list.isEmpty) Padding(padding: const EdgeInsets.all(20), child: Text('لا أحد هنا بعد.', textAlign: TextAlign.center, style: TextStyle(color: C.muted(context)))),
      for (final u in list)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: SoftCard(
            padding: const EdgeInsets.all(12),
            onTap: () => push(context, UserScreen(user: u)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Icon(_ios(u) ? Icons.phone_iphone_rounded : Icons.android_rounded, color: C.accent(context)),
                const SizedBox(width: 8),
                Expanded(child: Text('${u['name'] ?? 'بلا اسم'}${'${u['publicId'] ?? ''}'.isEmpty ? '' : ' · ${u['publicId']}'}', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: C.ink(context)))),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
                  decoration: BoxDecoration(color: _year(u) ? const Color(0xFF8C4A2F) : const Color(0xFF2F6B4F), borderRadius: BorderRadius.circular(20)),
                  child: Text(_year(u) ? 'سنوي' : 'شهري', style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: Colors.white)),
                ),
              ]),
              const SizedBox(height: 6),
              Text(
                [
                  'من ${_ios(u) ? 'متجر أبل' : 'متجر جوجل'} · ${_year(u) ? '١١٫٩٩ \$ في السنة' : '١٫٩٩ \$ في الشهر'}',
                  'أول اشتراك: ${day(_p(u)['since'] ?? _p(u)['at'])} · آخر تجديد: ${day(_p(u)['at'])}',
                  _n(_p(u)['until']) > now ? 'ينتهي أو يتجدد: ${day(_p(u)['until'])}' : 'انتهى: ${day(_p(u)['until'])}',
                  if ('${u['email'] ?? ''}'.isNotEmpty) 'البريد: ${u['email']}',
                ].join('\n'),
                style: TextStyle(fontSize: 13.5, height: 1.6, color: C.muted(context)),
              ),
            ]),
          ),
        ),
    ]);
  }
}
