import 'dart:convert';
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

void main() => runApp(const ServersMbApp());

class Api {
  // Replace with the public Railway backend URL after deployment.
  static const baseUrl = String.fromEnvironment('API_BASE_URL', defaultValue: 'https://YOUR-RAILWAY-DOMAIN.up.railway.app');
  static String? token;
  static Map<String,dynamic>? user;

  static Future<Map<String,dynamic>> call(String path, {String method='GET', Map<String,dynamic>? body}) async {
    final response = await http.Request(method, Uri.parse('$baseUrl$path'))
      ..headers.addAll({'Content-Type':'application/json', if(token != null) 'Authorization':'Bearer $token'})
      ..body = body == null ? '' : jsonEncode(body);
    final streamed = await response.send();
    final raw = await streamed.stream.bytesToString();
    final data = raw.isEmpty ? <String,dynamic>{} : jsonDecode(raw) as Map<String,dynamic>;
    if (streamed.statusCode >= 400) throw Exception(data['error'] ?? 'حدث خطأ في الاتصال');
    return data;
  }
}

class ServersMbApp extends StatefulWidget {
  const ServersMbApp({super.key});
  @override State<ServersMbApp> createState()=>_ServersMbAppState();
}
class _ServersMbAppState extends State<ServersMbApp> {
  final music = AudioPlayer();
  bool musicOn = true;
  @override void initState() {
    super.initState();
    // Add craft.mp3 to assets/audio/ to enable background music.
    music.setReleaseMode(ReleaseMode.loop);
    music.setVolume(.22);
    music.play(AssetSource('audio/craft.mp3')).catchError((_) {});
  }
  @override void dispose(){ music.dispose(); super.dispose(); }
  @override Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner:false, title:'SERVERS MB',
    theme: ThemeData.dark().copyWith(
      scaffoldBackgroundColor:bg, colorScheme: const ColorScheme.dark(primary:green, secondary:Colors.deepPurpleAccent),
      textTheme: ThemeData.dark().textTheme.apply(fontFamily:'GFFArabic'),
      cardColor:panel, useMaterial3:true,
    ),
    home: LoginPage(music:music),
  );
}

class LoginPage extends StatefulWidget {
  final AudioPlayer music;
  const LoginPage({super.key,required this.music});
  @override State<LoginPage> createState()=>_LoginPageState();
}
class _LoginPageState extends State<LoginPage> with SingleTickerProviderStateMixin {
  final name=TextEditingController(), pass=TextEditingController();
  bool busy=false, hide=true;
  String error='';
  late final AnimationController intro=AnimationController(vsync:this,duration:const Duration(milliseconds:1500))..forward();
  Future<void> login() async {
    setState(()=>busy=true); error='';
    try {
      final data=await Api.call('/api/auth/login',method:'POST',body:{'name':name.text.trim(),'password':pass.text});
      Api.token=data['token']; Api.user=data['user'];
      final prefs=await SharedPreferences.getInstance(); await prefs.setString('token',Api.token!);
      if(!mounted)return;
      Navigator.pushReplacement(context,MaterialPageRoute(builder:(_)=>DashboardPage(music:widget.music)));
    } catch(e){setState(()=>error=e.toString().replaceFirst('Exception: ',''));}
    finally{if(mounted)setState(()=>busy=false);}
  }
  @override void dispose(){name.dispose();pass.dispose();intro.dispose();super.dispose();}
  @override Widget build(BuildContext context)=>Scaffold(body:Center(child:SingleChildScrollView(
    padding:const EdgeInsets.all(24),child:FadeTransition(opacity:intro,child:Column(mainAxisAlignment:MainAxisAlignment.center,children:[
      const Icon(Icons.grass,size:72,color:green),
      const SizedBox(height:8),
      SlideTransition(position:Tween<Offset>(begin:const Offset(0,-.5),end:Offset.zero).animate(CurvedAnimation(parent:intro,curve:Curves.bounceOut)),
        child:const Text('SERVERS MB',style:TextStyle(fontSize:34,fontWeight:FontWeight.w900,letterSpacing:1.5,color:green))),
      const Text('MINECRAFT SERVER MANAGER',style:TextStyle(color:Colors.white70,fontSize:11)),
      const SizedBox(height:32),
      _field(name,'اسم المستخدم',Icons.person),
      const SizedBox(height:12),
      TextField(controller:pass,obscureText:hide,decoration:InputDecoration(
        labelText:'كلمة المرور',prefixIcon:const Icon(Icons.lock),suffixIcon:IconButton(icon:Icon(hide?Icons.visibility:Icons.visibility_off),onPressed:()=>setState(()=>hide=!hide)),
        filled:true,fillColor:panel,border:OutlineInputBorder(borderRadius:BorderRadius.circular(16)))),
      if(error.isNotEmpty) Padding(padding:const EdgeInsets.all(10),child:Text(error,style:const TextStyle(color:Colors.redAccent))),
      const SizedBox(height:18),
      SizedBox(width:double.infinity,height:52,child:FilledButton(onPressed:busy?null:login,child:busy?const CircularProgressIndicator():const Text('دخول'))),
      const SizedBox(height:16),const Text('مساحة خاصة • حتى 5 سيرفرات',style:TextStyle(color:Colors.white54))
    ]))),
  ));
  Widget _field(TextEditingController c,String label,IconData icon)=>TextField(controller:c,decoration:InputDecoration(labelText:label,prefixIcon:Icon(icon),filled:true,fillColor:panel,border:OutlineInputBorder(borderRadius:BorderRadius.circular(16))));
}


