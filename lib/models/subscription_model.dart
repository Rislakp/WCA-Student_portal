class PricingModel {
  final String id;
  final String title;
  final String frequency;
  final String duration;
  final String price;
  final double rawPrice;
  final List<String> features;
  final bool isPopular;
  final String? description;
  final String status;

  PricingModel({
    this.id = '',
    required this.title,
    this.frequency = '',
    required this.duration,
    required this.price,
    this.rawPrice = 0.0,
    required this.features,
    this.isPopular = false,
    this.description,
    this.status = 'Active',
  });

  factory PricingModel.fromJson(Map<String, dynamic> json) {
    final double numPrice = (json['price'] as num?)?.toDouble() ?? 0.0;
    final String formattedPrice = numPrice % 1 == 0
        ? numPrice.toInt().toString()
        : numPrice.toString();

    final String suffix = (json['billingSuffix'] as String? ?? '').trim();

    return PricingModel(
      id: json['_id'] as String? ?? json['id'] as String? ?? '',
      title: json['title'] as String? ?? json['frequency'] as String? ?? 'Plan',
      frequency: json['frequency'] as String? ?? '',
      duration: suffix.isNotEmpty ? suffix : '/mo',
      price: formattedPrice,
      rawPrice: numPrice,
      features: (json['features'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          [],
      isPopular: json['isMostPopular'] as bool? ?? false,
      description: json['description'] as String?,
      status: json['status'] as String? ?? 'Active',
    );
  }
}