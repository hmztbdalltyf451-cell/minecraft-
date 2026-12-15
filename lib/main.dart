import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:file_picker/file_picker.dart';
import 'package:url_launcher/url_launcher.dart';

const green = Color(0xFF8BFF35);
const bg = Color(0xFF080B10);
const panel = Color(0xFF141923);
const gemFiles = ['diamond', 'emerald', 'iron', 'gold'];

void main() => runApp(const ServersMbApp());

class Api {
  // Backend URL comes from the API_BASE_URL build variable (GitHub Secret).
  static const baseUrl = String.fromEnvironment('API_BASE_URL', defaultValue: 'https://YOUR-BACKEND-URL');
  static String? token;
  static Map<String, dynamic>? user;

  static Future<Map<String, dynamic>> call(String path, {String method = 'GET', Map<String, dynamic>? body}) async {
    final response = await http.Request(method, Uri.parse('$baseUrl$path'))
      ..headers.addAll({'Content-Type': 'application/json', if (token != null) 'Authorization': 'Bearer $token'})
      ..body = body == null ? '' : jsonEncode(body);
    final streamed = await response.send();
    final raw = await streamed.stream.bytesToString();
    final data = raw.isEmpty ? <String, dynamic>{} : jsonDecode(raw) as Map<String, dynamic>;
    if (streamed.statusCode >= 400) throw Exception(data['error'] ?? 'حدث خطأ في الاتصال');
    return data;
  }
}

class Sfx {
  static final AudioPlayer _p = AudioPlayer();
  static bool musicMuted = false;
  static Future<void> tap() async {
    HapticFeedback.lightImpact();
    try {
      await _p.play(AssetSource('audio/min.mp3'));
    } catch (_) {}
  }
}

Route<T> fadeRoute<T>(Widget page) => PageRouteBuilder<T>(
      transitionDuration: const Duration(milliseconds: 450),
      pageBuilder: (_, __, ___) => page,
      transitionsBuilder: (_, anim, __, child) => FadeTransition(
        opacity: anim,
        child: SlideTransition(
          position: Tween<Offset>(begin: const Offset(0, 0.04), end: Offset.zero)
              .animate(CurvedAnimation(parent: anim, curve: Curves.easeOut)),
          child: child,
        ),
      ),
    );

int serverImgIndex(Map s) {
  final k = '${s['id'] ?? s['name'] ?? ''}';
  var h = 0;
  for (final u in k.codeUnits) {
    h = (h * 31 + u) & 0x7fffffff;
  }
  return h % 5 + 1;
}

bool isOnline(Map s) {
  final st = '${s['status']}'.toLowerCase();
  return st == 'running' || st == 'online' || st == 'started';
}

void notReady(BuildContext context) {
  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
    content: Text('التشغيل والإيقاف الفعليان سيُربطان في المرحلة القادمة.'),
  ));
}

// ---------- Visual building blocks ----------

class BlockPainter extends CustomPainter {
  final Color grass;
  final int seed;
  const BlockPainter({required this.grass, this.seed = 1});

  int _h(int x, int y) => ((x * 73856093) ^ (y * 19349663) ^ (seed * 83492791)).abs() % 100;

  @override
  void paint(Canvas canvas, Size size) {
    const px = 6.0;
    final p = Paint();
    p.color = const Color(0xFF7A4B24);
    canvas.drawRect(Offset.zero & size, p);
    final cols = (size.width / px).ceil();
    final rows = (size.height / px).ceil();
    for (var y = 0; y < rows; y++) {
      for (var x = 0; x < cols; x++) {
        final h = _h(x, y);
        if (h < 22) {
          p.color = const Color(0x30000000);
          canvas.drawRect(Rect.fromLTWH(x * px, y * px, px, px), p);
        } else if (h > 88) {
          p.color = const Color(0x18FFFFFF);
          canvas.drawRect(Rect.fromLTWH(x * px, y * px, px, px), p);
        }
      }
    }
    for (var x = 0; x < cols; x++) {
      final d = 2 + (_h(x, 99) % 2);
      p.color = grass;
      canvas.drawRect(Rect.fromLTWH(x * px, 0, px, d * px), p);
      p.color = const Color(0x33000000);
      canvas.drawRect(Rect.fromLTWH(x * px, (d - 1) * px, px, px * 0.5), p);
    }
  }

  @override
  bool shouldRepaint(covariant BlockPainter old) => old.grass != grass || old.seed != seed;
}

class PixButton extends StatefulWidget {
  final String label;
  final IconData? icon;
  final VoidCallback? onTap;
  final double height;
  final bool danger;
  final bool busy;
  final int gem;
  const PixButton({
    super.key,
    required this.label,
    this.icon,
    this.onTap,
    this.height = 58,
    this.danger = false,
    this.busy = false,
    this.gem = 0,
  });
  @override
  State<PixButton> createState() => _PixButtonState();
}

