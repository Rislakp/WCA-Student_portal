import 'package:student_frontend/widgets/common_widgetts.dart/import.dart';

class PricingSection extends StatelessWidget {
  const PricingSection({super.key});

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<PricingProvider>();

    return LayoutBuilder(
      builder: (context, constraints) {
        final double width = constraints.maxWidth;
        final bool isMobile = width < 640;

        int columns = 3;
        if (width < 640) {
          columns = 1;
        } else if (width < 1024) {
          columns = 2;
        } else if (width >= 1400) {
          columns = provider.plans.length.clamp(1, 5);
        }

        return Padding(
          padding: EdgeInsets.symmetric(
            horizontal: isMobile ? 16 : 32,
            vertical: isMobile ? 28 : 40,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                "Simple plans. Serious outcomes.",
                style: GoogleFonts.inter(
                  fontSize: isMobile ? 26 : 38,
                  fontWeight: FontWeight.bold,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                "No hidden fees. Cancel anytime. 7-day money-back guarantee.",
                style: GoogleFonts.inter(
                  fontSize: isMobile ? 14 : 16,
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 32),
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: provider.plans.length,
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: columns,
                  crossAxisSpacing: 16,
                  mainAxisSpacing: 20,
                  mainAxisExtent: 460,
                ),
                itemBuilder: (context, index) {
                  return PricingCard(plan: provider.plans[index]);
                },
              ),
            ],
          ),
        );
      },
    );
  }
}