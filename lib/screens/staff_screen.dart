import 'dart:async';
import 'package:flutter/material.dart';
import '../widgets/workspace.dart';
import '../services/app_controller.dart';
import '../services/owner_staff.dart';

class StaffScreen extends StatefulWidget {
  const StaffScreen({super.key, required this.controller});
  final AppController controller;
  @override
  State<StaffScreen> createState() => _StaffScreenState();
}

class _StaffScreenState extends State<StaffScreen> {
  late final _staff = OwnerStaff(widget.controller);
  @override
  void initState() {
    super.initState();
    unawaited(_staff.refresh());
  }

  @override
  void dispose() {
    _staff.dispose();
    super.dispose();
  }

  Future<void> _edit([StaffMember? member]) async {
    final name = TextEditingController();
    final email = TextEditingController();
    final form = GlobalKey<FormState>();
    var role = member?.role ?? staffRoles.first;
    var active = member?.active ?? true;
    var saving = false;
    final route = DialogRoute<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, updateDialog) => AlertDialog(
          title: Text(member == null ? 'Invitar personal' : 'Cambiar acceso'),
          content: SingleChildScrollView(
            child: Form(
              key: form,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Laboratorio: ${widget.controller.user?.laboratory ?? ''}',
                  ),
                  const SizedBox(height: 16),
                  if (member == null) ...[
                    TextFormField(
                      controller: name,
                      enabled: !saving,
                      maxLength: 150,
                      decoration: const InputDecoration(labelText: 'Nombre'),
                      validator: (v) => v == null || v.trim().isEmpty
                          ? 'Escribe el nombre.'
                          : null,
                    ),
                    TextFormField(
                      controller: email,
                      enabled: !saving,
                      maxLength: 254,
                      keyboardType: TextInputType.emailAddress,
                      autocorrect: false,
                      decoration: const InputDecoration(
                        labelText: 'Correo de invitación',
                      ),
                      validator: (v) =>
                          v == null ||
                              !RegExp(r'^\S+@\S+\.\S+$').hasMatch(v.trim())
                          ? 'Escribe un correo válido.'
                          : null,
                    ),
                  ] else ...[
                    Text(member.name),
                    Text(member.email),
                    const SizedBox(height: 16),
                  ],
                  DropdownButtonFormField<String>(
                    initialValue: role,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Rol'),
                    items: [
                      for (final r in staffRoles)
                        DropdownMenuItem(
                          value: r,
                          child: Text(staffRoleLabel(r)),
                        ),
                    ],
                    onChanged: saving
                        ? null
                        : (r) => updateDialog(() => role = r!),
                  ),
                  if (member != null) ...[
                    SwitchListTile(
                      title: const Text('Acceso al laboratorio activo'),
                      value: active,
                      onChanged: saving || (!member.accountActive && !active)
                          ? null
                          : (v) => updateDialog(() => active = v),
                    ),
                    if (!member.accountActive)
                      const Text(
                        'La cuenta global está inactiva. Solicita su revisión al administrador.',
                      ),
                  ],
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: saving ? null : () => Navigator.of(context).pop(),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: saving
                  ? null
                  : () async {
                      if (!_staff.valid || !form.currentState!.validate()) {
                        return;
                      }
                      updateDialog(() => saving = true);
                      if (member == null) {
                        await _staff.invite(name.text, email.text, role);
                      } else {
                        await _staff.update(member, role, active);
                      }
                      if (context.mounted) Navigator.of(context).pop();
                    },
              child: Text(
                saving
                    ? 'Guardando…'
                    : member == null
                    ? 'Enviar invitación'
                    : 'Guardar cambios',
              ),
            ),
          ],
        ),
      ),
    );
    await Navigator.of(context).push(route);
    await route.completed;
    name.dispose();
    email.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _staff,
    builder: (context, _) => SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          WorkspaceHeading(
            title: 'Personal',
            subtitle: widget.controller.user?.laboratory ?? '',
            icon: Icons.manage_accounts_outlined,
            eyebrow: 'ADMINISTRACIÓN DEL DUEÑO',
          ),
          const WorkspaceNotice(
            message:
                'Administra los roles y el acceso del equipo a este laboratorio.',
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: _staff.busy || !_staff.valid || _staff.error != null
                ? null
                : () => _edit(),
            icon: const Icon(Icons.person_add_outlined),
            label: const Text('Invitar personal'),
          ),
          OutlinedButton.icon(
            onPressed: _staff.busy || !_staff.valid ? null : _staff.refresh,
            icon: const Icon(Icons.refresh),
            label: const Text('Actualizar personal'),
          ),
          if (_staff.busy) const LinearProgressIndicator(),
          if (_staff.error != null)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text(_staff.error!, key: const Key('staff-error')),
            ),
          if (_staff.message != null)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text(_staff.message!),
            ),
          if (!_staff.busy &&
              _staff.valid &&
              _staff.error == null &&
              _staff.members.isEmpty)
            const Text('No hay miembros registrados.'),
          const SectionHeading('Equipo del laboratorio'),
          for (final member in _staff.members)
            Card(
              child: ListTile(
                leading: const WorkspaceIcon(icon: Icons.badge_outlined),
                title: Text(member.name),
                subtitle: Text(
                  '${member.email}\n${staffRoleLabel(member.role)} · ${member.active && member.accountActive ? 'Activo' : 'Inactivo'}',
                ),
                trailing: member.manageable
                    ? IconButton(
                        tooltip: 'Cambiar acceso',
                        onPressed: _staff.busy ? null : () => _edit(member),
                        icon: const Icon(Icons.edit_outlined),
                      )
                    : null,
              ),
            ),
          const SizedBox(height: 20),
          const SectionHeading(
            'Invitaciones',
            subtitle: 'Seguimiento del acceso de nuevos integrantes.',
          ),
          if (!_staff.busy && _staff.invitations.isEmpty)
            const WorkspaceNotice(
              message: 'No hay invitaciones en este laboratorio.',
              icon: Icons.mail_outline,
            ),
          for (final invitation in _staff.invitations)
            Card(
              child: ListTile(
                leading: const WorkspaceIcon(
                  icon: Icons.mark_email_unread_outlined,
                ),
                title: Text(invitation.name),
                subtitle: Text(
                  '${invitation.email}\n${staffRoleLabel(invitation.role)} · ${invitation.state == 'pendiente' ? 'Pendiente de aceptación' : 'Vencida; puedes volver a invitar'}',
                ),
              ),
            ),
        ],
      ),
    ),
  );
}
