import 'package:flutter/material.dart';

/// Figma 변수와 1:1로 맞춘 색상 토큰
class AppColors {
  static const primary = Color(0xFF2F5BEA);
  static const primarySoft = Color(0xFFEDF1FE);
  static const bg = Color(0xFFF6F7F9);
  static const surface = Colors.white;
  static const border = Color(0xFFECEEF1);
  static const fillMuted = Color(0xFFE6E8EC);
  static const textPrimary = Color(0xFF111318);
  static const textSecondary = Color(0xFF6B7280);
  static const textTertiary = Color(0xFFA0A6B1);
  static const scrim = Colors.black;
  static const danger = Color(0xFFE5484D);
}

/// Figma 타이포그래피 (Noto Sans KR → Android 기본 한글 폰트가 Noto Sans CJK KR)
class AppText {
  static const _base = TextStyle(color: AppColors.textPrimary, height: 1.25);

  static TextStyle w(double size, FontWeight weight, {Color? color, double? spacing, double? height}) =>
      _base.copyWith(
        fontSize: size,
        fontWeight: weight,
        color: color ?? AppColors.textPrimary,
        letterSpacing: spacing,
        height: height ?? 1.25,
      );

  static const regular = FontWeight.w400;
  static const medium = FontWeight.w500;
  static const bold = FontWeight.w700;
}

ThemeData buildTheme() {
  return ThemeData(
    useMaterial3: true,
    scaffoldBackgroundColor: AppColors.bg,
    colorScheme: ColorScheme.fromSeed(seedColor: AppColors.primary, primary: AppColors.primary, surface: AppColors.surface),
    splashFactory: InkSparkle.splashFactory,
    textSelectionTheme: const TextSelectionThemeData(cursorColor: AppColors.primary),
  );
}
