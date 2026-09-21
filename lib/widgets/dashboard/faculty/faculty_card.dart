import 'package:student_frontend/widgets/common_widgetts.dart/import.dart';

class FacultyCard extends StatefulWidget {
  final Faculty faculty;

  const FacultyCard({super.key, required this.faculty});

  @override
  State<FacultyCard> createState() => _FacultyCardState();
}

class _FacultyCardState extends State<FacultyCard> {
  bool _isHovered = false;

  void _showFacultyDetailsModal(BuildContext context) {
    showDialog(
      context: context,
      builder: (context) => _FacultyDetailsDialog(faculty: widget.faculty),
    );
  }

  @override
  Widget build(BuildContext context) {
    final f = widget.faculty;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      child: GestureDetector(
        onTap: () => _showFacultyDetailsModal(context),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(vertical: 22, horizontal: 18),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: _isHovered ? AppColors.primary : AppColors.border,
              width: _isHovered ? 1.5 : 1.0,
            ),
            boxShadow: _isHovered ? AppColors.hoverShadow : AppColors.softShadow,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // Avatar
              _buildAvatar(f),
              const SizedBox(height: 12),

              // Name
              Text(
                f.name,
                style: GoogleFonts.inter(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: AppColors.textPrimary,
                ),
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 4),

              // Qualification & Designation
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: AppColors.primaryLight,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: AppColors.primaryBorder),
                    ),
                    child: Text(
                      f.qualification,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                        color: AppColors.primaryDark,
                      ),
                    ),
                  ),
                  if (f.designation != null && f.designation!.isNotEmpty) ...[
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        f.designation!,
                        style: GoogleFonts.inter(
                          fontSize: 14,
                          color: AppColors.textSecondary,
                          fontWeight: FontWeight.w500,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 12),

              // Subjects
              if (f.subjects.isNotEmpty)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.menu_book_rounded, size: 14, color: AppColors.primary),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          f.subjects.join(' · '),
                          style: GoogleFonts.inter(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: const Color(0xFF1E293B),
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                )
              else
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                  ),
                  child: Text(
                    "Homeopathy & Clinical Science",
                    style: GoogleFonts.inter(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                      color: AppColors.textMuted,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),

              const SizedBox(height: 10),

              // Certifications chips
              if (f.certifications.isNotEmpty)
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 4,
                  runSpacing: 4,
                  children: f.certifications.take(3).map((cert) {
                    return Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFAEBED), // Soft Wine tint
                        borderRadius: BorderRadius.circular(4),
                        border: Border.all(color: const Color(0xFFDCAAB1)),
                      ),
                      child: Text(
                        cert,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF5F0515), // Deep Wine
                        ),
                      ),
                    );
                  }).toList(),
                )
              else if (f.tags.isNotEmpty)
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 4,
                  children: f.tags.take(2).map((t) {
                    return Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: AppColors.primaryLight,
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        t,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: AppColors.primaryDark,
                        ),
                      ),
                    );
                  }).toList(),
                ),

              const Spacer(),

              // "View Profile" Action Button
              SizedBox(
                width: double.infinity,
                height: 38,
                child: OutlinedButton.icon(
                  onPressed: () => _showFacultyDetailsModal(context),
                  style: OutlinedButton.styleFrom(
                    backgroundColor: _isHovered ? AppColors.primary : Colors.white,
                    foregroundColor: _isHovered ? Colors.white : AppColors.primaryDark,
                    side: BorderSide(
                      color: _isHovered ? AppColors.primary : AppColors.border,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                  ),
                  icon: Icon(
                    Icons.account_circle_outlined,
                    size: 16,
                    color: _isHovered ? Colors.white : AppColors.primary,
                  ),
                  label: Text(
                    "View Profile",
                    style: GoogleFonts.inter(
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildAvatar(Faculty f) {
    final String avatarUrl = (f.avatarUrl ?? f.imageUrl ?? '').trim();
    final bool hasAvatar = avatarUrl.isNotEmpty;

    return Container(
      width: 72,
      height: 72,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: AppColors.primaryBorder, width: 2),
      ),
      child: CircleAvatar(
        radius: 34,
        backgroundColor: const Color(0xFFFBF2DE),
        backgroundImage: hasAvatar ? NetworkImage(avatarUrl) : null,
        onBackgroundImageError: hasAvatar ? (_, __) {} : null,
        child: !hasAvatar
            ? Center(
                child: Text(
                  _getInitials(f.name),
                  style: GoogleFonts.inter(
                    color: AppColors.primaryDark,
                    fontWeight: FontWeight.w800,
                    fontSize: 22,
                  ),
                ),
              )
            : null,
      ),
    );
  }

  String _getInitials(String name) {
    final cleaned = name.replaceAll('Dr. ', '').replaceAll('Dr.', '').trim();
    final parts = cleaned.split(' ');
    if (parts.length >= 2) {
      return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
    } else if (parts.isNotEmpty && parts[0].isNotEmpty) {
      return parts[0].substring(0, parts[0].length.clamp(1, 2)).toUpperCase();
    }
    return 'DR';
  }
}

// -----------------------------------------------------------------------------
// Detailed Faculty Profile Dialog (Comprehensive Information)
// -----------------------------------------------------------------------------
class _FacultyDetailsDialog extends StatelessWidget {
  final Faculty faculty;

  const _FacultyDetailsDialog({required this.faculty});

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.of(context).size.width;
    final isMobile = width < 600;

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: EdgeInsets.symmetric(
        horizontal: isMobile ? 16 : 32,
        vertical: 24,
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 680),
        child: Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(24),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.15),
                blurRadius: 30,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Header Banner with Wine Gradient
              Container(
                padding: const EdgeInsets.all(24),
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    colors: [Color(0xFF5F0515), Color(0xFF2C070E)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.only(
                    topLeft: Radius.circular(24),
                    topRight: Radius.circular(24),
                  ),
                ),
                child: Row(
                  children: [
                    () {
                      final String dialogAvatarUrl = (faculty.avatarUrl ?? faculty.imageUrl ?? '').trim();
                      final bool hasDialogAvatar = dialogAvatarUrl.isNotEmpty;

                      return Container(
                        width: 64,
                        height: 64,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 2),
                        ),
                        child: CircleAvatar(
                          radius: 30,
                          backgroundColor: const Color(0xFFBD851E),
                          backgroundImage: hasDialogAvatar ? NetworkImage(dialogAvatarUrl) : null,
                          onBackgroundImageError: hasDialogAvatar ? (_, __) {} : null,
                          child: !hasDialogAvatar
                              ? Center(
                                  child: Text(
                                    faculty.name.contains('Dr.') ? 'Dr' : 'MD',
                                    style: GoogleFonts.inter(
                                      color: Colors.white,
                                      fontWeight: FontWeight.bold,
                                      fontSize: 22,
                                    ),
                                  ),
                                )
                              : null,
                        ),
                      );
                    }(),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            faculty.name,
                            style: GoogleFonts.inter(
                              color: Colors.white,
                              fontSize: isMobile ? 20 : 24,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFBD851E),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  faculty.qualification,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 14,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                              if (faculty.designation != null) ...[
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    faculty.designation!,
                                    style: const TextStyle(
                                      color: Color(0xFFE2E8F0),
                                      fontSize: 15,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close_rounded, color: Colors.white70),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
              ),

              // Scrollable Details Body
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Subjects Section
                      if (faculty.subjects.isNotEmpty) ...[
                        _buildSectionHeader(Icons.menu_book_rounded, "Subjects & Specializations"),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: faculty.subjects.map((subj) {
                            return Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                              decoration: BoxDecoration(
                                color: AppColors.primaryLight,
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: AppColors.primaryBorder),
                              ),
                              child: Text(
                                subj,
                                style: const TextStyle(
                                  color: AppColors.primaryDark,
                                  fontWeight: FontWeight.w600,
                                  fontSize: 13,
                                ),
                              ),
                            );
                          }).toList(),
                        ),
                        const SizedBox(height: 20),
                      ],

                      // Courses & Classes
                      if (faculty.courses.isNotEmpty) ...[
                        _buildSectionHeader(Icons.cast_for_education_rounded, "Courses & Batches Taught"),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: faculty.courses.map((course) {
                            return Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF1F5F9),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: const Color(0xFFCBD5E1)),
                              ),
                              child: Text(
                                course,
                                style: const TextStyle(
                                  color: Color(0xFF334155),
                                  fontWeight: FontWeight.w600,
                                  fontSize: 13,
                                ),
                              ),
                            );
                          }).toList(),
                        ),
                        const SizedBox(height: 20),
                      ],

                      // Academic Background (UG & PG College)
                      _buildSectionHeader(Icons.account_balance_rounded, "Academic Education"),
                      const SizedBox(height: 10),
                      _buildInfoRow(
                        "Undergraduate (UG):",
                        faculty.ugCollege != null && faculty.ugCollege!.isNotEmpty
                            ? faculty.ugCollege!
                            : "Not provided",
                      ),
                      const SizedBox(height: 6),
                      _buildInfoRow(
                        "Postgraduate (PG):",
                        faculty.pgCollege != null && faculty.pgCollege!.isNotEmpty
                            ? faculty.pgCollege!
                            : "Not provided",
                      ),
                      const SizedBox(height: 20),

                      // Certifications & Competitive Exams
                      if (faculty.certifications.isNotEmpty) ...[
                        _buildSectionHeader(Icons.verified_rounded, "Exams & Certifications Qualified"),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: faculty.certifications.map((cert) {
                            return Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                color: const Color(0xFFFAEBED),
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(color: const Color(0xFFDCAAB1)),
                              ),
                              child: Text(
                                cert,
                                style: const TextStyle(
                                  color: Color(0xFF5F0515),
                                  fontWeight: FontWeight.bold,
                                  fontSize: 12,
                                ),
                              ),
                            );
                          }).toList(),
                        ),
                        const SizedBox(height: 20),
                      ],

                      // Additional Certifications & Honors
                      if (faculty.additionalCertifications != null &&
                          faculty.additionalCertifications!.isNotEmpty) ...[
                        _buildSectionHeader(Icons.military_tech_rounded, "Honors & Additional Certifications"),
                        const SizedBox(height: 8),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFDF7EB),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: const Color(0xFFE8CF98)),
                          ),
                          child: Text(
                            faculty.additionalCertifications!,
                            style: GoogleFonts.inter(
                              fontSize: 13,
                              color: const Color(0xFF8D6211),
                              fontWeight: FontWeight.w600,
                              height: 1.4,
                            ),
                          ),
                        ),
                        const SizedBox(height: 20),
                      ],
                    ],
                  ),
                ),
              ),

              // Bottom Close Button
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
                decoration: const BoxDecoration(
                  color: Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.only(
                    bottomLeft: Radius.circular(24),
                    bottomRight: Radius.circular(24),
                  ),
                  border: Border(top: BorderSide(color: Color(0xFFE2E8F0))),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    ElevatedButton(
                      onPressed: () => Navigator.pop(context),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF5F0515),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                      child: const Text("Close Profile", style: TextStyle(fontWeight: FontWeight.bold)),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSectionHeader(IconData icon, String title) {
    return Row(
      children: [
        Icon(icon, size: 18, color: const Color(0xFF5F0515)),
        const SizedBox(width: 8),
        Text(
          title,
          style: GoogleFonts.inter(
            fontSize: 16,
            fontWeight: FontWeight.bold,
            color: const Color(0xFF0F172A),
          ),
        ),
      ],
    );
  }

  Widget _buildInfoRow(String label, String value) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 140,
          child: Text(
            label,
            style: GoogleFonts.inter(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: const Color(0xFF64748B),
            ),
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: GoogleFonts.inter(
              fontSize: 15,
              fontWeight: FontWeight.w500,
              color: const Color(0xFF1E293B),
            ),
          ),
        ),
      ],
    );
  }
}
