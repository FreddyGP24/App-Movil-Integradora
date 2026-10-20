import 'package:flutter/material.dart';

import 'core/app_config.dart';
import 'core/app_theme.dart';
import 'screens/home_screen.dart';
import 'screens/login_screen.dart';
import 'screens/laboratory_screen.dart';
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
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) => MaterialApp(
      // A revoked session or laboratory change also discards pushed patient routes.
      key: ValueKey('${controller.user?.id}:${controller.activeTenantId}'),
      title: 'LIDIA LabFlow',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      home: _home(),
    ),
  );

  Widget _home() {
    if (controller.initializing) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (controller.initializationError != null) {
      return Scaffold(body: Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
        Text(controller.initializationError!),
        FilledButton(onPressed: controller.initialize, child: const Text('Reintentar')),
      ])));
    }
    if (controller.authenticated) {
      return HomeScreen(key: ValueKey(controller.activeTenantId), controller: controller);
    }
    return controller.signedIn
        ? LaboratoryScreen(controller: controller)
        : LoginScreen(controller: controller);
  }
}
