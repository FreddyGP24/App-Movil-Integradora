import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:labflow_mobile/screens/order_detail_screen.dart';

import 'hu05_test.dart' as auth;
import 'hu15_detail_test.dart' as detail;
import 'hu15_test.dart' as listing;
import 'widget_network.dart';

void main() {
  for (final resume in [true, false]) {
    testWidgets(
      resume
          ? 'HU-18 al volver de la web consulta los recipientes recién registrados'
          : 'HU-18 actualizar recipientes carga los registrados sin salir de la app',
      (tester) async {
        tester.view.physicalSize = const Size(800, 1100);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final h = auth.Harness();
        await tester.runAsync(() => listing.ready(h));
        var registered = false;
        var reads = 0;
        h.server.handler = (request) {
          if (request.path == '/ordenes/order-a/muestras') {
            reads++;
            final response = detail.samplesResponse();
            if (!registered) {
              response['data']['muestras'] = [];
            } else {
              response['data']['muestras'][0]['estado'] = 'recibida';
            }
            return Future.value(auth.json(response));
          }
          return detail.detailHandler(request);
        };
        await tester.pumpWidget(
          MaterialApp(
            home: OrderDetailScreen(
              controller: h.controller,
              orderId: 'order-a',
            ),
          ),
        );
        await pumpNetwork(tester);
        expect(
          find.text('Aún no hay recipientes registrados.'),
          findsOneWidget,
        );
        expect(
          find.textContaining('Los requisitos del catálogo'),
          findsOneWidget,
        );
        expect(reads, 1);
        registered =
            true; // The web registers/receives the samples while the app is away.
        if (resume) {
          await tester.runAsync(h.controller.revalidateSessionOnResume);
        } else {
          await tester.ensureVisible(find.byKey(const Key('refresh-samples')));
          await tester.tap(find.byKey(const Key('refresh-samples')));
        }
        await pumpNetwork(tester);
        expect(reads, 2);
        expect(find.text('Aún no hay recipientes registrados.'), findsNothing);
        expect(find.byKey(const ValueKey('sample-sample-1')), findsOneWidget);
        expect(find.text('Recibida'), findsOneWidget);
      },
    );
  }
}
