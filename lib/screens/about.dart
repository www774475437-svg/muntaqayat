import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:in_app_review/in_app_review.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data.dart';
import '../services/cloud.dart';
import '../services/device.dart';
import '../ui.dart';
import 'today.dart' show apkUrl;

/// The version name of this build; kept the same as the one in pubspec.yaml.
const appVersion = '1.7.13';

/// The app's number in Apple's store.
const appStoreId = '6840247268';
const appStoreUrl = 'https://apps.apple.com/app/id$appStoreId';
const playUrl = 'https://play.google.com/store/apps/details?id=com.muntaqayat.muntaqayat';

/// Turns true once the app is public on Google Play; until then nothing sends a reader there.
const playPublic = true;

bool get onIPhone => !kIsWeb && (defaultTargetPlatform == TargetPlatform.iOS || defaultTargetPlatform == TargetPlatform.macOS);
bool get onAndroid => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
bool get _playBuild => const String.fromEnvironment('STORE') == 'play';

/// Where this phone rates the app, or null when its store has no page for it yet.
String? get rateUrl {
  if (onIPhone) return '$appStoreUrl?action=write-review';
  if (onAndroid && playPublic) return playUrl;
  return null;
}

void _open(String url) => launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);

/// Run once after the app opens: the forced update first, then the rating request.
class AppGate {
  static bool _ran = false;

  static Future<void> run(BuildContext context) async {
    if (_ran || kIsWeb) return;
    _ran = true;
    try {
      final c = Cloud.i;
      // A newer build on the developer's own phone ends the old order by itself.
      final f = c.force;
      if (c.isDev && f['on'] == true && Device.build > _min(f)) c.setForce(false, _min(f));
      if (await Force.must()) {
        if (!context.mounted) return;
        await showDialog<void>(context: context, barrierDismissible: false, builder: (_) => const _ForceDialog());
        return;
      }
      await Rate.dayAndAsk();
    } catch (_) {}
  }

  static int _min(Map<String, dynamic> f) => f['min'] is num ? (f['min'] as num).toInt() : 0;
}

/// The forced update. It stays off until the developer switches it on, and it stops
/// a reader only when a newer build is truly there for him to take.
class Force {
  static Future<bool> must() async {
    final c = Cloud.i;
    final f = c.force;
    if (f['on'] != true || c.isDev) return false;
    final min = AppGate._min(f);
    if (Device.build == 0 || min <= 0 || Device.build >= min) return false;
    if (onIPhone) {
      final v = await Device.storeVersion(appStoreId);
      return v != null && newer(v, appVersion);
    }
    // Google Play is not public yet: nobody is stopped there.
    if (_playBuild) return false;
    await Device.checkUpdate();
    return Device.update.value != null;
  }

  /// Is version name [a] above [b]? («1.7.1» above «1.7.0»)
  static bool newer(String a, String b) {
    List<int> p(String s) => s.split('.').map((x) => int.tryParse(x.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0).toList();
    final x = p(a), y = p(b);
    for (var i = 0; i < 4; i++) {
      final m = i < x.length ? x[i] : 0, n = i < y.length ? y[i] : 0;
      if (m != n) return m > n;
    }
    return false;
  }

  static String get updateUrl => onIPhone ? appStoreUrl : apkUrl;
}

class _ForceDialog extends StatefulWidget {
  const _ForceDialog();
  @override
  State<_ForceDialog> createState() => _ForceDialogState();
}

class _ForceDialogState extends State<_ForceDialog> {
  int left = 10;
  Timer? t;

  @override
  void initState() {
    super.initState();
    t = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() => left--);
      if (left <= 0) t?.cancel();
    });
  }

  @override
  void dispose() {
    t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: false,
        child: AlertDialog(
          title: const Text('تحديث مطلوب'),
          content: const Text('صدرت نسخة جديدة من «منتقيات الشعر» فيها إصلاحات مهمّة. حدّث التطبيق لتكمل.', style: TextStyle(height: 1.7)),
          actions: [
            if (left <= 0)
              TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('لاحقاً'))
            else
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Text('لاحقاً (${Ar.num(left)})', style: TextStyle(color: C.muted(context))),
              ),
            FilledButton(onPressed: () => _open(Force.updateUrl), child: const Text('حدّث الآن')),
          ],
        ),
      );
}

