import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data.dart';
import '../services/cloud.dart';
import '../ui.dart';
import 'chatinfo.dart';
import 'cloud_ui.dart' show ago, ModsScreen;
import 'lists.dart' show push;
import 'newstuff.dart' show RedLine;
import 'pics.dart';
import 'voicenote.dart';

/// «رسائل المشرفين»: one room where the developer and the supervisors talk together.
/// Nobody else sees it, and only the developer closes or opens it.
class ModChat {
  static DocumentReference<Map<String, dynamic>> get room => FirebaseFirestore.instance.collection('modchat').doc('room');

  /// The newest lines kept in the room.
  static const keep = 300;

  static Future<bool> send(String text, {String? pic, String re = ''}) async {
    final c = Cloud.i;
    final line = {'uid': c.uid, 'name': c.name, 'dev': c.isDev, 'text': text, 'at': DateTime.now().millisecondsSinceEpoch, if (pic != null) 'pic': pic, if (re.isNotEmpty) 're': re};
    try {
      final d = await room.get();
      if (!d.exists) {
        await room.set({'open': true, 'msgs': [line]});
        return true;
      }
      final had = d.data()?['msgs'] as List? ?? [];
      if (!c.isDev) {
        final lim = limitFor(d.data() ?? const {}, c.uid);
        if (lim > 0 && sentToday(had, c.uid) >= lim) return false;
      }
      final msgs = [...had, line];
      await room.update({'msgs': msgs.length > keep ? msgs.sublist(msgs.length - keep) : msgs});
      return true;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> setOpen(bool on, {String note = ''}) async {
    try {
      await room.set({'open': on, 'note': on ? '' : note}, SetOptions(merge: true));
      return true;
    } catch (_) {
      return false;
    }
  }

  /// How many lines came from others since I last opened the room (one read).
  static Future<int> unread() async {
    if (!Cloud.i.isStaff) return 0;
    try {
      final p = await SharedPreferences.getInstance();
      final seen = p.getInt('modchatSeen:${Cloud.i.uid}') ?? 0;
      final d = await room.get();
      return [
        for (final m in d.data()?['msgs'] as List? ?? [])
          if (m is Map && m['uid'] != Cloud.i.uid && ((m['at'] ?? 0) as num) > seen) m
      ].length;
    } catch (_) {
      return 0;
    }
  }

  /// The most a supervisor may write in a day: his own number if the developer set one, else the one for all (0 = no limit).
  static int limitFor(Map data, String uid) {
    final l = data['limit'];
    if (l is! Map) return 0;
    final per = l['per'];
    if (per is Map && per[uid] is num) return (per[uid] as num).toInt();
    return l['all'] is num ? (l['all'] as num).toInt() : 0;
  }

  /// How many lines this one wrote today.
  static int sentToday(List msgs, String uid) {
    final now = DateTime.now();
    final start = DateTime(now.year, now.month, now.day).millisecondsSinceEpoch;
    return [for (final m in msgs) if (m is Map && m['uid'] == uid && ((m['at'] ?? 0) as num) >= start) m].length;
  }

  static Future<bool> setLimit(int all, Map<String, int> per) async {
    try {
      await room.set({'limit': {'all': all, 'per': per}}, SetOptions(merge: true));
      return true;
    } catch (_) {
      return false;
    }
  }

  static Future<void> markSeen() async {
    final p = await SharedPreferences.getInstance();
    p.setInt('modchatSeen:${Cloud.i.uid}', DateTime.now().millisecondsSinceEpoch);
  }
}

class ModChatScreen extends StatefulWidget {
  const ModChatScreen({super.key});
  @override
  State<ModChatScreen> createState() => _ModChatScreenState();
}

class _ModChatScreenState extends State<ModChatScreen> {
  final t = TextEditingController();
  bool busy = false;
  String re = '';

  @override
  void initState() {
    super.initState();
    ModChat.markSeen();
  }

  @override
  void dispose() {
    ModChat.markSeen();
    t.dispose();
    super.dispose();
  }

  Future<void> _sendPic() async {
    if (busy) return;
    setState(() => busy = true);
    final id = await Pics.pickAndUpload(context, 'mod');
    final ok = id != null && await ModChat.send(t.text.trim(), pic: id);
    if (!mounted) return;
    setState(() => busy = false);
    if (ok) {
      t.clear();
    } else if (id != null) {
      Pics.delete(id);
      toast(context, 'تعذّر الإرسال. تحقّق من الإنترنت.');
    }
  }

  Future<void> _sendVoice() async {
    if (busy) return;
    final id = await VoiceNotes.recordAndUpload(context, 'mod');
    if (id == null || !mounted) return;
    setState(() => busy = true);
    final ok = await ModChat.send('', pic: id);
    if (!mounted) return;
    setState(() => busy = false);
    if (!ok) {
      Pics.delete(id);
      toast(context, 'تعذّر الإرسال. تحقّق من الإنترنت.');
    }
  }

  Future<void> _send() async {
    final text = t.text.trim();
    if (text.isEmpty || busy) return;
    setState(() => busy = true);
    final ok = await ModChat.send(text, re: re);
    if (!mounted) return;
    setState(() => busy = false);
    if (ok) {
      t.clear();
      setState(() => re = '');
    } else {
      toast(context, 'تعذّر الإرسال. تحقّق من الإنترنت.');
    }
  }

  Widget _list(BuildContext context, AsyncSnapshot<DocumentSnapshot<Map<String, dynamic>>> snap, List<Map> msgs, Cloud c) {
    return snap.hasError
                  ? const EmptyNote(Icons.cloud_off_outlined, 'تعذّر فتح الرسائل. تحقّق من الإنترنت.')
                  : !snap.hasData
                      ? const Center(child: CircularProgressIndicator())
                      : msgs.isEmpty
                          ? const EmptyNote(Icons.groups_2_outlined, 'لا رسائل بعد. اكتب أول رسالة للمشرفين.')
                          : ListView.builder(
                              reverse: true,
                              padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                              itemCount: msgs.length,
                              itemBuilder: (context, i) {
                                final m = msgs[i];
                                final mine = m['uid'] == c.uid;
                                return Align(
                                  alignment: mine ? AlignmentDirectional.centerStart : AlignmentDirectional.centerEnd,
                                  child: GestureDetector(
                                    onLongPress: () => _hold(context, m),
                                    child: Container(
                                    constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.8),
                                    margin: const EdgeInsets.symmetric(vertical: 4),
                                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                    decoration: BoxDecoration(
                                      color: mine ? C.accent(context).withValues(alpha: 0.12) : C.card(context),
                                      borderRadius: BorderRadius.circular(16),
                                      border: Border.all(color: C.line(context)),
                                    ),
                                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                      Text('${m['name'] ?? 'مشرف'}${m['dev'] == true ? ' · المطوّر' : ''}', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: m['dev'] == true ? const Color(0xFFB08A3E) : C.accent(context))),
                                      const SizedBox(height: 2),
                                      if ('${m['re'] ?? ''}'.isNotEmpty)
                                        Container(
                                          margin: const EdgeInsets.only(bottom: 4),
                                          padding: const EdgeInsets.fromLTRB(8, 3, 8, 3),
                                          decoration: BoxDecoration(color: C.soft(context), borderRadius: BorderRadius.circular(8), border: BorderDirectional(start: BorderSide(color: C.accent(context), width: 3))),
                                          child: Text('${m['re']}', maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, color: C.muted(context))),
                                        ),
                                      if (m['pic'] != null) PicView('${m['pic']}'),
                                      if ('${m['text'] ?? ''}'.isNotEmpty) LinkText('${m['text']}', style: TextStyle(fontSize: 16, height: 1.6, color: C.ink(context))),
                                      Row(mainAxisSize: MainAxisSize.min, children: [
                                        Text(ago(m['at']), style: TextStyle(fontSize: 11, color: C.muted(context))),
                                        const SizedBox(width: 12),
                                        InkWell(
                                          onTap: () => setState(() {
                                            final x = '${m['text'] ?? ''}'.replaceAll('\n', ' ').trim();
                                            re = '${m['name'] ?? 'مشرف'}: ${x.isEmpty ? 'صورة' : (x.length > 80 ? '${x.substring(0, 80)}…' : x)}';
                                          }),
                                          child: Text('ردّ', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: C.accent(context))),
                                        ),
                                      ]),
                                    ]),
                                  ),
                                  ),
                                );
                              },
                            );
  }

  /// A long press on a message: keep it, copy it, or answer it.
  Future<void> _hold(BuildContext context, Map m) async {
    final item = ChatItem(name: '${m['name'] ?? 'مشرف'}', text: '${m['text'] ?? ''}', at: ((m['at'] ?? 0) as num).toInt(), pic: '${m['pic'] ?? ''}');
    final kept = await SavedMsgs.has('modchat', item);
    if (!context.mounted) return;
    final act = await showGlassSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(leading: Icon(kept ? Icons.bookmark_remove_outlined : Icons.bookmark_add_outlined), title: Text(kept ? 'أزلها من المحفوظات' : 'احفظ'), onTap: () => Navigator.pop(c, 'save')),
          ListTile(leading: const Icon(Icons.reply_rounded), title: const Text('ردّ'), onTap: () => Navigator.pop(c, 'reply')),
          if (item.text.isNotEmpty) ListTile(leading: const Icon(Icons.copy_rounded), title: const Text('نسخ'), onTap: () => Navigator.pop(c, 'copy')),
        ]),
      ),
    );
    if (!context.mounted || act == null) return;
    if (act == 'save') await saveMessage(context, 'modchat', 'رسائل المشرفين', item);
    if (act == 'copy') {
      await Clipboard.setData(ClipboardData(text: item.text));
      if (context.mounted) toast(context, 'نُسخت');
    }
    if (act == 'reply') {
      final x = item.text.replaceAll('\n', ' ').trim();
      setState(() => re = '${item.name}: ${x.isEmpty ? 'صورة' : (x.length > 80 ? '${x.substring(0, 80)}…' : x)}');
    }
  }

  Widget _closedCard(BuildContext context, String note) => Container(
        margin: const EdgeInsets.all(28),
        padding: const EdgeInsets.fromLTRB(22, 22, 22, 20),
        decoration: BoxDecoration(
          color: C.card(context).withValues(alpha: 0.97),
          borderRadius: BorderRadius.circular(26),
          border: Border.all(color: const Color(0x55B3261E)),
          boxShadow: const [BoxShadow(color: Color(0x22000000), blurRadius: 24, offset: Offset(0, 8))],
        ),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.lock_outline_rounded, size: 38, color: Color(0xFFB3261E)),
          const SizedBox(height: 10),
          Text(note.trim().isEmpty ? 'أغلقها المطوّر الآن' : note.trim(), textAlign: TextAlign.center, style: TextStyle(fontSize: 20, height: 1.6, fontWeight: FontWeight.w700, color: C.ink(context))),
          const SizedBox(height: 6),
          Text('تقرأ الرسائل ولا تكتب حتى يفتحها.', textAlign: TextAlign.center, style: TextStyle(fontSize: 14, color: C.muted(context))),
        ]),
      );

  /// The developer writes what the supervisors see while the room is closed.
  Future<String?> _askNote(BuildContext context) {
    final n = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('إغلاق رسائل المشرفين'),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('اكتب ما يراه المشرفون في وسط الصفحة ما دامت مغلقة:'),
          const SizedBox(height: 8),
          TextField(controller: n, minLines: 1, maxLines: 3, decoration: const InputDecoration(hintText: 'مثلاً: صيانة، تفتح قريباً إن شاء الله')),
          const SizedBox(height: 8),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final x in const ['صيانة', 'تفتح قريباً إن شاء الله', 'مغلقة اليوم'])
              ActionChip(label: Text(x), onPressed: () => n.text = x),
          ]),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(d, n.text.trim()), child: const Text('أغلقها')),
        ],
      ),
    );
  }

  /// The developer sets how many messages a supervisor may write in a day: one number for all, and any one's own.
  Future<void> _limits(BuildContext context, Map data, List<Map> msgs) async {
    final l = data['limit'] is Map ? data['limit'] as Map : const {};
    final all = TextEditingController(text: l['all'] is num && (l['all'] as num) > 0 ? '${l['all']}' : '');
    final names = <String, String>{
      for (final m in msgs.reversed)
        if (m['dev'] != true && m['uid'] is String) '${m['uid']}': '${m['name'] ?? 'مشرف'}'
    };
    final per = {for (final e in (l['per'] is Map ? l['per'] as Map : const {}).entries) '${e.key}': TextEditingController(text: '${e.value}')};
    for (final k in names.keys) {
      per.putIfAbsent(k, () => TextEditingController());
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('حدّ رسائل المشرفين'),
        content: SizedBox(
          width: 420,
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('كم رسالة يكتب المشرف في اليوم. اتركه فارغاً بلا حدّ.', style: TextStyle(color: C.muted(context))),
              const SizedBox(height: 8),
              TextField(controller: all, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'للمشرفين جميعاً')),
              if (per.isNotEmpty) ...[
                const SizedBox(height: 14),
                const Text('لكل مشرف وحده (يغلب ما للجميع):', style: TextStyle(fontWeight: FontWeight.w700)),
                for (final e in per.entries)
                  TextField(controller: e.value, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: names[e.key] ?? 'مشرف')),
              ],
            ]),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('احفظ')),
        ],
      ),
    );
    if (ok != true) return;
    int num0(String t) => int.tryParse(t.trim().replaceAllMapped(RegExp('[٠-٩]'), (m) => '${m[0]!.codeUnitAt(0) - 0x660}')) ?? 0;
    final done = await ModChat.setLimit(num0(all.text), {for (final e in per.entries) if (e.value.text.trim().isNotEmpty) e.key: num0(e.value.text)});
    if (context.mounted) toast(context, done ? 'حُفظ الحدّ' : 'تعذّر الحفظ');
  }

  @override
  Widget build(BuildContext context) {
    final c = Cloud.i;
    if (!c.isStaff) {
      return Scaffold(appBar: AppBar(title: const Text('رسائل المشرفين')), body: const EmptyNote(Icons.lock_outline_rounded, 'هذه الصفحة للمطوّر والمشرفين.'));
    }
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: ModChat.room.snapshots(),
      builder: (context, snap) {
        final data = snap.data?.data() ?? const <String, dynamic>{};
        final open = data['open'] != false;
        final msgs = <Map>[for (final m in data['msgs'] as List? ?? []) if (m is Map) m].reversed.toList();
        return Scaffold(
          appBar: AppBar(
              title: InkWell(
                // the room's own page: its links, pictures, files, what was passed on, and what you kept
                onTap: () => push(context, ChatInfoScreen(title: 'رسائل المشرفين', chat: 'modchat', items: [
                  for (final m in msgs.reversed) ChatItem(name: '${m['name'] ?? 'مشرف'}', text: '${m['text'] ?? ''}', at: ((m['at'] ?? 0) as num).toInt(), pic: '${m['pic'] ?? ''}'),
                ])),
                child: const Row(mainAxisSize: MainAxisSize.min, children: [Text('رسائل المشرفين'), SizedBox(width: 4), Icon(Icons.info_outline_rounded, size: 18)]),
              ),
              actions: [
            if (c.isDev)
              TextButton.icon(
                onPressed: () async {
                  String? note = '';
                  if (open) {
                    note = await _askNote(context);
                    if (note == null) return;
                  }
                  final ok = await ModChat.setOpen(!open, note: note);
                  if (context.mounted) toast(context, !ok ? 'تعذّر' : (open ? 'أُغلقت: لا يكتب فيها غيرك' : 'فُتحت للمشرفين'));
                },
                icon: Icon(open ? Icons.lock_open_rounded : Icons.lock_outline_rounded),
                label: Text(open ? 'أغلقها' : 'افتحها'),
              ),
            if (c.isDev)
              IconButton(
                tooltip: 'حدّ الرسائل',
                onPressed: () => _limits(context, data, msgs),
                icon: const Icon(Icons.speed_rounded),
              ),
          ]),
          body: Column(children: [
            // who is in this room: their number and their names
            Builder(builder: (context) {
              final names = [for (final k in c.mods.keys) ModsScreen.nameOf(k)];
              return Padding(
                padding: const EdgeInsets.fromLTRB(14, 0, 14, 2),
                child: Text('المشرفون (${names.length}): ${names.isEmpty ? 'لا أحد بعد' : names.join('، ')}', style: TextStyle(fontSize: 13, height: 1.6, color: C.muted(context))),
              );
            }),
            const RedLine('هذه الرسائل يراها المطوّر وكل المشرفين.'),
            if (!open && c.isDev)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                color: const Color(0xFFB3261E).withValues(alpha: 0.08),
                child: const Text('مغلقة الآن: أنت وحدك تكتب، والمشرفون يرون ملاحظتك في وسط الصفحة.', textAlign: TextAlign.center, style: TextStyle(color: Color(0xFFB3261E))),
              ),
            Expanded(
              child: Stack(children: [
                Positioned.fill(child: _list(context, snap, msgs, c)),
                // closed: the developer's note in the middle of the page, for the supervisors
                if (!open && !c.isDev) Center(child: _closedCard(context, '${data['note'] ?? ''}')),
              ]),
            ),
            if (re.isNotEmpty)
              Container(
                margin: const EdgeInsets.fromLTRB(12, 0, 12, 0),
                padding: const EdgeInsetsDirectional.fromSTEB(10, 2, 0, 2),
                decoration: BoxDecoration(color: C.soft(context), borderRadius: BorderRadius.circular(12)),
                child: Row(children: [
                  Expanded(child: Text('ردّاً على $re', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, color: C.muted(context)))),
                  IconButton(visualDensity: VisualDensity.compact, onPressed: () => setState(() => re = ''), icon: const Icon(Icons.close_rounded, size: 18)),
                ]),
              ),
            if (!c.isDev && open && ModChat.limitFor(data, c.uid) > 0)
              Builder(builder: (context) {
                final lim = ModChat.limitFor(data, c.uid);
                final left = lim - ModChat.sentToday(data['msgs'] as List? ?? const [], c.uid);
                return Padding(
                  padding: const EdgeInsets.fromLTRB(14, 4, 14, 0),
                  child: Text(left > 0 ? 'بقي لك اليوم ${Ar.num(left)} من ${Ar.num(lim)} رسائل' : 'بلغتَ حدّك اليوم (${Ar.num(lim)} رسائل). تكتب غداً إن شاء الله.',
                      style: TextStyle(fontSize: 12.5, color: left > 0 ? C.muted(context) : const Color(0xFFB3261E))),
                );
              }),
            if (c.isDev || (open && (ModChat.limitFor(data, c.uid) == 0 || ModChat.sentToday(data['msgs'] as List? ?? const [], c.uid) < ModChat.limitFor(data, c.uid))))
              SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 6, 12, 8),
                  child: Row(children: [
                    IconButton(tooltip: 'أرسل صورة', onPressed: busy ? null : _sendPic, icon: Icon(Icons.add_photo_alternate_outlined, color: C.accent(context))),
                    Expanded(child: TextField(controller: t, minLines: 1, maxLines: 4, decoration: const InputDecoration(hintText: 'اكتب للمشرفين…'))),
                    const SizedBox(width: 6),
                    if (VoiceNotes.canSend) IconButton(tooltip: 'تسجيل صوتي', onPressed: busy ? null : _sendVoice, icon: Icon(Icons.mic_none_rounded, color: C.accent(context))),
                    IconButton.filled(onPressed: busy ? null : _send, icon: const Icon(Icons.send_rounded)),
                  ]),
                ),
              ),
          ]),
        );
      },
    );
  }
}
