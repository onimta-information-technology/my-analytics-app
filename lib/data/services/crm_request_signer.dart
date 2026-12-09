import 'dart:convert';
import 'dart:math';

import 'package:ballys_reservation_app/core/crm_api_credentials.dart';
import 'package:ballys_reservation_app/utils/storage_util.dart';
import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;

/// API-key + HMAC request signing for the Ballys Colombo production CRM API.
///
/// Only the `BALLYS_COLOMBO` location's server checks these headers; for every
/// other location [headersFor] returns nothing, so their requests go out
/// exactly as before.
///
/// Each signed request carries `X-Api-Key`, `X-Timestamp`, `X-Nonce` and
/// `X-Signature`, where the signature is the lowercase hex
/// HMAC-SHA256(secret, canonical) of these six lines joined with `\n`:
///
///     METHOD
///     PATH          /api/Ballys/CRM/Login (percent-encoded, as sent)
///     QUERY         "?a=b" as sent, or "" when there is none
///     TIMESTAMP     same value as X-Timestamp
///     NONCE         same value as X-Nonce
///     BODY_SHA256   lowercase hex SHA-256 of the exact body, or ""
class CrmRequestSigner {
  CrmRequestSigner._();

  /// The location whose API requires signed requests.
  static const String signedLocationCode = 'BALLYS_COLOMBO';

  /// Messages the server's HMAC filter answers with when it refuses a request.
  /// None of them means the bearer token is bad, so they must not trigger a
  /// token refresh or a logout.
  static const List<String> _rejectionMessages = [
    'Invalid API key',
    'Missing HMAC headers',
    'Bad timestamp',
    'Request timestamp outside allowed skew',
    'Replay detected',
    'Bad signature',
  ];

  static final Random _random = Random.secure();

  /// True when the current location is Ballys Colombo.
  static Future<bool> isRequired() async {
    final location = await StorageUtil.getCurrentLocation();
    return location?.code.trim().toUpperCase() == signedLocationCode;
  }

  /// The signing headers for a [method] request to [uri] carrying [body]
  /// (the exact string that will be sent; empty for none), or an empty map
  /// when the current location does not need them.
  ///
  /// Call once per send: every call makes a new nonce and timestamp, and the
  /// server refuses a nonce it has seen before.
  static Future<Map<String, String>> headersFor(
    String method,
    Uri uri, [
    String body = '',
  ]) async {
    if (!await isRequired()) return const {};
    return sign(method, uri, body);
  }

  /// Builds the signing headers unconditionally. See [headersFor].
  static Map<String, String> sign(String method, Uri uri, [String body = '']) {
    final timestamp = _timestamp();
    final nonce = _nonce();
    // dart:io writes the request line as `uri.path` + `?uri.query`, already
    // percent-encoded (a space in "BM 42193" goes out as %20) — and that raw
    // form is what the server signs, so these must be used as they are.
    final path = uri.path.isEmpty ? '/' : uri.path;
    final query = uri.query.isEmpty ? '' : '?${uri.query}';
    final bodyHash = body.isEmpty
        ? ''
        : sha256.convert(utf8.encode(body)).toString();

    final canonical = [
      method.toUpperCase(),
      path,
      query,
      timestamp,
      nonce,
      bodyHash,
    ].join('\n');
    final signature = Hmac(
      sha256,
      utf8.encode(CrmApiCredentials.hmacSecret),
    ).convert(utf8.encode(canonical)).toString();

    return {
      'X-Api-Key': CrmApiCredentials.apiKey,
      'X-Timestamp': timestamp,
      'X-Nonce': nonce,
      'X-Signature': signature,
    };
  }

  /// The server's message when its HMAC filter refused [response], or null
  /// when it did not.
  static String? rejectionMessage(http.Response response) {
    if (response.statusCode < 400) return null;
    for (final message in _rejectionMessages) {
      if (response.body.contains(message)) return message;
    }
    return null;
  }

  /// Current UTC time as ISO-8601 with milliseconds, e.g.
  /// `2026-12-02T17:21:19.738Z`. Dart's own toIso8601String adds microseconds,
  /// which the server's parser does not expect, so they are dropped first.
  static String _timestamp() {
    final now = DateTime.now().toUtc();
    return DateTime.fromMillisecondsSinceEpoch(
      now.millisecondsSinceEpoch,
      isUtc: true,
    ).toIso8601String();
  }

  /// 32 random hex characters — a GUID's worth, without dashes.
  static String _nonce() {
    final buffer = StringBuffer();
    for (var i = 0; i < 16; i++) {
      buffer.write(_random.nextInt(256).toRadixString(16).padLeft(2, '0'));
    }
    return buffer.toString();
  }
}
