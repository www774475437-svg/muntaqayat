import 'newstuff.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:share_plus/share_plus.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data.dart';
import '../main.dart';
import '../ui.dart';
import 'about.dart';
import 'lists.dart';
import 'plus.dart';
import 'poem.dart';
import 'qawafi.dart' show MemberScreen;
import 'social.dart';
import 'today.dart';
import '../services/cloud.dart';
import '../services/device.dart';


class AccountScreen extends StatelessWidget {
  const AccountScreen({super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: Listenable.merge([Store.i, Cloud.i]), builder: (context, _) => _build(context));

  Widget _build(BuildContext context) {
    final s = Store.i;
    final liked = Library.poems.where((p) => s.liked(p.id)).toList();
    return SafeArea(
      bottom: false,
      child: ListView(padding: pagePad(context, const EdgeInsets.fromLTRB(16, 20, 16, 130)), children: [
        Row(children: [
          const RoundIcon(Icons.person_rounded, size: 64),
          const SizedBox(width: 14),
          Expanded(child: Text('مكتبتك على هذا الجهاز', style: TextStyle(fontSize: 21, fontWeight: FontWeight.w700, color: C.ink(context)))),
        ]),
        const SizedBox(height: 18),
        SoftCard(
          child: Column(children: [
            Row(children: [
              _stat(context, Ar.num(liked.length), 'إعجاب'),
              _stat(context, Ar.num(s.reads.length), 'مقطعاً قرأته'),
              _stat(context, Ar.num(s.days.length), 'يوماً'),
            ]),
            const SizedBox(height: 14),
            Text(Cloud.i.signedIn ? 'أنت داخل باسم «${Cloud.i.name}». رقمك الشخصي: ${Cloud.i.publicId}\nفي صفحتك الشخصية: ديوانك واقتباساتك وإنجازاتك ومتابعوك وتسجيل الخروج.' : 'ادخل بحسابك ليكون لك رقم شخصي، فتنشر الاقتباسات وتدخل لوحة الصدارة ويصلك اختبار معلّمك.',
                style: TextStyle(fontSize: 15, color: C.muted(context), height: 1.6)),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14)),
                onPressed: () => Cloud.i.signedIn
                    ? push(context, MemberScreen(uid: Cloud.i.uid, name: Cloud.i.name, publicId: Cloud.i.publicId))
                    : needAccount(context),
                icon: Icon(Cloud.i.signedIn ? Icons.badge_outlined : Icons.login_rounded),
                label: Text(Cloud.i.signedIn ? 'صفحتك الشخصية' : Cloud.signInLabel,
                    style: TextStyle(fontSize: Cloud.i.signedIn ? 16 : 19, fontWeight: Cloud.i.signedIn ? FontWeight.normal : FontWeight.bold)),
              ),
            ),
          ]),
        ),
        if (s.developer) ...[
          const SizedBox(height: 14),
          const DevTopCard(),
        ],
        const SizedBox(height: 14),
        _group(context, [
          _tile(context, Icons.format_quote_rounded, 'الاقتباسات', '', () => push(context, const QuotesScreen())),
          _tile(context, Icons.school_outlined, 'خانة المعلّم', s.teacher ? 'مفعّلة' : '', () => push(context, const TeacherScreen())),
          _tile(context, Icons.assignment_outlined, 'اختباراتي', '', () => push(context, const StudentTestsScreen())),
        ]),
        const SizedBox(height: 14),
        _group(context, [
          _tile(context, Icons.thumb_up_alt_outlined, 'ما أعجبك', Ar.selections(liked.length),
              () => openList(context, 'ما أعجبك', liked)),
          _tile(context, Icons.history_rounded, 'سجلّ قراءتي', Store.i.isNew('readlog') ? 'جديد' : Ar.num(s.readLog.length), () => push(context, const ReadLogScreen())),
          _tile(context, Icons.folder_copy_outlined, 'مجموعاتي', Ar.num(s.collections.length), () => push(context, const CollectionsScreen())),
          _tile(context, Icons.people_outline_rounded, 'شعراؤك', '${Ar.num(s.followed.length)} شعراء', () => push(context, const FollowedScreen())),
        ]),
        const SizedBox(height: 14),
        _group(context, [
          if (Store.i.plusOn || Store.plusUser)
            _tile(context, Icons.workspace_premium_outlined, 'منتقيات+', 'الشروح والكتاب باسمك',
                () => Navigator.of(context).push(MaterialPageRoute(fullscreenDialog: true, builder: (_) => const PlusScreen()))),
          _tile(context, Icons.lightbulb_outline_rounded, 'اقترح بيتاً أو قصيدة', '', () => suggest(context, 'اقتراح بيت أو قصيدة:\n')),
          _tile(context, Icons.mark_email_unread_outlined, 'راسلنا', s.plusVisible ? 'ثلاث رسائل في اليوم، وعشرون للمشتركين' : '', () => push(context, const MessageDevScreen())),
          // Moderators the developer added: their own way into the pages they were given.
          if (!Cloud.i.isDev && (Cloud.i.can('حظر') || Cloud.i.can('بلاغات')))
            _tile(context, Icons.flag_outlined, 'البلاغات', 'ما بلّغ عنه القرّاء', () => push(context, const DevReportsScreen())),
          if (!Cloud.i.isDev && (Cloud.i.can('رسائل') || Cloud.i.can('تصحيح')))
            _tile(context, Icons.rule_rounded, Cloud.i.can('رسائل') ? 'رسائل القرّاء' : 'التصحيح', Cloud.i.can('رسائل') ? 'رسائلهم واقتراحاتهم وتصحيحاتهم' : 'ما اقترحه القرّاء من تصحيح', () => push(context, const DevMessagesScreen())),
          if (!Store.i.developer && Cloud.i.modCan('إخفاء'))
            _tile(context, Icons.inventory_2_outlined, 'المخفيات', 'ما أُخفي عن القرّاء، وإرجاعه', () => push(context, const HiddenScreen())),
          if (!Cloud.i.isDev && Cloud.i.isStaff)
            _tile(context, Icons.assignment_ind_outlined, 'سجلّي', 'ما صنعتَه مشرفاً، وما أرجعه المطوّر ولماذا', () => push(context, const ModLogScreen(mine: true))),
          if (!Cloud.i.isDev && Cloud.i.can('سجلّ المشرفين'))
            _tile(context, Icons.history_rounded, 'سجلّ المشرفين', 'ما صنعه المشرفون، واضغط السطر لتفتح ما عُدّل', () => push(context, const ModLogScreen())),
          if (!Cloud.i.isDev && Cloud.i.can('حظر'))
            _tile(context, Icons.gpp_bad_outlined, 'المخالفون', 'المحظورون والموقوفون والمنذَرون', () => push(context, const ModerationScreen())),
        ]),
        const SizedBox(height: 14),
        _group(context, [
          _tile(context, Icons.settings_outlined, 'الإعدادات', 'المظهر والخط والتشكيل', () => push(context, const SettingsScreen())),
          if (s.developer)
            _tile(context, Icons.fact_check_outlined, 'قائمة المراجعة (للمطوّر)',
                'بقي ${Ar.num(Library.poems.where((p) => !s.isReviewed(p.id)).length)}', () => push(context, const ReviewScreen())),
        ]),
      ]),
    );
  }

  Widget _stat(BuildContext context, String n, String label) => Expanded(
        child: Column(children: [
          Text(n, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: C.accent(context))),
          Text(label, style: TextStyle(fontSize: 13.5, color: C.muted(context))),
        ]),
      );
}

