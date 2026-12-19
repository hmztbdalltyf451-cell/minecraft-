import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/services.dart';
import '../chat/overlay.dart';
import '../fb/fb.dart';
import '../fb/media.dart';
import '../main.dart';
import 'auth.dart';
import 'aternos.dart';

/// عدّاد الإشعارات (طلبات صداقة + دعوات) — يُشغَّل بعد الدخول.
class Notifs extends ChangeNotifier {
  static final Notifs I = Notifs._();
  Notifs._();
  FbListen? _fr, _inv;
  String _uid = '';

  void start() {
    if (_uid == Fb.uid && _fr != null) return;
    stop();
    _uid = Fb.uid;
    _fr = FbListen('friendRequests/${Fb.uid}')..addListener(notifyListeners);
    _inv = FbListen('invites/${Fb.uid}')..addListener(notifyListeners);
  }

  void stop() {
    _fr?.dispose();
    _inv?.dispose();
    _fr = null;
    _inv = null;
    _uid = '';
  }

  Map<String, dynamic> get requests => _fr?.map ?? {};
  Map<String, dynamic> get invites => _inv?.map ?? {};
  int get count => requests.length + invites.length;
}

class _Names {
  static final Map<String, String> _m = {};
  static final Map<String, Future<String>> _f = {};
  static Future<String> get(String uid) {
    if (_m.containsKey(uid)) return Future.value(_m[uid]);
    return _f[uid] ??= () async {
      try {
        final v = asMap(await Fb.get('users/$uid'));
        _m[uid] = '${v['name'] ?? 'لاعب'}';
      } catch (_) {
        _f.remove(uid);
        return 'لاعب';
      }
      return _m[uid]!;
    }();
  }
}

class UserName extends StatelessWidget {
  final String uid;
  final TextStyle? style;
  const UserName(this.uid, {super.key, this.style});
  @override
  Widget build(BuildContext context) => FutureBuilder<String>(
        future: _Names.get(uid),
        builder: (_, s) => Text(s.data ?? '...', style: style ?? const TextStyle(fontWeight: FontWeight.w900, fontSize: 16), maxLines: 1, overflow: TextOverflow.ellipsis),
      );
}

void _toast(BuildContext c, String m) {
  if (!c.mounted) return;
  ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text(m)));
}

Widget _topBar(BuildContext context, String title, {List<Widget> actions = const []}) => Row(
      children: [
        GlassBtn(icon: Icons.arrow_forward, onTap: () => Navigator.pop(context)),
        const SizedBox(width: 12),
        Text(title, style: const TextStyle(color: green, fontSize: 24, fontWeight: FontWeight.w900)),
        const Spacer(),
        ...actions,
      ],
    );

// ---------------- Friends ----------------
class FriendsPage extends StatefulWidget {
  const FriendsPage({super.key});
  @override
  State<FriendsPage> createState() => _FriendsPageState();
}

class _FriendsPageState extends State<FriendsPage> {
  final idCtl = TextEditingController();
  late final FbListen friends = FbListen('friends/${Fb.uid}')..addListener(_r);
  bool busy = false;
  String info = '';
  String? foundUid;
  String foundName = '';

