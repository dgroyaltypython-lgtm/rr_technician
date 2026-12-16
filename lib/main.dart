import 'package:flutter/material.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:geolocator/geolocator.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'api.dart';
import 'location_task.dart';

const navy = Color(0xFF07111F);
const blue = Color(0xFF129BFF);
const cyan = Color(0xFF00D5FF);
const silver = Color(0xFFE8EDF5);

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  FlutterForegroundTask.initCommunicationPort();
  FlutterForegroundTask.init(
    androidNotificationOptions: AndroidNotificationOptions(
      channelId: 'rrdf_location_tracking',
      channelName: 'RR DigitalForge GPS sharing',
      channelDescription: 'Visible notification while a technician has chosen to share a service visit location.',
      onlyAlertOnce: true,
    ),
    iosNotificationOptions: const IOSNotificationOptions(showNotification: false, playSound: false),
    foregroundTaskOptions: ForegroundTaskOptions(
      eventAction: ForegroundTaskEventAction.repeat(15000),
      autoRunOnBoot: false,
      autoRunOnMyPackageReplaced: false,
      allowWakeLock: true,
      allowWifiLock: true,
    ),
  );
  runApp(const TechnicianApp());
}

class TechnicianApp extends StatelessWidget {
  const TechnicianApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'RR DigitalForge Technician', debugShowCheckedModeBanner: false,
    theme: ThemeData.dark(useMaterial3: true).copyWith(
      scaffoldBackgroundColor: navy,
      colorScheme: ColorScheme.fromSeed(seedColor: blue, brightness: Brightness.dark, surface: const Color(0xFF111E30)),
      inputDecorationTheme: InputDecorationTheme(
        filled: true, fillColor: Colors.white.withOpacity(.055),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(15), borderSide: BorderSide(color: Colors.white.withOpacity(.12))),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(15), borderSide: BorderSide(color: Colors.white.withOpacity(.12))),
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(15), borderSide: const BorderSide(color: blue)),
        labelStyle: const TextStyle(color: Colors.white70),
      ),
    ),
    home: const TechnicianHome(),
  );
}

class GlassPanel extends StatelessWidget {
  const GlassPanel({super.key, required this.child, this.padding = const EdgeInsets.all(18)});
  final Widget child; final EdgeInsets padding;
  @override
  Widget build(BuildContext context) => Container(
    padding: padding,
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(22),
      gradient: LinearGradient(colors: [const Color(0xFF1B2A40).withOpacity(.92), const Color(0xFF0D192A).withOpacity(.96)], begin: Alignment.topLeft, end: Alignment.bottomRight),
      border: Border.all(color: Colors.white.withOpacity(.11)),
      boxShadow: [BoxShadow(color: Colors.black.withOpacity(.28), blurRadius: 22, offset: const Offset(0, 10))],
    ), child: child,
  );
}

class TechnicianHome extends StatefulWidget {
  const TechnicianHome({super.key});
  @override State<TechnicianHome> createState() => _TechnicianHomeState();
}

class _TechnicianHomeState extends State<TechnicianHome> {
  final serverCtrl = TextEditingController();
  String serverUrl = '';
  String? ticketToken;
  Map<String, dynamic>? ticket;
  bool loading = false;
  bool sharing = false;
  bool consent = false;
  String? error;

  @override
  void initState() { super.initState(); _load(); }
  @override
  void dispose() { serverCtrl.dispose(); super.dispose(); }

  Future<void> _load() async {
    final prefs = SharedPreferencesAsync();
    final s = await prefs.getString('server_url') ?? '';
    final tok = await prefs.getString('last_ticket_token');
    if (!mounted) return;
    setState(() { serverUrl = s; serverCtrl.text = s; ticketToken = tok; });
    if (s.isNotEmpty && tok != null) await _loadTicket(tok);
    final isRunning = await FlutterForegroundTask.isRunningService;
    if (mounted) setState(() => sharing = isRunning);
  }

