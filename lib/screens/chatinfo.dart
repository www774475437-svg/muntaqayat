import 'dart:convert';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data.dart';
import '../ui.dart';
import 'cloud_ui.dart' show ago;
import 'pics.dart';

/// One message as the chat's own page sees it, whatever room it came from.
class ChatItem {
  final String name, text, pic;
  final int at;

  /// Passed on (to the developer, or forwarded from another message).
  final bool forwarded;
  const ChatItem({required this.name, required this.text, required this.at, this.pic = '', this.forwarded = false});

  Map<String, dynamic> toJson(String chat, String title) => {'chat': chat, 'title': title, 'name': name, 'text': text, 'pic': pic, 'at': at};
}

/// The links in a text: web addresses, with or without «https://».
final linkRe = RegExp(r'(https?://[^\s]+|www\.[^\s]+|\b[a-z0-9-]+\.(?:com|net|org|io|me|co|app|info|sa|ye|ly|tv|dev|site|online|store|link)(?:/[^\s]*)?)', caseSensitive: false);

Future<void> openLink(String raw) async {
  final u = raw.startsWith('http') ? raw : 'https://$raw';
  final uri = Uri.tryParse(u.replaceAll(RegExp(r'[).,،؛]+$'), ''));
  if (uri != null) await launchUrl(uri, mode: LaunchMode.externalApplication);
}

/// A message's words, with every link written as a link: blue, underlined, and opening when tapped.
class LinkText extends StatelessWidget {
  final String text;
  final TextStyle style;
  final Color? linkColor;

  /// Off in a chat's bubbles, where a long press opens the message's own menu (with «نسخ»).
  final bool selectable;
  const LinkText(this.text, {super.key, required this.style, this.linkColor, this.selectable = false});

  @override
  Widget build(BuildContext context) {
    final spans = <InlineSpan>[];
    var last = 0;
    for (final m in linkRe.allMatches(text)) {
      if (m.start > last) spans.add(TextSpan(text: text.substring(last, m.start)));
      final l = m.group(0)!;
      spans.add(TextSpan(
        text: l,
        style: TextStyle(color: linkColor ?? const Color(0xFF1D7BD8), decoration: TextDecoration.underline, decorationColor: linkColor ?? const Color(0xFF1D7BD8)),
        recognizer: TapGestureRecognizer()..onTap = () => openLink(l),
      ));
      last = m.end;
    }
    if (last < text.length) spans.add(TextSpan(text: text.substring(last)));
    final all = TextSpan(style: style, children: spans);
    return selectable ? SelectableText.rich(all) : Text.rich(all);
  }
}

/// Messages the reader kept («احفظ»): on his phone only, from every room.
class SavedMsgs {
  static List<Map<String, dynamic>> _all = [];
  static bool _read = false;

  static Future<List<Map<String, dynamic>>> all() async {
    if (_read) return _all;
    final p = await SharedPreferences.getInstance();
    try {
      _all = [for (final x in jsonDecode(p.getString('savedMsgs') ?? '[]') as List) Map<String, dynamic>.from(x as Map)];
    } catch (_) {
      _all = [];
    }
    _read = true;
    return _all;
  }

  static String _key(Map m) => '${m['chat']}|${m['at']}|${m['text']}';

  static Future<bool> has(String chat, ChatItem m) async => (await all()).any((x) => _key(x) == _key(m.toJson(chat, '')));

  /// Keeps it, or lets it go if it was kept already; true when it is kept now.
  static Future<bool> toggle(String chat, String title, ChatItem m) async {
    final list = await all();
    final j = m.toJson(chat, title);
    final i = list.indexWhere((x) => _key(x) == _key(j));
    i >= 0 ? list.removeAt(i) : list.insert(0, j);
    if (list.length > 500) list.removeRange(500, list.length);
    final p = await SharedPreferences.getInstance();
    await p.setString('savedMsgs', jsonEncode(list));
    return i < 0;
  }
}

/// The long-press sheet's «احفظ» line, the same in every room.
Future<void> saveMessage(BuildContext context, String chat, String title, ChatItem m) async {
  final kept = await SavedMsgs.toggle(chat, title, m);
  if (context.mounted) toast(context, kept ? 'حُفظت في «المحفوظات»' : 'أُزيلت من المحفوظات');
}

/// A room's own page, opened from its title (as in WhatsApp): its links, its pictures, its files,
/// what was passed on, and what the reader kept.
class ChatInfoScreen extends StatefulWidget {
  final String title, chat;
  final List<ChatItem> items;
  const ChatInfoScreen({super.key, required this.title, required this.chat, required this.items});
  @override
  State<ChatInfoScreen> createState() => _ChatInfoScreenState();
}

class _ChatInfoScreenState extends State<ChatInfoScreen> {
  List<Map<String, dynamic>> saved = [];

