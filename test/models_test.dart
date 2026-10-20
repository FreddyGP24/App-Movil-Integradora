import 'package:flutter_test/flutter_test.dart';
import 'package:labflow_mobile/models/models.dart';

void main() {
  test('parses a patient returned by the shared backend', () {
    final patient = Patient.fromJson({
      'id': 'patient-1',
      'full_name': 'Paciente Ejemplo',
      'birth_date': '1999-01-02',
      'age': 27,
      'gender': 'Mujer',
      'email': 'paciente@example.com',
    });
    expect(patient.fullName, 'Paciente Ejemplo');
    expect(patient.age, 27);
  });
}
