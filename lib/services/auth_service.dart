import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:student_frontend/core/constants/api_constants.dart';
import 'package:student_frontend/models/auth_model.dart';

/// Authentication Service managing student and admin login, registration,
/// session persistence with Hive, and token storage in SharedPreferences.
class AuthService {
  static const String _authTokenKey = 'auth_token';
  static const String _userRoleKey = 'user_role';
  static const String _userDataKey = 'user_data';
  static const String _lastLoginTimestampKey = 'last_login_timestamp';
  static const String _authBoxName = 'authBox';

  /// Helper to get or open the Hive [authBox].
  Future<Box> _getAuthBox() async {
    if (Hive.isBoxOpen(_authBoxName)) {
      return Hive.box(_authBoxName);
    } else {
      return await Hive.openBox(_authBoxName);
    }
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
      final response = await http.post(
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

      if (isSuccessStatus && isSuccessFlag) {
        final String? token =
            responseData['token'] ?? responseData['data']?['token'];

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

        // ========================================================
        // RECORD LOGIN TIMESTAMP
        // ========================================================
        final DateTime now = DateTime.now();
        final String loginTimestamp = now.toIso8601String();

        // ========================================================
        // SAVE SESSION DATA LOCALLY USING HIVE & SHAREDPREFERENCES
        // ========================================================
        final Box authBox = await _getAuthBox();
        await authBox.put('token', token);
        await authBox.put('role', role);
        await authBox.put('isLoggedIn', true);
        await authBox.put('userEmail', emailOrUsername);
        await authBox.put('loginTimestamp', loginTimestamp);

        if (studentId != null && studentId.isNotEmpty) {
          await authBox.put('studentId', studentId);
        }

        if (userObj != null) {
          await authBox.put(
            'user',
            userObj is String ? userObj : jsonEncode(userObj),
          );
        }

        // Save to SharedPreferences
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(_authTokenKey, token);
        await prefs.setString(_userRoleKey, role);
        await prefs.setString(_lastLoginTimestampKey, loginTimestamp);

        if (userObj != null) {
          await prefs.setString(
            _userDataKey,
            userObj is String ? userObj : jsonEncode(userObj),
          );
        }

        debugPrint(
          'AuthService: Login successful for role "$role". Token: $token',
        );

        return {
          'token': token,
          'studentId': studentId,
          'role': role,
          'user': userObj,
          'loginTimestamp': loginTimestamp,
          'loginDateTime': now,
          'raw': responseData,
        };
      } else {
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
          errorMessage = 'Access denied: Insufficient permissions.';
        } else {
          errorMessage =
              'Login failed (Status ${response.statusCode}). Please check your credentials.';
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
      debugPrint('AuthService login error: $e');
      if (e is Exception || e is http.ClientException) rethrow;
      throw Exception(e.toString());
    }
  }

  /// Performs Student Login using HTTP POST to [ApiConstants.studentLogin].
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
  }) async {
    final Uri url = Uri.parse(ApiConstants.register);

    final Map<String, dynamic> requestBody = {
      'name': name,
      'email': email,
      'password': password,
      'dateOfBirth': dateOfBirth,
      'contactNumber': contactNumber,
      'qualification': (qualification == 'Other' && customQualification != null && customQualification.isNotEmpty)
          ? customQualification
          : qualification,
      if (customQualification != null && customQualification.isNotEmpty)
        'customQualification': customQualification,
      if (preferredCourse != null && preferredCourse.isNotEmpty)
        'preferredCourse': preferredCourse,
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
        final String? token =
            responseData['token'] ?? responseData['data']?['token'];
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

        // Save token and user data locally (Hive & SharedPreferences)
        final Box authBox = await _getAuthBox();
        if (token != null && token.isNotEmpty) {
          await authBox.put('token', token);
          await authBox.put('role', 'student');
          await authBox.put('isLoggedIn', true);
          await saveToken(token);
        }

        if (studentId != null && studentId.isNotEmpty) {
          await authBox.put('studentId', studentId);
        }

        if (userObj != null) {
          await authBox.put(
            'user',
            userObj is String ? userObj : jsonEncode(userObj),
          );
        }

        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(_userRoleKey, 'student');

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

    final res = await registerStudent(
      name: name,
      email: email,
      password: password,
      dateOfBirth: dateOfBirth,
      contactNumber: contactNumber,
      qualification: qualification,
      customQualification: customQualification,
      preferredCourse: preferredCourse,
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

  /// Clears saved session data from Hive & SharedPreferences and logs out.
  Future<void> logout([BuildContext? context]) async {
    try {
      final Box authBox = await _getAuthBox();
      await authBox.clear();

      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_authTokenKey);
      await prefs.remove(_userRoleKey);
      await prefs.remove(_userDataKey);
      await prefs.remove(_lastLoginTimestampKey);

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
      final Box authBox = await _getAuthBox();
      final String? token = authBox.get('token');
      if (token != null && token.isNotEmpty) return token;

      final prefs = await SharedPreferences.getInstance();
      return prefs.getString(_authTokenKey);
    } catch (e) {
      debugPrint('AuthService.getToken error: $e');
      return null;
    }
  }

  /// Retrieves the stored login timestamp ISO string.
  Future<String?> getLastLoginTimestamp() async {
    try {
      final Box authBox = await _getAuthBox();
      final String? timestamp = authBox.get('loginTimestamp');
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
      final Box authBox = await _getAuthBox();
      await authBox.put('loginTimestamp', tsStr);

      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_lastLoginTimestampKey, tsStr);
    } catch (e) {
      debugPrint('AuthService.recordLoginTimestamp error: $e');
    }
  }

  /// Retrieves the current authenticated user's role.
  Future<String?> getUserRole() async {
    try {
      final Box authBox = await _getAuthBox();
      final String? role = authBox.get('role');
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
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_authTokenKey, token);
  }

  /// Checks if a valid session / student authentication token exists.
  Future<bool> isLoggedIn() async {
    final token = await getToken();
    return token != null && token.trim().isNotEmpty;
  }

  /// Retrieves the current authenticated student/user profile from local storage.
  Future<UserModel?> getCurrentUser() async {
    try {
      final Box authBox = await _getAuthBox();
      final dynamic rawUser = authBox.get('user');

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
        final String? email = authBox.get('userEmail') ?? prefs.getString('userEmail');
        final String? role = authBox.get('role') ?? prefs.getString(_userRoleKey);
        final String? studentId = authBox.get('studentId') ?? prefs.getString('studentId');
        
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
}