  @override
  void initState() {
    super.initState();
    SavedMsgs.all().then((v) {
      if (mounted) setState(() => saved = [for (final x in v) if (x['chat'] == widget.chat) x]);
    });
  }

  Widget _card(BuildContext context, String name, String text, int at, {Widget? lead}) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: SoftCard(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(child: Text(name, style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: C.accent(context)))),
              Text(ago(at), style: TextStyle(fontSize: 11.5, color: C.muted(context))),
            ]),
            if (lead != null) lead,
            if (text.isNotEmpty) LinkText(text, style: TextStyle(fontSize: 15.5, height: 1.6, color: C.ink(context))),
          ]),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final items = widget.items.reversed.toList();
    final links = [
      for (final m in items)
        for (final l in linkRe.allMatches(m.text)) (m, l.group(0)!)
    ];
    final pics = [for (final m in items) if (m.pic.isNotEmpty) m];
    final fwd = [for (final m in items) if (m.forwarded) m];
    Widget empty(IconData i, String t) => EmptyNote(i, t);
    return DefaultTabController(
      length: 5,
      child: Scaffold(
        appBar: AppBar(
          title: Text(widget.title),
          bottom: TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            tabs: [
              Tab(text: 'الروابط ${Ar.num(links.length)}'),
              Tab(text: 'الصور ${Ar.num(pics.length)}'),
              const Tab(text: 'الملفات'),
              Tab(text: 'المحوَّلة ${Ar.num(fwd.length)}'),
              Tab(text: 'المحفوظات ${Ar.num(saved.length)}'),
            ],
          ),
        ),
        body: TabBarView(children: [
          links.isEmpty
              ? empty(Icons.link_off_rounded, 'لا روابط في هذه المحادثة.')
              : ListView(padding: pagePad(context, const EdgeInsets.fromLTRB(16, 12, 16, 40)), children: [
                  for (final (m, l) in links)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: SoftCard(
                        padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
                        onTap: () => openLink(l),
                        child: Row(children: [
                          Icon(Icons.link_rounded, color: C.accent(context)),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text(l, maxLines: 2, overflow: TextOverflow.ellipsis, textDirection: TextDirection.ltr, style: const TextStyle(color: Color(0xFF1D7BD8), fontWeight: FontWeight.w600)),
                              Text('${m.name} · ${ago(m.at)}', style: TextStyle(fontSize: 12, color: C.muted(context))),
                            ]),
                          ),
                          IconButton(
                            tooltip: 'نسخ',
                            onPressed: () {
                              Clipboard.setData(ClipboardData(text: l));
                              toast(context, 'نُسخ الرابط');
                            },
                            icon: const Icon(Icons.copy_rounded, size: 19),
                          ),
                        ]),
                      ),
                    ),
                ]),
          pics.isEmpty
              ? empty(Icons.hide_image_outlined, 'لا صور في هذه المحادثة.')
              : GridView.count(
                  padding: pagePad(context, const EdgeInsets.fromLTRB(12, 12, 12, 40)),
                  crossAxisCount: 3,
                  mainAxisSpacing: 6,
                  crossAxisSpacing: 6,
                  children: [
                    for (final m in pics) ClipRRect(borderRadius: BorderRadius.circular(12), child: PicView(m.pic)),
                  ],
                ),
          empty(Icons.folder_open_rounded, 'لا ملفات في هذه المحادثة. ما يُرسل من ملفات وتسجيلات يظهر هنا.'),
          fwd.isEmpty
              ? empty(Icons.forward_rounded, 'لم تُحوَّل رسالة من هذه المحادثة.')
              : ListView(padding: pagePad(context, const EdgeInsets.fromLTRB(16, 12, 16, 40)), children: [
                  for (final m in fwd) _card(context, m.name, m.text, m.at),
                ]),
          saved.isEmpty
              ? empty(Icons.bookmark_border_rounded, 'لم تحفظ شيئاً بعد. اضغط على أي رسالة ضغطاً طويلاً واختر «احفظ».')
              : ListView(padding: pagePad(context, const EdgeInsets.fromLTRB(16, 12, 16, 40)), children: [
                  for (final x in saved)
                    Dismissible(
                      key: ValueKey('${x['at']}${x['text']}'),
                      onDismissed: (_) async {
                        await SavedMsgs.toggle(widget.chat, widget.title, ChatItem(name: '${x['name']}', text: '${x['text']}', at: (x['at'] as num?)?.toInt() ?? 0, pic: '${x['pic'] ?? ''}'));
                        setState(() => saved.remove(x));
                      },
                      child: _card(
                        context,
                        '${x['name']}',
                        '${x['text']}',
                        (x['at'] as num?)?.toInt() ?? 0,
                        lead: '${x['pic'] ?? ''}'.isEmpty ? null : SizedBox(width: 220, child: PicView('${x['pic']}')),
                      ),
                    ),
                ]),
        ]),
      ),
    );
  }
}
