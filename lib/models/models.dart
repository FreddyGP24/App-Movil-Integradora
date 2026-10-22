class Laboratory {
  const Laboratory({required this.id, required this.name, required this.role});
  final String id;
  final String name;
  final String role;
  factory Laboratory.fromJson(Map<String, dynamic> json) => Laboratory(
    id: json['id'] as String, name: json['nombre'] as String, role: json['rol'] as String,
  );
}

class UserProfile {
  const UserProfile({required this.id, required this.name, required this.email, required this.role, required this.laboratory, required this.hasDigitalSignature});
  final String id;
  final String name;
  final String email;
  final String role;
  final String laboratory;
  final bool hasDigitalSignature;
  factory UserProfile.fromJson(Map<String, dynamic> json) => UserProfile(
        id: json['id'] as String,
        name: (json['name'] ?? '') as String,
        email: (json['email'] ?? '') as String,
        role: (json['role'] ?? '') as String,
        laboratory: (json['laboratory'] ?? '') as String,
        hasDigitalSignature: json['has_digital_signature'] == true,
      );
}

class Patient {
  const Patient({required this.id, required this.fullName, required this.birthDate, required this.age, required this.gender, this.phone, this.email});
  final String id;
  final String fullName;
  final String birthDate;
  final int age;
  final String gender;
  final String? phone;
  final String? email;
  factory Patient.fromJson(Map<String, dynamic> json) => Patient(
        id: json['id'] as String,
        fullName: (json['full_name'] ?? '${json['nombres'] ?? ''} ${json['apellidos'] ?? ''}').toString().trim(),
        birthDate: (json['fecha_nacimiento'] ?? json['birth_date'] ?? '') as String,
        age: ((json['edad'] ?? json['age']) as num?)?.toInt() ?? 0,
        gender: (json['genero'] ?? json['gender'] ?? '') as String,
        phone: (json['telefono'] ?? json['phone']) as String?,
        email: (json['correo'] ?? json['email']) as String?,
      );
}

class OrderSummary {
  const OrderSummary({required this.id, required this.status, required this.patientId, required this.patientName, required this.createdAt, required this.reportAvailable, this.folio = '', this.doctor, this.signatureType, this.emailedAt});
  final String id;
  final String folio;
  final String status;
  final String patientId;
  final String patientName;
  final String createdAt;
  final bool reportAvailable;
  final String? doctor;
  final String? signatureType;
  final String? emailedAt;
  factory OrderSummary.fromJson(Map<String, dynamic> json, {String? patientId, String? patientName}) => OrderSummary(
        id: json['id'] as String,
        folio: json['folio'] as String? ?? '',
        status: (json['estatus'] ?? json['status'] ?? '') as String,
        patientId: (json['paciente']?['id'] ?? json['patient_id'] ?? patientId ?? '') as String,
        patientName: (json['paciente']?['nombre_completo'] ?? json['patient_name'] ?? patientName ?? '') as String,
        createdAt: (json['fecha_creacion'] ?? json['created_at'] ?? '') as String,
        reportAvailable: json['report_available'] == true,
        doctor: json['doctor'] as String?,
        signatureType: json['signature_type'] as String?,
        emailedAt: json['emailed_at'] as String?,
      );
}

class LabParameter {
  const LabParameter({required this.id, required this.name, required this.captureType, required this.required, required this.options, this.unit, this.referenceText, this.value});
  final String id;
  final String name;
  final String captureType;
  final bool required;
  final List<String> options;
  final String? unit;
  final String? referenceText;
  final String? value;
  factory LabParameter.fromJson(Map<String, dynamic> json) => LabParameter(
        id: json['id'] as String,
        name: (json['name'] ?? '') as String,
        captureType: (json['capture_type'] ?? 'texto') as String,
        required: json['required'] == true,
        options: (json['options'] as List<dynamic>? ?? []).map((item) => item.toString()).toList(),
        unit: json['unit'] as String?,
        referenceText: json['reference_text'] as String?,
        value: json['value']?.toString(),
      );
}

class OrderDetail {
  const OrderDetail({required this.id, required this.studyName, required this.status, required this.parameters});
  final String id;
  final String studyName;
  final String status;
  final List<LabParameter> parameters;
  factory OrderDetail.fromJson(Map<String, dynamic> json) => OrderDetail(
        id: json['id'] as String,
        studyName: (json['study_name'] ?? '') as String,
        status: (json['status'] ?? '') as String,
        parameters: (json['parameters'] as List<dynamic>? ?? []).map((item) => LabParameter.fromJson(Map<String, dynamic>.from(item as Map))).toList(),
      );
}

class CaptureOrder {
  const CaptureOrder({required this.summary, required this.patient, required this.details});
  final OrderSummary summary;
  final Patient patient;
  final List<OrderDetail> details;
  factory CaptureOrder.fromJson(Map<String, dynamic> json) {
    final patientJson = Map<String, dynamic>.from(json['patient'] as Map);
    final patient = Patient.fromJson({...patientJson, 'birth_date': patientJson['birth_date'] ?? '', 'phone': patientJson['phone']});
    return CaptureOrder(
      summary: OrderSummary.fromJson(json, patientId: patient.id, patientName: patient.fullName),
      patient: patient,
      details: (json['details'] as List<dynamic>? ?? []).map((item) => OrderDetail.fromJson(Map<String, dynamic>.from(item as Map))).toList(),
    );
  }
}

class NarrativeDraft {
  const NarrativeDraft({required this.patientId, required this.transcript, required this.interpretation, required this.reviewToken, this.orderId, this.detailId});
  final String patientId;
  final String? orderId;
  final String? detailId;
  final String transcript;
  final Map<String, dynamic> interpretation;
  final String reviewToken;
}

class ResultsReview {
  const ResultsReview({required this.results, required this.evaluations, required this.hasWarnings, required this.reviewToken});
  final List<Map<String, dynamic>> results;
  final List<Map<String, dynamic>> evaluations;
  final bool hasWarnings;
  final String reviewToken;
}
