import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data.dart';
import '../services/cloud.dart';
import '../ui.dart';

/// Arabic-Indic digits as plain ones, so a typed verse number is read either way.
String _ascii(String s) => s.split('').map((c) {
      final i = '٠١٢٣٤٥٦٧٨٩'.indexOf(c);
      return i < 0 ? c : '$i';
    }).join();

/// «تحرير المنظومة»: the developer, or a supervisor given «تحرير» or «متون», corrects the verses of a
/// poem for memorizing, vowels them, adds verses, removes them and puts them in order.
/// Nothing leaves the phone until «احفظ وانشر»: then one write carries it to every reader.
class MatnEditScreen extends StatefulWidget {
  final Matn matn;
  const MatnEditScreen({super.key, required this.matn});
  @override
  State<MatnEditScreen> createState() => _MatnEditState();
}

class _MatnEditState extends State<MatnEditScreen> {
  Matn get m => widget.matn;
  late List<List<String>> lines;
  late List<int> from; // which shipped verse each one was; -1 for a verse written here
  bool dirty = false, busy = false;
  String q = '';

  @override
  void initState() {
    super.initState();
    final x = Store.i.edits['m:${m.id}'];
    final delta = x == null ? null : (x['ref'] != null ? Store.i.matnBig(m.id, x['ref']) : x['lines']);
    if (delta is List && delta.isNotEmpty) {
      final (l, f) = Matn.expand(m.orig, delta);
      lines = [for (final v in l) [...v]];
      from = [...f];
    } else {
      lines = [for (final v in m.orig) [...v]];
      from = [for (var i = 0; i < m.orig.length; i++) i];
    }
  }

  void _change(VoidCallback f) => setState(() {
        f();
        dirty = true;
      });

  Future<void> _publish() async {
    if (lines.isEmpty) {
      toast(context, 'لا أبيات تُحفظ.');
      return;
    }
    setState(() => busy = true);
    final ok = await Cloud.i.setMatn(m, Matn.pack(m.orig, lines, from));
    if (!mounted) return;
    setState(() {
      busy = false;
      if (ok) dirty = false;
    });
    toast(context, ok ? 'حُفظ التعديل ويصل إلى القرّاء' : 'تعذّر الحفظ. تحقّق من الإنترنت ومن صلاحيتك ثم أعد المحاولة.');
  }

  Future<void> _reset() async {
    final yes = await _ask('إرجاع الأصل', 'تُلغى كل التعديلات على هذه المنظومة وتعود كما جاءت مع التطبيق. أترجعها؟', 'أرجِع الأصل');
    if (!yes || !mounted) return;
    setState(() => busy = true);
    final ok = await Cloud.i.setMatn(m, null);
    if (!mounted) return;
    if (ok) {
      Navigator.pop(context);
      toast(context, 'أُرجعت إلى الأصل');
    } else {
      setState(() => busy = false);
      toast(context, 'تعذّر ذلك. تحقّق من الإنترنت.');
    }
  }

