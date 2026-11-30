import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../core/app_theme.dart';
import '../widgets/lidia_brand.dart';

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

class _LoginScreenState extends State<LoginScreen>
    with SingleTickerProviderStateMixin {
  late final _entrance = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 680),
  );
  bool _started = false;
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  bool _obscure = true;
  late final _google = widget.googleIdentityProvider ?? GoogleIdentityService();
  bool _googleBusy = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _entrance.stop();
      _entrance.value = 1;
      _started = true;
    } else if (!_started) {
      _started = true;
      _entrance.forward();
    }
  }

  @override
  void dispose() {
    _entrance.dispose();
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

  Widget _reveal({required Widget child, double start = 0, Key? key}) {
    final animation = _entrance.drive(
      CurveTween(curve: Interval(start, 1, curve: Curves.easeOutCubic)),
    );
    return FadeTransition(
      key: key,
      opacity: animation,
      child: SlideTransition(
        position: animation.drive(
          Tween(begin: const Offset(0, .035), end: Offset.zero),
        ),
        child: child,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final compact =
        MediaQuery.sizeOf(context).height < 740 &&
        MediaQuery.textScalerOf(context).scale(1) < 1.4;
    final brandTitle = Text(
      'LIDIA LabFlow',
      textAlign: compact ? TextAlign.left : TextAlign.center,
      style:
          (compact
                  ? theme.textTheme.titleLarge
                  : theme.textTheme.headlineMedium)
              ?.copyWith(fontWeight: FontWeight.w700, letterSpacing: -.8),
    );
    final brandCaption = Text(
      widget.controller.ownerAdministration
          ? 'Acceso seguro para el dueño'
          : 'Acceso seguro para personal químico',
      textAlign: compact ? TextAlign.left : TextAlign.center,
      style: theme.textTheme.bodyMedium?.copyWith(color: AppTheme.muted),
    );
    return Scaffold(
      body: Stack(
        children: [
          Positioned(
            top: -125,
            right: -150,
            child: ExcludeSemantics(
              child: Container(
                width: 350,
                height: 350,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: AppTheme.teal.withValues(alpha: .07),
                    width: 58,
                  ),
                ),
              ),
            ),
          ),
          SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: compact ? 16 : 28,
                ),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 460),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _reveal(
                        key: const Key('login-brand-reveal'),
                        child: compact
                            ? Row(
                                children: [
                                  const LidiaBrandMark(size: 44),
                                  const SizedBox(width: 14),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        brandTitle,
                                        const SizedBox(height: 4),
                                        brandCaption,
                                      ],
                                    ),
                                  ),
                                ],
                              )
                            : Column(
                                children: [
                                  const LidiaBrandMark(size: 64),
                                  const SizedBox(height: 18),
                                  brandTitle,
                                  const SizedBox(height: 8),
                                  brandCaption,
                                ],
                              ),
                      ),
                      SizedBox(height: compact ? 18 : 28),
                      _reveal(
                        start: .16,
                        child: Container(
                          padding: EdgeInsets.all(compact ? 20 : 24),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(28),
                            border: Border.all(color: AppTheme.border),
                            boxShadow: [
                              BoxShadow(
                                color: AppTheme.navy.withValues(alpha: .04),
                                blurRadius: 28,
                                offset: const Offset(0, 10),
                              ),
                            ],
                          ),
                          child: Form(
                            key: _formKey,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Text(
                                  'Tu espacio de trabajo',
                                  style: theme.textTheme.titleLarge,
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  'Ingresa con tu cuenta para continuar.',
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    color: AppTheme.muted,
                                  ),
                                ),
                                if (widget.controller.sessionMessage !=
                                    null) ...[
                                  const SizedBox(height: 16),
                                  Container(
                                    padding: const EdgeInsets.all(12),
                                    decoration: BoxDecoration(
                                      color: AppTheme.canvas,
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: Text(
                                      widget.controller.sessionMessage!,
                                      key: const Key('session-message'),
                                    ),
                                  ),
                                ],
                                const SizedBox(height: 24),
                                TextFormField(
                                  controller: _email,
                                  enabled: !_busy,
                                  keyboardType: TextInputType.emailAddress,
                                  textInputAction: TextInputAction.next,
                                  autocorrect: false,
                                  decoration: const InputDecoration(
                                    labelText: 'Correo',
                                    prefixIcon: Icon(Icons.alternate_email),
                                  ),
                                  validator: (value) =>
                                      value == null || !value.contains('@')
                                      ? 'Escribe un correo válido.'
                                      : null,
                                ),
                                const SizedBox(height: 16),
                                TextFormField(
                                  controller: _password,
                                  enabled: !_busy,
                                  obscureText: _obscure,
                                  textInputAction: TextInputAction.done,
                                  decoration: InputDecoration(
                                    labelText: 'Contraseña',
                                    prefixIcon: const Icon(Icons.lock_outline),
                                    suffixIcon: IconButton(
                                      tooltip: _obscure
                                          ? 'Mostrar contraseña'
                                          : 'Ocultar contraseña',
                                      icon: Icon(
                                        _obscure
                                            ? Icons.visibility_outlined
                                            : Icons.visibility_off_outlined,
                                      ),
                                      onPressed: _busy
                                          ? null
                                          : () => setState(
                                              () => _obscure = !_obscure,
                                            ),
                                    ),
                                  ),
                                  validator: (value) =>
                                      value == null || value.isEmpty
                                      ? 'Escribe tu contraseña.'
                                      : null,
                                  onFieldSubmitted: (_) => _submit(),
                                ),
                                Align(
                                  alignment: Alignment.centerRight,
                                  child: TextButton(
                                    onPressed: _busy ? null : _openRecovery,
                                    child: const Text('Olvidé mi contraseña'),
                                  ),
                                ),
                                const SizedBox(height: 6),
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
                                      : const Text('Iniciar sesión'),
                                ),
                                const SizedBox(height: 18),
                                Row(
                                  children: [
                                    const Expanded(child: Divider(height: 1)),
                                    Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 14,
                                      ),
                                      child: Text(
                                        'o',
                                        style: theme.textTheme.bodySmall
                                            ?.copyWith(color: AppTheme.muted),
                                      ),
                                    ),
                                    const Expanded(child: Divider(height: 1)),
                                  ],
                                ),
                                const SizedBox(height: 18),
                                OutlinedButton(
                                  key: const Key('continue-with-google'),
                                  onPressed: _busy ? null : _continueWithGoogle,
                                  child: _googleBusy
                                      ? const SizedBox.square(
                                          dimension: 22,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                          ),
                                        )
                                      : const Text('Continuar con Google'),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      if (widget.ownerEntryBuilder != null) ...[
                        const SizedBox(height: 12),
                        _reveal(
                          start: .25,
                          child: TextButton.icon(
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
                            icon: const Icon(
                              Icons.manage_accounts_outlined,
                              size: 20,
                            ),
                            label: const Text('Administrar como dueño'),
                          ),
                        ),
                      ],
                      const SizedBox(height: 20),
                      _reveal(
                        start: .25,
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Icon(
                              Icons.shield_outlined,
                              size: 16,
                              color: AppTheme.teal,
                            ),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Text(
                                'La sesión se guarda cifrada en el dispositivo.',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: AppTheme.muted,
                                ),
                              ),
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
        ],
      ),
    );
  }
}
