// import 'dart:async';
// import 'package:flutter/material.dart';
// import 'package:google_fonts/google_fonts.dart';
// import 'package:student_frontend/core/theme/app_colors.dart';
// import 'package:student_frontend/pages/courses/courses_screen.dart';

// class DemoItem {
//   final String title;
//   final String faculty;
//   final String duration;
//   final double rating;
//   final int studentsCount;
//   final String imagePath;
//   final List<Color> gradientColors;
//   final bool isLive;

//   const DemoItem({
//     required this.title,
//     required this.faculty,
//     required this.duration,
//     required this.rating,
//     required this.studentsCount,
//     required this.imagePath,
//     required this.gradientColors,
//     this.isLive = false,
//   });
// }

// class DemoClassVideo extends StatefulWidget {
//   const DemoClassVideo({super.key});

//   @override
//   State<DemoClassVideo> createState() => _DemoClassVideoState();
// }

// class _DemoClassVideoState extends State<DemoClassVideo> {
//   final List<DemoItem> _items = const [
//     DemoItem(
//       title: 'AIAPGET Crash Course · Organon Marathon',
//       faculty: 'Dr. Aditya Sharma (AIR 3)',
//       duration: '1.5 Hours Preview',
//       rating: 4.9,
//       studentsCount: 1420,
//       imagePath: 'assets/demo/demo1.jpg',
//       gradientColors: [Color(0xFFBD851E), Color(0xFF5F0515)],
//       isLive: true,
//     ),
//     DemoItem(
//       title: 'Clinical Practice of Medicine & Therapeutics',
//       faculty: 'Dr. Sanjay Sen (MD)',
//       duration: '2.0 Hours Preview',
//       rating: 4.8,
//       studentsCount: 980,
//       imagePath: 'assets/demo/demo2.jpg',
//       gradientColors: [Color(0xFF5F0515), Color(0xFF2C070E)],
//     ),
//     DemoItem(
//       title: 'Materia Medica High-Yield Drug Pictures',
//       faculty: 'Dr. Priya Ramachandran',
//       duration: '1.0 Hour Preview',
//       rating: 4.9,
//       studentsCount: 1250,
//       imagePath: 'assets/demo/demo3.jpg',
//       gradientColors: [Color(0xFFBD851E), Color(0xFF8D6211)],
//       isLive: true,
//     ),
//     DemoItem(
//       title: 'Repertory & Case Analysis Masterclass',
//       faculty: 'Dr. Vivek Kumar (MD)',
//       duration: '2.5 Hours Preview',
//       rating: 4.7,
//       studentsCount: 1100,
//       imagePath: 'assets/demo/demo4.jpg',
//       gradientColors: [Color(0xFF8D6211), Color(0xFF5F0515)],
//     ),
//     DemoItem(
//       title: 'Anatomy & Physiology Entrance Foundation',
//       faculty: 'Dr. Amit Trivedi',
//       duration: '1.5 Hours Preview',
//       rating: 4.6,
//       studentsCount: 670,
//       imagePath: 'assets/demo/demo5.jpg',
//       gradientColors: [Color(0xFF5F0515), Color(0xFF750A1C)],
//     ),
//   ];

//   late PageController _pageController;
//   int _currentIndex = 0;
//   Timer? _autoPlayTimer;
//   bool _isUserInteracting = false;

//   @override
//   void initState() {
//     super.initState();
//     // Use viewportFraction: 1.0 to ensure only ONE main video card is fully visible
//     _pageController = PageController(
//       initialPage: 0,
//       viewportFraction: 1.0,
//     );
//     _startTimer();
//   }

//   void _startTimer() {
//     _autoPlayTimer?.cancel();
//     _autoPlayTimer = Timer.periodic(const Duration(seconds: 6), (timer) {
//       if (!mounted || _isUserInteracting) return;
//       if (_pageController.hasClients && _pageController.page != null) {
//         final int next = (_currentIndex + 1) % _items.length;
//         _pageController.animateToPage(
//           next,
//           duration: const Duration(milliseconds: 500),
//           curve: Curves.easeInOutCubic,
//         );
//       }
//     });
//   }

//   void _nextPage() {
//     final int next = (_currentIndex + 1) % _items.length;
//     _pageController.animateToPage(
//       next,
//       duration: const Duration(milliseconds: 400),
//       curve: Curves.easeInOutCubic,
//     );
//   }

