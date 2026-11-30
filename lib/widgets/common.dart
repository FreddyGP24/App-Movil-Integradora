import 'package:flutter/material.dart';
import '../services/api_client.dart';
import '../core/app_theme.dart';
import 'workspace_motion.dart';

void showApiError(BuildContext context, Object error) {
  final message = error is ApiException
      ? error.message
      : 'Ocurrió un error inesperado.';
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: Text(message), backgroundColor: Colors.red.shade700),
  );
}

class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
  });
  final IconData icon;
  final String title;
  final String message;
  @override
  Widget build(BuildContext context) => WorkspaceReveal(
    child: Center(
      child: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 84,
                height: 84,
                decoration: BoxDecoration(
                  color: AppTheme.teal.withValues(alpha: .08),
                  borderRadius: BorderRadius.circular(26),
                ),
                child: Icon(icon, size: 38, color: AppTheme.teal),
              ),
              const SizedBox(height: 20),
              Text(
                title,
                style: Theme.of(
                  context,
                ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 6),
              Text(
                message,
                style: Theme.of(
                  context,
                ).textTheme.bodyMedium?.copyWith(color: AppTheme.muted),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class StatusChip extends StatelessWidget {
  const StatusChip({super.key, required this.status});
  final String status;
  @override
  Widget build(BuildContext context) {
    final (color, label) = switch (status) {
      'completado' => (Colors.green, 'Completado'),
      'parcial' => (Colors.orange, 'Parcial'),
      'pendiente' => (Colors.blue, 'Pendiente'),
      'cancelado' => (Colors.grey, 'Cancelado'),
      'preparada' => (Colors.blue, 'Preparada'),
      'recolectada' => (Colors.blue, 'Recolectada'),
      'recibida' => (Colors.teal, 'Recibida'),
      'procesada' => (Colors.green, 'Procesada'),
      'rechazada' => (Colors.red, 'Rechazada'),
      'cancelada' => (Colors.grey, 'Cancelada'),
      _ => (Colors.grey, status),
    };
    return Chip(
      label: Text(label),
      side: BorderSide(color: color.withValues(alpha: .3)),
      backgroundColor: color.withValues(alpha: .1),
      labelStyle: TextStyle(color: color.shade700, fontWeight: FontWeight.bold),
    );
  }
}
