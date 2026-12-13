import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'core/app_config.dart';
import 'core/app_theme.dart';
import 'screens/home_screen.dart';
import 'screens/login_screen.dart';
import 'screens/laboratory_screen.dart';
import 'screens/owner_administration_screen.dart';
import 'services/app_controller.dart';
import 'services/google_identity.dart';
import 'services/order_push_registration.dart';
import 'widgets/workspace.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  AppConfig.validate();
  final controller = AppController(orderPush: OrderPushRegistration());
  unawaited(controller.initialize());
  runApp(LabFlowApp(controller: controller));
}

class LabFlowApp extends StatefulWidget {
  const LabFlowApp({
    super.key,
    required this.controller,
    this.googleIdentityProvider,
  });
  final AppController controller;
  final GoogleIdentityProvider? googleIdentityProvider;
  @override
  State<LabFlowApp> createState() => _LabFlowAppState();
}

class _LabFlowAppState extends State<LabFlowApp> with WidgetsBindingObserver {
  AppController get controller => widget.controller;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(controller.revalidateSessionOnResume());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) => MaterialApp(
      key: ValueKey(controller.navigationVersion),
      title: 'LIDIA LabFlow',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      builder: (context, child) => Stack(
        fit: StackFit.expand,
        children: [
          ExcludeSemantics(
            excluding: controller.checkingSession,
            child: Column(
              children: [
                if (controller.authenticated && !controller.checkingSession)
                  Material(
                    color: AppTheme.navy,
                    child: SafeArea(
                      bottom: false,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 8,
                        ),
                        child: SizedBox(
                          width: double.infinity,
                          child: Row(
                            children: [
                              const Icon(
                                Icons.domain_outlined,
                                size: 18,
                                color: Colors.white,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'Laboratorio activo: ${controller.user!.laboratory}',
                                  key: const Key('active-laboratory'),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                Expanded(child: WorkspaceBody(child: child!)),
              ],
            ),
          ),
          if (controller.checkingSession)
            const Positioned.fill(
              child: Material(
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      CircularProgressIndicator(),
                      SizedBox(height: 16),
                      Text('Comprobando sesión…'),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
      home: _home(),
    ),
  );

  Widget _home() {
    if (controller.initializing) return const _StartupScreen();
    if (controller.clearingSession || controller.selectingLaboratory) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (controller.cleanupRequired) {
      return _retry(
        'No se pudo borrar el acceso guardado. Desbloquea el dispositivo e intenta de nuevo.',
        controller.retrySessionCleanup,
      );
    }
    if (controller.initializationError != null) {
      return _retry(controller.initializationError!, controller.initialize);
    }
    if (controller.authenticated) {
      return HomeScreen(
        key: ValueKey(controller.navigationVersion),
        controller: controller,
      );
    }
    return controller.signedIn
        ? LaboratoryScreen(controller: controller)
        : LoginScreen(
            controller: controller,
            googleIdentityProvider: widget.googleIdentityProvider,
            ownerEntryBuilder: controller.ownerAdministration
                ? null
                : (_) => OwnerAdministrationScreen(
                    appBuilder: (ownerController) => LabFlowApp(
                      controller: ownerController,
                      googleIdentityProvider: widget.googleIdentityProvider,
                    ),
                  ),
          );
  }

  Widget _retry(String message, Future<void> Function() action) => Scaffold(
    body: Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(message),
            const SizedBox(height: 16),
            FilledButton(onPressed: action, child: const Text('Reintentar')),
          ],
        ),
      ),
    ),
  );
}

class _StartupScreen extends StatelessWidget {
  const _StartupScreen();

  @override
  Widget build(BuildContext context) => AnnotatedRegion<SystemUiOverlayStyle>(
    value: SystemUiOverlayStyle.light,
    child: Scaffold(
      backgroundColor: AppTheme.workspaceStart,
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 350),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(26),
                child: Image.asset(
                  'assets/branding/lidia_splash.png',
                  fit: BoxFit.contain,
                  semanticLabel: 'Cargando Lidia',
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
