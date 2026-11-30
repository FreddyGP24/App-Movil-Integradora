import 'dart:io';
import 'dart:ui' as ui;
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:labflow_mobile/core/access_profile.dart';
import 'package:labflow_mobile/core/app_theme.dart';
import 'package:labflow_mobile/models/models.dart';
import 'package:labflow_mobile/models/report_catalog.dart';
import 'package:labflow_mobile/screens/ai_capture_screen.dart';
import 'package:labflow_mobile/screens/capture_results_screen.dart';
import 'package:labflow_mobile/screens/home_screen.dart';
import 'package:labflow_mobile/screens/laboratory_screen.dart';
import 'package:labflow_mobile/screens/login_screen.dart';
import 'package:labflow_mobile/screens/narrative_screen.dart';
import 'package:labflow_mobile/screens/order_detail_screen.dart';
import 'package:labflow_mobile/screens/orders_screen.dart';
import 'package:labflow_mobile/screens/password_recovery_screen.dart';
import 'package:labflow_mobile/screens/patient_detail_screen.dart';
import 'package:labflow_mobile/screens/patients_screen.dart';
import 'package:labflow_mobile/screens/report_versions_screen.dart';
import 'package:labflow_mobile/screens/report_pdf_screen.dart';
import 'package:labflow_mobile/screens/sample_detail_screen.dart';
import 'package:labflow_mobile/screens/sample_scanner_screen.dart';
import 'package:labflow_mobile/screens/staff_screen.dart';
import 'package:labflow_mobile/services/api_client.dart';
import 'package:labflow_mobile/services/app_controller.dart';
import 'hu05_test.dart' as auth;
import 'hu15_detail_test.dart' as details;
import 'hu15_test.dart' as listing;
import 'hu18_draft_test.dart' as draft;
import 'hu21_screen_test.dart' show PhotoPicker;
import 'hu43_owner_test.dart' as owner;
import 'hu25_reports_test.dart' as reports;
import 'agenda_test.dart' as agenda;
import 'package:labflow_mobile/screens/agenda_screen.dart';
import 'widget_network.dart';

