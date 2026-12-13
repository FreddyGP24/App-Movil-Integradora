import 'package:flutter/foundation.dart';

import '../models/order_consultation.dart';
import '../models/result_draft.dart';
import 'api_client.dart';
import 'app_controller.dart';

/// A draft lives only in this route's memory and stays bound to its original session.
class ResultDraftEditor extends ChangeNotifier {
  ResultDraftEditor(this.controller, this.target) {
    _account = controller.user?.id;
    _navigation = controller.navigationVersion;
    controller.addListener(_contextChanged);
  }
  final AppController controller;
  final OrderWorkTarget target;
  late final String? _account;
  late final int _navigation;
  bool _disposed = false, _invalidated = false;
  int _request = 0;
  int formEpoch = 0;
  ResultDraft? draft, latest;
  final values = <String, String?>{};
  final _baseline = <String, String?>{};
  Map<String, List<String>> errors = {};
  List<DraftValue> _submitted = [];
  DraftSaveAttempt? pending;
  bool busy = false, reviewing = false, identityConfirmed = false;
  bool warningsConfirmed = false, warningsNeeded = false;
  bool uncertain = false, conflict = false;
  String? error, savedMessage;

  bool get contextValid =>
      !_disposed &&
      !_invalidated &&
      controller.authenticated &&
      controller.user?.id == _account &&
      controller.activeTenantId == target.laboratoryId &&
      controller.navigationVersion == _navigation;
  bool get ready => contextValid && !controller.checkingSession;
  bool get canChange =>
      ready && draft?.canEdit == true && !busy && !uncertain && !conflict;
  List<DraftValue> get changes => draft == null
      ? []
      : [
          for (final field in draft!.fields)
            if (field.normalize(values[field.key]) !=
                field.normalize(_baseline[field.key]))
              DraftValue(
                field,
                values[field.key]?.trim().isEmpty == true
                    ? null
                    : values[field.key],
              ),
        ];
  bool get dirty => changes.isNotEmpty;
  bool get hasUnsaved => dirty || uncertain || pending != null;
  bool get canSave =>
      ready &&
      draft?.canEdit == true &&
      reviewing &&
      identityConfirmed &&
      !busy &&
      !conflict &&
      (dirty || pending != null) &&
      (!warningsNeeded || warningsConfirmed);

  void _emit() {
    if (!_disposed) notifyListeners();
  }

  void _contextChanged() {
    if (!contextValid) {
      _invalidated = true;
      _request++;
      draft = null;
      latest = null;
      pending = null;
      values.clear();
      _baseline.clear();
      errors = {};
      _submitted = [];
      reviewing = false;
      identityConfirmed = false;
      uncertain = false;
      warningsConfirmed = false;
      conflict = false;
      busy = false;
      savedMessage = null;
      error = 'El laboratorio o la sesión cambió. Vuelve a abrir la muestra.';
      formEpoch++;
    }
    // A temporary session check hides the editor but preserves unsaved values.
    _emit();
  }

  Future<void> load() async {
    if (!ready || busy || hasUnsaved) return;
    final request = ++_request;
    busy = true;
    error = null;
    _emit();
    try {
      final result = await controller.labApi.resultsDraft(target);
      if (!contextValid || request != _request) return;
      _accept(result);
    } catch (failure) {
      if (contextValid && request == _request) error = _message(failure);
    } finally {
      if (!_disposed && request == _request) {
        busy = false;
        _emit();
      }
    }
  }

  void _accept(ResultDraft result) {
    draft = result;
    savedMessage = null;
    latest = null;
    values.clear();
    _baseline.clear();
    for (final field in result.fields) {
      values[field.key] = result.values[field.key];
      _baseline[field.key] = result.values[field.key];
    }
    pending = null;
    errors = {};
    error = null;
    _submitted = [];
    uncertain = false;
    conflict = false;
    reviewing = false;
    identityConfirmed = false;
    warningsConfirmed = false;
    warningsNeeded = false;
    formEpoch++;
  }

  void change(DraftField field, String? value) {
    if (!canChange || reviewing) return;
    values[field.key] = value;
    errors = {};
    error = null;
    savedMessage = null;
    identityConfirmed = false;
    warningsConfirmed = false;
    warningsNeeded = false;
    _emit();
  }

  bool review() {
    if (!canChange || !dirty) return false;
    errors = {};
    error = null;
    savedMessage = null;
    for (final row in changes) {
      final value = row.field.normalize(row.value);
      if (value == null) {
        continue; // A partial draft may leave required fields pending.
      }
      if (value.runes.length > 255) {
        errors[row.field.key] = ['Usa como máximo 255 caracteres.'];
      } else if (row.field.type == 'numero' &&
          double.tryParse(value)?.isFinite != true) {
        errors[row.field.key] = [
          'Escribe un número válido; puedes usar punto o coma decimal.',
        ];
      } else if (row.field.type == 'seleccion' &&
          !row.field.options.contains(value)) {
        errors[row.field.key] = ['Selecciona una opción del estudio.'];
      }
    }
    reviewing = errors.isEmpty;
    identityConfirmed = false;
    warningsConfirmed = false;
    _emit();
    return reviewing;
  }

