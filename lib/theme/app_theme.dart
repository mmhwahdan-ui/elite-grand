import 'package:flutter/material.dart';

class AppTheme {
  // Brand Colors (High-Contrast Medical Palette)
  static const Color primary = Color(0xFF0A2540); // Deep Medical Navy
  static const Color primaryLight = Color(0xFF1E3A8A);
  static const Color primaryColor = primary;
  static const Color accent = Color(0xFF007A60); // Deep High-Contrast Medical Teal
  static const Color accentBright = Color(0xFF00D09C);

  static const Color background = Color(0xFFF1F5F9);
  static const Color cardColor = Colors.white;

  // High-Contrast Typography Colors (WCAG AAA for Low-Vision Accessibility)
  static const Color textPrimary = Color(0xFF060B14); // Deep Jet Ink
  static const Color textSecondary = Color(0xFF1E293B); // High-Contrast Dark Slate
  static const Color textMuted = Color(0xFF334155); // Strong Readable Slate

  // High-Contrast Status Colors
  static const Color redDebt = Color(0xFFB71C1C); // مستحقات الشركة (مديونية)
  static const Color greenCredit = Color(0xFF1B5E20); // مستحقات العميل (رصيد دائن)
  static const Color amberPending = Color(0xFFC2410C); // معلق / بانتظار
  static const Color blueActive = Color(0xFF01579B); // نشط
  static const Color grayCompleted = Color(0xFF334155); // منتهي

  static ThemeData get lightTheme {
    const baseTextStyle = TextStyle(
      fontFamily: 'Cairo',
      fontWeight: FontWeight.w700,
      color: textPrimary,
    );

    return ThemeData(
      useMaterial3: true,
      fontFamily: 'Cairo',
      brightness: Brightness.light,
      primaryColor: primary,
      scaffoldBackgroundColor: background,
      colorScheme: ColorScheme.fromSeed(
        seedColor: primary,
        primary: primary,
        secondary: accent,
        surface: cardColor,
        onSurface: textPrimary,
        onSurfaceVariant: textSecondary,
        error: redDebt,
      ),
      textTheme: const TextTheme(
        displayLarge: TextStyle(fontWeight: FontWeight.w800, color: textPrimary, fontFamily: 'Cairo'),
        displayMedium: TextStyle(fontWeight: FontWeight.w800, color: textPrimary, fontFamily: 'Cairo'),
        displaySmall: TextStyle(fontWeight: FontWeight.w800, color: textPrimary, fontFamily: 'Cairo'),
        headlineLarge: TextStyle(fontWeight: FontWeight.w800, color: primary, fontFamily: 'Cairo'),
        headlineMedium: TextStyle(fontWeight: FontWeight.w800, color: primary, fontFamily: 'Cairo'),
        headlineSmall: TextStyle(fontWeight: FontWeight.w800, color: primary, fontFamily: 'Cairo'),
        titleLarge: TextStyle(fontWeight: FontWeight.w800, color: primary, fontFamily: 'Cairo'),
        titleMedium: TextStyle(fontWeight: FontWeight.w700, color: textPrimary, fontFamily: 'Cairo'),
        titleSmall: TextStyle(fontWeight: FontWeight.w700, color: textPrimary, fontFamily: 'Cairo'),
        bodyLarge: TextStyle(fontWeight: FontWeight.w700, color: textPrimary, fontFamily: 'Cairo'),
        bodyMedium: TextStyle(fontWeight: FontWeight.w700, color: textPrimary, fontFamily: 'Cairo'),
        bodySmall: TextStyle(fontWeight: FontWeight.w700, color: textSecondary, fontFamily: 'Cairo'),
        labelLarge: TextStyle(fontWeight: FontWeight.w800, color: textPrimary, fontFamily: 'Cairo'),
        labelMedium: TextStyle(fontWeight: FontWeight.w700, color: textPrimary, fontFamily: 'Cairo'),
        labelSmall: TextStyle(fontWeight: FontWeight.w700, color: textSecondary, fontFamily: 'Cairo'),
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: primary,
        foregroundColor: Colors.white,
        elevation: 0,
        centerTitle: true,
        titleTextStyle: TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.w800,
          fontFamily: 'Cairo',
          color: Colors.white,
        ),
      ),
      cardTheme: CardThemeData(
        color: cardColor,
        elevation: 2,
        shadowColor: Colors.black.withValues(alpha: 0.10),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: Color(0xFFCBD5E1), width: 1),
        ),
        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      ),
      dividerTheme: const DividerThemeData(
        color: Color(0xFFCBD5E1),
        thickness: 1.2,
      ),
      dialogTheme: DialogThemeData(
        insetPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
        titleTextStyle: const TextStyle(
          fontSize: 17,
          fontWeight: FontWeight.w800,
          fontFamily: 'Cairo',
          color: textPrimary,
        ),
        contentTextStyle: baseTextStyle,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: primary,
          foregroundColor: Colors.white,
          elevation: 2,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          textStyle: const TextStyle(
            fontWeight: FontWeight.w800,
            fontFamily: 'Cairo',
            fontSize: 15,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: primary,
          side: const BorderSide(color: primary, width: 1.4),
          textStyle: const TextStyle(
            fontWeight: FontWeight.w800,
            fontFamily: 'Cairo',
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          textStyle: const TextStyle(
            fontWeight: FontWeight.w800,
            fontFamily: 'Cairo',
          ),
        ),
      ),
      chipTheme: ChipThemeData(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        labelPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
        labelStyle: const TextStyle(
          fontFamily: 'Cairo',
          fontWeight: FontWeight.w700,
          color: textPrimary,
          height: 1.4,
        ),
        side: const BorderSide(color: Color(0xFF94A3B8), width: 1),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
      listTileTheme: const ListTileThemeData(
        titleTextStyle: TextStyle(
          fontFamily: 'Cairo',
          fontWeight: FontWeight.w700,
          fontSize: 14,
          color: textPrimary,
        ),
        subtitleTextStyle: TextStyle(
          fontFamily: 'Cairo',
          fontWeight: FontWeight.w600,
          fontSize: 12,
          color: textSecondary,
        ),
      ),
      dataTableTheme: const DataTableThemeData(
        headingTextStyle: TextStyle(
          fontFamily: 'Cairo',
          fontWeight: FontWeight.w800,
          color: primary,
        ),
        dataTextStyle: TextStyle(
          fontFamily: 'Cairo',
          fontWeight: FontWeight.w700,
          color: textPrimary,
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        labelStyle: const TextStyle(
          fontFamily: 'Cairo',
          fontWeight: FontWeight.w700,
          color: textPrimary,
        ),
        floatingLabelStyle: const TextStyle(
          fontFamily: 'Cairo',
          fontWeight: FontWeight.w800,
          color: primary,
        ),
        hintStyle: const TextStyle(
          fontFamily: 'Cairo',
          fontWeight: FontWeight.w600,
          color: Color(0xFF475569),
        ),
        helperStyle: const TextStyle(
          fontFamily: 'Cairo',
          fontWeight: FontWeight.w600,
          color: textSecondary,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Color(0xFF64748B), width: 1.4),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Color(0xFF94A3B8), width: 1.4),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: primary, width: 2.2),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: redDebt, width: 1.6),
        ),
      ),
    );
  }
}
