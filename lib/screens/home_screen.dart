import 'package:flutter/material.dart';
import '../core/build_identity.dart';

import '../services/app_controller.dart';
import '../widgets/common.dart';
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

  @override
  Widget build(BuildContext context) {
    final pages = [
      if (widget.controller.ownerAdministration)
        StaffScreen(controller: widget.controller)
      else ...[
        PatientsScreen(controller: widget.controller),
        OrdersScreen(controller: widget.controller),
      ],
      _Profile(controller: widget.controller),
    ];
    return Scaffold(
      body: IndexedStack(index: _index, children: pages),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (value) => setState(() => _index = value),
        destinations: [
          if (widget.controller.ownerAdministration)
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
          Text(
            'Mi perfil',
            style: Theme.of(
              context,
            ).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 20),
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
          const SizedBox(height: 20),
          OutlinedButton.icon(
            onPressed: controller.chooseLaboratory,
            icon: const Icon(Icons.domain),
            label: const Text('Cambiar laboratorio'),
          ),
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
