import 'package:student_frontend/widgets/common_widgetts.dart/import.dart';

class StatsCard extends StatelessWidget {
  final StatsModel stat;
  final bool isCompact;

  const StatsCard({
    super.key,
    required this.stat,
    this.isCompact = false,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            stat.count,
            style: GoogleFonts.inter(
              fontSize: isCompact ? 36 : 52,
              fontWeight: FontWeight.w800,
              color: AppColors.primary,
              letterSpacing: -0.5,
            ),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          stat.title,
          style: GoogleFonts.inter(
            fontSize: isCompact ? 17 : 20,
            color: AppColors.textSecondary,
            fontWeight: FontWeight.w600,
          ),
          textAlign: TextAlign.center,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
      ],
    );
  }
}