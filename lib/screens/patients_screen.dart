import 'dart:async';
import 'package:flutter/material.dart';
import '../widgets/workspace.dart';

import '../models/models.dart';
import '../services/app_controller.dart';
import '../widgets/common.dart';
import 'patient_detail_screen.dart';

class PatientsScreen extends StatefulWidget {
  const PatientsScreen({super.key, required this.controller});
  final AppController controller;
  @override
  State<PatientsScreen> createState() => _PatientsScreenState();
}

class _PatientsScreenState extends State<PatientsScreen> {
  final _search = TextEditingController();
  Timer? _debounce;
  List<Patient> _patients = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final items = await widget.controller.labApi.patients(
        query: _search.text,
      );
      if (mounted) setState(() => _patients = items);
    } catch (error) {
      if (mounted) showApiError(context, error);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _onSearch(String _) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 450), _load);
  }

  @override
  Widget build(BuildContext context) => SafeArea(
    child: RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
        children: [
          const WorkspaceHeading(
            title: 'Pacientes',
            subtitle: 'Consulta sus órdenes, reportes y observaciones.',
            icon: Icons.people_outline,
            eyebrow: 'GESTIÓN CLÍNICA',
          ),
          TextField(
            controller: _search,
            onChanged: _onSearch,
            decoration: InputDecoration(
              hintText: 'Buscar por nombre, correo o teléfono',
              prefixIcon: const Icon(Icons.search),
              suffixIcon: IconButton(
                tooltip: 'Actualizar pacientes',
                onPressed: _load,
                icon: const Icon(Icons.refresh),
              ),
            ),
          ),
          const SizedBox(height: 16),
          SectionHeading(
            'Directorio de pacientes',
            subtitle: _loading
                ? 'Consultando registros…'
                : '${_patients.length} ${_patients.length == 1 ? 'registro' : 'registros'} en esta búsqueda',
          ),
          if (_loading)
            const Padding(
              padding: EdgeInsets.all(40),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_patients.isEmpty)
            const EmptyState(
              icon: Icons.person_search_outlined,
              title: 'Sin pacientes',
              message: 'No se encontraron pacientes con esta búsqueda.',
            )
          else
            for (final patient in _patients)
              WorkspaceRecord(
                icon: Icons.person_outline,
                initial: patient.fullName.isEmpty
                    ? '?'
                    : patient.fullName[0].toUpperCase(),
                title: Text(patient.fullName),
                subtitle:
                    '${patient.age} años · ${patient.gender}${patient.email == null ? '' : '\n${patient.email}'}',
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => PatientDetailScreen(
                      controller: widget.controller,
                      patientId: patient.id,
                    ),
                  ),
                ),
              ),
        ],
      ),
    ),
  );
}
