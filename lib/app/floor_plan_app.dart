import 'package:flutter/material.dart';

import '../features/editor_ui/editor_screen.dart';

final ValueNotifier<bool> isDarkThemeNotifier = ValueNotifier<bool>(true);

class FloorPlanApp extends StatelessWidget {
  const FloorPlanApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: isDarkThemeNotifier,
      builder: (context, isDark, _) {
        return MaterialApp(
          title: 'План квартиры PRO 2D/3D',
          debugShowCheckedModeBanner: false,
          themeMode: isDark ? ThemeMode.dark : ThemeMode.light,
          theme: ThemeData(
            brightness: Brightness.light,
            fontFamily: 'NotoSans',
            colorScheme: ColorScheme.fromSeed(
              seedColor: const Color(0xFF0D99FF),
              brightness: Brightness.light,
              surface: Colors.white,
              onSurface: const Color(0xFF0F172A),
            ),
            scaffoldBackgroundColor: const Color(0xFFF1F5F9),
            cardColor: Colors.white,
            dividerColor: const Color(0xFFCBD5E1),
            textTheme: Typography.material2021().black.apply(
                  fontFamily: 'NotoSans',
                  bodyColor: const Color(0xFF0F172A),
                  displayColor: const Color(0xFF0F172A),
                ),
            dialogTheme: DialogThemeData(
              backgroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              titleTextStyle: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: Color(0xFF0F172A),
              ),
              contentTextStyle: const TextStyle(
                fontSize: 13,
                color: Color(0xFF334155),
              ),
            ),
            inputDecorationTheme: InputDecorationTheme(
              filled: true,
              fillColor: const Color(0xFFF8FAFC),
              labelStyle: const TextStyle(color: Color(0xFF475569)),
              hintStyle: const TextStyle(color: Color(0xFF94A3B8)),
              suffixStyle: const TextStyle(
                color: Color(0xFF475569),
                fontWeight: FontWeight.w600,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: const BorderSide(
                  color: Color(0xFF0D99FF),
                  width: 1.5,
                ),
              ),
            ),
            useMaterial3: true,
          ),
          darkTheme: ThemeData(
            brightness: Brightness.dark,
            fontFamily: 'NotoSans',
            colorScheme: ColorScheme.fromSeed(
              seedColor: const Color(0xFF0D99FF),
              brightness: Brightness.dark,
              surface: const Color(0xFF1E293B),
              onSurface: Colors.white,
            ),
            scaffoldBackgroundColor: const Color(0xFF1E1E1E),
            cardColor: const Color(0xFF1E293B),
            dividerColor: const Color(0xFF334155),
            textTheme: Typography.material2021().white.apply(
                  fontFamily: 'NotoSans',
                  bodyColor: const Color(0xFFF1F5F9),
                  displayColor: Colors.white,
                ),
            dialogTheme: DialogThemeData(
              backgroundColor: const Color(0xFF1E293B),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              titleTextStyle: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: Colors.white,
              ),
              contentTextStyle: const TextStyle(
                fontSize: 13,
                color: Color(0xFFE2E8F0),
              ),
            ),
            inputDecorationTheme: InputDecorationTheme(
              filled: true,
              fillColor: const Color(0xFF0F172A),
              labelStyle: const TextStyle(color: Color(0xFF94A3B8)),
              hintStyle: const TextStyle(color: Color(0xFF64748B)),
              suffixStyle: const TextStyle(
                color: Color(0xFF94A3B8),
                fontWeight: FontWeight.w600,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: const BorderSide(color: Color(0xFF334155)),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: const BorderSide(color: Color(0xFF334155)),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: const BorderSide(
                  color: Color(0xFF0D99FF),
                  width: 1.5,
                ),
              ),
            ),
            useMaterial3: true,
          ),
          home: const FloorPlanEditor(),
        );
      },
    );
  }
}