class ServerDetailsPage extends StatelessWidget {
  final Map server;
  const ServerDetailsPage({super.key,required this.server});

  String get address => (server['host'] ?? '').toString();
  String get port => (server['port'] ?? '').toString();
  String get displayAddress => address.isEmpty ? 'لم يُحدد بعد' : address;
  String get displayPort => port.isEmpty ? 'لم يُحدد بعد' : port;

  Future<void> copyText(BuildContext context,String value) async {
    await Clipboard.setData(ClipboardData(text:value));
    if(context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('تم النسخ')));
  }
  Future<void> play(BuildContext context) async {
    if(address.isEmpty || port.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('عنوان IP والمنفذ سيظهران بعد إعداد وتشغيل السيرفر الخارجي.')));
      return;
    }
    // Minecraft Bedrock Android external-server URI; device/game support varies.
    final title=Uri.encodeComponent((server['name'] ?? 'SERVERS MB').toString());
    final endpoint=Uri.encodeComponent('$address:$port');
    final uri=Uri.parse('minecraft://?addExternalServer=$title|$endpoint');
    final ok=await launchUrl(uri,mode:LaunchMode.externalApplication);
    if(!ok && context.mounted) {
      await showDialog(context:context,builder:(_)=>AlertDialog(
        title:const Text('بيانات السيرفر'),
        content:Text('اسم السيرفر: ${server['name']}\\nالعنوان: $address\\nالمنفذ: $port\\n\\nافتح Minecraft ثم أضف هذه البيانات يدوياً.'),
        actions:[TextButton(onPressed:()=>Navigator.pop(context),child:const Text('إغلاق'))]));
    }
  }
  @override Widget build(BuildContext context)=>Scaffold(
    appBar:AppBar(title:Text(server['name']?.toString() ?? 'السيرفر')),
    body:ListView(padding:const EdgeInsets.all(18),children:[
      Container(height:170,decoration:BoxDecoration(
        borderRadius:BorderRadius.circular(20),
        gradient:const LinearGradient(colors:[Color(0xFF203C19),Color(0xFF101923)])),
        child:const Icon(Icons.grass,size:88,color:green)),
      const SizedBox(height:18),
      Text(server['name']?.toString() ?? '',style:const TextStyle(fontSize:24,fontWeight:FontWeight.bold)),
      Text('الحالة: ${server['status'] ?? 'غير معروف'}',style:const TextStyle(color:green)),
      const SizedBox(height:18),
      const Text('بيانات إدخال السيرفر في Minecraft',style:TextStyle(fontSize:18,fontWeight:FontWeight.bold)),
      const SizedBox(height:8),
      _dataRow(context,'اسم السيرفر',server['name']?.toString() ?? ''),
      _dataRow(context,'عنوان IP / Host',displayAddress),
      _dataRow(context,'المنفذ / Port',displayPort),
      _dataRow(context,'إصدار اللعبة',server['game_version']?.toString() ?? 'غير محدد'),
      _dataRow(context,'الحد الأقصى للاعبين',server['max_players']?.toString() ?? 'غير محدد'),
      _dataRow(context,'نوع السيرفر',server['server_type']=='world_import'?'عالم مستورد':'عالم جديد'),
      const SizedBox(height:18),
      FilledButton.icon(onPressed:()=>play(context),icon:const Icon(Icons.sports_esports),label:const Text('العب مباشرة / فتح في Minecraft')),
      OutlinedButton.icon(onPressed:()=>copyText(context,'${server['name']}\\n$displayAddress\\n$displayPort'),icon:const Icon(Icons.copy),label:const Text('نسخ بيانات الاتصال')),
      const Padding(padding:EdgeInsets.only(top:12),child:Text('قد لا تعمل وصلة الفتح المباشر على كل إصدارات Minecraft أو أجهزة Android. عند تعذرها استخدم الاسم وعنوان IP والمنفذ يدوياً.',style:TextStyle(color:Colors.white54,fontSize:12))),
    ]),
  );

  Widget _dataRow(BuildContext context,String label,String value)=>Card(
    child:ListTile(title:Text(label,style:const TextStyle(color:Colors.white60,fontSize:12)),
      subtitle:SelectableText(value,style:const TextStyle(fontSize:16)),
      trailing:IconButton(onPressed:()=>copyText(context,value),icon:const Icon(Icons.copy,size:18))),
  );
}

