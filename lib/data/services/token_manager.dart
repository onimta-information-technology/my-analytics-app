import 'dart:async';
import 'dart:convert';
import 'package:ballys_reservation_app/core/exceptions.dart';
import 'package:ballys_reservation_app/data/services/crm_request_signer.dart';
import 'package:ballys_reservation_app/utils/storage_util.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

/// Manages access token storage, retrieval, and refresh.
class TokenManager {
  final FlutterSecureStorage _storage;

  /// The refresh currently in flight, shared by every [TokenManager].
  ///
  /// Static on purpose: each repository builds its own ApiService (and so its
  /// own TokenManager). With a per-instance lock, the burst of requests a
  /// screen fires after the token expires each called /Login on their own —
  /// every new login invalidated the token the previous one had just stored,
  /// the retries failed with it, and the user was logged out.
  static Future<String?>? _inFlight;

  static const _accessTokenKey = 'access_token';

  /// JSON body of the `/Login` request that issues API tokens.
  static String get loginBody => jsonEncode({
        'UserName': 'BaLlY\$#Crm619',
        'PassWord': 'cRm_0987_@bL',
      });

  TokenManager(this._storage);

  /// Returns the stored access token, or null if absent.
  Future<String?> getAccessToken() => _storage.read(key: _accessTokenKey);

  /// Clears the stored access token.
  Future<void> clearAccessToken() => _storage.delete(key: _accessTokenKey);

  /// Returns a token to retry with after [failedToken] was rejected.
  ///
  /// If another request already replaced [failedToken] while this one was in
  /// flight, that newer token is reused instead of logging in again.
  Future<String?> refreshAfterFailure(String? failedToken) async {
    final current = await getAccessToken();
    if (current != null && current.isNotEmpty && current != failedToken) {
      return current;
    }
    return refreshToken();
  }

  /// Obtains a fresh access token from the auth endpoint, stores it in place
  /// of the old one and returns it. Concurrent callers share one request.
  ///
  /// Returns null only when the server rejected the credentials — the caller
  /// should log out. A network or server failure throws [NetworkException] /
  /// [ServerException] instead, so a blip does not end the session.
  Future<String?> refreshToken() {
    return _inFlight ??= _doRefresh().whenComplete(() => _inFlight = null);
  }

  Future<String?> _doRefresh() async {
    final baseUrl = await StorageUtil.getCurrentApiUrl() ?? '';
    // The device config is gone — the splash re-fetches it on next launch.
    if (baseUrl.isEmpty) throw MissingApiUrlException();

    final uri = Uri.parse('$baseUrl/Login');
    // Encoded once: the Ballys Colombo signature hashes these exact bytes.
    final body = loginBody;

    final http.Response response;
    try {
      response = await http.post(
        uri,
        headers: {
          'Content-Type': 'application/json',
          // Ballys Colombo only; empty for every other location.
          ...await CrmRequestSigner.headersFor('POST', uri, body),
        },
        body: body,
      );
    } catch (e) {
      throw NetworkException('Could not refresh session: $e');
    }
    print('API response for Login (token refresh): ${response.statusCode} ${response.body}');

    // Ballys Colombo: the request itself was refused (signature, clock skew,
    // or Login's 10-a-minute rate limit), not the credentials. Returning null
    // would log the user out, so throw and let them retry instead.
    final hmacRejection = CrmRequestSigner.rejectionMessage(response);
    if (hmacRejection != null) {
      throw ApiException(
        'Request rejected by server: $hmacRejection',
        statusCode: response.statusCode,
      );
    }
    if (response.statusCode == 429 && await CrmRequestSigner.isRequired()) {
      throw ApiException(
        'Too many login attempts. Please wait a minute and try again.',
        statusCode: 429,
      );
    }

    if (response.statusCode >= 500) {
      throw ServerException(
        response.reasonPhrase ?? 'Server error',
        response.statusCode,
      );
    }

    if (response.statusCode == 200) {
      try {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        final token = data['Token']?['access_token'] as String?;
        if (token != null && token.isNotEmpty) {
          await _storage.write(key: _accessTokenKey, value: token);
          return token;
        }
      } catch (_) {}
    }

    return null;
  }
}
