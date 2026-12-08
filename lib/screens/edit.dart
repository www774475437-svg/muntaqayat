import 'package:flutter/material.dart';

import '../data.dart';
import '../services/cloud.dart';
import '../ui.dart';

/// The developer, or a supervisor given «تحرير»: correct a piece — the poet's name and the wording or vowelling of each
/// hemistich. The correction goes to every reader; «أرجِع الأصل» takes it back.
class EditPieceScreen extends StatefulWidget {
  /// 'p:<selection number>' for a selection of the book, 's:<piece id>' for a shown piece.
  final String editKey;
  final String poet;
  final List<List<String>> lines;
  const EditPieceScreen({super.key, required this.editKey, required this.poet, required this.lines});

  EditPieceScreen.poem(Poem p, {super.key})
      : editKey = p.fromShahid ? 's:${p.shahidId}' : 'p:${p.id}',
        poet = p.poet,
        lines = p.lines;

  EditPieceScreen.piece(Shahid x, {super.key})
      : editKey = 's:${x.id}',
        poet = x.poet,
        lines = x.lines;

  @override
  State<EditPieceScreen> createState() => _EditPieceState();
}

class _EditPieceState extends State<EditPieceScreen> {
  late final _poet = TextEditingController(text: widget.poet);
  late final _lines = [
    for (final l in widget.lines) [for (final h in l) TextEditingController(text: h)]
  ];

  /// Which original verse each row was (-1 for a verse added here): an emptied half keeps the original.
  late final _from = [for (var i = 0; i < widget.lines.length; i++) i];
  bool _changed = false;

  void _add(int at) => setState(() {
        _lines.insert(at, [TextEditingController(), TextEditingController()]);
        _from.insert(at, -1);
        _changed = true;
      });

  void _move(int i, int to) {
    if (to < 0 || to >= _lines.length) return;
    setState(() {
      _lines.insert(to, _lines.removeAt(i));
      _from.insert(to, _from.removeAt(i));
      _changed = true;
    });
  }

