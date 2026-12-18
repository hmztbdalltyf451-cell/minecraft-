# SERVERS MB — Flutter app

## المرحلة الجديدة: Firebase + Aternos + دردشة ومايك

طريقة التشغيل القديمة (backend + المنصات + bot-hosting) لم تُمسّ. أُضيفت فوقها طبقة Firebase:

| الملف | الوظيفة |
|---|---|
| `database.rules.json` | قواعد Realtime Database (الصقها في Firebase ← Realtime Database ← Rules) |
| `lib/fb/fb.dart` | تسجيل/دخول + قراءة/كتابة + بث حيّ (REST + SSE، بدون google-services.json) |
| `lib/screens/auth.dart` | دخول، إنشاء حساب، صورة بروفايل إلزامية |
| `lib/screens/social.dart` | أصدقاء (بحث بالـ ID)، إشعارات (طلبات + دعوات)، حسابي |
| `lib/screens/aternos.dart` | سيرفرات Aternos، «العب الآن»، دعوة أصدقاء، جسر المتصفح |
| `lib/chat/*` | دردشة، مايك (اضغط مطولاً)، لوحة عائمة فوق اللعبة |

### إعداد Firebase (مرة واحدة)
1. Authentication ← Sign-in method ← فعّل **Email/Password**.
2. Realtime Database ← Rules ← الصق محتوى `database.rules.json` ← Publish.
3. Project settings ← General ← انسخ **Web API Key**، وأضفه كـ GitHub Secret باسم `FIREBASE_API_KEY`
   (أو ضعه مباشرة في `lib/fb/fb.dart` مكان `PUT_YOUR_WEB_API_KEY_HERE`).
4. إن كان رابط قاعدة البيانات ليس `https://slaw-3a991-default-rtdb.firebaseio.com` (مثلاً منطقة أوروبا
   `...europe-west1.firebasedatabase.app`) فأضف Secret باسم `FIREBASE_DB_URL`.
5. أنشئ حساب المطوّر من التطبيق (إنشاء حساب) بكلمة المرور المطلوبة، ثم من Firebase:
   Authentication ← Users ← انسخ **User UID** ← Realtime Database ← Data ← أضف
   `admins` ← `<UID>` = `true`. هذا يجعل الحساب مطوّراً (إضافة سيرفرات، الجسر، منع المتكلمين).

### جسر أترنوس
زر الشبكة (hub) يظهر للمطوّر في الشاشة الرئيسية. افتحه، سجّل دخولك إلى أترنوس داخل النافذة، ثم فعّل «تشغيل».
الأوامر التي يرسلها المستخدمون تُنفَّذ بالضغط على أزرار الموقع نفسه، والحالة تُنشر للجميع.
يجب أن يبقى التطبيق مفتوحاً على جهاز المطوّر. محدِّدات عناصر الموقع في `AternosBridge` قد تحتاج ضبطاً.

### الصلاحيات
عند «العب الآن»: الظهور فوق التطبيقات الأخرى + المايك.

---

## Included
- Arabic login screen and display-name field.
- Shared member password / administrator password are validated by the backend.
- Server list (maximum five records), create-server approval requests, admin approve/reject, admin deletion.
- Request type selector: new world or imported MC World (.mcworld/.zip) filename.
- Server details screen shows server name, host/IP, port, version, player cap, and a Bedrock Android deep-link attempt plus manual-copy fallback.
- Included GFF Arabic TTF font family.
- User-provided square image copied to `assets/images/app_icon.jpg`.
- Audio asset locations reserved.

## Before running
1. Deploy the backend and copy its HTTPS URL.
2. Add the URL at build time:
   `flutter build apk --release --dart-define=API_BASE_URL=https://YOUR-BACKEND.up.railway.app`
3. Put the supplied audio files here:
   - `assets/audio/craft.mp3` — looping background music
   - `assets/audio/min.mp3` — button sound
4. Run `flutter pub get`.
5. Run `flutter run` or build the APK.

## App icon
The provided icon artwork is in `assets/images/app_icon.jpg`. For a production launcher icon, convert it to a square PNG and generate Android launcher mipmaps (for example with flutter_launcher_icons). The source image itself is preserved.

## Important
This is a functional first-stage app/backend scaffold. It handles authentication, user roles, server requests, approvals, server records, and deletion. It does not yet transfer the selected world file to cloud storage or import it into a running server. The current MC World picker records the selected filename in the approval request only. It also does not yet control a live Minecraft server, show real player presence, enforce in-game passwords/bans, or display actual CPU/RAM/disk usage. The Play button attempts a Bedrock Android external-server URI when host and port are available; support varies by game version/device and manual IP/port entry remains the fallback. Those require a configured Minecraft container, persistent storage, query/RCON integration, and a tested Railway deployment flow.
