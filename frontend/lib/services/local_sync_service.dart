import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

class SharedStateFetchResult {
  final int revision;
  final bool changed;
  final Map<String, dynamic>? state;

  const SharedStateFetchResult({
    required this.revision,
    required this.changed,
    this.state,
  });
}

/// Real-time local/Wi-Fi LAN Hub client (`/api/state`, `/api/network-info`, `/api/upload-image`).
/// Used automatically as zero-downtime failover whenever internet fluctuates or drops,
/// and for saving uploaded dish photos directly as real `.jpg` files on the PC disk.
class LocalStateSyncService {
  String? customLanHubUrl;
  bool lastProbeReachable = false;
  List<String> detectedLanUrls = const [];
  String? _authToken;
  VoidCallback? onUnauthorized;

  bool get hasAuthToken => _authToken != null && _authToken!.isNotEmpty;

  void setAuthToken(String? token) {
    final clean = token?.trim() ?? '';
    _authToken = clean.isEmpty ? null : clean;
  }

  Map<String, String> _authHeaders({bool jsonContent = false}) => {
        if (jsonContent) 'Content-Type': 'application/json',
        if (hasAuthToken) 'Authorization': 'Bearer $_authToken',
      };

  void setCustomLanHubUrl(String? rawUrl) {
    final trimmed = rawUrl?.trim() ?? '';
    if (trimmed.isEmpty) {
      customLanHubUrl = null;
      return;
    }
    final normalized =
        trimmed.startsWith('http://') || trimmed.startsWith('https://')
            ? trimmed
            : 'http://$trimmed';
    customLanHubUrl = normalized;
  }

  Uri? get hubBaseUri {
    final custom = customLanHubUrl;
    if (custom != null && custom.isNotEmpty) {
      final parsed = Uri.tryParse(custom);
      if (parsed != null && parsed.hasScheme && parsed.host.isNotEmpty) {
        return parsed;
      }
    }
    if (kIsWeb &&
        Uri.base.scheme.startsWith('http') &&
        !Uri.base.host.endsWith('.web.app') &&
        !Uri.base.host.endsWith('.firebaseapp.com')) {
      return Uri.base;
    }
    return null;
  }

  bool get isSupported => hubBaseUri != null;

  Uri? _resolveEndpoint(String path) => hubBaseUri?.resolve(path);

  String resolveAssetUrl(String path) {
    if (!path.startsWith('/')) return path;
    final resolved = _resolveEndpoint(path);
    if (resolved == null) return path;
    if (path.startsWith('/dish_images/') && hasAuthToken) {
      return resolved
          .replace(queryParameters: {'token': _authToken!})
          .toString();
    }
    return resolved.toString();
  }

  Future<({bool ok, bool reachable, String? token, int? lockoutSeconds, String? error})>
      authenticateWithPin(String pin, {String? expectedRole}) async {
    final endpoint = _resolveEndpoint('/api/auth/login');
    if (endpoint == null) {
      return (
        ok: false,
        reachable: false,
        token: null,
        lockoutSeconds: null,
        error: null,
      );
    }
    try {
      final res = await http
          .post(
            endpoint,
            headers: const {'Content-Type': 'application/json'},
            body: jsonEncode({
              'pin': pin,
              'expectedRole': ?expectedRole,
            }),
          )
          .timeout(const Duration(seconds: 3));
      lastProbeReachable = true;
      final decoded = jsonDecode(res.body);
      if (res.statusCode == 200 &&
          decoded is Map<String, dynamic> &&
          decoded['ok'] == true) {
        final token = decoded['token']?.toString();
        setAuthToken(token);
        return (
          ok: hasAuthToken,
          reachable: true,
          token: _authToken,
          lockoutSeconds: null,
          error: null,
        );
      }
      final lockSec = decoded is Map
          ? (decoded['retryAfterSeconds'] as num?)?.toInt()
          : null;
      final errMsg =
          decoded is Map ? decoded['error']?.toString() : null;
      return (
        ok: false,
        reachable: true,
        token: null,
        lockoutSeconds: lockSec,
        error: errMsg,
      );
    } catch (_) {
      lastProbeReachable = false;
      return (
        ok: false,
        reachable: false,
        token: null,
        lockoutSeconds: null,
        error: null,
      );
    }
  }

