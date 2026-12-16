import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';

@pragma('vm:entry-point')
void startLocationCallback() {
  FlutterForegroundTask.setTaskHandler(RrdfLocationTaskHandler());
}

class RrdfLocationTaskHandler extends TaskHandler {
  @override
  Future<void> onStart(DateTime timestamp, TaskStarter starter) async {
    FlutterForegroundTask.updateService(
      notificationTitle: 'RR DigitalForge GPS sharing active',
      notificationText: 'Your latest location is being shared with the service owner.',
      notificationButtons: const [NotificationButton(id: 'stop', text: 'Stop sharing')],
    );
  }

  @override
  void onRepeatEvent(DateTime timestamp) async {
    final prefs = SharedPreferencesAsync();
    final server = await prefs.getString('gps_server_url') ?? '';
    final token = await prefs.getString('gps_ticket_token') ?? '';
    if (server.isEmpty || token.isEmpty) {
      await FlutterForegroundTask.stopService();
      return;
    }
    try {
      final enabled = await Geolocator.isLocationServiceEnabled();
      if (!enabled) {
        FlutterForegroundTask.updateService(notificationText: 'Location services are turned off. Turn them on to continue sharing.');
        return;
      }
      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, timeLimit: Duration(seconds: 12)),
      );
      final uri = Uri.parse('${server.replaceAll(RegExp(r'/+$'), '')}/api/field/$token/location');
      final client = HttpClient()..connectionTimeout = const Duration(seconds: 12);
      final req = await client.postUrl(uri);
      req.headers.contentType = ContentType.json;
      req.write(jsonEncode({'latitude': position.latitude, 'longitude': position.longitude, 'accuracy': position.accuracy}));
      final response = await req.close();
      await response.drain<void>();
      client.close(force: true);
      if (response.statusCode == 409 || response.statusCode == 404) {
        await FlutterForegroundTask.stopService();
        await prefs.remove('gps_ticket_token');
        await prefs.remove('gps_server_url');
        return;
      }
      FlutterForegroundTask.updateService(
        notificationTitle: 'RR DigitalForge GPS sharing active',
        notificationText: 'Last location sent at ${DateTime.now().toLocal().toString().substring(11, 19)}. Tap Stop sharing to end.',
      );
    } catch (_) {
      FlutterForegroundTask.updateService(notificationText: 'GPS update waiting for signal or network. Sharing remains enabled.');
    }
  }

  @override
  Future<void> onDestroy(DateTime timestamp, bool isTimeout) async {}

  @override
  void onNotificationButtonPressed(String id) {
    if (id == 'stop') unawaited(_stopSharingAndService());
  }

  Future<void> _stopSharingAndService() async {
    final prefs = SharedPreferencesAsync();
    final server = await prefs.getString('gps_server_url') ?? '';
    final token = await prefs.getString('gps_ticket_token') ?? '';
    if (server.isNotEmpty && token.isNotEmpty) {
      try {
        final uri = Uri.parse('${server.replaceAll(RegExp(r'/+$'), '')}/api/field/$token/stop');
        final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
        final req = await client.postUrl(uri);
        final response = await req.close();
        await response.drain<void>();
        client.close(force: true);
      } catch (_) {}
    }
    await prefs.remove('gps_ticket_token');
    await prefs.remove('gps_server_url');
    await FlutterForegroundTask.stopService();
  }

  @override
  void onReceiveData(Object data) {}
}
