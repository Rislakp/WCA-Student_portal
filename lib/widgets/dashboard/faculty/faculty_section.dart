import 'package:student_frontend/widgets/common_widgetts.dart/import.dart';

class FacultySection extends StatelessWidget {
  const FacultySection({super.key});

  @override
  Widget build(BuildContext context) {
    return Consumer<FacultyProvider>(
      builder: (context, facultyProvider, child) {
        return LayoutBuilder(
          builder: (context, constraints) {
            final double width = constraints.maxWidth;
            final bool isMobile = width < 640;

            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // "Top Faculty" badge
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                  decoration: BoxDecoration(
                    color: AppColors.primaryLight,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: AppColors.primaryBorder),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: const [
                      Icon(Icons.circle, size: 8, color: AppColors.primary),
                      SizedBox(width: 8),
                      Text(
                        'Top Faculty',
                        style: TextStyle(
                          color: AppColors.primaryDark,
                          fontWeight: FontWeight.w600,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),

                // Heading + "Meet all faculty" button
                if (isMobile) ...[
                  Text(
                    "Learn from India's finest medical educators.",
                    style: GoogleFonts.inter(
                      fontSize: 26,
                      fontWeight: FontWeight.bold,
                      height: 1.2,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 14),
                  OutlinedButton.icon(
                    onPressed: () {},
                    style: OutlinedButton.styleFrom(
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(30)),
                      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                      side: const BorderSide(color: AppColors.border),
                      foregroundColor: AppColors.primary,
                    ),
                    label: const Text('Meet all faculty'),
                    icon: const Icon(Icons.arrow_forward_rounded, size: 16),
                    iconAlignment: IconAlignment.end,
                  ),
                ] else ...[
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Text(
                          "Learn from India's finest\nmedical educators.",
                          style: GoogleFonts.inter(
                            fontSize: 36,
                            fontWeight: FontWeight.bold,
                            height: 1.2,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ),
                      OutlinedButton.icon(
                        onPressed: () {},
                        style: OutlinedButton.styleFrom(
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(30)),
                          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                          side: const BorderSide(color: AppColors.border),
                          foregroundColor: AppColors.primary,
                        ),
                        label: const Text('Meet all faculty'),
                        icon: const Icon(Icons.arrow_forward_rounded, size: 18),
                        iconAlignment: IconAlignment.end,
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 32),

                if (facultyProvider.isLoading)
                  const Center(
                    child: Padding(
                      padding: EdgeInsets.symmetric(vertical: 60),
                      child: CircularProgressIndicator(),
                    ),
                  )
                else if (facultyProvider.error != null)
                  Center(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 60),
                      child: Column(
                        children: [
                          Text('Failed to load faculty: ${facultyProvider.error}'),
                          const SizedBox(height: 12),
                          ElevatedButton(
                            onPressed: () => facultyProvider.fetchFaculties(),
                            child: const Text('Retry'),
                          ),
                        ],
                      ),
                    ),
                  )
                else if (facultyProvider.faculties.isEmpty)
                  const Center(
                    child: Padding(
                      padding: EdgeInsets.symmetric(vertical: 60),
                      child: Text('No faculty found'),
                    ),
                  )
                else
                  () {
                    int crossAxisCount = 4;
                    if (width < 600) {
                      crossAxisCount = 1;
                    } else if (width < 960) {
                      crossAxisCount = 2;
                    } else if (width < 1200) {
                      crossAxisCount = 3;
                    }

                    return GridView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: facultyProvider.faculties.length,
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: crossAxisCount,
                        crossAxisSpacing: 20,
                        mainAxisSpacing: 20,
                        childAspectRatio: isMobile ? 1.05 : 0.74,
                      ),
                      itemBuilder: (context, index) {
                        return FacultyCard(faculty: facultyProvider.faculties[index]);
                      },
                    );
                  }(),
              ],
            );
          },
        );
      },
    );
  }
}