import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:audioplayers/audioplayers.dart';
import 'package:record/record.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/foundation.dart';
import '../fb/fb.dart';

const int _rate = 16000;
const int _flushBytes = 16000; // ~0.5 ثانية
const int _maxBytes = 48000;

Uint8List _wav(Uint8List pcm) {
  final len = pcm.length;
  final h = ByteData(44);
  void s(int o, String t) {
    for (var i = 0; i < t.length; i++) {
      h.setUint8(o + i, t.codeUnitAt(i));
    }
  }

  s(0, 'RIFF');
  h.setUint32(4, 36 + len, Endian.little);
  s(8, 'WAVE');
  s(12, 'fmt ');
  h.setUint32(16, 16, Endian.little);
  h.setUint16(20, 1, Endian.little);
  h.setUint16(22, 1, Endian.little);
  h.setUint32(24, _rate, Endian.little);
  h.setUint32(28, _rate * 2, Endian.little);
  h.setUint16(32, 2, Endian.little);
  h.setUint16(34, 16, Endian.little);
  s(36, 'data');
  h.setUint32(40, len, Endian.little);
  final out = Uint8List(44 + len);
  out.setRange(0, 44, h.buffer.asUint8List());
  out.setRange(44, 44 + len, pcm);
  return out;
}

class _Spk {
  final AudioPlayer p = AudioPlayer();
  final List<Uint8List> q = [];
  bool busy = false;
  bool ready = false;
}

/// صوت «اضغط للتحدث» عبر Firebase: كل متحدث يكتب آخر مقطع صوتي له في عقدة واحدة
/// (voice/<room>/<uid>) فلا يتراكم شيء في قاعدة البيانات.
class VoiceEngine extends ChangeNotifier {
  final String room;
  final FbListen muted;
  VoiceEngine(this.room, this.muted);

  FbListen? _l;
  final AudioRecorder _rec = AudioRecorder();
  StreamSubscription<Uint8List>? _sub;
  final Map<String, int> _seen = {};
  final Map<String, _Spk> _spk = {};
  final Map<String, int> lastHeard = {};
  final Map<String, String> names = {};
  final Map<String, double> vol = {};
  final Set<String> localMuted = {};
  Timer? _tick;
  BytesBuilder _buf = BytesBuilder();
  bool _sending = false;
  bool _want = false;
  bool _disposed = false;
  bool _first = true;
  int _seq = 0;
  Set<String> _lastSpeaking = {};

  bool talking = false;
  bool dnd = false; // عدم الإزعاج: لا أسمع أحداً
  String? error;

  bool get iAmMuted => asMap(muted.value)[Fb.uid] == true;

  Set<String> get speaking {
    final now = DateTime.now().millisecondsSinceEpoch;
    final s = <String>{};
    lastHeard.forEach((u, t) {
      if (now - t < 1400) s.add(u);
    });
    if (talking) s.add(Fb.uid);
    return s;
  }

