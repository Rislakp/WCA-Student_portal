import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class BrandTitle extends StatelessWidget {
  final bool isMobile;
  final Color textColor;
  final Color academyColor;

  const BrandTitle({
    super.key,
    this.isMobile = false,
    required this.textColor,
    required this.academyColor,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.center,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          "White Coat",
          style: GoogleFonts.inter(
            color: textColor,
            fontSize: isMobile ? 21 : 26,
            fontWeight: FontWeight.bold,
            height: 1.1,
          ),
        ),
        Text(
          "ACADEMY",
          style: GoogleFonts.inter(
            color: academyColor,
            fontSize: isMobile ? 12 : 14,
            fontWeight: FontWeight.bold,
            letterSpacing: 2.0,
          ),
        ),
      ],
    );
  }
}
