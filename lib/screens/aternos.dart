import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:record/record.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';
import '../chat/chat.dart';
import '../chat/overlay.dart';
import '../fb/fb.dart';
import '../fb/media.dart';
import '../main.dart';
import 'auth.dart';

// =====================================================================
//  بيانات السيرفرات + الحالة الحيّة
// =====================================================================
class AtData extends ChangeNotifier {
  static final AtData I = AtData._();
  AtData._();
  FbListen? servers, live;
  String _uid = '';

  void start() {
    if (_uid == Fb.uid && servers != null) return;
    stop();
    _uid = Fb.uid;
    servers = FbListen('servers')..addListener(notifyListeners);
    live = FbListen('liveStatus')..addListener(notifyListeners);
  }

  void stop() {
    servers?.dispose();
    live?.dispose();
    servers = null;
    live = null;
    _uid = '';
  }

  bool get loaded => servers?.loaded ?? false;

  /// السيرفرات مرتبة حسب الإنشاء.
  List<MapEntry<String, Map<String, dynamic>>> get list {
    final m = servers?.map ?? {};
    final out = [for (final e in m.entries) MapEntry(e.key, asMap(e.value))];
    out.sort((a, b) => asInt(a.value['created']).compareTo(asInt(b.value['created'])));
    return out;
  }

  Map<String, dynamic> liveOf(String sid) => asMap(live?.map[sid]);

  /// running | starting | stopping | stopped | unknown
  String stateOf(String sid) {
    final l = liveOf(sid);
    if (l.isEmpty) return 'unknown';
    if (Fb.nowMs() - asInt(l['ts']) > 4 * 60 * 1000) return 'unknown';
    return '${l['state'] ?? 'unknown'}';
  }

  bool get bridgeOnline {
    final b = asMap(live?.map['_bridge']);
    return Fb.nowMs() - asInt(b['ts']) < 90 * 1000;
  }
}

String atLabel(String st) {
  switch (st) {
    case 'running':
      return 'شغّال';
    case 'starting':
      return 'يبدأ...';
    case 'stopping':
      return 'يُغلق...';
    case 'stopped':
      return 'مطفي';
    default:
      return 'غير معروف';
  }
}

class AtImage extends StatelessWidget {
  final String sid;
  final Map s;
  const AtImage({super.key, required this.sid, required this.s});
  @override
  Widget build(BuildContext context) {
    final idx = asInt(s['imgIdx'], 1);
    Widget asset(int i) => Image.asset('assets/images/srv$i.jpg', fit: BoxFit.cover, width: double.infinity, height: double.infinity, errorBuilder: (a, b, c) => Container(color: panel));
    if (idx == 0) return FbImage(path: 'serverImages/$sid', fallback: asset(1));
    return asset(idx.clamp(1, 5));
  }
}

void _toast(BuildContext c, String m) {
  if (!c.mounted) return;
  ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text(m)));
}

// =====================================================================
//  بطاقة السيرفر في القائمة
// =====================================================================
class AtServerCard extends StatelessWidget {
  final String sid;
  final Map s;
  const AtServerCard({super.key, required this.sid, required this.s});