//   void _previousPage() {
//     final int prev = (_currentIndex - 1 + _items.length) % _items.length;
//     _pageController.animateToPage(
//       prev,
//       duration: const Duration(milliseconds: 400),
//       curve: Curves.easeInOutCubic,
//     );
//   }

//   @override
//   void dispose() {
//     _autoPlayTimer?.cancel();
//     _pageController.dispose();
//     super.dispose();
//   }

//   void _showVideoPlayerModal(BuildContext context, DemoItem item) {
//     showDialog(
//       context: context,
//       builder: (context) => Dialog(
//         backgroundColor: Colors.transparent,
//         insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
//         child: ConstrainedBox(
//           constraints: const BoxConstraints(maxWidth: 800),
//           child: Container(
//             decoration: BoxDecoration(
//               color: const Color(0xFF0F172A),
//               borderRadius: BorderRadius.circular(20),
//               border: Border.all(color: const Color(0xFF334155)),
//             ),
//             child: Column(
//               mainAxisSize: MainAxisSize.min,
//               children: [
//                 // Modal Top Bar
//                 Padding(
//                   padding:
//                       const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
//                   child: Row(
//                     mainAxisAlignment: MainAxisAlignment.spaceBetween,
//                     children: [
//                       Expanded(
//                         child: Text(
//                           item.title,
//                           style: GoogleFonts.inter(
//                             color: Colors.white,
//                             fontSize: 20,
//                             fontWeight: FontWeight.bold,
//                           ),
//                           maxLines: 1,
//                           overflow: TextOverflow.ellipsis,
//                         ),
//                       ),
//                       IconButton(
//                         icon: const Icon(Icons.close_rounded,
//                             color: Colors.white70),
//                         onPressed: () => Navigator.pop(context),
//                       ),
//                     ],
//                   ),
//                 ),

//                 // Video Screen Preview Box
//                 AspectRatio(
//                   aspectRatio: 16 / 9,
//                   child: Container(
//                     decoration: BoxDecoration(
//                       color: const Color(0xFF17222F), // Secondary theme background fallback
//                       borderRadius: BorderRadius.circular(12),
//                     ),
//                     child: ClipRRect(
//                       borderRadius: BorderRadius.circular(12),
//                       child: Stack(
//                         alignment: Alignment.center,
//                         children: [
//                           Container(
//                             decoration: BoxDecoration(
//                               gradient: LinearGradient(
//                                 colors: item.gradientColors,
//                                 begin: Alignment.topLeft,
//                                 end: Alignment.bottomRight,
//                               ),
//                             ),
//                             child: Center(
//                             child: Column(
//                               mainAxisSize: MainAxisSize.min,
//                               children: [
//                                 const Icon(
//                                   Icons.play_circle_fill_rounded,
//                                   size: 64,
//                                   color: Colors.white,
//                                 ),
//                                 const SizedBox(height: 12),
//                                 Text(
//                                   "Demo Lecture Preview",
//                                   style: GoogleFonts.inter(
//                                     color: Colors.white,
//                                     fontSize: 20,
//                                     fontWeight: FontWeight.w600,
//                                   ),
//                                 ),
//                                 const SizedBox(height: 4),
//                                 Text(
//                                   item.faculty,
//                                   style: GoogleFonts.inter(
//                                     color: Colors.white70,
//                                     fontSize: 17,
//                                   ),
//                                 ),
//                               ],
//                             ),
//                           ),
//                         ),
//                       ],
//                     ),
//                   ),
//                 ),

//                 // Modal Footer
//                 Padding(
//                   padding: const EdgeInsets.all(20),
//                   child: Row(
//                     mainAxisAlignment: MainAxisAlignment.spaceBetween,
//                     children: [
//                       Row(
//                         children: [
//                           const Icon(Icons.timer_outlined,
//                               size: 16, color: Color(0xFFBD851E)),
//                           const SizedBox(width: 6),
//                           Text(
//                             item.duration,
//                             style: GoogleFonts.inter(
//                                 color: Colors.white70, fontSize: 17),
//                           ),
//                         ],
//                       ),
//                       ElevatedButton(
//                         onPressed: () {
//                           Navigator.pop(context);
//                           Navigator.push(
//                             context,
//                             MaterialPageRoute(
//                                 builder: (_) => const CoursesScreen()),
//                           );
//                         },
//                         style: ElevatedButton.styleFrom(
//                           backgroundColor: const Color(0xFFBD851E),
//                           foregroundColor: Colors.white,
//                           shape: RoundedRectangleBorder(
//                               borderRadius: BorderRadius.circular(10)),
//                         ),
//                         child: const Text("Enroll in Full Course",
//                             style: TextStyle(fontWeight: FontWeight.bold)),
//                       ),
//                     ],
//                   ),
//                 ),
//               ],
//             ),
//           ),
//         ),
//       ),
//     );
//   }

