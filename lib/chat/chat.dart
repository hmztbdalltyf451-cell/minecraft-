import 'dart:async';
import 'package:flutter/material.dart';
import '../fb/fb.dart';
import '../fb/media.dart';
import 'voice.dart';

const _green = Color(0xFF8BFF35);

class PresenceBeat {
  static Timer? _t;
  static String? room;

  static Future<void> join(String r) async {
    room = r;
    await _beat();
    _t?.cancel();
    _t = Timer.periodic(const Duration(seconds: 25), (_) => _beat());
  }

  static Future<void> _beat() async {
    final r = room;
    if (r == null) return;
    try {
      await Fb.put('presence/$r/${Fb.uid}', {'name': Fb.name, 'ts': {'.sv': 'timestamp'}});
    } catch (_) {}
  }

  static Future<void> leave() async {
    _t?.cancel();
    final r = room;
    room = null;
    if (r != null) {
      try {
        await Fb.delete('presence/$r/${Fb.uid}');
      } catch (_) {}
    }
  }
}

/// يمسك بث الرسائل والحضور والصوت لغرفة (سيرفر) واحدة.
class ChatController extends ChangeNotifier {
  final String room;
  final String roomName;
  late final FbListen chat = FbListen('chat/$room', query: {'orderBy': '"\$key"', 'limitToLast': '60'});
  late final FbListen presence = FbListen('presence/$room');
  late final FbListen muted = FbListen('muted/$room');
  late final VoiceEngine voice = VoiceEngine(room, muted);
  String seenKey = '';
  bool _disposed = false;

  ChatController(this.room, this.roomName) {
    chat.addListener(_changed);
    presence.addListener(_changed);
    muted.addListener(_changed);
    voice.addListener(_changed);
    voice.start();
  }

  void _changed() {
    if (!_disposed) notifyListeners();
  }

  List<MapEntry<String, Map<String, dynamic>>> get messages {
    final m = chat.map;
    final keys = m.keys.toList()..sort();
    return [for (final k in keys) MapEntry(k, asMap(m[k]))];
  }

  String get lastKey {
    final k = chat.map.keys.toList()..sort();
    return k.isEmpty ? '' : k.last;
  }

  bool get unread {
    final msgs = messages;
    if (msgs.isEmpty) return false;
    final last = msgs.last;
    return last.key != seenKey && '${last.value['uid']}' != Fb.uid;
  }

  void markRead() {
    seenKey = lastKey;
    _changed();
  }

  /// المتصلون الآن (حسب آخر نبضة).
  List<MapEntry<String, Map<String, dynamic>>> get online {
    final now = Fb.nowMs();
    final out = <MapEntry<String, Map<String, dynamic>>>[];
    presence.map.forEach((u, v) {
      final m = asMap(v);
      if (now - asInt(m['ts']) < 75000) out.add(MapEntry(u, m));
    });
    return out;
  }

  Future<void> send(String text) async {
    final t = text.trim();
    if (t.isEmpty) return;
    await Fb.push('chat/$room', {
      'uid': Fb.uid,
      'name': Fb.name,
      'text': t.length > 500 ? t.substring(0, 500) : t,
      'ts': {'.sv': 'timestamp'},
    });
  }

  Future<void> setMuted(String uid, bool v) async {
    if (v) {
      await Fb.put('muted/$room/$uid', true);
    } else {
      await Fb.delete('muted/$room/$uid');
    }
  }

  @override
  void dispose() {
    _disposed = true;
    chat.dispose();
    presence.dispose();
    muted.dispose();
    voice.dispose();
    super.dispose();
  }
}

class ChatPanel extends StatefulWidget {
  final ChatController cc;
  final bool compact;
  final double bgAlpha;
  const ChatPanel({super.key, required this.cc, this.compact = false, this.bgAlpha = 0.72});
  @override
  State<ChatPanel> createState() => _ChatPanelState();
}