  @override
  Widget build(BuildContext context) {
    final st = AtData.I.stateOf(sid);
    final on = st == 'running';
    final working = st == 'starting' || st == 'stopping' || st == 'unknown';
    final edge = on ? green : (working ? Colors.amberAccent : const Color(0xFFFF5252));
    final glow = on ? const Color(0x6600FF3C) : (working ? const Color(0x66FFC107) : const Color(0x66FF3C3C));
    final live = AtData.I.liveOf(sid);
    final online = live['online'] != null ? '${live['online']}' : '-';
    final maxP = '${s['maxPlayers'] ?? live['max'] ?? '-'}';
    return GestureDetector(
      onTap: () {
        Sfx.tap();
        Navigator.push(context, fadeRoute(AtServerPage(sid: sid, initial: Map<String, dynamic>.from(s))));
      },
      child: Container(
        height: 220,
        margin: const EdgeInsets.only(bottom: 18),
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(22), border: Border.all(color: edge, width: 2.5), boxShadow: [BoxShadow(color: glow, blurRadius: 22, spreadRadius: 1)]),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(19),
          child: Stack(
            fit: StackFit.expand,
            children: [
              AtImage(sid: sid, s: s),
              Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [on ? const Color(0x331B7A1B) : const Color(0x339B1C1C), on ? const Color(0xEE0F3D0F) : const Color(0xEE501010)]),
                ),
              ),
              Positioned(
                top: 12,
                left: 12,
                right: 12,
                child: Row(children: [
                  StatusChip(on: on, busy: working, label: atLabel(st)),
                  const Spacer(),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(color: const Color(0xCC000000), borderRadius: BorderRadius.circular(20)),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      const Icon(Icons.people, size: 16, color: Colors.white),
                      const SizedBox(width: 6),
                      Text('$online / $maxP', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 13)),
                    ]),
                  ),
                ]),
              ),
              Positioned(
                left: 14,
                right: 14,
                bottom: 14,
                child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${s['name']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w900, shadows: [Shadow(color: Colors.black, blurRadius: 6, offset: Offset(2, 2))])),
                  Text('${s['host'] ?? ''}:${s['port'] ?? ''}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white70, fontSize: 13, shadows: [Shadow(color: Colors.black, blurRadius: 4)])),
                  const SizedBox(height: 10),
                  PixButton(
                    label: 'العب الآن',
                    icon: Icons.sports_esports,
                    height: 54,
                    gem: 2,
                    onTap: () => playAternos(context, sid, Map<String, dynamic>.from(s)),
                  ),
                ]),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// =====================================================================
//  «العب الآن»: الأذونات ← دعوة صديق ← اللوحة العائمة ← فتح اللعبة
// =====================================================================
Future<void> playAternos(BuildContext context, String sid, Map<String, dynamic> s) async {
  // 1) الأذونات المطلوبة كلها دفعة واحدة
  var overlayOk = await GameOverlay.hasPermission();
  if (!overlayOk) {
    final go = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: panel,
        title: const Text('أذونات اللعب'),
        content: const Text('للدردشة والمايك فوق اللعبة يحتاج التطبيق إذن «الظهور فوق التطبيقات الأخرى» والمايك. سيُفتح الآن طلب الإذن.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('تخطي')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('السماح')),
        ],
      ),
    );
    if (go == true) overlayOk = await GameOverlay.askPermission();
  }
  try {
    final r = AudioRecorder();
    await r.hasPermission(); // يطلب إذن المايك إن لم يكن ممنوحاً
    await r.dispose();
  } catch (_) {}
  if (!context.mounted) return;

  // 2) دعوة أصدقاء
  await inviteFriends(context, sid, '${s['name']}');
  if (!context.mounted) return;

  // 3) الحضور + اللوحة العائمة
  await PresenceBeat.join(sid);
  var opened = false;
  if (overlayOk) opened = await GameOverlay.open(room: sid, roomName: '${s['name']}');
  if (!opened && context.mounted) _toast(context, 'الدردشة فوق اللعبة غير مفعّلة. ستجدها داخل صفحة السيرفر.');

  // 4) فتح اللعبة
  final join = '${s['joinUrl'] ?? ''}'.trim();
  final host = '${s['host'] ?? ''}';
  final port = '${s['port'] ?? ''}';
  Uri? uri;
  if (join.isNotEmpty) {
    uri = Uri.tryParse(join);
  } else if (host.isNotEmpty && port.isNotEmpty) {
    uri = Uri.parse('minecraft://?addExternalServer=${Uri.encodeComponent('${s['name']}')}|${Uri.encodeComponent('$host:$port')}');
  }
  var ok = false;
  if (uri != null) {
    try {
      ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {}
  }
  if (!ok && context.mounted) {
    await showDialog(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: panel,
        title: const Text('بيانات السيرفر'),
        content: Text('الاسم: ${s['name']}\nالعنوان: $host\nالمنفذ: $port\n\nافتح ماين كرافت وأضف السيرفر يدوياً.'),
        actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('إغلاق'))],
      ),
    );
  }
}