class _PixButtonState extends State<PixButton> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 2200))..repeat();
  bool _down = false;

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onTap != null && !widget.busy;
    final grass = widget.danger ? const Color(0xFFE53935) : green;
    final glow = widget.danger ? const Color(0x66E53935) : const Color(0x668BFF35);
    final gemName = gemFiles[(widget.label.length + widget.gem) % 4];
    return GestureDetector(
      onTapDown: enabled ? (_) => setState(() => _down = true) : null,
      onTapCancel: () {
        if (_down) setState(() => _down = false);
      },
      onTapUp: (_) {
        if (_down) setState(() => _down = false);
      },
      onTap: enabled
          ? () {
              Sfx.tap();
              widget.onTap!();
            }
          : null,
      child: AnimatedScale(
        scale: _down ? 0.94 : 1.0,
        duration: const Duration(milliseconds: 90),
        child: Opacity(
          opacity: enabled ? 1.0 : 0.6,
          child: SizedBox(
            height: widget.height,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned.fill(
                  child: Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: const Color(0xFF2B1A0B), width: 3),
                      boxShadow: [BoxShadow(color: glow, blurRadius: _down ? 6 : 16)],
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(3),
                      child: AnimatedBuilder(
                        animation: _c,
                        builder: (context, _) => Stack(
                          children: [
                            Positioned.fill(child: CustomPaint(painter: BlockPainter(grass: grass, seed: widget.label.length))),
                            Positioned.fill(
                              child: Align(
                                alignment: Alignment(-1.6 + 3.2 * _c.value, 0),
                                child: Transform.rotate(
                                  angle: 0.5,
                                  child: Container(width: 14, height: widget.height * 2, color: const Color(0x26FFFFFF)),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned.fill(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Center(
                      child: widget.busy
                          ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 3, color: Colors.white))
                          : Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (widget.icon != null) ...[
                                  Icon(widget.icon, color: Colors.white, size: widget.height * 0.42),
                                  const SizedBox(width: 8),
                                ],
                                Flexible(
                                  child: Text(
                                    widget.label,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w900,
                                      fontSize: widget.height * 0.32,
                                      shadows: const [Shadow(color: Colors.black87, blurRadius: 3, offset: Offset(1.5, 1.5))],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                    ),
                  ),
                ),
                Positioned(
                  top: -7,
                  right: -5,
                  child: IgnorePointer(
                    child: AnimatedBuilder(
                      animation: _c,
                      builder: (context, _) {
                        final t = math.sin(_c.value * math.pi * 2);
                        return Opacity(
                          opacity: 0.75 + 0.25 * t,
                          child: Transform.scale(
                            scale: 0.85 + 0.2 * t,
                            child: Transform.rotate(
                              angle: 0.35 * t,
                              child: Image.asset(
                                'assets/images/$gemName.png',
                                width: 22,
                                height: 22,
                                filterQuality: FilterQuality.none,
                                errorBuilder: (a, b, c) => const SizedBox(),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class GlassBtn extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  final double size;
  const GlassBtn({super.key, required this.icon, required this.onTap, this.size = 42});
  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: () {
          Sfx.tap();
          onTap();
        },
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: const Color(0x99101820),
            border: Border.all(color: const Color(0x668BFF35)),
          ),
          child: Icon(icon, color: green, size: size * 0.52),
        ),
      );
}

BoxDecoration glassBox({double r = 18, int a = 170, Color border = const Color(0x338BFF35)}) => BoxDecoration(
      color: Color.fromARGB(a, 10, 14, 22),
      borderRadius: BorderRadius.circular(r),
      border: Border.all(color: border),
    );

class SwingingM extends StatefulWidget {
  const SwingingM({super.key});
  @override
  State<SwingingM> createState() => _SwingingMState();
}

class _SwingingMState extends State<SwingingM> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 2600))..repeat(reverse: true);
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _c,
        builder: (context, _) {
          final angle = (Curves.easeInOut.transform(_c.value) - 0.5) * 0.5;
          return Transform(
            alignment: Alignment.topCenter,
            transform: Matrix4.rotationZ(angle),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(width: 3, height: 70, color: const Color(0xFFC8A26B)),
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    border: Border.all(color: const Color(0xFF2B1A0B), width: 3),
                    boxShadow: const [BoxShadow(color: Color(0x668BFF35), blurRadius: 14)],
                  ),
                  child: CustomPaint(
                    painter: const BlockPainter(grass: green, seed: 7),
                    child: const Center(
                      child: Padding(
                        padding: EdgeInsets.only(top: 6),
                        child: Text(
                          'M',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 24,
                            fontWeight: FontWeight.w900,
                            decoration: TextDecoration.none,
                            shadows: [Shadow(color: Colors.black87, blurRadius: 3, offset: Offset(1.5, 1.5))],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      );
}

class GemRain extends StatefulWidget {
  const GemRain({super.key});
  @override
  State<GemRain> createState() => _GemRainState();
}

class _GemRainState extends State<GemRain> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(seconds: 24))..repeat();
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: LayoutBuilder(
          builder: (context, box) => AnimatedBuilder(
            animation: _c,
            builder: (context, _) {
              final kids = <Widget>[];
              for (var i = 0; i < 9; i++) {
                final t = (_c.value * (1 + (i % 3)) + i / 9) % 1.0;
                final x = ((i * 0.37) % 1.0) * box.maxWidth + math.sin(t * math.pi * 2 + i) * 14;
                final y = box.maxHeight * (1 - t);
                final o = (math.sin(t * math.pi) * 0.55).abs();
                kids.add(Positioned(
                  left: x,
                  top: y,
                  child: Opacity(
                    opacity: o > 1.0 ? 1.0 : o,
                    child: Transform.rotate(
                      angle: t * 6.28,
                      child: Image.asset(
                        'assets/images/${gemFiles[i % 4]}.png',
                        width: 22,
                        height: 22,
                        filterQuality: FilterQuality.none,
                        errorBuilder: (a, b, c) => const SizedBox(),
                      ),
                    ),
                  ),
                ));
              }
              return Stack(children: kids);
            },
          ),
        ),
      );
}

class MbBackground extends StatefulWidget {
  const MbBackground({super.key});
  @override
  State<MbBackground> createState() => _MbBackgroundState();
}

class _MbBackgroundState extends State<MbBackground> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(seconds: 28))..repeat(reverse: true);
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(
        fit: StackFit.expand,
        children: [
          AnimatedBuilder(
            animation: _c,
            builder: (context, _) => Transform.scale(
              scale: 1.08 + 0.05 * _c.value,
              child: Image.asset(
                'assets/images/bg.jpg',
                fit: BoxFit.cover,
                errorBuilder: (a, b, c) => Container(color: bg),
              ),
            ),
          ),
          Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0x55000000), Color(0xAA000000)],
              ),
            ),
          ),
          const GemRain(),
        ],
      );
}

class MbShell extends StatelessWidget {
  final Widget child;
  const MbShell({super.key, required this.child});
  @override
  Widget build(BuildContext context) => Material(
        color: bg,
        child: Stack(
          children: [
            const Positioned.fill(child: MbBackground()),
            Positioned.fill(child: child),
            const Positioned(top: 0, left: 18, child: IgnorePointer(child: SwingingM())),
          ],
        ),
      );
}

class PulseDot extends StatefulWidget {
  final Color color;
  const PulseDot({super.key, required this.color});
  @override
  State<PulseDot> createState() => _PulseDotState();
}

class _PulseDotState extends State<PulseDot> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100))..repeat(reverse: true);
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _c,
        builder: (context, _) => Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(
            color: widget.color,
            shape: BoxShape.circle,
            boxShadow: [BoxShadow(color: widget.color, blurRadius: 3 + 9 * _c.value)],
          ),
        ),
      );
}