  void edit() {
    if (busy || uncertain || conflict || !ready) return;
    reviewing = false;
    identityConfirmed = false;
    warningsConfirmed = false;
    pending = null;
    _emit();
  }

  void confirmIdentity(bool value) {
    if (!busy && !uncertain && !conflict && ready) {
      identityConfirmed = value;
      _emit();
    }
  }

  void confirmWarnings(bool value) {
    if (!busy && !uncertain && !conflict && ready) {
      warningsConfirmed = value;
      _emit();
    }
  }

  Future<void> save() async {
    if (!canSave) return;
    pending ??= DraftSaveAttempt(
      draft: draft!,
      values: changes,
      confirmWarnings: warningsConfirmed,
    );
    final attempt = pending!;
    _submitted = attempt.values;
    final request = ++_request;
    busy = true;
    error = null;
    errors = {};
    _emit();
    try {
      final result = await controller.labApi.saveResultsDraft(attempt);
      if (!contextValid || request != _request) return;
      _accept(result);
      savedMessage = 'Borrador guardado. Revisión ${result.revision}.';
    } catch (failure) {
      if (!contextValid || request != _request) return;
      error = _message(failure);
      if (failure is ApiException &&
          {401, 403, 404}.contains(failure.statusCode)) {
        // A revoked permission must not leave clinical values visible.
        draft = null;
        latest = null;
        pending = null;
        values.clear();
        _baseline.clear();
        errors = {};
        _submitted = [];
        uncertain = false;
        reviewing = false;
        formEpoch++;
      } else if (failure is ApiException &&
          failure.statusCode == 409 &&
          failure.code != 'CONTEXTO_CAMBIADO') {
        conflict = true;
        pending = null;
        uncertain = false;
        identityConfirmed = false;
        error =
            'El borrador o la orden cambió. Compara con la versión del servidor antes de guardar.';
      } else if (failure is ApiException && failure.statusCode == 422) {
        errors = failure.errors;
        pending = null;
        uncertain = false;
        warningsNeeded = errors.containsKey('confirmar_advertencias');
        if (errors.containsKey('identidad_token')) {
          conflict = true;
          identityConfirmed = false;
          error =
              'La identidad cambió o la confirmación venció. Consulta el borrador y verifica de nuevo.';
        }
      } else {
        // The server may have committed before the connection failed. Freeze this exact body/key.
        uncertain = true;
        error =
            'No se pudo confirmar el guardado. Tus valores siguen aquí. Reintenta el mismo envío para comprobarlo sin duplicarlo.';
      }
    } finally {
      if (!_disposed && request == _request) {
        busy = false;
        _emit();
      }
    }
  }

  String? fieldError(DraftField field) {
    final index = _submitted.indexWhere((row) => row.field.key == field.key);
    final messages = <String>[
      ...?errors[field.key],
      ...?errors['resultados.${field.detailId}.${field.id}'],
      ...?errors['resultados.${field.detailId}'],
      if (index >= 0) ...[
        ...?errors['resultados.$index.resultado.valor'],
        ...?errors['resultados.$index'],
      ],
    ];
    return messages.isEmpty ? null : messages.toSet().join('\n');
  }

  Future<ResultDraft?> readLatest() async {
    if (!ready || busy) return null;
    final request = ++_request;
    busy = true;
    _emit();
    try {
      final result = await controller.labApi.resultsDraft(target);
      if (!contextValid || request != _request) return null;
      latest = result;
      return result;
    } catch (failure) {
      if (contextValid && request == _request) {
        error = _message(failure);
        if (failure is ApiException &&
            {401, 403, 404}.contains(failure.statusCode)) {
          draft = null;
          latest = null;
          pending = null;
          values.clear();
          _baseline.clear();
          errors = {};
          _submitted = [];
          reviewing = false;
          identityConfirmed = false;
          uncertain = false;
          conflict = false;
          savedMessage = null;
          formEpoch++;
        }
      }
      return null;
    } finally {
      if (!_disposed && request == _request) {
        busy = false;
        _emit();
      }
    }
  }

  bool useLatest({required bool keepChanges}) {
    final result = latest;
    if (!ready || busy || result == null) return false;
    final local = {for (final row in changes) row.field.key: row};
    final fields = {for (final field in result.fields) field.key: field};
    if (keepChanges &&
        (!result.canEdit ||
            local.entries.any(
              (entry) => fields[entry.key]?.type != entry.value.field.type,
            ))) {
      error =
          'La definición o el estado de la muestra cambió. Puedes usar el borrador del servidor o salir.';
      _emit();
      return false;
    }
    _accept(result);
    if (keepChanges) {
      for (final entry in local.entries) {
        values[entry.key] = entry.value.value;
      }
    }
    savedMessage = null;
    _emit();
    return true;
  }

  String _message(Object failure) => failure is ApiException
      ? failure.message
      : 'No se pudo consultar el borrador. Comprueba la conexión e intenta de nuevo.';

  @override
  void dispose() {
    _disposed = true;
    _request++;
    controller.removeListener(_contextChanged);
    values.clear();
    _baseline.clear();
    pending = null;
    draft = null;
    latest = null;
    _submitted = [];
    super.dispose();
  }
}