class _ChatPanelState extends State<ChatPanel> {
  final input = TextEditingController();
  final scroll = ScrollController();
  Timer? _t;
  bool sending = false;
  String err = '';
  int _lastCount = 0;

  ChatController get cc => widget.cc;

  @override
  void initState() {
    super.initState();
    cc.addListener(_onCc);
    cc.markRead();
    _t = Timer.periodic(const Duration(seconds: 5), (_) {
      if (mounted) setState(() {});
    });
  }

  void _onCc() {
    if (!mounted) return;
    cc.markRead();
    setState(() {});
    final n = cc.messages.length;
    if (n != _lastCount) {
      _lastCount = n;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (scroll.hasClients) scroll.jumpTo(scroll.position.maxScrollExtent);
      });
    }
  }

  @override
  void dispose() {
    cc.removeListener(_onCc);
    _t?.cancel();
    input.dispose();
    scroll.dispose();
    super.dispose();
  }

  Future<void> send() async {
    final t = input.text;
    if (t.trim().isEmpty || sending) return;
    setState(() {
      sending = true;
      err = '';
    });
    try {
      await cc.send(t);
      input.clear();
    } catch (e) {
      err = '$e';
    }
    if (mounted) setState(() => sending = false);
  }

  void settings() {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xF2141923),
      isScrollControlled: true,
      builder: (_) => _VoiceSettings(cc: cc),
    );
  }

  @override
  Widget build(BuildContext context) {
    final msgs = cc.messages;
    final v = cc.voice;
    final spk = v.speaking.toList();
    final fs = widget.compact ? 12.5 : 14.0;
    return Container(
      decoration: BoxDecoration(
        color: Color.fromRGBO(8, 11, 16, widget.bgAlpha),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _green, width: 2),
        boxShadow: const [BoxShadow(color: Color(0x558BFF35), blurRadius: 14)],
      ),
      padding: const EdgeInsets.all(8),
      child: Column(
        children: [
          // المتصلون + المتحدثون
          SizedBox(
            height: 38,
            child: Row(
              children: [
                Expanded(
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    children: [
                      for (final o in cc.online)
                        Padding(
                          padding: const EdgeInsets.only(left: 6),
                          child: Stack(
                            clipBehavior: Clip.none,
                            children: [
                              Avatar(o.key, size: 32, ringColor: spk.contains(o.key) ? _green : Colors.white24),
                              if (spk.contains(o.key))
                                const Positioned(bottom: -2, right: -2, child: Icon(Icons.mic, size: 14, color: _green)),
                            ],
                          ),
                        ),
                      if (cc.online.isEmpty) const Padding(padding: EdgeInsets.only(top: 9), child: Text('لا أحد متصل', style: TextStyle(color: Colors.white54, fontSize: 12))),
                    ],
                  ),
                ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  icon: Icon(v.dnd ? Icons.volume_off : Icons.tune, color: _green),
                  onPressed: settings,
                ),
              ],
            ),
          ),
          const Divider(height: 8, color: Color(0x338BFF35)),
          Expanded(
            child: msgs.isEmpty
                ? Center(child: Text(cc.chat.loaded ? 'ابدأ المحادثة' : 'جارٍ التحميل...', style: const TextStyle(color: Colors.white54)))
                : ListView.builder(
                    controller: scroll,
                    itemCount: msgs.length,
                    itemBuilder: (_, i) {
                      final m = msgs[i].value;
                      final mine = '${m['uid']}' == Fb.uid;
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Avatar('${m['uid']}', size: 28, ring: false),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text.rich(TextSpan(children: [
                                    TextSpan(text: '${m['name']}', style: TextStyle(color: mine ? _green : Colors.lightBlueAccent, fontWeight: FontWeight.w900, fontSize: fs)),
                                    TextSpan(text: '  ${ago(asInt(m['ts']))}', style: const TextStyle(color: Colors.white38, fontSize: 10.5)),
                                  ])),
                                  Text('${m['text']}', style: TextStyle(fontSize: fs, color: Colors.white)),
                                ],
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
          ),
          if (v.error != null || err.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(v.error ?? err, style: const TextStyle(color: Colors.redAccent, fontSize: 11)),
            ),
          Row(
            children: [
              // مايك: اضغط مطولاً للتحدث
              Listener(
                onPointerDown: (_) => v.startTalk(),
                onPointerUp: (_) => v.stopTalk(),
                onPointerCancel: (_) => v.stopTalk(),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 120),
                  width: v.talking ? 54 : 48,
                  height: v.talking ? 54 : 48,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: v.talking ? _green : const Color(0x33000000),
                    border: Border.all(color: _green, width: 2),
                    boxShadow: v.talking ? const [BoxShadow(color: Color(0xAA8BFF35), blurRadius: 18)] : null,
                  ),
                  child: Icon(Icons.mic, color: v.talking ? Colors.black : _green),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: TextField(
                  controller: input,
                  maxLength: 500,
                  maxLines: 1,
                  textInputAction: TextInputAction.send,
                  onSubmitted: (_) => send(),
                  style: const TextStyle(fontSize: 14),
                  decoration: InputDecoration(
                    counterText: '',
                    hintText: 'اكتب رسالة...',
                    isDense: true,
                    filled: true,
                    fillColor: const Color(0x66000000),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: Color(0x558BFF35))),
                    enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: Color(0x558BFF35))),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              GestureDetector(
                onTap: send,
                child: Container(
                  width: 52,
                  height: 48,
                  decoration: BoxDecoration(color: _green, borderRadius: BorderRadius.circular(14)),
                  child: sending
                      ? const Padding(padding: EdgeInsets.all(14), child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.black))
                      : const Icon(Icons.send, color: Colors.black),
                ),
              ),
            ],
          ),
          if (v.talking) const Padding(padding: EdgeInsets.only(top: 4), child: Text('تتحدث الآن... ارفع إصبعك للإيقاف', style: TextStyle(color: _green, fontSize: 11))),
        ],
      ),
    );
  }
}

