import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/ai_capture.dart';
import '../models/order_consultation.dart';
import '../models/result_draft.dart';
import 'ai_capture_api.dart';
import 'ai_photo.dart';
import 'api_client.dart';
import 'app_controller.dart';

class AiCaptureEditor extends ChangeNotifier {
  AiCaptureEditor(
    this.controller,
    this.target, {
    this.pollInterval = const Duration(seconds: 3),
  }) : api = AiCaptureApi(controller.apiClient),
       _account = controller.user?.id,
       _navigation = controller.navigationVersion {
    controller.addListener(_contextChanged);
  }
  final AppController controller;
  final OrderWorkTarget target;
  final AiCaptureApi api;
  final Duration pollInterval;
  final String? _account;
  final int _navigation;
  bool _disposed = false, _invalid = false, _foreground = true;
  int _request = 0, _polls = 0, formEpoch = 0;
  Timer? _timer;
  ResultDraft? draft;
  AiExecution? execution;
  AiPhoto? photo;
  Uint8List? serverImage;
  String? detailId, error, message;
  bool busy = false, conflict = false;
  bool identityConfirmed = false, fictitiousConfirmed = false;
  bool warningsNeeded = false, warningsConfirmed = false;
  String? _uploadKey;
  String? _sendRetryMessage;
  String? _highlightedRowId;
  AiReviewAttempt? pending;
  // Keep the draft in study units even while the input shows the photo.
  final values = <String, String?>{};
  final _manualCorrections = <String>{};
  final decisions = <String, String>{};
  Map<String, List<String>> errors = {};

  bool get contextValid =>
      !_disposed &&
      !_invalid &&
      controller.authenticated &&
      controller.user?.id == _account &&
      controller.activeTenantId == target.laboratoryId &&
      controller.navigationVersion == _navigation;
  bool get ready => contextValid && !controller.checkingSession;
  bool get canPrepare =>
      ready &&
      draft?.canEdit == true &&
      detailId != null &&
      !busy &&
      _uploadKey == null &&
      execution == null;
  bool get canSend =>
      canPrepare &&
      photo != null &&
      detailId != null &&
      identityConfirmed &&
      fictitiousConfirmed;
  bool get canRetrySend =>
      !conflict &&
      (_sendRetryMessage != null ||
          (execution?.state == 'recibida' &&
              photo != null &&
              identityConfirmed));
  bool get canDecide =>
      ready &&
      !busy &&
      !conflict &&
      pending == null &&
      execution?.state == 'completado' &&
      serverImage != null;
  bool get canConfirm =>
      ready &&
      !busy &&
      !conflict &&
      identityConfirmed &&
      execution?.state == 'completado' &&
      serverImage != null &&
      (pending != null || decisions.isNotEmpty) &&
      (!warningsNeeded || warningsConfirmed);
  bool get hasWork => photo != null || execution != null || pending != null;
  bool get uncertain => pending != null;

  void _emit() {
    if (!_disposed) notifyListeners();
  }

  void _clear() {
    _timer?.cancel();
    _request++;
    draft = null;
    execution = null;
    photo = null;
    serverImage = null;
    pending = null;
    _uploadKey = null;
    _highlightedRowId = null;
    detailId = null;
    values.clear();
    _manualCorrections.clear();
    decisions.clear();
    errors = {};
    identityConfirmed = false;
    fictitiousConfirmed = false;
    warningsConfirmed = false;
    warningsNeeded = false;
    _sendRetryMessage = null;
    conflict = false;
    busy = false;
    message = null;
    formEpoch++;
  }

  void _contextChanged() {
    if (!contextValid) {
      _invalid = true;
      _clear();
      error = 'El laboratorio o la sesión cambió. Vuelve a abrir la muestra.';
    } else if (!ready) {
      _timer?.cancel();
    } else {
      _schedule();
    }
    _emit();
  }

  void foreground(bool value) {
    _foreground = value;
    if (!value) {
      _timer?.cancel();
    } else {
      _schedule();
    }
  }

  Future<void> load() async {
    if (!ready || busy || hasWork) return;
    final request = ++_request;
    busy = true;
    error = null;
    _emit();
    try {
      final result = await controller.labApi.resultsDraft(target);
      if (!contextValid || request != _request) return;
      draft = result;
      detailId = result.aiStudies.firstOrNull?.id;
    } catch (failure) {
      if (contextValid && request == _request) _failure(failure);
    } finally {
      if (request == _request && !_disposed) {
        busy = false;
        _emit();
      }
    }
  }

