import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:file_picker/file_picker.dart';
import 'package:url_launcher/url_launcher.dart';
import 'chat/overlay.dart';
import 'fb/fb.dart';
import 'fb/media.dart';
import 'screens/aternos.dart';
import 'screens/auth.dart';
import 'screens/social.dart';

const green = Color(0xFF8BFF35);
const bg = Color(0xFF080B10);
const panel = Color(0xFF141923);
const gemFiles = ['diamond', 'emerald', 'iron', 'gold'];

void main() => runApp(const ServersMbApp());

/// نقطة دخول اللوحة العائمة فوق اللعبة (flutter_overlay_window).
@pragma('vm:entry-point')
void overlayMain() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const OverlayApp());
}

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

  static Future<Map<String, dynamic>> upload(String path, Stream<List<int>> stream, int length, String filename) async {
    final req = http.StreamedRequest('POST', Uri.parse('$baseUrl$path'));
    req.headers.addAll({
      'Content-Type': 'application/octet-stream',
      'Authorization': 'Bearer $token',
      'x-filename': Uri.encodeComponent(filename),
    });
    req.contentLength = length;
    stream.listen(req.sink.add, onDone: req.sink.close, onError: (Object e) => req.sink.close(), cancelOnError: true);
    final streamed = await req.send();
    final raw = await streamed.stream.bytesToString();
    final data = raw.isEmpty ? <String, dynamic>{} : jsonDecode(raw) as Map<String, dynamic>;
    if (streamed.statusCode >= 400) throw Exception(data['error'] ?? 'فشل رفع الملف');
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

bool isOnline(Map s) => '${s['status']}' == 'running';

bool isBusyState(Map s) {
  final st = '${s['status']}';
  return st == 'starting' || st == 'installing' || st == 'stopping';
}

String statusLabel(Map s) {
  switch ('${s['status']}') {
    case 'running':
      return 'شغّال';
    case 'starting':
      return 'يبدأ...';
    case 'installing':
      return 'يُثبَّت...';
    case 'stopping':
      return 'يُغلق...';
    case 'node_offline':
      return 'المنصة لا تستجيب';
    case 'awaiting_node':
      return 'بانتظار منصة';
    case 'error':
      return 'خطأ';
    default:
      return 'مطفي';
  }
}

String genToken() {
  final r = math.Random.secure();
  const c = 'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789';
  return List.generate(32, (_) => c[r.nextInt(c.length)]).join();
}

String errText(Object e) => e.toString().replaceFirst('Exception: ', '');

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
  final bool busy;
  final String? label;
  const StatusChip({super.key, required this.on, this.busy = false, this.label});
  @override
  Widget build(BuildContext context) {
    final c = on ? green : (busy ? Colors.amberAccent : const Color(0xFFFF5252));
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
          Text(label ?? (on ? 'شغّال' : 'مطفي'), style: TextStyle(color: c, fontWeight: FontWeight.w900, fontSize: 13)),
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
        home: BootPage(music: music),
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
    final admin = Fb.isAdmin || Api.user?['role'] == 'admin';
    final who = Fb.name.isNotEmpty ? Fb.name : '${Api.user?['name'] ?? ''}';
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
  final bool busy;
  final VoidCallback onOpen;
  final VoidCallback onDelete;
  final VoidCallback onStart;
  final VoidCallback onStop;
  const ServerCard({
    super.key,
    required this.s,
    required this.admin,
    required this.busy,
    required this.onOpen,
    required this.onDelete,
    required this.onStart,
    required this.onStop,
  });

  @override
  Widget build(BuildContext context) {
    final on = isOnline(s);
    final working = isBusyState(s);
    final st = '${s['status']}';
    final edge = on ? green : (working ? Colors.amberAccent : const Color(0xFFFF5252));
    final glow = on ? const Color(0x6600FF3C) : (working ? const Color(0x66FFC107) : const Color(0x66FF3C3C));
    final top = on ? const Color(0x331B7A1B) : const Color(0x339B1C1C);
    final bottom = on ? const Color(0xEE0F3D0F) : const Color(0xEE501010);
    final online = '${s['players_online'] ?? 0}';
    final maxP = '${s['max_players'] ?? '-'}';
    final canStart = !on && !working && st != 'awaiting_node';
    final canStop = on || st == 'starting';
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
                    StatusChip(on: on, busy: working, label: statusLabel(s)),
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
                      'الإصدار: ${s['game_version'] ?? '-'} • المنصة: ${s['node_name'] ?? 'غير مربوط'}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white70, fontSize: 13, shadows: [Shadow(color: Colors.black, blurRadius: 4)]),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(child: PixButton(label: 'تشغيل', icon: Icons.play_arrow, height: 54, busy: busy, onTap: canStart ? onStart : null)),
                        const SizedBox(width: 10),
                        Expanded(child: PixButton(label: 'إيقاف', icon: Icons.stop, height: 54, danger: true, gem: 1, onTap: canStop && !busy ? onStop : null)),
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

class ServerDetailsPage extends StatefulWidget {
  final Map server;
  const ServerDetailsPage({super.key, required this.server});
  @override
  State<ServerDetailsPage> createState() => _ServerDetailsPageState();
}

class _ServerDetailsPageState extends State<ServerDetailsPage> {
  late Map server = widget.server;
  Timer? _t;
  bool busy = false;
  String info = '';

  bool get admin => Api.user?['role'] == 'admin';
  bool get canControl => admin || '${server['created_by']}' == '${Api.user?['id']}';
  String get address => (server['host'] ?? '').toString();
  String get port => (server['port'] ?? '').toString();
  String get displayAddress => address.isEmpty ? 'لم يُحدد بعد' : address;
  String get displayPort => port.isEmpty ? 'لم يُحدد بعد' : port;
  String get id => '${server['id']}';

  @override
  void initState() {
    super.initState();
    _t = Timer.periodic(const Duration(seconds: 6), (_) => refresh());
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  void toast(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
  }

  Future<void> refresh() async {
    try {
      final r = await Api.call('/api/servers');
      for (final x in (r['servers'] as List)) {
        if ('${x['id']}' == id && mounted) setState(() => server = x as Map);
      }
    } catch (_) {}
  }

  Future<void> act(String what) async {
    setState(() => busy = true);
    try {
      await Api.call('/api/servers/$id/$what', method: 'POST');
      await refresh();
    } catch (e) {
      toast(errText(e));
    }
    if (mounted) setState(() => busy = false);
  }

  Future<void> uploadWorld() async {
    final result = await FilePicker.platform.pickFiles(type: FileType.any, withReadStream: true);
    if (result == null || result.files.isEmpty) return;
    final f = result.files.single;
    final lower = f.name.toLowerCase();
    if (!(lower.endsWith('.mcworld') || lower.endsWith('.zip'))) {
      toast('اختر ملف عالم بصيغة .mcworld أو .zip');
      return;
    }
    if (f.readStream == null) {
      toast('تعذر قراءة الملف.');
      return;
    }
    setState(() {
      busy = true;
      info = 'جارٍ رفع ${f.name} ...';
    });
    try {
      await Api.upload('/api/servers/$id/world', f.readStream!, f.size, f.name);
      toast('تم رفع العالم وتجهيزه. يمكنك التشغيل الآن.');
      await refresh();
    } catch (e) {
      toast(errText(e));
    }
    if (mounted) {
      setState(() {
        busy = false;
        info = '';
      });
    }
  }

  Future<void> showLogs() async {
    try {
      final r = await Api.call('/api/servers/$id/logs');
      final lines = (r['logs'] as List).join('\n');
      if (!mounted) return;
      await showDialog(
        context: context,
        builder: (_) => AlertDialog(
          backgroundColor: panel,
          title: const Text('سجل السيرفر'),
          content: SingleChildScrollView(child: SelectableText(lines.isEmpty ? 'لا يوجد سجل بعد.' : lines, style: const TextStyle(fontSize: 11))),
          actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('إغلاق'))],
        ),
      );
    } catch (e) {
      toast(errText(e));
    }
  }

  Future<void> assignNode() async {
    try {
      final r = await Api.call('/api/nodes');
      final nodes = r['nodes'] as List;
      if (!mounted) return;
      if (nodes.isEmpty) {
        toast('لا توجد منصات. أضف منصة من صفحة المنصات أولاً.');
        return;
      }
      final picked = await showDialog<dynamic>(
        context: context,
        builder: (_) => SimpleDialog(
          backgroundColor: panel,
          title: const Text('اختر المنصة'),
          children: [
            for (final n in nodes)
              SimpleDialogOption(
                onPressed: () => Navigator.pop(context, n['id']),
                child: Text('${n['name']}  •  ${n['last_ok'] == true ? 'متصلة' : 'غير متصلة'}${n['server_name'] != null ? '  •  مستخدمة' : ''}'),
              ),
          ],
        ),
      );
      if (picked == null) return;
      await Api.call('/api/servers/$id/assign', method: 'POST', body: {'nodeId': picked});
      await refresh();
    } catch (e) {
      toast(errText(e));
    }
  }

  Future<void> copyText(String value) async {
    await Clipboard.setData(ClipboardData(text: value));
    toast('تم النسخ');
  }

  Future<void> play() async {
    if (address.isEmpty || port.isEmpty) {
      toast('عنوان IP والمنفذ سيظهران بعد تشغيل السيرفر.');
      return;
    }
    // Minecraft Bedrock Android external-server URI; device/game support varies.
    final title = Uri.encodeComponent((server['name'] ?? 'SERVERS MB').toString());
    final endpoint = Uri.encodeComponent('$address:$port');
    final uri = Uri.parse('minecraft://?addExternalServer=$title|$endpoint');
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok && mounted) {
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

  Widget _dataRow(String label, String value) => Container(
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
            GlassBtn(icon: Icons.copy, size: 38, onTap: () => copyText(value)),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    final on = isOnline(server);
    final working = isBusyState(server);
    final st = '${server['status']}';
    final topPad = MediaQuery.of(context).padding.top;
    final needsWorld = server['server_type'] == 'world_import' && server['world_uploaded'] != true;
    final canStart = !on && !working && st != 'awaiting_node' && !busy;
    final canStop = (on || st == 'starting') && !busy;
    final err = '${server['last_error'] ?? ''}';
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
                        StatusChip(on: on, busy: working, label: statusLabel(server)),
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
                  if (err.isNotEmpty && err != 'null')
                    Container(
                      margin: const EdgeInsets.only(bottom: 12),
                      padding: const EdgeInsets.all(12),
                      decoration: glassBox(r: 14, border: const Color(0xFFFF5252)),
                      child: Text(err, style: const TextStyle(color: Colors.redAccent, fontSize: 13)),
                    ),
                  if (needsWorld)
                    Container(
                      margin: const EdgeInsets.only(bottom: 12),
                      padding: const EdgeInsets.all(12),
                      decoration: glassBox(r: 14, border: Colors.amberAccent),
                      child: const Text('هذا السيرفر يعمل بعالم مستورد. ارفع ملف العالم (.mcworld) أولاً، ثم شغّل السيرفر.', style: TextStyle(color: Colors.amberAccent, fontSize: 13)),
                    ),
                  if (info.isNotEmpty) Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(info, style: const TextStyle(color: green))),
                  const Text('بيانات الدخول إلى السيرفر', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
                  const SizedBox(height: 10),
                  _dataRow('اسم السيرفر', server['name']?.toString() ?? ''),
                  _dataRow('عنوان IP', displayAddress),
                  _dataRow('المنفذ (UDP)', displayPort),
                  _dataRow('إصدار اللعبة', '${server['game_version'] ?? 'غير محدد'}'),
                  _dataRow('المنصة', '${server['node_name'] ?? 'غير مربوط'}'),
                  _dataRow('اللاعبون', '${server['players_online'] ?? 0} / ${server['max_players'] ?? '-'}'),
                  const SizedBox(height: 14),
                  PixButton(label: 'العب مباشرة', icon: Icons.sports_esports, height: 68, gem: 2, onTap: on ? play : null),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(child: PixButton(label: 'تشغيل', icon: Icons.play_arrow, height: 60, busy: busy, onTap: canControl && canStart ? () => act('start') : null)),
                      const SizedBox(width: 12),
                      Expanded(child: PixButton(label: 'إيقاف', icon: Icons.stop, height: 60, danger: true, gem: 1, onTap: canControl && canStop ? () => act('stop') : null)),
                    ],
                  ),
                  if (canControl) ...[
                    const SizedBox(height: 14),
                    PixButton(label: 'رفع عالم (.mcworld)', icon: Icons.upload_file, height: 56, gem: 3, onTap: (on || working || busy) ? null : uploadWorld),
                    const SizedBox(height: 12),
                    PixButton(label: 'سجل السيرفر', icon: Icons.terminal, height: 52, gem: 1, onTap: showLogs),
                  ],
                  if (admin) ...[
                    const SizedBox(height: 12),
                    PixButton(label: 'ربط بمنصة', icon: Icons.dns, height: 52, gem: 2, onTap: assignNode),
                  ],
                  const SizedBox(height: 12),
                  PixButton(label: 'نسخ بيانات الاتصال', icon: Icons.copy, height: 52, gem: 3, onTap: () => copyText('${server['name']}\n$displayAddress\n$displayPort')),
                  const Padding(
                    padding: EdgeInsets.only(top: 12, bottom: 30),
                    child: Text(
                      'العنوان والمنفذ يظهران بعد أول تشغيل. أول تشغيل قد يستغرق عدة دقائق لأن المنصة تحمّل سيرفر Bedrock. ضع في ماين كرافت العنوان والمنفذ يدوياً إذا لم تعمل وصلة الفتح المباشر.',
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

// ---------- Platforms (nodes) ----------

class NodesPage extends StatefulWidget {
  const NodesPage({super.key});
  @override
  State<NodesPage> createState() => _NodesPageState();
}

class _NodesPageState extends State<NodesPage> {
  List nodes = [];
  bool loading = true;
  String error = '';
  Timer? _t;

  @override
  void initState() {
    super.initState();
    load();
    _t = Timer.periodic(const Duration(seconds: 10), (_) => load(silent: true));
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  void toast(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
  }

  Future<void> load({bool silent = false}) async {
    if (!silent) setState(() => loading = true);
    try {
      final r = await Api.call('/api/nodes');
      nodes = r['nodes'] ?? [];
      error = '';
    } catch (e) {
      error = errText(e);
    }
    if (mounted) setState(() => loading = false);
  }

  Future<void> check(dynamic n) async {
    try {
      final r = await Api.call('/api/nodes/${n['id']}/check', method: 'POST');
      final c = r['check'];
      toast(c['reachable'] == true ? 'المنصة تعمل.' : 'المنصة لا تستجيب: ${c['error']}');
      await load(silent: true);
    } catch (e) {
      toast(errText(e));
    }
  }

  Future<void> remove(dynamic n) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: panel,
        title: const Text('حذف المنصة؟'),
        content: Text('سيُفصل السيرفر المرتبط بـ ${n['name']} عنها. لا يُحذف شيء من المنصة نفسها.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('حذف')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await Api.call('/api/nodes/${n['id']}', method: 'DELETE');
      await load(silent: true);
    } catch (e) {
      toast(errText(e));
    }
  }

  Future<void> addNode() async {
    final name = TextEditingController();
    final url = TextEditingController();
    final token = TextEditingController(text: genToken());
    final port = TextEditingController();
    bool local = false;
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setS) => AlertDialog(
          backgroundColor: panel,
          title: const Text('إضافة منصة'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(controller: name, decoration: const InputDecoration(labelText: 'اسم المنصة (مثل: منصة 2)')),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('هذه المنصة نفسها (الخادم الرئيسي)', style: TextStyle(fontSize: 14)),
                  value: local,
                  onChanged: (v) => setS(() => local = v),
                ),
                if (!local) ...[
                  TextField(controller: url, decoration: const InputDecoration(labelText: 'رابط المنصة https://...')),
                  TextField(controller: token, decoration: const InputDecoration(labelText: 'رمز المنصة AGENT_TOKEN')),
                  TextField(controller: port, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'منفذ المنصة PORT (من Bot-Hosting)')),
                  const SizedBox(height: 8),
                  const Text('على المنصة الجديدة ضع هذه المتغيرات في تبويب البيئة، ثم ارفع ملفات الخادم:', style: TextStyle(fontSize: 12, color: Colors.white70)),
                  TextButton.icon(
                    onPressed: () async {
                      await Clipboard.setData(ClipboardData(text: 'AGENT_TOKEN=${token.text}\nPORT=${port.text}'));
                      toast('تم نسخ المتغيرات');
                    },
                    icon: const Icon(Icons.copy, size: 16),
                    label: const Text('نسخ المتغيرات'),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('إلغاء')),
            FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('إضافة')),
          ],
        ),
      ),
    );
    if (ok != true) return;
    try {
      final r = await Api.call('/api/nodes', method: 'POST', body: {
        'name': name.text,
        'url': local ? 'local' : url.text,
        'token': token.text,
      });
      final c = r['check'];
      toast(c['reachable'] == true ? 'أُضيفت المنصة وهي تعمل.' : 'أُضيفت، لكنها لا تستجيب: ${c['error']}');
      await load(silent: true);
    } catch (e) {
      toast(errText(e));
    }
  }

  Widget _nodeCard(dynamic n) {
    final ok = n['last_ok'] == true;
    final status = n['status'];
    final checks = status is Map && status['checks'] is List ? status['checks'] as List : [];
    final col = ok ? green : const Color(0xFFFF5252);
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(14),
      decoration: glassBox(r: 18, border: col),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text('${n['name']}', style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w900))),
              StatusChip(on: ok, label: ok ? 'متصلة' : 'لا تستجيب'),
            ],
          ),
          const SizedBox(height: 6),
          Text(n['url'] == 'local' ? 'المنصة الرئيسية (محلية)' : '${n['url']}', style: const TextStyle(color: Colors.white60, fontSize: 12)),
          Text(n['server_name'] != null ? 'السيرفر: ${n['server_name']}' : 'لا يوجد سيرفر مرتبط', style: const TextStyle(color: Colors.white70, fontSize: 13)),
          if (!ok && '${n['last_error'] ?? ''}'.isNotEmpty && '${n['last_error']}' != 'null')
            Padding(padding: const EdgeInsets.only(top: 6), child: Text('${n['last_error']}', style: const TextStyle(color: Colors.redAccent, fontSize: 13))),
          if (ok && status is Map)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                'الحالة: ${status['state']}  •  الرام: ${status['rssMB']}/${status['memLimitMB']} MB  •  المساحة الحرة: ${status['diskFreeMB']} MB  •  IP: ${status['publicIp'] ?? '-'}',
                style: const TextStyle(color: Colors.white70, fontSize: 12),
              ),
            ),
          const SizedBox(height: 8),
          for (final c in checks)
            Row(
              children: [
                Icon(c['ok'] == true ? Icons.check_circle : Icons.cancel, size: 16, color: c['ok'] == true ? green : Colors.redAccent),
                const SizedBox(width: 8),
                Expanded(child: Text('${c['label']}', style: const TextStyle(fontSize: 13))),
              ],
            ),
          const SizedBox(height: 10),
          Row(
            children: [
              GlassBtn(icon: Icons.refresh, onTap: () => check(n)),
              const SizedBox(width: 10),
              GlassBtn(icon: Icons.delete_outline, onTap: () => remove(n)),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => MbShell(
        child: Scaffold(
          backgroundColor: Colors.transparent,
          floatingActionButton: SizedBox(
            width: 210,
            child: PixButton(label: 'إضافة منصة', icon: Icons.add, height: 60, gem: 2, onTap: () => addNode()),
          ),
          body: SafeArea(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 110),
              children: [
                Row(
                  children: [
                    GlassBtn(icon: Icons.arrow_forward, onTap: () => Navigator.pop(context)),
                    const SizedBox(width: 12),
                    const Text('المنصات', style: TextStyle(color: green, fontSize: 24, fontWeight: FontWeight.w900)),
                    const Spacer(),
                  ],
                ),
                const SizedBox(height: 8),
                const Text('كل منصة تشغّل سيرفراً واحداً. الخادم يفحصها كل ٣٠ ثانية.', style: TextStyle(color: Colors.white60, fontSize: 12)),
                const SizedBox(height: 14),
                if (error.isNotEmpty) Text(error, style: const TextStyle(color: Colors.redAccent)),
                if (loading) const LinearProgressIndicator(color: green),
                if (nodes.isEmpty && !loading)
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: glassBox(r: 18),
                    child: const Text('لا توجد منصات. أضف المنصة الحالية أولاً بزر «إضافة منصة»، ثم فعّل «هذه المنصة نفسها».', textAlign: TextAlign.center),
                  ),
                for (final n in nodes) _nodeCard(n),
              ],
            ),
          ),
        ),
      );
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
  Timer? _poll;
  Timer? _up;
  final Set<String> busyIds = {};

  int _lastInv = 0;

  void _rf() {
    if (mounted) setState(() {});
  }

  void _notifChanged() {
    final n = Notifs.I.invites.length;
    if (n > _lastInv && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('وصلتك دعوة جديدة إلى سيرفر 🎮')));
    }
    _lastInv = n;
    _rf();
  }

  @override
  void initState() {
    super.initState();
    AtData.I.start();
    Notifs.I.start();
    _lastInv = Notifs.I.invites.length;
    AtData.I.addListener(_rf);
    Notifs.I.addListener(_notifChanged);
    load();
    _poll = Timer.periodic(const Duration(seconds: 8), (_) => load(silent: true));
    _up = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _up?.cancel();
    AtData.I.removeListener(_rf);
    Notifs.I.removeListener(_notifChanged);
    _poll?.cancel();
    super.dispose();
  }

  Future<void> addMenu() async {
    final pick = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: panel,
      builder: (_) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(leading: const Icon(Icons.cloud, color: green), title: const Text('إنشاء سيرفر Aternos'), onTap: () => Navigator.pop(context, 'at')),
          ListTile(leading: const Icon(Icons.add_box, color: green), title: const Text('طلب سيرفر (النظام القديم)'), onTap: () => Navigator.pop(context, 'old')),
        ]),
      ),
    );
    if (pick == 'at') {
      await showAtServerDialog(context);
    } else if (pick == 'old') {
      await createRequest();
    }
  }

  Future<void> control(Map s, String what) async {
    final id = '${s['id']}';
    setState(() => busyIds.add(id));
    try {
      await Api.call('/api/servers/$id/$what', method: 'POST');
      await load(silent: true);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(errText(e))));
    }
    if (mounted) setState(() => busyIds.remove(id));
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

  Future<void> load({bool silent = false}) async {
    if (Api.token == null) {
      if (mounted) setState(() => loading = false);
      return;
    }
    if (!silent) setState(() => loading = true);
    try {
      final s = await Api.call('/api/servers');
      final r = await Api.call('/api/server-requests');
      servers = s['servers'] ?? [];
      requests = r['requests'] ?? [];
      error = '';
    } catch (e) {
      error = errText(e);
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
        setState(() => error = errText(e));
      }
    }
  }

  Future<void> review(dynamic req, String action) async {
    try {
      await Api.call('/api/server-requests/${req['id']}/review', method: 'POST', body: {'action': action});
      await load();
    } catch (e) {
      setState(() => error = errText(e));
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
        setState(() => error = errText(e));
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
        busy: busyIds.contains('${s['id']}'),
        onOpen: () => Navigator.push(context, fadeRoute(ServerDetailsPage(server: s))),
        onDelete: () => deleteServer(s),
        onStart: () => control(s, 'start'),
        onStop: () => control(s, 'stop'),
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

  Widget _bell() {
    final n = Notifs.I.count;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        GlassBtn(icon: Icons.notifications, onTap: () => Navigator.push(context, fadeRoute(const NotificationsPage()))),
        if (n > 0)
          Positioned(
            top: -4,
            right: -4,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(color: Colors.redAccent, borderRadius: BorderRadius.circular(10), border: Border.all(color: Colors.white, width: 1.5)),
              child: Text('$n', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w900)),
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final admin = Api.user?['role'] == 'admin';
    final legacy = Api.token != null;
    final at = AtData.I.list;
    return MbShell(
      child: Stack(
        children: [
          Scaffold(
            backgroundColor: Colors.transparent,
            floatingActionButton: Fb.isAdmin
                ? SizedBox(width: 200, child: PixButton(label: 'إضافة سيرفر', icon: Icons.add, height: 60, gem: 1, onTap: addMenu))
                : (legacy ? SizedBox(width: 200, child: PixButton(label: 'طلب سيرفر', icon: Icons.add, height: 60, gem: 1, onTap: () => createRequest())) : null),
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
                          child: Image.asset('assets/images/app_icon.jpg', width: 42, height: 42, errorBuilder: (a, b, c) => const Icon(Icons.grass, color: green, size: 36)),
                        ),
                        const SizedBox(width: 10),
                        const Text(
                          'SERVERS MB',
                          style: TextStyle(color: green, fontWeight: FontWeight.w900, fontSize: 22, shadows: [Shadow(color: Color(0x888BFF35), blurRadius: 12)]),
                        ),
                        const Spacer(),
                        GlassBtn(icon: Sfx.musicMuted ? Icons.music_off : Icons.music_note, onTap: toggleMusic),
                        const SizedBox(width: 8),
                        GlassBtn(icon: Icons.refresh, onTap: () => load()),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        _bell(),
                        const SizedBox(width: 8),
                        GlassBtn(icon: Icons.group, onTap: () => Navigator.push(context, fadeRoute(const FriendsPage()))),
                        const SizedBox(width: 8),
                        GlassBtn(icon: Icons.account_circle, onTap: () => Navigator.push(context, fadeRoute(ProfilePage(music: widget.music)))),
                        if (admin) ...[
                          const SizedBox(width: 8),
                          GlassBtn(icon: Icons.dns, onTap: () => Navigator.push(context, fadeRoute(const NodesPage()))),
                        ],
                        if (Fb.isAdmin) ...[
                          const SizedBox(width: 8),
                          GlassBtn(icon: Icons.hub, onTap: () => Navigator.push(context, fadeRoute(const AternosWebPage()))),
                        ],
                        const Spacer(),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: glassBox(r: 20),
                      child: Row(
                        children: [
                          Avatar(Fb.uid, size: 52),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('أهلاً ${Fb.name.isNotEmpty ? Fb.name : (Api.user?['name'] ?? '')}', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
                                const SizedBox(height: 4),
                                Text('الصلاحية: ${(Fb.isAdmin || admin) ? 'مطوّر' : 'عضو'}  •  ID: ${Fb.handle}', style: const TextStyle(color: green, fontSize: 13)),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (error.isNotEmpty) Padding(padding: const EdgeInsets.all(8), child: Text(error, style: const TextStyle(color: Colors.redAccent))),
                    if (loading) const Padding(padding: EdgeInsets.only(top: 10), child: LinearProgressIndicator(color: green)),
                    const SizedBox(height: 18),
                    const Text('سيرفرات Aternos', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
                    const SizedBox(height: 10),
                    if (at.isEmpty)
                      Container(
                        padding: const EdgeInsets.all(22),
                        decoration: glassBox(r: 18),
                        child: Text(AtData.I.loaded ? (Fb.isAdmin ? 'لا توجد سيرفرات. أضف أول سيرفر من زر «إضافة سيرفر».' : 'لا توجد سيرفرات بعد.') : 'جارٍ التحميل...', textAlign: TextAlign.center),
                      ),
                    for (final e in at) AtServerCard(key: ValueKey(e.key), sid: e.key, s: e.value),
                    if (legacy) ...[
                      const SizedBox(height: 8),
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
                        'السيرفر يعمل على منصة مرتبطة به. أول تشغيل قد يأخذ عدة دقائق للتحميل.',
                        style: TextStyle(color: Colors.white54, fontSize: 12),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
