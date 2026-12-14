import 'dart:async';

import 'package:flutter/material.dart';
import 'package:speech_to_text/speech_recognition_error.dart';
import 'package:speech_to_text/speech_to_text.dart';

import '../models/order_consultation.dart';
import '../models/result_draft.dart';
import '../services/app_controller.dart';
import '../services/result_draft_editor.dart';
import '../widgets/workspace.dart';
import 'ai_capture_screen.dart';
import 'release_results_screen.dart';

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

class _CaptureResultsScreenState extends State<CaptureResultsScreen>
    with WidgetsBindingObserver {
  late final ResultDraftEditor editor;
  final _speech = SpeechToText();
  final _textInputs = <String, GlobalKey<FormFieldState<String>>>{};
  int _textEpoch = 0;
  String? _dictatingField;
  int _dictation = 0;
  bool _speechPending = false;
  Timer? _speechStopTimeout;
  bool _allowExit = false, _asking = false;

  @override
  void initState() {
    super.initState();
    editor = ResultDraftEditor(widget.controller, widget.target);
    editor.addListener(_draftChanged);
    WidgetsBinding.instance.addObserver(this);
    unawaited(editor.load());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _cancelDictation(disposing: true);
    editor.removeListener(_draftChanged);
    editor.dispose();
    super.dispose();
  }

  void _draftChanged() {
    if (_textEpoch == editor.formEpoch) return;
    _textEpoch = editor.formEpoch;
    _textInputs.clear();
    _cancelDictation();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) _cancelDictation();
  }

  void _finishDictation({bool disposing = false}) {
    _speechStopTimeout?.cancel();
    _dictation++;
    if (_speech.statusListener == _speechStatus) _speech.statusListener = null;
    if (_speech.errorListener == _speechError) _speech.errorListener = null;
    _dictatingField = null;
    _speechPending = false;
    if (!disposing) setState(() {});
  }

  void _cancelDictation({bool disposing = false}) {
    if (_dictatingField == null) return;
    _finishDictation(disposing: disposing);
    unawaited(_speech.cancel().catchError((Object _) {}));
  }

  void _speechStatus(String status) {
    if (status == SpeechToText.doneStatus && _dictatingField != null) {
      _finishDictation();
    }
  }

  void _speechError(SpeechRecognitionError error) {
    _cancelDictation();
    if (error.errorMsg != 'error_no_match' &&
        error.errorMsg != 'error_speech_timeout') {
      _showDictationUnavailable();
    }
  }

  void _showDictationUnavailable() {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'El dictado en el dispositivo no está disponible. Revisa el permiso de micrófono y el reconocimiento en español, o escribe el resultado.',
        ),
      ),
    );
  }

  Future<void> _toggleDictation(DraftField field) async {
    if (_speechPending || !editor.canChange || editor.reviewing) return;
    if (_dictatingField == field.key) {
      setState(() => _speechPending = true);
      _speechStopTimeout?.cancel();
      _speechStopTimeout = Timer(const Duration(seconds: 3), _cancelDictation);
      try {
        await _speech.stop();
      } catch (_) {
        if (mounted && _dictatingField == field.key) _cancelDictation();
      }
      return;
    }
    if (_dictatingField != null) return;
    FocusScope.of(context).unfocus();
    final request = ++_dictation;
    final prefix = editor.values[field.key]?.trimRight() ?? '';
    setState(() {
      _dictatingField = field.key;
      _speechPending = true;
    });
    try {
      final available = await _speech.initialize();
      if (!mounted || request != _dictation) return;
      if (!available) {
        _finishDictation();
        _showDictationUnavailable();
        return;
      }
      if (!editor.contextValid) {
        _cancelDictation();
        return;
      }
      _speech.statusListener = _speechStatus;
      _speech.errorListener = _speechError;
      await _speech.listen(
        listenOptions: SpeechListenOptions(
          localeId: 'es_MX',
          listenMode: ListenMode.dictation,
          onDevice: true,
        ),
        onResult: (result) {
          if (request != _dictation ||
              !mounted ||
              !editor.canChange ||
              editor.reviewing ||
              result.recognizedWords.trim().isEmpty) {
            return;
          }
          final spoken = result.recognizedWords.trim();
          final combined = prefix.isEmpty ? spoken : '$prefix $spoken';
          final text = String.fromCharCodes(combined.runes.take(255));
          _textInputs[field.key]?.currentState?.didChange(text);
          editor.change(field, text);
        },
      );
      if (mounted && request == _dictation && !_speech.isListening) {
        _speechStopTimeout = Timer(const Duration(seconds: 3), () {
          if (request == _dictation && !_speech.isListening) {
            _cancelDictation();
            _showDictationUnavailable();
          }
        });
      }
    } catch (_) {
      if (mounted && request == _dictation) {
        _cancelDictation();
        _showDictationUnavailable();
      }
    } finally {
      if (mounted && request == _dictation) {
        setState(() => _speechPending = false);
      }
    }
  }

  Future<void> _leave() async {
    if (_asking || !mounted) return;
    _cancelDictation();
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
    final isText = field.type == 'texto';
    final dictating = _dictatingField == field.key;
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
      suffixIcon: isText && editor.draft!.canEdit
          ? IconButton(
              tooltip: dictating ? 'Detener dictado' : 'Dictar ${field.name}',
              onPressed:
                  enabled &&
                      !_speechPending &&
                      (_dictatingField == null || dictating)
                  ? () => _toggleDictation(field)
                  : null,
              icon: Icon(
                dictating ? Icons.stop_circle_outlined : Icons.mic_none,
              ),
            )
          : null,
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
              key: isText
                  ? _textInputs.putIfAbsent(
                      field.key,
                      GlobalKey<FormFieldState<String>>.new,
                    )
                  : ValueKey('draft-${editor.formEpoch}-${field.key}'),
              initialValue: editor.values[field.key],
              enabled: enabled,
              maxLength: 255,
              minLines: 1,
              maxLines: isText ? 3 : 1,
              keyboardType: field.type == 'numero'
                  ? const TextInputType.numberWithOptions(
                      decimal: true,
                      signed: true,
                    )
                  : TextInputType.text,
              decoration: decoration,
              onChanged: (value) {
                if (dictating) _cancelDictation();
                editor.change(field, value);
              },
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

  Future<void> _reviewRelease() async {
    FocusScope.of(context).unfocus();
    final version = await Navigator.of(context).push<int>(
      MaterialPageRoute(
        builder: (_) => ReleaseResultsScreen(
          controller: widget.controller,
          orderId: widget.target.orderId,
          patientId: widget.target.patientId,
        ),
      ),
    );
    if (!mounted || !editor.contextValid) return;
    if (version == null) {
      await editor.load();
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Versión $version liberada. Recepción puede consultar el reporte.',
        ),
      ),
    );
    Navigator.of(context).pop();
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
        ),
        _identity(draft),
        if (draft.reason != null)
          Padding(padding: const EdgeInsets.all(8), child: Text(draft.reason!)),
        const Text(
          'Puedes guardar avances parciales. El borrador se comparte con la web y no libera el informe.',
        ),
        if (draft.canEdit && draft.aiStudies.isNotEmpty) ...[
          OutlinedButton.icon(
            key: const Key('draft-ai'),
            onPressed:
                editor.canChange &&
                    !editor.hasUnsaved &&
                    !editor.reviewing &&
                    _dictatingField == null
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
            label: const Text('Capturar valores numéricos desde foto con IA'),
          ),
          if (editor.hasUnsaved)
            const Text(
              'Guarda o resuelve tu captura manual antes de abrir la foto con IA.',
            ),
        ],
        if (draft.canEdit &&
            draft.aiStudies.isEmpty &&
            draft.fields.any((field) => field.type == 'numero'))
          const Text(
            'Para capturar desde una foto con IA, abre el recipiente principal del estudio.',
          ),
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
        ] else if (draft.canEdit) ...[
          if (editor.canChange && !editor.dirty && editor.savedMessage == null)
            Text(
              draft.revision == 0
                  ? 'Agrega un resultado para revisar la captura.'
                  : 'El borrador está al día. Edita un resultado para revisar los cambios.',
            ),
          FilledButton.icon(
            key: const Key('draft-review'),
            onPressed: editor.canChange && editor.dirty
                ? () {
                    _cancelDictation();
                    FocusScope.of(context).unfocus();
                    editor.review();
                  }
                : null,
            icon: const Icon(Icons.fact_check_outlined),
            label: const Text('Revisar captura'),
          ),
        ],
        if (draft.canEdit &&
            draft.revision > 0 &&
            widget.controller.user?.role == 'QUIMICO')
          OutlinedButton.icon(
            key: const Key('draft-release'),
            onPressed:
                editor.canChange &&
                    !editor.hasUnsaved &&
                    !editor.reviewing &&
                    _dictatingField == null
                ? _reviewRelease
                : null,
            icon: const Icon(Icons.draw_outlined),
            label: const Text('Revisar y firmar'),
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