//   @override
//   Widget build(BuildContext context) {
//     final width = MediaQuery.sizeOf(context).width;
//     final isSmallMobile = width < 480;
//     final isMobile = width < 768;
//     final isTablet = width >= 768 && width < 1024;

//     // Generous, safe height to completely prevent any RenderFlex bottom overflow
//     final double cardHeight = isSmallMobile
//         ? 460
//         : isMobile
//             ? 480
//             : isTablet
//                 ? 480
//                 : 480;
//     return Container(
//       width: double.infinity,
//       color: Colors.white,
//       child: Column(
//         crossAxisAlignment: CrossAxisAlignment.start,
//         mainAxisSize: MainAxisSize.min,
//         children: [
//           // 1. Clean Section Header with Navigation Controls
//           Row(
//             mainAxisAlignment: MainAxisAlignment.spaceBetween,
//             crossAxisAlignment: CrossAxisAlignment.center,
//             children: [
//               Row(
//                 mainAxisSize: MainAxisSize.min,
//                 children: [
//                   Container(
//                     padding:
//                         const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
//                     decoration: BoxDecoration(
//                       color: AppColors.primaryLight,
//                       borderRadius: BorderRadius.circular(6),
//                       border: Border.all(color: AppColors.primaryBorder),
//                     ),
//                     child: Row(
//                       mainAxisSize: MainAxisSize.min,
//                       children: const [
//                         Icon(Icons.play_circle_outline_rounded,
//                             size: 13, color: AppColors.primaryDark),
//                         SizedBox(width: 5),
//                         Text(
//                           "FREE DEMO PREVIEW",
//                           style: TextStyle(
//                             fontSize: 14,
//                             fontWeight: FontWeight.w800,
//                             color: AppColors.primaryDark,
//                             letterSpacing: 0.8,
//                           ),
//                         ),
//                       ],
//                     ),
//                   ),
//                 ],
//               ),
//               // Previous / Next Arrow Controls
//               Row(
//                 mainAxisSize: MainAxisSize.min,
//                 children: [
//                   _NavCircleButton(
//                     icon: Icons.chevron_left_rounded,
//                     onTap: _previousPage,
//                   ),
//                   const SizedBox(width: 6),
//                   _NavCircleButton(
//                     icon: Icons.chevron_right_rounded,
//                     onTap: _nextPage,
//                   ),
//                 ],
//               ),
//             ],
//           ),

//           const SizedBox(height: 12),

//           // 2. Focused Single-Card PageView (viewportFraction: 1.0)
//           SizedBox(
//             height: cardHeight,
//             child: Listener(
//               onPointerDown: (_) => setState(() => _isUserInteracting = true),
//               onPointerUp: (_) {
//                 setState(() => _isUserInteracting = false);
//                 _startTimer();
//               },
//               child: PageView.builder(
//                 controller: _pageController,
//                 itemCount: _items.length,
//                 onPageChanged: (index) {
//                   setState(() {
//                     _currentIndex = index;
//                   });
//                 },
//                 itemBuilder: (context, index) {
//                   final item = _items[index];
//                   return _SingleDemoCard(
//                     item: item,
//                     onPlay: () => _showVideoPlayerModal(context, item),
//                     onViewCourse: () {
//                       Navigator.push(
//                         context,
//                         MaterialPageRoute(
//                             builder: (_) => const CoursesScreen()),
//                       );
//                     },
//                   );
//                 },
//               ),
//             ),
//           ),

//           const SizedBox(height: 12),

