import 'dart:convert';
import 'package:http/http.dart' as http;

class FieldApi {
  FieldApi(this.baseUrl, {http.Client? client}) : _client = client ?? http.Client();
  final String baseUrl;
  final http.Client _client;

  Uri _uri(String path) => Uri.parse('${baseUrl.replaceAll(RegExp(r'/+$'), '')}$path');

  Future<Map<String, dynamic>> _request(String method, String path,
      {String? token, Map<String, dynamic>? body}) async {
    final headers = <String, String>{'Accept': 'application/json'};
    if (body != null) headers['Content-Type'] = 'application/json';
    http.Response response;
    final uri = _uri(path);
    switch (method) {
      case 'POST':
        response = await _client.post(uri, headers: headers, body: jsonEncode(body ?? {}));
        break;
      default:
        response = await _client.get(uri, headers: headers);
    }
    Map<String, dynamic> payload;
    try {
      payload = jsonDecode(response.body) as Map<String, dynamic>;
    } catch (_) {
      throw Exception('Server returned an unreadable response (${response.statusCode}). Check the server URL and HTTPS configuration.');
    }
    if (response.statusCode < 200 || response.statusCode >= 300 || payload['ok'] == false) {
      throw Exception(payload['message'] ?? 'Request failed (${response.statusCode}).');
    }
    return payload;
  }

  Future<Map<String, dynamic>> ticketSummary(String token) async {
    final data = await _request('GET', '/api/field/$token/summary');
    return Map<String, dynamic>.from(data['ticket'] as Map);
  }

  Future<void> sendLocation(String token, double latitude, double longitude, double accuracy) async {
    final uri = _uri('/api/field/$token/location');
    final response = await _client.post(uri,
      headers: {'Content-Type': 'application/json', 'Accept': 'application/json'},
      body: jsonEncode({'latitude': latitude, 'longitude': longitude, 'accuracy': accuracy}));
    if (response.statusCode < 200 || response.statusCode >= 300) {
      var message = 'Location update failed (${response.statusCode}).';
      try { message = jsonDecode(response.body)['message'] ?? message; } catch (_) {}
      throw Exception(message);
    }
  }

  Future<void> updateStatus(String token, String status, String reason) async {
    final uri = _uri('/api/field/$token/status');
    final response = await _client.post(uri,
      headers: {'Content-Type': 'application/json', 'Accept': 'application/json'},
      body: jsonEncode({'status': status, 'reason': reason}));
    if (response.statusCode < 200 || response.statusCode >= 300) {
      var message = 'Status update failed (${response.statusCode}).';
      try { message = jsonDecode(response.body)['message'] ?? message; } catch (_) {}
      throw Exception(message);
    }
  }

  Future<void> stopSharing(String token) async {
    final response = await _client.post(_uri('/api/field/$token/stop'), headers: {'Accept': 'application/json'});
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception('Could not stop location sharing (${response.statusCode}).');
    }
  }
}

String? tokenFromQr(String raw) {
  final text = raw.trim();
  if (text.isEmpty) return null;
  try {
    final uri = Uri.parse(text);
    final segments = uri.pathSegments;
    final index = segments.indexOf('field');
    if (index >= 0 && index + 1 < segments.length) return segments[index + 1];
  } catch (_) {}
  if (RegExp(r'^[A-Za-z0-9_-]{32,128}$').hasMatch(text)) return text;
  return null;
}

String originFromQr(String raw) {
  try {
    final uri = Uri.parse(raw.trim());
    if ((uri.scheme == 'https' || uri.scheme == 'http') && uri.hasAuthority) {
      return '${uri.scheme}://${uri.authority}';
    }
  } catch (_) {}
  return '';
}
