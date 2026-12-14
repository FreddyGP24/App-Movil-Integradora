import 'package:flutter/material.dart';

import '../models/result_release.dart';
import '../services/api_client.dart';
import '../services/app_controller.dart';
import '../widgets/laboratory_query.dart';
import '../widgets/workspace.dart';

class ReleaseResultsScreen extends StatelessWidget {
  const ReleaseResultsScreen({
    super.key,
    required this.controller,
    required this.orderId,
    required this.patientId,
  });

  final AppController controller;
  final String orderId, patientId;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Revisión final')),
    body: SafeArea(
      child: LaboratoryQuery<ResultReleaseReview>(
        controller: controller,
        queryId: orderId,
        load: (lab) => controller.labApi.reviewSavedResults(
          orderId: orderId,
          laboratoryId: lab,
          patientId: patientId,
        ),
        builder: (context, review, reload) => _ReleaseForm(
          controller: controller,
          review: review,
          reload: reload,
        ),
      ),
    ),
  );
}

class _ReleaseForm extends StatefulWidget {
  const _ReleaseForm({
    required this.controller,
    required this.review,
    required this.reload,
  });

  final AppController controller;
  final ResultReleaseReview review;
  final Future<void> Function() reload;

  @override
  State<_ReleaseForm> createState() => _ReleaseFormState();
}

class _ReleaseFormState extends State<_ReleaseForm> {
  bool _confirmed = false, _warnings = false, _busy = false;
  bool _uncertain = false, _needsRefresh = false;
  ReleaseSignature? _signature;
  String? _error;

  Future<void> _release() async {
    final controller = widget.controller;
    final review = widget.review;
    final signature = _signature;
    final account = controller.user?.id;
    final navigation = controller.navigationVersion;
    bool current() =>
        mounted &&
        controller.authenticated &&
        !controller.checkingSession &&
        controller.user?.role == 'QUIMICO' &&
        controller.user?.id == account &&
        controller.activeTenantId == review.laboratoryId &&
        controller.navigationVersion == navigation;

    if (_busy ||
        _needsRefresh ||
        !_confirmed ||
        signature == null ||
        (review.hasWarnings && !_warnings) ||
        review.token == null ||
        !current()) {
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final version = await controller.labApi.releaseResults(
        review,
        signature: signature,
        confirmWarnings: _warnings,
      );
      if (mounted && current()) Navigator.of(context).pop(version);
    } catch (error) {
      if (!current()) return;
      setState(() {
        final status = error is ApiException ? error.statusCode : null;
        _uncertain = status == null || status >= 500 || status == 429;
        _needsRefresh = !_uncertain;
        _error = switch (error) {
          ApiException(statusCode: 429) =>
            'Demasiadas solicitudes. Espera un momento antes de reintentar.',
          ApiException(statusCode: 409) =>
            'La orden o el borrador cambió. Vuelve a consultar y verifica los datos.',
          ApiException(:final errors) when errors.isNotEmpty =>
            errors.values.expand((messages) => messages).join('\n'),
          _ when _uncertain =>
            'No se pudo confirmar la liberación. Puedes reintentar la misma solicitud.',
          _ => 'No se pudo liberar la orden. Vuelve a consultar la revisión.',
        };
      });
    } finally {
      if (current()) setState(() => _busy = false);
    }
  }

  String _shownValue(ReleaseResult row) =>
      row.value == null ? 'Pendiente' : [row.value, ?row.unit].join(' ');

