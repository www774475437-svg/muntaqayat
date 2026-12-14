import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';
import 'package:cloud_firestore/cloud_firestore.dart' hide Source;
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

import '../data.dart';
import '../services/cloud.dart';
import '../ui.dart';

/// Voice messages in the chats. Only the developer records them, and a supervisor he gave «تسجيل صوتي».
/// A recording is one small record beside the pictures (`pics/{id}`, with its length under 'v'), so the
/// message only carries its number; a phone reads it once and keeps it.
class VoiceNotes {
  static const maxSeconds = 90;
  static bool get canSend => Cloud.i.isDev || Store.i.developer || Cloud.i.can('تسجيل صوتي');

  /// Opens the recorder, and stores what was recorded. [where] is «forum», «mod» or «dm» (then [to] is the
  /// reader's account). Returns the record's number, or null when nothing was sent.
  static Future<String?> recordAndUpload(BuildContext context, String where, {String to = ''}) async {
    if (!canSend) return null;
    final r = await showGlassSheet<(Uint8List, int)>(context: context, showDragHandle: true, isDismissible: false, builder: (_) => const _Recorder());
    if (r == null) return null;
    final rnd = Random.secure();
    final id = List.generate(16, (_) => 'abcdefghijklmnopqrstuvwxyz0123456789'[rnd.nextInt(36)]).join();
    final now = DateTime.now().millisecondsSinceEpoch;
    try {
      await FirebaseFirestore.instance.collection('pics').doc(id).set({
        'uid': Cloud.i.uid,
        'name': Cloud.i.name,
        'where': where,
        if (where == 'dm') 'to': to,
        'at': now,
        if (where == 'dm') 'dmAt': now,
        'v': r.$2,
        'data': base64Encode(r.$1),
      });
      return id;
    } catch (_) {
      if (context.mounted) toast(context, 'تعذّر رفع التسجيل. تحقّق من الإنترنت أو من صلاحيتك.');
      return null;
    }
  }

  static String clock(int ms) {
    final s = (ms / 1000).round();
    return '${Ar.num(s ~/ 60)}:${Ar.num(s % 60).padLeft(2, '٠')}';
  }
}

class _Recorder extends StatefulWidget {
  const _Recorder();
  @override
  State<_Recorder> createState() => _RecorderState();
}

class _RecorderState extends State<_Recorder> {
  final _rec = AudioRecorder();
  String? _path;
  bool on = false, done = false, busy = false;
  int ms = 0, _from = 0;
  Timer? _tick, _cap;

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    if (!await _rec.hasPermission()) {
      if (mounted) {
        toast(context, 'اسمح للتطبيق بالميكروفون من إعدادات الجوال');
        Navigator.pop(context);
      }
      return;
    }
    final d = await getTemporaryDirectory();
    _path = '${d.path}/note_${DateTime.now().millisecondsSinceEpoch}.m4a';
    await _rec.start(const RecordConfig(encoder: AudioEncoder.aacLc, bitRate: 24000, sampleRate: 16000, numChannels: 1), path: _path!);
    _from = DateTime.now().millisecondsSinceEpoch;
    _cap = Timer(const Duration(seconds: VoiceNotes.maxSeconds), _stop);
    _tick = Timer.periodic(const Duration(milliseconds: 250), (_) {
      if (mounted) setState(() => ms = DateTime.now().millisecondsSinceEpoch - _from);
    });
    if (mounted) setState(() => on = true);
  }

  Future<void> _stop() async {
    if (!on) return;
    _tick?.cancel();
    _cap?.cancel();
    await _rec.stop();
    if (mounted) {
      setState(() {
        on = false;
        done = true;
        ms = DateTime.now().millisecondsSinceEpoch - _from;
      });
    }
  }

  Future<void> _send() async {
    if (busy) return;
    setState(() => busy = true);
    if (on) await _stop();
    try {
      final b = await File(_path!).readAsBytes();
      if (mounted) Navigator.pop(context, (b, ms));
    } catch (_) {
      if (mounted) Navigator.pop(context);
    }
  }

  @override
  void dispose() {
    _tick?.cancel();
    _cap?.cancel();
    _rec.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const red = Color(0xFFB3261E);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 0, 22, 18),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(on ? Icons.mic_rounded : Icons.mic_none_rounded, size: 46, color: on ? red : C.muted(context)),
          const SizedBox(height: 6),
          Text(VoiceNotes.clock(ms), style: TextStyle(fontSize: 30, fontWeight: FontWeight.w800, color: C.ink(context))),
          Text(on ? 'يسجّل الآن… أقصاه دقيقة ونصف' : (done ? 'انتهى التسجيل' : 'يجهّز الميكروفون…'), style: TextStyle(color: C.muted(context))),
          const SizedBox(height: 16),
          Row(children: [
            Expanded(
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(foregroundColor: red, side: const BorderSide(color: Color(0x88B3261E))),
                onPressed: () async {
                  if (on) await _stop();
                  if (context.mounted) Navigator.pop(context);
                },
                icon: const Icon(Icons.delete_outline_rounded),
                label: const Text('إلغاء'),
              ),
            ),
            const SizedBox(width: 10),
            if (on) ...[
              Expanded(child: OutlinedButton.icon(onPressed: _stop, icon: const Icon(Icons.stop_rounded), label: const Text('أوقف'))),
              const SizedBox(width: 10),
            ],
            Expanded(child: FilledButton.icon(onPressed: busy || (!on && !done) ? null : _send, icon: const Icon(Icons.send_rounded), label: const Text('أرسل'))),
          ]),
        ]),
      ),
    );
  }
}

