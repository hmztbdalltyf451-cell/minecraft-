import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

/// إعدادات Firebase. المفتاح عام بطبيعته (Web API key) ويُؤخذ من:
/// 1) --dart-define=FIREBASE_API_KEY=...  (من GitHub Secret)
/// 2) أو غيّر القيمة الافتراضية هنا مباشرة.
class FbConfig {
  static const apiKey = String.fromEnvironment('FIREBASE_API_KEY', defaultValue: 'PUT_YOUR_WEB_API_KEY_HERE');
  static const dbUrl = String.fromEnvironment('FIREBASE_DB_URL', defaultValue: 'https://slaw-3a991-default-rtdb.europe-west1.firebasedatabase.app');
  static bool get ready => !apiKey.startsWith('PUT_');
}

class FbError implements Exception {
  final String message;
  const FbError(this.message);
  @override
  String toString() => message;
}

Map<String, dynamic> asMap(dynamic v) {
  if (v is Map) return v.map((k, val) => MapEntry('$k', val));
  return <String, dynamic>{};
}

/// أرقام التوقيت من Firebase قد تأتي int أو double.
int asInt(dynamic v, [int d = 0]) => v is num ? v.toInt() : d;

class Fb {
  static String uid = '';
  static String email = '';
  static String _id = '';
  static String _refresh = '';
  static DateTime _exp = DateTime.fromMillisecondsSinceEpoch(0);
  static Map<String, dynamic> profile = {};
  static bool isAdmin = false;
  static int skewMs = 0;
  static final http.Client _http = http.Client();
  static Future<void>? _refreshing;

  static bool get signedIn => uid.isNotEmpty && _refresh.isNotEmpty;
  static String get name => '${profile['name'] ?? ''}';
  static String get handle => '${profile['handle'] ?? ''}';
  static String get refreshToken => _refresh;
  static int nowMs() => DateTime.now().millisecondsSinceEpoch + skewMs;

  // ---------- network helper ----------
  static Future<T> _net<T>(Future<T> Function() f) async {
    try {
      return await f().timeout(const Duration(seconds: 25));
    } on FbError {
      rethrow;
    } on TimeoutException {
      throw const FbError('انتهت مهلة الاتصال');
    } catch (_) {
      throw const FbError('تعذّر الاتصال بالإنترنت');
    }
  }

  // ---------- auth ----------
  static String _authMsg(String code) {
    final c = code.toUpperCase();
    if (c.contains('EMAIL_EXISTS')) return 'هذا البريد مسجّل مسبقاً';
    if (c.contains('INVALID_LOGIN_CREDENTIALS') || c.contains('INVALID_PASSWORD') || c.contains('EMAIL_NOT_FOUND')) {
      return 'البريد أو كلمة المرور غير صحيحة';
    }
    if (c.contains('WEAK_PASSWORD')) return 'كلمة المرور ضعيفة (6 أحرف على الأقل)';
    if (c.contains('INVALID_EMAIL')) return 'صيغة البريد غير صحيحة';
    if (c.contains('TOO_MANY_ATTEMPTS')) return 'محاولات كثيرة. انتظر قليلاً ثم أعد المحاولة';
    if (c.contains('OPERATION_NOT_ALLOWED')) return 'فعّل «البريد وكلمة المرور» من Firebase ← Authentication';
    if (c.contains('USER_DISABLED')) return 'هذا الحساب معطّل';
    if (c.contains('API_KEY')) return 'مفتاح Firebase غير صحيح';
    return c.isEmpty ? 'حدث خطأ' : 'خطأ: $code';
  }