  Future<void> _saveServer(String value) async {
    final clean = value.trim().replaceAll(RegExp(r'/+$'), '');
    final uri = Uri.tryParse(clean);
    if (uri == null || !uri.hasAuthority || !(uri.scheme == 'https' || uri.host == '127.0.0.1' || uri.host == '10.0.2.2' || uri.host == 'localhost')) {
      throw Exception('Enter the real HTTPS server URL (for example https://crm.yourdomain.com).');
    }
    await SharedPreferencesAsync().setString('server_url', clean);
    if (mounted) setState(() => serverUrl = clean);
  }

  Future<void> _loadTicket(String token) async {
    if (serverUrl.isEmpty) return;
    setState(() { loading = true; error = null; });
    try {
      final t = await FieldApi(serverUrl).ticketSummary(token);
      if (!mounted) return;
      setState(() { ticket = t; ticketToken = token; loading = false; });
      await SharedPreferencesAsync().setString('last_ticket_token', token);
      await SharedPreferencesAsync().setString('gps_ticket_token', token);
      await SharedPreferencesAsync().setString('gps_server_url', serverUrl);
    } catch (e) {
      if (mounted) setState(() { error = e.toString().replaceFirst('Exception: ', ''); loading = false; });
    }
  }

  Future<void> _scan() async {
    final result = await Navigator.push<String>(context, MaterialPageRoute(builder: (_) => const QrScannerPage()));
    if (result == null) return;
    final token = tokenFromQr(result);
    if (token == null) { _message('This QR is not a valid RR DigitalForge technician ticket.'); return; }
    final qrOrigin = originFromQr(result);
    if (qrOrigin.isNotEmpty && serverUrl.isEmpty) {
      serverUrl = qrOrigin; serverCtrl.text = qrOrigin;
      await SharedPreferencesAsync().setString('server_url', qrOrigin);
    }
    if (serverUrl.isEmpty) { await _configure(); return; }
    await _loadTicket(token);
  }