Widget _group(BuildContext context, List<Widget> tiles) => Container(
      decoration: BoxDecoration(color: C.card(context), borderRadius: BorderRadius.circular(26), border: Border.all(color: C.line(context))),
      child: Column(children: [
        for (var i = 0; i < tiles.length; i++) ...[
          if (i > 0) Divider(height: 1, indent: 80, endIndent: 18, color: C.line(context)),
          tiles[i],
        ],
      ]),
    );

Widget _tile(BuildContext context, IconData icon, String title, String trailing, VoidCallback onTap) => InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(children: [
          RoundIcon(icon, size: 50),
          const SizedBox(width: 14),
          // A long note goes under the title, so the title never breaks into a letter per line.
          if (trailing.length > 14)
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: C.ink(context))),
              const SizedBox(height: 2),
              Text(trailing, style: TextStyle(fontSize: 13.5, height: 1.4, color: C.muted(context))),
            ]))
          else ...[
            Expanded(child: Text(title, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: C.ink(context)))),
            if (trailing.isNotEmpty) Text(trailing, style: TextStyle(fontSize: 14, color: C.muted(context))),
          ],
          Icon(Icons.chevron_left_rounded, color: C.muted(context)),
        ]),
      ),
    );

/// «خانة المطوّر» at the top of «حسابك», for the developer only: today's numbers at a glance.
class DevTopCard extends StatefulWidget {
  const DevTopCard({super.key});
  @override
  State<DevTopCard> createState() => _DevTopCardState();
}

