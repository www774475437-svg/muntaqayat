import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/cloud.dart';
import '../ui.dart';

/// Developer: the free daily allowance of the database, and the page where Google shows how
/// much of it was used today. The numbers themselves are Google's: an app cannot read them.
class FirebaseUsageScreen extends StatelessWidget {
  const FirebaseUsageScreen({super.key});

  static const _usage = 'https://console.firebase.google.com/project/muntaqayat/firestore/databases/-default-/usage';
  static const _plan = 'https://console.firebase.google.com/project/muntaqayat/usage/details';

  @override
  Widget build(BuildContext context) {
    Widget line(String a, String b) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(children: [
            Expanded(child: Text(a, style: TextStyle(fontSize: 16, color: C.ink(context)))),
            Text(b, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: C.accent(context))),
          ]),
        );
    return Scaffold(
      appBar: AppBar(title: const Text('استهلاك Firebase')),
      body: !Cloud.i.isDev
          ? const EmptyNote(Icons.lock_outline_rounded, 'هذه الصفحة للمطوّر.')
          : ListView(padding: pagePad(context, const EdgeInsets.fromLTRB(16, 0, 16, 140)), children: [
              SoftCard(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('المجاني في اليوم', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: C.ink(context))),
                  const SizedBox(height: 6),
                  line('القراءات', '٥٠٬٠٠٠'),
                  line('الكتابات', '٢٠٬٠٠٠'),
                  line('الحذف', '٢٠٬٠٠٠'),
                  line('التخزين', '١ جيجا'),
                  const SizedBox(height: 6),
                  Text('يتجدد العدّ كل يوم قرابة منتصف الليل بتوقيت المحيط الهادئ. إن بلغ الاستهلاك الحد توقفت القراءة والكتابة حتى اليوم التالي، إلا إن اشتركت في الخطة المدفوعة.', style: TextStyle(height: 1.7, color: C.muted(context))),
                ]),
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: () => launchUrl(Uri.parse(_usage), mode: LaunchMode.externalApplication),
                icon: const Icon(Icons.open_in_new_rounded),
                label: const Text('افتح أرقام اليوم عند Google'),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: () => launchUrl(Uri.parse(_plan), mode: LaunchMode.externalApplication),
                icon: const Icon(Icons.receipt_long_outlined),
                label: const Text('الخطة والفاتورة'),
              ),
              const SizedBox(height: 12),
              Text('الأرقام الحقيقية عند Google وحده، ولا يستطيع التطبيق قراءتها. يفتح الزر صفحتها في المتصفح، فادخل بحساب المطوّر لتراها: عدد القراءات والكتابات اليوم وفي آخر سبعة أيام.', style: TextStyle(height: 1.7, color: C.muted(context))),
            ]),
    );
  }
}
