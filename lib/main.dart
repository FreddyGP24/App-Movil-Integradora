import 'package:flutter/material.dart';

import 'core/app_config.dart';
import 'core/app_theme.dart';
import 'screens/home_screen.dart';
import 'screens/login_screen.dart';
import 'services/app_controller.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  AppConfig.validate();
  final controller = AppController();
  await controller.initialize();
  runApp(LabFlowApp(controller: controller));
}

class LabFlowApp extends StatelessWidget {
  const LabFlowApp({super.key, required this.controller});
  final AppController controller;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'LIDIA LabFlow',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      home: ListenableBuilder(
        listenable: controller,
        builder: (context, _) {
          if (controller.initializing) {
            return const Scaffold(body: Center(child: CircularProgressIndicator()));
          }
          return controller.authenticated ? HomeScreen(controller: controller) : LoginScreen(controller: controller);
        },
      ),
    );
  }
}
