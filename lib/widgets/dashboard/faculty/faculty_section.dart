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

            final List<Faculty> displayFaculties = facultyProvider.faculties;
            final int totalFacultyCount = facultyProvider.faculties.isNotEmpty
                ? facultyProvider.faculties.length
                : 34;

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
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.circle, size: 8, color: AppColors.primary),
                      SizedBox(width: 8),
                      Text(
                        'Top Faculty',
                        style: TextStyle(
                          color: AppColors.primaryDark,
                          fontWeight: FontWeight.w600,
                          fontSize: 17,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),

                // Heading + "Meet all faculty" top-right action button
                if (isMobile) ...[
                  Text(
                    "Learn from India's finest medical educators.",
                    style: GoogleFonts.inter(
                      fontSize: 30,
                      fontWeight: FontWeight.bold,
                      height: 1.2,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 14),
                  OutlinedButton.icon(
                    onPressed: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => const FacultyScreen()),
                      );
                    },
                    style: OutlinedButton.styleFrom(
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(30)),
                      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                      side: const BorderSide(color: AppColors.border),
                      foregroundColor: AppColors.primary,
                    ),
                    label: Text('Meet all faculty ($totalFacultyCount)'),
                    icon: const Icon(Icons.arrow_forward_rounded, size: 16),
                    iconAlignment: IconAlignment.end,
                  ),
                ] else ...[
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: Text(
                          "Learn from India's finest\nmedical educators.",
                          style: GoogleFonts.inter(
                            fontSize: 40,
                            fontWeight: FontWeight.bold,
                            height: 1.2,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ),
                      OutlinedButton.icon(
                        onPressed: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(builder: (_) => const FacultyScreen()),
                          );
                        },
                        style: OutlinedButton.styleFrom(
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(30)),
                          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                          side: const BorderSide(color: AppColors.border),
                          foregroundColor: AppColors.primary,
                        ),
                        label: Text('Meet all faculty ($totalFacultyCount)'),
                        icon: const Icon(Icons.arrow_forward_rounded, size: 18),
                        iconAlignment: IconAlignment.end,
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 28),

                if (facultyProvider.isLoading && facultyProvider.faculties.isEmpty)
                  const Center(
                    child: Padding(
                      padding: EdgeInsets.symmetric(vertical: 60),
                      child: CircularProgressIndicator(color: AppColors.primary),
                    ),
                  )
                else if (facultyProvider.error != null)
                  Center(
                    child: Padding(
                      padding: EdgeInsets.symmetric(vertical: 60),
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
                else if (displayFaculties.isEmpty)
                  const Center(
                    child: Padding(
                      padding: EdgeInsets.symmetric(vertical: 60),
                      child: Text('No faculty found'),
                    ),
                  )
                else
                  // Single Horizontal Row Layout
                  SizedBox(
                    height: 335,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      physics: const BouncingScrollPhysics(),
                      itemCount: displayFaculties.length,
                      separatorBuilder: (context, index) => const SizedBox(width: 20),
                      itemBuilder: (context, index) {
                        return SizedBox(
                          width: 280,
                          child: FacultyCard(faculty: displayFaculties[index]),
                        );
                      },
                    ),
                  ),
              ],
            );
          },
        );
      },
    );
  }
}