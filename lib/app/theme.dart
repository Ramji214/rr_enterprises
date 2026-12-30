
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class AppTheme {
  // RR Enterprises - Blue and Gold Brand Colors
  static const Color primaryBlue = Color(0xFF229BF4);
  static const Color lightBlue = Color(0xFF65C9FF);
  static const Color darkBlue = Color(0xFF082E65);
  static const Color navyBlue = Color(0xFF003B78);

  static const Color gold = Color(0xFFF5B72B);
  static const Color lightGold = Color(0xFFFFE36E);

  static const Color cream = Color(0xFFF7F5EF);
  static const Color white = Color(0xFFFFFFFF);
  static const Color black = Color(0xFF17171A);
  static const Color mutedGray = Color(0xFF707070);

  // Backward compatibility for existing screens
  static const Color primaryGreen = primaryBlue;
  static const Color darkGreen = darkBlue;

  static ThemeData lightTheme = ThemeData(
    useMaterial3: true,

    // Professional font across the app
    textTheme: GoogleFonts.poppinsTextTheme(
      const TextTheme(
        headlineLarge: TextStyle(
          color: darkBlue,
          fontSize: 32,
          fontWeight: FontWeight.w700,
        ),
        headlineMedium: TextStyle(
          color: darkBlue,
          fontSize: 26,
          fontWeight: FontWeight.w700,
        ),
        titleLarge: TextStyle(
          color: darkBlue,
          fontSize: 20,
          fontWeight: FontWeight.w600,
        ),
        titleMedium: TextStyle(
          color: darkBlue,
          fontSize: 16,
          fontWeight: FontWeight.w600,
        ),
        bodyLarge: TextStyle(
          color: black,
          fontSize: 16,
          fontWeight: FontWeight.w400,
        ),
        bodyMedium: TextStyle(
          color: mutedGray,
          fontSize: 14,
          fontWeight: FontWeight.w400,
        ),
        bodySmall: TextStyle(
          color: mutedGray,
          fontSize: 12,
          fontWeight: FontWeight.w400,
        ),
        labelLarge: TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w600,
        ),
      ),
    ),

    scaffoldBackgroundColor: cream,

    colorScheme: ColorScheme.fromSeed(
      seedColor: primaryBlue,
      primary: primaryBlue,
      secondary: gold,
      surface: white,
      brightness: Brightness.light,
    ),

    appBarTheme: AppBarTheme(
      backgroundColor: primaryBlue,
      foregroundColor: white,
      elevation: 0,
      centerTitle: false,
      titleTextStyle: GoogleFonts.poppins(
        color: white,
        fontSize: 20,
        fontWeight: FontWeight.w600,
      ),
    ),

    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: primaryBlue,
        foregroundColor: white,
        disabledBackgroundColor: lightBlue,
        disabledForegroundColor: white,
        elevation: 0,
        minimumSize: const Size(double.infinity, 50),
        textStyle: GoogleFonts.poppins(
          fontSize: 14,
          fontWeight: FontWeight.w600,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
      ),
    ),

    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: darkBlue,
        textStyle: GoogleFonts.poppins(
          fontSize: 14,
          fontWeight: FontWeight.w600,
        ),
      ),
    ),

    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: white,
      hintStyle: GoogleFonts.poppins(
        color: mutedGray,
        fontSize: 13,
        fontWeight: FontWeight.w400,
      ),
      labelStyle: GoogleFonts.poppins(
        color: mutedGray,
        fontSize: 14,
      ),
      contentPadding: const EdgeInsets.symmetric(
        horizontal: 16,
        vertical: 14,
      ),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(
          color: Color(0xFFE0E8F0),
        ),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(
          color: Color(0xFFE0E8F0),
        ),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(
          color: primaryBlue,
          width: 1.5,
        ),
      ),
      errorStyle: GoogleFonts.poppins(
        fontSize: 12,
        color: Colors.red,
      ),
    ),

    cardTheme: CardThemeData(
      color: white,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
      ),
    ),

    checkboxTheme: CheckboxThemeData(
      fillColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) {
          return primaryBlue;
        }
        return Colors.transparent;
      }),
      checkColor: WidgetStateProperty.all(white),
    ),

    snackBarTheme: SnackBarThemeData(
      backgroundColor: darkBlue,
      contentTextStyle: GoogleFonts.poppins(
        color: white,
        fontSize: 13,
      ),
      behavior: SnackBarBehavior.floating,
    ),
  );
}