  static Future<Map<String, dynamic>> _identity(String op, Map<String, dynamic> body) async {
    if (!FbConfig.ready) {
      throw const FbError('مفتاح Firebase غير مضبوط. ضع FIREBASE_API_KEY (انظر README).');
    }
    final r = await _net(() => _http.post(
          Uri.parse('https://identitytoolkit.googleapis.com/v1/accounts:$op?key=${FbConfig.apiKey}'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode(body),
        ));
    Map<String, dynamic> data = {};
    try {
      data = r.body.isEmpty ? {} : asMap(jsonDecode(r.body));
    } catch (_) {}
    if (r.statusCode >= 400) {
      final err = data['error'];
      throw FbError(_authMsg(err is Map ? '${err['message'] ?? ''}' : ''));
    }
    return data;
  }

  static void _applyTokens(Map<String, dynamic> d) {
    _id = '${d['idToken']}';
    _refresh = '${d['refreshToken']}';
    if (d['localId'] != null) uid = '${d['localId']}';
    final secs = int.tryParse('${d['expiresIn'] ?? '3600'}') ?? 3600;
    _exp = DateTime.now().add(Duration(seconds: secs - 90));
  }

  /// يعيد idToken صالحاً (يجدده عند الحاجة).
  static Future<String> token() async {
    if (_id.isNotEmpty && DateTime.now().isBefore(_exp)) return _id;
    if (_refresh.isEmpty) throw const FbError('انتهت الجلسة. سجّل الدخول من جديد');
    _refreshing ??= _doRefresh().whenComplete(() => _refreshing = null);
    await _refreshing;
    return _id;
  }

  static void forceRefresh() => _exp = DateTime.fromMillisecondsSinceEpoch(0);

  static Future<void> _doRefresh() async {
    final r = await _net(() => _http.post(
          Uri.parse('https://securetoken.googleapis.com/v1/token?key=${FbConfig.apiKey}'),
          headers: {'Content-Type': 'application/x-www-form-urlencoded'},
          body: {'grant_type': 'refresh_token', 'refresh_token': _refresh},
        ));
    final data = r.body.isEmpty ? <String, dynamic>{} : asMap(jsonDecode(r.body));
    if (r.statusCode >= 400) {
      final err = data['error'];
      final m = err is Map ? '${err['message']}' : '';
      if (m.contains('TOKEN_EXPIRED') || m.contains('INVALID_REFRESH_TOKEN') || m.contains('USER_NOT_FOUND') || m.contains('USER_DISABLED')) {
        _refresh = '';
        _id = '';
        throw const FbError('انتهت الجلسة. سجّل الدخول من جديد');
      }
      throw FbError(_authMsg(m));
    }
    _id = '${data['id_token']}';
    _refresh = '${data['refresh_token']}';
    uid = '${data['user_id']}';
    final secs = int.tryParse('${data['expires_in'] ?? '3600'}') ?? 3600;
    _exp = DateTime.now().add(Duration(seconds: secs - 90));
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString('fb_rt', _refresh);
    } catch (_) {}
  }

  static Future<void> _persist() async {
    final p = await SharedPreferences.getInstance();
    await p.setString('fb_rt', _refresh);
    await p.setString('fb_email', email);
  }

  static Future<void> signIn(String mail, String password) async {
    final d = await _identity('signInWithPassword', {'email': mail.trim(), 'password': password, 'returnSecureToken': true});
    _applyTokens(d);
    email = mail.trim();
    await _persist();
    await loadProfile(nameFallback: email.split('@').first);
  }

  static Future<void> signUp(String displayName, String mail, String password) async {
    final d = await _identity('signUp', {'email': mail.trim(), 'password': password, 'returnSecureToken': true});
    _applyTokens(d);
    email = mail.trim();
    await _persist();
    await loadProfile(nameFallback: displayName.trim());
  }

  static Future<void> resetPassword(String mail) async {
    await _identity('sendOobCode', {'requestType': 'PASSWORD_RESET', 'email': mail.trim()});
  }

  /// يستعيد الجلسة المحفوظة. true = نجح.
  static Future<bool> restore() async {
    try {
      final p = await SharedPreferences.getInstance();
      final rt = p.getString('fb_rt') ?? '';
      if (rt.isEmpty) return false;
      _refresh = rt;
      email = p.getString('fb_email') ?? '';
      forceRefresh();
      await token();
      await loadProfile(nameFallback: email.split('@').first);
      return true;
    } catch (_) {
      return false;
    }
  }