class DashboardPage extends StatefulWidget {
  final AudioPlayer music;
  const DashboardPage({super.key,required this.music});
  @override State<DashboardPage> createState()=>_DashboardPageState();
}
class _DashboardPageState extends State<DashboardPage> {
  List servers=[]; List requests=[]; bool loading=true; String error='';
  final click=AudioPlayer();
  @override void initState(){super.initState();load();}
  Future<void> sound(){return click.play(AssetSource('audio/min.mp3')).catchError((_){});}
  Future<void> load() async {
    setState(()=>loading=true);
    try {
      final s=await Api.call('/api/servers'); final r=await Api.call('/api/server-requests');
      servers=s['servers']??[]; requests=r['requests']??[]; error='';
    }catch(e){error=e.toString();}
    if(mounted)setState(()=>loading=false);
  }
  Future<void> createRequest() async {
    final n=TextEditingController(); final v=TextEditingController(text:'LATEST');
    final m=TextEditingController(text:'10');
    String serverType='new'; String? worldFileName;
    final ok=await showDialog<bool>(context:context,builder:(dialogContext)=>StatefulBuilder(builder:(context,setDialogState)=>AlertDialog(
      title:const Text('طلب إنشاء سيرفر'),
      content:Column(mainAxisSize:MainAxisSize.min,children:[
        TextField(controller:n,decoration:const InputDecoration(labelText:'اسم السيرفر')),
        TextField(controller:v,decoration:const InputDecoration(labelText:'إصدار اللعبة')),
        TextField(controller:m,keyboardType:TextInputType.number,decoration:const InputDecoration(labelText:'الحد الأقصى للاعبين')),
        const SizedBox(height:10),
        const Align(alignment:Alignment.centerRight,child:Text('نوع السيرفر')),
        RadioListTile<String>(dense:true,value:'new',groupValue:serverType,title:const Text('عالم جديد'),onChanged:(x)=>setDialogState(()=>serverType=x!)),
        RadioListTile<String>(dense:true,value:'world_import',groupValue:serverType,title:const Text('استيراد MC World'),onChanged:(x)=>setDialogState(()=>serverType=x!)),
        if(serverType=='world_import') OutlinedButton.icon(
          onPressed:() async {
            final result=await FilePicker.platform.pickFiles(type:FileType.custom,allowedExtensions:['mcworld','zip'],withData:false);
            if(result!=null && result.files.isNotEmpty) setDialogState(()=>worldFileName=result.files.single.name);
          },
          icon:const Icon(Icons.folder_open),label:Text(worldFileName??'اختيار ملف العالم (.mcworld / .zip)')),
        ),
        if(serverType=='world_import') const Text('سيُسجّل اسم الملف في الطلب؛ رفع الملف وتخزينه السحابي يحتاج إعداد مساحة تخزين دائمة.',style:TextStyle(fontSize:11,color:Colors.orangeAccent)),
      ]),
      actions:[TextButton(onPressed:()=>Navigator.pop(context,false),child:const Text('إلغاء')),FilledButton(onPressed:()=>Navigator.pop(context,true),child:const Text('إرسال الطلب'))]));
    if(ok==true){try{await Api.call('/api/server-requests',method:'POST',body:{'name':n.text,'version':v.text,'maxPlayers':int.tryParse(m.text)??10,'serverType':serverType,'worldFileName':worldFileName});await load();}catch(e){setState(()=>error=e.toString());}}
  }
  Future<void> review(dynamic req,String action) async {
    try{await Api.call('/api/server-requests/${req['id']}/review',method:'POST',body:{'action':action});await load();}
    catch(e){setState(()=>error=e.toString());}
  }
  Future<void> deleteServer(dynamic s) async {
    final ok=await showDialog<bool>(context:context,builder:(_)=>AlertDialog(title:const Text('حذف السيرفر؟'),content:Text('سيتم حذف سجل ${s['name']} من التطبيق.'),actions:[
      TextButton(onPressed:()=>Navigator.pop(context,false),child:const Text('إلغاء')),
      FilledButton(onPressed:()=>Navigator.pop(context,true),child:const Text('حذف'))]));
    if(ok==true){try{await Api.call('/api/servers/${s['id']}',method:'DELETE');await load();}catch(e){setState(()=>error=e.toString());}}
  }
  @override Widget build(BuildContext context){
    final admin=Api.user?['role']=='admin';
    return Scaffold(appBar:AppBar(title:const Text('SERVERS MB',style:TextStyle(color:green,fontWeight:FontWeight.bold)),actions:[
      IconButton(onPressed:()async{await sound();await widget.music.setVolume(.0);},icon:const Icon(Icons.music_off)),
      IconButton(onPressed:()async{await sound();await widget.music.setVolume(.22);},icon:const Icon(Icons.music_note)),
      IconButton(onPressed:load,icon:const Icon(Icons.refresh))
    ]),
    floatingActionButton:FloatingActionButton.extended(onPressed:()async{await sound();await createRequest();},icon:const Icon(Icons.add),label:const Text('طلب سيرفر')),
    body:RefreshIndicator(onRefresh:load,child:ListView(padding:const EdgeInsets.all(16),children:[
      Text('أهلاً ${Api.user?['name']??''}',style:const TextStyle(fontSize:20,fontWeight:FontWeight.bold)),
      const SizedBox(height:8),Text('الصلاحية: ${admin?'مسؤول':'عضو'}  •  ${servers.length}/5 سيرفرات',style:const TextStyle(color:green)),
      if(error.isNotEmpty)Padding(padding:const EdgeInsets.all(8),child:Text(error,style:const TextStyle(color:Colors.redAccent))),
      if(loading)const LinearProgressIndicator(),
      const SizedBox(height:14),const Text('السيرفرات',style:TextStyle(fontSize:18,fontWeight:FontWeight.bold)),
      if(servers.isEmpty&&!loading)const Padding(padding:EdgeInsets.all(20),child:Text('لا توجد سيرفرات بعد.')),
      ...servers.map((s)=>Card(child:ListTile(
        leading:const CircleAvatar(backgroundColor:Color(0xFF25451A),child:Icon(Icons.grass,color:green)),
        title:Text('${s['name']}'),subtitle:Text('الحالة: ${s['status']}  •  الإصدار: ${s['game_version']}  •  اللاعبون حتى ${s['max_players']}'),
        onTap:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>ServerDetailsPage(server:s))),
        trailing:Wrap(mainAxisSize:MainAxisSize.min,children:[
          IconButton(tooltip:'تفاصيل وبيانات الدخول',onPressed:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>ServerDetailsPage(server:s))),icon:const Icon(Icons.play_circle_fill,color:green)),
          if(admin) IconButton(onPressed:()=>deleteServer(s),icon:const Icon(Icons.delete_outline,color:Colors.redAccent)),
        ]),
      ))),
      const SizedBox(height:18),const Text('طلبات الإنشاء',style:TextStyle(fontSize:18,fontWeight:FontWeight.bold)),
      if(requests.isEmpty)const Text('لا توجد طلبات.'),
      ...requests.map((r)=>Card(child:ListTile(
        title:Text('${r['server_name']??''}'),
        subtitle:Text('الحالة: ${r['status']} • ${r['requester']??'طلبك'}'),
        trailing:admin&&r['status']=='pending'?Wrap(children:[
          IconButton(onPressed:()=>review(r,'approve'),icon:const Icon(Icons.check_circle,color:green)),
          IconButton(onPressed:()=>review(r,'reject'),icon:const Icon(Icons.cancel,color:Colors.redAccent)),
        ]):null,
      ))),
      const SizedBox(height:80),
      const Text('ملاحظة: عرض الحالة والتشغيل الفعلي يتطلب ربط خدمة Minecraft الخارجية بعد إعداد Railway.',style:TextStyle(color:Colors.white54,fontSize:12))
    ])));
  }
}