  void selectStudy(String id) {
    if (!canPrepare || !draft!.aiStudies.any((s) => s.id == id)) return;
    detailId = id;
    identityConfirmed = false;
    _emit();
  }

  void setPhoto(AiPhoto? value) {
    // The camera result can arrive while resume validation covers the route.
    // Keep it in this context's memory; revoked sessions clear it immediately.
    if (!contextValid ||
        draft?.canEdit != true ||
        busy ||
        _uploadKey != null ||
        execution != null) {
      return;
    }
    photo = value;
    identityConfirmed = false;
    fictitiousConfirmed = false;
    error = null;
    _emit();
  }

  void confirmIdentity(bool value) {
    if (!ready || busy || pending != null || conflict) return;
    identityConfirmed = value;
    _emit();
  }

  void confirmFictitious(bool value) {
    if (!canPrepare) return;
    fictitiousConfirmed = value;
    _emit();
  }

  void confirmWarnings(bool value) {
    if (!canDecide) return;
    warningsConfirmed = value;
    _emit();
  }

  void _acceptExecution(AiExecution result) {
    if (execution?.revision != result.revision ||
        execution?.state != result.state ||
        !mapEquals(
          execution?.summary?.conversions,
          result.summary?.conversions,
        )) {
      decisions.clear();
      identityConfirmed = false;
      formEpoch++;
      _loadReviewValues(result);
    }
    execution = result;
  }

  void _loadReviewValues(AiExecution result) {
    values.clear();
    _manualCorrections.clear();
    _highlightedRowId = null;
    for (final row in result.proposals) {
      values[row.id] =
          result.summary?.visibleValues[row.field.id] ??
          row.value ??
          (row.decision == 'pendiente'
              ? result.summary?.fieldSuggestions[row.field.id]?.reviewValue
              : null) ??
          result.unitlessLiteral(row);
    }
    final row = result.proposals
        .where((row) => _canFillHighlighted(result, row))
        .firstOrNull;
    if (result.summary?.highlighted?.parameterIds.length == 1 && row != null) {
      _fillHighlighted(result, row);
    }
  }

  bool _canFillHighlighted(AiExecution result, AiProposal row) =>
      (result.revision == 0 ||
          result.summary?.highlighted?.parameterIds.length == 1) &&
      result.summary?.highlighted?.parameterIds.contains(row.field.id) ==
          true &&
      row.decision == 'pendiente' &&
      row.value == null &&
      result.summary?.fieldSuggestions.containsKey(row.field.id) != true;

  bool usesHighlighted(AiProposal row) => _highlightedRowId == row.id;

  bool _canEditRow(AiProposal row) =>
      canDecide &&
      row.decision == 'pendiente' &&
      execution!.proposals.contains(row);

  bool correctingConversion(AiProposal row) =>
      _manualCorrections.contains(row.id);

  void toggleConversionCorrection(AiProposal row) {
    if (!_canEditRow(row)) return;
    final conversion = execution!.summary?.conversions[row.field.id];
    if (conversion == null) return;
    if (_manualCorrections.remove(row.id)) {
      values[row.id] = conversion.studyValue;
      if (_canFillHighlighted(execution!, row)) _highlightedRowId = row.id;
    } else {
      _manualCorrections.add(row.id);
    }
    _valueChanged(row);
  }

  bool canUseHighlighted(AiProposal row) =>
      canDecide &&
      !correctingConversion(row) &&
      _highlightedRowId == null &&
      row.field.normalize(values[row.id]) == null &&
      _canFillHighlighted(execution!, row);

  void _fillHighlighted(AiExecution result, AiProposal row) {
    values[row.id] = result.summary!.highlighted!.reviewValue;
    _highlightedRowId = row.id;
  }

  void useHighlighted(AiProposal row) {
    if (!canUseHighlighted(row) || !execution!.proposals.contains(row)) return;
    _fillHighlighted(execution!, row);
    formEpoch++;
    _valueChanged(row);
  }