  void _r() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    friends.dispose();
    idCtl.dispose();
    super.dispose();
  }

  Future<void> search() async {
    final h = idCtl.text.trim();
    if (h.isEmpty) return;
    setState(() {
      busy = true;
      info = '';
      foundUid = null;
    });
    try {
      final u = await Fb.get('userIds/$h');
      if (u == null) {
        info = 'لا يوجد مستخدم بهذا الـ ID';
      } else if ('$u' == Fb.uid) {
        info = 'هذا الـ ID هو حسابك أنت';
      } else {
        foundUid = '$u';
        foundName = await _Names.get('$u');
      }
    } catch (e) {
      info = errText(e);
    }
    if (mounted) setState(() => busy = false);
  }

  Future<void> sendRequest() async {
    final u = foundUid;
    if (u == null) return;
    try {
      if (friends.map.containsKey(u)) {
        setState(() => info = 'أنتما صديقان بالفعل');
        return;
      }
      await Fb.put('friendRequests/$u/${Fb.uid}', {'name': Fb.name, 'ts': {'.sv': 'timestamp'}});
      setState(() {
        info = 'تم إرسال طلب الصداقة إلى $foundName';
        foundUid = null;
        idCtl.clear();
      });
    } catch (e) {
      setState(() => info = errText(e));
    }
  }

  Future<void> unfriend(String u) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: panel,
        title: const Text('إزالة الصديق؟'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('إزالة')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await Fb.delete('friends/${Fb.uid}/$u');
      await Fb.delete('friends/$u/${Fb.uid}');
    } catch (e) {
      _toast(context, errText(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final list = friends.map.keys.toList();
    return MbShell(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 40),
            children: [
              _topBar(context, 'الأصدقاء'),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: glassBox(r: 18),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        const Text('الـ ID الخاص بك', style: TextStyle(color: Colors.white60, fontSize: 12)),
                        SelectableText(Fb.handle, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900, color: green, letterSpacing: 2)),
                      ]),
                    ),
                    GlassBtn(
                      icon: Icons.copy,
                      onTap: () async {
                        await Clipboard.setData(ClipboardData(text: Fb.handle));
                        _toast(context, 'تم النسخ');
                      },
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              const Text('بحث عن صديق بالـ ID', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900)),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(child: TextField(controller: idCtl, keyboardType: TextInputType.number, onSubmitted: (_) => search(), decoration: fieldDec('اكتب الـ ID', Icons.search))),
                  const SizedBox(width: 8),
                  SizedBox(width: 110, child: PixButton(label: 'بحث', height: 54, busy: busy, onTap: busy ? null : search)),
                ],
              ),
              if (info.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 10), child: Text(info, style: const TextStyle(color: Colors.amberAccent))),
              if (foundUid != null)
                Container(
                  margin: const EdgeInsets.only(top: 10),
                  padding: const EdgeInsets.all(12),
                  decoration: glassBox(r: 16, border: green),
                  child: Row(children: [
                    Avatar(foundUid!, size: 46),
                    const SizedBox(width: 12),
                    Expanded(child: Text(foundName, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 17))),
                    SizedBox(width: 120, child: PixButton(label: 'إضافة', icon: Icons.person_add, height: 46, onTap: sendRequest)),
                  ]),
                ),
              const SizedBox(height: 22),
              Text('أصدقائي (${list.length})', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900)),
              const SizedBox(height: 8),
              if (list.isEmpty) Container(padding: const EdgeInsets.all(18), decoration: glassBox(r: 16), child: const Text('لا أصدقاء بعد. ابحث بالـ ID لإضافة أول صديق.', textAlign: TextAlign.center)),
              for (final u in list)
                Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.all(10),
                  decoration: glassBox(r: 16),
                  child: Row(children: [
                    Avatar(u, size: 44),
                    const SizedBox(width: 12),
                    Expanded(child: UserName(u)),
                    GlassBtn(icon: Icons.person_remove, size: 38, onTap: () => unfriend(u)),
                  ]),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------------- Notifications ----------------
class NotificationsPage extends StatefulWidget {
  const NotificationsPage({super.key});
  @override
  State<NotificationsPage> createState() => _NotificationsPageState();
}

class _NotificationsPageState extends State<NotificationsPage> {
  @override
  void initState() {
    super.initState();
    Notifs.I.addListener(_r);
  }

  void _r() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    Notifs.I.removeListener(_r);
    super.dispose();
  }

  Future<void> accept(String from) async {
    try {
      await Fb.put('friends/$from/${Fb.uid}', true);
      await Fb.put('friends/${Fb.uid}/$from', true);
      await Fb.delete('friendRequests/${Fb.uid}/$from');
    } catch (e) {
      _toast(context, errText(e));
    }
  }

  Future<void> reject(String from) async {
    try {
      await Fb.delete('friendRequests/${Fb.uid}/$from');
    } catch (e) {
      _toast(context, errText(e));
    }
  }

  Future<void> joinInvite(String id, Map inv) async {
    try {
      final sid = '${inv['serverId']}';
      final s = await Fb.get('servers/$sid');
      await Fb.delete('invites/${Fb.uid}/$id');
      if (s == null) {
        _toast(context, 'هذا السيرفر لم يعد موجوداً');
        return;
      }
      if (!mounted) return;
      Navigator.push(context, fadeRoute(AtServerPage(sid: sid, initial: asMap(s))));
    } catch (e) {
      _toast(context, errText(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final reqs = Notifs.I.requests;
    final invs = Notifs.I.invites;
    final invKeys = invs.keys.toList()..sort((a, b) => b.compareTo(a));
    return MbShell(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 40),
            children: [
              _topBar(context, 'الإشعارات'),
              const SizedBox(height: 16),
              if (reqs.isEmpty && invs.isEmpty) Container(padding: const EdgeInsets.all(22), decoration: glassBox(r: 18), child: const Text('لا توجد إشعارات', textAlign: TextAlign.center)),
              if (invs.isNotEmpty) const Text('دعوات للسيرفرات', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900)),
              for (final k in invKeys)
                Builder(builder: (_) {
                  final inv = asMap(invs[k]);
                  return Container(
                    margin: const EdgeInsets.only(top: 8),
                    padding: const EdgeInsets.all(12),
                    decoration: glassBox(r: 16, border: green),
                    child: Row(children: [
                      Avatar('${inv['fromUid']}', size: 46),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('${inv['fromName']} يدعوك', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15)),
                          Text('إلى سيرفر ${inv['serverName']} • ${ago(asInt(inv['ts']))}', style: const TextStyle(color: Colors.white70, fontSize: 12)),
                        ]),
                      ),
                      GlassBtn(icon: Icons.play_arrow, size: 42, onTap: () => joinInvite(k, inv)),
                      const SizedBox(width: 6),
                      GlassBtn(icon: Icons.close, size: 42, onTap: () => Fb.delete('invites/${Fb.uid}/$k')),
                    ]),
                  );
                }),
              if (reqs.isNotEmpty) const Padding(padding: EdgeInsets.only(top: 18), child: Text('طلبات الصداقة', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900))),
              for (final e in reqs.entries)
                Container(
                  margin: const EdgeInsets.only(top: 8),
                  padding: const EdgeInsets.all(12),
                  decoration: glassBox(r: 16),
                  child: Row(children: [
                    Avatar(e.key, size: 46),
                    const SizedBox(width: 12),
                    Expanded(child: Text('${asMap(e.value)['name']}', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16))),
                    GlassBtn(icon: Icons.check, size: 42, onTap: () => accept(e.key)),
                    const SizedBox(width: 6),
                    GlassBtn(icon: Icons.close, size: 42, onTap: () => reject(e.key)),
                  ]),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------------- Profile ----------------
