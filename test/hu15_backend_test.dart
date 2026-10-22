import 'package:flutter_test/flutter_test.dart';
import 'package:labflow_mobile/core/app_config.dart';
import 'package:labflow_mobile/services/app_controller.dart';
import 'package:labflow_mobile/services/api_client.dart';
import 'package:labflow_mobile/services/order_actions.dart';

import 'hu05_test.dart' as auth;

const runBackend = bool.fromEnvironment('RUN_HU15_BACKEND_ACCEPTANCE');
const tenantA = '10000000-0000-4000-8000-000000000100';
const orderA = '10000000-0000-4000-8000-000000000118';
const orderB = '10000000-0000-4000-8000-000000000218';
const sampleA = '10000000-0000-4000-8000-000000000120';

void main() {
  test(
    'HU-15 real API: listado, detalle, muestra, roles y aislamiento',
    () async {
      expect(AppConfig.apiBaseUrl, 'http://127.0.0.1:18065/api/v1');
      final store = auth.Store();
      final controller = AppController(secureStore: store);
      addTearDown(controller.dispose);
      await controller.initialize();
      await controller.login(
        email: 'quimico.a@example.test',
        password: 'Ficticia-TT01-2026!',
      );
      await controller.selectLaboratory(tenantA);
      final page = await controller.labApi.ordersPage(laboratoryId: tenantA);
      expect(page.items.map((order) => order.id), contains(orderA));
      expect(page.items.map((order) => order.id), isNot(contains(orderB)));
      final order = await controller.labApi.orderConsultation(
        orderA,
        laboratoryId: tenantA,
      );
      expect(order.summary.patientName, contains('Paciente ficticio'));
      expect(order.samples.single.id, sampleA);
      expect(order.actions.capture, true);
      expect(order.actions.reports, false);
      final sample = await controller.labApi.sampleConsultation(
        orderA,
        sampleA,
        laboratoryId: tenantA,
      );
      expect(sample.target.orderId, orderA);
      expect(sample.target.detailIds, isNotEmpty);
      await expectLater(
        controller.labApi.orderConsultation(orderB, laboratoryId: tenantA),
        throwsA(isA<ApiException>().having((e) => e.statusCode, 'status', 404)),
      );
      final opened = <Uri>[];
      final service = OrderActionService(
        launch: (uri) async {
          opened.add(uri);
          return true;
        },
      );
      await service.execute(
        controller: controller,
        shownOrder: order,
        action: OrderAction.capture,
      );
      expect(
        opened.single.toString(),
        'http://127.0.0.1:18065/orders/$orderA/capture',
      );
      await controller.logout();

      await controller.login(
        email: 'recepcion.a@example.test',
        password: 'Ficticia-TT01-2026!',
      );
      await controller.selectLaboratory(tenantA);
      final reception = await controller.labApi.orderConsultation(
        orderA,
        laboratoryId: tenantA,
      );
      expect(reception.summary.patientId, order.summary.patientId);
      expect(reception.actions.capture, false);
      await expectLater(
        service.execute(
          controller: controller,
          shownOrder: reception,
          action: OrderAction.capture,
        ),
        throwsA(isA<ApiException>().having((e) => e.statusCode, 'status', 403)),
      );
      expect(opened.length, 1);
    },
    skip: !runBackend ? 'Requiere servidor y SQLite desechables HU-15.' : false,
  );
}
