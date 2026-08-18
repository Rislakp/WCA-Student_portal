import 'package:student_frontend/widgets/common_widgetts.dart/import.dart';

class StatsSection extends StatelessWidget {
  const StatsSection({super.key});

  @override
  Widget build(BuildContext context) {
    return Consumer<StatsProvider>(
      builder: (_, provider, child) {
        return LayoutBuilder(
          builder: (context, constraints) {
            final double width = constraints.maxWidth;
            final bool isMobile = width < 600;
            final bool isTablet = width >= 600 && width < 900;

            final int crossAxisCount = isMobile ? 2 : (isTablet ? 2 : provider.stats.length);

            return Container(
              padding: EdgeInsets.symmetric(
                horizontal: isMobile ? 20 : 40,
                vertical: isMobile ? 28 : 45,
              ),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: AppColors.border),
                boxShadow: AppColors.softShadow,
              ),
              child: isMobile || isTablet
                  ? GridView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: provider.stats.length,
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: crossAxisCount,
                        crossAxisSpacing: 20,
                        mainAxisSpacing: 24,
                        mainAxisExtent: isMobile ? 90 : 110,
                      ),
                      itemBuilder: (context, index) {
                        return StatsCard(
                          stat: provider.stats[index],
                          isCompact: isMobile,
                        );
                      },
                    )
                  : Row(
                      children: List.generate(
                        provider.stats.length,
                        (index) {
                          return Expanded(
                            child: StatsCard(
                              stat: provider.stats[index],
                              isCompact: false,
                            ),
                          );
                        },
                      ),
                    ),
            );
          },
        );
      },
    );
  }
}