import 'package:flutter/material.dart';

import '../data.dart';
import '../services/cloud.dart';
import '../ui.dart';
import 'lists.dart' show push;
import 'qawafi.dart' show MemberScreen;

/// The developer's private note about one reader. Read only when he opens it.
Future<void> devNoteDialog(BuildContext context, String userUid, String name) async {
  final old = await Cloud.i.devNote(userUid);
  if (!context.mounted) return;
  if (old == null) {
    toast(context, 'تعذّر فتح الملاحظة. تعمل بعد نشر قواعد قاعدة البيانات الجديدة.');
    return;
  }
  final t = TextEditingController(text: old);
  await showDialog<void>(
    context: context,
    builder: (d) => AlertDialog(
      title: Text('ملاحظتي عن $name'),
      content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('لا يراها أحد غيرك.', style: TextStyle(fontSize: 13.5, color: C.muted(context))),
        const SizedBox(height: 8),
        TextField(controller: t, autofocus: true, minLines: 3, maxLines: 8, maxLength: 1000),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(d), child: const Text('إلغاء')),
        FilledButton(
          onPressed: () async {
            final ok = await Cloud.i.setDevNote(userUid, t.text);
            if (d.mounted) Navigator.pop(d);
            if (context.mounted) toast(context, ok ? 'حُفظت الملاحظة' : 'تعذّر الحفظ');
          },
          child: const Text('حفظ'),
        ),
      ],
    ),
  );
}

/// Before a suggested verse moves to «الأبيات المقترحة»: the developer corrects its text and its
/// poet. While he types the poet's name, the registered poets show to pick from.
Future<(String, String)?> acceptSuggestionDialog(BuildContext context, {required String poet, required String text}) {
  final p = TextEditingController(text: poet), t = TextEditingController(text: text);
  return showDialog<(String, String)>(
    context: context,
    builder: (d) => StatefulBuilder(
      builder: (d, set) {
        final q = Ar.plain(p.text.trim());
        final names = q.length < 2 ? const <String>[] : [for (final x in Library.poets) if (Ar.plain(x.name).contains(q) && x.name != p.text.trim()) x.name].take(6).toList();
        final known = Library.poets.any((x) => x.name == p.text.trim());
        return AlertDialog(
          title: const Text('اقبل وانقله'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              TextField(controller: p, onChanged: (_) => set(() {}), decoration: const InputDecoration(labelText: 'اسم الشاعر')),
              if (names.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Wrap(spacing: 6, runSpacing: 6, children: [
                    for (final n in names) ActionChip(label: Text(n), onPressed: () => set(() => p.text = n)),
                  ]),
                ),
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  p.text.trim().isEmpty
                      ? 'بلا اسم: يُكتب «بلا نسبة».'
                      : known
                          ? 'شاعر مسجّل: يرتبط البيت بصفحته.'
                          : 'شاعر جديد: تُفتح له قائمة باسمه في «الأبيات المقترحة».',
                  style: TextStyle(fontSize: 13, color: C.muted(context)),
                ),
              ),
              const SizedBox(height: 10),
              TextField(controller: t, minLines: 3, maxLines: 10, decoration: const InputDecoration(labelText: 'الأبيات (عدّل وشكّل ما شئت)', alignLabelWithHint: true)),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(d), child: const Text('إلغاء')),
            FilledButton(onPressed: t.text.trim().isEmpty ? null : () => Navigator.pop(d, (p.text.trim(), t.text.trim())), child: const Text('اقبل')),
          ],
        );
      },
    ),
  );
}

/// «الأبيات المقترحة»: what readers suggested and the developer accepted, a list for every poet.
class SuggestedScreen extends StatefulWidget {
  const SuggestedScreen({super.key});
  @override
  State<SuggestedScreen> createState() => _SuggestedScreenState();
}

