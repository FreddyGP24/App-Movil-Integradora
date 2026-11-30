import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/api_client.dart';
import '../services/app_controller.dart';
import '../services/google_identity.dart';
import 'password_recovery_screen.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({
    super.key,
    required this.controller,
    this.googleIdentityProvider,
    this.onGoogleIdentity,
    this.ownerEntryBuilder,
  });
  final AppController controller;
  final GoogleIdentityProvider? googleIdentityProvider;
  final Future<void> Function(GoogleIdToken)? onGoogleIdentity;
  final WidgetBuilder? ownerEntryBuilder;
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  bool _obscure = true;
  late final _google = widget.googleIdentityProvider ?? GoogleIdentityService();
  bool _googleBusy = false;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy || !_formKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    ScaffoldMessenger.of(context).clearSnackBars();
    setState(() => _busy = true);
    try {
      await widget.controller.login(
        email: _email.text,
        password: _password.text,
      );
      if (mounted) _password.clear();
      TextInput.finishAutofillContext(shouldSave: false);
    } on ApiException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(error.message),
            backgroundColor: Colors.red.shade700,
          ),
        );
      }
    } catch (_) {
      _showGoogleMessage('No se pudo completar el acceso. Intenta de nuevo.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _continueWithGoogle() async {
    if (_busy) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _googleBusy = true;
    });
    try {
      final identity = await _google.authenticate();
      if (!mounted) return;
      if (identity == null) {
        _showGoogleMessage(
          'Acceso con Google cancelado. Puedes intentar de nuevo.',
        );
      } else if (widget.onGoogleIdentity case final exchange?) {
        await exchange(identity);
      } else {
        await widget.controller.loginWithGoogle(identity);
        if (mounted) _password.clear();
        TextInput.finishAutofillContext(shouldSave: false);
      }
    } on GoogleAccessException catch (error) {
      _showGoogleMessage(error.message);
    } on ApiException catch (error) {
      _showGoogleMessage(error.message);
    } catch (_) {
      _showGoogleMessage('No se pudo completar el acceso. Intenta de nuevo.');
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _googleBusy = false;
        });
      }
    }
  }

  void _showGoogleMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _openRecovery() async {
    _password.clear();
    TextInput.finishAutofillContext(shouldSave: false);
    FocusScope.of(context).unfocus();
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PasswordRecoveryScreen(controller: widget.controller),
      ),
    );
    if (mounted) _password.clear();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(
                      width: 72,
                      height: 72,
                      decoration: BoxDecoration(
                        color: Theme.of(context).colorScheme.primary,
                        borderRadius: BorderRadius.circular(22),
                      ),
                      child: const Icon(
                        Icons.biotech_rounded,
                        size: 40,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 24),
                    Text(
                      'LIDIA LabFlow',
                      style: Theme.of(context).textTheme.headlineMedium
                          ?.copyWith(fontWeight: FontWeight.w900),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      widget.controller.ownerAdministration
                          ? 'Acceso seguro para el dueño'
                          : 'Acceso seguro para personal químico',
                      style: const TextStyle(color: Color(0xFF64748B)),
                    ),
                    if (widget.controller.sessionMessage != null) ...[
                      const SizedBox(height: 16),
                      Text(
                        widget.controller.sessionMessage!,
                        key: const Key('session-message'),
                      ),
                    ],
                    const SizedBox(height: 32),
                    TextFormField(
                      controller: _email,
                      enabled: !_busy,
                      keyboardType: TextInputType.emailAddress,
                      autocorrect: false,
                      decoration: const InputDecoration(
                        labelText: 'Correo',
                        prefixIcon: Icon(Icons.alternate_email),
                      ),
                      validator: (value) =>
                          (value == null || !value.contains('@'))
                          ? 'Escribe un correo válido.'
                          : null,
                    ),
                    const SizedBox(height: 14),
                    TextFormField(
                      controller: _password,
                      enabled: !_busy,
                      obscureText: _obscure,
                      decoration: InputDecoration(
                        labelText: 'Contraseña',
                        prefixIcon: const Icon(Icons.lock_outline),
                        suffixIcon: IconButton(
                          icon: Icon(
                            _obscure
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
                          ),
                          onPressed: () => setState(() => _obscure = !_obscure),
                        ),
                      ),
                      validator: (value) => (value == null || value.isEmpty)
                          ? 'Escribe tu contraseña.'
                          : null,
                      onFieldSubmitted: (_) => _submit(),
                    ),
                    const SizedBox(height: 22),
                    ElevatedButton(
                      onPressed: _busy ? null : _submit,
                      child: _busy && !_googleBusy
                          ? const SizedBox.square(
                              dimension: 22,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Text(
                              'Iniciar sesión',
                              style: TextStyle(fontWeight: FontWeight.bold),
                            ),
                    ),
                    const SizedBox(height: 14),
                    OutlinedButton(
                      key: const Key('continue-with-google'),
                      onPressed: _busy ? null : _continueWithGoogle,
                      child: _googleBusy
                          ? const SizedBox.square(
                              dimension: 22,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Text('Continuar con Google'),
                    ),
                    const SizedBox(height: 20),
                    TextButton(
                      onPressed: _busy ? null : _openRecovery,
                      child: const Text('Olvidé mi contraseña'),
                    ),
                    if (widget.ownerEntryBuilder != null)
                      TextButton.icon(
                        onPressed: _busy
                            ? null
                            : () async {
                                FocusScope.of(context).unfocus();
                                _email.clear();
                                _password.clear();
                                TextInput.finishAutofillContext(
                                  shouldSave: false,
                                );
                                await Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                    builder: widget.ownerEntryBuilder!,
                                  ),
                                );
                              },
                        icon: const Icon(Icons.manage_accounts_outlined),
                        label: const Text('Administrar como dueño'),
                      ),
                    const Row(
                      children: [
                        Icon(
                          Icons.shield_outlined,
                          size: 18,
                          color: Color(0xFF0F766E),
                        ),
                        SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'La sesión se guarda cifrada en el dispositivo.',
                            style: TextStyle(
                              fontSize: 12,
                              color: Color(0xFF64748B),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