Future<void> inviteFriends(BuildContext context, String sid, String serverName) async {
  List<String> friends = [];
  try {
    friends = asMap(await Fb.get('friends/${Fb.uid}')).keys.toList();
  } catch (_) {}
  if (friends.isEmpty || !context.mounted) return;
  final picked = <String>{};
  final ok = await showDialog<bool>(
    context: context,
    builder: (_) => StatefulBuilder(
      builder: (context, setS) => AlertDialog(
        backgroundColor: panel,
        title: const Text('هل تريد دعوة شخص ما؟'),
        content: SizedBox(
          width: double.maxFinite,
          child: ListView(
            shrinkWrap: true,
            children: [
              for (final u in friends)
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: picked.contains(u),
                  onChanged: (v) => setS(() => v == true ? picked.add(u) : picked.remove(u)),
                  title: Row(children: [Avatar(u, size: 34), const SizedBox(width: 10), Expanded(child: _Nm(u))]),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('تخطي')),
          FilledButton(onPressed: picked.isEmpty ? null : () => Navigator.pop(context, true), child: const Text('إرسال الدعوة')),
        ],
      ),
    ),
  );
  if (ok != true) return;
  for (final u in picked) {
    try {
      await Fb.push('invites/$u', {'fromUid': Fb.uid, 'fromName': Fb.name, 'serverId': sid, 'serverName': serverName, 'ts': {'.sv': 'timestamp'}});
    } catch (_) {}
  }
  if (context.mounted) _toast(context, 'تم إرسال الدعوات');
}

class _Nm extends StatelessWidget {
  final String uid;
  const _Nm(this.uid);
  @override
  Widget build(BuildContext context) => FutureBuilder<dynamic>(
        future: Fb.get('users/$uid/name'),
        builder: (_, s) => Text('${s.data ?? '...'}', style: const TextStyle(fontWeight: FontWeight.w900)),
      );
}

// =====================================================================
//  صفحة تفاصيل السيرفر
// =====================================================================
class AtServerPage extends StatefulWidget {
  final String sid;
  final Map<String, dynamic> initial;
  const AtServerPage({super.key, required this.sid, required this.initial});
  @override
  State<AtServerPage> createState() => _AtServerPageState();
}

class _AtServerPageState extends State<AtServerPage> {
  late final ChatController cc;
  bool busy = false;

  Map<String, dynamic> get s {
    final m = AtData.I.servers?.map[widget.sid];
    return m == null ? widget.initial : asMap(m);
  }

  @override
  void initState() {
    super.initState();
    AtData.I.addListener(_r);
    cc = ChatController(widget.sid, '${widget.initial['name']}');
  }

  void _r() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    AtData.I.removeListener(_r);
    cc.dispose();
    super.dispose();
  }

  Future<void> command(String action) async {
    setState(() => busy = true);
    try {
      await Fb.push('commands', {'action': action, 'sid': widget.sid, 'by': Fb.uid, 'ts': {'.sv': 'timestamp'}});
      _toast(context, AtData.I.bridgeOnline ? 'تم إرسال الأمر' : 'تم إرسال الأمر، لكن جهاز المطوّر غير متصل الآن بالجسر');
    } catch (e) {
      _toast(context, errText(e));
    }
    if (mounted) setState(() => busy = false);
  }

  Future<void> edit() async {
    final r = await showAtServerDialog(context, sid: widget.sid, initial: s);
    if (r == true && mounted) setState(() {});
  }

  Future<void> remove() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: panel,
        title: const Text('حذف السيرفر؟'),
        content: Text('سيُحذف ${s['name']} من التطبيق لدى الجميع.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('حذف')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await Fb.delete('servers/${widget.sid}');
      await Fb.delete('serverImages/${widget.sid}');
      await Fb.delete('liveStatus/${widget.sid}');
      if (mounted) Navigator.pop(context);
    } catch (e) {
      _toast(context, errText(e));
    }
  }

  Widget _row(String label, String value) => Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        decoration: glassBox(r: 16),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(label, style: const TextStyle(color: Colors.white60, fontSize: 12)),
              SelectableText(value, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
            ]),
          ),
          GlassBtn(
            icon: Icons.copy,
            size: 38,
            onTap: () async {
              await Clipboard.setData(ClipboardData(text: value));
              _toast(context, 'تم النسخ');
            },
          ),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final sv = s;
    final st = AtData.I.stateOf(widget.sid);
    final on = st == 'running';
    final working = st == 'starting' || st == 'stopping' || st == 'unknown';
    final live = AtData.I.liveOf(widget.sid);
    final top = MediaQuery.of(context).padding.top;
    return MbShell(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: ListView(
          padding: EdgeInsets.zero,
          children: [
            SizedBox(
              height: 270,
              child: Stack(fit: StackFit.expand, children: [
                AtImage(sid: widget.sid, s: sv),
                Container(decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [const Color(0x22000000), on ? const Color(0xEE0F3D0F) : const Color(0xEE501010)]))),
                Positioned(top: top + 8, right: 12, child: GlassBtn(icon: Icons.arrow_forward, onTap: () => Navigator.pop(context))),
                if (Fb.isAdmin)
                  Positioned(top: top + 8, left: 12, child: Row(children: [GlassBtn(icon: Icons.edit, onTap: edit), const SizedBox(width: 8), GlassBtn(icon: Icons.delete_outline, onTap: remove)])),
                Positioned(
                  left: 18,
                  right: 18,
                  bottom: 16,
                  child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                    StatusChip(on: on, busy: working, label: atLabel(st)),
                    const SizedBox(height: 8),
                    Text('${sv['name']}', style: const TextStyle(fontSize: 32, fontWeight: FontWeight.w900, shadows: [Shadow(color: Colors.black, blurRadius: 8, offset: Offset(2, 2))])),
                  ]),
                ),
              ]),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('بيانات السيرفر', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
                const SizedBox(height: 10),
                _row('اسم السيرفر', '${sv['name']}'),
                _row('عنوان IP', '${sv['host'] ?? ''}'),
                _row('المنفذ', '${sv['port'] ?? ''}'),
                _row('اللاعبون', '${live['online'] ?? '-'} / ${sv['maxPlayers'] ?? '-'}'),
                const SizedBox(height: 10),
                PixButton(label: 'العب مباشرة', icon: Icons.sports_esports, height: 68, gem: 2, onTap: () => playAternos(context, widget.sid, sv)),
                const SizedBox(height: 14),
                Row(children: [
                  Expanded(child: PixButton(label: 'تشغيل', icon: Icons.play_arrow, height: 56, busy: busy, onTap: (!busy && !on && st != 'starting') ? () => command('start') : null)),
                  if (Fb.isAdmin) ...[
                    const SizedBox(width: 12),
                    Expanded(child: PixButton(label: 'إيقاف', icon: Icons.stop, height: 56, danger: true, gem: 1, onTap: (!busy && (on || st == 'starting')) ? () => command('stop') : null)),
                  ],
                ]),
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(AtData.I.bridgeOnline ? 'جسر أترنوس متصل: الأوامر تُنفَّذ تلقائياً.' : 'جسر أترنوس غير متصل: الأوامر تنتظر جهاز المطوّر.', style: TextStyle(color: AtData.I.bridgeOnline ? green : Colors.amberAccent, fontSize: 12)),
                ),
                const SizedBox(height: 18),
                const Text('دردشة السيرفر', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
                const SizedBox(height: 8),
                SizedBox(height: 440, child: ChatPanel(cc: cc, bgAlpha: 0.6)),
                const SizedBox(height: 30),
              ]),
            ),
          ],
        ),
      ),
    );
  }
}