class ProfilePage extends StatefulWidget {
  final AudioPlayer music;
  const ProfilePage({super.key, required this.music});
  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  int rev = 0;
  bool ovOn = true;

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((p) {
      if (mounted) setState(() => ovOn = p.getBool('ov_on') ?? true);
    });
  }

  Future<void> rename() async {
    final c = TextEditingController(text: Fb.name);
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: panel,
        title: const Text('تغيير الاسم'),
        content: TextField(controller: c, maxLength: 30, decoration: const InputDecoration(labelText: 'الاسم')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('حفظ')),
        ],
      ),
    );
    if (ok != true || c.text.trim().isEmpty) return;
    try {
      await Fb.updateName(c.text.trim());
      if (mounted) setState(() {});
    } catch (e) {
      _toast(context, errText(e));
    }
  }

  Future<void> logout() async {
    await GameOverlay.close();
    Notifs.I.stop();
    await Fb.signOut();
    Api.token = null;
    Api.user = null;
    if (!mounted) return;
    Navigator.pushAndRemoveUntil(context, fadeRoute(FbLoginPage(music: widget.music)), (r) => false);
  }

  @override
  Widget build(BuildContext context) => MbShell(
        child: Scaffold(
          backgroundColor: Colors.transparent,
          body: SafeArea(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 40),
              children: [
                _topBar(context, 'حسابي'),
                const SizedBox(height: 24),
                Center(
                  child: GestureDetector(
                    onTap: () async {
                      await Navigator.push(context, fadeRoute(const AvatarSetupPage()));
                      if (mounted) setState(() => rev++);
                    },
                    child: KeyedSubtree(key: ValueKey(rev), child: Avatar(Fb.uid, size: 130)),
                  ),
                ),
                const SizedBox(height: 8),
                const Center(child: Text('اضغط الصورة لتغييرها', style: TextStyle(color: Colors.white54, fontSize: 12))),
                const SizedBox(height: 20),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: glassBox(r: 18),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Expanded(child: Text(Fb.name, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900))),
                      GlassBtn(icon: Icons.edit, size: 38, onTap: rename),
                    ]),
                    const SizedBox(height: 6),
                    Text(Fb.email, style: const TextStyle(color: Colors.white60)),
                    const SizedBox(height: 6),
                    Text('ID: ${Fb.handle}', style: const TextStyle(color: green, fontWeight: FontWeight.w900, fontSize: 18)),
                    if (Fb.isAdmin) const Padding(padding: EdgeInsets.only(top: 6), child: Text('الصلاحية: مطوّر', style: TextStyle(color: Colors.amberAccent))),
                  ]),
                ),
                const SizedBox(height: 14),
                Container(
                  decoration: glassBox(r: 18),
                  child: SwitchListTile(
                    value: ovOn,
                    activeColor: green,
                    title: const Text('اللوحة العائمة فوق اللعبة', style: TextStyle(fontWeight: FontWeight.w900)),
                    onChanged: (v) async {
                      setState(() => ovOn = v);
                      final p = await SharedPreferences.getInstance();
                      await p.setBool('ov_on', v);
                    },
                  ),
                ),
                const SizedBox(height: 20),
                PixButton(label: 'تسجيل الخروج', icon: Icons.logout, danger: true, height: 58, onTap: logout),
              ],
            ),
          ),
        ),
      );
}