//           // 3. Compact Bottom Carousel Indicator Dots
//           Center(
//             child: Row(
//               mainAxisAlignment: MainAxisAlignment.center,
//               children: List.generate(_items.length, (index) {
//                 final isSelected = _currentIndex == index;
//                 return GestureDetector(
//                   onTap: () {
//                     _pageController.animateToPage(
//                       index,
//                       duration: const Duration(milliseconds: 350),
//                       curve: Curves.easeInOutCubic,
//                     );
//                   },
//                   child: AnimatedContainer(
//                     duration: const Duration(milliseconds: 250),
//                     margin: const EdgeInsets.symmetric(horizontal: 3),
//                     height: 5,
//                     width: isSelected ? 22 : 6,
//                     decoration: BoxDecoration(
//                       color: isSelected
//                           ? AppColors.primary
//                           : const Color(0xFFCBD5E1),
//                       borderRadius: BorderRadius.circular(10),
//                     ),
//                   ),
//                 );
//               }),
//             ),
//           ),
//         ],
//       ),
//     );
//   }
// }

// // -----------------------------------------------------------------------------
// // Helper: Compact Circular Navigation Arrow Button
// // -----------------------------------------------------------------------------
// class _NavCircleButton extends StatefulWidget {
//   final IconData icon;
//   final VoidCallback onTap;

//   const _NavCircleButton({required this.icon, required this.onTap});

//   @override
//   State<_NavCircleButton> createState() => _NavCircleButtonState();
// }

// class _NavCircleButtonState extends State<_NavCircleButton> {
//   bool _isHovered = false;

//   @override
//   Widget build(BuildContext context) {
//     return MouseRegion(
//       cursor: SystemMouseCursors.click,
//       onEnter: (_) => setState(() => _isHovered = true),
//       onExit: (_) => setState(() => _isHovered = false),
//       child: GestureDetector(
//         onTap: widget.onTap,
//         child: AnimatedContainer(
//           duration: const Duration(milliseconds: 150),
//           width: 32,
//           height: 32,
//           decoration: BoxDecoration(
//             shape: BoxShape.circle,
//             color: _isHovered ? AppColors.primary : Colors.white,
//             border: Border.all(
//               color: _isHovered ? AppColors.primary : AppColors.border,
//             ),
//             boxShadow: AppColors.softShadow,
//           ),
//           child: Icon(
//             widget.icon,
//             size: 18,
//             color: _isHovered ? Colors.white : AppColors.textPrimary,
//           ),
//         ),
//       ),
//     );
//   }
// }

// // -----------------------------------------------------------------------------
// // Card: Single Featured Video Preview Card
// // -----------------------------------------------------------------------------
// class _SingleDemoCard extends StatefulWidget {
//   final DemoItem item;
//   final VoidCallback onPlay;
//   final VoidCallback onViewCourse;

//   const _SingleDemoCard({
//     required this.item,
//     required this.onPlay,
//     required this.onViewCourse,
//   });

//   @override
//   State<_SingleDemoCard> createState() => _SingleDemoCardState();
// }

// class _SingleDemoCardState extends State<_SingleDemoCard> {
//   bool _isHovered = false;

//   @override
//   Widget build(BuildContext context) {
//     final item = widget.item;

//     return MouseRegion(
//       cursor: SystemMouseCursors.click,
//       onEnter: (_) => setState(() => _isHovered = true),
//       onExit: (_) => setState(() => _isHovered = false),
//       child: Container(
//         decoration: BoxDecoration(
//           color: Colors.white,
//           borderRadius: BorderRadius.circular(20),
//           border: Border.all(
//             color: _isHovered ? AppColors.primary : AppColors.border,
//             width: _isHovered ? 1.5 : 1.3,
//           ),
//           boxShadow: _isHovered ? AppColors.hoverShadow : AppColors.softShadow,
//         ),
//         child: ClipRRect(
//           borderRadius: BorderRadius.circular(20),
//           child: Column(
//             crossAxisAlignment: CrossAxisAlignment.start,
//             children: [
//               // A. Video Thumbnail Area (Bounded AspectRatio with max height to avoid squeezing body)
// // A. Fixed Video Thumbnail Area
//               SizedBox(
//                 width: double.infinity,
//                 height: 240,
//                 child: Stack(
//                   fit: StackFit.expand,
//                   children: [
//                     // Gradient Backdrop
//                     Container(
//                       decoration: BoxDecoration(
//                         gradient: LinearGradient(
//                           colors: item.gradientColors,
//                           begin: Alignment.topLeft,
//                           end: Alignment.bottomRight,
//                         ),
//                       ),
//                       child: Center(
//                         child: Icon(
//                           Icons.school_rounded,
//                           size: 48,
//                           color: Colors.white.withValues(alpha: 0.15),
//                         ),
//                       ),
//                     ),

