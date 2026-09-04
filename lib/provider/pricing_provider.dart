import 'package:flutter/material.dart';
import 'package:student_frontend/models/subscription_model.dart';
import 'package:student_frontend/services/subscription_service.dart';

class PricingProvider extends ChangeNotifier {
  final SubscriptionService _subscriptionService = SubscriptionService();

  List<PricingModel> _plans = [];
  bool _isLoading = false;
  String? _error;

  PricingProvider() {
    fetchPlans();
  }

  List<PricingModel> get plans => _plans.isNotEmpty ? _plans : _defaultPlans;
  bool get isLoading => _isLoading;
  String? get error => _error;

  Future<void> fetchPlans({bool forceRefresh = false}) async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final fetchedPlans = await _subscriptionService.getSubscriptionPlans();
      if (fetchedPlans.isNotEmpty) {
        _plans = fetchedPlans;
      } else if (_plans.isEmpty) {
        _plans = _defaultPlans;
      }
    } catch (e) {
      debugPrint('PricingProvider.fetchPlans error: $e');
      _error = e.toString();
      if (_plans.isEmpty) {
        _plans = _defaultPlans;
      }
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  static final List<PricingModel> _defaultPlans = [
    PricingModel(
      id: "1",
      title: "Monthly",
      frequency: "Monthly",
      price: "999",
      rawPrice: 999,
      duration: "/mo",
      features: [
        "All live classes",
        "Weekly mock tests",
        "Doubt support",
      ],
    ),
    PricingModel(
      id: "2",
      title: "Annual",
      frequency: "Annual",
      price: "8,999",
      rawPrice: 8999,
      duration: "/yr",
      isPopular: true,
      features: [
        "Everything in Monthly",
        "Personal mentor",
        "Rank predictor",
        "Downloadable notes",
      ],
    ),
    PricingModel(
      id: "3",
      title: "Lifetime",
      frequency: "Lifetime",
      price: "29,999",
      rawPrice: 29999,
      duration: "once",
      features: [
        "All programs forever",
        "1:1 mentorship",
        "Priority support",
        "Alumni network",
      ],
    ),
  ];
}