class _DevTopCardState extends State<DevTopCard> {
  late Future<(int, int)?> job = Cloud.i.todayCounts();
  static const green = Color(0xFF2F6B4F), orange = Color(0xFFD9541E);

  Widget _num(String n, String label, Color color) => Expanded(
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14)),
          child: Column(children: [
            Text(n, style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: color)),
            Text(label, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: color)),
          ]),
        ),
      );

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Material(
          borderRadius: BorderRadius.circular(22),
          clipBehavior: Clip.antiAlias,
          child: Ink(
            decoration: const BoxDecoration(gradient: LinearGradient(colors: [Color(0xFF6B3A24), Color(0xFF8C4A2F)], begin: Alignment.topRight, end: Alignment.bottomLeft)),
            child: InkWell(
              onTap: () => push(context, const DeveloperHub()),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    const Icon(Icons.admin_panel_settings_rounded, color: Colors.white, size: 30),
                    const SizedBox(width: 10),
                    const Expanded(child: Text('خانة المطوّر', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: Colors.white))),
                    IconButton(
                      tooltip: 'حدّث الأرقام',
                      onPressed: () => setState(() => job = Cloud.i.todayCounts(fresh: true)),
                      icon: const Icon(Icons.refresh_rounded, color: Colors.white),
                    ),
                    const Icon(Icons.chevron_left_rounded, color: Colors.white),
                  ]),
                  const SizedBox(height: 10),
                  FutureBuilder<(int, int)?>(
                    future: job,
                    builder: (context, snap) {
                      final d = snap.data;
                      final wait = snap.connectionState != ConnectionState.done;
                      return Row(children: [
                        _num(wait ? '…' : (d == null ? '—' : Ar.num(d.$1)), 'اتصلوا اليوم', green),
                        const SizedBox(width: 10),
                        _num(wait ? '…' : (d == null ? '—' : Ar.num(d.$2)), 'سجّلوا اليوم', orange),
                      ]);
                    },
                  ),
                  const SizedBox(height: 8),
                  const Text('الإحصائيات والمشرفون والرسائل وكل أدواتك', style: TextStyle(fontSize: 13, color: Color(0xDDFFFFFF))),
                ]),
              ),
            ),
          ),
        ),
      );
}

class CollectionsScreen extends StatelessWidget {
  const CollectionsScreen({super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Store.i,
        builder: (context, _) {
          final cols = Store.i.collections;
          return Scaffold(
            appBar: AppBar(title: const Text('مجموعاتي')),
            floatingActionButton: FloatingActionButton.extended(
              onPressed: () async {
                final n = await askName(context, 'مجموعة جديدة', 'مثلاً: للحفظ');
                if (n == null) return;
                if (!Store.i.canCreateCollection) {
                  if (context.mounted) toast(context, Store.i.plusVisible ? 'المجاني مجموعتان، وفي كل واحدة ٦٠٠ مقطع. المشترك بلا حد.' : 'الحد مجموعتان، وفي كل واحدة ٦٠٠ مقطع.');
                  return;
                }
                Store.i.createCollection(n);
              },
              icon: const Icon(Icons.add_rounded),
              label: const Text('مجموعة جديدة'),
            ),
            body: cols.isEmpty
                ? const EmptyNote(Icons.folder_open_rounded, 'أنشئ مجموعة، ثم احفظ فيها الأبيات من زر «…» في صفحة المقطع.')
                : ListView(padding: pagePad(context, const EdgeInsets.fromLTRB(16, 0, 16, 100)), children: [
                    for (final e in cols.entries)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: SoftCard(
                          onTap: () => openList(context, e.key, [for (final id in e.value) if (Library.byId[id] != null) Library.byId[id]!]),
                          child: Row(children: [
                            const RoundIcon(Icons.folder_rounded, size: 48),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Text(e.key, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: C.ink(context))),
                                Text(Ar.selections(e.value.length), style: TextStyle(color: C.muted(context))),
                              ]),
                            ),
                            IconButton(
                              tooltip: 'شارك المجموعة',
                              icon: const Icon(Icons.ios_share_rounded),
                              onPressed: () {
                                final poems = [for (final id in e.value) if (Library.byId[id] != null) Library.byId[id]!];
                                if (poems.isEmpty) {
                                  toast(context, 'المجموعة فارغة');
                                  return;
                                }
                                Share.share('${e.key}\n\n${[for (final p in poems) '${[for (final l in p.shown) l.join('\n')].join('\n')}\n— ${p.poet}'].join('\n\n')}\n\nمن تطبيق «منتقيات الشعر»\n$siteUrl');
                              },
                            ),
                            IconButton(
                              icon: const Icon(Icons.delete_outline_rounded),
                              onPressed: () async {
                                final ok = await showDialog<bool>(
                                  context: context,
                                  builder: (c) => AlertDialog(
                                    title: Text('حذف «${e.key}»؟'),
                                    actions: [
                                      TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('إلغاء')),
                                      FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('حذف')),
                                    ],
                                  ),
                                );
                                if (ok == true) Store.i.deleteCollection(e.key);
                              },
                            ),
                          ]),
                        ),
                      ),
                  ]),
          );
        },
      );
}