// =====================================================================
//  إنشاء / تعديل سيرفر أترنوس (للمطوّر)
// =====================================================================
Future<bool?> showAtServerDialog(BuildContext context, {String? sid, Map<String, dynamic>? initial}) async {
  final i = initial ?? {};
  final name = TextEditingController(text: '${i['name'] ?? ''}');
  final host = TextEditingController(text: '${i['host'] ?? ''}');
  final port = TextEditingController(text: '${i['port'] ?? ''}');
  final maxP = TextEditingController(text: '${i['maxPlayers'] ?? 20}');
  final join = TextEditingController(text: '${i['joinUrl'] ?? ''}');
  final atName = TextEditingController(text: '${i['aternosName'] ?? ''}');
  var imgIdx = asInt(i['imgIdx'], 1);
  String? custom;
  String err = '';
  var saving = false;

  final res = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (_) => StatefulBuilder(
      builder: (ctx, setS) => AlertDialog(
        backgroundColor: panel,
        title: Text(sid == null ? 'إنشاء سيرفر Aternos' : 'تعديل السيرفر'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: name, decoration: const InputDecoration(labelText: 'اسم السيرفر')),
            TextField(controller: host, keyboardType: TextInputType.url, decoration: const InputDecoration(labelText: 'عنوان IP / الدومين')),
            TextField(controller: port, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'منفذ السيرفر (مثل 28539)')),
            TextField(controller: maxP, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'عدد اللاعبين الأقصى')),
            TextField(controller: join, keyboardType: TextInputType.url, decoration: const InputDecoration(labelText: 'رابط الدخول المباشر من أترنوس', helperText: 'يظهر للمستخدمين كزر «العب الآن»')),
            TextField(controller: atName, decoration: const InputDecoration(labelText: 'اسمه داخل حساب أترنوس (اختياري)', helperText: 'للتحكم عبر الجسر، إن اختلف عن الاسم')),
            const SizedBox(height: 14),
            const Align(alignment: Alignment.centerRight, child: Text('صورة السيرفر', style: TextStyle(fontWeight: FontWeight.w900))),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (var k = 1; k <= 5; k++)
                GestureDetector(
                  onTap: () => setS(() {
                    imgIdx = k;
                    custom = null;
                  }),
                  child: Container(
                    width: 62,
                    height: 44,
                    decoration: BoxDecoration(borderRadius: BorderRadius.circular(8), border: Border.all(color: imgIdx == k ? green : Colors.white24, width: imgIdx == k ? 3 : 1)),
                    child: ClipRRect(borderRadius: BorderRadius.circular(6), child: Image.asset('assets/images/srv$k.jpg', fit: BoxFit.cover)),
                  ),
                ),
              GestureDetector(
                onTap: () async {
                  try {
                    final b = await pickImageB64(w: 480, h: 270);
                    if (b != null) setS(() {
                          custom = b;
                          imgIdx = 0;
                        });
                  } catch (e) {
                    setS(() => err = errText(e));
                  }
                },
                child: Container(
                  width: 62,
                  height: 44,
                  decoration: BoxDecoration(borderRadius: BorderRadius.circular(8), border: Border.all(color: imgIdx == 0 ? green : Colors.white24, width: imgIdx == 0 ? 3 : 1), color: const Color(0x33000000)),
                  child: custom != null
                      ? ClipRRect(borderRadius: BorderRadius.circular(6), child: Image.memory(base64Decode(custom!), fit: BoxFit.cover))
                      : const Icon(Icons.photo_library, color: green),
                ),
              ),
            ]),
            if (err.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 10), child: Text(err, style: const TextStyle(color: Colors.amberAccent))),
          ]),
        ),
        actions: [
          TextButton(onPressed: saving ? null : () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          FilledButton(
            onPressed: saving
                ? null
                : () async {
                    if (name.text.trim().isEmpty || host.text.trim().isEmpty || port.text.trim().isEmpty) {
                      setS(() => err = 'الاسم والـ IP والمنفذ مطلوبة');
                      return;
                    }
                    if (imgIdx == 0 && custom == null && i['imgIdx'] != 0) {
                      setS(() => err = 'اختر صورة');
                      return;
                    }
                    setS(() {
                      saving = true;
                      err = '';
                    });
                    try {
                      final data = <String, dynamic>{
                        'type': 'aternos',
                        'name': name.text.trim(),
                        'host': host.text.trim(),
                        'port': port.text.trim(),
                        'maxPlayers': int.tryParse(maxP.text.trim()) ?? 20,
                        'joinUrl': join.text.trim(),
                        'aternosName': atName.text.trim(),
                        'imgIdx': imgIdx,
                      };
                      var id = sid;
                      if (id == null) {
                        data['created'] = {'.sv': 'timestamp'};
                        data['by'] = Fb.uid;
                        id = await Fb.push('servers', data);
                      } else {
                        await Fb.patch('servers/$id', data);
                      }
                      if (custom != null) {
                        await Fb.put('serverImages/$id', custom);
                        ImgCache.set('serverImages/$id', custom!);
                      } else if (imgIdx != 0) {
                        try {
                          await Fb.delete('serverImages/$id');
                        } catch (_) {}
                      }
                      if (ctx.mounted) Navigator.pop(ctx, true);
                    } catch (e) {
                      setS(() {
                        saving = false;
                        err = errText(e);
                      });
                    }
                  },
            child: saving ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Text('حفظ'),
          ),
        ],
      ),
    ),
  );
  return res;
}