/// The rating request: asked by the store's own window, once, after the reader has
/// opened the app on four different days.
class Rate {
  static Future<void> dayAndAsk() async {
    final p = await SharedPreferences.getInstance();
    final days = p.getStringList('rateDays') ?? [];
    final today = DateTime.now().toIso8601String().substring(0, 10);
    if (!days.contains(today) && days.length < 6) {
      days.add(today);
      await p.setStringList('rateDays', days);
    }
    if (days.length < 4 || p.getBool('rateAsked') == true) return;
    if (!(onIPhone || (onAndroid && playPublic && _playBuild))) return;
    await p.setBool('rateAsked', true);
    // not on the first seconds of the visit
    await Future<void>.delayed(const Duration(seconds: 40));
    try {
      final r = InAppReview.instance;
      if (await r.isAvailable()) await r.requestReview();
    } catch (_) {}
  }
}

class _App {
  final String name, about, icon, url;
  const _App(this.name, this.about, this.icon, this.url);
}

const _apps = [
  _App('القرآن كروما', 'مقاطع الآيات بالكروما', 'assets/images/apps/chroma.png', 'https://chromaquran.com'),
  _App('المصحف الذكي', 'مصحف وتفاسير وتسميع', 'assets/images/apps/mushaf.png', 'https://www774475437-svg.github.io/smart-mushaf/'),
];

/// «تطبيقاتنا الأخرى»: an icon and a name for each, at the bottom of the settings.
class OtherApps extends StatelessWidget {
  const OtherApps({super.key});

  /// Hidden for now at the developer's wish; set to true to show the section again.
  static bool on = false;
  @override
  Widget build(BuildContext context) => !on
      ? const SizedBox.shrink()
      : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('تطبيقاتنا الأخرى', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: C.ink(context))),
        const SizedBox(height: 12),
        Wrap(spacing: 14, runSpacing: 14, children: [
          for (final a in _apps)
            InkWell(
              borderRadius: BorderRadius.circular(18),
              onTap: () => _open(a.url),
              child: SizedBox(
                width: 96,
                child: Column(children: [
                  Container(
                    width: 68,
                    height: 68,
                    decoration: BoxDecoration(borderRadius: BorderRadius.circular(17), border: Border.all(color: C.line(context))),
                    clipBehavior: Clip.antiAlias,
                    child: Image.asset(a.icon, fit: BoxFit.cover, errorBuilder: (_, __, ___) => Icon(Icons.apps_rounded, color: C.accent(context))),
                  ),
                  const SizedBox(height: 8),
                  Text(a.name, textAlign: TextAlign.center, maxLines: 2, style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: C.ink(context), height: 1.3)),
                ]),
              ),
            ),
        ]),
      ]);
}

/// «من نحن»
class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  Widget _p(BuildContext c, String t) => Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Text(t, style: TextStyle(fontSize: 16.5, height: 1.9, color: C.ink(c))),
      );

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('من نحن')),
        body: ListView(padding: pagePad(context, const EdgeInsets.fromLTRB(18, 6, 18, 60)), children: [
          Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 14),
              child: Text('منتقيات الشعر', style: TextStyle(fontFamily: 'Amiri', fontSize: 30, fontWeight: FontWeight.w700, color: C.accent(context))),
            ),
          ),
          _p(context, '«منتقيات الشعر» مختارات من عيون الشعر العربي، مرتّبة على الأبواب والعصور والشعراء والقوافي، أصلها كتاب «${Library.book}» جمع وترتيب ${Library.author}.'),
          _p(context, 'غايتنا أن يصل الشعر العربي الأصيل إلى قارئه مضبوطاً منسوباً إلى قائله، سهل التصفّح والحفظ، بلا إعلانات.'),
          _p(context, 'فيه ${Ar.num(Library.poems.length)} مقطعاً في ${Ar.num(Library.chapters.length)} باباً، ومعها المتون وأمثال العرب والشواهد وإلقاء القرّاء والمنتدى.'),
          _p(context, 'إن وجدت خطأً في بيت أو نسبة فاضغط «اقترح تصحيحاً» في صفحة القصيدة، وإن كان عندك اقتراح فراسل المطوّر من داخل التطبيق.'),
          const Divider(height: 30),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.send_rounded),
            title: const Text('تواصل مع المطوّر'),
            subtitle: const Text('أبو عبد الرحمن أحمد الأثري'),
            onTap: () => _open('https://t.me/alhsaar4'),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.language_rounded),
            title: const Text('الموقع'),
            subtitle: const Text('muntaqayat.com'),
            onTap: () => _open('https://muntaqayat.com'),
          ),
          if (rateUrl != null)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.thumb_up_alt_outlined),
              title: const Text('قيّمنا'),
              subtitle: const Text('تقييمك يرفع التطبيق في المتجر'),
              onTap: () => _open(rateUrl!),
            ),
          const SizedBox(height: 18),
          const OtherApps(),
        ]),
      );
}

