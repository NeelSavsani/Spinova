import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:http/http.dart' as http;

/// Represents a single-use QR scan session synchronized via Cloud Firestore.
class QrSession {
  const QrSession({
    required this.token,
    required this.scanUrl,
    this.scanned = false,
  });

  final String token;
  final String scanUrl;
  final bool scanned;
}

/// Creates and monitors single-use QR scan sessions backed by Firebase
/// Firestore & Firebase Hosting (`spinova-app-9482`).
class QrSessionService {
  QrSessionService({
    http.Client? client,
    this.projectId = 'spinova-app-9482',
    this.hostingBaseUrl = 'https://spinova-app-9482.web.app',
  })  : _client = client ?? http.Client(),
        _ownsClient = client == null;

  final http.Client _client;
  final bool _ownsClient;
  final String projectId;
  final String hostingBaseUrl;

  static const String _tokenAlphabet =
      'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_-';

  /// Generates a URL-safe random token (`24` characters).
  String generateToken([math.Random? random]) {
    final math.Random rng = random ?? math.Random.secure();
    return List<String>.generate(
      24,
      (_) => _tokenAlphabet[rng.nextInt(_tokenAlphabet.length)],
    ).join();
  }

  Uri _collectionUri(String token) => Uri.https(
        'firestore.googleapis.com',
        '/v1/projects/$projectId/databases/(default)/documents/qr_sessions',
        <String, String>{'documentId': token},
      );

  Uri _documentUri(String token) => Uri.https(
        'firestore.googleapis.com',
        '/v1/projects/$projectId/databases/(default)/documents/qr_sessions/$token',
      );

  /// Creates a new unscanned QR session document in Firestore and returns its
  /// scannable Firebase Hosting URL.
  Future<QrSession> createSession() async {
    final String token = generateToken();
    final int nowMs = DateTime.now().millisecondsSinceEpoch;

    final http.Response response = await _client.post(
      _collectionUri(token),
      headers: const <String, String>{'Content-Type': 'application/json'},
      body: jsonEncode(<String, Object?>{
        'fields': <String, Object?>{
          'scanned': <String, Object?>{'booleanValue': false},
          'createdAt': <String, Object?>{'integerValue': '$nowMs'},
        },
      }),
    );

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception('Failed to create QR session (HTTP ${response.statusCode})');
    }

    return QrSession(
      token: token,
      scanUrl: '$hostingBaseUrl/scan?token=$token',
    );
  }

  /// Checks whether the QR session for [token] has been marked `scanned: true`.
  Future<bool> isSessionScanned(String token) async {
    final http.Response response = await _client.get(_documentUri(token));
    if (response.statusCode < 200 || response.statusCode >= 300) {
      return false;
    }
    final Object? decoded = jsonDecode(response.body);
    if (decoded is! Map<String, dynamic>) return false;
    final Object? fields = decoded['fields'];
    if (fields is! Map<String, dynamic>) return false;
    final Object? scannedField = fields['scanned'];
    if (scannedField is! Map<String, dynamic>) return false;
    return scannedField['booleanValue'] == true;
  }

  /// Polls Firestore until [token] is marked as scanned (`true`).
  Stream<bool> watchSessionScanned(
    String token, {
    Duration pollInterval = const Duration(milliseconds: 900),
  }) async* {
    while (true) {
      try {
        final bool scanned = await isSessionScanned(token);
        if (scanned) {
          yield true;
          return;
        }
      } catch (_) {
        // Ignore transient network errors and keep polling.
      }
      await Future<void>.delayed(pollInterval);
    }
  }

  void dispose() {
    if (_ownsClient) {
      _client.close();
    }
  }
}
