import 'package:flutter/material.dart';

import '../core/app_theme.dart';
import '../services/app_controller.dart';
import '../widgets/common.dart';

class LaboratoryScreen extends StatefulWidget {
  const LaboratoryScreen({super.key, required this.controller});

  final AppController controller;

  @override
  State<LaboratoryScreen> createState() => _LaboratoryScreenState();
}

class _LaboratoryScreenState extends State<LaboratoryScreen> {
  bool _busy = false;

  Future<void> _select(String id) async {
    if (_busy) return;
    setState(() => _busy = true);

    try {
      await widget.controller.selectLaboratory(id);
    } catch (error) {
      if (mounted) showApiError(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _logout() async {
    try {
      await widget.controller.logout();
    } catch (error) {
      if (mounted) showApiError(context, error);
    }
  }

  @override
  Widget build(BuildContext context) {
    const navy = AppTheme.ink;
    const muted = AppTheme.muted;
    final controller = widget.controller;
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      backgroundColor: AppTheme.canvas,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: TweenAnimationBuilder<double>(
              tween: Tween<double>(begin: 0, end: 1),
              duration: MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : const Duration(milliseconds: 420),
              curve: Curves.easeOutCubic,
              builder: (context, value, child) => Opacity(
                opacity: value,
                child: Transform.translate(
                  offset: Offset(0, 18 * (1 - value)),
                  child: child,
                ),
              ),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(24, 48, 24, 24),
                children: [
                  Center(
                    child: Container(
                      width: 72,
                      height: 72,
                      decoration: BoxDecoration(
                        color: AppTheme.mint,
                        borderRadius: BorderRadius.circular(
                          AppTheme.cardRadius,
                        ),
                      ),
                      child: const Icon(
                        Icons.science_outlined,
                        color: AppTheme.primary,
                        size: 34,
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  Text(
                    'Elegir laboratorio',
                    textAlign: TextAlign.center,
                    style: textTheme.headlineMedium?.copyWith(
                      color: navy,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    controller.user!.name,
                    textAlign: TextAlign.center,
                    style: textTheme.titleMedium?.copyWith(color: muted),
                  ),
                  const SizedBox(height: 28),
                  if (controller.sessionMessage case final message?) ...[
                    Text(
                      message,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: navy),
                    ),
                    const SizedBox(height: 16),
                  ],
                  if (controller.laboratories.isEmpty)
                    const Text(
                      'No tienes acceso activo a un laboratorio. Contacta al responsable.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: navy),
                    ),
                  for (final lab in controller.laboratories)
                    Card(
                      margin: const EdgeInsets.only(bottom: 12),
                      clipBehavior: Clip.antiAlias,
                      child: ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 8,
                        ),
                        leading: Container(
                          width: 46,
                          height: 46,
                          decoration: BoxDecoration(
                            color: AppTheme.mint,
                            borderRadius: BorderRadius.circular(
                              AppTheme.controlRadius,
                            ),
                          ),
                          child: const Icon(
                            Icons.business_outlined,
                            color: navy,
                          ),
                        ),
                        title: Text(
                          lab.name,
                          style: const TextStyle(
                            color: navy,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        subtitle: Text(
                          lab.role,
                          style: const TextStyle(color: muted),
                        ),
                        trailing: const Icon(
                          Icons.chevron_right_rounded,
                          color: navy,
                        ),
                        onTap: _busy ? null : () => _select(lab.id),
                      ),
                    ),
                  const SizedBox(height: 8),
                  if (_busy) const Center(child: CircularProgressIndicator()),
                  Center(
                    child: TextButton.icon(
                      onPressed: _busy ? null : _logout,
                      icon: const Icon(Icons.logout_rounded),
                      label: const Text('Cerrar sesión'),
                      style: TextButton.styleFrom(foregroundColor: navy),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
