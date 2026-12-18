import 'dart:async';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../fb/fb.dart';
import '../fb/media.dart';
import '../main.dart';

/// جلسة الـ backend القديمة (منصات bot-hosting). لا نغيّر طريقتها: فقط نحاول فتحها بصمت
/// بعد دخول Firebase حتى تبقى أزرار التشغيل/المنصات القديمة تعمل.
class Legacy {
  static const _memberPw = String.fromEnvironment('LEGACY_MEMBER_PASSWORD', defaultValue: '');

  static Future<void> ensure({String? password}) async {
    try {
      final p = await SharedPreferences.getInstance();
      if (password != null && password.isNotEmpty) await p.setString('lg_pw', password);
      final pw = password ?? p.getString('lg_pw') ?? '';
      final cands = <String>[if (pw.isNotEmpty) pw, if (_memberPw.isNotEmpty && _memberPw != pw) _memberPw];
      for (final c in cands) {
        try {
          final data = await Api.call('/api/auth/login', method: 'POST', body: {'name': Fb.name, 'password': c}).timeout(const Duration(seconds: 10));
          Api.token = data['token'];
          Api.user = data['user'];
          return;
        } catch (_) {}
      }
    } catch (_) {}
  }
}

InputDecoration fieldDec(String label, IconData icon, {Widget? suffix}) => InputDecoration(
      labelText: label,
      prefixIcon: Icon(icon, color: green),
      suffixIcon: suffix,
      filled: true,
      fillColor: const Color(0xCC0C1018),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: Color(0x558BFF35))),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: green, width: 2)),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
    );

Widget _logo() => Container(
      width: 96,
      height: 96,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: green, width: 3),
        boxShadow: const [BoxShadow(color: Color(0x888BFF35), blurRadius: 30)],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: Image.asset('assets/images/app_icon.jpg', fit: BoxFit.cover, errorBuilder: (a, b, c) => const Icon(Icons.grass, size: 56, color: green)),
      ),
    );

Future<void> goAfterAuth(BuildContext context, AudioPlayer music) async {
  final av = await ImgCache.load('avatars/${Fb.uid}');
  if (!context.mounted) return;
  if (av == null) {
    Navigator.pushReplacement(context, fadeRoute(AvatarSetupPage(music: music)));
  } else {
    Navigator.pushReplacement(context, fadeRoute(WelcomePage(music: music)));
  }
}

// ---------------- Boot ----------------
class BootPage extends StatefulWidget {
  final AudioPlayer music;
  const BootPage({super.key, required this.music});
  @override
  State<BootPage> createState() => _BootPageState();
}

class _BootPageState extends State<BootPage> {
  @override
  void initState() {
    super.initState();
    _go();
  }

  Future<void> _go() async {
    final ok = await Fb.restore();
    if (!mounted) return;
    if (!ok) {
      Navigator.pushReplacement(context, fadeRoute(FbLoginPage(music: widget.music)));
      return;
    }
    await Legacy.ensure();
    if (!mounted) return;
    await goAfterAuth(context, widget.music);
  }

  @override
  Widget build(BuildContext context) => MbShell(
        child: Center(child: Column(mainAxisSize: MainAxisSize.min, children: [_logo(), const SizedBox(height: 22), const CircularProgressIndicator(color: green)])),
      );
}

// ---------------- Login ----------------
class FbLoginPage extends StatefulWidget {
  final AudioPlayer music;
  const FbLoginPage({super.key, required this.music});
  @override
  State<FbLoginPage> createState() => _FbLoginPageState();
}

class _FbLoginPageState extends State<FbLoginPage> {
  final mail = TextEditingController(), pass = TextEditingController();
  bool busy = false, hide = true;
  String error = '';

  @override
  void dispose() {
    mail.dispose();
    pass.dispose();
    super.dispose();
  }

  Future<void> login() async {
    if (mail.text.trim().isEmpty || pass.text.isEmpty) {
      setState(() => error = 'أدخل البريد وكلمة المرور');
      return;
    }
    setState(() {
      busy = true;
      error = '';
    });
    try {
      await Fb.signIn(mail.text, pass.text);
      await Legacy.ensure(password: pass.text);
      if (!mounted) return;
      await goAfterAuth(context, widget.music);
      return;
    } catch (e) {
      error = errText(e);
    }
    if (mounted) setState(() => busy = false);
  }

