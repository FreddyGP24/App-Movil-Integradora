import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:labflow_mobile/core/app_theme.dart';
import 'package:labflow_mobile/screens/login_screen.dart';
import 'package:labflow_mobile/services/app_controller.dart';
import 'package:labflow_mobile/widgets/lidia_brand.dart';
import 'package:labflow_mobile/widgets/common.dart';
import 'widget_test.dart' show MemoryStore;

void main() {
  late AppController controller;
  setUp(() async {
    controller = AppController(secureStore: MemoryStore());
    await controller.initialize();
  });
  tearDown(() => controller.dispose());

  testWidgets('empty states remain readable in short viewports', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: const Scaffold(
          body: Center(
            child: SizedBox(
              width: 280,
              height: 180,
              child: EmptyState(
                icon: Icons.search,
                title: 'Sin resultados',
                message: 'Actualiza la búsqueda para consultar tus registros.',
              ),
            ),
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    await tester.ensureVisible(
      find.text('Actualiza la búsqueda para consultar tus registros.'),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  Widget login({bool reduceMotion = false, double scale = 1}) => MaterialApp(
    theme: AppTheme.light,
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(
        disableAnimations: reduceMotion,
        textScaler: TextScaler.linear(scale),
      ),
      child: child!,
    ),
    home: LoginScreen(controller: controller),
  );

  testWidgets('login entrance finishes without an endless animation', (
    tester,
  ) async {
    await tester.pumpWidget(login());
    final fade = tester.widget<FadeTransition>(
      find.byKey(const Key('login-brand-reveal')),
    );
    expect(fade.opacity.value, 0);
    await tester.pump(const Duration(milliseconds: 300));
    expect(fade.opacity.value, greaterThan(0));
    expect(fade.opacity.value, lessThan(1));
    await tester.pumpAndSettle();
    expect(fade.opacity.value, 1);
    expect(find.byType(LidiaBrandMark), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('reduced motion presents login immediately', (tester) async {
    await tester.pumpWidget(login(reduceMotion: true));
    expect(
      tester
          .widget<FadeTransition>(find.byKey(const Key('login-brand-reveal')))
          .opacity
          .value,
      1,
    );
    expect(tester.binding.transientCallbackCount, 0);
    expect(find.text('Iniciar sesión'), findsOneWidget);
  });

  testWidgets('compact screen and large text keep sign in reachable', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(login(reduceMotion: true, scale: 1.8));
    await tester.ensureVisible(find.text('Iniciar sesión'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.ensureVisible(find.text('Continuar con Google'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