// =====================================================================
//  جسر أترنوس: متصفح WebView مسجَّل الدخول بحساب أترنوس الخاص بالمطوّر.
//  يستقبل أوامر المستخدمين من Firebase وينفّذها بالضغط على أزرار الموقع نفسه،
//  ويقرأ الحالة من الصفحة وينشرها للجميع.
//  ملاحظة: مُحدِّدات عناصر الموقع (selectors) قد تحتاج ضبطاً حسب شكل الموقع الحالي.
// =====================================================================
class AternosBridge extends ChangeNotifier {
  static final AternosBridge I = AternosBridge._();
  AternosBridge._() {
    ctl = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(NavigationDelegate(onPageFinished: (_) {
        final c = _loaded;
        if (c != null && !c.isCompleted) c.complete();
      }))
      ..loadRequest(Uri.parse('https://aternos.org/go/'));
    _restore();
  }

  late final WebViewController ctl;
  bool expanded = false;
  bool running = false;
  final List<String> logs = [];
  Completer<void>? _loaded;
  FbListen? _cmds;
  Timer? _poll;
  final Set<String> _seen = {};
  final List<MapEntry<String, Map<String, dynamic>>> _queue = [];
  bool _working = false;
  int _rr = 0;
  String _lastSel = '';

  void _log(String m) {
    final t = DateTime.now();
    logs.add('${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}:${t.second.toString().padLeft(2, '0')}  $m');
    if (logs.length > 40) logs.removeAt(0);
    notifyListeners();
  }

