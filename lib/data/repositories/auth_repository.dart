import 'dart:convert';

import 'package:ballys_reservation_app/utils/device_id.dart';
import 'package:ballys_reservation_app/utils/storage_util.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';

import '../services/api_service.dart';
import '../services/crm_request_signer.dart';
import '../services/token_manager.dart';
import '../../models/user_model.dart';

class AuthRepository {
  final ApiService apiService;
  final FlutterSecureStorage storage;

  AuthRepository(this.apiService, this.storage);

  /// How long a login request may take. The HTTP calls have no timeout of
  /// their own, so a server that never answers left the login loader
  /// spinning for good.
  static const Duration _loginTimeout = Duration(seconds: 45);

  /// Fetches and stores a fresh access token from the current property's API.
  /// Returns an empty string when none could be had.
  ///
  /// Goes through [TokenManager]'s shared refresh rather than calling /Login
  /// itself. The server invalidates the previous token on every /Login, so a
  /// login running alongside a refresh some failing request had started could
  /// leave the invalidated token in storage, and every request after it failed
  /// with "session expired".
  Future<String> authenticate() async {
    try {
      final token = await TokenManager(storage)
          .refreshToken()
          .timeout(_loginTimeout);
      return token ?? '';
    } catch (_) {
      return '';
    }
  }

  Future<User> login(String text1, String text2) async {
    final packageInfo = await PackageInfo.fromPlatform();
      final currentVersion = packageInfo.version;
    final deviceId = await DeviceId.get();
      final spName = await StorageUtil.getStoredProcedureName();
  print(deviceId);
  print(spName);
    final response = await apiService.post('CommonExecute', {
      "HasReturnData": "T",
      "Parameters": [
        {
          "Para_Data": 90144,
          "Para_Direction": "Input",
          "Para_Lenth": 1,
          "Para_Name": "@Iid",
          "Para_Type": "int",
        },
        {
          "Para_Data": text1,
          "Para_Direction": "Input",
          "Para_Lenth": 100,
          "Para_Name": "@Text1",
          "Para_Type": "varchar",
        },
        {
          "Para_Data": text2,
          "Para_Direction": "Input",
          "Para_Lenth": 100,
          "Para_Name": "@Text2",
          "Para_Type": "varchar",
        },
        {
          "Para_Data": deviceId,
          "Para_Direction": "Input",
          "Para_Lenth": 100,
          "Para_Name": "@Text3",
          "Para_Type": "varchar",
        },
        {
          "Para_Data": "APP",
          "Para_Direction": "Input",
          "Para_Lenth": 100,
          "Para_Name": "@Text4",
          "Para_Type": "varchar",
        },
          {
          "Para_Data": currentVersion,
          "Para_Direction": "Input",
          "Para_Lenth": 100,
          "Para_Name": "@Text29",
          "Para_Type": "varchar",
        },

      ],
      "SpName": spName,
      "con": "1",
    }).timeout(
      _loginTimeout,
      onTimeout: () => throw Exception(
        'The server did not respond. Please check your connection and try again.',
      ),
    );
print("hellooo");
   print(response);

    if (response['CommonResult'] != null &&
        response['CommonResult']['Table'] is List &&
        response['CommonResult']['Table'].isNotEmpty) {
      final tableData = response['CommonResult']['Table'][0];

      if (tableData['LoginStatus'] == 'True') {
        return User(
          userName: tableData['Login_By'],
          uName: tableData['U_Name'],
          userLevel: tableData['User_Level'].toString(),
          salesCode: tableData['Sales_Code'].toString(),
          marketingCode: tableData['Marketing_Code'].toString(),
          // Ballys sends Coordinatorid when the user is a coordinator; it is
          // what the coordinator-request list is fetched by.
          coordinatorId: User.parseCoordinatorId(tableData),
          mobileNumber: tableData['Mobile'].toString(),
          memProfSH: tableData['Mem_Prof_SH'],
          giftApp: tableData['Gift_App'],
          resApp: tableData['R_App'],
          resChk: tableData['R_Chk'],
          otgiApp: tableData['G_App'],
          otgiChk: tableData['G_CHK'],
          bgApp: tableData['BG_APP'],
          bgChk: tableData['BG_CHK'],
          marketingP: User.parseMarketingP(tableData),
          transportApp: User.parseTransportApp(tableData),
        );
      } else {
        // Handle login failure cases
        final loginId = tableData['LoginID'];
        if (loginId != null && loginId.toString().isNotEmpty) {
          throw Exception(loginId); // Throws "Your account deleted" or other error message
        } else {
          throw Exception('Login failed: Invalid credentials');
        }
      }
    } else {
      throw Exception('Login failed: unexpected response structure');
    }
  }

