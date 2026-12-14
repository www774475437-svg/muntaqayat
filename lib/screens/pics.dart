import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../services/cloud.dart';
import '../ui.dart';
import 'vault.dart' show prepareJpeg;
import 'voicenote.dart';

/// Pictures the developer and the supervisors send in the forum and in «رسائل المشرفين».
/// A picture is one small record of its own (`pics/{id}`), and the message only carries its
/// number, so the day's record of messages stays light. A phone reads a picture once and keeps it.
class Pics {
  static const maxBytes = 420 * 1000;
  static CollectionReference<Map<String, dynamic>> get _col => FirebaseFirestore.instance.collection('pics');
  static final _mem = <String, Uint8List?>{};

  /// The records that are voice messages, each with its length in milliseconds.
  static final voice = <String, int>{};

  /// Only the developer and the supervisors send pictures.
  static bool get canSend => Cloud.i.isStaff;

  /// Lets the sender choose a picture from his phone and stores it. [where] is «forum» (seen by
  /// every reader) or «mod» (seen by the supervisors only). Returns its number, or null.
  static Future<String?> pickAndUpload(BuildContext context, String where) async {
    if (!canSend) return null;
    final x = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 1280, imageQuality: 88);
    if (x == null) return null;
    final bytes = await prepareJpeg(await x.readAsBytes(), maxBytes: maxBytes);
    if (bytes == null || bytes.length > 700 * 1000) {
      if (context.mounted) toast(context, 'تعذّر تجهيز الصورة. اختر صورة أخرى.');
      return null;
    }
    final r = Random.secure();
    final id = List.generate(16, (_) => 'abcdefghijklmnopqrstuvwxyz0123456789'[r.nextInt(36)]).join();
    try {
      await _col.doc(id).set({'uid': Cloud.i.uid, 'name': Cloud.i.name, 'where': where, 'at': DateTime.now().millisecondsSinceEpoch, 'data': base64Encode(bytes)});
      _mem[id] = bytes;
      return id;
    } catch (_) {
      if (context.mounted) toast(context, 'تعذّر رفع الصورة. تحقّق من الإنترنت أو من صلاحيتك.');
      return null;
    }
  }

  /// The mark a conversation message carries in place of a picture: «[[pic:number]]».
  static String mark(String id) => '[[pic:$id]]';
  static String? idIn(String text) => RegExp(r'^\[\[pic:([a-z0-9]+)\]\]').firstMatch(text.trim())?.group(1);

  /// A picture in the conversation between a reader and the developer. [to] is the reader's
  /// account: only he, the developer and the messages' supervisors can open it. It stays on the
  /// server thirty days, and on the phones that opened it for good.
  static Future<String?> pickAndUploadDm(BuildContext context, String to) async {
    final x = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 1280, imageQuality: 88);
    if (x == null) return null;
    final bytes = await prepareJpeg(await x.readAsBytes(), maxBytes: maxBytes);
    if (bytes == null || bytes.length > 700 * 1000) {
      if (context.mounted) toast(context, 'تعذّر تجهيز الصورة. اختر صورة أخرى.');
      return null;
    }
    final r = Random.secure();
    final id = List.generate(16, (_) => 'abcdefghijklmnopqrstuvwxyz0123456789'[r.nextInt(36)]).join();
    final now = DateTime.now().millisecondsSinceEpoch;
    try {
      await _col.doc(id).set({'uid': Cloud.i.uid, 'name': Cloud.i.name, 'where': 'dm', 'to': to, 'at': now, 'dmAt': now, 'data': base64Encode(bytes)});
      _mem[id] = bytes;
      return id;
    } catch (_) {
      if (context.mounted) toast(context, 'تعذّر رفع الصورة. تحقّق من الإنترنت.');
      return null;
    }
  }

  /// The picture's bytes: from memory, then from what the phone kept, then from the server.
  static Future<Uint8List?> load(String id) async {
    if (_mem.containsKey(id)) return _mem[id];
    Map<String, dynamic>? d;
    try {
      d = (await _col.doc(id).get(const GetOptions(source: Source.cache))).data();
    } catch (_) {}
    if (d == null) {
      try {
        d = (await _col.doc(id).get()).data();
      } catch (_) {
        return null;
      }
    }
    try {
      if (d != null && d['v'] is num) voice[id] = (d['v'] as num).toInt();
      return _mem[id] = d == null ? null : base64Decode('${d['data']}');
    } catch (_) {
      return _mem[id] = null;
    }
  }

  static Future<void> delete(String id) async {
    try {
      await _col.doc(id).delete();
    } catch (_) {}
    _mem.remove(id);
  }
}

/// A picture inside a message. A tap opens it full screen, where it can be zoomed.
class PicView extends StatefulWidget {
  final String id;
  const PicView(this.id, {super.key});
  @override
  State<PicView> createState() => _PicViewState();
}

class _PicViewState extends State<PicView> {
  late final Future<Uint8List?> job = Pics.load(widget.id);
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 6),
        child: FutureBuilder<Uint8List?>(
          future: job,
          builder: (context, s) {
            if (s.connectionState != ConnectionState.done) {
              return Container(height: 150, alignment: Alignment.center, decoration: BoxDecoration(color: C.bg(context), borderRadius: BorderRadius.circular(14)), child: const CircularProgressIndicator(strokeWidth: 2));
            }
            final b = s.data;
            if (b == null) return Text('تعذّر عرضها', style: TextStyle(fontSize: 13, color: C.muted(context)));
            if (Pics.voice.containsKey(widget.id)) return VoiceNoteView(widget.id, b, Pics.voice[widget.id]!);
            return GestureDetector(
              onTap: () => Navigator.of(context, rootNavigator: true).push(MaterialPageRoute(fullscreenDialog: true, builder: (_) => _FullPic(b))),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: ConstrainedBox(constraints: const BoxConstraints(maxHeight: 280), child: Image.memory(b, fit: BoxFit.cover, gaplessPlayback: true)),
              ),
            );
          },
        ),
      );
}

class _FullPic extends StatelessWidget {
  final Uint8List bytes;
  const _FullPic(this.bytes);
  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(backgroundColor: Colors.black, foregroundColor: Colors.white),
        body: Center(child: InteractiveViewer(maxScale: 5, child: Image.memory(bytes))),
      );
}