  /// للـ overlay: جلسة جاهزة من التطبيق الرئيسي.
  static Future<void> adopt({required String rt, required String id, required String displayName, required bool admin}) async {
    _refresh = rt;
    uid = id;
    profile = {'name': displayName};
    isAdmin = admin;
    forceRefresh();
    await token();
    await syncClock();
  }

  static Future<void> signOut() async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.remove('fb_rt');
      await p.remove('fb_email');
    } catch (_) {}
    uid = '';
    _id = '';
    _refresh = '';
    email = '';
    profile = {};
    isAdmin = false;
  }

  // ---------- profile ----------
  static Future<void> loadProfile({required String nameFallback}) async {
    var p = await get('users/$uid');
    if (p is! Map || p['handle'] == null) {
      final nm = (p is Map && p['name'] != null) ? '${p['name']}' : (nameFallback.isEmpty ? 'لاعب' : nameFallback);
      final h = await _allocHandle();
      await patch('users/$uid', {'name': nm, 'handle': h, 'created': {'.sv': 'timestamp'}});
      p = {'name': nm, 'handle': h};
    }
    profile = asMap(p);
    try {
      isAdmin = (await get('admins/$uid')) == true;
    } catch (_) {
      isAdmin = false;
    }
    await syncClock();
  }

  static Future<void> syncClock() async {
    try {
      final r = await patch('users/$uid', {'seen': {'.sv': 'timestamp'}});
      final seen = asInt(asMap(r)['seen']);
      if (seen > 0) skewMs = seen - DateTime.now().millisecondsSinceEpoch;
    } catch (_) {}
  }

  static Future<String> _allocHandle() async {
    final rnd = math.Random.secure();
    for (var i = 0; i < 25; i++) {
      final h = (10000000 + rnd.nextInt(89999999)).toString(); // 8 أرقام
      final ok = await putIfAbsent('userIds/$h', uid);
      if (ok) return h;
    }
    throw const FbError('تعذّر إنشاء رقم ID. حاول مرة أخرى');
  }

  static Future<void> updateName(String n) async {
    await patch('users/$uid', {'name': n});
    profile['name'] = n;
  }

  // ---------- database (REST) ----------
  static Future<Uri> _uri(String path, [Map<String, String>? q]) async {
    final t = await token();
    return Uri.parse('${FbConfig.dbUrl}/$path.json').replace(queryParameters: {...?q, 'auth': t});
  }

  static dynamic _decode(http.Response r) {
    if (r.statusCode >= 400) {
      var m = 'HTTP ${r.statusCode}';
      try {
        final j = jsonDecode(r.body);
        if (j is Map && j['error'] != null) m = '${j['error']}';
      } catch (_) {}
      if (m.contains('Permission denied')) throw const FbError('ليست لديك صلاحية لهذا الإجراء');
      if (r.statusCode == 404 || m.contains('configured correctly')) {
        throw const FbError('رابط قاعدة البيانات غير صحيح. راجع FIREBASE_DB_URL');
      }
      throw FbError(m);
    }
    if (r.body.isEmpty || r.body == 'null') return null;
    return jsonDecode(r.body);
  }

  static Future<dynamic> get(String path, {Map<String, String>? query}) async {
    return _decode(await _net(() async => _http.get(await _uri(path, query))));
  }

  static Future<dynamic> put(String path, dynamic value) async {
    return _decode(await _net(() async => _http.put(await _uri(path), body: jsonEncode(value))));
  }

  static Future<dynamic> patch(String path, Map<String, dynamic> value) async {
    return _decode(await _net(() async => _http.patch(await _uri(path), body: jsonEncode(value))));
  }

  static Future<String> push(String path, dynamic value) async {
    final r = await _net(() async => _http.post(await _uri(path), body: jsonEncode(value)));
    return '${asMap(_decode(r))['name']}';
  }

  static Future<void> delete(String path) async {
    _decode(await _net(() async => _http.delete(await _uri(path))));
  }

  /// يكتب فقط إن لم تكن القيمة موجودة (ETag). false = موجودة مسبقاً.
  static Future<bool> putIfAbsent(String path, dynamic value) async {
    final r = await _net(() async => _http.put(await _uri(path), headers: {'if-match': 'null_etag'}, body: jsonEncode(value)));
    if (r.statusCode == 412) return false;
    _decode(r);
    return true;
  }
}

