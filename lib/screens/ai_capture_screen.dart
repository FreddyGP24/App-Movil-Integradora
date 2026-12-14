import 'dart:async';

import 'package:flutter/material.dart';
import '../widgets/workspace.dart';
import 'package:image_picker/image_picker.dart';

import '../models/ai_capture.dart';
import '../models/order_consultation.dart';
import '../services/ai_capture_editor.dart';
import '../services/ai_photo.dart';
import '../services/api_client.dart';
import '../services/app_controller.dart';
import '../widgets/ai_photo_preparation.dart';

class AiCaptureScreen extends StatefulWidget {
  const AiCaptureScreen({
    super.key,
    required this.controller,
    required this.target,
    this.picker,
  });
  final AppController controller;
  final OrderWorkTarget target;
  final AiPhotoPicker? picker;
  @override
  State<AiCaptureScreen> createState() => _AiCaptureScreenState();
}

class _AiCaptureScreenState extends State<AiCaptureScreen>
    with WidgetsBindingObserver {
  late AiCaptureEditor editor;
  late AiPhotoPicker picker;
  bool picking = false, editingImage = false, allowExit = false, asking = false;
  String? pickerMessage;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initialize();
    unawaited(_discardLost());
  }

  void _initialize() {
    editor = AiCaptureEditor(widget.controller, widget.target);
    picker = widget.picker ?? AiPhotoPicker();
    unawaited(editor.load());
  }

  Future<void> _discardLost() async {
    try {
      if (await picker.discardLostSelection() && mounted) {
        setState(
          () => pickerMessage =
              'Android interrumpió la selección anterior. Elige de nuevo la imagen y confirma su muestra.',
        );
      }
    } catch (_) {
      /* No recovered file is ever attached to a new context. */
    }
  }

  @override
  void didUpdateWidget(covariant AiCaptureScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.target != widget.target ||
        oldWidget.controller != widget.controller) {
      editor.dispose();
      picking = false;
      editingImage = false;
      pickerMessage = null;
      _initialize();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) =>
      editor.foreground(state == AppLifecycleState.resumed);
  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    editor.dispose();
    super.dispose();
  }

  Future<void> _pick(ImageSource source) async {
    if (picking || !editor.canPrepare) return;
    final current = editor;
    setState(() {
      picking = true;
      pickerMessage = null;
    });
    try {
      final image = await picker.pick(source);
      if (!mounted || editor != current || !current.contextValid) return;
      if (image != null) {
        current.setPhoto(image);
        setState(() => editingImage = false);
      }
    } catch (failure) {
      if (mounted && editor == current && current.contextValid) {
        setState(
          () => pickerMessage = failure is ApiException
              ? failure.message
              : 'No se pudo leer la imagen. Elige otra foto JPEG, PNG o WebP.',
        );
      }
    } finally {
      if (mounted && editor == current) setState(() => picking = false);
    }
  }

  Future<void> _leave() async {
    if (!mounted || asking) return;
    if (editor.busy || picking) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Espera a que termine la operación.')),
      );
      return;
    }
    if (editor.hasWork && editor.contextValid && editor.message == null) {
      asking = true;
      final leave = await showDialog<bool>(
        context: context,
        builder: (dialog) => AlertDialog(
          title: const Text('Volver a captura manual'),
          content: Text(
            editor.uncertain
                ? 'El guardado podría haber llegado al servidor. Al volver se consultará el borrador actual. Las decisiones temporales se perderán.'
                : 'Las decisiones sin guardar se perderán. Una extracción ya enviada puede continuar; no modifica el borrador sin tu confirmación.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog, false),
              child: const Text('Seguir revisando'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialog, true),
              child: const Text('Volver a captura manual'),
            ),
          ],
        ),
      );
      asking = false;
      if (leave != true || !mounted) return;
    }
    setState(() => allowExit = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) Navigator.pop(context);
    });
  }

  Future<void> _compare() async {
    final result = await editor.compare();
    if (!mounted || result == null || !editor.ready) return;
    final (draft, execution) = result;
    final received = execution.state == 'recibida' && draft.canEdit;
    final adopt = await showDialog<bool>(
      context: context,
      builder: (dialog) => ListenableBuilder(
        listenable: editor,
        builder: (_, _) => !editor.ready
            ? AlertDialog(
                title: const Text('La sesión cambió'),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(dialog),
                    child: const Text('Cerrar'),
                  ),
                ],
              )
            : AlertDialog(
                title: Text('Borrador actual · revisión ${draft.revision}'),
                content: SizedBox(
                  width: 450,
                  child: SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${draft.patientName} · ${draft.orderFolio} · ${draft.target.sampleCode}',
                        ),
                        for (final row in execution.proposals)
                          Text(
                            '${row.field.name}\nServidor: ${draft.values[row.field.key] ?? 'Pendiente'}\nTu revisión: ${editor.values[row.id] ?? 'Pendiente'}\nDecisión guardada: ${row.decision}\n',
                          ),
                        Text(
                          received
                              ? 'Comprueba que la foto recibida corresponda al paciente, la orden y la muestra indicados.'
                              : 'Al usar el estado actual se limpian tus decisiones. Revisa y confirma de nuevo.',
                        ),
                      ],
                    ),
                  ),
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(dialog, false),
                    child: const Text('Cancelar'),
                  ),
                  FilledButton(
                    onPressed: () => Navigator.pop(dialog, true),
                    child: Text(
                      received
                          ? 'Confirmar identidad de la foto'
                          : 'Usar estado actual y revisar de nuevo',
                    ),
                  ),
                ],
              ),
      ),
    );
    if (adopt == true && mounted) editor.useCurrent(draft, execution);
  }

  Widget _identity() {
    final draft = editor.draft!;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              draft.patientName,
              style: Theme.of(context).textTheme.titleLarge,
            ),
            Text('Paciente ${draft.patientFolio} · Orden ${draft.orderFolio}'),
            Text(
              'Muestra ${draft.target.sampleCode} · ${draft.container ?? 'Sin recipiente'} · ${draft.sampleStatus}',
            ),
            Text('Borrador · revisión ${draft.revision}'),
            DropdownButtonFormField<String>(
              key: ValueKey('ai-study-${editor.detailId}'),
              initialValue: editor.detailId,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Estudio de esta muestra',
              ),
              items: [
                for (final study in draft.aiStudies)
                  DropdownMenuItem(value: study.id, child: Text(study.name)),
              ],
              onChanged: editor.canPrepare && !picking
                  ? (id) {
                      if (id != null) editor.selectStudy(id);
                    }
                  : null,
            ),
          ],
        ),
      ),
    );
  }

  Widget _proposal(AiProposal row) {
    final field = row.field;
    final editable = editor.canDecide && row.decision == 'pendiente';
    final chosen = editor.decisions[row.id];
    final initial = editor.values[row.id];
    final saved = editor.draft!.values[field.key];
    final summary = editor.execution?.summary;
    final conversion = summary?.conversions[field.id];
    final showOriginal =
        conversion != null && !editor.correctingConversion(row);
    final studySuffix = conversion == null ? '' : ' ${conversion.studyUnit}';
    final unitless = editor.execution?.unitlessLiteral(row) != null;
    final checkMarker = editor.execution!.needsMarkerCheck(row);
    final highlighted = summary?.highlighted;
    final suggested =
        summary?.fieldSuggestions[field.id] ??
        (highlighted != null &&
                (editor.usesHighlighted(row) ||
                    (highlighted.parameterIds.length == 1 &&
                        highlighted.parameterIds.contains(field.id)))
            ? highlighted
            : null);
    final missingUnit =
        unitless || (suggested != null && suggested.unit == null);
    final inputUnit = showOriginal
        ? conversion.originalUnit
        : (missingUnit ? null : field.unit);
    return Card(
      key: ValueKey('ai-row-${row.id}'),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SectionHeading(field.name),
            if (checkMarker) ...[
              if (row.text.isNotEmpty)
                Text('Lectura: ${row.text}')
              else if (suggested != null)
                Text('Lectura del marcador C: ${suggested.value}'),
              const Text(
                'Verifica que C sea el resultado de esta muestra en el equipo.',
              ),
              if (missingUnit)
                const Text(
                  'La foto no muestra la unidad. Confírmala antes de aceptar.',
                )
              else
                Text('Unidad leída: ${suggested?.unit}'),
            ] else if (suggested != null)
              Text(
                'Lectura destacada: ${suggested.value} · Unidad leída: ${suggested.unit ?? 'Ausente'}',
              )
            else ...[
              Text(
                'Lectura: ${row.text.isEmpty ? 'Sin texto legible' : row.text}',
              ),
              if (unitless)
                const Text(
                  'Lectura sin unidad. Verifica el parámetro y la unidad en el equipo antes de aceptar.',
                )
              else if (conversion == null)
                Text(
                  'Propuesta: ${row.value ?? 'Pendiente'} · Unidad leída: ${row.unit ?? 'Ausente'}',
                ),
            ],
            Text('Unidad del estudio: ${field.unit ?? 'Sin unidad'}'),
            if (conversion != null &&
                (!showOriginal || row.decision != 'pendiente'))
              Text(
                'Conversión de la foto: ${conversion.studyValue} ${conversion.studyUnit}',
              ),
            Text(
              'Borrador actual: ${saved == null ? 'Pendiente' : '$saved$studySuffix'}',
            ),
            if (row.reason != null && suggested == null && !unitless)
              Text(_reason(row.reason!)),
            for (final reference in field.references)
              Text('Referencia$studySuffix: $reference'),
            if (row.decision != 'pendiente')
              Text(
                'Revisión guardada: ${row.decision} · ${row.confirmedValue == null ? 'Sin valor aplicado' : '${row.confirmedValue}$studySuffix'}',
              )
            else ...[
              const SizedBox(height: 8),
              if (editor.usesHighlighted(row) ||
                  summary?.fieldSuggestions.containsKey(field.id) == true)
                const Text('Lectura destacada por verificar en la foto.'),
              if (suggested?.visibleLabel case final label?)
                Text(
                  'Etiqueta parcial «$label». Confirma el analito antes de aceptar.',
                ),
              if (!checkMarker && suggested != null && suggested.unit == null)
                const Text('Verifica la unidad en el equipo antes de aceptar.'),
              if (saved != null &&
                  field.normalize(initial) != null &&
                  field.normalize(initial) != field.normalize(saved))
                const Text(
                  'Al aceptar y guardar este valor, se actualizará el borrador.',
                ),
              if (field.type == 'seleccion')
                DropdownButtonFormField<String>(
                  key: ValueKey('ai-value-${editor.formEpoch}-${row.id}'),
                  initialValue: field.options.contains(initial)
                      ? initial
                      : null,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Valor revisado',
                  ),
                  items: [
                    const DropdownMenuItem<String>(
                      value: null,
                      child: Text('Pendiente'),
                    ),
                    for (final value in field.options)
                      DropdownMenuItem(value: value, child: Text(value)),
                  ],
                  onChanged: editable
                      ? (value) => editor.change(row, value)
                      : null,
                )
              else
                TextFormField(
                  key: ValueKey(
                    'ai-value-${editor.formEpoch}-${row.id}-$showOriginal',
                  ),
                  initialValue: showOriginal
                      ? conversion.originalValue
                      : initial,
                  enabled: editable,
                  readOnly: showOriginal,
                  maxLength: showOriginal ? null : 255,
                  keyboardType: field.type == 'numero'
                      ? const TextInputType.numberWithOptions(
                          decimal: true,
                          signed: true,
                        )
                      : TextInputType.text,
                  decoration: InputDecoration(
                    labelText: 'Valor revisado',
                    suffixText: inputUnit,
                    errorText: chosen == 'aceptada'
                        ? editor.valueError(row)
                        : null,
                  ),
                  onChanged: showOriginal
                      ? null
                      : (value) => editor.change(row, value),
                ),
              if (conversion != null) ...[
                if (showOriginal && chosen != 'rechazada')
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      'Si aceptas la lectura, se guardará ${conversion.studyValue} ${conversion.studyUnit}.',
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                  ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: editable
                        ? () => editor.toggleConversionCorrection(row)
                        : null,
                    icon: Icon(showOriginal ? Icons.edit_outlined : Icons.undo),
                    label: Text(
                      showOriginal
                          ? 'Corregir en ${conversion.studyUnit}'
                          : 'Usar lectura de la foto',
                    ),
                  ),
                ),
              ],
              if (editor.canUseHighlighted(row))
                OutlinedButton(
                  onPressed: () => editor.useHighlighted(row),
                  child: const Text('Usar lectura destacada'),
                ),
              Wrap(
                spacing: 8,
                children: [
                  ChoiceChip(
                    label: const Text('Aceptar valor'),
                    selected: chosen == 'aceptada',
                    onSelected: editable
                        ? (_) => editor.decide(row, 'aceptada')
                        : null,
                  ),
                  ChoiceChip(
                    label: const Text('Descartar'),
                    selected: chosen == 'rechazada',
                    onSelected: editable
                        ? (_) => editor.decide(row, 'rechazada')
                        : null,
                  ),
                  ChoiceChip(
                    label: const Text('Pendiente'),
                    selected: chosen == null,
                    onSelected: editable
                        ? (_) => editor.decide(row, null)
                        : null,
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  String _reason(String reason) => switch (reason) {
    'DATO_AUSENTE' =>
      'Dato ausente: escribe un valor revisado o déjalo pendiente.',
    'DATO_AMBIGUO' => 'Lectura ambigua: compara la foto y corrige manualmente.',
    'UNIDAD_AUSENTE' =>
      'No se leyó la unidad. Verifica la foto antes de confirmar.',
    'UNIDAD_NO_COINCIDE' =>
      'La unidad de la foto no tiene una conversión verificada para este campo.',
    'ANALITO_NO_COINCIDE' =>
      'La etiqueta de la foto no coincide con este campo.',
    'PERFIL_REQUERIDO' =>
      'La lectura necesita un perfil verificado del equipo.',
    'VALOR_CALIFICADO' =>
      'La lectura incluye un símbolo que no se puede guardar en un campo numérico.',
    'NO_CORRESPONDE' => 'Este campo no aparece en el estudio fotografiado.',
    'IMAGEN_ILEGIBLE' => 'No se pudo leer este campo en la foto.',
    'MUESTRA_AMBIGUA' => 'No se pudo asociar la lectura con una sola muestra.',
    _ => 'La lectura requiere corrección y revisión humana.',
  };

  Widget _extractionSummary(
    AiExecution execution,
    AiExtractionSummary summary,
  ) {
    final required = execution.proposals.where((row) => row.field.required);
    final reading = summary.highlighted;
    final suggestedField = reading?.parameterIds.singleOrNull;
    final needsVerification = required
        .where(
          (row) =>
              row.decision == 'pendiente' &&
              (row.field.id == suggestedField ||
                  summary.fieldSuggestions.containsKey(row.field.id) ||
                  execution.unitlessLiteral(row) != null),
        )
        .toList();
    final missing = required
        .where(
          (row) =>
              row.value == null &&
              row.decision != 'aceptada' &&
              !needsVerification.contains(row),
        )
        .toList();
    final detected = required.where((row) => row.value != null).length;
    final message = switch (summary.notices) {
      final codes when codes.contains('NO_CORRESPONDE') =>
        'Los resultados de la imagen no corresponden al estudio seleccionado. Revisa el estudio o toma otra foto.',
      final codes when codes.contains('IMAGEN_ILEGIBLE') =>
        'No se pueden leer los resultados. Toma otra foto con la pantalla enfocada.',
      final codes when codes.contains('MUESTRA_AMBIGUA') =>
        'La imagen no permite distinguir la muestra o el resultado final.',
      _ => null,
    };
    return Column(
      key: const Key('ai-extraction-summary'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Equipo detectado: ${summary.device}'),
        if (message != null) WorkspaceNotice(message: message),
        if (required.length > 1 && detected == required.length)
          WorkspaceNotice(
            message:
                'Se encontraron $detected de ${required.length} resultados requeridos.',
          ),
        if (reading != null)
          WorkspaceNotice(
            message:
                'Lectura destacada: ${reading.value}${reading.unit == null ? ' (sin unidad visible)' : ' ${reading.unit}'}'
                '${reading.reviewUnit == null ? '' : ' → ${reading.reviewValue} ${reading.reviewUnit}'}. '
                '${switch (reading.context) {
                  'memoria' => 'El equipo muestra un dato de memoria. Verifica que corresponda a esta muestra.',
                  'marcador_c' => 'Verifica que C sea el resultado de esta muestra y confirma la unidad.',
                  _ => 'Verifica el analito y la unidad antes de guardar.',
                }}',
          ),
        if (needsVerification.isNotEmpty)
          WorkspaceNotice(
            message:
                'Por verificar: ${needsVerification.map((row) => row.field.name).join(', ')}.',
          ),
        if (missing.isNotEmpty)
          WorkspaceNotice(
            message:
                '${needsVerification.isEmpty ? 'Se encontraron ${required.length - missing.length} de ${required.length} resultados requeridos. ' : ''}'
                'Faltan: ${missing.map((row) => row.field.name).join(', ')}.',
          ),
      ],
    );
  }

  Widget _body() {
    if (!editor.ready) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            editor.contextValid
                ? 'Comprobando sesión…'
                : editor.error ??
                      'La sesión o el laboratorio cambió. Vuelve a abrir la muestra.',
          ),
        ),
      );
    }
    if (editor.draft == null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (editor.busy) const CircularProgressIndicator(),
            if (editor.error != null) Text(editor.error!),
            if (!editor.busy)
              OutlinedButton(
                onPressed: editor.load,
                child: const Text('Volver a consultar'),
              ),
          ],
        ),
      );
    }
    final execution = editor.execution;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const WorkspaceHeading(
          title: 'Captura asistida por IA',
          subtitle: 'Prepara una imagen legible y revisa cada valor propuesto.',
          icon: Icons.document_scanner_outlined,
        ),
        _identity(),
        if (editor.draft!.reason != null) Text(editor.draft!.reason!),
        const WorkspaceNotice(
          message:
              'La IA propone valores para tu revisión. Verifica cada campo; sólo las decisiones confirmadas se guardan en el borrador.',
        ),
        if (editor.canPrepare) ...[
          const Text(
            'La cámara permite tomar una foto y la galería elegir una existente. Puedes cancelar sin enviar nada.',
          ),
          Wrap(
            spacing: 8,
            children: [
              OutlinedButton.icon(
                key: const Key('ai-camera'),
                onPressed: picking ? null : () => _pick(ImageSource.camera),
                icon: const Icon(Icons.camera_alt),
                label: const Text('Tomar foto'),
              ),
              OutlinedButton.icon(
                key: const Key('ai-gallery'),
                onPressed: picking ? null : () => _pick(ImageSource.gallery),
                icon: const Icon(Icons.photo_library_outlined),
                label: const Text('Elegir imagen'),
              ),
            ],
          ),
          if (editor.photo != null) ...[
            AiPhotoPreparation(
              photo: editor.photo!,
              onPrepared: editor.setPhoto,
              onEditingChanged: (value) => setState(() => editingImage = value),
            ),
            CheckboxListTile(
              key: const Key('ai-fictitious'),
              contentPadding: EdgeInsets.zero,
              title: const Text(
                'Confirmo que la imagen no contiene datos de personas reales ni identificadores visibles.',
              ),
              value: editor.fictitiousConfirmed,
              onChanged: picking
                  ? null
                  : (value) => editor.confirmFictitious(value == true),
            ),
            CheckboxListTile(
              key: const Key('ai-upload-identity'),
              contentPadding: EdgeInsets.zero,
              title: const Text(
                'Revisé paciente, orden, muestra, estudio e imagen antes de enviarla.',
              ),
              value: editor.identityConfirmed,
              onChanged: picking
                  ? null
                  : (value) => editor.confirmIdentity(value == true),
            ),
            FilledButton.icon(
              key: const Key('ai-send'),
              onPressed: editor.canSend && !editingImage && !picking
                  ? editor.send
                  : null,
              icon: const Icon(Icons.upload_outlined),
              label: const Text('Enviar y proponer con IA'),
            ),
          ],
        ],
        if (pickerMessage != null) Text(pickerMessage!),
        if (editingImage)
          const Text(
            'Aplica o deshaz los cambios de imagen antes de enviarla.',
          ),
        if (editor.canRetrySend)
          FilledButton(
            onPressed: editor.busy ? null : editor.send,
            child: const Text('Reintentar el mismo envío'),
          ),
        if (execution != null) ...[
          Text(
            'IA: ${execution.label}',
            key: const Key('ai-state'),
            style: Theme.of(context).textTheme.titleLarge,
          ),
          if (execution.state == 'fallido')
            Text(switch (execution.errorCode) {
              'SIN_CUOTA_IA' =>
                'El servicio de IA no tiene cuota disponible. Puedes seguir con captura manual.',
              'PRESUPUESTO_IA_AGOTADO' =>
                'Se alcanzó el límite de IA del laboratorio. Puedes seguir con captura manual.',
              'CONFIGURACION_IA' || 'ACCESO_IA' =>
                'El servidor no pudo acceder al servicio de IA. Puedes continuar con la captura manual.',
              'SOLICITUD_IA_RECHAZADA' || 'MODELO_NO_PERMITIDO' =>
                'El proveedor rechazó la solicitud de lectura. Puedes continuar con la captura manual.',
              'RESPUESTA_IA_INCOMPLETA' || 'ESQUEMA_IA_INVALIDO' =>
                'La lectura llegó incompleta o con un formato inválido. Intenta con una foto que muestre sólo el área de resultados.',
              'CONTEXTO_CAMBIADO' =>
                'La muestra o la orden cambió. Esta propuesta ya no se puede aplicar.',
              _ =>
                'No se pudo leer la imagen. Puedes volver a captura manual o tomar otra foto al reabrir.',
            }),
          if (!editor.conflict && !editor.uncertain)
            OutlinedButton(
              onPressed: editor.busy
                  ? null
                  : () => editor.refresh(userRequested: true),
              child: const Text('Consultar progreso'),
            ),
          if (execution.summary case final summary?)
            _extractionSummary(execution, summary),
          if (editor.serverImage != null) ...[
            const Text('Imagen procesada · pellizca para ampliar'),
            SizedBox(
              height: 280,
              child: InteractiveViewer(
                minScale: 1,
                maxScale: 5,
                child: Image.memory(editor.serverImage!, fit: BoxFit.contain),
              ),
            ),
          ],
          if (execution.state == 'completado') ...[
            const Text(
              'Compara cada parámetro con la imagen. Aceptar, corregir o descartar requiere una elección explícita. Los pendientes no se envían.',
            ),
            for (final row in execution.proposals) _proposal(row),
            CheckboxListTile(
              key: const Key('ai-confirm-identity'),
              contentPadding: EdgeInsets.zero,
              title: Text(
                execution.proposals.any(
                      (row) =>
                          editor.decisions[row.id] == 'aceptada' &&
                          execution.needsMarkerCheck(row),
                    )
                    ? 'Confirmo paciente, orden, muestra y decisiones. También verifiqué el marcador C y la unidad en el equipo.'
                    : 'Confirmo paciente, orden, muestra y las decisiones elegidas.',
              ),
              value: editor.identityConfirmed,
              onChanged: editor.canDecide
                  ? (value) => editor.confirmIdentity(value == true)
                  : null,
            ),
            if (editor.warningsNeeded)
              CheckboxListTile(
                key: const Key('ai-confirm-warnings'),
                contentPadding: EdgeInsets.zero,
                title: const Text(
                  'Revisé y confirmo los valores fuera del intervalo esperado.',
                ),
                value: editor.warningsConfirmed,
                onChanged: editor.canDecide
                    ? (value) => editor.confirmWarnings(value == true)
                    : null,
              ),
            FilledButton(
              key: const Key('ai-save'),
              onPressed: editor.canConfirm ? editor.confirm : null,
              child: Text(
                editor.uncertain
                    ? 'Reintentar la misma confirmación'
                    : 'Guardar decisiones en borrador',
              ),
            ),
          ],
        ],
        if (editor.error != null)
          Text(
            editor.error!,
            key: const Key('ai-error'),
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        for (final entry in editor.errors.entries) Text(entry.value.join('\n')),
        if (editor.message != null)
          Text(editor.message!, key: const Key('ai-saved')),
        if (editor.conflict || editor.uncertain)
          OutlinedButton(
            onPressed: editor.busy ? null : _compare,
            child: const Text('Comparar con el servidor'),
          ),
        if (editor.busy || picking)
          const Center(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: CircularProgressIndicator(),
            ),
          ),
        TextButton(
          key: const Key('ai-manual'),
          onPressed: _leave,
          child: const Text('Volver a captura manual'),
        ),
        const SizedBox(height: 24),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: editor,
    builder: (context, _) => PopScope(
      canPop: allowExit || (!editor.hasWork && !editor.busy && !picking),
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(_leave());
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Foto y revisión de IA'),
          leading: BackButton(onPressed: _leave),
        ),
        body: SafeArea(child: _body()),
      ),
    ),
  );
}