//                     // Dark Overlay
//                     Container(
//                       decoration: BoxDecoration(
//                         gradient: LinearGradient(
//                           colors: [
//                             Colors.black.withValues(alpha: 0.2),
//                             Colors.transparent,
//                             Colors.black.withValues(alpha: 0.7),
//                           ],
//                           begin: Alignment.topCenter,
//                           end: Alignment.bottomCenter,
//                         ),
//                       ),
//                     ),

//                     // Preview Badge
//                     Positioned(
//                       top: 12,
//                       left: 12,
//                       child: Container(
//                         padding: const EdgeInsets.symmetric(
//                           horizontal: 8,
//                           vertical: 4,
//                         ),
//                         decoration: BoxDecoration(
//                           color: Colors.black.withValues(alpha: 0.6),
//                           borderRadius: BorderRadius.circular(6),
//                           border: Border.all(color: Colors.white24),
//                         ),
//                         child: Text(
//                           "FREE PREVIEW",
//                           style: GoogleFonts.inter(
//                             fontSize: 14,
//                             fontWeight: FontWeight.bold,
//                             color: Colors.white,
//                             letterSpacing: 0.5,
//                           ),
//                         ),
//                       ),
//                     ),

//                     // Popular Badge
//                     if (item.isLive)
//                       Positioned(
//                         top: 12,
//                         right: 12,
//                         child: Container(
//                           padding: const EdgeInsets.symmetric(
//                             horizontal: 8,
//                             vertical: 4,
//                           ),
//                           decoration: BoxDecoration(
//                             color: const Color(0xFF5F0515),
//                             borderRadius: BorderRadius.circular(6),
//                           ),
//                           child: Row(
//                             mainAxisSize: MainAxisSize.min,
//                             children: const [
//                               Icon(
//                                 Icons.circle,
//                                 size: 6,
//                                 color: Colors.white,
//                               ),
//                               SizedBox(width: 4),
//                               Text(
//                                 "POPULAR",
//                                 style: TextStyle(
//                                   fontSize: 14,
//                                   fontWeight: FontWeight.bold,
//                                   color: Colors.white,
//                                 ),
//                               ),
//                             ],
//                           ),
//                         ),
//                       ),

//                     // Play Button
//                     Center(
//                       child: GestureDetector(
//                         onTap: widget.onPlay,
//                         child: AnimatedContainer(
//                           duration: const Duration(milliseconds: 200),
//                           padding: EdgeInsets.all(
//                             _isHovered ? 14 : 12,
//                           ),
//                           decoration: BoxDecoration(
//                             color: AppColors.primary,
//                             shape: BoxShape.circle,
//                             boxShadow: [
//                               BoxShadow(
//                                 color: AppColors.primary.withValues(alpha: 0.4),
//                                 blurRadius: _isHovered ? 20 : 10,
//                                 spreadRadius: _isHovered ? 4 : 1,
//                               ),
//                             ],
//                           ),
//                           child: const Icon(
//                             Icons.play_arrow_rounded,
//                             color: Colors.white,
//                             size: 30,
//                           ),
//                         ),
//                       ),
//                     ),

//                     // Duration
//                     Positioned(
//                       bottom: 10,
//                       right: 10,
//                       child: Container(
//                         padding: const EdgeInsets.symmetric(
//                           horizontal: 8,
//                           vertical: 3,
//                         ),
//                         decoration: BoxDecoration(
//                           color: Colors.black.withValues(alpha: 0.7),
//                           borderRadius: BorderRadius.circular(6),
//                         ),
//                         child: Row(
//                           mainAxisSize: MainAxisSize.min,
//                           children: [
//                             const Icon(
//                               Icons.timer_outlined,
//                               size: 12,
//                               color: Colors.white,
//                             ),
//                             const SizedBox(width: 4),
//                             Text(
//                               item.duration,
//                               style: GoogleFonts.inter(
//                                 fontSize: 13,
//                                 fontWeight: FontWeight.w600,
//                                 color: Colors.white,
//                               ),
//                             ),
//                           ],
//                         ),
//                       ),
//                     ),
//                   ],
//                 ),
//               ),

