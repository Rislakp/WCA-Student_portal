import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:student_frontend/core/constants/api_constants.dart';
import 'package:student_frontend/core/errors/session_expired_exception.dart';
import 'package:student_frontend/core/utils/network_diagnostics.dart';
import 'package:student_frontend/models/auth_model.dart';
import 'package:student_frontend/services/auth_storage.dart';
import 'package:student_frontend/services/authenticated_http_client.dart';
import 'package:student_frontend/widgets/dashboard/appbar.dart';

/// Authentication Service managing student and admin login, registration,
/// session persistence with Hive, and token storage in SharedPreferences.
class AuthService {
  AuthService({http.Client? client}) : _client = client;

  final http.Client? _client;
  http.Client get _httpClient => _client ?? AuthenticatedHttpClient.instance;

  /// Render instances can need tens of seconds to wake after inactivity.
  static const Duration loginRequestTimeout = Duration(seconds: 60);
  static const String _authTokenKey = 'auth_token';
  static const String _refreshTokenKey = 'refresh_token';
  static const String _userRoleKey = 'user_role';
  static const String _userDataKey = 'user_data';
  static const String _lastLoginTimestampKey = 'last_login_timestamp';

  static const String defaultAccountRemovedMessage =
      'Your student account has been removed by the administrator. Please contact support or sign in with another account.';

  static const String unaniAccountBlockedMessage =
      'This is a Unani student account. Please log in through the Unani portal.';

  static final GlobalKey<NavigatorState> navigatorKey =
      GlobalKey<NavigatorState>();
  static bool isLoginScreenActive = false;
  static String? _pendingAuthNotice;
  static Future<void>? _inFlightForcedLogout;
  static bool _isRedirectingToLogin = false;

  static void setPendingAuthNotice(String message) {
    final trimmed = message.trim();
    if (trimmed.isNotEmpty) {
      _pendingAuthNotice = trimmed;
    }
  }

  static String? get pendingAuthNotice => _pendingAuthNotice;

  static void clearPendingAuthNotice() {
    _pendingAuthNotice = null;
  }

  static String? consumePendingAuthNotice() {
    final msg = _pendingAuthNotice;
    _pendingAuthNotice = null;
    return msg;
  }

  @visibleForTesting
  static void resetSessionGuards() {
    isLoginScreenActive = false;
    _pendingAuthNotice = null;
    _inFlightForcedLogout = null;
    _isRedirectingToLogin = false;
  }

  /// Parses an HTTP 401/403 response body for the backend `'ACCOUNT_REMOVED'` code.
  static SessionExpiredException? parseAccountRemovedError(
    int statusCode,
    String body,
  ) {
    if (statusCode != 401 && statusCode != 403) return null;
    if (body.trim().isEmpty) return null;
    try {
      final decoded = json.decode(body);
      if (decoded is! Map) return null;
      final rawCode = (decoded['code'] ??
              decoded['errorCode'] ??
              (decoded['data'] is Map ? decoded['data']['code'] : null) ??
              '')
          .toString()
          .trim()
          .toUpperCase();
      if (rawCode != 'ACCOUNT_REMOVED') return null;

      final serverMsg =
          (decoded['message'] ?? decoded['error'] ?? decoded['msg'] ?? '')
              .toString()
              .trim();
      return SessionExpiredException(
        serverMsg.isNotEmpty ? serverMsg : defaultAccountRemovedMessage,
        'ACCOUNT_REMOVED',
      );
    } catch (_) {
      return null;
    }
  }
  /// Returns true when a login or profile payload identifies a Unani student account.
  static bool isUnaniAuthPayload(
    Map<String, dynamic> responseData, {
    UserModel? userModel,
  }) {
    if (userModel != null && userModel.isUnaniStudent) {
      return true;
    }

    bool mapHasUnaniMarker(Map<dynamic, dynamic> map) {
      if (map['isUnani'] == true ||
          map['is_unani'] == true ||
          map['isUnaniStudent'] == true) {
        return true;
      }
      for (final key in const [
        'course',
        'courseId',
        'course_id',
        'registeredCourseId',
        'courseRef',
        'enrolledCourse',
        'preferredCourse',
        'preferred_course',
        'program',
        'stream',
        'section',
        'department',
        'category',
        'courseType',
      ]) {
        final raw = map[key]?.toString().trim().toLowerCase() ?? '';
        if (raw.contains('unani') || raw == 'crs-000056') return true;
      }
      for (final listKey in const ['courseIds', 'registeredCourseIds']) {
        final listVal = map[listKey];
        if (listVal is List) {
          for (final item in listVal) {
            final lower = item?.toString().trim().toLowerCase() ?? '';
            if (lower.contains('unani') || lower == 'crs-000056') return true;
          }
        }
      }
      return false;
    }

    if (mapHasUnaniMarker(responseData)) return true;
    for (final nestedKey in const ['user', 'student', 'profile', 'data']) {
      final nested = responseData[nestedKey];
      if (nested is Map) {
        if (mapHasUnaniMarker(nested)) return true;
        for (final subKey in const ['user', 'student', 'profile']) {
          final sub = nested[subKey];
          if (sub is Map && mapHasUnaniMarker(sub)) return true;
        }
      }
    }
    return false;
  }