  Future<void> _remove(int i) async {
    if (_lines.length <= 1) {
      toast(context, 'لا يُحذف البيت الوحيد. لإخفاء القطعة كلها استعمل «إخفاء».');
      return;
    }
    final yes = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('حذف البيت'),
        content: Text('يُحذف البيت ${Ar.num(i + 1)} من هذه القطعة عند كل القرّاء (و«أرجِع الأصل» يعيده). أتحذفه؟'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('لا')),
          FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('احذف')),
        ],
      ),
    );
    if (yes != true || !mounted) return;
    setState(() {
      for (final c in _lines.removeAt(i)) {
        c.dispose();
      }
      _from.removeAt(i);
      _changed = true;
    });
  }

  @override
  void dispose() {
    _poet.dispose();
    for (final l in _lines) {
      for (final c in l) {
        c.dispose();
      }
    }
    super.dispose();
  }

  bool busy = false;

  Future<void> _send({String? poet, List<List<String>>? lines}) async {
    setState(() => busy = true);
    final first = (lines ?? widget.lines).isEmpty ? '' : (lines ?? widget.lines).first.join(' … ');
    final ok = await Cloud.i.setEdit(widget.editKey, poet: poet, lines: lines, note: first);
    if (!mounted) return;
    setState(() => busy = false);
    if (!ok) {
      toast(context, 'تعذّر الحفظ. تحقّق من الإنترنت ومن صلاحيتك ثم أعد المحاولة.');
      return;
    }
    // The verse was corrected: offer to take off the red marks that asked for it.
    if (lines != null && Cloud.i.canTag && !Cloud.i.myEditsWait) {
      final k = widget.editKey;
      final id = k.substring(2);
      final x = k.startsWith('s:') ? Library.shahidOf(id) : null;
      final piece = k.startsWith('p:') ? Library.byId[int.tryParse(id)] : (x == null ? null : Poem.ofShahid(x));
      if (piece != null && piece.flags.isNotEmpty) {
        final off = await showDialog<bool>(
          context: context,
          builder: (d) => AlertDialog(
            title: const Text('العلامات الحمراء'),
            content: Text('على هذا المقطع: ${piece.flags.join('، ')}.\nهل أصلحتَ ما تدلّ عليه؟ إن نعم حذفتُها عند كل القرّاء.'),
            actions: [
              TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('أبقِها')),
              FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('احذف العلامات')),
            ],
          ),
        );
        if (off == true) await Cloud.i.setTags(piece.tagKey, '${piece.poet}: ${piece.firstVerse.first}', const [], before: piece.flags);
        if (!mounted) return;
      }
    }
    toast(context, Cloud.i.myEditsWait ? 'أُرسل تعديلك، ويظهر للقرّاء حين يوافق المطوّر.' : (poet == null && lines == null ? 'أُرجع إلى الأصل' : 'حُفظ التعديل ويصل إلى القرّاء'));
    Navigator.pop(context);
  }

  void _save() {
    // An emptied hemistich keeps what it had: a verse never loses a half by mistake.
    final lines = <List<String>>[];
    for (var i = 0; i < _lines.length; i++) {
      final o = _from[i];
      final row = <String>[];
      for (var j = 0; j < _lines[i].length; j++) {
        final t = _lines[i][j].text.trim();
        if (t.isNotEmpty) {
          row.add(t);
        } else if (o >= 0 && j < widget.lines[o].length) {
          row.add(widget.lines[o][j]);
        }
      }
      // a new verse left empty is dropped
      if (row.isNotEmpty) lines.add(row);
    }
    if (lines.isEmpty) {
      toast(context, 'لا أبيات تُحفظ.');
      return;
    }
    final poet = _poet.text.trim();
    _send(poet: poet.isEmpty ? widget.poet : poet, lines: lines);
  }

  void _reset() => _send();

  InputDecoration _box(BuildContext context, String label) => InputDecoration(
        labelText: label,
        filled: true,
        fillColor: C.card(context),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide(color: C.line(context))),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide(color: C.line(context))),
      );

  @override
  Widget build(BuildContext context) {
    final edited = Store.i.edits.containsKey(widget.editKey);
    return Scaffold(
      appBar: AppBar(title: const Text('تحرير')),
      body: ListView(padding: pagePad(context, const EdgeInsets.fromLTRB(16, 0, 16, 40)), children: [
        Text('عدّل اسم الشاعر (لنقل القطعة إلى شاعر آخر اكتب اسمه أو اختره)، أو نصّ الأبيات وتشكيلها، وأضف بيتاً أو احذفه أو غيّر ترتيبه بالأزرار بجانب كل بيت، ثم احفظ.', style: TextStyle(fontSize: 14.5, color: C.muted(context))),
        const SizedBox(height: 14),
        TextField(controller: _poet, onChanged: (_) => setState(() {}), style: const TextStyle(fontSize: 18), decoration: _box(context, 'اسم الشاعر')),
        // Names the app already has: a tap writes the name exactly, so the piece joins that poet's page.
        // A name that is not here opens a new page for its poet.
        Builder(builder: (context) {
          final q = Ar.norm(_poet.text.trim());
          if (q.length < 2) return const SizedBox.shrink();
          final hits = [
            for (final n in Library.poetByName.keys)
              if (n != _poet.text.trim() && Ar.norm(n).contains(q)) n
          ].take(6).toList();
          if (hits.isEmpty) {
            return Library.poetByName.containsKey(_poet.text.trim())
                ? const SizedBox.shrink()
                : Padding(
                    padding: const EdgeInsets.fromLTRB(6, 8, 6, 0),
                    child: Text('اسم جديد: ستُنشأ له صفحة شاعر عند الحفظ.', style: TextStyle(fontSize: 13.5, color: C.muted(context))),
                  );
          }
          return Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Wrap(spacing: 6, runSpacing: 2, children: [
              for (final n in hits)
                ActionChip(
                  label: Text(n),
                  onPressed: () => setState(() {
                    _poet.text = n;
                    _poet.selection = TextSelection.collapsed(offset: n.length);
                  }),
                ),
            ]),
          );
        }),
        for (var i = 0; i < _lines.length; i++) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(6, 14, 0, 4),
            child: Row(children: [
              Expanded(
                child: Text(_from[i] < 0 ? 'البيت ${Ar.num(i + 1)} (جديد)' : 'البيت ${Ar.num(i + 1)}',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: C.accent(context))),
              ),
              IconButton(tooltip: 'قدّمه', visualDensity: VisualDensity.compact, onPressed: i == 0 ? null : () => _move(i, i - 1), icon: const Icon(Icons.arrow_upward_rounded, size: 20)),
              IconButton(tooltip: 'أخّره', visualDensity: VisualDensity.compact, onPressed: i == _lines.length - 1 ? null : () => _move(i, i + 1), icon: const Icon(Icons.arrow_downward_rounded, size: 20)),
              IconButton(tooltip: 'أضف بيتاً بعده', visualDensity: VisualDensity.compact, onPressed: () => _add(i + 1), icon: const Icon(Icons.add_rounded, size: 21)),
              IconButton(tooltip: 'احذفه', visualDensity: VisualDensity.compact, onPressed: () => _remove(i), icon: const Icon(Icons.delete_outline_rounded, size: 20, color: Color(0xFFB3261E))),
            ]),
          ),
          for (var j = 0; j < _lines[i].length; j++)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: TextField(
                controller: _lines[i][j],
                maxLines: null,
                style: const TextStyle(fontFamily: verseFont, fontSize: 22, height: 1.7),
                decoration: _box(context, _lines[i].length == 1 ? 'النص' : (j == 0 ? 'الصدر' : 'العجز')),
              ),
            ),
        ],
        const SizedBox(height: 10),
        OutlinedButton.icon(onPressed: () => _add(_lines.length), icon: const Icon(Icons.add_rounded), label: const Text('أضف بيتاً في الآخر')),
        if (_changed)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text('غيّرتَ عدد الأبيات أو ترتيبها: اضغط «حفظ» ليصل ذلك إلى القرّاء.', style: TextStyle(fontSize: 13.5, color: C.muted(context))),
          ),
        const SizedBox(height: 14),
        FilledButton.icon(
          style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14)),
          onPressed: busy ? null : _save,
          icon: const Icon(Icons.check_rounded),
          label: const Text('حفظ', style: TextStyle(fontSize: 17)),
        ),
        if (edited) ...[
          const SizedBox(height: 10),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14)),
            onPressed: busy ? null : _reset,
            icon: const Icon(Icons.undo_rounded),
            label: const Text('أرجِع الأصل', style: TextStyle(fontSize: 16)),
          ),
        ],
      ]),
    );
  }
}
