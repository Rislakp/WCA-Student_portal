import 'package:flutter/material.dart';
import 'package:student_frontend/core/theme/app_colors.dart';
import 'package:student_frontend/services/subscription_service.dart';
import 'pricing_model.dart';


class PricingProvider extends ChangeNotifier {
  final SubscriptionService _subscriptionService = SubscriptionService();

  List<PricingPlanModel> _plans = [];
  bool _isLoading = false;
  String? _error;
  String? _selectedPlanId;
  String? _subscribingPlanId;

  PricingProvider() {
    fetchPlans();
  }

  List<PricingPlanModel> get plans => _plans.isNotEmpty ? _plans : _defaultPlans;
  bool get isLoading => _isLoading;
  String? get error => _error;
  String? get selectedPlanId => _selectedPlanId;
  String? get subscribingPlanId => _subscribingPlanId;
  bool isSubscribing(String planId) => _subscribingPlanId == planId;

  void selectPlan(String planId) {
    _selectedPlanId = planId;
    notifyListeners();
  }

  /// Call POST `/api/v1/subscriptions/select` to select a subscription plan
  Future<bool> selectSubscriptionPlan(BuildContext context, String planId) async {
    _selectedPlanId = planId;
    _subscribingPlanId = planId;
    notifyListeners();

    try {
      final responseData = await _subscriptionService.selectSubscriptionPlan(planId: planId);
      final String successMsg = responseData['message'] as String? ??
          'Subscription plan selected successfully!';

      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(successMsg),
            backgroundColor: AppColors.primary,
            behavior: SnackBarBehavior.floating,
            duration: const Duration(seconds: 3),
          ),
        );
      }
      return true;
    } catch (e) {
      final String rawError = e.toString();
      final String cleanError = rawError.replaceAll('Exception: ', '');

      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(cleanError),
            backgroundColor: Colors.redAccent,
            behavior: SnackBarBehavior.floating,
            duration: const Duration(seconds: 4),
            action: cleanError.contains('log in') || cleanError.contains('Authentication required')
                ? SnackBarAction(
                    label: 'LOGIN',
                    textColor: Colors.white,
                    onPressed: () {
                      Navigator.pushNamed(context, '/login');
                    },
                  )
                : null,
          ),
        );
      }
      return false;
    } finally {
      _subscribingPlanId = null;
      notifyListeners();
    }
  }

  Future<void> fetchPlans({bool forceRefresh = false}) async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final fetchedModels = await _subscriptionService.getSubscriptionPlans();
      if (fetchedModels.isNotEmpty) {
        _plans = fetchedModels.map((m) {
          String dur = m.duration.trim();
          if (dur.startsWith('/')) dur = dur.substring(1);
          if (dur.isEmpty) dur = 'month';

          return PricingPlanModel(
            id: m.id,
            name: m.title,
            price: m.rawPrice,
            duration: dur,
            features: m.features,
            isPopular: m.isPopular,
          );
        }).toList();
      } else if (_plans.isEmpty) {
        _plans = _defaultPlans;
      }
    } catch (e) {
      debugPrint('PricingProvider (pages/pricing) fetchPlans error: $e');
      _error = e.toString();
      if (_plans.isEmpty) {
        _plans = _defaultPlans;
      }
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  static const List<PricingPlanModel> _defaultPlans = [
    PricingPlanModel(
      id: 'monthly',
      name: 'Monthly',
      price: 999,
      duration: 'month',
      features: [
        'Live Classes',
        'Weekly Tests',
        'Doubt Support',
        'Mobile Access',
      ],
    ),
    PricingPlanModel(
      id: 'quarterly',
      name: 'Quarterly',
      price: 2499,
      duration: 'quarter',
      features: [
        'Everything in Monthly',
        'Download Notes',
        'Community Access',
      ],
    ),
    PricingPlanModel(
      id: 'half_yearly',
      name: 'Half Yearly',
      price: 4999,
      duration: '6 months',
      features: [
        'Everything in Quarterly',
        'Test Analysis',
        'Priority Support',
      ],
    ),
    PricingPlanModel(
      id: 'annual',
      name: 'Annual',
      price: 8999,
      duration: 'year',
      features: [
        'Everything Above',
        'Personal Mentor',
        'Rank Predictor',
        'Revision Notes',
      ],
      isPopular: true,
    ),
    PricingPlanModel(
      id: 'lifetime',
      name: 'Lifetime',
      price: 29999,
      duration: 'lifetime',
      features: [
        'Lifetime Access',
        'Alumni Community',
        'Future Updates',
        'One-to-One Mentorship',
      ],
    ),
  ];
}
