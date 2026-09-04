import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:student_frontend/core/constants/api_constants.dart';
import 'package:student_frontend/models/subscription_model.dart';

/// Service responsible for fetching dynamic subscription plans from backend.
/// Public access: No authorization header required.
class SubscriptionService {
  /// GET `/api/v1/subscriptions/plans`
  /// Fetches list of active subscription plans for students.
  Future<List<PricingModel>> getSubscriptionPlans() async {
    final Uri url = Uri.parse(ApiConstants.subscriptionPlans);
    debugPrint('SubscriptionService.getSubscriptionPlans → GET $url');

    final Map<String, String> headers = {
      'Content-Type': 'application/json',
    };

    try {
      final response = await http.get(url, headers: headers);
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
}