  /// Internal core login implementation
  Future<Map<String, dynamic>> _performLogin({
    required String endpointUrl,
    required String emailOrUsername,
    required String password,
    String? expectedRole,
  }) async {
    final Uri url = Uri.parse(endpointUrl);

    try {
      final localClient = _client;
      final loginRequest = localClient != null
          ? localClient.post(
              url,
              headers: {
                'Content-Type': 'application/json',
                'Accept': 'application/json',
              },
              body: json.encode({
                'email': emailOrUsername.trim(),
                'username': emailOrUsername.trim(),
                'password': password,
              }),
            )
          : http.post(
              url,
              headers: {
                'Content-Type': 'application/json',
                'Accept': 'application/json',
              },
              body: json.encode({
                'email': emailOrUsername.trim(),
                'username': emailOrUsername.trim(),
                'password': password,
              }),
            );
      final response = await loginRequest.timeout(loginRequestTimeout);

      dynamic decoded;
      try {
        decoded = json.decode(response.body);
      } catch (_) {
        decoded = null;
      }

      final Map<String, dynamic> responseData =
          decoded is Map<String, dynamic> ? decoded : {};

      final bool isSuccessStatus =
          response.statusCode == 200 || response.statusCode == 201;
      final bool isSuccessFlag =
          responseData['success'] == true || responseData['success'] == null;

      debugPrint('==================================================');
      debugPrint('[AUTH - DEBUG LOGIN RAW RESPONSE]');
      debugPrint('Status Code: ${response.statusCode}');
      debugPrint('Response Body: ${response.body}');
      debugPrint('==================================================');

      if (isSuccessStatus && isSuccessFlag) {
        clearPendingAuthNotice();
        final String? token = responseData['token'] ??
            responseData['accessToken'] ??
            responseData['data']?['token'] ??
            responseData['data']?['accessToken'];

        final String? refreshToken = responseData['refreshToken'] ??
            responseData['data']?['refreshToken'];

        final dynamic userObj = responseData['user'] ??
            responseData['data']?['user'] ??
            responseData['data'] ??
            responseData['student'];

        String? studentId;
        String? role;

        if (responseData['studentId'] != null) {
          studentId = responseData['studentId'].toString();
        } else if (responseData['data']?['studentId'] != null) {
          studentId = responseData['data']['studentId'].toString();
        } else if (userObj is Map) {
          studentId = userObj['studentId']?.toString() ??
              userObj['_id']?.toString() ??
              userObj['id']?.toString();
          role = userObj['role']?.toString();
        }

        role ??= responseData['role']?.toString() ??
            responseData['data']?['role']?.toString() ??
            'student';

        role = role.toLowerCase().trim();

        if (token == null || token.isEmpty) {
          throw Exception('Token not found in login response.');
        }

        // Role verification if expectedRole was specified
        if (expectedRole != null) {
          final cleanExpected = expectedRole.toLowerCase().trim();
          if (cleanExpected == 'admin' &&
              (role != 'admin' && role != 'superadmin')) {
            throw Exception('Access denied: Admin privileges required.');
          } else if (cleanExpected == 'student' && role != 'student') {
            throw Exception('Invalid role: Student access only.');
          }
        }

        // Parse approval status from userObj or responseData
        UserModel? userModel;
        if (userObj != null) {
          final Map<String, dynamic> uMap = userObj is Map
              ? Map<String, dynamic>.from(userObj)
              : (userObj is String
                  ? (jsonDecode(userObj) is Map
                      ? Map<String, dynamic>.from(jsonDecode(userObj))
                      : {})
                  : {});
          if (uMap.isNotEmpty) {
            userModel = UserModel.fromJson(uMap);
          }
        }

        // Block Unani student accounts from logging into the WCA Student Portal
        if ((expectedRole == null || expectedRole.toLowerCase().trim() == 'student') &&
            role == 'student' &&
            isUnaniAuthPayload(responseData, userModel: userModel)) {
          await _clearLocalSessionStorage();
          throw Exception(unaniAccountBlockedMessage);
        }

        final String rawRespStatus = (userModel?.accountStatus ??
                responseData['accountStatus'] ??
                responseData['status'] ??
                responseData['approvalStatus'] ??
                '')
            .toString()
            .toLowerCase()
            .trim();

        // Check if account status is Rejected -> Block login completely and clear tokens
        if (rawRespStatus == 'rejected' || userModel?.isRejected == true) {
          await logout();
          throw Exception(
              'Your account has been rejected by the admin. You cannot log in.');
        }

        final bool isApproved = userModel?.checkIsApproved ??
            responseData['isApproved'] == true ||
                responseData['approved'] == true ||
                rawRespStatus == 'approved' ||
                rawRespStatus == 'active' ||
                role == 'admin' ||
                role == 'superadmin';

        final String accountStatus = userModel?.accountStatus ??
            (responseData['accountStatus'] ??
                    responseData['status'] ??
                    (isApproved ? 'active' : 'pending'))
                .toString();

        // ========================================================
        // RECORD LOGIN TIMESTAMP
        // ========================================================
        final DateTime now = DateTime.now();
        final String loginTimestamp = now.toIso8601String();

        // ========================================================
        // SAVE SESSION DATA LOCALLY USING HIVE & SHAREDPREFERENCES
        // ========================================================
        final sessionData = <String, dynamic>{
          'token': token,
          if (refreshToken != null && refreshToken.isNotEmpty)
            'refreshToken': refreshToken,
          'role': role,
          'isLoggedIn': true,
          'userEmail': emailOrUsername,
          'loginTimestamp': loginTimestamp,
          'isApproved': isApproved,
          'accountStatus': accountStatus,
        };
        if (studentId != null && studentId.isNotEmpty) {
          sessionData['studentId'] = studentId;
        }
        if (userObj != null) {
          sessionData['user'] =
              userObj is String ? userObj : jsonEncode(userObj);
        }
        await AuthStorage.writeAll(sessionData);

        // Save to SharedPreferences
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(_authTokenKey, token);
        if (refreshToken != null && refreshToken.isNotEmpty) {
          await prefs.setString(_refreshTokenKey, refreshToken);
        }
        await prefs.setString(_userRoleKey, role);
        await prefs.setString(_lastLoginTimestampKey, loginTimestamp);
        await prefs.setBool('isApproved', isApproved);
        await prefs.setString('accountStatus', accountStatus);

        if (userObj != null) {
          await prefs.setString(
            _userDataKey,
            userObj is String ? userObj : jsonEncode(userObj),
          );
        }

        debugPrint('[COURSE DEBUG] Login courseIds: ${userModel?.enrolledCourseIds ?? const <String>[]}');

        debugPrint(
          'AuthService: Login successful for role "$role". Approved: $isApproved ($accountStatus)',
        );

        return {
          'token': token,
          'accessToken': token,
          'refreshToken': refreshToken,
          'studentId': studentId,
          'role': role,
          'user': userObj,
          'userModel': userModel,
          'isApproved': isApproved,
          'accountStatus': accountStatus,
          'loginTimestamp': loginTimestamp,
          'loginDateTime': now,
          'raw': responseData,
        };
      } else {
        // Check specifically for removed/deleted student account before generic errors
        final removed =
            parseAccountRemovedError(response.statusCode, response.body);
        if (removed != null) {
          await _clearLocalSessionStorage();
          throw removed;
        }

        // Handle Error status codes (401 Unauthorized, 403 Forbidden, 400, 500)
        String errorMessage;
        if (responseData['message'] != null &&
            responseData['message'].toString().isNotEmpty) {
          errorMessage = responseData['message'].toString();
        } else if (responseData['error'] != null &&
            responseData['error'].toString().isNotEmpty) {
          errorMessage = responseData['error'].toString();
        } else if (responseData['msg'] != null &&
            responseData['msg'].toString().isNotEmpty) {
          errorMessage = responseData['msg'].toString();
        } else if (response.statusCode == 401) {
          errorMessage = 'Invalid email or password';
        } else if (response.statusCode == 403) {
          errorMessage =
              'Your account has been rejected by the admin. You cannot log in.';
        } else if (response.statusCode == 504 ||
            response.statusCode == 502 ||
            response.statusCode == 503) {
          errorMessage =
              'The server gateway is warming up and took longer than expected to respond. Please try logging in again in a moment.';
        } else {
          errorMessage =
              'Login failed (Status ${response.statusCode}). Please check your credentials.';
        }

        final rawCode = (responseData['code'] ??
                responseData['errorCode'] ??
                (responseData['data'] is Map
                    ? responseData['data']['code']
                    : null) ??
                '')
            .toString()
            .trim()
            .toUpperCase();
        if (rawCode == 'UNANI_PORTAL_ONLY') {
          await _clearLocalSessionStorage();
          throw Exception(
            errorMessage.trim().isNotEmpty
                ? errorMessage
                : unaniAccountBlockedMessage,
          );
        }

        if (response.statusCode == 403 &&
            (errorMessage.toLowerCase().contains('role') ||
                errorMessage.toLowerCase().contains('student access'))) {
          errorMessage = 'Access denied: Student access only.';
        }

        throw Exception(errorMessage);
      }
    } on TimeoutException {
      throw Exception(
        'The server is taking longer than usual to start. Please try again in a moment.',
      );
    } on http.ClientException catch (e) {
      if (e.message.contains('Failed to fetch') ||
          e.message.contains('localhost') ||
          e.message.contains('SocketException')) {
        throw http.ClientException(
            'Unable to reach the server. Please check your internet connection.');
      }
      throw http.ClientException(
          'Unable to reach the server. Please check your internet connection.');
    } on FormatException {
      throw Exception('Invalid response format received from server.');
    } catch (e) {
      debugPrint('AuthService login error: $e');
      if (e is Exception || e is http.ClientException) rethrow;
      throw Exception(e.toString());
    }
  }

