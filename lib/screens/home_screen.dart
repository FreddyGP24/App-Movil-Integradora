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
  int? _pendingIndex;
  Timer? _sectionTimer;
  int _sectionRequest = 0;
  String? _sectionAccount;
  String? _sectionTenant;
  int? _sectionNavigation;
  List<AgendaReminder> _reminders = const [];
  late final AppLifecycleListener _lifecycle;
  Timer? _reminderTimer;
  bool _fetchingReminders = false;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_validatePendingSection);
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
    _sectionTimer?.cancel();
    _sectionRequest++;
    widget.controller.removeListener(_validatePendingSection);
    _reminderTimer?.cancel();
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant HomeScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_validatePendingSection);
      widget.controller.addListener(_validatePendingSection);
      _cancelSection();
      _index = 0;
      _reminders = const [];
      _startReminders();
    }
  }

  void _cancelSection() {
    _sectionTimer?.cancel();
    _sectionTimer = null;
    _sectionRequest++;
    _pendingIndex = null;
  }

  bool get _sectionContextValid =>
      widget.controller.authenticated &&
      !widget.controller.checkingSession &&
      widget.controller.user?.id == _sectionAccount &&
      widget.controller.activeTenantId == _sectionTenant &&
      widget.controller.navigationVersion == _sectionNavigation;

  void _validatePendingSection() {
    if (_pendingIndex != null && !_sectionContextValid) {
      setState(_cancelSection);
    }
  }

  void _selectSection(int value) {
    if (value == _pendingIndex || (_pendingIndex == null && value == _index)) {
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _cancelSection();
      if (value == _index ||
          !widget.controller.authenticated ||
          widget.controller.checkingSession) {
        return;
      }
      _pendingIndex = value;
      _sectionAccount = widget.controller.user?.id;
      _sectionTenant = widget.controller.activeTenantId;
      _sectionNavigation = widget.controller.navigationVersion;
      final request = _sectionRequest;
      _sectionTimer = Timer(const Duration(seconds: 2), () {
        if (!mounted || request != _sectionRequest) return;
        if (!_sectionContextValid) {
          setState(_cancelSection);
          return;
        }
        setState(() {
          _index = value;
          _pendingIndex = null;
          _sectionTimer = null;
        });
      });
    });
  }

  String _sectionLabel(int index) => widget.controller.ownerAdministration
      ? const ['Personal', 'Perfil'][index]
      : const ['Pacientes', 'Órdenes', 'Perfil', 'Agenda'][index];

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
        if (_index == 3 || _pendingIndex == 3)
          AgendaScreen(controller: widget.controller, reminders: _reminders)
        else
          const SizedBox.shrink(),
    ];
    return Scaffold(
      body: Stack(
        fit: StackFit.expand,
        children: [
          Offstage(
            offstage:
                _pendingIndex != null ||
                !widget.controller.authenticated ||
                widget.controller.checkingSession,
            child: TickerMode(
              enabled: _pendingIndex == null,
              child: WorkspaceBody(
                motionKey: _index,
                child: IndexedStack(index: _index, children: pages),
              ),
            ),
          ),
          if (_pendingIndex case final pending?)
            _SectionLoading(label: _sectionLabel(pending))
          else if (!widget.controller.authenticated ||
              widget.controller.checkingSession)
            const Center(child: Text('Comprobando sesión…')),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        animationDuration: const Duration(milliseconds: 240),
        selectedIndex: _pendingIndex ?? _index,
        onDestinationSelected: _selectSection,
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

class _SectionLoading extends StatelessWidget {
  const _SectionLoading({required this.label});
  final String label;
  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    label: 'Cargando $label…',
    child: ExcludeSemantics(
      child: Center(
        child: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox.square(
                  dimension: 56,
                  child: MediaQuery.disableAnimationsOf(context)
                      ? const Icon(Icons.hourglass_bottom_outlined, size: 40)
                      : const CircularProgressIndicator(strokeWidth: 3),
                ),
                const SizedBox(height: 24),
                Text(
                  'Cargando $label…',
                  key: const Key('section-loading'),
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 6),
                Text(
                  'Un momento, por favor.',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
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
