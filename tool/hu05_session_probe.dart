import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:labflow_mobile/core/app_config.dart';
import 'package:labflow_mobile/services/app_controller.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  if (!kDebugMode ||
      !const bool.fromEnvironment('LOGIN_DISPOSABLE_DATABASE') ||
      AppConfig.apiBaseUrl != 'http://127.0.0.1:18053/api/v1' ||
      AppConfig.environment != 'development') {
    throw StateError('Sonda exclusiva para la API local desechable.');
  }
  runApp(const MaterialApp(home: _Probe()));
}

class _Probe extends StatefulWidget {
  const _Probe();
  @override
  State<_Probe> createState() => _ProbeState();
}

class _ProbeState extends State<_Probe> {
  String _status = 'Comprobando persistencia local';
  @override
  void initState() {
    super.initState();
    unawaited(_run());
  }

  Future<void> _run() async {
    final controller = AppController();
    try {
      await controller.initialize();
      if (controller.initializationError != null) throw StateError('restore');
      if (!controller.signedIn) {
        await controller.login(
          email: 'quimico.a@example.test',
          password: 'Ficticia-TT01-2026!',
        );
        await controller.selectLaboratory(
          '10000000-0000-4000-8000-000000000100',
        );
        if (await controller.store.readToken() == null) {
          throw StateError('write');
        }
        // ignore: avoid_print
        print('HU05_CURRENT_WRITE_PASS');
        if (mounted) setState(() => _status = 'Guardado seguro confirmado');
      } else {
        if (controller.activeTenantId != '10000000-0000-4000-8000-000000000100') {
          throw StateError('context');
        }
        await controller.logout();
        if (await controller.store.readToken() != null) {
          throw StateError('delete');
        }
        // ignore: avoid_print
        print('HU05_CURRENT_RESTORE_PASS');
        if (mounted) {
          setState(() => _status = 'Reapertura y limpieza confirmadas');
        }
      }
    } catch (_) {
      await controller.logout();
      // ignore: avoid_print
      print('HU05_CURRENT_NATIVE_FAIL');
      if (mounted) setState(() => _status = 'Validación no completada');
    } finally {
      controller.dispose();
    }
  }

  @override
  Widget build(BuildContext context) =>
      Scaffold(body: Center(child: Text(_status)));
}
