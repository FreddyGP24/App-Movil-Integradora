import 'package:flutter/material.dart';
import '../services/app_controller.dart';
import '../widgets/common.dart';
import '../core/app_theme.dart';

class LaboratoryScreen extends StatefulWidget {
  const LaboratoryScreen({super.key, required this.controller});
  final AppController controller;
  @override
  State<LaboratoryScreen> createState() => _LaboratoryScreenState();
}

class _LaboratoryScreenState extends State<LaboratoryScreen> {
  bool _busy = false;
  Future<void> _select(String id) async {
    setState(() => _busy = true);
    try {
      await widget.controller.selectLaboratory(id);
    } catch (error) {
      if (mounted) showApiError(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Elegir laboratorio')),
    body: ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Text(
          'Hola, ${widget.controller.user!.name}',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 6),
        Text(
          'Selecciona el laboratorio con el que vas a trabajar.',
          style: Theme.of(
            context,
          ).textTheme.bodyMedium?.copyWith(color: AppTheme.muted),
        ),
        const SizedBox(height: 16),
        if (widget.controller.sessionMessage != null)
          Text(widget.controller.sessionMessage!),
        if (widget.controller.laboratories.isEmpty)
          const Text(
            'No tienes acceso activo a un laboratorio. Contacta al responsable.',
          ),
        for (final lab in widget.controller.laboratories)
          Card(
            child: ListTile(
              leading: Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: AppTheme.teal.withValues(alpha: .08),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(Icons.domain_outlined, color: AppTheme.teal),
              ),
              title: Text(lab.name),
              subtitle: Text(lab.role),
              trailing: const Icon(Icons.chevron_right),
              onTap: _busy ? null : () => _select(lab.id),
            ),
          ),
        if (_busy) const Center(child: CircularProgressIndicator()),
        TextButton(
          onPressed: _busy
              ? null
              : () async {
                  try {
                    await widget.controller.logout();
                  } catch (error) {
                    if (context.mounted) showApiError(context, error);
                  }
                },
          child: const Text('Cerrar sesión'),
        ),
      ],
    ),
  );
}
