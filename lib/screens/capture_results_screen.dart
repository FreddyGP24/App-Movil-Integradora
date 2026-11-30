import 'dart:async';

import 'package:flutter/material.dart';
import '../widgets/workspace.dart';

import '../models/order_consultation.dart';
import '../models/result_draft.dart';
import '../services/app_controller.dart';
import '../services/result_draft_editor.dart';
import 'ai_capture_screen.dart';

class CaptureResultsScreen extends StatefulWidget {
  const CaptureResultsScreen({
    super.key,
    required this.controller,
    required this.target,
  });
  final AppController controller;
  final OrderWorkTarget target;
  @override
  State<CaptureResultsScreen> createState() => _CaptureResultsScreenState();
}

class _CaptureResultsScreenState extends State<CaptureResultsScreen> {
  late final ResultDraftEditor editor;
  bool _allowExit = false, _asking = false;

  @override
  void initState() {
    super.initState();
    editor = ResultDraftEditor(widget.controller, widget.target);
    unawaited(editor.load());
  }

  @override
  void dispose() {
    editor.dispose();
    super.dispose();
  }

  Future<void> _leave() async {
    if (_asking || !mounted) return;
    if (editor.busy && editor.pending != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Espera a que termine el guardado.')),
      );
      return;
    }
    if (editor.hasUnsaved) {
      _asking = true;
      final leave = await showDialog<bool>(
        context: context,
        builder: (dialog) => AlertDialog(
          title: const Text('Hay cambios pendientes'),
          content: Text(
            editor.uncertain
                ? 'El envío podría haberse guardado. Si sales, se perderán los valores temporales y tendrás que consultar el borrador del servidor al volver.'
                : 'Si sales para cambiar de muestra, se perderán los valores que todavía no has guardado.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog, false),
              child: const Text('Seguir capturando'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialog, true),
              child: const Text('Salir'),
            ),
          ],
        ),
      );
      _asking = false;
      if (leave != true || !mounted) return;
    }
    if (!mounted) return;
    setState(() => _allowExit = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) Navigator.of(context).pop();
    });
  }

  Future<void> _compare() async {
    FocusScope.of(context).unfocus();
    final current = await editor.readLatest();
    if (!mounted || current == null || !editor.ready) return;
    final choice = await showDialog<bool>(
      context: context,
      builder: (dialog) => ListenableBuilder(
        listenable: editor,
        builder: (_, _) => !editor.ready
            ? AlertDialog(
                title: const Text('La sesión no está disponible'),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(dialog),
                    child: const Text('Cerrar'),
                  ),
                ],
              )
            : AlertDialog(
                title: Text('Borrador actual · revisión ${current.revision}'),
                content: SizedBox(
                  width: 450,
                  child: SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Compara antes de continuar. Conservar tus cambios requiere volver a revisar y confirmar la identidad.',
                        ),
                        Text(
                          '${current.patientName} · Orden ${current.orderFolio} · Muestra ${current.target.sampleCode}',
                        ),
                        if (current.reason != null) Text(current.reason!),
                        for (final field in current.fields)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            child: Text(
                              '${field.name}\nServidor: ${current.values[field.key] ?? 'Pendiente'}\nTu captura: ${editor.values[field.key] ?? 'Pendiente'}',
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(dialog),
                    child: const Text('Cancelar'),
                  ),
                  TextButton(
                    onPressed: () => Navigator.pop(dialog, false),
                    child: const Text('Usar borrador del servidor'),
                  ),
                  if (current.canEdit)
                    FilledButton(
                      onPressed: () => Navigator.pop(dialog, true),
                      child: const Text('Conservar mis cambios'),
                    ),
                ],
              ),
      ),
    );
    if (mounted && choice != null) editor.useLatest(keepChanges: choice);
  }

  Widget _identity(ResultDraft draft) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            draft.patientName,
            key: const Key('draft-patient'),
            style: Theme.of(context).textTheme.titleLarge,
          ),
          Text('Paciente ${draft.patientFolio}'),
          Text('Orden ${draft.orderFolio}'),
          Text(
            'Muestra ${draft.target.sampleCode}',
            key: const Key('draft-sample'),
          ),
          Text(
            'Recipiente: ${draft.container ?? 'Sin registrar'} · ${draft.sampleStatus}',
          ),
          Text('Borrador · revisión ${draft.revision}'),
          if (draft.savedAt != null)
            Text(
              'Guardado: ${draft.savedAt!.toLocal().toString().substring(0, 19)}',
            ),
        ],
      ),
    ),
  );

  Widget _field(DraftField field) {
    final enabled = editor.canChange && !editor.reviewing;
    final label =
        '${field.name}${field.unit == null ? '' : ' (${field.unit})'}';
    final decoration = InputDecoration(
      labelText: label,
      errorText: editor.fieldError(field),
      errorMaxLines: 4,
      helperText: field.required
          ? 'Requerido para liberar; puede quedar pendiente en el borrador.'
          : null,
      helperMaxLines: 3,
    );
    return Padding(
      key: ValueKey('draft-field-${field.key}'),
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (field.type == 'seleccion')
            DropdownButtonFormField<String>(
              key: ValueKey('draft-${editor.formEpoch}-${field.key}'),
              initialValue: editor.values[field.key],
              isExpanded: true,
              decoration: decoration,
              items: [
                const DropdownMenuItem<String>(
                  value: null,
                  child: Text('Pendiente'),
                ),
                for (final option in field.options)
                  DropdownMenuItem(value: option, child: Text(option)),
              ],
              onChanged: enabled
                  ? (value) => editor.change(field, value)
                  : null,
            )
          else
            TextFormField(
              key: ValueKey('draft-${editor.formEpoch}-${field.key}'),
              initialValue: editor.values[field.key],
              enabled: enabled,
              maxLength: 255,
              minLines: 1,
              maxLines: field.type == 'texto' ? 3 : 1,
              keyboardType: field.type == 'numero'
                  ? const TextInputType.numberWithOptions(
                      decimal: true,
                      signed: true,
                    )
                  : TextInputType.text,
              decoration: decoration,
              onChanged: (value) => editor.change(field, value),
            ),
          for (final reference in field.references)
            Text('Referencia: $reference'),
          if (editor.draft!.warnings[field.key] != null &&
              field.normalize(editor.values[field.key]) ==
                  field.normalize(editor.draft!.values[field.key]))
            Text(
              editor.draft!.warnings[field.key]!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
        ],
      ),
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
                : 'La sesión o el laboratorio cambió. Vuelve a abrir la muestra.',
          ),
        ),
      );
    }
    final draft = editor.draft;
    if (draft == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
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
        ),
      );
    }
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const WorkspaceHeading(
          title: 'Captura de resultados',
          subtitle:
              'Completa los valores y revísalos antes de guardar el borrador.',
          icon: Icons.edit_note_outlined,
          eyebrow: 'ÁREA DE CAPTURA',
        ),
        _identity(draft),
        if (draft.reason != null)
          Padding(padding: const EdgeInsets.all(8), child: Text(draft.reason!)),
        const Text(
          'Puedes guardar avances parciales. El borrador se comparte con la web y no libera el informe.',
        ),
        if (draft.canEdit) ...[
          OutlinedButton.icon(
            key: const Key('draft-ai'),
            onPressed:
                editor.canChange && !editor.hasUnsaved && !editor.reviewing
                ? () async {
                    await Navigator.of(context).push<void>(
                      MaterialPageRoute(
                        builder: (_) => AiCaptureScreen(
                          controller: widget.controller,
                          target: widget.target,
                        ),
                      ),
                    );
                    if (mounted) await editor.load();
                  }
                : null,
            icon: const Icon(Icons.add_a_photo_outlined),
            label: const Text('Capturar desde foto con IA'),
          ),
          if (editor.hasUnsaved)
            const Text(
              'Guarda o resuelve tu captura manual antes de abrir la foto con IA.',
            ),
        ],
        for (final study in draft.studies)
          Card(
            key: ValueKey('draft-study-${study.id}'),
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SectionHeading(
                    study.name,
                    subtitle: 'Valores e intervalos de referencia del estudio.',
                  ),
                  for (final field in study.fields) _field(field),
                ],
              ),
            ),
          ),
        if (editor.error != null)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Text(
              editor.error!,
              key: const Key('draft-error'),
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        for (final entry in editor.errors.entries)
          if (!entry.key.startsWith('resultados.') && !entry.key.contains(':'))
            Text(entry.value.join('\n')),
        if (editor.savedMessage != null)
          Text(editor.savedMessage!, key: const Key('draft-saved')),
        if (editor.reviewing) ...[
          const Divider(),
          Text(
            'Revisar antes de guardar',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          _identity(draft),
          for (final row in editor.changes)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(row.field.name),
              subtitle: Text(
                '${row.field.normalize(row.value) ?? 'Pendiente'}${row.field.unit == null ? '' : ' ${row.field.unit}'}',
              ),
            ),
          CheckboxListTile(
            key: const Key('draft-confirm'),
            contentPadding: EdgeInsets.zero,
            title: const Text('Confirmo paciente, orden, muestra y valores.'),
            value: editor.identityConfirmed,
            onChanged: editor.busy || editor.uncertain || editor.conflict
                ? null
                : (value) => editor.confirmIdentity(value == true),
          ),
          if (editor.warningsNeeded)
            CheckboxListTile(
              key: const Key('draft-warnings'),
              contentPadding: EdgeInsets.zero,
              title: const Text(
                'Revisé y confirmo los valores fuera del intervalo esperado.',
              ),
              value: editor.warningsConfirmed,
              onChanged: editor.busy || editor.uncertain || editor.conflict
                  ? null
                  : (value) => editor.confirmWarnings(value == true),
            ),
          FilledButton.icon(
            key: const Key('draft-save'),
            onPressed: editor.canSave ? editor.save : null,
            icon: const Icon(Icons.save_outlined),
            label: Text(
              editor.uncertain ? 'Reintentar guardado' : 'Guardar borrador',
            ),
          ),
          if (!editor.uncertain && !editor.conflict)
            TextButton(
              onPressed: editor.busy ? null : editor.edit,
              child: const Text('Modificar valores'),
            ),
        ] else if (draft.canEdit)
          FilledButton.icon(
            key: const Key('draft-review'),
            onPressed: editor.canChange && editor.dirty
                ? () {
                    FocusScope.of(context).unfocus();
                    editor.review();
                  }
                : null,
            icon: const Icon(Icons.fact_check_outlined),
            label: const Text('Revisar captura'),
          ),
        if (editor.conflict || editor.uncertain)
          OutlinedButton(
            key: const Key('draft-compare'),
            onPressed: editor.busy ? null : _compare,
            child: const Text('Comparar con borrador actual'),
          ),
        if (editor.busy)
          const Padding(
            padding: EdgeInsets.all(16),
            child: Center(child: CircularProgressIndicator()),
          ),
        TextButton(
          onPressed: _leave,
          child: const Text('Volver para cambiar de muestra'),
        ),
        const SizedBox(height: 24),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: editor,
    builder: (context, _) => PopScope(
      canPop:
          _allowExit ||
          (!editor.hasUnsaved && !(editor.busy && editor.pending != null)),
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) unawaited(_leave());
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Capturar resultados'),
          leading: BackButton(onPressed: _leave),
        ),
        body: SafeArea(child: _body()),
      ),
    ),
  );
}
