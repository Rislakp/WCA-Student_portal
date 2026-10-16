import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:student_frontend/core/constants/api_constants.dart';
import 'package:student_frontend/models/subscription_model.dart';
import 'package:student_frontend/services/auth_service.dart';
import 'package:student_frontend/services/authenticated_http_client.dart';

/// Service responsible for fetching dynamic subscription plans and handling student plan selection.
class SubscriptionService {
  SubscriptionService({http.Client? client, AuthService? authService})
      : _client = client ?? AuthenticatedHttpClient.instance,
        _authService = authService ?? AuthService();

  final http.Client _client;
  final AuthService _authService;

  /// GET `/api/v1/subscriptions/plans`
  /// Fetches list of active subscription plans for students.
  Future<List<PricingModel>> getSubscriptionPlans() async {
    final Uri url = Uri.parse(ApiConstants.subscriptionPlans);
    debugPrint('SubscriptionService.getSubscriptionPlans → GET $url');

    final Map<String, String> headers = {
      'Content-Type': 'application/json',
    };

    try {
      final response = await _client.get(url, headers: headers);
      debugPrint('SubscriptionService response status: ${response.statusCode}');

      if (response.statusCode == 200) {
        final Map<String, dynamic> responseData = json.decode(response.body);
        final bool isSuccess = responseData['success'] != false;

        if (isSuccess && responseData['data'] is List) {
          final List<dynamic> dataList = responseData['data'] as List<dynamic>;
          return dataList
              .map((item) => PricingModel.fromJson(item as Map<String, dynamic>))
              .toList();
        } else {
          final String errorMessage = responseData['message'] as String? ??
              'Failed to parse subscription plans from response.';
          throw Exception(errorMessage);
        }
      } else {
        String errorMessage =
            'Failed to fetch subscription plans (Status: ${response.statusCode}).';
        if (response.body.isNotEmpty) {
          try {
            final decoded = json.decode(response.body);
            if (decoded is Map<String, dynamic>) {
              errorMessage = decoded['message'] as String? ??
                  decoded['error'] as String? ??
                  errorMessage;
            }
          } catch (_) {}
        }
        throw Exception(errorMessage);
      }
    } on http.ClientException catch (e) {
      throw Exception('Network error: Unable to connect to server ($e)');
    } catch (e) {
      debugPrint('Error in SubscriptionService.getSubscriptionPlans: $e');
      rethrow;
    }
  }

  /// POST `/api/v1/subscriptions/select`
  /// Selects a subscription plan for the authenticated student.
  /// Requires `Authorization: Bearer <token>` header and `{"planId": "<planId>"}` request body.
  Future<Map<String, dynamic>> selectSubscriptionPlan({
    required String planId,
    String? token,
  }) async {
    final Uri url = Uri.parse(ApiConstants.selectSubscription);
    debugPrint('SubscriptionService.selectSubscriptionPlan → POST $url (planId: $planId)');

    final String? authToken = token ?? await _authService.getToken();
    if (authToken == null || authToken.trim().isEmpty) {
      throw Exception('Authentication required. Please log in as a student to select a subscription plan.');
    }

    final Map<String, String> headers = {
      'Authorization': 'Bearer $authToken',
      'Content-Type': 'application/json',
    };

    final String requestBody = json.encode({'planId': planId});

    try {
      final response = await _client.post(
        url,
        headers: headers,
        body: requestBody,
      );
      debugPrint('SubscriptionService.selectSubscriptionPlan response status: ${response.statusCode}');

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
        String errorMessage = responseData['message'] as String? ??
            responseData['error'] as String? ??
            responseData['msg'] as String? ??
            'Failed to select subscription plan (Status: ${response.statusCode}).';
        throw Exception(errorMessage);
      }
    } on http.ClientException catch (e) {
      throw Exception('Network error: Unable to connect to server ($e)');
    } catch (e) {
      debugPrint('Error in SubscriptionService.selectSubscriptionPlan: $e');
      rethrow;
    }
  }
}

