<?php
if (PHP_SAPI !== 'cli') { http_response_code(404); exit(1); }
try {
    require dirname(__DIR__).'/build/tt07-20261128/runtime/bootstrap.php';
    [$app, $data] = tt07Pilot();
    $db = Illuminate\Support\Facades\DB::class;
    if (basename($db::connection()->getDatabaseName()) !== 'lidia_saas_validation_tt07.sqlite') {
        throw new RuntimeException('Dedicated TT07 copy required.');
    }
    $fixture = json_decode(file_get_contents($data.'/tt07-report-fixture.json'), true, 512, JSON_THROW_ON_ERROR);
    $attempt = $db::table('intento_compartir_reporte')->where('informe_version_id', $fixture['report'])->orderByDesc('creado_at')->first();
    if (!$attempt) { throw new RuntimeException('No physical share attempt available.'); }
    $events = $db::table('entrega_informe_evento')->where('intento_compartir_id', $attempt->id)->pluck('estado');
    $checks = [
        'latest_physical_share_cancelled' => $attempt->estado === 'cancelado',
        'physical_menu_audited' => $events->contains('menu_abierto'),
        'physical_cancel_audited' => $events->contains('cancelado'),
        'no_delivery_invented' => !$events->contains('enviado'),
    ];
    if (in_array('--logout', $argv, true)) {
        $checks['physical_share_session_revoked'] = $db::table('token_acceso')->where('id', $attempt->token_acceso_id)->whereNotNull('revocado_at')->exists();
    }
    if (in_array('--scan', $argv, true)) {
        $scan = json_decode(file_get_contents($data.'/tt07-scan-fixture.json'), true, 512, JSON_THROW_ON_ERROR);
        $checks['physical_optical_scan_audited'] = $db::table('evento_muestra')->where('tenant_id', $scan['tenant'])
            ->where('muestra_id', $scan['sample'])->where('evento', 'escaneo')->exists();
    }
    foreach ($checks as $check => $success) { echo json_encode(compact('check', 'success')).PHP_EOL; }
    exit(in_array(false, $checks, true) ? 1 : 0);
} catch (Throwable $error) {
    echo json_encode(['success' => false, 'error_class' => get_class($error)]).PHP_EOL;
    exit(1);
}
