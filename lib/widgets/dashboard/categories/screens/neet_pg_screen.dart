// import 'package:flutter/material.dart';
// import 'package:student_frontend/core/theme/app_colors.dart';

// class NeetPGScreen extends StatelessWidget {
//   const NeetPGScreen({super.key});

//   @override
//   Widget build(BuildContext context) {
//     return Scaffold(
//       backgroundColor: AppColors.background,
//       appBar: AppBar(
//         backgroundColor: Colors.white,
//         elevation: 0,
//         leading: IconButton(
//           icon: const Icon(Icons.arrow_back_ios_new, color: AppColors.primary),
//           onPressed: () => Navigator.pop(context),
//         ),
//         title: const Text(
//           "NEET PG Homeopathy",
//           style: TextStyle(
//             color: AppColors.textPrimary,
//             fontWeight: FontWeight.bold,
//           ),
//         ),
//       ),
//       body: SingleChildScrollView(
//         child: Column(
//           crossAxisAlignment: CrossAxisAlignment.start,
//           children: [
//             Container(
//               width: double.infinity,
//               decoration: const BoxDecoration(
//                 gradient: LinearGradient(
//                   colors: [AppColors.primaryLight, AppColors.accentLight],
//                   begin: Alignment.topLeft,
//                   end: Alignment.bottomRight,
//                 ),
//               ),
//               padding: const EdgeInsets.symmetric(horizontal: 40, vertical: 50),
//               child: Column(
//                 crossAxisAlignment: CrossAxisAlignment.start,
//                 children: [
//                   Container(
//                     padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
//                     decoration: BoxDecoration(
//                       color: AppColors.primary,
//                       borderRadius: BorderRadius.circular(20),
//                     ),
//                     child: const Text(
//                       "National Eligibility cum Entrance Test (PG)",
//                       style: TextStyle(
//                         color: Colors.white,
//                         fontSize: 14,
//                         fontWeight: FontWeight.bold,
//                       ),
//                     ),
//                   ),
//                   const SizedBox(height: 20),
//                   const Text(
//                     "NEET PG Comprehensive Batch",
//                     style: TextStyle(
//                       fontSize: 38,
//                       fontWeight: FontWeight.bold,
//                       color: AppColors.textPrimary,
//                       height: 1.2,
//                     ),
//                   ),
//                   const SizedBox(height: 12),
//                   const Text(
//                     "Complete guidance for Post Graduate medical aspirants with full syllabus coverage, previous year question analysis, and AI-driven mock tests.",
//                     style: TextStyle(
//                       fontSize: 18,
//                       color: AppColors.textSecondary,
//                       height: 1.5,
//                     ),
//                   ),
//                   const SizedBox(height: 28),
//                   ElevatedButton(
//                     onPressed: () {},
//                     style: ElevatedButton.styleFrom(
//                       backgroundColor: AppColors.primary,
//                       padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 16),
//                       shape: RoundedRectangleBorder(
//                         borderRadius: BorderRadius.circular(12),
//                       ),
//                     ),
//                     child: const Text("Enroll Now", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
//                   ),
//                 ],
//               ),
//             ),
//             const SizedBox(height: 40),
//             Padding(
//               padding: const EdgeInsets.symmetric(horizontal: 40),
//               child: Column(
//                 crossAxisAlignment: CrossAxisAlignment.start,
//                 children: [
//                   const Text(
//                     "Key Modules",
//                     style: TextStyle(
//                       fontSize: 26,
//                       fontWeight: FontWeight.bold,
//                       color: AppColors.textPrimary,
//                     ),
//                   ),
//                   const SizedBox(height: 20),
//                   _buildCurriculumTile("01", "Core Homoeopathy Subjects", "Organon, Materia Medica, Repertory, Pharmacy.", "120 Lectures"),
//                   _buildCurriculumTile("02", "Clinical & Allied Medical Subjects", "Medicine, Surgery, Obs & Gynae, Pathology, PSM, FMT.", "140 Lectures"),
//                   _buildCurriculumTile("03", "Test Series & Grand Mocks", "Full length simulated exams with All India Ranking.", "50 Tests"),
//                 ],
//               ),
//             ),
//             const SizedBox(height: 50),
//           ],
//         ),
//       ),
//     );
//   }

//   Widget _buildCurriculumTile(String num, String title, String desc, String duration) {
//     return Container(
//       margin: const EdgeInsets.only(bottom: 16),
//       decoration: BoxDecoration(
//         color: Colors.white,
//         borderRadius: BorderRadius.circular(16),
//         border: Border.all(color: AppColors.border),
//       ),
//       child: ExpansionTile(
//         leading: CircleAvatar(
//           backgroundColor: AppColors.primaryLight,
//           child: Text(
//             num,
//             style: const TextStyle(color: AppColors.primary, fontWeight: FontWeight.bold),
//           ),
//         ),
//         title: Text(
//           title,
//           style: const TextStyle(fontWeight: FontWeight.w600, color: AppColors.textPrimary),
//         ),
//         subtitle: Text(duration, style: const TextStyle(color: AppColors.textMuted, fontSize: 14)),
//         children: [
//           Padding(
//             padding: const EdgeInsets.only(left: 72, right: 24, bottom: 20),
//             child: Column(
//               crossAxisAlignment: CrossAxisAlignment.start,
//               children: [
//                 Text(desc, style: const TextStyle(color: AppColors.textSecondary, height: 1.4)),
//                 const SizedBox(height: 16),
//                 ElevatedButton(
//                   onPressed: () {},
//                   style: ElevatedButton.styleFrom(
//                     backgroundColor: AppColors.primary,
//                     shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
//                   ),
//                   child: const Text("Start Studying", style: TextStyle(color: Colors.white)),
//                 ),
//               ],
//             ),
//           ),
//         ],
//       ),
//     );
//   }
// }
