import 'dart:async';

import 'package:flutter/material.dart';
import '../widgets/workspace.dart';
import '../core/build_identity.dart';

import '../models/agenda.dart';
import '../services/api_client.dart';
import '../services/app_controller.dart';
import '../widgets/common.dart';
import 'agenda_screen.dart';
import 'orders_screen.dart';
import 'patients_screen.dart';
import 'staff_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.controller});
  final AppController controller;
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _index = 0;
  List<AgendaReminder> _reminders = const [];
  late final AppLifecycleListener _lifecycle;
  Timer? _reminderTimer;
  bool _fetchingReminders = false;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onStateChange: (state) {
        if (state == AppLifecycleState.resumed) {
          _startReminders();
        } else {
          _reminderTimer?.cancel();
        }
      },
    );
    _startReminders();
  }

  @override
  void dispose() {
    _reminderTimer?.cancel();
    _lifecycle.dispose();
    super.dispose();
  }

  void _startReminders() {
    _reminderTimer?.cancel();
    if (widget.controller.ownerAdministration) return;
    _reminderTimer = Timer.periodic(
      const Duration(seconds: 30),
      (_) => unawaited(_refreshReminders()),
    );
    unawaited(_refreshReminders());
  }

  Future<void> _refreshReminders() async {
    final controller = widget.controller;
    final tenant = controller.activeTenantId;
    final account = controller.user?.id;
    if (_fetchingReminders ||
        controller.ownerAdministration ||
        !controller.authenticated ||
        controller.checkingSession ||
        tenant == null ||
        account == null) {
      return;
    }

    _fetchingReminders = true;
    List<AgendaReminder> reminders;
    try {
      reminders = await controller.labApi.agendaReminders(laboratoryId: tenant);
    } on ApiException {
      reminders = const [];
    } finally {
      _fetchingReminders = false;
    }
    if (!mounted ||
        controller != widget.controller ||
        !controller.authenticated ||
        controller.checkingSession ||
        controller.activeTenantId != tenant ||
        controller.user?.id != account) {
      return;
    }
    if (reminders.isEmpty && _reminders.isEmpty) return;
    setState(() => _reminders = reminders);
  }

  @override
  Widget build(BuildContext context) {
    final ownerAdministration = widget.controller.ownerAdministration;
    final pages = [
      if (ownerAdministration)
        StaffScreen(controller: widget.controller)
      else ...[
        PatientsScreen(controller: widget.controller),
        OrdersScreen(controller: widget.controller),
      ],
      _Profile(controller: widget.controller),
      if (!ownerAdministration)
        if (_index == 3)
          AgendaScreen(controller: widget.controller, reminders: _reminders)
        else
          const SizedBox.shrink(),
    ];
    return Scaffold(
      body: WorkspaceBody(
        motionKey: _index,
        child: IndexedStack(index: _index, children: pages),
      ),
      bottomNavigationBar: NavigationBar(
        animationDuration: const Duration(milliseconds: 240),
        selectedIndex: _index,
        onDestinationSelected: (value) => setState(() => _index = value),
        destinations: [
          if (ownerAdministration)
            const NavigationDestination(
              icon: Icon(Icons.manage_accounts_outlined),
              label: 'Personal',
            )
          else ...const [
            NavigationDestination(
              icon: Icon(Icons.people_outline),
              selectedIcon: Icon(Icons.people),
              label: 'Pacientes',
            ),
            NavigationDestination(
              icon: Icon(Icons.science_outlined),
              selectedIcon: Icon(Icons.science),
              label: 'Órdenes',
            ),
          ],
          const NavigationDestination(
            icon: Icon(Icons.person_outline),
            selectedIcon: Icon(Icons.person),
            label: 'Perfil',
          ),
          if (!ownerAdministration)
            NavigationDestination(
              icon: Badge.count(
                count: _reminders.length,
                isLabelVisible: _reminders.isNotEmpty,
                child: const Icon(Icons.event_outlined),
              ),
              selectedIcon: Badge.count(
                count: _reminders.length,
                isLabelVisible: _reminders.isNotEmpty,
                child: const Icon(Icons.event),
              ),
              label: 'Agenda',
            ),
        ],
      ),
    );
  }
}

class _Profile extends StatelessWidget {
  const _Profile({required this.controller});
  final AppController controller;
  @override
  Widget build(BuildContext context) {
    final user = controller.user!;
    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const WorkspaceHeading(
            title: 'Mi perfil',
            subtitle: 'Tu identidad, laboratorio y opciones de acceso.',
            icon: Icons.person_outline,
            eyebrow: 'MI CUENTA',
          ),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  CircleAvatar(
                    radius: 30,
                    child: Text(
                      user.name.isEmpty ? 'Q' : user.name[0].toUpperCase(),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    user.name,
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Text(user.email),
                  const SizedBox(height: 8),
                  Text(
                    '${user.role} · ${user.laboratory}',
                    style: const TextStyle(color: Color(0xFF64748B)),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          if (!controller.ownerAdministration)
            Card(
              child: ListTile(
                leading: Icon(
                  user.hasDigitalSignature
                      ? Icons.verified_user_outlined
                      : Icons.warning_amber_rounded,
                ),
                title: Text(
                  user.hasDigitalSignature
                      ? 'Firma digital configurada'
                      : 'Firma digital pendiente',
                ),
                subtitle: Text(
                  user.hasDigitalSignature
                      ? 'Puedes firmar reportes desde el móvil.'
                      : 'Configúrala primero desde la aplicación web.',
                ),
              ),
            ),
          const SectionHeading('Sesión y laboratorio'),
          OutlinedButton.icon(
            onPressed: controller.chooseLaboratory,
            icon: const Icon(Icons.domain),
            label: const Text('Cambiar laboratorio'),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: () async {
              try {
                await controller.logout();
              } catch (error) {
                if (context.mounted) showApiError(context, error);
              }
            },
            icon: const Icon(Icons.logout),
            label: const Text('Cerrar sesión'),
          ),
          const SizedBox(height: 16),
          Text(
            BuildIdentity.label,
            key: const Key('build-identity'),
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}
