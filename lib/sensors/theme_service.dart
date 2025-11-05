import 'package:flutter/material.dart';

class ThemeService {
  static bool isDarkMode() {
    final hour = DateTime.now().hour;
    return hour < 6 || hour > 18; // Modo oscuro entre 6 PM y 6 AM
  }

  static Color getBackgroundColor(bool isDark) {
    return isDark ? Colors.grey[900]! : Colors.white;
  }

  static Color getTextColor(bool isDark) {
    return isDark ? Colors.white : Colors.black;
  }
}