import 'package:flutter/widgets.dart';

enum ScreenSize { mobile, tablet, desktop, ultraWide }

class Responsive {
  static const double mobileMaxWidth = 600;
  static const double tabletMaxWidth = 1024;
  static const double desktopMaxWidth = 1440; // optional

  static ScreenSize getScreenSize(BuildContext context) {
    final width = MediaQuery.of(context).size.width;
    if (width < mobileMaxWidth) return ScreenSize.mobile;
    if (width < tabletMaxWidth) return ScreenSize.tablet;
    if (width < desktopMaxWidth) return ScreenSize.desktop;
    return ScreenSize.ultraWide;
  }

  static bool isMobile(BuildContext context) => getScreenSize(context) == ScreenSize.mobile;
  static bool isTablet(BuildContext context) => getScreenSize(context) == ScreenSize.tablet;
  static bool isDesktop(BuildContext context) => getScreenSize(context) == ScreenSize.desktop;
  static bool isUltraWide(BuildContext context) => getScreenSize(context) == ScreenSize.ultraWide;
}

/// A convenience widget that chooses between two builders based on screen size.
class ResponsiveLayout extends StatelessWidget {
  final WidgetBuilder mobileBuilder;
  final WidgetBuilder? tabletBuilder;
  final WidgetBuilder? desktopBuilder;
  final WidgetBuilder? ultraWideBuilder;

  const ResponsiveLayout({
    Key? key,
    required this.mobileBuilder,
    this.tabletBuilder,
    this.desktopBuilder,
    this.ultraWideBuilder,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final size = Responsive.getScreenSize(context);
    switch (size) {
      case ScreenSize.mobile:
        return mobileBuilder(context);
      case ScreenSize.tablet:
        return tabletBuilder?.call(context) ?? mobileBuilder(context);
      case ScreenSize.desktop:
        return desktopBuilder?.call(context) ?? tabletBuilder?.call(context) ?? mobileBuilder(context);
      case ScreenSize.ultraWide:
        return ultraWideBuilder?.call(context) ?? desktopBuilder?.call(context) ?? tabletBuilder?.call(context) ?? mobileBuilder(context);
    }
  }
}