class StatusChip extends StatelessWidget {
  final bool on;
  const StatusChip({super.key, required this.on});
  @override
  Widget build(BuildContext context) {
    final c = on ? green : const Color(0xFFFF5252);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: const Color(0xCC000000),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: c, width: 1.5),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          PulseDot(color: c),
          const SizedBox(width: 8),
          Text(on ? 'شغّال' : 'مطفي', style: TextStyle(color: c, fontWeight: FontWeight.w900, fontSize: 13)),
        ],
      ),
    );
  }
}

// ---------- App ----------

class ServersMbApp extends StatefulWidget {
  const ServersMbApp({super.key});
  @override
  State<ServersMbApp> createState() => _ServersMbAppState();
}

class _ServersMbAppState extends State<ServersMbApp> with WidgetsBindingObserver {
  final music = AudioPlayer();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // Add craft.mp3 to assets/audio/ to enable background music.
    music.setReleaseMode(ReleaseMode.loop);
    music.setVolume(.22);
    music.play(AssetSource('audio/craft.mp3')).catchError((_) {});
  }

  // Pause the music whenever the app leaves the foreground.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      if (!Sfx.musicMuted) music.resume().catchError((_) {});
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      music.pause().catchError((_) {});
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    music.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
        debugShowCheckedModeBanner: false,
        title: 'SERVERS MB',
        theme: ThemeData.dark().copyWith(
          scaffoldBackgroundColor: bg,
          colorScheme: const ColorScheme.dark(primary: green, secondary: Colors.deepPurpleAccent),
          textTheme: ThemeData.dark().textTheme.apply(fontFamily: 'GFFArabic'),
          cardColor: panel,
          useMaterial3: true,
        ),
        builder: (context, child) => Directionality(
          textDirection: TextDirection.rtl,
          child: child ?? const SizedBox(),
        ),
        home: LoginPage(music: music),
      );
}

// ---------- Login ----------