  Future<void> _configure() async {
    serverCtrl.text = serverUrl;
    final ok = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      backgroundColor: const Color(0xFF132238), title: const Text('Connect to RR DigitalForge CRM'),
      content: TextField(controller: serverCtrl, keyboardType: TextInputType.url, decoration: const InputDecoration(labelText: 'CRM HTTPS URL', hintText: 'https://crm.yourdomain.com')),
      actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')), FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Save'))],
    ));
    if (ok == true) {
      try { await _saveServer(serverCtrl.text); if (ticketToken != null) await _loadTicket(ticketToken!); }
      catch (e) { _message(e.toString().replaceFirst('Exception: ', '')); }
    }
  }

  Future<void> _startGps() async {
    if (!consent) { _message('Please confirm that you understand your location will be shared with the RR DigitalForge owner.'); return; }
    if (ticketToken == null || serverUrl.isEmpty || ticket?['status'] == 'Complete') return;
    try {
      if (!await Geolocator.isLocationServiceEnabled()) throw Exception('Turn on Location Services on this Android phone.');
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied || permission == LocationPermission.deniedForever) throw Exception('Location permission is required. Enable it in Android Settings.');
      final notification = await FlutterForegroundTask.checkNotificationPermission();
      if (notification != NotificationPermission.granted) await FlutterForegroundTask.requestNotificationPermission();
      await SharedPreferencesAsync().setString('gps_server_url', serverUrl);
      await SharedPreferencesAsync().setString('gps_ticket_token', ticketToken!);
      final pos = await Geolocator.getCurrentPosition(locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, timeLimit: Duration(seconds: 15)));
      await FieldApi(serverUrl).sendLocation(ticketToken!, pos.latitude, pos.longitude, pos.accuracy);
      await FlutterForegroundTask.startService(
        serviceId: 7421,
        notificationTitle: 'RR DigitalForge GPS sharing active',
        notificationText: 'Your location is being shared for ${ticket?['ticket_no'] ?? 'this service ticket'}.',
        notificationButtons: const [NotificationButton(id: 'stop', text: 'Stop sharing')],
        serviceTypes: const [ForegroundServiceTypes.location],
        callback: startLocationCallback,
      );
      if (mounted) setState(() { sharing = true; consent = false; });
      _message('Location sharing started. A permanent notification will remain visible while it is active.');
    } catch (e) { _message(e.toString().replaceFirst('Exception: ', '')); }
  }

  Future<void> _stopGps() async {
    try {
      if (ticketToken != null && serverUrl.isNotEmpty) await FieldApi(serverUrl).stopSharing(ticketToken!);
    } catch (_) {}
    await FlutterForegroundTask.stopService();
    await SharedPreferencesAsync().remove('gps_ticket_token');
    await SharedPreferencesAsync().remove('gps_server_url');
    if (mounted) setState(() => sharing = false);
    _message('Location sharing has stopped.');
  }

  Future<void> _changeStatus() async {
    if (ticketToken == null || ticket == null) return;
    final reasonCtrl = TextEditingController();
    String status = ticket!['status'] ?? 'Pending';
    final result = await showDialog<bool>(context: context, builder: (ctx) => StatefulBuilder(builder: (ctx, update) => AlertDialog(
      backgroundColor: const Color(0xFF132238), title: const Text('Update service status'),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        DropdownButtonFormField<String>(value: status, decoration: const InputDecoration(labelText: 'New status'), items: ['Pending','Processing','Complete'].map((s) => DropdownMenuItem(value:s, child:Text(s))).toList(), onChanged: (v) => update(() => status = v ?? status)),
        const SizedBox(height: 12), TextField(controller: reasonCtrl, maxLines: 3, maxLength: 1000, decoration: const InputDecoration(labelText: 'Reason / work update', hintText: 'Describe current progress or completion details.')),
      ]),
      actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')), FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Update'))],
    )));
    if (result == true) {
      if (reasonCtrl.text.trim().isEmpty) {
        _message('A reason is required for every status update.');
      } else {
        try {
          await FieldApi(serverUrl).updateStatus(ticketToken!, status, reasonCtrl.text.trim());
          if (status == 'Complete') await _stopGps();
          await _loadTicket(ticketToken!);
          _message('Ticket status updated.');
        } catch (e) { _message(e.toString().replaceFirst('Exception: ', '')); }
      }
    }
    reasonCtrl.dispose();
  }

  void _message(String message) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message))); }

  Color _statusColor(String status) => status == 'Complete' ? const Color(0xFF39D98A) : status == 'Processing' ? const Color(0xFFFFC857) : cyan;

  @override
  Widget build(BuildContext context) {
    final status = ticket?['status']?.toString() ?? 'Pending';
    return Scaffold(
      appBar: AppBar(
        backgroundColor: navy, title: const Text('RR DIGITALFORGE', style: TextStyle(letterSpacing: 1.5, fontWeight: FontWeight.w800, fontSize: 15)),
        actions: [IconButton(tooltip: 'Server settings', onPressed: _configure, icon: const Icon(Icons.settings_outlined))],
      ),
      body: Container(
        decoration: const BoxDecoration(gradient: RadialGradient(center: Alignment.topRight, radius: 1.2, colors: [Color(0xFF112D4E), navy, Color(0xFF050B13)])),
        child: SafeArea(child: RefreshIndicator(onRefresh: () async { if (ticketToken != null) await _loadTicket(ticketToken!); }, child: ListView(padding: const EdgeInsets.all(18), children: [
          Row(children: [
            Container(width: 58, height: 58, decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: cyan.withOpacity(.6))), child: ClipOval(child: Image.asset('assets/rr_digitalforge_logo.png', fit: BoxFit.cover))),
            const SizedBox(width: 14), const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('FIELD SERVICE', style: TextStyle(color: cyan, fontSize: 11, letterSpacing: 2, fontWeight: FontWeight.bold)), SizedBox(height: 4), Text('Technician Workspace', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: silver))])),
          ]),
          const SizedBox(height: 22),
          if (serverUrl.isEmpty) GlassPanel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [const Icon(Icons.cloud_off_outlined, color: cyan, size: 28), const SizedBox(height: 10), const Text('Connect your CRM server', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)), const SizedBox(height: 6), const Text('Enter the secure HTTPS address of your RR DigitalForge CRM. Scanning a ticket QR may fill this automatically.'), const SizedBox(height: 14), TextField(controller: serverCtrl, keyboardType: TextInputType.url, decoration: const InputDecoration(labelText: 'CRM HTTPS URL', hintText: 'https://crm.yourdomain.com')), const SizedBox(height: 12), FilledButton.icon(onPressed: () async { try { await _saveServer(serverCtrl.text); _message('CRM server saved.'); } catch(e) { _message(e.toString()); } }, icon: const Icon(Icons.link), label: const Text('Connect'))]))
          else if (ticket == null) GlassPanel(child: Column(children: [const Icon(Icons.qr_code_scanner, size: 58, color: cyan), const SizedBox(height: 12), const Text('Scan your service ticket', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)), const SizedBox(height: 8), const Text('Scan the unique technician QR code provided by RR DigitalForge owner to open your assigned service request.', textAlign: TextAlign.center, style: TextStyle(color: Colors.white70)), const SizedBox(height: 16), FilledButton.icon(onPressed: loading ? null : _scan, icon: const Icon(Icons.qr_code_scanner), label: const Text('Scan Ticket QR')), if (error != null) Padding(padding: const EdgeInsets.only(top:12), child: Text(error!, style: const TextStyle(color: Colors.redAccent)))]))
          else ...[
            GlassPanel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [const Text('ACTIVE SERVICE TICKET', style: TextStyle(color: cyan, fontSize: 11, letterSpacing: 1.5, fontWeight: FontWeight.bold)), const Spacer(), _StatusPill(status: status, color: _statusColor(status))]),
              const SizedBox(height: 12), Text(ticket!['ticket_no'] ?? 'Ticket', style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900, color: silver)),
              const SizedBox(height: 5), Text(ticket!['subject'] ?? '', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
              const Divider(height: 26, color: Colors.white24),
              _InfoRow(icon: Icons.person_outline, title: 'Client', value: ticket!['client_name'] ?? '-'),
              _InfoRow(icon: Icons.business_outlined, title: 'Service', value: ticket!['service'] ?? '-'),
              _InfoRow(icon: Icons.place_outlined, title: 'Visit address', value: ticket!['service_address'] ?? 'Not provided'),
              _InfoRow(icon: Icons.flag_outlined, title: 'Priority', value: ticket!['priority'] ?? 'Normal'),
              const SizedBox(height: 8), if ((ticket!['description'] ?? '').toString().isNotEmpty) Text(ticket!['description'], style: const TextStyle(color: Colors.white70)),
              const SizedBox(height: 12), Text('Latest update: ${ticket!['latest_reason'] ?? 'No update yet'}', style: const TextStyle(color: Colors.white70, fontSize: 13)),
              const SizedBox(height: 12), OutlinedButton.icon(onPressed: _changeStatus, icon: const Icon(Icons.sync_alt), label: const Text('Update Job Status'), style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48), foregroundColor: silver, side: const BorderSide(color: blue))),
            ])),
            const SizedBox(height: 14),
            GlassPanel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [const Icon(Icons.my_location, color: cyan), const SizedBox(width: 9), const Expanded(child: Text('Live GPS Location', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold))), _StatusPill(status: sharing ? 'SHARING' : 'STOPPED', color: sharing ? const Color(0xFF39D98A) : Colors.white54)]),
              const SizedBox(height: 8), const Text('When enabled, your current location is sent to the RR DigitalForge owner while this service is active. A persistent Android notification stays visible. You can stop sharing at any time.', style: TextStyle(color: Colors.white70, height: 1.45)),
              const SizedBox(height: 12),
              if (!sharing && status != 'Complete') CheckboxListTile(value: consent, onChanged: (v) => setState(() => consent = v ?? false), contentPadding: EdgeInsets.zero, controlAffinity: ListTileControlAffinity.leading, title: const Text('I consent to share my live location for this service visit.', style: TextStyle(fontSize: 13))),
              if (!sharing && status != 'Complete') FilledButton.icon(onPressed: _startGps, icon: const Icon(Icons.gps_fixed), label: const Text('Enable GPS & Start Sharing'), style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50), backgroundColor: blue)),
              if (sharing) FilledButton.icon(onPressed: _stopGps, icon: const Icon(Icons.stop_circle_outlined), label: const Text('Stop Location Sharing'), style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50), backgroundColor: const Color(0xFF9B2C3A))),
              if (status == 'Complete') const Text('This ticket is complete. GPS sharing is disabled.', style: TextStyle(color: Color(0xFF39D98A), fontWeight: FontWeight.w600)),
            ])),
            const SizedBox(height: 12),
            OutlinedButton.icon(onPressed: () async { if (sharing) await _stopGps(); setState(() { ticket = null; ticketToken = null; }); await SharedPreferencesAsync().remove('last_ticket_token'); }, icon: const Icon(Icons.qr_code_scanner), label: const Text('Scan Another Ticket')),
          ],
          if (error != null && ticket != null) Padding(padding: const EdgeInsets.only(top:10), child: Text(error!, style: const TextStyle(color: Colors.redAccent))),
          const SizedBox(height: 20), const Center(child: Text('CODE  •  INNOVATE  •  TRANSFORM', style: TextStyle(color: Colors.white38, letterSpacing: 2, fontSize: 10))),
        ]))),
      ),
    );
  }
}

