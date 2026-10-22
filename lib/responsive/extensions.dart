import 'package:flutter/material.dart';
import 'responsive_constants.dart';
import 'screen_type.dart';

extension ResponsiveContext on BuildContext {
  double get screenWidth => MediaQuery.sizeOf(this).width;
  double get screenHeight => MediaQuery.sizeOf(this).height;

  ScreenType get screenType {
    final double width = screenWidth;
    if (width <= ResponsiveConstants.mobileMax) {
      return ScreenType.mobile;
    } else if (width <= ResponsiveConstants.tabletMax) {
      return ScreenType.tablet;
    } else {
      return ScreenType.desktop;
    }
  }

  bool get isSmallMobile => screenWidth <= ResponsiveConstants.smallMobileMax;
  bool get isMobile => screenType == ScreenType.mobile;
  bool get isTablet => screenType == ScreenType.tablet;
  bool get isDesktop => screenType == ScreenType.desktop;
  bool get isLargeDesktop => screenWidth >= ResponsiveConstants.largeDesktopMin;
  bool get isTabletOrMobile => isMobile || isTablet;
  bool get isTabletOrDesktop => isTablet || isDesktop;

  double get responsiveHorizontalPadding {
    if (isSmallMobile) return 12.0;
    if (isMobile) return 16.0;
    if (isTablet) return 24.0;
    if (isLargeDesktop) return 48.0;
    return 36.0;
  }

  T responsiveValue<T>({
    required T mobile,
    T? tablet,
    required T desktop,
  }) {
    switch (screenType) {
      case ScreenType.mobile:
        return mobile;
      case ScreenType.tablet:
        return tablet ?? mobile;
      case ScreenType.desktop:
        return desktop;
    }
  }
}