/// The developer's switch for the forced update.
class ForceUpdateScreen extends StatelessWidget {
  const ForceUpdateScreen({super.key});

  Future<void> _on(BuildContext context) async {
    final n = Device.build;
    final ctl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('تأكيد التحديث الإجباري'),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('كل من عنده نسخة أقدم من $n سيُطلب منه التحديث. للتأكيد اكتب الرقم $n:', style: const TextStyle(height: 1.7)),
          const SizedBox(height: 10),
          TextField(controller: ctl, keyboardType: TextInputType.number, inputFormatters: [FilteringTextInputFormatter.digitsOnly], autofocus: true),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(c, ctl.text.trim() == '$n'), child: const Text('فعّل')),
        ],
      ),
    );
    if (!context.mounted) return;
    if (ok != true) {
      toast(context, 'لم يُفعَّل');
      return;
    }
    Cloud.i.setForce(true, n);
    toast(context, 'فُعّل: النسخ الأقدم من $n تُطلب بالتحديث');
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Cloud.i,
        builder: (context, _) {
          final f = Cloud.i.force;
          final on = f['on'] == true;
          final min = AppGate._min(f);
          final n = Device.build;
          return Scaffold(
            appBar: AppBar(title: const Text('التحديث الإجباري')),
            body: ListView(padding: pagePad(context, const EdgeInsets.fromLTRB(16, 4, 16, 60)), children: [
              SoftCard(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(on ? 'يعمل الآن' : 'مطفأ', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: on ? Colors.red.shade700 : C.ink(context))),
                  const SizedBox(height: 6),
                  Text(on ? 'النسخ الأقدم من $min تُطلب بالتحديث.' : 'لا أحد يُجبَر على شيء.', style: TextStyle(fontSize: 15.5, color: C.muted(context), height: 1.6)),
                  const SizedBox(height: 4),
                  Text('نسختك أنت: ${n == 0 ? 'غير معروفة (الموقع)' : '$n'}', style: TextStyle(fontSize: 15.5, color: C.muted(context))),
                ]),
              ),
              const SizedBox(height: 14),
              if (on)
                FilledButton.icon(
                  style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                  onPressed: () {
                    Cloud.i.setForce(false, min);
                    toast(context, 'أُوقف');
                  },
                  icon: const Icon(Icons.stop_circle_outlined),
                  label: const Text('أوقفه الآن'),
                )
              else
                FilledButton.icon(
                  style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                  onPressed: n == 0 ? null : () => _on(context),
                  icon: const Icon(Icons.system_update_rounded),
                  label: Text(n == 0 ? 'افتحه من التطبيق لا من الموقع' : 'اجعل النسخة $n إجبارية'),
                ),
              const SizedBox(height: 18),
              Text(
                'كيف يعمل:\n'
                '• يبقى مطفأً مع كل تحديث حتى تضغط أنت هنا.\n'
                '• الرقم الإجباري هو رقم النسخة التي في جوالك الآن، فلا يُجبَر أحد على نسخة لم تصدر.\n'
                '• في الآيفون لا تظهر النافذة إلا إذا كانت أبل قد نشرت نسخة أحدث فعلاً.\n'
                '• في نسخة الملف (APK) لا تظهر إلا إذا كان الملف الجديد جاهزاً للتحميل.\n'
                '• في النافذة زر «لاحقاً» يظهر بعد عشر ثوانٍ، فلا يعلق أحد.\n'
                '• إذا نزّلتَ أنت نسخة أحدث انطفأ من نفسه.\n'
                '• يصل الأمر إلى الناس خلال ست ساعات تقريباً، وكذلك الإيقاف.',
                style: TextStyle(fontSize: 14.5, color: C.muted(context), height: 1.9),
              ),
            ]),
          );
        },
      );
}