class _VoiceSettings extends StatefulWidget {
  final ChatController cc;
  const _VoiceSettings({required this.cc});
  @override
  State<_VoiceSettings> createState() => _VoiceSettingsState();
}

class _VoiceSettingsState extends State<_VoiceSettings> {
  @override
  void initState() {
    super.initState();
    widget.cc.addListener(_r);
  }

  void _r() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    widget.cc.removeListener(_r);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cc = widget.cc;
    final v = cc.voice;
    final others = cc.online.where((e) => e.key != Fb.uid).toList();
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('إعدادات الصوت', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: _green)),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('عدم الإزعاج (كتم الجميع عندي)'),
              value: v.dnd,
              onChanged: v.setDnd,
            ),
            const Divider(),
            if (others.isEmpty) const Padding(padding: EdgeInsets.all(8), child: Text('لا يوجد لاعبون آخرون الآن', style: TextStyle(color: Colors.white54))),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: [
                  for (final o in others)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(
                        children: [
                          Avatar(o.key, size: 36),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('${o.value['name']}', style: const TextStyle(fontWeight: FontWeight.w900)),
                                Slider(
                                  value: (v.vol[o.key] ?? 1.0).clamp(0.0, 1.0),
                                  onChanged: (x) => v.setVolume(o.key, x),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            tooltip: 'كتم عندي',
                            icon: Icon(v.localMuted.contains(o.key) ? Icons.volume_off : Icons.volume_up, color: v.localMuted.contains(o.key) ? Colors.redAccent : _green),
                            onPressed: () => v.toggleLocalMute(o.key),
                          ),
                          if (Fb.isAdmin)
                            IconButton(
                              tooltip: 'منع من التكلم (للمطوّر)',
                              icon: Icon(Icons.gavel, color: asMap(cc.muted.value)[o.key] == true ? Colors.redAccent : Colors.white54),
                              onPressed: () async {
                                try {
                                  await cc.setMuted(o.key, asMap(cc.muted.value)[o.key] != true);
                                } catch (_) {}
                              },
                            ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