class _SuggestedScreenState extends State<SuggestedScreen> {
  late Future<List<Doc>> job = Cloud.i.suggested();
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('الأبيات المقترحة'), actions: [
          IconButton(tooltip: 'تحديث', onPressed: () => setState(() => job = Cloud.i.suggested(refresh: true)), icon: const Icon(Icons.refresh_rounded)),
        ]),
        body: FutureBuilder<List<Doc>>(
          future: job,
          builder: (context, snap) {
            if (!snap.hasData) return const Center(child: CircularProgressIndicator());
            final l = snap.data!;
            if (l.isEmpty) return const EmptyNote(Icons.lightbulb_outline_rounded, 'لا أبيات مقترحة بعد. اقترح بيتاً من «تصفّح»، فإن قُبل ظهر هنا.');
            // A list for every poet, the newest suggestion first.
            final by = <String, List<Doc>>{};
            for (final x in l.reversed) {
              final poet = '${x['poet'] ?? ''}'.trim();
              by.putIfAbsent(poet.isEmpty ? 'بلا نسبة' : poet, () => []).add(x);
            }
            return ListView(padding: pagePad(context, const EdgeInsets.fromLTRB(16, 4, 16, 120)), children: [
              for (final e in by.entries) ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 16, 4, 8),
                  child: Row(children: [
                    Expanded(child: Text(e.key, style: TextStyle(fontSize: 19, fontWeight: FontWeight.w700, color: C.ink(context)))),
                    Text('${Ar.num(e.value.length)}', style: TextStyle(color: C.muted(context))),
                  ]),
                ),
                for (final x in e.value)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: SoftCard(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        for (final line in '${x['text']}'.split('\n'))
                          if (line.trim().isNotEmpty)
                            Text(Store.i.show(line.trim()), textAlign: TextAlign.center, style: TextStyle(fontFamily: verseFont, fontSize: 21, height: 1.9, color: C.ink(context))),
                        const SizedBox(height: 6),
                        Row(children: [
                          Expanded(
                            child: InkWell(
                              onTap: '${x['by'] ?? ''}'.isEmpty ? null : () => push(context, MemberScreen(uid: '${x['by']}', name: '${x['byName'] ?? ''}', publicId: '')),
                              child: Text('اقترحه: ${x['byName'] ?? 'قارئ'}', style: TextStyle(fontSize: 13, color: C.muted(context))),
                            ),
                          ),
                          if (Cloud.i.isDev)
                            IconButton(
                              tooltip: 'احذفه من القائمة',
                              visualDensity: VisualDensity.compact,
                              icon: const Icon(Icons.delete_outline_rounded, size: 20),
                              onPressed: () async {
                                final ok = await Cloud.i.removeSuggested(x);
                                if (!context.mounted) return;
                                if (ok) {
                                  setState(() => job = Cloud.i.suggested(refresh: true));
                                } else {
                                  toast(context, 'تعذّر الحذف');
                                }
                              },
                            ),
                        ]),
                      ]),
                    ),
                  ),
              ],
            ]);
          },
        ),
      );
}

/// The developer's announcement on the home page: one thin red line. A reader closes it with a
/// tap and does not see it again; nothing shows when there is no announcement.
class AnnouncementBar extends StatelessWidget {
  const AnnouncementBar({super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([Cloud.i, Store.i]),
        builder: (context, _) {
          final text = Cloud.i.ready ? Cloud.i.annText : '';
          if (text.isEmpty) return const SizedBox.shrink();
          const red = Color(0xFFB3261E);
          return Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
            child: Container(
              padding: const EdgeInsetsDirectional.fromSTEB(14, 4, 4, 4),
              decoration: BoxDecoration(
                color: red.withValues(alpha: 0.07),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: red.withValues(alpha: 0.45)),
              ),
              child: Row(children: [
                const Icon(Icons.campaign_outlined, size: 19, color: red),
                const SizedBox(width: 8),
                Expanded(child: Text(text, style: const TextStyle(fontSize: 14.5, height: 1.5, fontWeight: FontWeight.w600, color: red))),
                IconButton(
                  tooltip: 'إغلاق',
                  visualDensity: VisualDensity.compact,
                  onPressed: Cloud.i.closeAnn,
                  icon: const Icon(Icons.close_rounded, size: 18, color: red),
                ),
              ]),
            ),
          );
        },
      );
}

/// «إعلان للجميع» in the developer's panel: the text, how long it stays, and its switch.
class AnnounceScreen extends StatefulWidget {
  const AnnounceScreen({super.key});
  @override
  State<AnnounceScreen> createState() => _AnnounceScreenState();
}