  Future<({bool ok, bool reachable, String? token, int? lockoutSeconds, String? error})>
      authenticateWithEmail(String email, String password) async {
    final endpoint = _resolveEndpoint('/api/auth/login');
    if (endpoint == null) {
      return (
        ok: false,
        reachable: false,
        token: null,
        lockoutSeconds: null,
        error: null,
      );
    }
    try {
      final res = await http
          .post(
            endpoint,
            headers: const {'Content-Type': 'application/json'},
            body: jsonEncode({'email': email, 'password': password}),
          )
          .timeout(const Duration(seconds: 3));
      lastProbeReachable = true;
      final decoded = jsonDecode(res.body);
      if (res.statusCode == 200 &&
          decoded is Map<String, dynamic> &&
          decoded['ok'] == true) {
        final token = decoded['token']?.toString();
        setAuthToken(token);
        return (
          ok: hasAuthToken,
          reachable: true,
          token: _authToken,
          lockoutSeconds: null,
          error: null,
        );
      }
      final lockSec = decoded is Map
          ? (decoded['retryAfterSeconds'] as num?)?.toInt()
          : null;
      final errMsg =
          decoded is Map ? decoded['error']?.toString() : null;
      return (
        ok: false,
        reachable: true,
        token: null,
        lockoutSeconds: lockSec,
        error: errMsg,
      );
    } catch (_) {
      lastProbeReachable = false;
      return (
        ok: false,
        reachable: false,
        token: null,
        lockoutSeconds: null,
        error: null,
      );
    }
  }