class FollowedScreen extends StatelessWidget {
  const FollowedScreen({super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Store.i,
        builder: (context, _) {
          final list = Library.namedPoets.where((p) => Store.i.follows(p.name)).toList();
          return Scaffold(
            appBar: AppBar(title: const Text('شعراؤك')),
            body: list.isEmpty
                ? const EmptyNote(Icons.people_outline_rounded, 'افتح صفحة شاعر واضغط «أضِف إلى شعراؤك».')
                : ListView(children: [
                    for (final p in list)
                      ListTile(
                        leading: Avatar(p.initial, size: 44),
                        title: Text(p.name),
                        subtitle: Text([if (p.era.isNotEmpty) p.era, Ar.selections(p.count)].join(' · ')),
                        onTap: () => openPoet(context, p.name),
                      ),
                  ]),
          );
        },
      );
}

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});
  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  int taps = 0;

  /// Fifteen taps on the version line. With the developer's account signed in his tools
  /// appear; with any other account, or none, nothing happens and nothing is said.
  void _unlock() {
    if (!Cloud.i.isDev) return;
    Store.i.setDeveloper(true);
    toast(context, 'فُتحت خانة المطوّر في «حسابك»');
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Store.i,
        builder: (context, _) {
          final s = Store.i;
          return Scaffold(
            appBar: AppBar(title: const Text('الإعدادات')),
            body: ListView(padding: pagePad(context, const EdgeInsets.fromLTRB(16, 0, 16, 40)), children: [
              Text('المظهر', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: C.ink(context))),
              const SizedBox(height: 8),
              SegmentedButton<int>(
                segments: const [
                  ButtonSegment(value: 0, label: Text('حسب الجهاز')),
                  ButtonSegment(value: 1, label: Text('فاتح')),
                  ButtonSegment(value: 2, label: Text('ليلي')),
                ],
                selected: {s.themeMode},
                onSelectionChanged: (v) => s.setTheme(v.first),
              ),
              // With the subscription hidden, a reader who is not a subscriber sees no locked colours at all.
              if (s.plusVisible) ...[
              const SizedBox(height: 22),
              Text('لون التطبيق', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: C.ink(context))),
              if (!Store.plusUser) ...[
                const SizedBox(height: 4),
                Text('الألوان الأخرى لمشتركي «بلس»', style: TextStyle(fontSize: 13, color: C.muted(context))),
              ],
              const SizedBox(height: 10),
              Wrap(spacing: 10, runSpacing: 10, children: [
                for (final p in Palette.all)
                  InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () {
                      if (p.id != 'default' && !Store.plusUser) {
                        Navigator.of(context).push(MaterialPageRoute(fullscreenDialog: true, builder: (_) => const PlusScreen()));
                        return;
                      }
                      s.setPalette(p.id);
                    },
                    child: Container(
                      width: 104,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: s.palette == p.id ? p.lightAccent : C.line(context), width: s.palette == p.id ? 2 : 0.5),
                      ),
                      child: Column(children: [
                        Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(shape: BoxShape.circle, color: p.darkBg, border: Border.all(color: p.darkAccent, width: 2)),
                        ),
                        const SizedBox(height: 8),
                        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                          Text(p.name, style: TextStyle(fontSize: 14, color: C.ink(context))),
                          if (p.id != 'default' && !Store.plusUser) ...[
                            const SizedBox(width: 4),
                            Icon(Icons.lock_outline_rounded, size: 13, color: C.muted(context)),
                          ],
                        ]),
                      ]),
                    ),
                  ),
              ]),
              ],
              const SizedBox(height: 22),
              Text('حجم خط الأبيات', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: C.ink(context))),
              Slider(value: s.fontScale, min: 0.8, max: 1.5, divisions: 7, onChanged: s.setFontScale),
              SoftCard(
                child: VerseLines(const ['وَما الدَهرُ إِلّا مِن رُواةِ قَلائِدي', 'إِذا قُلتُ شِعراً أَصبَحَ الدَهرُ مُنشِدا'], size: 22),
              ),
              const SizedBox(height: 10),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('إظهار التشكيل', style: TextStyle(fontSize: 17)),
                value: s.tashkeel,
                onChanged: s.setTashkeel,
              ),
              if (!kIsWeb)
                Padding(
                  padding: const EdgeInsets.only(top: 18, bottom: 4),
                  child: Text('التنبيهات', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: C.accent(context))),
                ),
              if (!kIsWeb) ...[
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('بيت الصباح', style: TextStyle(fontSize: 17)),
                  subtitle: Text(s.morning
                      ? 'تنبيه كل يوم الساعة ${Ar.num(s.morningHour)}:${s.morningMinute.toString().padLeft(2, '0')}'
                      : 'تنبيه كل صباح ببيت جميل'),
                  value: s.morning,
                  onChanged: (v) async {
                    s.setMorning(v, s.morningHour, s.morningMinute);
                    await Device.refresh();
                  },
                ),
                if (s.morning)
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: TextButton.icon(
                      icon: const Icon(Icons.schedule_rounded),
                      label: const Text('تغيير الوقت'),
                      onPressed: () async {
                        final t = await showTimePicker(context: context, initialTime: TimeOfDay(hour: s.morningHour, minute: s.morningMinute));
                        if (t == null) return;
                        s.setMorning(true, t.hour, t.minute);
                        await Device.refresh();
                      },
                    ),
                  ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('تذكير بيت الذهب', style: TextStyle(fontSize: 17)),
                  subtitle: Text(s.evening
                      ? 'تذكير كل يوم الساعة ${Ar.num(s.eveningHour)}:${s.eveningMinute.toString().padLeft(2, '0')} إن لم تُنهِ بيت الذهب والأمثال'
                      : 'تذكير يومي ببيت الذهب وأمثال اليوم قبل أن ينتهي اليوم'),
                  value: s.evening,
                  onChanged: (v) async {
                    s.setEvening(v, s.eveningHour, s.eveningMinute);
                    await Device.refresh();
                  },
                ),
                if (s.evening)
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: TextButton.icon(
                      icon: const Icon(Icons.schedule_rounded),
                      label: const Text('تغيير وقت التذكير'),
                      onPressed: () async {
                        final t = await showTimePicker(context: context, initialTime: TimeOfDay(hour: s.eveningHour, minute: s.eveningMinute));
                        if (t == null) return;
                        s.setEvening(true, t.hour, t.minute);
                        await Device.refresh();
                      },
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Text('ولـ«بيت اليوم» على شاشة الجوال: اضغط مطوّلاً على الشاشة الرئيسية ← الأدوات (Widgets) ← منتقيات الشعر.',
                      style: TextStyle(fontSize: 13.5, color: C.muted(context), height: 1.6)),
                ),
              ],
              if (s.developer)
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('وضع المطوّر', style: TextStyle(fontSize: 17)),
                  value: true,
                  onChanged: (_) => s.setDeveloper(false),
                ),
              const Divider(height: 34),
              if (!kIsWeb && const String.fromEnvironment('STORE') != 'play')
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.system_update_rounded),
                  title: const Text('التحقق من وجود تحديث'),
                  onTap: () async {
                    await Device.checkUpdate();
                    if (!context.mounted) return;
                    if (Device.update.value != null) {
                      launchUrl(Uri.parse(apkUrl), mode: LaunchMode.externalApplication);
                    } else {
                      toast(context, 'عندك أحدث نسخة');
                    }
                  },
                ),
              Padding(
                padding: const EdgeInsets.only(top: 18, bottom: 4),
                child: Text('التواصل وعن التطبيق', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: C.accent(context))),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.send_rounded),
                title: const Text('تواصل مع المطوّر'),
                subtitle: const Text('أبو عبد الرحمن أحمد الأثري'),
                onTap: () => launchUrl(Uri.parse('https://t.me/alhsaar4'), mode: LaunchMode.externalApplication),
              ),
              if (rateUrl != null)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.thumb_up_alt_outlined),
                  title: const Text('قيّمنا'),
                  subtitle: const Text('تقييمك يرفع التطبيق في المتجر'),
                  onTap: () => launchUrl(Uri.parse(rateUrl!), mode: LaunchMode.externalApplication),
                ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.info_outline_rounded),
                title: const Text('من نحن'),
                subtitle: const Text('عن التطبيق وغايته'),
                onTap: () => push(context, const AboutScreen()),
              ),
              if (s.plusVisible) ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.lightbulb_rounded),
                title: const Text('إزالة الإضافات'),
                subtitle: const Text('اسم الشاعر وسنة وفاته، والفاصلة والنقطة والريشة عند النسخ'),
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const RemoveMarkScreen())),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.menu_book_rounded),
                title: Text('عن الكتاب: «${Library.book}»'),
                subtitle: Text('جمع وترتيب ${Library.author} — ${Ar.num(Library.poems.length)} مقطعاً في ${Ar.num(Library.chapters.length)} باباً'),
              ),
              const Divider(height: 34),
              const OtherApps(),
              GestureDetector(
                onTap: () {
                  if (s.developer) return;
                  if (++taps >= 15) {
                    taps = 0;
                    _unlock();
                  }
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 18),
                  child: Center(child: Text('منتقيات الشعر — الإصدار $appVersion', style: TextStyle(color: C.muted(context)))),
                ),
              ),
            ]),
          );
        },
      );
}

