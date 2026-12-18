import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'fb.dart';

const _green = Color(0xFF8BFF35);

/// يختار صورة من الاستوديو ويقصّها ويصغّرها إلى w×h ثم يرجعها base64 (PNG).
Future<String?> pickImageB64({int w = 192, int h = 192}) async {
  final r = await FilePicker.platform.pickFiles(type: FileType.image, withData: true);
  if (r == null || r.files.isEmpty) return null;
  final bytes = r.files.single.bytes;
  if (bytes == null) return null;
  final codec = await ui.instantiateImageCodec(bytes, targetWidth: w * 2);
  final frame = await codec.getNextFrame();
  final src = frame.image;
  final sw = src.width.toDouble();
  final sh = src.height.toDouble();
  final ratio = w / h;
  double cw, ch;
  if (sw / sh > ratio) {
    ch = sh;
    cw = sh * ratio;
  } else {
    cw = sw;
    ch = sw / ratio;
  }
  final srcRect = ui.Rect.fromLTWH((sw - cw) / 2, (sh - ch) / 2, cw, ch);
  final rec = ui.PictureRecorder();
  final canvas = ui.Canvas(rec);
  canvas.drawImageRect(src, srcRect, ui.Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()), ui.Paint()..filterQuality = ui.FilterQuality.medium);
  final out = await rec.endRecording().toImage(w, h);
  final bd = await out.toByteData(format: ui.ImageByteFormat.png);
  if (bd == null) return null;
  return base64Encode(bd.buffer.asUint8List());
}

/// كاش بسيط للصور المخزنة في قاعدة البيانات.
class ImgCache {
  static final Map<String, Uint8List?> _m = {};
  static final Map<String, Future<Uint8List?>> _f = {};

  static Uint8List? peek(String path) => _m[path];

  static Future<Uint8List?> load(String path) {
    if (_m.containsKey(path)) return Future.value(_m[path]);
    return _f[path] ??= () async {
      try {
        final v = await Fb.get(path);
        _m[path] = v is String && v.isNotEmpty ? base64Decode(v) : null;
      } catch (_) {
        _f.remove(path);
        return null;
      }
      return _m[path];
    }();
  }

  static void set(String path, String b64) {
    _m[path] = base64Decode(b64);
    _f.remove(path);
  }

  static void invalidate(String path) {
    _m.remove(path);
    _f.remove(path);
  }
}

class FbImage extends StatefulWidget {
  final String path;
  final BoxFit fit;
  final Widget fallback;
  const FbImage({super.key, required this.path, required this.fallback, this.fit = BoxFit.cover});
  @override
  State<FbImage> createState() => _FbImageState();
}

class _FbImageState extends State<FbImage> {
  Uint8List? bytes;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant FbImage old) {
    super.didUpdateWidget(old);
    if (old.path != widget.path) _load();
  }

  Future<void> _load() async {
    final cached = ImgCache.peek(widget.path);
    if (cached != null) {
      bytes = cached;
      return;
    }
    final b = await ImgCache.load(widget.path);
    if (mounted) setState(() => bytes = b);
  }

  @override
  Widget build(BuildContext context) {
    final b = bytes ?? ImgCache.peek(widget.path);
    if (b == null) return widget.fallback;
    return Image.memory(b, fit: widget.fit, gaplessPlayback: true, width: double.infinity, height: double.infinity);
  }
}

class Avatar extends StatelessWidget {
  final String uid;
  final double size;
  final bool ring;
  final Color ringColor;
  const Avatar(this.uid, {super.key, this.size = 40, this.ring = true, this.ringColor = _green});

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: ring ? Border.all(color: ringColor, width: size > 50 ? 3 : 2) : null,
          color: const Color(0xFF141923),
        ),
        child: ClipOval(
          child: FbImage(
            path: 'avatars/$uid',
            fallback: Icon(Icons.person, color: Colors.white54, size: size * 0.6),
          ),
        ),
      );
}

String ago(int ts) {
  if (ts <= 0) return '';
  final s = ((Fb.nowMs() - ts) / 1000).round();
  if (s < 5) return 'الآن';
  if (s < 60) return 'منذ $s ثانية';
  final m = s ~/ 60;
  if (m < 60) return m == 1 ? 'منذ دقيقة' : 'منذ $m دقيقة';
  final h = m ~/ 60;
  if (h < 24) return h == 1 ? 'منذ ساعة' : 'منذ $h ساعة';
  final d = h ~/ 24;
  return d == 1 ? 'منذ يوم' : 'منذ $d يوم';
}