class QrScannerPage extends StatefulWidget { const QrScannerPage({super.key}); @override State<QrScannerPage> createState() => _QrScannerPageState(); }
class _QrScannerPageState extends State<QrScannerPage> {
  bool handled = false;
  @override Widget build(BuildContext context) => Scaffold(backgroundColor: navy, appBar: AppBar(title: const Text('Scan Technician QR')), body: Stack(children: [
    MobileScanner(onDetect: (capture) { if (handled) return; for (final barcode in capture.barcodes) { final value = barcode.rawValue; if (value != null && tokenFromQr(value) != null) { handled = true; Navigator.pop(context, value); break; } } }),
    Center(child: IgnorePointer(child: Container(width: 260, height: 260, decoration: BoxDecoration(border: Border.all(color: cyan, width: 3), borderRadius: BorderRadius.circular(25), boxShadow: [BoxShadow(color: blue.withOpacity(.4), blurRadius: 20)])))),
    const Positioned(left: 24,right:24,bottom:38, child: Text('Align the complete ticket QR code inside the frame.', textAlign: TextAlign.center, style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600))),
  ]));
}

class _StatusPill extends StatelessWidget { const _StatusPill({required this.status, required this.color}); final String status; final Color color; @override Widget build(BuildContext context) => Container(padding: const EdgeInsets.symmetric(horizontal:11,vertical:6), decoration: BoxDecoration(color: color.withOpacity(.13), borderRadius: BorderRadius.circular(20), border: Border.all(color: color.withOpacity(.5))), child: Text(status.toUpperCase(), style: TextStyle(color: color, fontSize: 10, letterSpacing: .8, fontWeight: FontWeight.bold))); }
class _InfoRow extends StatelessWidget { const _InfoRow({required this.icon, required this.title, required this.value}); final IconData icon; final String title; final String value; @override Widget build(BuildContext context) => Padding(padding: const EdgeInsets.symmetric(vertical:5), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Icon(icon,size:18,color:cyan), const SizedBox(width:10), SizedBox(width:94, child: Text(title, style: const TextStyle(color:Colors.white54,fontSize:12))), Expanded(child: Text(value, style: const TextStyle(color:silver,fontWeight:FontWeight.w600,fontSize:13)))])); }