/// Developer-only list: every selection not yet marked as checked.
class ReviewScreen extends StatefulWidget {
  const ReviewScreen({super.key});
  @override
  State<ReviewScreen> createState() => _ReviewScreenState();
}

class _ReviewScreenState extends State<ReviewScreen> {
  bool flaggedOnly = true;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Store.i,
        builder: (context, _) {
          final all = Library.poems.where((p) => !Store.i.isReviewed(p.id)).toList();
          final list = flaggedOnly ? all.where((p) => p.origFlags.isNotEmpty).toList() : all;
          final done = Library.poems.length - all.length;
          return Scaffold(
            appBar: AppBar(title: const Text('قائمة المراجعة')),
            body: ListView(padding: pagePad(context, const EdgeInsets.fromLTRB(16, 0, 16, 40)), children: [
              Text('تمّ التحقق من ${Ar.num(done)} من ${Ar.num(Library.poems.length)}. افتح المقطع وقارنه بالكتاب، ثم اضغط «تمّ التحقق» فيخرج من القائمة.',
                  style: TextStyle(fontSize: 15, color: C.muted(context), height: 1.6)),
              const SizedBox(height: 10),
              LinearProgressIndicator(value: done / Library.poems.length, minHeight: 6, borderRadius: BorderRadius.circular(4)),
              const SizedBox(height: 10),
              SegmentedButton<bool>(
                segments: [
                  ButtonSegment(value: true, label: Text('المشكوك فيها (${Ar.num(all.where((p) => p.origFlags.isNotEmpty).length)})')),
                  ButtonSegment(value: false, label: Text('الكل (${Ar.num(all.length)})')),
                ],
                selected: {flaggedOnly},
                onSelectionChanged: (v) => setState(() => flaggedOnly = v.first),
              ),
              const SizedBox(height: 10),
              for (final p in list)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(p.firstVerse.first, style: const TextStyle(fontFamily: verseFont, fontSize: 18), maxLines: 1, overflow: TextOverflow.ellipsis),
                  subtitle: Text('صفحة ${Ar.num(p.page)} · ${p.poet}${p.origFlags.isEmpty ? '' : ' · ${p.origFlags.join('، ')}'}'),
                  trailing: const Icon(Icons.chevron_left_rounded),
                  onTap: () => openPoem(context, p),
                ),
            ]),
          );
        },
      );
}