  /// Performs Student Login using HTTP POST to [ApiConstants.login] (/api/auth/login).
  Future<Map<String, dynamic>> loginStudent({
    required String email,
    required String password,
  }) async {
    return await _performLogin(
      endpointUrl: ApiConstants.studentLogin,
      emailOrUsername: email,
      password: password,
      expectedRole: 'student',
    );
  }

  /// Performs Admin Login using HTTP POST to [ApiConstants.adminLogin].
  Future<Map<String, dynamic>> loginAdmin({
    required String email,
    required String password,
  }) async {
    return await _performLogin(
      endpointUrl: ApiConstants.adminLogin,
      emailOrUsername: email,
      password: password,
      expectedRole: 'admin',
    );
  }

  /// Universal Login: Authenticates user and returns role from backend database.
  Future<Map<String, dynamic>> login({
    required String email,
    required String password,
  }) async {
    return await _performLogin(
      endpointUrl: ApiConstants.login,
      emailOrUsername: email,
      password: password,
    );
  }

  /// Performs Student Registration using HTTP POST request.
  Future<Map<String, dynamic>> registerStudent({
    required String name,
    required String email,
    required String password,
    required String dateOfBirth,
    required String contactNumber,
    required String qualification,
    String? customQualification,
    String? preferredCourse,
    String? collegeName,
  }) async {
    final Uri url = Uri.parse(ApiConstants.register);

    final Map<String, dynamic> requestBody = {
      'name': name,
      'email': email,
      'password': password,
      'dateOfBirth': dateOfBirth,
      'contactNumber': contactNumber,
      'qualification': (qualification == 'Other' &&
              customQualification != null &&
              customQualification.isNotEmpty)
          ? customQualification
          : qualification,
      if (customQualification != null && customQualification.isNotEmpty)
        'customQualification': customQualification,
      if (preferredCourse != null && preferredCourse.isNotEmpty)
        'preferredCourse': preferredCourse,
      if (collegeName != null && collegeName.isNotEmpty)
        'collegeName': collegeName,
      if (collegeName != null && collegeName.isNotEmpty)
        'college_name': collegeName,
    };

    try {
      final response = await http.post(
        url,
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
        body: json.encode(requestBody),
      );

      dynamic decoded;
      try {
        decoded = json.decode(response.body);
      } catch (_) {
        decoded = null;
      }

      final Map<String, dynamic> responseData =
          decoded is Map<String, dynamic> ? decoded : {};

      final bool isSuccessStatus =
          response.statusCode == 201 || response.statusCode == 200;
      final bool isSuccessFlag =
          responseData['success'] == true || responseData['success'] == null;

      if (isSuccessStatus && isSuccessFlag) {
        clearPendingAuthNotice();
        final String? token = responseData['token'] ??
            responseData['accessToken'] ??
            responseData['data']?['token'] ??
            responseData['data']?['accessToken'];
        final String? refreshToken = responseData['refreshToken'] ??
            responseData['data']?['refreshToken'];
        final dynamic userObj = responseData['user'] ??
            responseData['data']?['user'] ??
            responseData['student'] ??
            responseData['data'];

        String? studentId;
        if (responseData['studentId'] != null) {
          studentId = responseData['studentId'].toString();
        } else if (responseData['data']?['studentId'] != null) {
          studentId = responseData['data']['studentId'].toString();
        } else if (userObj is Map) {
          studentId = userObj['studentId']?.toString() ??
              userObj['_id']?.toString() ??
              userObj['id']?.toString();
        }

        UserModel? userModel;
        if (userObj != null) {
          final Map<String, dynamic> uMap = userObj is Map
              ? Map<String, dynamic>.from(userObj)
              : (userObj is String
                  ? (jsonDecode(userObj) is Map
                      ? Map<String, dynamic>.from(jsonDecode(userObj))
                      : {})
                  : {});
          if (uMap.isNotEmpty) {
            userModel = UserModel.fromJson(uMap);
          }
        }

        final bool isApproved = userModel?.checkIsApproved ??
            responseData['isApproved'] == true ||
                responseData['approved'] == true ||
                responseData['accountStatus'] == 'approved';

        final String accountStatus = userModel?.accountStatus ??
            (responseData['accountStatus'] ??
                    responseData['status'] ??
                    (isApproved ? 'approved' : 'pending'))
                .toString();

        // Save token and user data locally (Hive & SharedPreferences)
        final sessionData = <String, dynamic>{};
        if (token != null && token.isNotEmpty) {
          sessionData['token'] = token;
          if (refreshToken != null && refreshToken.isNotEmpty) {
            sessionData['refreshToken'] = refreshToken;
          }
          sessionData['role'] = 'student';
          sessionData['isLoggedIn'] = true;
          await saveTokens(accessToken: token, refreshToken: refreshToken);
        }

        sessionData['isApproved'] = isApproved;
        sessionData['accountStatus'] = accountStatus;

        if (studentId != null && studentId.isNotEmpty) {
          sessionData['studentId'] = studentId;
        }

        if (userObj != null) {
          sessionData['user'] =
              userObj is String ? userObj : jsonEncode(userObj);
        }
        await AuthStorage.writeAll(sessionData);

        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(_userRoleKey, 'student');
        await prefs.setBool('isApproved', isApproved);
        await prefs.setString('accountStatus', accountStatus);

        return responseData;
      } else {
        String errorMessage;
        if (responseData['errors'] is List &&
            (responseData['errors'] as List).isNotEmpty) {
          final List<String> errorsList = (responseData['errors'] as List)
              .map((e) => e.toString())
              .toList();
          errorMessage = errorsList.join('\n');
        } else if (responseData['message'] != null &&
            responseData['message'].toString().isNotEmpty) {
          errorMessage = responseData['message'].toString();
        } else if (responseData['error'] != null &&
            responseData['error'].toString().isNotEmpty) {
          errorMessage = responseData['error'].toString();
        } else if (responseData['msg'] != null &&
            responseData['msg'].toString().isNotEmpty) {
          errorMessage = responseData['msg'].toString();
        } else {
          errorMessage =
              'Registration failed (Status ${response.statusCode}). Please try again.';
        }
        throw Exception(errorMessage);
      }
    } on http.ClientException catch (e) {
      if (e.message.contains('Failed to fetch') ||
          e.message.contains('localhost') ||
          e.message.contains('SocketException')) {
        throw http.ClientException(
            'Unable to reach the server. Please check your internet connection.');
      }
      throw http.ClientException(
          'Unable to reach the server. Please check your internet connection.');
    } on FormatException {
      throw Exception('Invalid response format received from server.');
    } catch (e) {
      debugPrint('AuthService.registerStudent error: $e');
      if (e is Exception || e is http.ClientException) rethrow;
      throw Exception(e.toString());
    }
  }

