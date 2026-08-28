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
            // Hero Banner for Faculty Page
            Container(
              width: double.infinity,
              padding: EdgeInsets.symmetric(
                horizontal: isMobile ? 20 : (isTablet ? 36 : 60),
                vertical: isMobile ? 36 : 56,
              ),
              decoration: const BoxDecoration(
                color: Color(0xFFFDF7EB), // Warm Gold Tint
                border: Border(bottom: BorderSide(color: Color(0xFFE8CF98))),
              ),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1360),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                        decoration: BoxDecoration(
                          color: AppColors.primary,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: const Text(
                          "ESTEEMED ACADEMIC FACULTY",
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 1.2,
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                      Text(
                        "Learn from India's Premier Medical & Homeopathy Educators",
                        style: GoogleFonts.inter(
                          fontSize: isMobile ? 30 : (isTablet ? 36 : 44),
                          fontWeight: FontWeight.w800,
                          color: const Color(0xFF0F172A),
                          height: 1.15,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        "34 distinguished professors, gold medalists, medical officers, and national rankers dedicated to your entrance & clinical mastery.",
                        style: GoogleFonts.inter(
                          fontSize: isMobile ? 18 : 20,
                          color: const Color(0xFF475569),
                          height: 1.5,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),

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
                    // Search Input
                    Container(
                      height: 52,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: AppColors.border),
                        boxShadow: AppColors.softShadow,
                      ),
                      child: TextField(
                        controller: _searchController,
                        onChanged: (val) => facultyProvider.setSearchQuery(val),
                        style: GoogleFonts.inter(fontSize: 18, color: AppColors.textPrimary),
                        decoration: InputDecoration(
                          hintText: "Search faculty by name, subject, college, or exam...",
                          hintStyle: GoogleFonts.inter(color: AppColors.textMuted, fontSize: 17),
                          prefixIcon: const Icon(Icons.search_rounded, color: AppColors.primary),
                          suffixIcon: _searchController.text.isNotEmpty
                              ? IconButton(
                                  icon: const Icon(Icons.clear_rounded, size: 18),
                                  onPressed: () {
                                    _searchController.clear();
                                    facultyProvider.setSearchQuery('');
                                  },
                                )
                              : null,
                          border: InputBorder.none,
                          contentPadding: const EdgeInsets.symmetric(vertical: 16),
                        ),
                      ),
                    ),
                    const SizedBox(height: 18),

                    // Filter Chips: Subjects
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: _subjects.map((subj) {
                          final isSelected = facultyProvider.selectedSubject == subj;
                          return Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: FilterChip(
                              label: Text(subj),
                              selected: isSelected,
                              onSelected: (_) => facultyProvider.setSelectedSubject(subj),
                              selectedColor: AppColors.primary,
                              labelStyle: TextStyle(
                                color: isSelected ? Colors.white : AppColors.textPrimary,
                                fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                                fontSize: 16,
                              ),
                              backgroundColor: const Color(0xFFF1F5F9),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(20),
                                side: BorderSide(
                                  color: isSelected ? AppColors.primary : AppColors.border,
                                ),
                              ),
                              showCheckmark: false,
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                    const SizedBox(height: 10),

                    // Filter Chips: Qualification & Exam
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        const Text(
                          "Degree:",
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF64748B),
                          ),
                        ),
                        ..._qualifications.map((qual) {
                          final isSelected = facultyProvider.selectedQualification == qual;
                          return ChoiceChip(
                            label: Text(qual),
                            selected: isSelected,
                            onSelected: (_) => facultyProvider.setSelectedQualification(qual),
                            selectedColor: const Color(0xFF5F0515), // Deep Wine
                            labelStyle: TextStyle(
                              color: isSelected ? Colors.white : const Color(0xFF334155),
                              fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                              fontSize: 15,
                            ),
                            backgroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                              side: BorderSide(
                                color: isSelected
                                    ? const Color(0xFF5F0515)
                                    : const Color(0xFFCBD5E1),
                              ),
                            ),
                            showCheckmark: false,
                          );
                        }),
                        const SizedBox(width: 12),
                        const Text(
                          "Exam:",
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF64748B),
                          ),
                        ),
                        ..._certifications.map((cert) {
                          final isSelected = facultyProvider.selectedCertification == cert;
                          return ChoiceChip(
                            label: Text(cert),
                            selected: isSelected,
                            onSelected: (_) => facultyProvider.setSelectedCertification(cert),
                            selectedColor: AppColors.primary,
                            labelStyle: TextStyle(
                              color: isSelected ? Colors.white : const Color(0xFF334155),
                              fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                              fontSize: 15,
                            ),
                            backgroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                              side: BorderSide(
                                color: isSelected ? AppColors.primary : const Color(0xFFCBD5E1),
                              ),
                            ),
                            showCheckmark: false,
                          );
                        }),
                        if (facultyProvider.searchQuery.isNotEmpty ||
                            facultyProvider.selectedSubject != 'All' ||
                            facultyProvider.selectedQualification != 'All' ||
                            facultyProvider.selectedCertification != 'All')
                          TextButton.icon(
                            onPressed: () {
                              _searchController.clear();
                              facultyProvider.resetFilters();
                            },
                            icon: const Icon(Icons.refresh_rounded, size: 14),
                            label: const Text("Reset Filters", style: TextStyle(fontSize: 16)),
                            style: TextButton.styleFrom(
                              foregroundColor: const Color(0xFF5F0515),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 28),

                    // Results Count
                    Text(
                      "Showing ${facultyProvider.filteredFaculties.length} Educators",
                      style: GoogleFonts.inter(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: AppColors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 16),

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
            const SizedBox(height: 60),
            const AppFooter(),
          ],
        ),
      ),
    );
  }
}