  Widget _reportPreview(ResultReleaseReview review) => Card(
    child: ExpansionTile(
      key: const Key('release-preview'),
      leading: const Icon(Icons.description_outlined),
      title: const Text('Previsualizar informe'),
      childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      expandedCrossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Vista previa del informe'),
        Text('${review.patientName} · ${review.patientFolio}'),
        Text('Orden ${review.folio}'),
        if (review.responsible case final name?) Text('Responsable $name'),
        Text(_signature?.label ?? 'Firma por elegir'),
        for (final study in review.studies) ...[
          const Divider(),
          Text(study.name, style: const TextStyle(fontWeight: FontWeight.bold)),
          for (final row in study.results)
            Text('${row.name} · ${_shownValue(row)}'),
        ],
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final review = widget.review;
    final colors = Theme.of(context).colorScheme;
    final version = review.releasedVersion;
    final canConfirm = !_busy && !_uncertain && !_needsRefresh;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        WorkspaceHeading(
          title: 'Revisión y liberación',
          subtitle: 'Orden ${review.folio} · Paciente ${review.patientFolio}',
          icon: Icons.assignment_turned_in_outlined,
        ),
        Text(review.patientName, style: Theme.of(context).textTheme.titleLarge),
        if (version != null) Text('La versión $version ya fue liberada.'),
        for (final study in review.studies)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    study.name,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  if (study.method case final method?) Text('Método $method'),
                  for (final sample in study.samples)
                    Text(
                      [
                        sample.code,
                        ?sample.type,
                        ?sample.container,
                        ?sample.additive,
                        sample.status,
                      ].join(' · '),
                    ),
                  for (final row in study.results)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(row.name),
                      subtitle: Text(
                        [
                          if (row.method case final method?) 'Método $method',
                          _shownValue(row),
                          if (row.reference case final reference?)
                            'Referencia $reference',
                          ?row.warning,
                        ].join('\n'),
                      ),
                    ),
                ],
              ),
            ),
          ),
        for (final blocker in review.blockers)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(blocker, style: TextStyle(color: colors.error)),
          ),
        if (review.responsible case final name?)
          Text(
            [
              'Responsable $name',
              if (review.professionalId case final id?) 'Cédula $id',
            ].join(' · '),
          ),
        if (review.token != null) ...[
          const SizedBox(height: 12),
          DropdownButtonFormField<ReleaseSignature>(
            key: const Key('release-signature'),
            initialValue: _signature,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Firma utilizada'),
            hint: const Text('Elige cómo firmar'),
            items: [
              for (final signature in review.signatures)
                DropdownMenuItem(
                  value: signature,
                  child: Text(signature.label),
                ),
            ],
            onChanged: canConfirm
                ? (value) => setState(() {
                    _signature = value;
                    _confirmed = false;
                  })
                : null,
          ),
          if (!review.signatures.contains(ReleaseSignature.electronic))
            const Text(
              'Configura tu firma electrónica en «Mi firma» desde la web.',
            ),
          if (_signature == ReleaseSignature.paper)
            const Text(
              'Recepción podrá imprimir el PDF para que se firme en papel.',
            ),
        ],
        if (review.studies.isNotEmpty) _reportPreview(review),
        if (review.token != null) ...[
          CheckboxListTile(
            key: const Key('release-identity'),
            contentPadding: EdgeInsets.zero,
            title: const Text(
              'Confirmo que revisé el paciente, la orden, las muestras, los resultados y la vista previa.',
            ),
            value: _confirmed,
            onChanged: canConfirm && _signature != null
                ? (value) => setState(() => _confirmed = value == true)
                : null,
          ),
          if (review.hasWarnings)
            CheckboxListTile(
              key: const Key('release-warnings'),
              contentPadding: EdgeInsets.zero,
              title: const Text(
                'Revisé y confirmo los valores fuera del intervalo esperado.',
              ),
              value: _warnings,
              onChanged: canConfirm
                  ? (value) => setState(() => _warnings = value == true)
                  : null,
            ),
          FilledButton.icon(
            key: const Key('release-submit'),
            onPressed:
                !_busy &&
                    !_needsRefresh &&
                    _confirmed &&
                    _signature != null &&
                    (!review.hasWarnings || _warnings)
                ? _release
                : null,
            icon: const Icon(Icons.draw_outlined),
            label: Text(
              _uncertain
                  ? 'Reintentar liberación'
                  : _signature == ReleaseSignature.paper
                  ? 'Liberar para imprimir'
                  : 'Firmar y liberar',
            ),
          ),
        ],
        if (_busy) const LinearProgressIndicator(),
        if (_error case final error?)
          Text(error, style: TextStyle(color: colors.error)),
        if (version == null) ...[
          OutlinedButton(
            onPressed: _busy ? null : widget.reload,
            child: const Text('Volver a consultar'),
          ),
          TextButton(
            onPressed: _busy ? null : () => Navigator.of(context).maybePop(),
            child: const Text('Volver a captura'),
          ),
        ],
      ],
    );
  }
}
