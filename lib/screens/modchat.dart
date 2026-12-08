import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/cloud.dart';
import '../ui.dart';
import 'cloud_ui.dart' show ago, ModsScreen;
import 'newstuff.dart' show RedLine;
import 'pics.dart';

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
      final msgs = [...(d.data()?['msgs'] as List? ?? []), line];
      await room.update({'msgs': msgs.length > keep ? msgs.sublist(msgs.length - keep) : msgs});
      return true;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> setOpen(bool on) async {
    try {
      await room.set({'open': on}, SetOptions(merge: true));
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
        final msgs = [for (final m in data['msgs'] as List? ?? []) if (m is Map) m].reversed.toList();
        return Scaffold(
          appBar: AppBar(title: const Text('رسائل المشرفين'), actions: [
            if (c.isDev)
              TextButton.icon(
                onPressed: () async {
                  final ok = await ModChat.setOpen(!open);
                  if (context.mounted) toast(context, !ok ? 'تعذّر' : (open ? 'أُغلقت: لا يكتب فيها غيرك' : 'فُتحت للمشرفين'));
                },
                icon: Icon(open ? Icons.lock_open_rounded : Icons.lock_outline_rounded),
                label: Text(open ? 'أغلقها' : 'افتحها'),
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
            if (!open)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                color: const Color(0xFFB3261E).withValues(alpha: 0.08),
                child: Text(c.isDev ? 'مغلقة الآن: أنت وحدك تكتب.' : 'أغلقها المطوّر الآن. تقرأ ولا تكتب.', textAlign: TextAlign.center, style: const TextStyle(color: Color(0xFFB3261E))),
              ),
            Expanded(
              child: snap.hasError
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
                                      if ('${m['text'] ?? ''}'.isNotEmpty) SelectableText('${m['text']}', style: TextStyle(fontSize: 16, height: 1.6, color: C.ink(context))),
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
                                );
                              },
                            ),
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
            if (open || c.isDev)
              SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 6, 12, 8),
                  child: Row(children: [
                    IconButton(tooltip: 'أرسل صورة', onPressed: busy ? null : _sendPic, icon: Icon(Icons.add_photo_alternate_outlined, color: C.accent(context))),
                    Expanded(child: TextField(controller: t, minLines: 1, maxLines: 4, decoration: const InputDecoration(hintText: 'اكتب للمشرفين…'))),
                    const SizedBox(width: 6),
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
