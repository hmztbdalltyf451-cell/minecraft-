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

// =====================================================================
//  بيانات السيرفرات + حالتها (يحدّدها المطوّر يدوياً)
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

  List<MapEntry<String, Map<String, dynamic>>> get list {
    final m = servers?.map ?? {};
    final out = [for (final e in m.entries) MapEntry(e.key, asMap(e.value))];
    out.sort((a, b) => asInt(a.value['created']).compareTo(asInt(b.value['created'])));
    return out;
  }

  Map<String, dynamic> liveOf(String sid) => asMap(live?.map[sid]);

  /// running | stopped
  String stateOf(String sid) => liveOf(sid)['state'] == 'running' ? 'running' : 'stopped';

  int sinceOf(String sid) => asInt(liveOf(sid)['since']);
}

/// «منذ 12 دقيقة» لمدة التشغيل.
String upFor(int since) {
  if (since <= 0) return '';
  final m = ((Fb.nowMs() - since) / 60000).floor();
  if (m < 1) return 'منذ لحظات';
  if (m < 60) return m == 1 ? 'منذ دقيقة' : 'منذ $m دقيقة';
  final h = m ~/ 60;
  final r = m % 60;
  return r == 0 ? 'منذ $h ساعة' : 'منذ $h ساعة و$r دقيقة';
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
    final on = AtData.I.stateOf(sid) == 'running';
    final edge = on ? green : const Color(0xFFFF5252);
    final glow = on ? const Color(0x6600FF3C) : const Color(0x66FF3C3C);
    final label = on ? 'شغّال • ${upFor(AtData.I.sinceOf(sid))}' : 'مطفي';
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
                  StatusChip(on: on, label: label),
                  const Spacer(),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(color: const Color(0xCC000000), borderRadius: BorderRadius.circular(20)),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      const Icon(Icons.people, size: 16, color: Colors.white),
                      const SizedBox(width: 6),
                      Text('${s['maxPlayers'] ?? '-'}', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 13)),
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
//  فتح ماين كرافت وإضافة السيرفر
// =====================================================================
Uri? _mcUri(Map<String, dynamic> s) {
  final host = '${s['host'] ?? ''}'.trim();
  final port = '${s['port'] ?? ''}'.trim();
  if (host.isEmpty || port.isEmpty) return null;
  return Uri.parse('minecraft://?addExternalServer=${Uri.encodeComponent('${s['name']}')}|${Uri.encodeComponent('$host:$port')}');
}

Future<bool> _launch(Uri u) async {
  try {
    return await launchUrl(u, mode: LaunchMode.externalApplication);
  } catch (_) {
    return false;
  }
}

/// يعمل كأن المستخدم ضغط رابط الدخول المباشر؛ وإن فشل أو لم يوجد رابط يستعمل رابط ماين كرافت.
Future<bool> openGame(Map<String, dynamic> s) async {
  final join = '${s['joinUrl'] ?? ''}'.trim();
  if (join.isNotEmpty) {
    final u = Uri.tryParse(join);
    if (u != null && await _launch(u)) return true;
  }
  final mc = _mcUri(s);
  if (mc != null && await _launch(mc)) return true;
  return false;
}