  Future<bool> _ask(String title, String text, String yes) async =>
      await showDialog<bool>(
        context: context,
        builder: (d) => AlertDialog(
          title: Text(title),
          content: Text(text),
          actions: [
            TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('لا')),
            FilledButton(onPressed: () => Navigator.pop(d, true), child: Text(yes)),
          ],
        ),
      ) ??
      false;

  InputDecoration _box(BuildContext c, String label) => InputDecoration(
        labelText: label,
        filled: true,
        fillColor: C.card(c),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide(color: C.line(c))),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide(color: C.line(c))),
      );

  /// Writes or corrects one verse. [at] is its place; [add] puts a new verse there instead.
  Future<void> _verse(int at, {bool add = false}) async {
    final a = TextEditingController(text: add ? '' : lines[at][0]);
    final b = TextEditingController(text: add ? '' : (lines[at].length > 1 ? lines[at][1] : ''));
    final r = await showModalBottomSheet<List<String>>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (s) => Padding(
        padding: EdgeInsets.fromLTRB(18, 0, 18, 18 + MediaQuery.viewInsetsOf(s).bottom),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(add ? 'بيت جديد في الموضع ${Ar.num(at + 1)}' : 'البيت ${Ar.num(at + 1)}', style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700)),
          const SizedBox(height: 12),
          TextField(controller: a, autofocus: add, maxLines: null, style: const TextStyle(fontFamily: verseFont, fontSize: 22, height: 1.7), decoration: _box(s, 'الصدر')),
          const SizedBox(height: 10),
          TextField(controller: b, maxLines: null, style: const TextStyle(fontFamily: verseFont, fontSize: 22, height: 1.7), decoration: _box(s, 'العجز')),
          const SizedBox(height: 14),
          FilledButton.icon(
            style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 13)),
            onPressed: () {
              final x = a.text.trim(), y = b.text.trim();
              if (x.isEmpty) {
                toast(s, 'اكتب الصدر أولاً.');
                return;
              }
              Navigator.pop(s, [x, if (y.isNotEmpty) y]);
            },
            icon: const Icon(Icons.check_rounded),
            label: Text(add ? 'أضف البيت' : 'تمّ', style: const TextStyle(fontSize: 16.5)),
          ),
        ]),
      ),
    );
    if (r == null || !mounted) return;
    _change(() {
      if (add) {
        lines.insert(at, r);
        from.insert(at, -1);
      } else {
        lines[at] = r;
      }
    });
  }

  void _move(int i, int to) {
    if (to < 0 || to >= lines.length || to == i) return;
    _change(() {
      final l = lines.removeAt(i);
      final f = from.removeAt(i);
      lines.insert(to, l);
      from.insert(to, f);
    });
  }

  Future<void> _moveTo(int i) async {
    final c = TextEditingController(text: '${i + 1}');
    final r = await showDialog<int>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('انقل البيت إلى رقم'),
        content: TextField(controller: c, autofocus: true, keyboardType: TextInputType.number, decoration: InputDecoration(hintText: 'من ١ إلى ${Ar.num(lines.length)}')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(d, int.tryParse(_ascii(c.text.trim()))), child: const Text('انقل')),
        ],
      ),
    );
    if (r == null || !mounted) return;
    _move(i, (r - 1).clamp(0, lines.length - 1));
  }

  void _menu(int i) {
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      builder: (s) {
        Widget row(IconData icon, String t, VoidCallback f, {Color? color}) => ListTile(
              dense: true,
              leading: Icon(icon, color: color),
              title: Text(t, style: TextStyle(fontSize: 16, color: color)),
              onTap: () {
                Navigator.pop(s);
                f();
              },
            );
        return SafeArea(
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Padding(padding: const EdgeInsets.fromLTRB(22, 0, 22, 8), child: VerseLines(lines[i], size: 20, number: i + 1)),
              row(Icons.edit_rounded, 'عدّل النص والتشكيل', () => _verse(i)),
              row(Icons.vertical_align_top_rounded, 'أضف بيتاً قبله', () => _verse(i, add: true)),
              row(Icons.vertical_align_bottom_rounded, 'أضف بيتاً بعده', () => _verse(i + 1, add: true)),
              if (i > 0) row(Icons.arrow_upward_rounded, 'قدّمه بيتاً', () => _move(i, i - 1)),
              if (i < lines.length - 1) row(Icons.arrow_downward_rounded, 'أخّره بيتاً', () => _move(i, i + 1)),
              row(Icons.swap_vert_rounded, 'انقله إلى رقم…', () => _moveTo(i)),
              row(Icons.delete_outline_rounded, 'احذف البيت', () async {
                if (await _ask('حذف البيت', 'يُحذف البيت ${Ar.num(i + 1)} من المنظومة. أتحذفه؟', 'احذف') && mounted) {
                  _change(() {
                    lines.removeAt(i);
                    from.removeAt(i);
                  });
                }
              }, color: const Color(0xFFB3261E)),
            ]),
          ),
        );
      },
    );
  }

  String get _allText => [for (final l in lines) l.join('\n')].join('\n\n');

  /// Reads verses from pasted text: each verse is two lines (its two halves), with an empty line
  /// between verses; or, with no empty lines, the lines are taken two by two.
  static List<List<String>> parse(String text) {
    final t = text.replaceAll('\r', '').replaceAll('‏', '').trim();
    if (t.isEmpty) return [];
    final out = <List<String>>[];
    if (RegExp(r'\n\s*\n').hasMatch(t)) {
      for (final block in t.split(RegExp(r'\n\s*\n'))) {
        final h = [for (final x in block.split('\n')) if (x.trim().isNotEmpty && x.trim() != '..') x.trim()];
        if (h.isEmpty) continue;
        out.add(h.length <= 2 ? h : [h.first, h.skip(1).join(' ')]);
      }
    } else {
      final h = [for (final x in t.split('\n')) if (x.trim().isNotEmpty && x.trim() != '..') x.trim()];
      for (var i = 0; i < h.length; i += 2) {
        out.add([h[i], if (i + 1 < h.length) h[i + 1]]);
      }
    }
    return out;
  }

  /// Pasting many verses at once: added at the end, or in place of the whole text (for a text
  /// vowelled outside the app and brought back).
  Future<void> _paste({required bool replace}) async {
    final c = TextEditingController();
    final r = await Navigator.of(context).push<List<List<String>>>(MaterialPageRoute(
      builder: (_) => Scaffold(
        appBar: AppBar(title: Text(replace ? 'استبدال النص كله' : 'إضافة أبيات')),
        body: ListView(padding: pagePad(context, const EdgeInsets.fromLTRB(16, 0, 16, 30)), children: [
          Text(
            replace
                ? 'الصق هنا المنظومة كلها (مشكولة مثلاً) بالهيئة نفسها التي ينسخها زر «انسخ النص كله»: كل بيت في سطرين (الصدر ثم العجز)، وبين كل بيتين سطر فارغ. إن طابق عدد الأبيات عددها الآن بقي كل بيت في مكانه.'
                : 'اكتب أو الصق الأبيات: كل بيت في سطرين (الصدر ثم العجز)، وبين كل بيتين سطر فارغ. تُضاف في آخر المنظومة، ثم تنقلها حيث تشاء.',
            style: TextStyle(fontSize: 14.5, height: 1.6, color: C.muted(context)),
          ),
          const SizedBox(height: 12),
          TextField(controller: c, autofocus: true, minLines: 10, maxLines: null, style: const TextStyle(fontFamily: verseFont, fontSize: 20, height: 1.7), decoration: _box(context, 'الأبيات')),
          const SizedBox(height: 14),
          Builder(
            builder: (b) => FilledButton.icon(
              style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 13)),
              onPressed: () {
                final v = parse(c.text);
                if (v.isEmpty) {
                  toast(b, 'لا أبيات في النص.');
                  return;
                }
                Navigator.pop(b, v);
              },
              icon: const Icon(Icons.check_rounded),
              label: Text(replace ? 'استبدل' : 'أضف', style: const TextStyle(fontSize: 16.5)),
            ),
          ),
        ]),
      ),
    ));
    if (r == null || !mounted) return;
    if (replace) {
      if (r.length != lines.length &&
          !await _ask('عدد الأبيات مختلف', 'في النص الملصق ${Ar.verses(r.length)}، وفي المنظومة الآن ${Ar.verses(lines.length)}. أتستبدل النص كله بالملصق؟', 'استبدل')) {
        return;
      }
      if (!mounted) return;
      _change(() {
        final keep = r.length == lines.length;
        lines = r;
        from = keep ? from : [for (var i = 0; i < r.length; i++) i < m.orig.length ? i : -1];
      });
      toast(context, 'استُبدل النص: راجعه ثم اضغط «احفظ وانشر».');
    } else {
      _change(() {
        lines.addAll(r);
        from.addAll([for (final _ in r) -1]);
      });
      toast(context, 'أُضيفت ${Ar.verses(r.length)} في الآخر.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final n = Ar.norm(q);
    final shown = [
      for (var i = 0; i < lines.length; i++)
        if (n.length < 2 || Ar.norm(lines[i].join(' ')).contains(n) || '${i + 1}' == _ascii(q.trim())) i
    ];
    final edited = Store.i.edits.containsKey('m:${m.id}');
    return PopScope(
      canPop: !dirty,
      onPopInvokedWithResult: (did, _) async {
        if (did) return;
        final nav = Navigator.of(context);
        if (await _ask('لم تُحفظ التعديلات', 'خرجت قبل «احفظ وانشر» فتضيع تعديلاتك. أتخرج؟', 'اخرج')) nav.pop();
      },
      child: Scaffold(
        appBar: AppBar(title: Text('تحرير: ${m.title}')),
        bottomNavigationBar: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 10),
            child: FilledButton.icon(
              style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14)),
              onPressed: busy || !dirty ? null : _publish,
              icon: busy ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.cloud_upload_outlined),
              label: Text(dirty ? 'احفظ وانشر (${Ar.verses(lines.length)})' : 'لا تعديل جديد', style: const TextStyle(fontSize: 16.5)),
            ),
          ),
        ),
        body: CustomScrollView(slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
            sliver: SliverList.list(children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: C.soft(context), borderRadius: BorderRadius.circular(14)),
                child: Text(
                  'اضغط أي بيت لتعدّل نصّه وتشكيله، أو لتضيف بيتاً قبله أو بعده، أو لتنقله أو تحذفه. لا يصل شيء إلى القرّاء حتى تضغط «احفظ وانشر» في الأسفل.',
                  style: TextStyle(fontSize: 14.5, height: 1.6, color: C.ink(context)),
                ),
              ),
              const SizedBox(height: 10),
              Wrap(spacing: 8, runSpacing: 4, children: [
                ActionChip(avatar: const Icon(Icons.add_rounded, size: 18), label: const Text('أضف أبياتاً'), onPressed: () => _paste(replace: false)),
                ActionChip(
                  avatar: const Icon(Icons.copy_all_rounded, size: 18),
                  label: const Text('انسخ النص كله'),
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: _allText));
                    toast(context, 'نُسخت ${Ar.verses(lines.length)}');
                  },
                ),
                ActionChip(avatar: const Icon(Icons.content_paste_go_rounded, size: 18), label: const Text('الصق النص كله (للتشكيل)'), onPressed: () => _paste(replace: true)),
                if (edited) ActionChip(avatar: const Icon(Icons.undo_rounded, size: 18), label: const Text('أرجِع الأصل'), onPressed: busy ? null : _reset),
              ]),
              const SizedBox(height: 8),
              TextField(
                decoration: const InputDecoration(hintText: 'ابحث بكلمة من البيت أو برقمه', prefixIcon: Icon(Icons.search_rounded)),
                onChanged: (v) => setState(() => q = v),
              ),
              const SizedBox(height: 8),
              if (lines.isEmpty) const EmptyNote(Icons.edit_note_rounded, 'لا أبيات بعد. اضغط «أضف أبياتاً».'),
            ]),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 30),
            sliver: SliverList.builder(
              itemCount: shown.length,
              itemBuilder: (c, k) {
                final i = shown[k];
                final changed = from[i] < 0 || from[i] >= m.orig.length || m.orig[from[i]].join('\n') != lines[i].join('\n');
                return Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: SoftCard(
                    padding: const EdgeInsets.fromLTRB(12, 8, 6, 8),
                    onTap: () => _menu(i),
                    child: Row(children: [
                      Expanded(child: VerseLines(lines[i], size: 20, number: i + 1)),
                      if (changed) Padding(padding: const EdgeInsets.symmetric(horizontal: 4), child: Icon(from[i] < 0 ? Icons.fiber_new_outlined : Icons.edit_outlined, size: 18, color: C.accent(c))),
                      Icon(Icons.more_vert_rounded, color: C.muted(c)),
                    ]),
                  ),
                );
              },
            ),
          ),
        ]),
      ),
    );
  }
}
