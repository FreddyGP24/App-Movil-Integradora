import 'dart:async';
import 'package:flutter/foundation.dart';
import 'api_client.dart';
import 'app_controller.dart';

const staffRoles = ['QUIMICO', 'RECEPCION'];
String staffRoleLabel(String role) => switch (role) {
  'QUIMICO' => 'Químico',
  'RECEPCION' => 'Recepción',
  _ => role,
};

class StaffMember {
  StaffMember(Map<String, dynamic> json)
    : id = json['id'] as String,
      name = json['nombre'] as String,
      email = json['correo'] as String,
      role = json['rol'] as String,
      active = json['activo'] as bool,
      accountActive = json['cuenta_activa'] as bool,
      manageable = json['gestionable'] as bool,
      version = json['version'] as String {
    if (id.isEmpty ||
        name.isEmpty ||
        !RegExp(r'^[a-f0-9]{64}$').hasMatch(version) ||
        (manageable && !staffRoles.contains(role))) {
      throw const FormatException();
    }
  }
  final String id, name, email, role, version;
  final bool active, accountActive, manageable;
}

class StaffInvitation {
  StaffInvitation(Map<String, dynamic> json)
    : name = json['nombre'] as String,
      email = json['correo'] as String,
      role = json['rol'] as String,
      state = json['estado'] as String {
    if (!staffRoles.contains(role) ||
        !{'pendiente', 'vencida'}.contains(state)) {
      throw const FormatException();
    }
  }
  final String name, email, role, state;
}

/// Bound to one owner, laboratory and navigation generation. Never retries a write.
class OwnerStaff extends ChangeNotifier {
  OwnerStaff(this.controller)
    : tenant = controller.activeTenantId,
      account = controller.user?.id,
      generation = controller.navigationVersion {
    controller.addListener(_contextChanged);
  }
  final AppController controller;
  final String? tenant, account;
  final int generation;
  List<StaffMember> members = const [];
  List<StaffInvitation> invitations = const [];
  bool busy = false;
  bool _disposed = false;
  bool _reloadAfterValidation = false;
  String? error, message;

  bool get valid =>
      !_disposed &&
      controller.ownerAdministration &&
      controller.authenticated &&
      !controller.checkingSession &&
      controller.user?.role == 'DUENO' &&
      controller.user?.id == account &&
      controller.activeTenantId == tenant &&
      controller.navigationVersion == generation;

  void _guard() {
    if (!valid) {
      throw ApiException(
        'La sesión o el laboratorio cambió.',
        code: 'CONTEXTO_CAMBIADO',
        statusCode: 409,
      );
    }
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  void _contextChanged() {
    if (!valid) {
      _reloadAfterValidation = controller.checkingSession;
      members = const [];
      invitations = const [];
      error = null;
      message = null;
      _notify();
    } else {
      _reloadIfNeeded();
    }
  }

  void _reloadIfNeeded() {
    if (_reloadAfterValidation && valid && !busy) {
      _reloadAfterValidation = false;
      unawaited(refresh());
    }
  }

  Future<void> _load() async {
    _guard();
    final response = await controller.apiClient.get('/dueno/personal');
    _guard();
    try {
      final data = response['data'] as Map;
      if (data['laboratorio'] is! Map ||
          data['laboratorio']['id'] != tenant ||
          !listEquals(
            (data['roles_permitidos'] as List).cast<String>(),
            staffRoles,
          )) {
        throw const FormatException();
      }
      final nextMembers = (data['miembros'] as List)
          .map((row) => StaffMember(Map<String, dynamic>.from(row as Map)))
          .toList();
      final nextInvitations = (data['invitaciones'] as List)
          .map((row) => StaffInvitation(Map<String, dynamic>.from(row as Map)))
          .toList();
      if (nextMembers.map((m) => m.id).toSet().length != nextMembers.length) {
        throw const FormatException();
      }
      members = List.unmodifiable(nextMembers);
      invitations = List.unmodifiable(nextInvitations);
    } catch (_) {
      throw ApiException(
        'El servidor no devolvió el personal de este laboratorio.',
        code: 'RESPUESTA_INVALIDA',
      );
    }
  }

  Future<bool> _run(Future<void> Function() action) async {
    if (busy || !valid) return false;
    busy = true;
    error = message = null;
    _notify();
    try {
      await action();
      _guard();
      return true;
    } catch (failure) {
      if (valid) {
        members = const [];
        invitations = const [];
        message = null;
        error = failure is ApiException
            ? [
                failure.message,
                ...failure.errors.values.expand((v) => v),
              ].join('\n')
            : 'No se pudo completar la operación. Actualiza antes de intentar de nuevo.';
      }
      return false;
    } finally {
      busy = false;
      _notify();
      _reloadIfNeeded();
    }
  }

  Future<bool> refresh() => _run(_load);
  Future<bool> invite(String name, String email, String role) => _run(() async {
    _guard();
    if (!staffRoles.contains(role)) throw const FormatException();
    final response = await controller.apiClient.post(
      '/dueno/personal/invitaciones',
      data: {'nombre': name.trim(), 'correo': email.trim(), 'rol': role},
    );
    _guard();
    message = response['data'] is Map && response['data']['enviada'] == false
        ? 'Ya existe una invitación pendiente para ese correo.'
        : 'Invitación enviada. El acceso requiere aceptación.';
    await _load();
  });

  Future<bool> update(StaffMember member, String role, bool active) =>
      _run(() async {
        _guard();
        if (!members.contains(member) ||
            !member.manageable ||
            !staffRoles.contains(role) ||
            (active && !member.accountActive)) {
          throw ApiException(
            'Actualiza el personal antes de cambiar este acceso.',
          );
        }
        await controller.apiClient.put(
          '/dueno/personal/miembros/${Uri.encodeComponent(member.id)}',
          data: {'rol': role, 'activo': active, 'version': member.version},
          idempotencyKey: member.version,
        );
        _guard();
        message = 'Acceso actualizado.';
        await _load();
      });

  @override
  void dispose() {
    _disposed = true;
    controller.removeListener(_contextChanged);
    members = const [];
    invitations = const [];
    super.dispose();
  }
}