const patient = Patient(
  id: 'patient-a',
  fullName: 'María Fernanda Hernández · Paciente ficticio',
  birthDate: '1990-01-01',
  age: 36,
  gender: 'Otro',
  email: 'paciente.ficticio@example.test',
  phone: '000 000 0000',
);
const patientJson = {
  'id': 'patient-a',
  'full_name': 'María Fernanda Hernández · Paciente ficticio',
  'fecha_nacimiento': '1990-01-01',
  'edad': 36,
  'genero': 'Otro',
  'correo': 'paciente.ficticio@example.test',
  'telefono': '000 000 0000',
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const output = String.fromEnvironment('WORKSPACE_PREVIEW_DIR');
  const font = String.fromEnvironment('WORKSPACE_PREVIEW_FONT');
  setUpAll(() async {
    if (font.isNotEmpty) {
      final bytes = await File(font).readAsBytes();
      for (final family in ['WorkspacePreview', 'Roboto', 'Ahem']) {
        await (FontLoader(
          family,
        )..addFont(Future.value(ByteData.sublistView(bytes)))).load();
      }
      const iconFont = String.fromEnvironment('WORKSPACE_ICON_FONT');
      if (iconFont.isNotEmpty) {
        final icons = await File(iconFont).readAsBytes();
        await (FontLoader(
          'MaterialIcons',
        )..addFont(Future.value(ByteData.sublistView(icons)))).load();
      }
    }
  });
  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugin.csdcorp.com/speech_to_text'),
          (call) async => call.method == 'initialize' ? false : null,
        );
  });

  for (final compact in [false, true]) {
    for (final screen in [
      'login',
      'laboratorios',
      'pacientes',
      'expediente',
      'ordenes',
      'orden',
      'muestra',
      'lector',
      'captura',
      'ia',
      'narracion',
      'agenda',
      'reportes',
      'pdf',
      'perfil',
      'recuperacion',
      'personal',
      'invitacion',
    ]) {
      testWidgets(
        '$screen: ${compact ? '320px y texto ampliado' : 'vista móvil completa'}',
        (tester) async {
          tester.view.physicalSize = compact
              ? const Size(320, 568)
              : const Size(390, 844);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          final h = auth.Harness();
          await tester.runAsync(() => listing.ready(h));
          final drafts = draft.DraftServer();
          h.server.handler = (request) {
            if (request.path == '/agenda') {
              return Future.value(auth.json(agenda.agenda()));
            }
            if (screen == 'narracion' && request.path == '/ordenes') {
              final response = details.detailResponse()['data'];
              response['id'] = '00000000-0000-4000-8000-000000000001';
              return Future.value(
                auth.json({
                  'data': [response],
                }),
              );
            }
            if (request.path == '/pacientes') {
              return Future.value(
                auth.json({
                  'data': [patientJson],
                }),
              );
            }
            if (request.path == '/pacientes/patient-a') {
              return Future.value(auth.json({'data': patientJson}));
            }
            if (request.path == '/ordenes/order-a/reportes') {
              return Future.value(
                auth.json({
                  'data': {
                    'orden_clinica_id': 'order-a',
                    'tenant_id': 'a',
                    'estado': 'borrador',
                    'versiones': [],
                  },
                }),
              );
            }
            return drafts.handle(request) ?? details.detailHandler(request);
          };
          var controller = h.controller;
          if (screen == 'personal' || screen == 'invitacion') {
            final store = owner.OwnerStore();
            final server = owner.OwnerBackend();
            final dio = Dio(BaseOptions(baseUrl: 'https://fixture.test/api/v1'))
              ..httpClientAdapter = server;
            controller = AppController(
              secureStore: store,
              client: ApiClient(store, dio: dio, profile: AccessProfile.owner),
            );
            addTearDown(controller.dispose);
            await tester.runAsync(() async {
              await controller.initialize();
              await controller.login(
                email: 'owner@example.test',
                password: 'ficticia',
              );
              await controller.selectLaboratory('a');
            });
          }
          final Widget page = switch (screen) {
            'login' => LoginScreen(controller: controller),
            'laboratorios' => LaboratoryScreen(controller: controller),
            'pacientes' => Scaffold(
              body: PatientsScreen(controller: controller),
            ),
            'expediente' => PatientDetailScreen(
              controller: controller,
              patientId: patient.id,
            ),
            'ordenes' => Scaffold(body: OrdersScreen(controller: controller)),
            'orden' => OrderDetailScreen(
              controller: controller,
              orderId: 'order-a',
            ),
            'muestra' => SampleDetailScreen(
              controller: controller,
              orderId: 'order-a',
              sampleId: 'sample-1',
            ),
            'lector' => SampleScannerScreen(controller: controller),
            'captura' => CaptureResultsScreen(
              controller: controller,
              target: draft.target,
            ),
            'ia' => AiCaptureScreen(
              controller: controller,
              target: draft.target,
              picker: PhotoPicker(),
            ),
            'narracion' => NarrativeScreen(
              controller: controller,
              patient: patient,
            ),
            'reportes' => ReportVersionsScreen(
              controller: controller,
              orderId: 'order-a',
              orderFolio: 'ORD-000001',
            ),
            'pdf' => ReportPdfScreen(
              controller: controller,
              orderId: reports.orderId,
              orderFolio: 'ORD-000001',
              version: ReportCatalog.fromResponse(
                reports.catalog(),
                orderId: reports.orderId,
                tenantId: 'a',
              ).versions.first,
            ),
            'agenda' => Scaffold(body: AgendaScreen(controller: controller)),
            'perfil' => HomeScreen(controller: controller),
            'recuperacion' => PasswordRecoveryScreen(controller: controller),
            _ => Scaffold(body: StaffScreen(controller: controller)),
          };
          final baseTheme = AppTheme.light;
          await tester.pumpWidget(
            RepaintBoundary(
              key: const Key('workspace-preview'),
              child: MaterialApp(
                debugShowCheckedModeBanner: false,
                theme: font.isEmpty
                    ? baseTheme
                    : baseTheme.copyWith(
                        textTheme: baseTheme.textTheme.apply(
                          fontFamily: 'WorkspacePreview',
                        ),
                      ),
                builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(context).copyWith(
                    textScaler: TextScaler.linear(compact ? 1.6 : 1),
                    disableAnimations: true,
                  ),
                  child: child!,
                ),
                home: page,
              ),
            ),
          );
          await pumpNetwork(tester);
          if (screen == 'perfil') {
            await tester.tap(find.text('Perfil'));
            await tester.pump(const Duration(seconds: 2));
            await tester.pumpAndSettle();
          }
          if (screen == 'invitacion') {
            await tester.scrollUntilVisible(
              find.text('Invitar personal'),
              250,
              scrollable: find.byType(Scrollable).first,
            );
            await tester.tap(find.text('Invitar personal'));
            await tester.pumpAndSettle();
          }
          expect(
            tester.takeException(),
            isNull,
            reason: 'Initial layout of $screen',
          );
          if (!compact && output.isNotEmpty) {
            final boundary = tester.renderObject<RenderRepaintBoundary>(
              find.byKey(const Key('workspace-preview')),
            );
            await tester.runAsync(() async {
              await Directory(output).create(recursive: true);
              final image = await boundary.toImage(pixelRatio: 2);
              final bytes = await image.toByteData(
                format: ui.ImageByteFormat.png,
              );
              await File(
                '$output/$screen.png',
              ).writeAsBytes(bytes!.buffer.asUint8List());
              image.dispose();
            });
          }
          // Traverse the actual form/list to exercise off-screen content as well.
          final scrollables = find
              .byWidgetPredicate(
                (widget) =>
                    widget is Scrollable &&
                    widget.axisDirection == AxisDirection.down,
              )
              .hitTestable();
          if (scrollables.evaluate().isNotEmpty) {
            for (var step = 0; step < 4; step++) {
              await tester.drag(scrollables.first, const Offset(0, -350));
              await tester.pumpAndSettle();
              expect(
                tester.takeException(),
                isNull,
                reason: 'Scrolled layout of $screen',
              );
            }
          }
          if (screen == 'invitacion') {
            await tester.ensureVisible(find.text('Cancelar'));
            await tester.tap(find.text('Cancelar'));
            await tester.pumpAndSettle();
          }
          expect(
            h.server.requests.where(
              (request) =>
                  request.method != 'GET' && !request.path.startsWith('/auth/'),
            ),
            isEmpty,
            reason: 'Preview must not modify clinical data',
          );
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pumpAndSettle();
        },
      );
    }
  }
}
