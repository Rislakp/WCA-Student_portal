import 'package:student_frontend/widgets/common_widgetts.dart/import.dart';

class FacultyScreen extends StatefulWidget {
  const FacultyScreen({super.key});

  @override
  State<FacultyScreen> createState() => _FacultyScreenState();
}

class _FacultyScreenState extends State<FacultyScreen> {
  final TextEditingController _searchController = TextEditingController();

  final List<String> _subjects = [
    'All',
    'Materia Medica',
    'Organon',
    'Practice of Medicine',
    'Surgery',
    'Gynec & Obs',
    'Physiology',
    'Pathology',
    'Anatomy',
    'Pharmacy',
    'FMT',
    'Repertory',
    'SPM',
  ];

  final List<String> _qualifications = ['All', 'MD', 'BHMS'];
  final List<String> _certifications = ['All', 'AIAPGET', 'KPSC', 'UPSC', 'NTET'];

  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      if (mounted) {
        final provider = context.read<FacultyProvider>();
        if (provider.faculties.isEmpty) {
          provider.fetchFaculties();
        }
      }
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final facultyProvider = context.watch<FacultyProvider>();
    final double width = MediaQuery.of(context).size.width;
    final bool isMobile = width < 640;
    final bool isTablet = width >= 640 && width < 1080;

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: const CustomAppBar(),
      body: SingleChildScrollView(
        child: Column(
          children: [


            // Search & Filter Bar
            Padding(
              padding: EdgeInsets.symmetric(
                horizontal: isMobile ? 16 : (isTablet ? 28 : 48),
                vertical: 28,
              ),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1360),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Faculty',
                          style: TextStyle(fontSize: 32, fontWeight: FontWeight.bold, color: Colors.black87),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Learn from India\'s Premier Medical & Homeopathy Educators.',
                          style: TextStyle(fontSize: 16, color: Colors.grey[700]),
                        ),
                        const SizedBox(height: 24),
                        const Divider(),
                        const SizedBox(height: 24),
                      ],
                    ),

                    // Faculty Grid
                    if (facultyProvider.isLoading)
                      const Center(
                        child: Padding(
                          padding: EdgeInsets.symmetric(vertical: 80),
                          child: CircularProgressIndicator(color: AppColors.primary),
                        ),
                      )
                    else if (facultyProvider.filteredFaculties.isEmpty)
                      Center(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 60),
                          child: Column(
                            children: [
                              const Icon(Icons.search_off_rounded, size: 48, color: Color(0xFF94A3B8)),
                              const SizedBox(height: 12),
                              Text(
                                "No faculty match the selected criteria.",
                                style: GoogleFonts.inter(
                                  fontSize: 20,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.textPrimary,
                                ),
                              ),
                              const SizedBox(height: 8),
                              ElevatedButton(
                                onPressed: () {
                                  _searchController.clear();
                                  facultyProvider.resetFilters();
                                },
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: AppColors.primary,
                                  foregroundColor: Colors.white,
                                ),
                                child: const Text("Clear Filters"),
                              ),
                            ],
                          ),
                        ),
                      )
                    else
                      () {
                        int crossAxisCount = 4;
                        if (width < 600) {
                          crossAxisCount = 1;
                        } else if (width < 960) {
                          crossAxisCount = 2;
                        } else if (width < 1280) {
                          crossAxisCount = 3;
                        }

                        return GridView.builder(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          itemCount: facultyProvider.filteredFaculties.length,
                          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: crossAxisCount,
                            crossAxisSpacing: 20,
                            mainAxisSpacing: 20,
                            mainAxisExtent: 325,
                          ),
                          itemBuilder: (context, index) {
                            return FacultyCard(
                              faculty: facultyProvider.filteredFaculties[index],
                            );
                          },
                        );
                      }(),
                  ],
                ),
              ),
            ),
            // const SizedBox(height: 60),
            // const AppFooter(),
          ],
        ),
      ),
    );
  }
}