  Future<void> send() async {
    if (!canSend && !(ready && !busy && canRetrySend)) return;
    final base = draft!, image = photo!, detail = detailId!;
    _uploadKey ??= aiRequestId();
    final request = ++_request;
    busy = true;
    error = null;
    errors = {};
    _sendRetryMessage = null;
    _timer?.cancel();
    _emit();
    try {
      var result = execution;
      if (result == null) {
        result = await api.upload(base, detail, image, _uploadKey!);
        if (!contextValid || request != _request) return;
        _acceptExecution(result);
      }
      if (result.state == 'recibida') {
        result = await api.process(base, result, image);
        if (!contextValid || request != _request) return;
      }
      _acceptExecution(result);
      identityConfirmed = false;
    } catch (failure) {
      if (contextValid && request == _request) {
        if (failure is ApiException && failure.statusCode == 429) {
          _sendRetryMessage = failure.code == 'LIMITE_DIARIO_IA'
              ? 'El laboratorio alcanzó el límite diario de lecturas con IA. Puedes reintentar esta foto cuando se renueve el cupo o volver a captura manual.'
              : 'Se alcanzó un límite de envíos de IA. Espera antes de reintentar esta foto o vuelve a captura manual.';
          error = _sendRetryMessage;
        } else if (failure is ApiException &&
            failure.statusCode != null &&
            failure.statusCode! >= 400 &&
            failure.statusCode! < 500) {
          _failure(failure);
          errors = failure.errors;
          if (execution == null &&
              (failure.statusCode == 413 || errors.containsKey('imagen'))) {
            _uploadKey = null;
            photo = null;
            identityConfirmed = false;
            fictitiousConfirmed = false;
            if (failure.statusCode == 413) {
              error =
                  'La imagen supera el tamaño que acepta el servidor. Elige otra foto o recorta la captura.';
            }
          } else if (failure.statusCode == 409 || failure.statusCode == 422) {
            conflict = true;
          }
        } else {
          _sendRetryMessage =
              'No se pudo confirmar el envío. Reintenta la misma solicitud; no se iniciará otra extracción.';
          error = _sendRetryMessage;
        }
      }
    } finally {
      if (request == _request && !_disposed) {
        busy = false;
        _emit();
        _schedule();
      }
    }
  }

  void _schedule() {
    _timer?.cancel();
    if (!_foreground ||
        !ready ||
        busy ||
        conflict ||
        !(execution?.processing == true ||
            (execution?.state == 'completado' && serverImage == null)) ||
        _polls >= 40) {
      return;
    }
    _timer = Timer(pollInterval, () {
      _polls++;
      unawaited(refresh());
    });
  }

  Future<void> refresh({bool userRequested = false}) async {
    if (!ready || busy || execution == null || pending != null || conflict) {
      return;
    }
    if (userRequested) _polls = 0;
    final request = ++_request;
    busy = true;
    error = null;
    _timer?.cancel();
    _emit();
    try {
      final result = await api.status(draft!, execution!);
      if (!contextValid || request != _request) return;
      _acceptExecution(result);
      if (result.state == 'recibida') {
        error = _sendRetryMessage;
      } else {
        _sendRetryMessage = null;
      }
      if (result.errorCode == 'CONTEXTO_CAMBIADO') {
        serverImage = null;
        photo = null;
        decisions.clear();
        values.clear();
        _manualCorrections.clear();
        _highlightedRowId = null;
        conflict = true;
      } else if (result.state == 'completado' && serverImage == null) {
        final bytes = await api.image(result);
        final image = await AiPhoto.decode(bytes);
        if (!contextValid || request != _request) return;
        serverImage = image.bytes;
      }
    } catch (failure) {
      if (contextValid && request == _request) _failure(failure);
      // A lost connection stops automatic polling; an explicit query resumes it.
      _polls = 40;
    } finally {
      if (request == _request && !_disposed) {
        busy = false;
        _emit();
        _schedule();
      }
    }
  }

  void change(AiProposal row, String? value) {
    if (!_canEditRow(row) ||
        (execution!.summary?.conversions.containsKey(row.field.id) == true &&
            !correctingConversion(row))) {
      return;
    }
    if (usesHighlighted(row) &&
        row.field.normalize(value) !=
            execution!.summary!.highlighted!.reviewValue) {
      _highlightedRowId = null;
    }
    values[row.id] = value;
    _valueChanged(row);
  }

  void _valueChanged(AiProposal row) {
    decisions.remove(row.id);
    identityConfirmed = false;
    warningsConfirmed = false;
    errors = {};
    message = null;
    _emit();
  }

  void decide(AiProposal row, String? decision) {
    if (!_canEditRow(row)) return;
    if (decision == null) {
      decisions.remove(row.id);
    } else if ({'aceptada', 'rechazada'}.contains(decision)) {
      decisions[row.id] = decision;
    }
    identityConfirmed = false;
    warningsConfirmed = false;
    error = null;
    message = null;
    _emit();
  }