  Future<void> _restore() async {
    try {
      final p = await SharedPreferences.getInstance();
      if (p.getBool('bridge_on') == true) await setRunning(true);
    } catch (_) {}
  }

  void toggleExpanded() {
    expanded = !expanded;
    notifyListeners();
  }

  Future<void> setRunning(bool v) async {
    if (v == running) return;
    running = v;
    try {
      final p = await SharedPreferences.getInstance();
      await p.setBool('bridge_on', v);
    } catch (_) {}
    if (v) {
      AtData.I.start();
      _cmds = FbListen('commands')..addListener(_onCmds);
      _poll = Timer.periodic(const Duration(seconds: 25), (_) => _pollOne());
      _log('الجسر يعمل. بانتظار الأوامر.');
      _heartbeat();
    } else {
      _poll?.cancel();
      _cmds?.dispose();
      _cmds = null;
      _log('الجسر متوقف.');
    }
    notifyListeners();
  }

  Future<void> openLogin() async {
    await ctl.loadRequest(Uri.parse('https://aternos.org/go/'));
  }

  Future<void> _heartbeat() async {
    try {
      await Fb.put('liveStatus/_bridge', {'ts': {'.sv': 'timestamp'}});
    } catch (_) {}
  }

  void _onCmds() {
    final m = _cmds?.map ?? {};
    for (final e in m.entries) {
      if (_seen.add(e.key)) _queue.add(MapEntry(e.key, asMap(e.value)));
    }
    _drain();
  }

  Future<void> _drain() async {
    if (_working) return;
    _working = true;
    try {
      while (_queue.isNotEmpty && running) {
        final c = _queue.removeAt(0);
        try {
          await _runCmd('${c.value['sid']}', '${c.value['action']}');
        } catch (e) {
          _log('فشل الأمر: $e');
        }
        try {
          await Fb.delete('commands/${c.key}');
        } catch (_) {}
      }
    } finally {
      _working = false;
    }
  }

  // ---------- أدوات المتصفح ----------
  Future<void> _goto(String url) async {
    _loaded = Completer<void>();
    await ctl.loadRequest(Uri.parse(url));
    await _loaded!.future.timeout(const Duration(seconds: 25), onTimeout: () {});
    await Future.delayed(const Duration(milliseconds: 2200));
  }