  Future<void> start() async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.reload();
      final raw = p.getString('voice_local');
      if (raw != null) {
        final m = asMap(jsonDecode(raw));
        asMap(m['vol']).forEach((k, v) => vol[k] = (v as num).toDouble());
        for (final u in (m['mute'] as List? ?? [])) {
          localMuted.add('$u');
        }
        dnd = m['dnd'] == true;
      }
    } catch (_) {}
    _l = FbListen('voice/$room');
    _l!.addListener(_onData);
    _tick = Timer.periodic(const Duration(milliseconds: 400), (_) {
      final now = speaking;
      if (!setEquals(now, _lastSpeaking)) {
        _lastSpeaking = now;
        _ping();
      }
    });
  }

  void _ping() {
    if (!_disposed) notifyListeners();
  }

  Future<void> _saveLocal() async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString('voice_local', jsonEncode({'vol': vol, 'mute': localMuted.toList(), 'dnd': dnd}));
    } catch (_) {}
  }

  void setVolume(String uid, double v) {
    vol[uid] = v;
    _spk[uid]?.p.setVolume(v);
    _saveLocal();
    _ping();
  }

  void toggleLocalMute(String uid) {
    if (!localMuted.remove(uid)) localMuted.add(uid);
    _saveLocal();
    _ping();
  }

  void setDnd(bool v) {
    dnd = v;
    _saveLocal();
    _ping();
  }

  // ---------- استقبال ----------
  void _onData() {
    final l = _l;
    if (l == null || !l.loaded) return;
    final m = l.map;
    for (final e in m.entries) {
      final uid = e.key;
      if (uid == Fb.uid) continue;
      final v = asMap(e.value);
      final seq = asInt(v['seq'], -1);
      names[uid] = '${v['name'] ?? ''}';
      if (_first) {
        _seen[uid] = seq;
        continue;
      }
      if (_seen[uid] == seq) continue;
      _seen[uid] = seq;
      final d = '${v['d'] ?? ''}';
      if (d.isEmpty) {
        lastHeard.remove(uid);
        continue;
      }
      lastHeard[uid] = DateTime.now().millisecondsSinceEpoch;
      if (dnd || localMuted.contains(uid)) continue;
      try {
        _enqueue(uid, base64Decode(d));
      } catch (_) {}
    }
    _first = false;
    _ping();
  }

  Future<void> _enqueue(String uid, Uint8List wav) async {
    final s = _spk.putIfAbsent(uid, () => _Spk());
    if (!s.ready) {
      s.ready = true;
      try {
        await s.p.setReleaseMode(ReleaseMode.stop);
        // لا نطلب تركيز الصوت حتى لا تتوقف أصوات ماين كرافت.
        await s.p.setAudioContext(AudioContext(
          android: AudioContextAndroid(
            audioFocus: AndroidAudioFocus.none,
            contentType: AndroidContentType.speech,
            usageType: AndroidUsageType.media,
          ),
        ));
      } catch (_) {}
    }
    s.q.add(wav);
    while (s.q.length > 6) {
      s.q.removeAt(0); // تقليل التأخير إذا تراكمت المقاطع
    }
    _pump(uid);
  }

  Future<void> _pump(String uid) async {
    final s = _spk[uid];
    if (s == null || s.busy) return;
    s.busy = true;
    try {
      while (s.q.isNotEmpty && !_disposed) {
        final b = s.q.removeAt(0);
        final done = Completer<void>();
        final sub = s.p.onPlayerComplete.listen((_) {
          if (!done.isCompleted) done.complete();
        });
        await s.p.setVolume(vol[uid] ?? 1.0);
        await s.p.play(BytesSource(b));
        await done.future.timeout(const Duration(seconds: 3), onTimeout: () {});
        await sub.cancel();
      }
    } catch (_) {}
    s.busy = false;
  }

  // ---------- إرسال ----------
  Future<bool> ensureMic() async {
    try {
      return await _rec.hasPermission();
    } catch (_) {
      return false;
    }
  }

  Future<void> startTalk() async {
    if (talking || _want) return;
    error = null;
    if (iAmMuted) {
      error = 'المطوّر منعك من التكلم';
      _ping();
      return;
    }
    _want = true;
    if (!await ensureMic()) {
      _want = false;
      error = 'اسمح للتطبيق باستخدام المايك';
      _ping();
      return;
    }
    try {
      _buf = BytesBuilder();
      _seq = DateTime.now().millisecondsSinceEpoch;
      final stream = await _rec.startStream(const RecordConfig(encoder: AudioEncoder.pcm16bits, sampleRate: _rate, numChannels: 1));
      if (!_want) {
        await _rec.stop();
        return;
      }
      talking = true;
      _ping();
      _sub = stream.listen((data) {
        _buf.add(data);
        if (_buf.length >= _flushBytes && !_sending) _flush();
      });
    } catch (e) {
      _want = false;
      talking = false;
      error = 'تعذّر تشغيل المايك';
      _ping();
    }
  }

  Future<void> _flush({bool last = false}) async {
    if (_sending) return;
    var bytes = _buf.takeBytes();
    if (bytes.isEmpty && !last) return;
    if (bytes.length > _maxBytes) {
      bytes = Uint8List.sublistView(bytes, bytes.length - _maxBytes);
    }
    _sending = true;
    try {
      await Fb.put('voice/$room/${Fb.uid}', {
        'seq': ++_seq,
        'd': bytes.isEmpty ? '' : base64Encode(_wav(bytes)),
        'name': Fb.name,
        'ts': {'.sv': 'timestamp'},
      });
    } catch (e) {
      error = '$e';
      _ping();
    }
    _sending = false;
    if (talking && _buf.length >= _flushBytes) _flush();
  }

  Future<void> stopTalk() async {
    _want = false;
    if (!talking) return;
    talking = false;
    _ping();
    try {
      await _sub?.cancel();
      _sub = null;
      await _rec.stop();
    } catch (_) {}
    while (_sending) {
      await Future.delayed(const Duration(milliseconds: 40));
    }
    await _flush(last: true);
    // إشارة نهاية الكلام
    while (_sending) {
      await Future.delayed(const Duration(milliseconds: 40));
    }
    try {
      await Fb.put('voice/$room/${Fb.uid}', {'seq': ++_seq, 'd': '', 'name': Fb.name, 'ts': {'.sv': 'timestamp'}});
    } catch (_) {}
  }

  @override
  void dispose() {
    _disposed = true;
    _tick?.cancel();
    _l?.removeListener(_onData);
    _l?.dispose();
    _sub?.cancel();
    () async {
      try {
        await _rec.stop();
        await _rec.dispose();
      } catch (_) {}
    }();
    for (final s in _spk.values) {
      s.p.dispose();
    }
    super.dispose();
  }
}