class _AnnounceScreenState extends State<AnnounceScreen> {
  late final t = TextEditingController(text: '${Cloud.i.ann['text'] ?? ''}');
  late bool on = Cloud.i.ann['on'] == true;
  int days = 0;
  int start = 0; // days from today: 0 now
  @override
  Widget build(BuildContext context) {
    final until = ((Cloud.i.ann['until'] ?? 0) as num).toInt();
    return Scaffold(
      appBar: AppBar(title: const Text('إعلان للجميع')),
      body: ListView(padding: pagePad(context, const EdgeInsets.fromLTRB(16, 4, 16, 120)), children: [
        Text('سطر أحمر رفيع في الصفحة الرئيسية فوق «بيت الذهب». يغلقه القارئ بضغطة فلا يعود إليه. يصل مع إعدادات التطبيق التي يقرؤها كل هاتف، فلا قراءات زائدة، وقد يتأخر ظهوره عند بعضهم ساعات.',
            style: TextStyle(height: 1.7, color: C.muted(context))),
        const SizedBox(height: 14),
        TextField(controller: t, minLines: 2, maxLines: 4, maxLength: 160, decoration: const InputDecoration(labelText: 'نص الإعلان', border: OutlineInputBorder())),
        const SizedBox(height: 6),
        Text('مدة بقائه', style: TextStyle(fontWeight: FontWeight.w700, color: C.ink(context))),
        const SizedBox(height: 6),
        Wrap(spacing: 8, children: [
          for (final (n, label) in const [(1, 'يوم'), (3, 'ثلاثة أيام'), (7, 'أسبوع'), (0, 'حتى أغلقه')])
            ChoiceChip(label: Text(label), selected: days == n, onSelected: (_) => setState(() => days = n)),
        ]),
        const SizedBox(height: 10),
        Text('متى يبدأ', style: TextStyle(fontWeight: FontWeight.w700, color: C.ink(context))),
        const SizedBox(height: 6),
        Wrap(spacing: 8, children: [
          for (final (n, label) in const [(0, 'الآن'), (1, 'غداً'), (2, 'بعد يومين'), (3, 'بعد ثلاثة'), (7, 'بعد أسبوع')])
            ChoiceChip(label: Text(label), selected: start == n, onSelected: (_) => setState(() => start = n)),
          ActionChip(
            avatar: const Icon(Icons.event_outlined, size: 18),
            label: Text(const [0, 1, 2, 3, 7].contains(start) ? 'يوم آخر' : 'بعد ${Ar.num(start)} يوماً'),
            onPressed: () async {
              final now = DateTime.now();
              final d = await showDatePicker(context: context, firstDate: now, lastDate: now.add(const Duration(days: 365)), initialDate: now.add(const Duration(days: 1)));
              if (d != null) setState(() => start = d.difference(DateTime(now.year, now.month, now.day)).inDays);
            },
          ),
        ]),
        if (start > 0) Text('يبدأ الظهور أول ذلك اليوم، ومدة بقائه تُحسب من يوم ظهوره.', style: TextStyle(fontSize: 13, color: C.muted(context))),
        if (((Cloud.i.ann['from'] ?? 0) as num) > DateTime.now().millisecondsSinceEpoch)
          Text('الإعلان المحفوظ مجدول، ويبدأ بعد ${Ar.num((((Cloud.i.ann['from'] as num) - DateTime.now().millisecondsSinceEpoch) / 3600000).ceil())} ساعة.', style: const TextStyle(color: Color(0xFFB3261E))),
        const SizedBox(height: 6),
        SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('الإعلان ظاهر'), value: on, onChanged: (v) => setState(() => on = v)),
        if (Cloud.i.ann['on'] == true && until > 0)
          Text(until > DateTime.now().millisecondsSinceEpoch ? 'الإعلان الحالي ينتهي بعد ${Ar.num(((until - DateTime.now().millisecondsSinceEpoch) / 3600000).ceil())} ساعة.' : 'الإعلان الحالي انتهت مدته.',
              style: TextStyle(color: C.muted(context))),
        const SizedBox(height: 14),
        FilledButton(
          onPressed: () {
            if (on && t.text.trim().isEmpty) {
              toast(context, 'اكتب نص الإعلان أولاً.');
              return;
            }
            final now = DateTime.now();
            final from = start <= 0 ? 0 : DateTime(now.year, now.month, now.day).add(Duration(days: start)).millisecondsSinceEpoch;
            Cloud.i.setAnn(t.text, on: on, days: days, from: from);
            toast(context, !on ? 'أُخفي الإعلان' : (start > 0 ? 'جُدول الإعلان' : 'نُشر الإعلان'));
            Navigator.pop(context);
          },
          child: const Text('حفظ'),
        ),
      ]),
    );
  }
}