/// بث حيّ لعقدة من قاعدة البيانات (Server-Sent Events) مع إعادة اتصال تلقائية.
class FbListen extends ChangeNotifier {
  final String path;
  final Map<String, String>? query;
  dynamic _val;
  bool loaded = false;
  bool _closed = false;
  bool _pending = false;
  http.Client? _c;
  DateTime _lastRx = DateTime.now();

  FbListen(this.path, {this.query}) {
    _loop();
  }

  dynamic get value => _val;
  Map<String, dynamic> get map => asMap(_val);

  Future<void> _loop() async {
    var delay = 1;
    while (!_closed) {
      try {
        await _connect();
        delay = 1;
      } catch (_) {}
      if (_closed) break;
      await Future.delayed(Duration(seconds: delay));
      delay = math.min(delay * 2, 20);
    }
  }

  Future<void> _connect() async {
    final tok = await Fb.token();
    final uri = Uri.parse('${FbConfig.dbUrl}/$path.json').replace(queryParameters: {...?query, 'auth': tok});
    final req = http.Request('GET', uri)
      ..headers['Accept'] = 'text/event-stream'
      ..headers['Cache-Control'] = 'no-cache';
    final client = http.Client();
    _c = client;
    _lastRx = DateTime.now();
    final dog = Timer.periodic(const Duration(seconds: 20), (_) {
      if (DateTime.now().difference(_lastRx).inSeconds > 80) client.close();
    });
    try {
      final res = await client.send(req).timeout(const Duration(seconds: 30));
      if (res.statusCode != 200) {
        await res.stream.drain<void>();
        if (res.statusCode == 401 || res.statusCode == 403) Fb.forceRefresh();
        return;
      }
      var event = '';
      await for (final line in res.stream.transform(utf8.decoder).transform(const LineSplitter())) {
        if (_closed) break;
        _lastRx = DateTime.now();
        if (line.startsWith('event:')) {
          event = line.substring(6).trim();
        } else if (line.startsWith('data:')) {
          final body = line.substring(5).trim();
          if (event == 'put' || event == 'patch') {
            _handle(event, body);
          } else if (event == 'cancel' || event == 'auth_revoked') {
            Fb.forceRefresh();
            break;
          }
        }
      }
    } finally {
      dog.cancel();
      client.close();
    }
  }

  void _handle(String event, String body) {
    try {
      final m = jsonDecode(body);
      if (m is! Map) return;
      final p = '${m['path'] ?? '/'}';
      final data = m['data'];
      if (event == 'put') {
        _apply(p, data);
      } else if (data is Map) {
        data.forEach((k, v) => _apply('${p == '/' ? '' : p}/$k', v));
      }
      loaded = true;
      _notifyLater();
    } catch (_) {}
  }

  void _apply(String path, dynamic data) {
    final segs = path.split('/').where((s) => s.isNotEmpty).toList();
    if (segs.isEmpty) {
      _val = data;
      return;
    }
    if (_val is! Map) _val = <String, dynamic>{};
    Map cur = _val as Map;
    for (var i = 0; i < segs.length - 1; i++) {
      final n = cur[segs[i]];
      if (n is Map) {
        cur = n;
      } else {
        final nm = <String, dynamic>{};
        cur[segs[i]] = nm;
        cur = nm;
      }
    }
    final last = segs.last;
    if (data == null) {
      cur.remove(last);
    } else {
      cur[last] = data;
    }
  }

  void _notifyLater() {
    if (_pending || _closed) return;
    _pending = true;
    scheduleMicrotask(() {
      _pending = false;
      if (!_closed) notifyListeners();
    });
  }

  @override
  void dispose() {
    _closed = true;
    _c?.close();
    super.dispose();
  }
}
