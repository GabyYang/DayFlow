import 'package:flutter/material.dart';

/// DayFlow 暖米白治愈手账风主题（Warm Cream + Sage Green + Soft Terracotta）
class AppColors {
  // Light Mode Palette
  static const Color creamBackground = Color(0xFFFAF8F5);
  static const Color cardSurface = Color(0xFFFFFFFF);
  static const Color warmSurfaceVariant = Color(0xFFF2EDE6);
  static const Color sageGreen = Color(0xFF4F8A6B);
  static const Color sageGreenLight = Color(0xFFE4F0E9);
  static const Color terracotta = Color(0xFFD97B59);
  static const Color terracottaLight = Color(0xFFFAEAE4);
  static const Color warmAmber = Color(0xFFD9A04C);
  static const Color softBlue = Color(0xFF5C85A6);
  static const Color softLavender = Color(0xFF8C7AA9);
  static const Color textPrimary = Color(0xFF2C2A27);
  static const Color textSecondary = Color(0xFF6E6A63);
  static const Color dividerLight = Color(0xFFE8E2D9);

  // Dark Mode Palette
  static const Color darkBackground = Color(0xFF161715);
  static const Color darkCardSurface = Color(0xFF20221F);
  static const Color darkSurfaceVariant = Color(0xFF2A2D28);
  static const Color darkSageGreen = Color(0xFF72B38F);
  static const Color darkTerracotta = Color(0xFFE89576);
  static const Color darkTextPrimary = Color(0xFFF2EFEA);
  static const Color darkTextSecondary = Color(0xFFA7A299);
  static const Color dividerDark = Color(0xFF323530);

  // Priority Colors
  static const Color priorityLow = Color(0xFF6B9E85);
  static const Color priorityMedium = Color(0xFFD9A04C);
  static const Color priorityHigh = Color(0xFFD96B59);

  static Color priorityColor(int priority) {
    switch (priority) {
      case 2:
        return priorityHigh;
      case 1:
        return priorityMedium;
      default:
        return priorityLow;
    }
  }

  static String priorityLabel(int priority) {
    switch (priority) {
      case 2:
        return '高优先';
      case 1:
        return '中优先';
      default:
        return '低优先';
    }
  }
}

class AppTheme {
  static ThemeData light() {
    final colorScheme = ColorScheme.fromSeed(
      seedColor: AppColors.sageGreen,
      brightness: Brightness.light,
      primary: AppColors.sageGreen,
      secondary: AppColors.terracotta,
      tertiary: AppColors.warmAmber,
      surface: AppColors.cardSurface,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: AppColors.creamBackground,
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.creamBackground,
        foregroundColor: AppColors.textPrimary,
        elevation: 0,
        scrolledUnderElevation: 0.5,
        centerTitle: false,
        titleTextStyle: TextStyle(
          color: AppColors.textPrimary,
          fontSize: 20,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.2,
        ),
      ),
      cardTheme: CardThemeData(
        color: AppColors.cardSurface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: AppColors.dividerLight, width: 1),
        ),
        margin: EdgeInsets.zero,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: AppColors.cardSurface,
        indicatorColor: AppColors.sageGreenLight,
        elevation: 3,
        height: 68,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: AppColors.sageGreen,
            );
          }
          return const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w500,
            color: AppColors.textSecondary,
          );
        }),
      ),
      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        backgroundColor: AppColors.sageGreen,
        foregroundColor: Colors.white,
        elevation: 2,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(16)),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.warmSurfaceVariant.withValues(alpha: 0.65),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.sageGreen, width: 1.5),
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      ),
      dividerColor: AppColors.dividerLight,
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }

  static ThemeData dark() {
    final colorScheme = ColorScheme.fromSeed(
      seedColor: AppColors.darkSageGreen,
      brightness: Brightness.dark,
      primary: AppColors.darkSageGreen,
      secondary: AppColors.darkTerracotta,
      tertiary: AppColors.warmAmber,
      surface: AppColors.darkCardSurface,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: AppColors.darkBackground,
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.darkBackground,
        foregroundColor: AppColors.darkTextPrimary,
        elevation: 0,
        scrolledUnderElevation: 0.5,
        centerTitle: false,
        titleTextStyle: TextStyle(
          color: AppColors.darkTextPrimary,
          fontSize: 20,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.2,
        ),
      ),
      cardTheme: CardThemeData(
        color: AppColors.darkCardSurface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: AppColors.dividerDark, width: 1),
        ),
        margin: EdgeInsets.zero,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: AppColors.darkCardSurface,
        indicatorColor: AppColors.darkSageGreen.withValues(alpha: 0.22),
        elevation: 3,
        height: 68,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: AppColors.darkSageGreen,
            );
          }
          return const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w500,
            color: AppColors.darkTextSecondary,
          );
        }),
      ),
      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        backgroundColor: AppColors.darkSageGreen,
        foregroundColor: Color(0xFF102017),
        elevation: 2,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(16)),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.darkSurfaceVariant,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.darkSageGreen, width: 1.5),
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      ),
      dividerColor: AppColors.dividerDark,
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }
}
