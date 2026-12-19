import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_overlay_window/flutter_overlay_window.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../fb/fb.dart';
import '../fb/media.dart';
import 'chat.dart';

const _green = Color(0xFF8BFF35);

/// أدوات تشغيل اللوحة العائمة من التطبيق الرئيسي.
class GameOverlay {
  static Future<bool> hasPermission() async {
    try {
      return await FlutterOverlayWindow.isPermissionGranted();
    } catch (_) {
      return false;
    }
  }

  static Future<bool> askPermission() async {
    try {
      final r = await FlutterOverlayWindow.requestPermission();
      return r == true || await hasPermission();
    } catch (_) {
      return false;
    }
  }

  static Future<bool> open({required String room, required String roomName}) async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString(
        'ov_session',
        jsonEncode({'rt': Fb.refreshToken, 'uid': Fb.uid, 'name': Fb.name, 'admin': Fb.isAdmin, 'room': room, 'roomName': roomName}),
      );
      if (await FlutterOverlayWindow.isActive()) await FlutterOverlayWindow.closeOverlay();
      await FlutterOverlayWindow.showOverlay(
        height: 84,
        width: 84,
        alignment: OverlayAlignment.centerRight,
        flag: OverlayFlag.focusPointer,
        overlayTitle: 'SERVERS MB',
        overlayContent: 'الدردشة نشطة: $roomName',
        enableDrag: true,
        positionGravity: PositionGravity.auto,
      );
      return true;
    } catch (_) {
      return false;
    }
  }

  static Future<void> close() async {
    try {
      if (await FlutterOverlayWindow.isActive()) await FlutterOverlayWindow.closeOverlay();
    } catch (_) {}
  }
}

/// تطبيق اللوحة العائمة (يعمل في محرك Flutter منفصل فوق اللعبة).
class OverlayApp extends StatelessWidget {
  const OverlayApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ThemeData.dark().copyWith(
          scaffoldBackgroundColor: Colors.transparent,
          textTheme: ThemeData.dark().textTheme.apply(fontFamily: 'GFFArabic'),
          useMaterial3: true,
        ),
        builder: (context, child) => Directionality(textDirection: TextDirection.rtl, child: child ?? const SizedBox()),
        home: const _OverlayRoot(),
      );
}

class _OverlayRoot extends StatefulWidget {
  const _OverlayRoot();
  @override
  State<_OverlayRoot> createState() => _OverlayRootState();
}

class _OverlayRootState extends State<_OverlayRoot> {
  ChatController? cc;
  bool open = false;
  String error = '';
  String roomName = '';

  @override
  void initState() {
    super.initState();
    _boot();
  }

  Future<void> _boot() async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.reload();
      final raw = p.getString('ov_session');
      if (raw == null) throw const FbError('لا توجد جلسة');
      final m = asMap(jsonDecode(raw));
      await Fb.adopt(rt: '${m['rt']}', id: '${m['uid']}', displayName: '${m['name']}', admin: m['admin'] == true);
      roomName = '${m['roomName']}';
      final room = '${m['room']}';
      await PresenceBeat.join(room);
      final c = ChatController(room, roomName);
      c.addListener(() {
        if (mounted) setState(() {});
      });
      if (mounted) setState(() => cc = c);
    } catch (e) {
      if (mounted) setState(() => error = '$e');
    }
  }

  Future<void> _openPanel() async {
    setState(() => open = true);
    cc?.markRead();
    try {
      await FlutterOverlayWindow.resizeOverlay(340, 500, false);
    } catch (_) {}
  }

  Future<void> _minimize() async {
    setState(() => open = false);
    try {
      await FlutterOverlayWindow.resizeOverlay(84, 84, true);
    } catch (_) {}
  }

  Future<void> _quit() async {
    await PresenceBeat.leave();
    cc?.dispose();
    cc = null;
    try {
      await FlutterOverlayWindow.closeOverlay();
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final c = cc;
    if (c == null && error.isNotEmpty && open) {
      return Material(
        color: Colors.transparent,
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: const Color(0xEE080B10), borderRadius: BorderRadius.circular(16), border: Border.all(color: Colors.redAccent, width: 2)),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Text('تعذّر تشغيل الدردشة', style: TextStyle(color: Colors.redAccent, fontWeight: FontWeight.w900)),
            const SizedBox(height: 8),
            Text(error, textAlign: TextAlign.center, style: const TextStyle(fontSize: 12, color: Colors.white70)),
            const SizedBox(height: 10),
            FilledButton(onPressed: _quit, child: const Text('إغلاق')),
          ]),
        ),
      );
    }
    if (c == null) {
      return Material(
        color: Colors.transparent,
        child: Center(
          child: GestureDetector(
            onTap: error.isEmpty ? null : _openPanel,
            child: Container(
              width: 60,
              height: 60,
              decoration: BoxDecoration(shape: BoxShape.circle, color: const Color(0xCC080B10), border: Border.all(color: error.isEmpty ? _green : Colors.redAccent, width: 2)),
              child: error.isEmpty ? const Padding(padding: EdgeInsets.all(18), child: CircularProgressIndicator(strokeWidth: 3, color: _green)) : const Icon(Icons.close, color: Colors.redAccent),
            ),
          ),
        ),
      );
    }
    return Material(color: Colors.transparent, child: open ? _panel(c) : _bubble(c));
  }

  Widget _bubble(ChatController c) {
    final spk = c.voice.speaking.where((u) => u != Fb.uid).toList();
    final speaker = spk.isEmpty ? null : spk.first;
    return Center(
      child: GestureDetector(
        onTap: _openPanel,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Container(
              width: 62,
              height: 62,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: const Color(0xDD080B10),
                border: Border.all(color: _green, width: 3),
                boxShadow: [BoxShadow(color: speaker != null ? const Color(0xFF8BFF35) : const Color(0x778BFF35), blurRadius: speaker != null ? 22 : 12)],
              ),
              child: ClipOval(
                child: speaker != null
                    ? FbImage(path: 'avatars/$speaker', fallback: const Icon(Icons.person, color: Colors.white54, size: 34))
                    : Image.asset('assets/images/app_icon.jpg', fit: BoxFit.cover, errorBuilder: (a, b, c) => const Icon(Icons.chat, color: _green)),
              ),
            ),
            if (speaker != null) const Positioned(bottom: -2, right: -2, child: CircleAvatar(radius: 11, backgroundColor: _green, child: Icon(Icons.mic, size: 15, color: Colors.black))),
            if (c.unread)
              Positioned(
                top: 0,
                left: 0,
                child: Container(width: 16, height: 16, decoration: BoxDecoration(color: Colors.redAccent, shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 2))),
              ),
          ],
        ),
      ),
    );
  }

  Widget _panel(ChatController c) => Column(
        children: [
          Container(
            height: 34,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            decoration: BoxDecoration(color: const Color(0xCC080B10), borderRadius: BorderRadius.circular(12), border: Border.all(color: _green)),
            child: Row(
              children: [
                Expanded(child: Text(roomName, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: _green, fontWeight: FontWeight.w900, fontSize: 13))),
                InkWell(onTap: _minimize, child: const Padding(padding: EdgeInsets.all(4), child: Icon(Icons.remove, size: 20, color: Colors.white))),
                InkWell(onTap: _quit, child: const Padding(padding: EdgeInsets.all(4), child: Icon(Icons.close, size: 20, color: Colors.redAccent))),
              ],
            ),
          ),
          const SizedBox(height: 4),
          Expanded(child: ChatPanel(cc: c, compact: true, bgAlpha: 0.7)),
        ],
      );
}