// =====================================================================
//  «العب الآن»: الأذونات ← دعوة صديق ← اللوحة العائمة ← فتح اللعبة
// =====================================================================
Future<void> playAternos(BuildContext context, String sid, Map<String, dynamic> s) async {
  final prefs = await SharedPreferences.getInstance();
  final wantOverlay = prefs.getBool('ov_on') ?? true;

  // 1) الأذونات
  var overlayOk = false;
  if (wantOverlay) {
    overlayOk = await GameOverlay.hasPermission();
    if (!overlayOk && context.mounted) {
      final go = await showDialog<bool>(
        context: context,
        builder: (_) => AlertDialog(
          backgroundColor: panel,
          title: const Text('أذونات اللعب'),
          content: const Text('للدردشة والمايك فوق اللعبة يحتاج التطبيق إذن «الظهور فوق التطبيقات الأخرى» والمايك.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('تخطي')),
            FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('السماح')),
          ],
        ),
      );
      if (go == true) overlayOk = await GameOverlay.askPermission();
    }
  }
  try {
    final r = AudioRecorder();
    await r.hasPermission();
    await r.dispose();
  } catch (_) {}
  if (!context.mounted) return;

  // 2) دعوة أصدقاء
  await inviteFriends(context, sid, '${s['name']}');
  if (!context.mounted) return;

  // 3) الحضور + اللوحة العائمة
  PresenceBeat.join(sid);
  if (wantOverlay && overlayOk) {
    final ok = await GameOverlay.open(room: sid, roomName: '${s['name']}').timeout(const Duration(seconds: 8), onTimeout: () => false);
    if (!ok && context.mounted) _toast(context, 'تعذّر تشغيل اللوحة العائمة. الدردشة متاحة داخل صفحة السيرفر.');
    await Future.delayed(const Duration(milliseconds: 700));
  }

  // 4) فتح اللعبة
  final ok = await openGame(s);
  if (!ok && context.mounted) {
    await showDialog(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: panel,
        title: const Text('بيانات السيرفر'),
        content: Text('الاسم: ${s['name']}\nالعنوان: ${s['host']}\nالمنفذ: ${s['port']}\n\nافتح ماين كرافت وأضف السيرفر يدوياً.'),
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
  bool busy = false;
  Timer? _t;

  Map<String, dynamic> get s {
    final m = AtData.I.servers?.map[widget.sid];
    return m == null ? widget.initial : asMap(m);
  }

  @override
  void initState() {
    super.initState();
    AtData.I.addListener(_r);
    _t = Timer.periodic(const Duration(seconds: 20), (_) => _r());
  }

  void _r() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    AtData.I.removeListener(_r);
    _t?.cancel();
    super.dispose();
  }

  Future<void> setRunning(bool on) async {
    setState(() => busy = true);
    try {
      await Fb.put('liveStatus/${widget.sid}', on ? {'state': 'running', 'since': {'.sv': 'timestamp'}} : {'state': 'stopped'});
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
    final on = AtData.I.stateOf(widget.sid) == 'running';
    final since = AtData.I.sinceOf(widget.sid);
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
                    StatusChip(on: on, label: on ? 'شغّال • ${upFor(since)}' : 'مطفي'),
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
                _row('الحد الأقصى للاعبين', '${sv['maxPlayers'] ?? '-'}'),
                const SizedBox(height: 10),
                PixButton(label: 'العب مباشرة', icon: Icons.sports_esports, height: 68, gem: 2, onTap: () => playAternos(context, widget.sid, sv)),
                const SizedBox(height: 12),
                PixButton(
                  label: 'إضافة السيرفر إلى ماين كرافت',
                  icon: Icons.add_to_queue,
                  height: 52,
                  gem: 3,
                  onTap: () async {
                    final mc = _mcUri(sv);
                    if (mc == null || !await _launch(mc)) {
                      if (context.mounted) _toast(context, 'تعذّر فتح ماين كرافت. أضف العنوان والمنفذ يدوياً.');
                    }
                  },
                ),
                const SizedBox(height: 12),
                PixButton(label: 'الدردشة والمايك', icon: Icons.forum, height: 52, gem: 1, onTap: () => Navigator.push(context, fadeRoute(AtChatPage(sid: widget.sid, name: '${sv['name']}')))),
                if (Fb.isAdmin) ...[
                  const SizedBox(height: 18),
                  const Text('تحكم المطوّر', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
                  const SizedBox(height: 10),
                  PixButton(label: 'تشغيل (افتح موقع أترنوس)', icon: Icons.cloud, height: 58, onTap: () => Navigator.push(context, fadeRoute(const AternosWebPage()))),
                  const SizedBox(height: 10),
                  Row(children: [
                    Expanded(child: PixButton(label: 'تم التشغيل ✓', height: 54, busy: busy, onTap: (!busy && !on) ? () => setRunning(true) : null)),
                    const SizedBox(width: 12),
                    Expanded(child: PixButton(label: 'إطفاء', icon: Icons.stop, height: 54, danger: true, gem: 1, onTap: (!busy && on) ? () => setRunning(false) : null)),
                  ]),
                  const Padding(
                    padding: EdgeInsets.only(top: 8),
                    child: Text('شغّل السيرفر من موقع أترنوس بنفسك، ثم اضغط «تم التشغيل» ليظهر للجميع مع مدة التشغيل. «إطفاء» هنا يغيّر الحالة في التطبيق فقط.', style: TextStyle(color: Colors.white54, fontSize: 12)),
                  ),
                ] else
                  const Padding(
                    padding: EdgeInsets.only(top: 12),
                    child: Text('حالة السيرفر (شغّال/مطفي) يحدّدها المطوّر.', style: TextStyle(color: Colors.white54, fontSize: 12)),
                  ),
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
//  صفحة الدردشة والمايك (تُنشأ عند فتحها فقط حتى تبقى الصفحة الرئيسية خفيفة)
// =====================================================================
class AtChatPage extends StatefulWidget {
  final String sid;
  final String name;
  const AtChatPage({super.key, required this.sid, required this.name});
  @override
  State<AtChatPage> createState() => _AtChatPageState();
}

class _AtChatPageState extends State<AtChatPage> {
  late final ChatController cc = ChatController(widget.sid, widget.name);

  @override
  void dispose() {
    cc.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MbShell(
        child: Scaffold(
          backgroundColor: Colors.transparent,
          resizeToAvoidBottomInset: true,
          body: SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
              child: Column(
                children: [
                  Row(children: [
                    GlassBtn(icon: Icons.arrow_forward, onTap: () => Navigator.pop(context)),
                    const SizedBox(width: 12),
                    Expanded(child: Text(widget.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: green, fontSize: 22, fontWeight: FontWeight.w900))),
                  ]),
                  const SizedBox(height: 10),
                  Expanded(child: ChatPanel(cc: cc, bgAlpha: 0.6)),
                ],
              ),
            ),
          ),
        ),
      );
}

// =====================================================================
//  موقع أترنوس داخل التطبيق (لتشغيل السيرفر يدوياً)
// =====================================================================
class AternosWebPage extends StatefulWidget {
  const AternosWebPage({super.key});
  @override
  State<AternosWebPage> createState() => _AternosWebPageState();
}

class _AternosWebPageState extends State<AternosWebPage> {
  int progress = 0;
  late final WebViewController c = WebViewController()
    ..setJavaScriptMode(JavaScriptMode.unrestricted)
    ..setNavigationDelegate(NavigationDelegate(onProgress: (p) {
      if (mounted) setState(() => progress = p);
    }))
    ..loadRequest(Uri.parse('https://aternos.org/servers/'));

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: bg,
        body: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                child: Row(children: [
                  GlassBtn(icon: Icons.arrow_forward, onTap: () => Navigator.pop(context)),
                  const SizedBox(width: 10),
                  const Expanded(child: Text('موقع أترنوس', style: TextStyle(color: green, fontWeight: FontWeight.w900, fontSize: 20))),
                  GlassBtn(
                    icon: Icons.undo,
                    onTap: () async {
                      if (await c.canGoBack()) await c.goBack();
                    },
                  ),
                  const SizedBox(width: 8),
                  GlassBtn(icon: Icons.refresh, onTap: () => c.reload()),
                ]),
              ),
              if (progress < 100) LinearProgressIndicator(value: progress / 100, color: green, minHeight: 3),
              Expanded(child: ClipRect(child: WebViewWidget(controller: c))),
            ],
          ),
        ),
      );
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
                    if (b != null) {
                      setS(() {
                        custom = b;
                        imgIdx = 0;
                      });
                    }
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