  /// Performs user registration / signup for Map input.
  Future<String> signup(Map<String, dynamic> userData) async {
    final String name = userData['name']?.toString() ?? '';
    final String email = userData['email']?.toString() ?? '';
    final String password = userData['password']?.toString() ?? '';
    final String dateOfBirth =
        (userData['dateOfBirth'] ?? userData['dob'])?.toString() ?? '';
    final String contactNumber =
        (userData['contactNumber'] ?? userData['phone'] ?? userData['contact'])
                ?.toString() ??
            '';
    final String qualification = userData['qualification']?.toString() ?? '';
    final String customQualification =
        userData['customQualification']?.toString() ?? '';
    final String preferredCourse =
        (userData['preferredCourse'] ?? userData['preferred_course'])
                ?.toString() ??
            '';
    final String? collegeName = (userData['collegeName'] ?? userData['college_name'] ?? userData['college'])?.toString();

    final res = await registerStudent(
      name: name,
      email: email,
      password: password,
      dateOfBirth: dateOfBirth,
      contactNumber: contactNumber,
      qualification: qualification,
      customQualification: customQualification,
      preferredCourse: preferredCourse,
      collegeName: collegeName,
    );

    final String? token = res['token'] ?? res['data']?['token'];
    return token ?? res['message'] ?? 'Signup successful.';
  }

  /// Requests a password reset link or OTP for the given email.
  Future<Map<String, dynamic>> forgotPassword({
    required String email,
  }) async {
    final Uri url = Uri.parse(ApiConstants.forgotPassword);

    try {
      final response = await http.post(
        url,
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
        body: json.encode({'email': email.trim()}),
      );

      dynamic decoded;
      try {
        decoded = json.decode(response.body);
      } catch (_) {
        decoded = null;
      }

      final Map<String, dynamic> responseData =
          decoded is Map<String, dynamic> ? decoded : {};

      final bool isSuccess = response.statusCode == 200 ||
          response.statusCode == 201 ||
          responseData['success'] == true;

      if (isSuccess) {
        return responseData;
      } else {
        final String errorMessage = responseData['message']?.toString() ??
            responseData['error']?.toString() ??
            responseData['msg']?.toString() ??
            'Failed to send reset instructions. Please check the email address.';
        throw Exception(errorMessage);
      }
    } on http.ClientException catch (e) {
      if (e.message.contains('Failed to fetch') ||
          e.message.contains('localhost') ||
          e.message.contains('SocketException')) {
        throw http.ClientException(
            'Unable to reach the server. Please check your internet connection.');
      }
      throw http.ClientException(
          'Unable to reach the server. Please check your internet connection.');
    } on FormatException {
      throw Exception('Invalid response format received from server.');
    } catch (e) {
      debugPrint('AuthService.forgotPassword error: $e');
      if (e is Exception || e is http.ClientException) rethrow;
      throw Exception(e.toString());
    }
  }

  /// Verifies the OTP sent for password recovery.
  Future<Map<String, dynamic>> verifyResetOtp({
    required String email,
    required String otp,
  }) async {
    final Uri url = Uri.parse(ApiConstants.verifyResetOtp);

    try {
      final response = await http.post(
        url,
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
        body: json.encode({
          'email': email.trim(),
          'otp': otp.trim(),
          'code': otp.trim(),
        }),
      );

      dynamic decoded;
      try {
        decoded = json.decode(response.body);
      } catch (_) {
        decoded = null;
      }

      final Map<String, dynamic> responseData =
          decoded is Map<String, dynamic> ? decoded : {};

      final bool isSuccess = response.statusCode == 200 ||
          response.statusCode == 201 ||
          responseData['success'] == true;

      if (isSuccess) {
        return responseData;
      } else {
        final String errorMessage = responseData['message']?.toString() ??
            responseData['error']?.toString() ??
            responseData['msg']?.toString() ??
            'Invalid or expired verification code.';
        throw Exception(errorMessage);
      }
    } on http.ClientException catch (e) {
      if (e.message.contains('Failed to fetch') ||
          e.message.contains('localhost') ||
          e.message.contains('SocketException')) {
        throw http.ClientException(
            'Unable to reach the server. Please check your internet connection.');
      }
      throw http.ClientException(
          'Unable to reach the server. Please check your internet connection.');
    } on FormatException {
      throw Exception('Invalid response format received from server.');
    } catch (e) {
      debugPrint('AuthService.verifyResetOtp error: $e');
      if (e is Exception || e is http.ClientException) rethrow;
      throw Exception(e.toString());
    }
  }

  /// Resets or updates the user's password using the email, newPassword, and confirmPassword.
  /// Uses PUT (with fallback to POST) on ApiConstants.resetPassword or ApiConstants.updatePassword.
  Future<Map<String, dynamic>> resetPassword({
    required String email,
    required String newPassword,
    required String confirmPassword,
  }) async {
    final Uri url = Uri.parse(ApiConstants.resetPassword);

    final Map<String, dynamic> requestPayload = {
      'email': email.trim(),
      'newPassword': newPassword,
      'confirmPassword': confirmPassword,
      'password': newPassword,
    };

    final Map<String, String> headers = {
      'Content-Type': 'application/json',
      'Accept': 'application/json',
    };
    final String encodedBody = json.encode(requestPayload);

    try {
      // First attempt PUT to ApiConstants.resetPassword
      http.Response response = await http.put(
        url,
        headers: headers,
        body: encodedBody,
      );

      // If method not allowed or 404, fallback to POST or updatePassword
      if (response.statusCode == 404 || response.statusCode == 405) {
        response = await http.post(
          url,
          headers: headers,
          body: encodedBody,
        );

        if (response.statusCode == 404 || response.statusCode == 405) {
          final Uri updateUrl = Uri.parse(ApiConstants.updatePassword);
          response = await http.put(
            updateUrl,
            headers: headers,
            body: encodedBody,
          );

          if (response.statusCode == 404 || response.statusCode == 405) {
            response = await http.post(
              updateUrl,
              headers: headers,
              body: encodedBody,
            );
          }
        }
      }

      dynamic decoded;
      try {
        decoded = json.decode(response.body);
      } catch (_) {
        decoded = null;
      }

      final Map<String, dynamic> responseData =
          decoded is Map<String, dynamic> ? decoded : {};

      final bool isSuccess = response.statusCode == 200 ||
          response.statusCode == 201 ||
          responseData['success'] == true;

      if (isSuccess) {
        return responseData;
      } else {
        final String errorMessage = responseData['message']?.toString() ??
            responseData['error']?.toString() ??
            responseData['msg']?.toString() ??
            'Password update failed (Status ${response.statusCode}). Please check your email.';
        throw Exception(errorMessage);
      }
    } on http.ClientException catch (e) {
      if (e.message.contains('Failed to fetch') ||
          e.message.contains('localhost') ||
          e.message.contains('SocketException')) {
        throw http.ClientException(
            'Unable to reach the server. Please check your internet connection.');
      }
      throw http.ClientException(
          'Unable to reach the server. Please check your internet connection.');
    } on FormatException {
      throw Exception('Invalid response format received from server.');
    } catch (e) {
      debugPrint('AuthService.resetPassword error: $e');
      if (e is Exception || e is http.ClientException) rethrow;
      throw Exception(e.toString());
    }
  }