/// A voice message inside a bubble: play, a line that fills as it plays, and its length.
class VoiceNoteView extends StatefulWidget {
  final String id;
  final Uint8List bytes;
  final int ms;
  const VoiceNoteView(this.id, this.bytes, this.ms, {super.key});
  @override
  State<VoiceNoteView> createState() => _VoiceNoteViewState();
}

class _VoiceNoteViewState extends State<VoiceNoteView> {
  final _p = AudioPlayer();
  final _subs = <StreamSubscription<dynamic>>[];
  bool playing = false;
  int pos = 0;
  late int dur = widget.ms;

  @override
  void initState() {
    super.initState();
    _subs.add(_p.onPositionChanged.listen((d) {
      if (mounted) setState(() => pos = d.inMilliseconds);
    }));
    _subs.add(_p.onDurationChanged.listen((d) {
      if (mounted && d.inMilliseconds > 0) setState(() => dur = d.inMilliseconds);
    }));
    _subs.add(_p.onPlayerComplete.listen((_) {
      if (mounted) {
        setState(() {
          playing = false;
          pos = 0;
        });
      }
    }));
  }

  Future<void> _toggle() async {
    if (playing) {
      await _p.pause();
      setState(() => playing = false);
      return;
    }
    try {
      final d = await getTemporaryDirectory();
      final f = File('${d.path}/vn_${widget.id}.m4a');
      if (!f.existsSync()) await f.writeAsBytes(widget.bytes);
      await _p.play(DeviceFileSource(f.path), position: Duration(milliseconds: pos));
      if (mounted) setState(() => playing = true);
    } catch (_) {
      if (mounted) toast(context, 'تعذّر تشغيل التسجيل');
    }
  }

  @override
  void dispose() {
    for (final s in _subs) {
      s.cancel();
    }
    _p.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final a = C.accent(context);
    return Container(
      width: 230,
      margin: const EdgeInsets.only(top: 6),
      padding: const EdgeInsetsDirectional.fromSTEB(6, 6, 12, 6),
      decoration: BoxDecoration(color: C.bg(context), borderRadius: BorderRadius.circular(26), border: Border.all(color: a.withValues(alpha: 0.35))),
      child: Row(children: [
        IconButton.filled(visualDensity: VisualDensity.compact, onPressed: _toggle, icon: Icon(playing ? Icons.pause_rounded : Icons.play_arrow_rounded)),
        const SizedBox(width: 8),
        Expanded(child: LinearProgressIndicator(value: dur <= 0 ? 0 : (pos / dur).clamp(0.0, 1.0), minHeight: 5, borderRadius: BorderRadius.circular(3))),
        const SizedBox(width: 8),
        Text(VoiceNotes.clock(playing || pos > 0 ? pos : dur), style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: C.ink(context))),
      ]),
    );
  }
}
