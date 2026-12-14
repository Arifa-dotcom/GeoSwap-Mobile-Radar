// ignore_for_file: deprecated_member_use

import 'package:flutter/material.dart';

import 'screens/main_shell_screen.dart';
import 'theme/app_theme.dart';

void main() {
  runApp(const GeoSwapApp());
}

class GeoSwapApp extends StatelessWidget {
  const GeoSwapApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'GeoSwap',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      home: const MainShellScreen(),
    );
  }
}