  Future<void> forgot() async {
    if (mail.text.trim().isEmpty) {
      setState(() => error = 'اكتب بريدك أولاً ثم اضغط «نسيت كلمة المرور»');
      return;
    }
    try {
      await Fb.resetPassword(mail.text);
      setState(() => error = 'أُرسل رابط استعادة كلمة المرور إلى بريدك');
    } catch (e) {
      setState(() => error = errText(e));
    }
  }

  @override
  Widget build(BuildContext context) => MbShell(
        child: Scaffold(
          backgroundColor: Colors.transparent,
          body: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(
                children: [
                  _logo(),
                  const SizedBox(height: 12),
                  const Text('SERVERS MB', style: TextStyle(fontSize: 34, fontWeight: FontWeight.w900, color: green, shadows: [Shadow(color: Color(0xAA8BFF35), blurRadius: 18)])),
                  const SizedBox(height: 22),
                  Container(
                    padding: const EdgeInsets.all(18),
                    decoration: glassBox(r: 22, a: 150),
                    child: Column(
                      children: [
                        TextField(controller: mail, keyboardType: TextInputType.emailAddress, decoration: fieldDec('البريد الإلكتروني', Icons.email)),
                        const SizedBox(height: 12),
                        TextField(
                          controller: pass,
                          obscureText: hide,
                          decoration: fieldDec('كلمة المرور', Icons.lock, suffix: IconButton(icon: Icon(hide ? Icons.visibility : Icons.visibility_off), onPressed: () => setState(() => hide = !hide))),
                        ),
                        if (error.isNotEmpty) Padding(padding: const EdgeInsets.all(10), child: Text(error, textAlign: TextAlign.center, style: const TextStyle(color: Colors.amberAccent))),
                        const SizedBox(height: 8),
                        PixButton(label: 'دخول', icon: Icons.login, height: 60, busy: busy, onTap: busy ? null : login),
                        const SizedBox(height: 8),
                        TextButton(onPressed: forgot, child: const Text('نسيت كلمة المرور؟')),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  TextButton(
                    onPressed: () => Navigator.push(context, fadeRoute(RegisterPage(music: widget.music))),
                    child: const Text('ليس لديك حساب؟ إنشاء حساب', style: TextStyle(color: green, fontWeight: FontWeight.w900, fontSize: 16)),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
}

// ---------------- Register ----------------
class RegisterPage extends StatefulWidget {
  final AudioPlayer music;
  const RegisterPage({super.key, required this.music});
  @override
  State<RegisterPage> createState() => _RegisterPageState();
}

class _RegisterPageState extends State<RegisterPage> {
  final nm = TextEditingController(), mail = TextEditingController(), pass = TextEditingController(), pass2 = TextEditingController();
  bool busy = false, hide = true;
  String error = '';

  @override
  void dispose() {
    nm.dispose();
    mail.dispose();
    pass.dispose();
    pass2.dispose();
    super.dispose();
  }

  Future<void> create() async {
    final n = nm.text.trim();
    if (n.isEmpty || n.length > 30) {
      setState(() => error = 'اكتب اسماً (حتى 30 حرفاً)');
      return;
    }
    if (!mail.text.contains('@')) {
      setState(() => error = 'اكتب بريداً صحيحاً');
      return;
    }
    if (pass.text.length < 6) {
      setState(() => error = 'كلمة المرور 6 أحرف على الأقل');
      return;
    }
    if (pass.text != pass2.text) {
      setState(() => error = 'كلمتا المرور غير متطابقتين');
      return;
    }
    setState(() {
      busy = true;
      error = '';
    });
    try {
      await Fb.signUp(n, mail.text, pass.text);
      await Legacy.ensure(password: pass.text);
      if (!mounted) return;
      Navigator.pushAndRemoveUntil(context, fadeRoute(AvatarSetupPage(music: widget.music)), (r) => false);
      return;
    } catch (e) {
      error = errText(e);
    }
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) => MbShell(
        child: Scaffold(
          backgroundColor: Colors.transparent,
          body: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(
                children: [
                  _logo(),
                  const SizedBox(height: 12),
                  const Text('إنشاء حساب', style: TextStyle(fontSize: 28, fontWeight: FontWeight.w900, color: green)),
                  const SizedBox(height: 18),
                  Container(
                    padding: const EdgeInsets.all(18),
                    decoration: glassBox(r: 22, a: 150),
                    child: Column(
                      children: [
                        TextField(controller: nm, decoration: fieldDec('الاسم', Icons.person)),
                        const SizedBox(height: 12),
                        TextField(controller: mail, keyboardType: TextInputType.emailAddress, decoration: fieldDec('البريد الإلكتروني', Icons.email)),
                        const SizedBox(height: 12),
                        TextField(
                          controller: pass,
                          obscureText: hide,
                          decoration: fieldDec('كلمة المرور', Icons.lock, suffix: IconButton(icon: Icon(hide ? Icons.visibility : Icons.visibility_off), onPressed: () => setState(() => hide = !hide))),
                        ),
                        const SizedBox(height: 12),
                        TextField(controller: pass2, obscureText: hide, decoration: fieldDec('تأكيد كلمة المرور', Icons.lock_outline)),
                        if (error.isNotEmpty) Padding(padding: const EdgeInsets.all(10), child: Text(error, textAlign: TextAlign.center, style: const TextStyle(color: Colors.amberAccent))),
                        const SizedBox(height: 8),
                        PixButton(label: 'إنشاء حساب', icon: Icons.person_add, height: 60, busy: busy, onTap: busy ? null : create),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  TextButton(onPressed: () => Navigator.pop(context), child: const Text('لدي حساب', style: TextStyle(color: green, fontWeight: FontWeight.w900, fontSize: 16))),
                ],
              ),
            ),
          ),
        ),
      );
}

// ---------------- Avatar setup / change ----------------
class AvatarSetupPage extends StatefulWidget {
  final AudioPlayer? music;
  const AvatarSetupPage({super.key, this.music});
  @override
  State<AvatarSetupPage> createState() => _AvatarSetupPageState();
}

class _AvatarSetupPageState extends State<AvatarSetupPage> {
  bool busy = false, done = false;
  String error = '';
  int rev = 0;

  bool get setup => widget.music != null;

  Future<void> pick() async {
    setState(() {
      busy = true;
      error = '';
    });
    try {
      final b64 = await pickImageB64(w: 192, h: 192);
      if (b64 != null) {
        await Fb.put('avatars/${Fb.uid}', b64);
        ImgCache.set('avatars/${Fb.uid}', b64);
        done = true;
        rev++;
        if (!setup && mounted) {
          Navigator.pop(context, true);
          return;
        }
      }
    } catch (e) {
      error = errText(e);
    }
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) => MbShell(
        child: Scaffold(
          backgroundColor: Colors.transparent,
          body: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(setup ? 'أضف صورة الملف الشخصي' : 'تغيير الصورة', style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w900, color: green)),
                  const SizedBox(height: 8),
                  const Text('هذه الصورة تظهر لأصدقائك وفي الدردشة', style: TextStyle(color: Colors.white70)),
                  const SizedBox(height: 26),
                  GestureDetector(onTap: busy ? null : pick, child: KeyedSubtree(key: ValueKey(rev), child: Avatar(Fb.uid, size: 150))),
                  const SizedBox(height: 26),
                  if (error.isNotEmpty) Padding(padding: const EdgeInsets.only(bottom: 10), child: Text(error, style: const TextStyle(color: Colors.amberAccent))),
                  PixButton(label: done ? 'اختيار صورة أخرى' : 'اختيار من الاستوديو', icon: Icons.photo_library, height: 58, busy: busy, onTap: busy ? null : pick),
                  if (setup) ...[
                    const SizedBox(height: 14),
                    PixButton(
                      label: 'متابعة',
                      icon: Icons.arrow_back,
                      height: 58,
                      gem: 2,
                      onTap: done ? () => Navigator.pushReplacement(context, fadeRoute(WelcomePage(music: widget.music!))) : null,
                    ),
                    const SizedBox(height: 8),
                    const Text('الصورة إلزامية لإكمال الحساب', style: TextStyle(color: Colors.white54, fontSize: 12)),
                  ] else
                    TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
                ],
              ),
            ),
          ),
        ),
      );
}