  Future<void> _clearLocalSessionStorage() async {
    await AuthStorage.clear();

    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_authTokenKey);
    await prefs.remove(_refreshTokenKey);
    await prefs.remove(_userRoleKey);
    await prefs.remove(_userDataKey);
    await prefs.remove(_lastLoginTimestampKey);
    await prefs.remove('isApproved');
    await prefs.remove('accountStatus');
    await prefs.remove('userEmail');
    await prefs.remove('studentId');
  }

  /// Idempotently clears all locally stored session state and redirects once
  /// to the Login screen when a student account has been removed/deleted.
  Future<void> handleAccountRemoved({
    String? message,
    BuildContext? context,
  }) async {
    if (_inFlightForcedLogout != null) {
      return _inFlightForcedLogout!;
    }
    final future = _performAccountRemovedCleanup(
      message: message,
      context: context,
    );
    _inFlightForcedLogout = future;
    try {
      await future;
    } finally {
      _inFlightForcedLogout = null;
    }
  }

  Future<void> _performAccountRemovedCleanup({
    String? message,
    BuildContext? context,
  }) async {
    final hadSession = await isLoggedIn();
    final effectiveMsg = (message != null && message.trim().isNotEmpty)
        ? message.trim()
        : defaultAccountRemovedMessage;
    if (hadSession || _pendingAuthNotice == null) {
      _pendingAuthNotice = effectiveMsg;
    }

    await _clearLocalSessionStorage();

    if (hadSession) {
      CustomAppBar.authNotifier.value++;
    }

    final NavigatorState? nav = (context != null && context.mounted)
        ? Navigator.of(context)
        : navigatorKey.currentState;
    if (nav != null && !_isRedirectingToLogin && !isLoginScreenActive) {
      _isRedirectingToLogin = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        try {
          if (!isLoginScreenActive) {
            nav.pushNamedAndRemoveUntil('/login', (route) => false);
          }
        } catch (e) {
          debugPrint('AuthService.handleAccountRemoved navigation error: $e');
        } finally {
          _isRedirectingToLogin = false;
        }
      });
    }
  }

  /// Clears saved session data from Hive & SharedPreferences and logs out.
  Future<void> logout([BuildContext? context, bool notifyServer = true]) async {
    try {
      if (notifyServer) {
        final token = await getToken();
        if (token != null && token.isNotEmpty) {
          try {
            await http.post(
              Uri.parse(ApiConstants.logout),
              headers: {
                'Content-Type': 'application/json',
                'Authorization': 'Bearer $token',
              },
            ).timeout(const Duration(seconds: 5));
          } catch (e) {
            debugPrint('AuthService.logout server notification error (ignoring): $e');
          }
        }
      }

      await _clearLocalSessionStorage();

      // Trigger app-wide reactive state updates
      CustomAppBar.authNotifier.value++;

      if (context != null && context.mounted) {
        Navigator.of(context).pushNamedAndRemoveUntil('/', (route) => false);
      }
    } catch (e) {
      debugPrint('AuthService.logout error: $e');
      rethrow;
    }
  }

  /// Retrieves the saved JWT token from Hive or SharedPreferences.
  Future<String?> getToken() async {
    try {
      final String? token = await AuthStorage.read<String>('token');
      if (token != null && token.trim().isNotEmpty) return token.trim();

      final prefs = await SharedPreferences.getInstance();
      final String? prefToken = prefs.getString(_authTokenKey);
      if (prefToken != null && prefToken.trim().isNotEmpty) return prefToken.trim();
      return null;
    } catch (e) {
      debugPrint('AuthService.getToken error: $e');
      return null;
    }
  }

  /// Retrieves the saved refresh token from Hive or SharedPreferences.
  Future<String?> getRefreshToken() async {
    try {
      final String? token = await AuthStorage.read<String>('refreshToken');
      if (token != null && token.trim().isNotEmpty) return token.trim();

      final prefs = await SharedPreferences.getInstance();
      final String? prefToken = prefs.getString(_refreshTokenKey);
      if (prefToken != null && prefToken.trim().isNotEmpty) return prefToken.trim();
      return null;
    } catch (e) {
      debugPrint('AuthService.getRefreshToken error: $e');
      return null;
    }
  }

  /// Explicitly saves the refresh token to local storage.
  Future<void> saveRefreshToken(String refreshToken) async {
    final clean = refreshToken.trim();
    if (clean.isEmpty) return;
    await AuthStorage.write('refreshToken', clean);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_refreshTokenKey, clean);
  }

  /// Saves both access and refresh tokens to Hive and SharedPreferences.
  Future<void> saveTokens({
    required String accessToken,
    String? refreshToken,
  }) async {
    final cleanAccess = accessToken.trim();
    final cleanRefresh = refreshToken?.trim();

    final sessionMap = <String, dynamic>{
      'token': cleanAccess,
    };
    if (cleanRefresh != null && cleanRefresh.isNotEmpty) {
      sessionMap['refreshToken'] = cleanRefresh;
    }
    await AuthStorage.writeAll(sessionMap);

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_authTokenKey, cleanAccess);
    if (cleanRefresh != null && cleanRefresh.isNotEmpty) {
      await prefs.setString(_refreshTokenKey, cleanRefresh);
    }
  }

  /// Retrieves the stored login timestamp ISO string.
  Future<String?> getLastLoginTimestamp() async {
    try {
      final String? timestamp =
          await AuthStorage.read<String>('loginTimestamp');
      if (timestamp != null && timestamp.isNotEmpty) return timestamp;

      final prefs = await SharedPreferences.getInstance();
      return prefs.getString(_lastLoginTimestampKey);
    } catch (e) {
      debugPrint('AuthService.getLastLoginTimestamp error: $e');
      return null;
    }
  }

  /// Explicitly records or updates the login timestamp.
  Future<void> recordLoginTimestamp([DateTime? timestamp]) async {
    try {
      final String tsStr = (timestamp ?? DateTime.now()).toIso8601String();
      await AuthStorage.write('loginTimestamp', tsStr);

      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_lastLoginTimestampKey, tsStr);
    } catch (e) {
      debugPrint('AuthService.recordLoginTimestamp error: $e');
    }
  }

  /// Retrieves the current authenticated user's role.
  Future<String?> getUserRole() async {
    try {
      final String? role = await AuthStorage.read<String>('role');
      if (role != null && role.isNotEmpty) return role.toLowerCase().trim();

      final prefs = await SharedPreferences.getInstance();
      return prefs.getString(_userRoleKey)?.toLowerCase().trim();
    } catch (e) {
      debugPrint('AuthService.getUserRole error: $e');
      return null;
    }
  }

  /// Checks if current session belongs to an Admin user.
  Future<bool> isAdmin() async {
    final role = await getUserRole();
    return role == 'admin' || role == 'superadmin';
  }

  /// Checks if current session belongs to a Student user.
  Future<bool> isStudent() async {
    final role = await getUserRole();
    return role == 'student';
  }

  /// Helper to save JWT token to SharedPreferences.
  Future<void> saveToken(String token) async {
    await saveTokens(accessToken: token);
  }

  /// Checks if a valid session / student authentication token exists.
  Future<bool> isLoggedIn() async {
    final token = await getToken();
    final refreshToken = await getRefreshToken();
    return (token != null && token.trim().isNotEmpty) ||
        (refreshToken != null && refreshToken.trim().isNotEmpty);
  }

  static Future<String?>? _inFlightRefresh;

  /// Refreshes the access token using the stored refresh token.
  /// Deduplicates concurrent in-flight refresh calls into a single operation.
  Future<String?> refreshAccessToken({
    http.Client? client,
    String? staleToken,
  }) async {
    final currentToken = await getToken();
    if (staleToken != null &&
        currentToken != null &&
        currentToken.isNotEmpty &&
        currentToken != staleToken) {
      debugPrint('[AUTH REFRESH] Token was already refreshed by another concurrent request.');
      return currentToken;
    }

    if (_inFlightRefresh != null) {
      debugPrint('[AUTH REFRESH] Deduplicating in-flight refreshAccessToken request.');
      return _inFlightRefresh!;
    }

    final future = _performRefreshToken(client: client);
    _inFlightRefresh = future;
    try {
      final res = await future;
      return res;
    } finally {
      _inFlightRefresh = null;
    }
  }

  Future<String?> _performRefreshToken({http.Client? client}) async {
    final refreshToken = await getRefreshToken();
    if (refreshToken == null || refreshToken.trim().isEmpty) {
      debugPrint('[AUTH REFRESH] No refresh token found in storage.');
      await logout(null, false);
      throw const SessionExpiredException(
        'Your session has expired. Please log in again.',
        'REFRESH_TOKEN_REQUIRED',
      );
    }

    final Uri url = Uri.parse(ApiConstants.refresh);
    final httpClient = client ?? http.Client();

    try {
      final response = await httpClient.post(
        url,
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
        body: jsonEncode({
          'refreshToken': refreshToken.trim(),
        }),
      ).timeout(const Duration(seconds: 15));

      debugPrint('[AUTH REFRESH] Refresh HTTP status: ${response.statusCode}');

      dynamic decoded;
      try {
        decoded = json.decode(response.body);
      } catch (_) {
        decoded = null;
      }

      final Map<String, dynamic> responseData =
          decoded is Map<String, dynamic> ? decoded : {};

      final bool isSuccessStatus =
          response.statusCode == 200 || response.statusCode == 201;
      final bool isSuccessFlag = responseData['success'] == true;

      if (isSuccessStatus && isSuccessFlag) {
        final String? newAccessToken = responseData['accessToken'] ??
            responseData['token'] ??
            responseData['data']?['accessToken'] ??
            responseData['data']?['token'];

        final String? newRefreshToken = responseData['refreshToken'] ??
            responseData['data']?['refreshToken'] ??
            refreshToken;

        if (newAccessToken == null || newAccessToken.isEmpty) {
          await logout(null, false);
          throw const SessionExpiredException(
            'Malformed refresh response received from server.',
            'INVALID_REFRESH_RESPONSE',
          );
        }

        await saveTokens(
          accessToken: newAccessToken,
          refreshToken: newRefreshToken,
        );

        // Update cached user data if provided
        final dynamic userObj =
            responseData['user'] ?? responseData['data']?['user'];
        if (userObj is Map) {
          try {
            final userModel =
                UserModel.fromJson(Map<String, dynamic>.from(userObj));
            await AuthStorage.write('user', jsonEncode(userModel.toJson()));
            final prefs = await SharedPreferences.getInstance();
            await prefs.setString(_userDataKey, jsonEncode(userModel.toJson()));
          } catch (_) {}
        }

        debugPrint('[AUTH REFRESH] Token refresh succeeded and saved.');
        return newAccessToken;
      } else {
        final String code =
            responseData['code']?.toString() ?? 'REFRESH_FAILED';
        final String message = responseData['message']?.toString() ??
            responseData['error']?.toString() ??
            'Your session has expired. Please log in again.';

        debugPrint('[AUTH REFRESH ERROR] Status ${response.statusCode}, Code: $code');
        if (code.trim().toUpperCase() == 'ACCOUNT_REMOVED') {
          await handleAccountRemoved(message: message);
          throw SessionExpiredException(message, 'ACCOUNT_REMOVED');
        }
        await logout(null, false);
        throw SessionExpiredException(message, code);
      }
    } on TimeoutException {
      throw Exception('Connection timed out while refreshing session.');
    } on http.ClientException {
      rethrow;
    } catch (e) {
      if (e is SessionExpiredException) rethrow;
      debugPrint('[AUTH REFRESH] Unexpected refresh error: $e');
      await logout(null, false);
      throw SessionExpiredException('Session expired. Please log in again.');
    }
  }

  /// Retrieves the current authenticated student/user profile from local storage.
  Future<UserModel?> getCurrentUser() async {
    try {
      final dynamic rawUser = await AuthStorage.read<dynamic>('user');

      if (rawUser != null) {
        if (rawUser is Map) {
          return UserModel.fromJson(Map<String, dynamic>.from(rawUser));
        } else if (rawUser is String && rawUser.trim().isNotEmpty) {
          final decoded = json.decode(rawUser);
          if (decoded is Map) {
            return UserModel.fromJson(Map<String, dynamic>.from(decoded));
          }
        }
      }

      final prefs = await SharedPreferences.getInstance();
      final String? userJson = prefs.getString(_userDataKey);
      if (userJson != null && userJson.trim().isNotEmpty) {
        final decoded = json.decode(userJson);
        if (decoded is Map) {
          return UserModel.fromJson(Map<String, dynamic>.from(decoded));
        }
      }

      final String? token = await getToken();
      if (token != null && token.isNotEmpty) {
        final String? email =
            await AuthStorage.read<String>('userEmail') ??
                prefs.getString('userEmail');
        final String? role = await AuthStorage.read<String>('role') ??
            prefs.getString(_userRoleKey);
        final String? studentId =
            await AuthStorage.read<String>('studentId') ??
                prefs.getString('studentId');

        String derivedName = 'Student';
        if (email != null && email.contains('@')) {
          derivedName = email.split('@').first;
          derivedName = derivedName[0].toUpperCase() + derivedName.substring(1);
        }

        return UserModel(
          id: studentId ?? '',
          name: derivedName,
          email: email ?? '',
          role: role ?? 'student',
        );
      }

      return null;
    } catch (e) {
      debugPrint('AuthService.getCurrentUser error: $e');
      return null;
    }
  }

  /// Re-fetches the current student user profile from backend (/api/auth/me or /api/v1/student/profile)
  /// using Bearer token, performs flexible approval checks (isApproved == true, status == "Approved" or "Active"),
  /// and updates cached approval status in Hive & SharedPreferences.
  static Future<UserModel?>? _inFlightProfileFetch;

  /// Re-fetches the current student user profile with in-flight deduplication.
  Future<UserModel?> fetchUserProfile() async {
    if (_inFlightProfileFetch != null) {
      debugPrint('[PROFILE FETCH] Deduplicating in-flight fetchUserProfile() request');
      return _inFlightProfileFetch!;
    }
    final future = NetworkDiagnostics.retryWithBackoff(
      () => _fetchUserProfileInternal(),
      maxRetries: 1,
      operationName: 'AuthService.fetchUserProfile',
    );
    _inFlightProfileFetch = future;
    try {
      final res = await future;
      return res;
    } finally {
      _inFlightProfileFetch = null;
    }
  }

  Future<UserModel?> _fetchUserProfileInternal() async {
    debugPrint('--------------------------------------------------');
    debugPrint('[PROFILE FETCH] fetchUserProfile() started');
    try {
      final token = await getToken();
      if (token != null && token.trim().isNotEmpty) {
        debugPrint('[PROFILE AUTH] Token exists: true');
      } else {
        debugPrint('[PROFILE AUTH ERROR] No authentication token found in storage.');
        debugPrint('[PROFILE FETCH] fetchUserProfile RETURNING: null (unauthenticated)');
        debugPrint('--------------------------------------------------');
        return null;
      }

      final Map<String, String> headers = {
        'Content-Type': 'application/json',
        'Accept': 'application/json',
        'Authorization': 'Bearer $token',
      };

      // 1. Call Primary Profile Endpoint (/api/auth/me)
      Uri profileEndpoint = Uri.parse(ApiConstants.me);
      NetworkDiagnostics.logRequestStart(method: 'GET', url: profileEndpoint);

      final stopwatch = Stopwatch()..start();
      http.Response response;
      try {
        response = await _httpClient.get(
          profileEndpoint,
          headers: headers,
        ).timeout(
          const Duration(seconds: 30),
          onTimeout: () => throw TimeoutException(
            'Connection timed out while fetching profile from $profileEndpoint',
          ),
        );
        stopwatch.stop();
        NetworkDiagnostics.logRequestSuccess(
          method: 'GET',
          url: profileEndpoint,
          statusCode: response.statusCode,
          duration: stopwatch.elapsed,
        );
      } catch (netErr, netStack) {
        if (stopwatch.isRunning) stopwatch.stop();
        NetworkDiagnostics.logRequestError(
          method: 'GET',
          url: profileEndpoint,
          duration: stopwatch.elapsed,
          error: netErr,
        );
        debugPrint('[PROFILE NETWORK ERROR] Failed GET request to $profileEndpoint: $netErr');
        debugPrint('Stack: $netStack');
        rethrow;
      }

      debugPrint('[PROFILE RESPONSE] Endpoint: $profileEndpoint | HTTP status: ${response.statusCode}');
      // Never print profile response bodies; they contain student PII.

      // Fallback endpoint if /api/auth/me returns 404 or 405
      if (response.statusCode == 404 || response.statusCode == 405) {
        profileEndpoint =
            Uri.parse('${ApiConstants.baseUrl}/v1/student/profile');
        debugPrint('[PROFILE INFO] Primary endpoint returned ${response.statusCode}. Falling back to $profileEndpoint...');
        NetworkDiagnostics.logRequestStart(method: 'GET', url: profileEndpoint);
        final fbStopwatch = Stopwatch()..start();
        try {
          response = await _httpClient.get(
            profileEndpoint,
            headers: headers,
          ).timeout(
            const Duration(seconds: 30),
            onTimeout: () => throw TimeoutException(
              'Connection timed out while fetching fallback profile from $profileEndpoint',
            ),
          );
          fbStopwatch.stop();
          NetworkDiagnostics.logRequestSuccess(
            method: 'GET',
            url: profileEndpoint,
            statusCode: response.statusCode,
            duration: fbStopwatch.elapsed,
          );
        } catch (fbErr, fbStack) {
          if (fbStopwatch.isRunning) fbStopwatch.stop();
          NetworkDiagnostics.logRequestError(
            method: 'GET',
            url: profileEndpoint,
            duration: fbStopwatch.elapsed,
            error: fbErr,
          );
          debugPrint('[PROFILE NETWORK ERROR] Failed GET request to fallback $profileEndpoint: $fbErr');
          debugPrint('Stack: $fbStack');
          rethrow;
        }
        debugPrint('[PROFILE RESPONSE] Fallback endpoint: $profileEndpoint | HTTP status: ${response.statusCode}');
      }

      if (response.statusCode == 401 || response.statusCode == 403) {
        final removed =
            parseAccountRemovedError(response.statusCode, response.body);
        if (removed != null) {
          debugPrint('[PROFILE AUTH ERROR] ACCOUNT_REMOVED received. Clearing session.');
          await handleAccountRemoved(message: removed.message);
          throw removed;
        }
      }

      if (response.statusCode == 401) {
        debugPrint('[PROFILE AUTH ERROR] HTTP 401 Unauthorized: Bearer token is invalid or expired.');
        debugPrint('Response Body: ${response.body}');
        throw const SessionExpiredException('Your session has expired. Please log in again.');
      }

      if (response.statusCode == 403) {
        debugPrint('[PROFILE AUTH ERROR] HTTP 403 Forbidden: Student account rejected or unauthorized.');
        // User account was explicitly rejected by administrator
        await AuthStorage.writeAll({
          'isApproved': false,
          'accountStatus': 'rejected',
        });

        final prefs = await SharedPreferences.getInstance();
        await prefs.setBool('isApproved', false);
        await prefs.setString('accountStatus', 'rejected');

        debugPrint('[PROFILE STATE] User marked as rejected in storage.');
        debugPrint('--------------------------------------------------');
        return const UserModel(
          id: '',
          name: 'Student',
          email: '',
          role: 'student',
          isApproved: false,
          accountStatus: 'rejected',
        );
      }

      if (response.statusCode >= 500) {
        debugPrint('[PROFILE SERVER ERROR] Server error HTTP ${response.statusCode}: ${response.body}');
        throw Exception('Server error (HTTP ${response.statusCode}). Please try again later.');
      }

      if (response.statusCode == 200 || response.statusCode == 201) {
        dynamic decoded;
        try {
          decoded = json.decode(response.body);
          debugPrint('[PROFILE JSON] Decoded response type: ${decoded.runtimeType}');
        } catch (jsonErr, jsonStack) {
          debugPrint('[PROFILE JSON PARSE ERROR] json.decode failed: $jsonErr');
          debugPrint('Raw Body: ${response.body}');
          debugPrint('Stack: $jsonStack');
          throw FormatException('Failed to parse profile JSON response: $jsonErr');
        }

        Map<String, dynamic>? userData;
        if (decoded is Map) {
          final responseMap = Map<String, dynamic>.from(decoded);
          debugPrint('[PROFILE JSON] Response keys: ${responseMap.keys.toList()}');
          if (responseMap['user'] is Map) {
            userData = Map<String, dynamic>.from(responseMap['user'] as Map);
          } else if (responseMap['data'] is Map &&
              (responseMap['data'] as Map)['user'] is Map) {
            userData = Map<String, dynamic>.from(
              (responseMap['data'] as Map)['user'] as Map,
            );
          } else if (responseMap['data'] is Map &&
              (responseMap['data'] as Map)['student'] is Map) {
            userData = Map<String, dynamic>.from(
              (responseMap['data'] as Map)['student'] as Map,
            );
          } else if (responseMap['data'] is Map &&
              (responseMap['data'] as Map)['profile'] is Map) {
            userData = Map<String, dynamic>.from(
              (responseMap['data'] as Map)['profile'] as Map,
            );
          } else if (responseMap['data'] is Map) {
            userData = Map<String, dynamic>.from(responseMap['data'] as Map);
          } else if (responseMap['student'] is Map) {
            userData = Map<String, dynamic>.from(responseMap['student'] as Map);
          } else if (responseMap['profile'] is Map) {
            userData = Map<String, dynamic>.from(responseMap['profile'] as Map);
          } else {
            userData = responseMap;
          }
        } else {
          debugPrint('[PROFILE PARSE ERROR] Expected Map in response but got: ${decoded.runtimeType}');
          throw const FormatException('Unexpected response format: profile data is not a JSON object.');
        }

        debugPrint('[PROFILE PARSE] Extracted userData keys: ${userData.keys.toList()}');
          final dynamic rawApproved =
              userData['isApproved'] ?? userData['approved'];
          final String rawStatus = (userData['status'] ??
                  userData['accountStatus'] ??
                  userData['approvalStatus'] ??
                  '')
              .toString()
              .trim();
          final String statusLower = rawStatus.toLowerCase();

          if (statusLower == 'rejected') {
            userData['isApproved'] = false;
            userData['accountStatus'] = 'rejected';
            userData['status'] = 'rejected';
          } else {
            final bool isApprovedVal = rawApproved == true ||
                statusLower == 'approved' ||
                statusLower == 'active';

            if (isApprovedVal) {
              userData['isApproved'] = true;
              userData['accountStatus'] =
                  statusLower.isNotEmpty ? statusLower : 'approved';
              userData['status'] =
                  rawStatus.isNotEmpty ? rawStatus : 'Approved';
            }
          }

          debugPrint('[PROFILE DEBUG] Course fields:');
          debugPrint('  preferredCourse: ${userData['preferredCourse'] ?? userData['preferred_course']}');
          debugPrint('  course: ${userData['course']}');
          debugPrint('  courseId: ${userData['courseId'] ?? userData['course_id']}');
          debugPrint('  courseRef: ${userData['courseRef'] ?? userData['course_ref']}');
          debugPrint('  enrolledCourseId: ${userData['enrolledCourseId']}');
          debugPrint('  packageId: ${userData['packageId']}');

          UserModel user;
          try {
            debugPrint('[PROFILE MODEL] Instantiating UserModel.fromJson...');
            user = UserModel.fromJson(userData);
            debugPrint('[PROFILE MODEL SUCCESS] Parsed UserModel:');
            debugPrint('  id: ${user.id}');
            debugPrint('[COURSE DEBUG] Profile courseIds: ${user.enrolledCourseIds}');
            if (!user.isAdmin && user.isUnaniStudent) {
              await handleAccountRemoved(message: unaniAccountBlockedMessage);
              throw const SessionExpiredException(
                unaniAccountBlockedMessage,
                'UNANI_PORTAL_REQUIRED',
              );
            }
          } catch (modelErr, modelStack) {
            if (modelErr is SessionExpiredException) rethrow;
            debugPrint('[PROFILE MODEL PARSE ERROR] UserModel.fromJson failed: $modelErr');
            debugPrint('Stack: $modelStack');
            throw FormatException('Error parsing student profile structure: $modelErr');
          }

          // Update Local Storage (Hive & SharedPreferences)
          try {
            await AuthStorage.writeAll({
              'user': jsonEncode(user.toJson()),
              'isApproved': user.checkIsApproved,
              'accountStatus': user.accountStatus,
            });

            final prefs = await SharedPreferences.getInstance();
            await prefs.setString(_userDataKey, jsonEncode(user.toJson()));
            await prefs.setBool('isApproved', user.checkIsApproved);
            await prefs.setString('accountStatus', user.accountStatus);
            debugPrint('[PROFILE CACHE] Local storage updated successfully.');
          } catch (cacheErr) {
            debugPrint('[PROFILE CACHE WARNING] Failed to persist user in local storage: $cacheErr');
          }

          debugPrint('[PROFILE FETCH] fetchUserProfile RETURNING: UserModel (${user.name})');
          debugPrint('--------------------------------------------------');
          return user;
        }

        debugPrint('[PROFILE ERROR] HTTP ${response.statusCode}: No usable profile was returned from backend.');
        debugPrint('--------------------------------------------------');
        throw Exception('Unable to load your student profile (HTTP ${response.statusCode}). Please try again.');
      } catch (e, stack) {
        debugPrint('[PROFILE TRACE ERROR] fetchUserProfile caught exception: $e');
        debugPrint('Stack: $stack');
        debugPrint('--------------------------------------------------');
        rethrow;
      }
    }

  /// Convenience method called by the Pending Landing Screen to check if admin approved the student.
  Future<UserModel?> checkApprovalStatus() async {
    return await fetchUserProfile();
  }

  /// Checks if current student user account is approved.
  Future<bool> isApproved() async {
    try {
      final bool? hiveApproved = await AuthStorage.read<bool>('isApproved');
      if (hiveApproved != null) return hiveApproved;

      final prefs = await SharedPreferences.getInstance();
      final bool? prefsApproved = prefs.getBool('isApproved');
      if (prefsApproved != null) return prefsApproved;

      final user = await getCurrentUser();
      return user?.checkIsApproved ?? false;
    } catch (e) {
      debugPrint('AuthService.isApproved error: $e');
      return false;
    }
  }
}
