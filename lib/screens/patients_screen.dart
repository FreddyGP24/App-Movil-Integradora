import 'dart:async';
import 'package:flutter/material.dart';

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
  void initState() { super.initState(); _load(); }
  @override
  void dispose() { _debounce?.cancel(); _search.dispose(); super.dispose(); }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final items = await widget.controller.labApi.patients(query: _search.text);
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
  Widget build(BuildContext context) {
    return SafeArea(child: Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Pacientes', style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w900)),
          const SizedBox(height: 4),
          const Text('Consulta sus órdenes, reportes y observaciones.', style: TextStyle(color: Color(0xFF64748B))),
          const SizedBox(height: 16),
          TextField(
            controller: _search,
            onChanged: _onSearch,
            decoration: InputDecoration(hintText: 'Buscar por nombre, correo o teléfono', prefixIcon: const Icon(Icons.search), suffixIcon: IconButton(onPressed: _load, icon: const Icon(Icons.refresh))),
          ),
        ]),
      ),
      Expanded(child: _loading
          ? const Center(child: CircularProgressIndicator())
          : _patients.isEmpty
              ? const EmptyState(icon: Icons.person_search_outlined, title: 'Sin pacientes', message: 'No se encontraron pacientes con esta búsqueda.')
              : RefreshIndicator(onRefresh: _load, child: ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                  itemCount: _patients.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    final patient = _patients[index];
                    return Card(child: ListTile(
                      leading: CircleAvatar(child: Text(patient.fullName.isEmpty ? '?' : patient.fullName[0].toUpperCase())),
                      title: Text(patient.fullName, style: const TextStyle(fontWeight: FontWeight.bold)),
                      subtitle: Text('${patient.age} años · ${patient.gender}${patient.email == null ? '' : '\n${patient.email}'}'),
                      isThreeLine: patient.email != null,
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => PatientDetailScreen(controller: widget.controller, patientId: patient.id))),
                    ));
                  },
                ))),
    ]));
  }
}