  /// Iid 646 — asks the server whether this user's access is unrestricted.
  ///
  /// [code] is how the server identifies the user: AD001 is looked up by its
  /// sales code, every other user by their marketing code (see
  /// [StorageUtil.getAccessCheckCode]). A "True" ReturnSatetus means screens
  /// that gate on the marketing group should let the user through.
  Future<bool> fetchAccessStatus(String code, String userName) async {
    try {
      final deviceId = await DeviceId.get();
      final spName = await StorageUtil.getStoredProcedureName();
      final response = await apiService.post('CommonExecute', {
        "HasReturnData": "T",
        "Parameters": [
          {
            "Para_Data": 646,
            "Para_Direction": "Input",
            "Para_Lenth": 1,
            "Para_Name": "@Iid",
            "Para_Type": "int",
          },
          {
            "Para_Data": code,
            "Para_Direction": "Input",
            "Para_Lenth": 100,
            "Para_Name": "@Text1",
            "Para_Type": "varchar",
          },
          {
            "Para_Data": userName,
            "Para_Direction": "Input",
            "Para_Lenth": 100,
            "Para_Name": "@Text2",
            "Para_Type": "varchar",
          },
          {
            "Para_Data": deviceId,
            "Para_Direction": "Input",
            "Para_Lenth": 100,
            "Para_Name": "@Text30",
            "Para_Type": "varchar",
          },
        ],
        "SpName": spName,
        "con": "1",
      });

      print("Access status response: $response");

      if (response['CommonResult'] != null &&
          response['CommonResult']['Table'] is List &&
          response['CommonResult']['Table'].isNotEmpty) {
        final tableData = response['CommonResult']['Table'][0];
        return tableData['ReturnSatetus'].toString().trim().toLowerCase() ==
            'true';
      }

      return false;
    } catch (e) {
      print("Access status error: $e");
      return false;
    }
  }

