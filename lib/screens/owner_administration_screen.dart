import 'dart:async';
import 'package:flutter/material.dart';
import '../core/access_profile.dart';
import '../core/app_theme.dart';
import '../services/api_client.dart';
import '../services/app_controller.dart';
import '../services/secure_store.dart';

/// A separate session, secure-storage key and navigation tree for administration.
class OwnerAdministrationScreen extends StatefulWidget {
  const OwnerAdministrationScreen({
    super.key,
    required this.appBuilder,
    this.controller,
  });
  final Widget Function(AppController) appBuilder;
  final AppController? controller;

  @override
  State<OwnerAdministrationScreen> createState() =>
      _OwnerAdministrationScreenState();
}

class _OwnerAdministrationScreenState extends State<OwnerAdministrationScreen> {
  late final AppController _controller;
  bool _leaving = false;
  bool _canLeave = false;

  @override
  void initState() {
    super.initState();
    final store = SecureStore(profile: AccessProfile.owner);
    _controller =
        widget.controller ??
        AppController(
          secureStore: store,
          client: ApiClient(store, profile: AccessProfile.owner),
        );
    if (widget.controller == null) unawaited(_controller.initialize());
  }

  Future<void> _leave() async {
    if (_leaving) return;
    setState(() => _leaving = true);
    await _controller.logout();
    if (!mounted) return;
    if (_controller.cleanupRequired) {
      setState(() => _leaving = false);
      return;
    }
    setState(() => _canLeave = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) Navigator.of(context).pop();
    });
  }

  @override
  void dispose() {
    if (widget.controller == null) _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: _canLeave,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) unawaited(_leave());
    },
    child: Scaffold(
      appBar: AppBar(
        leading: IconButton(
          onPressed: _leaving ? null : _leave,
          icon: const Icon(Icons.arrow_back),
        ),
        title: const Text('Administración del dueño'),
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(4),
          child: ColoredBox(
            color: AppTheme.teal,
            child: SizedBox(height: 3, width: double.infinity),
          ),
        ),
      ),
      body: _leaving
          ? const Center(child: CircularProgressIndicator())
          : widget.appBuilder(_controller),
    ),
  );
}
