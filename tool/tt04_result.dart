bool acceptsTt04DeviceResult(Map<String, dynamic> result) {
  final labs = result['results'];
  return result['task'] == 'TT-04.04' &&
      result['logout'] == true &&
      result['secure_token_removed'] == true &&
      result['revoked_token_http'] == 401 &&
      labs is List &&
      labs.length == 2 &&
      labs.every(
        (lab) =>
            lab is Map &&
            lab['consulta_propia'] == 200 &&
            lab['consulta_ajena'] == 404,
      ) &&
      labs.map((lab) => lab['laboratorio']).toSet().containsAll(['A', 'B']);
}