//               // B. Card Body Details
//               Expanded(
//                 child: Padding(
//                   padding:
//                       const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
//                   child: Column(
//                     crossAxisAlignment: CrossAxisAlignment.start,
//                     children: [
//                       // Title
//                       Text(
//                         item.title,
//                         style: GoogleFonts.inter(
//                           fontSize: 19,
//                           fontWeight: FontWeight.bold,
//                           color: AppColors.textPrimary,
//                           height: 1.25,
//                         ),
//                         maxLines: 2,
//                         overflow: TextOverflow.ellipsis,
//                       ),
//                       const SizedBox(height: 4),

//                       // Faculty Name
//                       Text(
//                         item.faculty,
//                         style: GoogleFonts.inter(
//                           fontSize: 17,
//                           fontWeight: FontWeight.w500,
//                           color: AppColors.textSecondary,
//                         ),
//                         maxLines: 1,
//                         overflow: TextOverflow.ellipsis,
//                       ),

//                       const Spacer(),

//                       // Rating & Enrolled Row
//                       Row(
//                         mainAxisAlignment: MainAxisAlignment.spaceBetween,
//                         children: [
//                           Row(
//                             children: [
//                               const Icon(Icons.star_rounded,
//                                   size: 16, color: Color(0xFFFFB300)),
//                               const SizedBox(width: 4),
//                               Text(
//                                 "${item.rating}",
//                                 style: GoogleFonts.inter(
//                                   fontSize: 16,
//                                   fontWeight: FontWeight.bold,
//                                   color: AppColors.textPrimary,
//                                 ),
//                               ),
//                               const SizedBox(width: 4),
//                               Text(
//                                 "(${item.studentsCount}+ attended)",
//                                 style: GoogleFonts.inter(
//                                   fontSize: 15,
//                                   color: AppColors.textMuted,
//                                 ),
//                               ),
//                             ],
//                           ),
//                           Container(
//                             padding: const EdgeInsets.symmetric(
//                                 horizontal: 6, vertical: 2),
//                             decoration: BoxDecoration(
//                               color: const Color(0xFFDCFCE7),
//                               borderRadius: BorderRadius.circular(4),
//                             ),
//                             child: const Text(
//                               "FREE",
//                               style: TextStyle(
//                                 fontSize: 14,
//                                 fontWeight: FontWeight.bold,
//                                 color: Color(0xFF15803D),
//                               ),
//                             ),
//                           ),
//                         ],
//                       ),

//                       const SizedBox(height: 10),

//                       // C. Action Buttons (Fully contained within card body with bottom padding)
//                       Row(
//                         children: [
//                           Expanded(
//                             child: SizedBox(
//                               height: 38,
//                               child: ElevatedButton.icon(
//                                 onPressed: widget.onPlay,
//                                 style: ElevatedButton.styleFrom(
//                                   backgroundColor: AppColors.primary,
//                                   foregroundColor: Colors.white,
//                                   elevation: 0,
//                                   shape: RoundedRectangleBorder(
//                                     borderRadius: BorderRadius.circular(10),
//                                   ),
//                                   padding:
//                                       const EdgeInsets.symmetric(horizontal: 8),
//                                 ),
//                                 icon: const Icon(Icons.play_arrow_rounded,
//                                     size: 16),
//                                 label: Text(
//                                   "Watch Demo",
//                                   style: GoogleFonts.inter(
//                                     fontSize: 16,
//                                     fontWeight: FontWeight.bold,
//                                   ),
//                                 ),
//                               ),
//                             ),
//                           ),
//                           const SizedBox(width: 10),
//                           Expanded(
//                             child: SizedBox(
//                               height: 38,
//                               child: OutlinedButton(
//                                 onPressed: widget.onViewCourse,
//                                 style: OutlinedButton.styleFrom(
//                                   foregroundColor: const Color(0xFF5F0515),
//                                   side: const BorderSide(
//                                       color: Color(0xFF5F0515)),
//                                   shape: RoundedRectangleBorder(
//                                     borderRadius: BorderRadius.circular(10),
//                                   ),
//                                   padding:
//                                       const EdgeInsets.symmetric(horizontal: 8),
//                                 ),
//                                 child: Text(
//                                   "View Courses",
//                                   style: GoogleFonts.inter(
//                                     fontSize: 16,
//                                     fontWeight: FontWeight.bold,
//                                   ),
//                                 ),
//                               ),
//                             ),
//                           ),
//                         ],
//                       ),
//                     ],
//                   ),
//                 ),
//               ),
//             ],
//           ),
//         ),
//       ),
//     );
//   }
// }
