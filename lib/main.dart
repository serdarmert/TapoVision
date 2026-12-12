import 'package:flutter/material.dart';
import 'package:media_kit/media_kit.dart';

import 'screens/dashboard_screen.dart';
import 'screens/splash_screen.dart';
import 'services/window_service.dart';
import 'theme/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  MediaKit.ensureInitialized();

  await WindowService.initialize();

  runApp(const TapoVisionApp());
  await WindowService.show();
}

class TapoVisionApp extends StatelessWidget {
  const TapoVisionApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'TapoVision',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.darkTheme,
      home: const SplashScreen(nextScreen: DashboardScreen()),
    );
  }
}