  // Add this method to auth_repository.dart

// Future<bool> deleteAccount() async {
//   try {
//     final deviceId = await DeviceId.get();
//      final username = await StorageUtil.getUserName();
//      print( 'username delete account: $username');
//     final response = await apiService.post('CommonExecute', {
//       "HasReturnData": "T",
//       "Parameters": [
//         {
//           "Para_Data": 90145,
//           "Para_Direction": "Input",
//           "Para_Lenth": 1,
//           "Para_Name": "@Iid",
//           "Para_Type": "int",
//         },
//           {
//           "Para_Data": username,
//           "Para_Direction": "Input",
//           "Para_Lenth": 100,
//           "Para_Name": "@Text1",
//           "Para_Type": "varchar",
//         },
//         {
//           "Para_Data": deviceId,
//           "Para_Direction": "Input",
//           "Para_Lenth": 100,
//           "Para_Name": "@Text30",
//           "Para_Type": "varchar",
//         }
//       ],
//       "SpName": "sp_CRM_Common_API",
//       "con": "1",
//     });

//     print("Delete account response: $response");

//     // Check if deletion was successful
//     if (response['CommonResult'] != null &&
//         response['CommonResult']['Table'] is List &&
//         response['CommonResult']['Table'].isNotEmpty) {
//       final tableData = response['CommonResult']['Table'][0];
      
     
//       return tableData['is_active'] == 'true' || tableData['DeleteStatus'] == 'Success';
//     }
    
//     return false;
//   } catch (e) {
//     print("Delete account error: $e");
//     throw Exception('Failed to delete account: ${e.toString()}');
//   }
// }
// In auth_repository.dart - Replace the deleteAccount method with this:

Future<bool> deleteAccount() async {
  try {
    final deviceId = await DeviceId.get();
    final username = await StorageUtil.getUserName();
    print('username delete account: $username');
     final spName = await StorageUtil.getStoredProcedureName();
    final response = await apiService.post('CommonExecute', {
      "HasReturnData": "T",
      "Parameters": [
        {
          "Para_Data": 90145,
          "Para_Direction": "Input",
          "Para_Lenth": 1,
          "Para_Name": "@Iid",
          "Para_Type": "int",
        },
        {
          "Para_Data": username,
          "Para_Direction": "Input",
          "Para_Lenth": 100,
          "Para_Name": "@Text1",
          "Para_Type": "varchar",
        },
        {
          "Para_Data": deviceId,
          "Para_Direction": "Input",
          "Para_Lenth": 100,
          "Para_Name": "@Text30",
          "Para_Type": "varchar",
        }
      ],
      "SpName": spName,
      "con": "1",
    });

    print("Delete account response: $response");

    // Check if the response structure is valid
    if (response['CommonResult'] != null &&
        response['CommonResult']['Table'] is List &&
        response['CommonResult']['Table'].isNotEmpty) {
      final tableData = response['CommonResult']['Table'][0];
      
      print("Table data: $tableData");
      print("is_active value: ${tableData['is_active']}, type: ${tableData['is_active'].runtimeType}");
      
      // Based on your API response, is_active: true means deletion was successful
      // This seems counterintuitive but matches your API design
      if (tableData.containsKey('is_active')) {
        final isActive = tableData['is_active'];
        // Return true if is_active is true (indicating successful deletion)
        return isActive == true || isActive == 'true';
      }
      
      // Fallback check for DeleteStatus
      if (tableData.containsKey('DeleteStatus')) {
        return tableData['DeleteStatus'] == 'Success';
      }
      
      // If neither field exists but we got a response, consider it successful
      return true;
    }
    
    // If response structure is invalid, return false
    print("Invalid response structure");
    return false;
  } catch (e) {
    print("Delete account error: $e");
    // Return false instead of throwing to allow proper error handling
    return false;
  }
}
/// The Ballys Colombo CRM API. WhatsApp OTPs go through it whatever the
/// current location is.
static const String _colomboCrmBaseUrl =
    'https://api.myanalytics.lk/api/Ballys/CRM';

/// Colombo token used only for WhatsApp OTPs sent from another location.
/// Held in memory, never in storage, where it would replace the current
/// location's own token.
static String? _otpColomboToken;
static DateTime? _otpColomboTokenExpiry;

Future<bool> sendOtpWhatsApp(String mobileNumber, String otp) async {
  try {
    print("hello $mobileNumber");
    final uri = Uri.parse('$_colomboCrmBaseUrl/send-whatsapp');
    // Encoded once: the signature hashes these exact bytes.
    final body = jsonEncode({
      "Mobile_No": mobileNumber,
      "OTP": otp,
    });

    // Always the Colombo server, so always signed — with a fresh nonce on
    // every send, the retry included.
    Future<http.Response> send(String? token) => http.post(
      uri,
      headers: {
        'Content-Type': 'application/json',
        if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
        ...CrmRequestSigner.sign('POST', uri, body),
      },
      body: body,
    ).timeout(const Duration(seconds: 10));

    // Colombo wants a bearer token on everything but Login. On a Colombo
    // session that is the session's own token; any other location's token is
    // for its own server, so a separate Colombo login supplies one.
    final isColombo = await CrmRequestSigner.isRequired();
    final tokens = TokenManager(storage);

    String? token;
    if (isColombo) {
      token = await tokens.getAccessToken();
      if (token == null || token.isEmpty) token = await tokens.refreshToken();
    } else {
      token = await _colomboOtpToken();
    }

    var response = await send(token);
    if (response.statusCode == 401 &&
        CrmRequestSigner.rejectionMessage(response) == null) {
      final fresh = isColombo
          ? await tokens.refreshAfterFailure(token)
          : await _colomboOtpToken(forceRefresh: true);
      if (fresh != null && fresh.isNotEmpty) response = await send(fresh);
    }
    print('WhatsApp OTP response: ${response.statusCode} ${response.body}');
    return response.statusCode >= 200 && response.statusCode < 300;
  } catch (e) {
    print('WhatsApp OTP send error: $e');
    return false;
  }
}

/// A Colombo bearer token for sending WhatsApp OTPs from a non-Colombo
/// location. Reused until shortly before it expires; [forceRefresh] logs in
/// again, for when the server refused the cached one. Null when no token
/// could be had.
Future<String?> _colomboOtpToken({bool forceRefresh = false}) async {
  final cached = _otpColomboToken;
  final expiry = _otpColomboTokenExpiry;
  if (!forceRefresh &&
      cached != null &&
      expiry != null &&
      DateTime.now().isBefore(expiry)) {
    return cached;
  }

  _otpColomboToken = null;
  _otpColomboTokenExpiry = null;

  final uri = Uri.parse('$_colomboCrmBaseUrl/Login');
  final body = TokenManager.loginBody;
  final response = await http.post(
    uri,
    headers: {
      'Content-Type': 'application/json',
      ...CrmRequestSigner.sign('POST', uri, body),
    },
    body: body,
  ).timeout(const Duration(seconds: 10));

  if (response.statusCode != 200) {
    print('Colombo login for WhatsApp OTP failed: '
        '${response.statusCode} ${response.body}');
    return null;
  }

  final data = jsonDecode(response.body);
  final tokenData = data is Map ? data['Token'] : null;
  final token = tokenData is Map ? tokenData['access_token'] as String? : null;
  if (token == null || token.isEmpty) return null;

  // expires_in is in seconds (3600 today). Drop it a minute early so a token
  // about to lapse is not sent.
  final expiresIn = tokenData['expires_in'];
  final lifetime = expiresIn is num ? expiresIn.toInt() : 3600;
  _otpColomboToken = token;
  _otpColomboTokenExpiry =
      DateTime.now().add(Duration(seconds: lifetime > 60 ? lifetime - 60 : 0));
  return token;
}
}