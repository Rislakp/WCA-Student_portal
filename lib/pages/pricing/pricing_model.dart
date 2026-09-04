class PricingPlanModel {
  final String id;
  final String name;
  final double price;
  final String duration;
  final List<String> features;
  final bool isPopular;

  const PricingPlanModel({
    required this.id,
    required this.name,
    required this.price,
    required this.duration,
    required this.features,
    this.isPopular = false,
  });

  factory PricingPlanModel.fromJson(Map<String, dynamic> json) {
    final String rawSuffix = (json['billingSuffix'] as String? ?? '').trim();
    String dur = rawSuffix.startsWith('/') ? rawSuffix.substring(1) : rawSuffix;
    if (dur.isEmpty) dur = 'month';

    return PricingPlanModel(
      id: json['_id'] as String? ?? json['id'] as String? ?? '',
      name: json['title'] as String? ?? json['frequency'] as String? ?? 'Plan',
      price: (json['price'] as num?)?.toDouble() ?? 0.0,
      duration: dur,
      features: (json['features'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          [],
      isPopular: json['isMostPopular'] as bool? ?? false,
    );
  }
}
