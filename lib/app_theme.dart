import 'package:flutter/material.dart';

import 'status_style.dart';

ThemeData chargeTheme() {
  final colors = ColorScheme.fromSeed(
    seedColor: AppPalette.primary,
    primary: AppPalette.primary,
    onPrimary: Colors.white,
    secondaryContainer: AppPalette.lavender,
    onSecondaryContainer: AppPalette.primaryDark,
    surface: AppPalette.surface,
    onSurface: inkColor,
  );
  return ThemeData(
    useMaterial3: true,
    colorScheme: colors,
    scaffoldBackgroundColor: pageColor,
    splashFactory: InkRipple.splashFactory,
    appBarTheme: const AppBarTheme(
      backgroundColor: pageColor,
      foregroundColor: inkColor,
      surfaceTintColor: Colors.transparent,
      titleTextStyle: AppText.pageTitle,
    ),
    cardTheme: const CardThemeData(
      color: AppPalette.surface,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(20)),
        side: BorderSide(color: lineColor),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      height: 66,
      backgroundColor: AppPalette.surface,
      surfaceTintColor: Colors.transparent,
      indicatorColor: AppPalette.yellow,
      indicatorShape: const StadiumBorder(),
      labelTextStyle: WidgetStateProperty.resolveWith(
        (states) => AppText.label.copyWith(
          color: states.contains(WidgetState.selected) ? inkColor : subtleColor,
        ),
      ),
      iconTheme: WidgetStateProperty.resolveWith(
        (states) => IconThemeData(
          color: states.contains(WidgetState.selected) ? inkColor : subtleColor,
          size: 24,
        ),
      ),
    ),
    listTileTheme: const ListTileThemeData(
      iconColor: AppPalette.primary,
      textColor: inkColor,
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(
        minimumSize: const Size(48, 48),
        foregroundColor: AppPalette.primary,
      ),
    ),
  );
}

class AppGlyph extends StatelessWidget {
  const AppGlyph({
    super.key,
    required this.icon,
    this.background = AppPalette.lavender,
    this.foreground = AppPalette.primaryDark,
    this.size = 36,
  });

  final IconData icon;
  final Color background;
  final Color foreground;
  final double size;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: SizedBox.square(
      dimension: size,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(size * .32),
        ),
        child: Center(
          child: Icon(icon, size: size * .57, color: foreground),
        ),
      ),
    ),
  );
}