/// Who liked a quote: the newest first, and a name opens its page. They come inside the quote's
/// own record, so nothing more is read.
void likersSheet(BuildContext context, Doc quote) {
  final l = [for (final x in quote['likers'] as List? ?? const []) if (x is Map) x].reversed.toList();
  final n = ((quote['likes'] ?? 0) as num).toInt();
  showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (sheet) => SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(sheet).size.height * 0.7),
        child: ListView(shrinkWrap: true, padding: const EdgeInsets.fromLTRB(16, 0, 16, 20), children: [
          Text('أعجبهم (${Ar.num(n < l.length ? l.length : n)})', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: C.ink(context))),
          if (l.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 24),
              child: Text(n > 0 ? 'الأسماء تُحفظ للإعجابات الجديدة فقط، وما سبقها عدد بلا أسماء.' : 'لا إعجابات بعد.', textAlign: TextAlign.center, style: TextStyle(height: 1.7, color: C.muted(context))),
            ),
          for (final x in l)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.favorite_rounded, size: 20, color: C.accent(context)),
              title: Text('${x['n'] ?? 'قارئ'}'),
              trailing: Icon(Icons.chevron_left_rounded, color: C.muted(context)),
              onTap: () {
                Navigator.pop(sheet);
                push(context, MemberScreen(uid: '${x['u']}', name: '${x['n'] ?? ''}', publicId: ''));
              },
            ),
          if (l.isNotEmpty && n > l.length)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text('وآخرون قبل حفظ الأسماء.', textAlign: TextAlign.center, style: TextStyle(fontSize: 13, color: C.muted(context))),
            ),
        ]),
      ),
    ),
  );
}

/// «ملخّص الأسبوع» in the developer's notifications. The numbers are taken once a week.
class WeeklySummaryCard extends StatefulWidget {
  /// Conversations waiting for the developer's reply, already known to the page.
  final int waiting;
  const WeeklySummaryCard({super.key, this.waiting = 0});
  @override
  State<WeeklySummaryCard> createState() => _WeeklySummaryCardState();
}

class _WeeklySummaryCardState extends State<WeeklySummaryCard> {
  late Future<Map<String, dynamic>?> job = Cloud.i.weekly();
  @override
  Widget build(BuildContext context) => FutureBuilder<Map<String, dynamic>?>(
        future: job,
        builder: (context, snap) {
          final w = snap.data;
          if (w == null) return const SizedBox.shrink();
          int n(String k) => ((w[k] ?? 0) as num).toInt();
          String diff(String k, String prev) {
            if (w[prev] == null) return '';
            final d = n(k) - n(prev);
            return d == 0 ? '' : (d > 0 ? ' (+${Ar.num(d)})' : ' (-${Ar.num(-d)})');
          }

          Widget line(String label, String value) => Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(children: [
                  Expanded(child: Text(label, style: TextStyle(fontSize: 15.5, color: C.ink(context)))),
                  Text(value, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: C.accent(context))),
                ]),
              );
          final age = Store.today - n('day');
          return Padding(
            padding: const EdgeInsets.only(top: 10),
            child: SoftCard(
              padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(children: [
                  Icon(Icons.insights_rounded, size: 22, color: C.accent(context)),
                  const SizedBox(width: 8),
                  Expanded(child: Text('ملخّص الأسبوع', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: C.ink(context)))),
                  Text(age <= 0 ? 'اليوم' : 'قبل ${Ar.num(age)} يوماً', style: TextStyle(fontSize: 12.5, color: C.muted(context))),
                  IconButton(
                    tooltip: 'حدّثه الآن',
                    visualDensity: VisualDensity.compact,
                    onPressed: () => setState(() => job = Cloud.i.weekly(refresh: true)),
                    icon: const Icon(Icons.refresh_rounded, size: 20),
                  ),
                ]),
                line('قرّاء جدد في سبعة أيام', '${Ar.num(n('new'))}${diff('new', 'prevNew')}'),
                line('من فتح التطبيق في سبعة أيام', '${Ar.num(n('active'))}${diff('active', 'prevActive')}'),
                line('المشتركون', Ar.num(n('plus'))),
                line('محادثات تنتظر ردّك', Ar.num(widget.waiting)),
              ]),
            ),
          );
        },
      );
}
