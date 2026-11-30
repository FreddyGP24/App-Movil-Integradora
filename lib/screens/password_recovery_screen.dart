import 'package:flutter/material.dart';
import '../widgets/workspace.dart';

import '../services/api_client.dart';
import '../services/app_controller.dart';

class PasswordRecoveryScreen extends StatefulWidget {
  const PasswordRecoveryScreen({super.key, required this.controller});
  final AppController controller;

  @override
  State<PasswordRecoveryScreen> createState() => _PasswordRecoveryScreenState();
}

class _PasswordRecoveryScreenState extends State<PasswordRecoveryScreen> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  bool _busy = false;
  bool _sent = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy || !_formKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.controller.requestPasswordRecovery(_email.text);
      if (mounted) {
        _email.clear();
        setState(() => _sent = true);
      }
    } on ApiException catch (error) {
      if (mounted) {
        setState(
          () => _error = error.statusCode == 422
              ? 'Escribe un correo válido.'
              : error.message,
        );
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _error =
              'No se pudo solicitar la recuperación. Intenta de nuevo.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Recuperar acceso')),
    body: SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const WorkspaceHeading(
                  title: 'Recupera tu acceso',
                  subtitle:
                      'Te acompañamos para volver a tu espacio de trabajo.',
                  icon: Icons.lock_reset_outlined,
                  eyebrow: 'SEGURIDAD DE LA CUENTA',
                ),
                if (_sent) ...[
                  const Text(
                    AppController.recoveryMessage,
                    key: Key('recovery-result'),
                  ),
                  const SizedBox(height: 16),
                  const Text('Revisa tu correo y la carpeta de spam.'),
                  const SizedBox(height: 16),
                  const Text(
                    'Abre el enlace del correo en tu navegador, establece la nueva contraseña y regresa a LIDIA para iniciar sesión. Si el enlace venció o ya fue usado, solicita uno nuevo.',
                  ),
                  const SizedBox(height: 16),
                  TextButton(
                    onPressed: () => setState(() {
                      _sent = false;
                      _error = null;
                    }),
                    child: const Text('Usar otro correo'),
                  ),
                ] else
                  Form(
                    key: _formKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Text(
                          'Escribe el correo de tu cuenta para recibir los pasos de recuperación.',
                        ),
                        const SizedBox(height: 20),
                        TextFormField(
                          key: const Key('recovery-email'),
                          controller: _email,
                          enabled: !_busy,
                          keyboardType: TextInputType.emailAddress,
                          autocorrect: false,
                          maxLength: 254,
                          decoration: const InputDecoration(
                            labelText: 'Correo de la cuenta',
                          ),
                          validator: (value) =>
                              AppController.validRecoveryEmail(value ?? '')
                              ? null
                              : 'Escribe un correo válido.',
                          onFieldSubmitted: (_) => _submit(),
                        ),
                        if (_error != null)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            child: Text(
                              _error!,
                              key: const Key('recovery-error'),
                            ),
                          ),
                        const SizedBox(height: 16),
                        FilledButton(
                          key: const Key('request-recovery'),
                          onPressed: _busy ? null : _submit,
                          child: _busy
                              ? const SizedBox.square(
                                  dimension: 22,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Text('Enviar instrucciones'),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    ),
    bottomNavigationBar: SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 8, 24, 12),
        child: TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Volver al acceso'),
        ),
      ),
    ),
  );
}
