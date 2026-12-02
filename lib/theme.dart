import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Semua warna aplikasi dikumpulkan di sini supaya mudah diganti.
class AppColors {
  static const primary = Color(0xFF7C5CFC);
  static const primaryLight = Color(0xFFA78BFA);
  static const primarySoft = Color(0xFFF0EBFF);
  static const background = Color(0xFFF8F6FF);
  static const text = Color(0xFF1E1B2E);
  static const textSoft = Color(0xFF8A85A0);
  static const border = Color(0xFFEAE6F5);

  static const red = Color(0xFFF2545B);
  static const orange = Color(0xFFFF9F43);
  static const green = Color(0xFF22C3A0);
  static const blue = Color(0xFF4F8CF7);
  static const pink = Color(0xFFF472B6);

  static const primaryGradient = LinearGradient(
    colors: [primaryLight, primary],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const softShadow = [
    BoxShadow(color: Color(0x147C5CFC), blurRadius: 24, offset: Offset(0, 8)),
  ];
}

ThemeData buildTheme() {
  final base = ThemeData(
    useMaterial3: true,
    fontFamily: GoogleFonts.plusJakartaSans().fontFamily,
    colorScheme: ColorScheme.fromSeed(
      seedColor: AppColors.primary,
      primary: AppColors.primary,
      surface: Colors.white,
    ),
    scaffoldBackgroundColor: AppColors.background,
  );

  OutlineInputBorder inputBorder(Color color, [double width = 1]) {
    return OutlineInputBorder(
      borderRadius: BorderRadius.circular(16),
      borderSide: BorderSide(color: color, width: width),
    );
  }

  final buttonShape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(18));
  final buttonText = GoogleFonts.plusJakartaSans(fontSize: 16, fontWeight: FontWeight.w700);

  return base.copyWith(
    textTheme: base.textTheme.apply(
      bodyColor: AppColors.text,
      displayColor: AppColors.text,
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      foregroundColor: AppColors.text,
      titleTextStyle: GoogleFonts.plusJakartaSans(
        fontSize: 18,
        fontWeight: FontWeight.w700,
        color: AppColors.text,
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
      hintStyle: const TextStyle(color: AppColors.textSoft),
      prefixIconColor: AppColors.textSoft,
      border: inputBorder(AppColors.border),
      enabledBorder: inputBorder(AppColors.border),
      focusedBorder: inputBorder(AppColors.primary, 1.6),
      errorBorder: inputBorder(AppColors.red),
      focusedErrorBorder: inputBorder(AppColors.red, 1.6),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(56),
        shape: buttonShape,
        textStyle: buttonText,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size.fromHeight(56),
        shape: buttonShape,
        textStyle: buttonText,
        foregroundColor: AppColors.text,
        backgroundColor: Colors.white,
        side: const BorderSide(color: AppColors.border, width: 1.5),
      ),
    ),
    datePickerTheme: const DatePickerThemeData(backgroundColor: Colors.white),
    timePickerTheme: const TimePickerThemeData(backgroundColor: Colors.white),
    floatingActionButtonTheme: const FloatingActionButtonThemeData(
      backgroundColor: AppColors.primary,
      foregroundColor: Colors.white,
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: AppColors.text,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
    ),
  );
}