  Future<dynamic> _js(String code) async {
    try {
      dynamic v = await ctl.runJavaScriptReturningResult(code);
      for (var i = 0; i < 3; i++) {
        if (v is String) {
          try {
            v = jsonDecode(v);
          } catch (_) {
            break;
          }
        } else {
          break;
        }
      }
      return v;
    } catch (e) {
      _log('JS: $e');
      return null;
    }
  }

  Future<bool> _loggedIn() async {
    final u = await ctl.currentUrl() ?? '';
    return u.contains('aternos.org') && !u.contains('/go');
  }

  Future<void> _select(String serverName, {bool force = false}) async {
    if (!force && _lastSel == serverName) {
      final u = await ctl.currentUrl() ?? '';
      if (u.contains('/server')) return;
    }
    await _goto('https://aternos.org/servers/');
    final r = await _js('''(function(n){
      n = (n||'').toLowerCase();
      var cards = Array.prototype.slice.call(document.querySelectorAll('.server-body, .servers .server, .server-card'));
      var t = null;
      for (var i=0;i<cards.length;i++){ if (n && cards[i].innerText.toLowerCase().indexOf(n) >= 0){ t = cards[i]; break; } }
      if (!t && cards.length === 1) t = cards[0];
      if (!t) return JSON.stringify({ok:false, cards:cards.length});
      t.click();
      return JSON.stringify({ok:true});
    })(${jsonEncode(serverName)})''');
    _log('اختيار «$serverName»: $r');
    await Future.delayed(const Duration(seconds: 3));
    final u = await ctl.currentUrl() ?? '';
    if (!u.contains('/server')) await _goto('https://aternos.org/server/');
    _lastSel = serverName;
  }

  Future<Map<String, dynamic>> _readStatus() async {
    final r = await _js('''(function(){
      var s = document.querySelector('.status, .server-status');
      var l = document.querySelector('.statuslabel-label, .statuslabel');
      var txt = (l ? l.innerText : '') || '';
      var cls = s ? (s.className || '') : '';
      var pl = null;
      var cand = ['#players', '.js-players', '.statusbar-players', '.server-players'];
      for (var i=0;i<cand.length;i++){ var e = document.querySelector(cand[i]); if (e){ var m = (e.innerText||'').match(/(\\d+)\\s*\\/\\s*(\\d+)/); if (m){ pl = [parseInt(m[1]), parseInt(m[2])]; break; } } }
      return JSON.stringify({cls: cls, txt: txt.trim(), pl: pl});
    })()''');
    return asMap(r);
  }

  String _classify(Map<String, dynamic> r) {
    final s = ('${r['cls']} ${r['txt']}').toLowerCase();
    if (s.contains('stopping') || s.contains('saving') || s.contains('يتوقف') || s.contains('حفظ')) return 'stopping';
    if (s.contains('loading') || s.contains('starting') || s.contains('queue') || s.contains('waiting') || s.contains('preparing') || s.contains('تحميل') || s.contains('انتظار')) return 'starting';
    if (s.contains('offline') || s.contains('غير متصل') || s.contains('مغلق')) return 'stopped';
    if (s.contains('online') || s.contains('متصل') || s.contains('يعمل')) return 'running';
    return 'unknown';
  }

  Future<void> _publish(String sid) async {
    final r = await _readStatus();
    final st = _classify(r);
    final pl = r['pl'];
    final data = <String, dynamic>{'state': st, 'ts': {'.sv': 'timestamp'}};
    if (pl is List && pl.length == 2) {
      data['online'] = pl[0];
      data['max'] = pl[1];
    } else if (st != 'running') {
      data['online'] = 0;
    }
    try {
      await Fb.put('liveStatus/$sid', data);
      _log('الحالة: $st  (${r['txt']})');
    } catch (e) {
      _log('تعذّر نشر الحالة: $e');
    }
    _heartbeat();
  }

  String _nameFor(String sid) {
    final s = asMap(AtData.I.servers?.map[sid]);
    final a = '${s['aternosName'] ?? ''}'.trim();
    return a.isNotEmpty ? a : '${s['name'] ?? ''}';
  }