class LoginPage extends StatefulWidget {
  final AudioPlayer music;
  const LoginPage({super.key, required this.music});
  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> with SingleTickerProviderStateMixin {
  final name = TextEditingController(), pass = TextEditingController();
  bool busy = false, hide = true;
  String error = '';
  late final AnimationController intro = AnimationController(vsync: this, duration: const Duration(milliseconds: 1500))..forward();

  Future<void> login() async {
    setState(() {
      busy = true;
      error = '';
    });
    try {
      final data = await Api.call('/api/auth/login', method: 'POST', body: {'name': name.text.trim(), 'password': pass.text});
      Api.token = data['token'];
      Api.user = data['user'];
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('token', Api.token!);
      if (!mounted) return;
      Navigator.pushReplacement(context, fadeRoute(WelcomePage(music: widget.music)));
    } catch (e) {
      setState(() => error = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  void dispose() {
    name.dispose();
    pass.dispose();
    intro.dispose();
    super.dispose();
  }

  InputDecoration _dec(String label, IconData icon, {Widget? suffix}) => InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon, color: green),
        suffixIcon: suffix,
        filled: true,
        fillColor: const Color(0xCC0C1018),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: Color(0x558BFF35))),
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: green, width: 2)),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
      );

  @override
  Widget build(BuildContext context) => MbShell(
        child: Scaffold(
          backgroundColor: Colors.transparent,
          body: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: FadeTransition(
                opacity: intro,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      width: 104,
                      height: 104,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(color: green, width: 3),
                        boxShadow: const [BoxShadow(color: Color(0x888BFF35), blurRadius: 30)],
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(20),
                        child: Image.asset(
                          'assets/images/app_icon.jpg',
                          fit: BoxFit.cover,
                          errorBuilder: (a, b, c) => const Icon(Icons.grass, size: 60, color: green),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    SlideTransition(
                      position: Tween<Offset>(begin: const Offset(0, -.5), end: Offset.zero)
                          .animate(CurvedAnimation(parent: intro, curve: Curves.bounceOut)),
                      child: const Text(
                        'SERVERS MB',
                        style: TextStyle(
                          fontSize: 36,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 1.5,
                          color: green,
                          shadows: [Shadow(color: Color(0xAA8BFF35), blurRadius: 18), Shadow(color: Colors.black, blurRadius: 4, offset: Offset(2, 2))],
                        ),
                      ),
                    ),
                    const Text('MINECRAFT SERVER MANAGER', style: TextStyle(color: Colors.white70, fontSize: 11, letterSpacing: 2)),
                    const SizedBox(height: 28),
                    Container(
                      padding: const EdgeInsets.all(18),
                      decoration: glassBox(r: 22, a: 150),
                      child: Column(
                        children: [
                          TextField(controller: name, decoration: _dec('اسم المستخدم', Icons.person)),
                          const SizedBox(height: 12),
                          TextField(
                            controller: pass,
                            obscureText: hide,
                            decoration: _dec(
                              'كلمة المرور',
                              Icons.lock,
                              suffix: IconButton(
                                icon: Icon(hide ? Icons.visibility : Icons.visibility_off),
                                onPressed: () => setState(() => hide = !hide),
                              ),
                            ),
                          ),
                          AnimatedSwitcher(
                            duration: const Duration(milliseconds: 300),
                            child: error.isEmpty
                                ? const SizedBox(key: ValueKey('noerr'), height: 10)
                                : Padding(
                                    key: ValueKey(error),
                                    padding: const EdgeInsets.all(10),
                                    child: Text(error, style: const TextStyle(color: Colors.redAccent)),
                                  ),
                          ),
                          const SizedBox(height: 8),
                          PixButton(label: 'دخول', icon: Icons.login, height: 60, busy: busy, onTap: busy ? null : login),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    const Text('مساحة خاصة • حتى 5 سيرفرات', style: TextStyle(color: Colors.white60)),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
}

// ---------- Welcome ----------

class WelcomePage extends StatefulWidget {
  final AudioPlayer music;
  const WelcomePage({super.key, required this.music});
  @override
  State<WelcomePage> createState() => _WelcomePageState();
}

class _WelcomePageState extends State<WelcomePage> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 3600))..forward();
  bool _left = false;

  @override
  void initState() {
    super.initState();
    Future.delayed(const Duration(milliseconds: 4300), _go);
  }

  void _go() {
    if (!mounted || _left) return;
    _left = true;
    Navigator.pushReplacement(context, fadeRoute(DashboardPage(music: widget.music)));
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  double _iv(double a, double b, [Curve curve = Curves.easeOutCubic]) {
    final t = ((_c.value - a) / (b - a)).clamp(0.0, 1.0).toDouble();
    return curve.transform(t);
  }

  double _o(double v) => v.clamp(0.0, 1.0).toDouble();

  @override
  Widget build(BuildContext context) {
    final admin = Api.user?['role'] == 'admin';
    final who = admin ? 'أبو عدي' : '${Api.user?['name'] ?? ''}';
    return MbShell(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _go,
        child: Center(
          child: AnimatedBuilder(
            animation: _c,
            builder: (context, _) {
              final logo = _iv(0.0, 0.25, Curves.easeOutBack);
              final hello = _iv(0.20, 0.45);
              final nm = _iv(0.35, 0.65, Curves.easeOutBack);
              final sub = _iv(0.60, 0.85);
              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Transform.scale(
                    scale: logo,
                    child: Container(
                      width: 120,
                      height: 120,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(28),
                        border: Border.all(color: green, width: 3),
                        boxShadow: const [BoxShadow(color: Color(0xAA8BFF35), blurRadius: 40)],
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(24),
                        child: Image.asset(
                          'assets/images/app_icon.jpg',
                          fit: BoxFit.cover,
                          errorBuilder: (a, b, c) => const Icon(Icons.grass, size: 70, color: green),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 26),
                  Opacity(
                    opacity: _o(hello),
                    child: Transform.translate(
                      offset: Offset(0, 24 * (1 - hello)),
                      child: const Text('أهلاً بك', style: TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.w700)),
                    ),
                  ),
                  Opacity(
                    opacity: _o(nm),
                    child: Transform.scale(
                      scale: nm,
                      child: Text(
                        who,
                        style: const TextStyle(
                          color: green,
                          fontSize: 52,
                          fontWeight: FontWeight.w900,
                          shadows: [Shadow(color: Color(0xCC8BFF35), blurRadius: 26), Shadow(color: Colors.black, blurRadius: 5, offset: Offset(2, 3))],
                        ),
                      ),
                    ),
                  ),
                  Opacity(
                    opacity: _o(sub),
                    child: Transform.translate(
                      offset: Offset(0, 20 * (1 - sub)),
                      child: const Text('نوّرت برنامجك', style: TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.w700)),
                    ),
                  ),
                  const SizedBox(height: 28),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (var i = 0; i < 4; i++)
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          child: Transform.scale(
                            scale: _iv(0.70 + i * 0.06, 0.90 + i * 0.03, Curves.easeOutBack),
                            child: Image.asset(
                              'assets/images/${gemFiles[i]}.png',
                              width: 40,
                              height: 40,
                              filterQuality: FilterQuality.none,
                              errorBuilder: (a, b, c) => const SizedBox(width: 40, height: 40),
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 30),
                  Opacity(opacity: _o(sub) * 0.7, child: const Text('اضغط للمتابعة', style: TextStyle(color: Colors.white70, fontSize: 12))),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

// ---------- Server card ----------

class ServerCard extends StatelessWidget {
  final Map s;
  final bool admin;
  final VoidCallback onOpen;
  final VoidCallback onDelete;
  final VoidCallback onStart;
  final VoidCallback onStop;
  const ServerCard({
    super.key,
    required this.s,
    required this.admin,
    required this.onOpen,
    required this.onDelete,
    required this.onStart,
    required this.onStop,
  });

  @override
  Widget build(BuildContext context) {
    final on = isOnline(s);
    final edge = on ? green : const Color(0xFFFF5252);
    final glow = on ? const Color(0x6600FF3C) : const Color(0x66FF3C3C);
    final top = on ? const Color(0x331B7A1B) : const Color(0x339B1C1C);
    final bottom = on ? const Color(0xEE0F3D0F) : const Color(0xEE501010);
    final online = '${s['players_online'] ?? 0}';
    final maxP = '${s['max_players'] ?? '-'}';
    return GestureDetector(
      onTap: () {
        Sfx.tap();
        onOpen();
      },
      child: Container(
        height: 236,
        margin: const EdgeInsets.only(bottom: 18),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: edge, width: 2.5),
          boxShadow: [BoxShadow(color: glow, blurRadius: 22, spreadRadius: 1)],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(19),
          child: Stack(
            fit: StackFit.expand,
            children: [
              Image.asset(
                'assets/images/srv${serverImgIndex(s)}.jpg',
                fit: BoxFit.cover,
                errorBuilder: (a, b, c) => Container(color: panel),
              ),
              Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [top, bottom]),
                ),
              ),
              Positioned(
                top: 12,
                left: 12,
                right: 12,
                child: Row(
                  children: [
                    StatusChip(on: on),
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(color: const Color(0xCC000000), borderRadius: BorderRadius.circular(20)),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.people, size: 16, color: Colors.white),
                          const SizedBox(width: 6),
                          Text('$online / $maxP', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 13)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              Positioned(
                left: 14,
                right: 14,
                bottom: 14,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${s['name']}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 26,
                        fontWeight: FontWeight.w900,
                        shadows: [Shadow(color: Colors.black, blurRadius: 6, offset: Offset(2, 2))],
                      ),
                    ),
                    Text(
                      'الإصدار: ${s['game_version'] ?? '-'}',
                      style: const TextStyle(color: Colors.white70, fontSize: 13, shadows: [Shadow(color: Colors.black, blurRadius: 4)]),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(child: PixButton(label: 'تشغيل', icon: Icons.play_arrow, height: 54, gem: 0, onTap: onStart)),
                        const SizedBox(width: 10),
                        Expanded(child: PixButton(label: 'إيقاف', icon: Icons.stop, height: 54, danger: true, gem: 1, onTap: onStop)),
                        if (admin) ...[
                          const SizedBox(width: 10),
                          GlassBtn(icon: Icons.delete_outline, onTap: onDelete, size: 48),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------- Server details ----------

class ServerDetailsPage extends StatelessWidget {
  final Map server;
  const ServerDetailsPage({super.key, required this.server});

  String get address => (server['host'] ?? '').toString();
  String get port => (server['port'] ?? '').toString();
  String get displayAddress => address.isEmpty ? 'لم يُحدد بعد' : address;
  String get displayPort => port.isEmpty ? 'لم يُحدد بعد' : port;

  Future<void> copyText(BuildContext context, String value) async {
    await Clipboard.setData(ClipboardData(text: value));
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم النسخ')));
    }
  }

  Future<void> play(BuildContext context) async {
    if (address.isEmpty || port.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('عنوان IP والمنفذ سيظهران بعد إعداد وتشغيل السيرفر.')));
      return;
    }
    // Minecraft Bedrock Android external-server URI; device/game support varies.
    final title = Uri.encodeComponent((server['name'] ?? 'SERVERS MB').toString());
    final endpoint = Uri.encodeComponent('$address:$port');
    final uri = Uri.parse('minecraft://?addExternalServer=$title|$endpoint');
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok && context.mounted) {
      await showDialog(
        context: context,
        builder: (_) => AlertDialog(
          backgroundColor: panel,
          title: const Text('بيانات السيرفر'),
          content: Text('اسم السيرفر: ${server['name']}\nالعنوان: $address\nالمنفذ: $port\n\nافتح Minecraft ثم أضف هذه البيانات يدوياً.'),
          actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('إغلاق'))],
        ),
      );
    }
  }

  Widget _dataRow(BuildContext context, String label, String value) => Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        decoration: glassBox(r: 16),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: const TextStyle(color: Colors.white60, fontSize: 12)),
                  SelectableText(value, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                ],
              ),
            ),
            GlassBtn(icon: Icons.copy, size: 38, onTap: () => copyText(context, value)),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    final on = isOnline(server);
    final topPad = MediaQuery.of(context).padding.top;
    return MbShell(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: ListView(
          padding: EdgeInsets.zero,
          children: [
            SizedBox(
              height: 290,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Image.asset(
                    'assets/images/srv${serverImgIndex(server)}.jpg',
                    fit: BoxFit.cover,
                    errorBuilder: (a, b, c) => Container(color: panel),
                  ),
                  Container(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [const Color(0x22000000), on ? const Color(0xEE0F3D0F) : const Color(0xEE501010)],
                      ),
                    ),
                  ),
                  Positioned(top: topPad + 8, right: 12, child: GlassBtn(icon: Icons.arrow_forward, onTap: () => Navigator.pop(context))),
                  Positioned(
                    left: 18,
                    right: 18,
                    bottom: 16,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        StatusChip(on: on),
                        const SizedBox(height: 8),
                        Text(
                          server['name']?.toString() ?? 'السيرفر',
                          style: const TextStyle(
                            fontSize: 32,
                            fontWeight: FontWeight.w900,
                            shadows: [Shadow(color: Colors.black, blurRadius: 8, offset: Offset(2, 2))],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('بيانات إدخال السيرفر في Minecraft', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
                  const SizedBox(height: 10),
                  _dataRow(context, 'اسم السيرفر', server['name']?.toString() ?? ''),
                  _dataRow(context, 'عنوان IP / Host', displayAddress),
                  _dataRow(context, 'المنفذ / Port', displayPort),
                  _dataRow(context, 'إصدار اللعبة', server['game_version']?.toString() ?? 'غير محدد'),
                  _dataRow(context, 'الحد الأقصى للاعبين', server['max_players']?.toString() ?? 'غير محدد'),
                  _dataRow(context, 'نوع السيرفر', server['server_type'] == 'world_import' ? 'عالم مستورد' : 'عالم جديد'),
                  const SizedBox(height: 14),
                  PixButton(label: 'العب مباشرة', icon: Icons.sports_esports, height: 68, gem: 2, onTap: () => play(context)),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(child: PixButton(label: 'تشغيل', icon: Icons.play_arrow, height: 60, onTap: () => notReady(context))),
                      const SizedBox(width: 12),
                      Expanded(child: PixButton(label: 'إيقاف', icon: Icons.stop, height: 60, danger: true, gem: 1, onTap: () => notReady(context))),
                    ],
                  ),
                  const SizedBox(height: 14),
                  PixButton(
                    label: 'نسخ بيانات الاتصال',
                    icon: Icons.copy,
                    height: 54,
                    gem: 3,
                    onTap: () => copyText(context, '${server['name']}\n$displayAddress\n$displayPort'),
                  ),
                  const Padding(
                    padding: EdgeInsets.only(top: 12, bottom: 30),
                    child: Text(
                      'قد لا تعمل وصلة الفتح المباشر على كل إصدارات Minecraft أو أجهزة Android. عند تعذرها استخدم الاسم وعنوان IP والمنفذ يدوياً.',
                      style: TextStyle(color: Colors.white54, fontSize: 12),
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

// ---------- Dashboard ----------

class DashboardPage extends StatefulWidget {
  final AudioPlayer music;
  const DashboardPage({super.key, required this.music});
  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> {
  List servers = [];
  List requests = [];
  bool loading = true;
  String error = '';

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> toggleMusic() async {
    Sfx.musicMuted = !Sfx.musicMuted;
    try {
      if (Sfx.musicMuted) {
        await widget.music.pause();
      } else {
        await widget.music.resume();
      }
    } catch (_) {}
    if (mounted) setState(() {});
  }

  Future<void> load() async {
    setState(() => loading = true);
    try {
      final s = await Api.call('/api/servers');
      final r = await Api.call('/api/server-requests');
      servers = s['servers'] ?? [];
      requests = r['requests'] ?? [];
      error = '';
    } catch (e) {
      error = e.toString().replaceFirst('Exception: ', '');
    }
    if (mounted) setState(() => loading = false);
  }

  Future<void> createRequest() async {
    final n = TextEditingController();
    final v = TextEditingController(text: 'LATEST');
    final m = TextEditingController(text: '10');
    String serverType = 'new';
    String? worldFileName;
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          backgroundColor: panel,
          title: const Text('طلب إنشاء سيرفر'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(controller: n, decoration: const InputDecoration(labelText: 'اسم السيرفر')),
                TextField(controller: v, decoration: const InputDecoration(labelText: 'إصدار اللعبة')),
                TextField(controller: m, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'الحد الأقصى للاعبين')),
                const SizedBox(height: 10),
                const Align(alignment: Alignment.centerRight, child: Text('نوع السيرفر')),
                RadioListTile<String>(
                  dense: true,
                  value: 'new',
                  groupValue: serverType,
                  title: const Text('عالم جديد'),
                  onChanged: (x) => setDialogState(() => serverType = x!),
                ),
                RadioListTile<String>(
                  dense: true,
                  value: 'world_import',
                  groupValue: serverType,
                  title: const Text('استيراد MC World'),
                  onChanged: (x) => setDialogState(() => serverType = x!),
                ),
                if (serverType == 'world_import')
                  OutlinedButton.icon(
                    onPressed: () async {
                      final result = await FilePicker.platform.pickFiles(type: FileType.custom, allowedExtensions: ['mcworld', 'zip'], withData: false);
                      if (result != null && result.files.isNotEmpty) {
                        setDialogState(() => worldFileName = result.files.single.name);
                      }
                    },
                    icon: const Icon(Icons.folder_open),
                    label: Text(worldFileName ?? 'اختيار ملف العالم (.mcworld / .zip)'),
                  ),
                if (serverType == 'world_import')
                  const Text(
                    'سيُسجّل اسم الملف في الطلب؛ رفع الملف وتخزينه السحابي يحتاج إعداد مساحة تخزين دائمة.',
                    style: TextStyle(fontSize: 11, color: Colors.orangeAccent),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('إلغاء')),
            FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('إرسال الطلب')),
          ],
        ),
      ),
    );
    if (ok == true) {
      try {
        await Api.call('/api/server-requests', method: 'POST', body: {
          'name': n.text,
          'version': v.text,
          'maxPlayers': int.tryParse(m.text) ?? 10,
          'serverType': serverType,
          'worldFileName': worldFileName,
        });
        await load();
      } catch (e) {
        setState(() => error = e.toString().replaceFirst('Exception: ', ''));
      }
    }
  }

  Future<void> review(dynamic req, String action) async {
    try {
      await Api.call('/api/server-requests/${req['id']}/review', method: 'POST', body: {'action': action});
      await load();
    } catch (e) {
      setState(() => error = e.toString().replaceFirst('Exception: ', ''));
    }
  }

  Future<void> deleteServer(dynamic s) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: panel,
        title: const Text('حذف السيرفر؟'),
        content: Text('سيتم حذف سجل ${s['name']} من التطبيق.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('حذف')),
        ],
      ),
    );
    if (ok == true) {
      try {
        await Api.call('/api/servers/${s['id']}', method: 'DELETE');
        await load();
      } catch (e) {
        setState(() => error = e.toString().replaceFirst('Exception: ', ''));
      }
    }
  }

  Widget _serverItem(int i, bool admin) {
    final Map s = servers[i] as Map;
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: 1),
      duration: Duration(milliseconds: 500 + i * 140),
      curve: Curves.easeOutBack,
      builder: (context, v, child) => Opacity(
        opacity: v.clamp(0.0, 1.0).toDouble(),
        child: Transform.translate(offset: Offset(0, 40 * (1 - v)), child: child),
      ),
      child: ServerCard(
        s: s,
        admin: admin,
        onOpen: () => Navigator.push(context, fadeRoute(ServerDetailsPage(server: s))),
        onDelete: () => deleteServer(s),
        onStart: () => notReady(context),
        onStop: () => notReady(context),
      ),
    );
  }

  Widget _requestItem(dynamic r, bool admin) {
    final st = '${r['status']}';
    final label = st == 'pending' ? 'بانتظار الموافقة' : (st == 'approved' ? 'تمت الموافقة' : (st == 'rejected' ? 'مرفوض' : st));
    final col = st == 'pending' ? Colors.amberAccent : (st == 'approved' ? green : const Color(0xFFFF5252));
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: glassBox(r: 16, border: col),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${r['server_name'] ?? ''}', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900)),
                const SizedBox(height: 4),
                Text('$label • ${r['requester'] ?? 'طلبك'}', style: TextStyle(color: col, fontSize: 13)),
              ],
            ),
          ),
          if (admin && st == 'pending') ...[
            GlassBtn(icon: Icons.check, size: 46, onTap: () => review(r, 'approve')),
            const SizedBox(width: 10),
            GlassBtn(icon: Icons.close, size: 46, onTap: () => review(r, 'reject')),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final admin = Api.user?['role'] == 'admin';
    return MbShell(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        floatingActionButton: SizedBox(
          width: 200,
          child: PixButton(label: 'طلب سيرفر', icon: Icons.add, height: 60, gem: 1, onTap: () => createRequest()),
        ),
        body: SafeArea(
          child: RefreshIndicator(
            onRefresh: load,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 110),
              children: [
                Row(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: Image.asset(
                        'assets/images/app_icon.jpg',
                        width: 42,
                        height: 42,
                        errorBuilder: (a, b, c) => const Icon(Icons.grass, color: green, size: 36),
                      ),
                    ),
                    const SizedBox(width: 10),
                    const Text(
                      'SERVERS MB',
                      style: TextStyle(
                        color: green,
                        fontWeight: FontWeight.w900,
                        fontSize: 22,
                        shadows: [Shadow(color: Color(0x888BFF35), blurRadius: 12)],
                      ),
                    ),
                    const SizedBox(width: 12),
                    GlassBtn(icon: Sfx.musicMuted ? Icons.music_off : Icons.music_note, onTap: toggleMusic),
                    const SizedBox(width: 8),
                    GlassBtn(icon: Icons.refresh, onTap: () => load()),
                    const Spacer(),
                  ],
                ),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: glassBox(r: 20),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('أهلاً ${Api.user?['name'] ?? ''}', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
                            const SizedBox(height: 4),
                            Text('الصلاحية: ${admin ? 'مسؤول' : 'عضو'}', style: const TextStyle(color: green)),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                        decoration: BoxDecoration(
                          color: const Color(0x33000000),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: green),
                        ),
                        child: Text('${servers.length}/5', style: const TextStyle(color: green, fontSize: 22, fontWeight: FontWeight.w900)),
                      ),
                    ],
                  ),
                ),
                if (error.isNotEmpty)
                  Padding(padding: const EdgeInsets.all(8), child: Text(error, style: const TextStyle(color: Colors.redAccent))),
                if (loading) const Padding(padding: EdgeInsets.only(top: 10), child: LinearProgressIndicator(color: green)),
                const SizedBox(height: 18),
                const Text('السيرفرات', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
                const SizedBox(height: 10),
                if (servers.isEmpty && !loading)
                  Container(
                    padding: const EdgeInsets.all(22),
                    decoration: glassBox(r: 18),
                    child: const Text('لا توجد سيرفرات بعد. اطلب سيرفرك الأول من الزر بالأسفل.', textAlign: TextAlign.center),
                  ),
                for (var i = 0; i < servers.length; i++) _serverItem(i, admin),
                const SizedBox(height: 8),
                const Text('طلبات الإنشاء', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
                const SizedBox(height: 10),
                if (requests.isEmpty) const Text('لا توجد طلبات.', style: TextStyle(color: Colors.white70)),
                for (final r in requests) _requestItem(r, admin),
                const SizedBox(height: 20),
                const Text(
                  'ملاحظة: التشغيل والإيقاف الفعلي للسيرفرات سيُربط في المرحلة القادمة.',
                  style: TextStyle(color: Colors.white54, fontSize: 12),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