  String? valueError(AiProposal row) {
    final value = row.field.normalize(values[row.id]);
    if (value == null) return 'Escribe un valor antes de aceptarlo.';
    if (value.length > 255) return 'Usa como máximo 255 caracteres.';
    if (row.field.type == 'numero' &&
        double.tryParse(value)?.isFinite != true) {
      return 'Escribe un número válido.';
    }
    if (row.field.type == 'seleccion' && !row.field.options.contains(value)) {
      return 'Selecciona una opción del estudio.';
    }
    return null;
  }

  Future<void> confirm() async {
    if (!canConfirm) return;
    if (pending == null) {
      if (execution!.proposals.any(
        (p) => decisions[p.id] == 'aceptada' && valueError(p) != null,
      )) {
        error = 'Corrige los valores aceptados antes de guardar.';
        _emit();
        return;
      }
      pending = AiReviewAttempt(
        draft: draft!,
        execution: execution!,
        decisions: [
          for (final row in execution!.proposals)
            if (decisions[row.id] != null)
              AiDecision(
                row,
                decisions[row.id]!,
                row.field.normalize(values[row.id]),
              ),
        ],
        confirmWarnings: warningsConfirmed,
      );
    }
    final request = ++_request;
    busy = true;
    error = null;
    errors = {};
    _emit();
    try {
      final (result, savedDraft) = await api.confirm(pending!);
      if (!contextValid || request != _request) return;
      _acceptExecution(result);
      draft = savedDraft;
      pending = null;
      decisions.clear();
      identityConfirmed = false;
      warningsConfirmed = false;
      warningsNeeded = false;
      message =
          'Revisión guardada. Borrador compartido con la web; el informe sigue sin liberar.';
    } catch (failure) {
      if (!contextValid || request != _request) return;
      if (failure is ApiException &&
          failure.statusCode != null &&
          failure.statusCode! >= 400 &&
          failure.statusCode! < 500) {
        pending = null;
        _failure(failure);
        if (failure.statusCode == 409 ||
            failure.errors.containsKey('identidad_token')) {
          conflict = true;
          identityConfirmed = false;
          error =
              'La identidad o el borrador cambió. Compara con el servidor y revisa de nuevo.';
        } else if (failure.statusCode == 422) {
          errors = failure.errors;
          warningsNeeded = errors.containsKey('confirmar_advertencias');
          warningsConfirmed = false;
        }
      } else {
        error =
            'No se pudo confirmar el guardado. Reintenta la misma confirmación sin duplicar valores.';
      }
    } finally {
      if (request == _request && !_disposed) {
        busy = false;
        _emit();
      }
    }
  }

  Future<(ResultDraft, AiExecution)?> compare() async {
    if (!ready || busy || execution == null) return null;
    final request = ++_request;
    busy = true;
    error = null;
    _emit();
    try {
      final current = await controller.labApi.resultsDraft(target);
      final result = await api.status(current, execution!);
      if (!contextValid || request != _request) return null;
      return (current, result);
    } catch (failure) {
      if (contextValid && request == _request) _failure(failure);
      return null;
    } finally {
      if (request == _request && !_disposed) {
        busy = false;
        _emit();
      }
    }
  }

  void useCurrent(ResultDraft current, AiExecution result) {
    if (!ready ||
        busy ||
        current.target != target ||
        result.id != execution?.id) {
      return;
    }
    draft = current;
    pending = null;
    conflict = false;
    decisions.clear();
    _loadReviewValues(result);
    execution = result;
    identityConfirmed = false;
    warningsConfirmed = false;
    warningsNeeded = false;
    errors = {};
    error = null;
    message = null;
    _sendRetryMessage = null;
    formEpoch++;
    if (result.errorCode == 'CONTEXTO_CAMBIADO' || !current.canEdit) {
      serverImage = null;
      photo = null;
      conflict = true;
      error =
          'La muestra o la orden ya no permite esta revisión. Vuelve a la captura manual.';
    } else if (result.state == 'recibida' && photo != null) {
      identityConfirmed = true;
    }
    _emit();
    _schedule();
  }

  void _failure(Object failure) {
    if (failure is ApiException &&
        {401, 403, 404}.contains(failure.statusCode)) {
      _clear();
      _invalid = true;
    }
    error = failure is ApiException
        ? failure.message
        : 'No se pudo consultar. Comprueba la conexión e intenta de nuevo.';
    _emit();
  }

  @override
  void dispose() {
    _disposed = true;
    _clear();
    controller.removeListener(_contextChanged);
    super.dispose();
  }
}