  Future<void> _runCmd(String sid, String action) async {
    if (AtData.I.servers?.map[sid] == null) {
      _log('سيرفر غير موجود: $sid');
      return;
    }
    if (!await _loggedIn()) {
      _log('سجّل الدخول إلى أترنوس أولاً من نافذة الجسر.');
      return;
    }
    await _select(_nameFor(sid));
    final r = await _js(action == 'start'
        ? '''(function(){ var b=document.querySelector('#start'); if(b && !b.disabled){ b.click(); return JSON.stringify('clicked-start'); } return JSON.stringify('no-start-button'); })()'''
        : '''(function(){ var b=document.querySelector('#stop'); if(b && !b.disabled){ b.click(); return JSON.stringify('clicked-stop'); } return JSON.stringify('no-stop-button'); })()''');
    _log('$action ← $r');
    await Future.delayed(const Duration(seconds: 5));
    // قد تظهر نافذة تأكيد الانتظار في الطابور
    await _js('''(function(){ var c=document.querySelector('#confirm, .btn-confirm'); if(c){ c.click(); return JSON.stringify('confirmed'); } return JSON.stringify('none'); })()''');
    await Future.delayed(const Duration(seconds: 3));
    await _publish(sid);
  }

  Future<void> _pollOne() async {
    if (!running || _working || _queue.isNotEmpty) return;
    final list = AtData.I.list;
    if (list.isEmpty) return;
    _working = true;
    try {
      if (!await _loggedIn()) {
        _log('غير مسجّل الدخول في أترنوس.');
        return;
      }
      final e = list[_rr % list.length];
      _rr++;
      await _select(_nameFor(e.key));
      await _publish(e.key);
    } catch (e) {
      _log('المراقبة: $e');
    } finally {
      _working = false;
    }
    _drain();
  }

  @override
  void dispose() {
    _poll?.cancel();
    _cmds?.dispose();
    super.dispose();
  }
}

/// نافذة الجسر: تبقى مركّبة في الشاشة الرئيسية (مصغّرة جداً) كي يبقى المتصفح حيّاً.
class AternosDock extends StatelessWidget {
  const AternosDock({super.key});

  @override
  Widget build(BuildContext context) {
    final b = AternosBridge.I;
    return AnimatedBuilder(
      animation: b,
      builder: (context, _) {
        final h = MediaQuery.of(context).size.height;
        return Align(
          alignment: Alignment.bottomCenter,
          child: Container(
            width: b.expanded ? double.infinity : 2,
            height: b.expanded ? h * 0.72 : 2,
            decoration: b.expanded ? BoxDecoration(color: const Color(0xF2080B10), borderRadius: const BorderRadius.vertical(top: Radius.circular(20)), border: Border.all(color: green, width: 2)) : null,
            clipBehavior: Clip.hardEdge,
            child: Column(
              children: [
                if (b.expanded) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                    child: Row(children: [
                      const Text('جسر أترنوس', style: TextStyle(color: green, fontWeight: FontWeight.w900, fontSize: 18)),
                      const Spacer(),
                      const Text('تشغيل'),
                      Switch(value: b.running, onChanged: (v) => b.setRunning(v)),
                      IconButton(icon: const Icon(Icons.login, color: green), tooltip: 'صفحة الدخول', onPressed: b.openLogin),
                      IconButton(icon: const Icon(Icons.keyboard_arrow_down, color: Colors.white), onPressed: b.toggleExpanded),
                    ]),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Container(
                      height: 64,
                      width: double.infinity,
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(color: const Color(0x66000000), borderRadius: BorderRadius.circular(10)),
                      child: SingleChildScrollView(reverse: true, child: Text(b.logs.isEmpty ? 'سجّل دخولك إلى أترنوس في الأسفل ثم فعّل «تشغيل».' : b.logs.reversed.take(6).toList().reversed.join('\n'), style: const TextStyle(fontSize: 10.5, color: Colors.white70))),
                    ),
                  ),
                  const SizedBox(height: 6),
                ],
                Expanded(child: WebViewWidget(controller: b.ctl)),
              ],
            ),
          ),
        );
      },
    );
  }
}