  Future<void> logoutFromHub() async {
    final endpoint = _resolveEndpoint('/api/auth/logout');
    final token = _authToken;
    setAuthToken(null);
    if (endpoint == null || token == null || token.isEmpty) return;
    try {
      await http
          .post(
            endpoint,
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $token',
            },
            body: '{}',
          )
          .timeout(const Duration(seconds: 2));
    } catch (_) {}
  }

  Future<bool> syncStaffCredentials(List<Map<String, dynamic>> staff) async {
    final endpoint = _resolveEndpoint('/api/auth/sync-staff');
    if (endpoint == null || !hasAuthToken) return false;
    try {
      final res = await http
          .post(
            endpoint,
            headers: _authHeaders(jsonContent: true),
            body: jsonEncode({'staff': staff}),
          )
          .timeout(const Duration(seconds: 3));
      if (res.statusCode == 401) {
        setAuthToken(null);
        onUnauthorized?.call();
        return false;
      }
      return res.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  Future<SharedStateFetchResult?> fetchSharedState({int? sinceRevision}) async {
    final endpoint = _resolveEndpoint('/api/state');
    if (endpoint == null || !hasAuthToken) {
      lastProbeReachable = false;
      return null;
    }
    try {
      final url = sinceRevision != null
          ? endpoint.replace(queryParameters: {'since': '$sinceRevision'})
          : endpoint;
      final res = await http
          .get(url, headers: _authHeaders())
          .timeout(const Duration(seconds: 2));
      if (res.statusCode == 401) {
        lastProbeReachable = true;
        setAuthToken(null);
        onUnauthorized?.call();
        return null;
      }
      if (res.statusCode != 200) {
        lastProbeReachable = false;
        return null;
      }
      final ctype = res.headers['content-type'] ?? '';
      if (!ctype.contains('application/json')) {
        lastProbeReachable = false;
        return null;
      }
      final decoded = jsonDecode(res.body);
      if (decoded is! Map<String, dynamic>) {
        lastProbeReachable = false;
        return null;
      }
      lastProbeReachable = true;
      final rev = (decoded['revision'] as num?)?.toInt() ?? 0;
      final changed = decoded['changed'] == true;
      final rawState = decoded['state'];
      return SharedStateFetchResult(
        revision: rev,
        changed: changed,
        state: rawState is Map ? Map<String, dynamic>.from(rawState) : null,
      );
    } catch (_) {
      lastProbeReachable = false;
      return null;
    }
  }

  Future<int?> pushSharedState(Map<String, dynamic> state) async {
    final endpoint = _resolveEndpoint('/api/state');
    if (endpoint == null || !hasAuthToken) {
      lastProbeReachable = false;
      return null;
    }
    try {
      final res = await http
          .post(
            endpoint,
            headers: _authHeaders(jsonContent: true),
            body: jsonEncode({'state': state}),
          )
          .timeout(const Duration(seconds: 3));
      if (res.statusCode == 401) {
        lastProbeReachable = true;
        setAuthToken(null);
        onUnauthorized?.call();
        return null;
      }
      if (res.statusCode != 200) {
        lastProbeReachable = false;
        return null;
      }
      final decoded = jsonDecode(res.body);
      if (decoded is Map<String, dynamic> && decoded['ok'] == true) {
        lastProbeReachable = true;
        return (decoded['revision'] as num?)?.toInt();
      }
      lastProbeReachable = false;
      return null;
    } catch (_) {
      lastProbeReachable = false;
      return null;
    }
  }

  Future<List<String>> fetchNetworkInfo() async {
    final endpoint = _resolveEndpoint('/api/network-info');
    if (endpoint == null || !hasAuthToken) {
      lastProbeReachable = false;
      return const [];
    }
    try {
      final res = await http
          .get(endpoint, headers: _authHeaders())
          .timeout(const Duration(seconds: 2));
      if (res.statusCode == 401) {
        lastProbeReachable = true;
        setAuthToken(null);
        onUnauthorized?.call();
        return const [];
      }
      if (res.statusCode != 200) {
        lastProbeReachable = false;
        return const [];
      }
      final decoded = jsonDecode(res.body);
      if (decoded is Map<String, dynamic> && decoded['ok'] == true) {
        lastProbeReachable = true;
        final rawUrls = decoded['urls'];
        if (rawUrls is List) {
          detectedLanUrls = rawUrls.map((e) => e.toString()).toList();
          return detectedLanUrls;
        }
      }
    } catch (_) {
      lastProbeReachable = false;
    }
    return const [];
  }

  Future<bool> submitGuestQrOrder(Map<String, dynamic> qrOrder) async {
    final endpoint = _resolveEndpoint('/api/qr-order');
    if (endpoint == null) return false;
    try {
      final res = await http
          .post(
            endpoint,
            headers: const {'Content-Type': 'application/json'},
            body: jsonEncode(qrOrder),
          )
          .timeout(const Duration(seconds: 3));
      return res.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  Future<List<Map<String, dynamic>>> fetchPendingQrOrders() async {
    final endpoint = _resolveEndpoint('/api/qr-orders');
    if (endpoint == null || !hasAuthToken) return const [];
    try {
      final res = await http
          .get(endpoint, headers: _authHeaders())
          .timeout(const Duration(seconds: 2));
      if (res.statusCode == 401) {
        setAuthToken(null);
        onUnauthorized?.call();
        return const [];
      }
      if (res.statusCode != 200) return const [];
      final decoded = jsonDecode(res.body);
      if (decoded is Map && decoded['orders'] is List) {
        return (decoded['orders'] as List)
            .whereType<Map>()
            .map((m) => Map<String, dynamic>.from(m))
            .toList();
      }
    } catch (_) {}
    return const [];
  }

  Future<void> ackQrOrder(String id) async {
    final endpoint = _resolveEndpoint('/api/qr-orders/ack');
    if (endpoint == null || !hasAuthToken || id.isEmpty) return;
    try {
      await http
          .post(
            endpoint,
            headers: _authHeaders(jsonContent: true),
            body: jsonEncode({'id': id}),
          )
          .timeout(const Duration(seconds: 2));
    } catch (_) {}
  }

  Future<String?> uploadDishImage(Uint8List bytes, String filename) async {
    final endpoint = _resolveEndpoint('/api/upload-image');
    if (endpoint == null || !hasAuthToken) return null;
    try {
      final res = await http
          .post(
            endpoint,
            headers: _authHeaders(jsonContent: true),
            body: jsonEncode({
              'filename': filename,
              'bytesBase64': base64Encode(bytes),
            }),
          )
          .timeout(const Duration(seconds: 6));
      if (res.statusCode == 401) {
        setAuthToken(null);
        onUnauthorized?.call();
        return null;
      }
      if (res.statusCode != 200) return null;
      final decoded = jsonDecode(res.body);
      if (decoded is Map<String, dynamic> && decoded['ok'] == true) {
        return decoded['path']?.toString();
      }
    } catch (_) {
      return null;
    }
    return null;
  }
}
