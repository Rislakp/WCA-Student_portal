import 'package:student_frontend/widgets/common_widgetts.dart/import.dart';

class PricingCard extends StatelessWidget {
  final PricingModel plan;
  final VoidCallback? onGetStarted;

  const PricingCard({
    super.key,
    required this.plan,
    this.onGetStarted,
  });

  @override
  Widget build(BuildContext context) {
    final pricingProvider = context.watch<PricingProvider>();
    final bool isSubmitting = pricingProvider.isSelecting(plan.id);

    return Stack(
      alignment: Alignment.topCenter,
      children: [
        Container(
          width: double.infinity,
          margin: const EdgeInsets.only(top: 15),
          padding: const EdgeInsets.all(28),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: plan.isPopular ? AppColors.primary : AppColors.border,
              width: plan.isPopular ? 2 : 1,
            ),
            boxShadow: plan.isPopular ? AppColors.hoverShadow : AppColors.softShadow,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 12),
              Text(
                plan.title,
                style: GoogleFonts.inter(
                  color: AppColors.primaryDark,
                  fontWeight: FontWeight.bold,
                  fontSize: 20,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 6),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  const Text(
                    "₹",
                    style: TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.bold,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  Text(
                    plan.price,
                    style: GoogleFonts.inter(
                      fontSize: 38,
                      fontWeight: FontWeight.w800,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Text(
                      plan.duration,
                      style: GoogleFonts.inter(
                        color: AppColors.textMuted,
                        fontSize: 15,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              const Divider(height: 1, color: AppColors.divider),
              const SizedBox(height: 14),
              Expanded(
                child: SingleChildScrollView(
                  physics: const BouncingScrollPhysics(),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: plan.features
                        .map((e) => FeatureTile(text: e))
                        .toList(),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                height: 46,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: plan.isPopular
                        ? AppColors.primary
                        : AppColors.primaryLight,
                    foregroundColor: plan.isPopular
                        ? Colors.white
                        : AppColors.primaryDark,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed: isSubmitting
                      ? null
                      : () {
                          if (onGetStarted != null) {
                            onGetStarted!();
                          } else {
                            context.read<PricingProvider>().selectSubscriptionPlan(context, plan.id);
                          }
                        },
                  child: isSubmitting
                      ? SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.5,
                            valueColor: AlwaysStoppedAnimation<Color>(
                              plan.isPopular ? Colors.white : AppColors.primaryDark,
                            ),
                          ),
                        )
                      : Text(
                          "Get started",
                          style: GoogleFonts.inter(
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                          ),
                        ),
                ),
              )
            ],
          ),
        ),
        if (plan.isPopular)
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 6,
            ),
            decoration: BoxDecoration(
              color: AppColors.primary,
              borderRadius: BorderRadius.circular(20),
            ),
            child: const Text(
              "MOST POPULAR",
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
                fontSize: 15,
                letterSpacing: 0.5,
              ),
            ),
          )
      ],
    );
  }
}