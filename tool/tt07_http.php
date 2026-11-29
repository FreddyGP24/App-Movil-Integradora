<?php

if (PHP_SAPI !== 'cli') { http_response_code(404); exit(1); }
$session = null;
function tt07Check(string $check, bool $success, ?int $status = null): void {
    echo json_encode(compact('check', 'success', 'status'), JSON_THROW_ON_ERROR).PHP_EOL;
    if (!$success) { throw new RuntimeException('Acceptance check failed.'); }
}
try {
    require dirname(__DIR__).'/build/tt07-20261128/runtime/bootstrap.php';
    [$app, $data] = tt07Pilot();
    if (basename(Illuminate\Support\Facades\DB::connection()->getDatabaseName()) !== 'lidia_saas_validation_tt07.sqlite') {
        throw new RuntimeException('Dedicated TT07 database required.');
    }
    $target = json_decode(file_get_contents($data.'/tt07-report-fixture.json'), true, 512, JSON_THROW_ON_ERROR);
    $base = 'http://127.0.0.1:19007';
    $http = Illuminate\Support\Facades\Http::acceptJson()->timeout(30);
    $catalog = $base.'/api/v1/ordenes/'.$target['order'].'/reportes';
    $anonymous = $http->get($catalog);
    tt07Check('anonymous_catalog_rejected', $anonymous->status() === 401, $anonymous->status());
    $login = $http->post($base.'/api/v1/auth/login', ['correo' => 'tt07@example.test', 'password' => 'Prueba-ficticia-123', 'dispositivo' => 'TT07 QA ficticia']);
    tt07Check('fictional_login', $login->successful(), $login->status());
    $session = $login->json('data.token');
    $selection = $http->withToken($session)->post($base.'/api/v1/auth/tenant', ['tenant_id' => $target['tenant']]);
    tt07Check('select_own_tenant', $selection->successful(), $selection->status());
    $session = $selection->json('data.token');
    $api = $http->withToken($session);
    $list = $api->get($catalog);
    tt07Check('report_catalog_available', $list->status() === 200 && $list->json('data.estado') === 'disponible', $list->status());
    $pdf = $api->get($base.'/api/v1/reportes/'.$target['report'].'/pdf');
    tt07Check('pdf_matches_registered_hash', $pdf->status() === 200 && str_starts_with($pdf->body(), '%PDF-')
        && hash('sha256', $pdf->body()) === $target['pdf_sha256'], $pdf->status());
    $other = Illuminate\Support\Facades\DB::table('orden_clinica')->where('tenant_id', '!=', $target['tenant'])->value('id');
    $foreign = $api->get($base.'/api/v1/ordenes/'.$other);
    tt07Check('foreign_order_rejected', $other !== null && $foreign->status() === 404, $foreign->status());
    $shareBase = $base.'/api/v1/reportes/'.$target['report'].'/compartir';
    $share = $api->post($shareBase, ['canal' => 'sistema', 'sha256' => $target['pdf_sha256']]);
    tt07Check('share_attempt_created', $share->status() === 201, $share->status());
    $shareId = $share->json('data.intento_id');
    $menu = $api->post($shareBase.'/'.$shareId, ['accion' => 'menu_abierto']);
    tt07Check('menu_does_not_confirm_delivery', $menu->successful() && $menu->json('data.entrega_confirmada') === false, $menu->status());
    $cancel = $api->post($shareBase.'/'.$shareId, ['accion' => 'cancelado']);
    tt07Check('share_cancelled', $cancel->successful(), $cancel->status());
    $logout = $api->post($base.'/api/v1/auth/logout');
    tt07Check('logout', $logout->successful(), $logout->status());
    $replay = $api->get($base.'/api/v1/auth/me');
    tt07Check('revoked_token_rejected', $replay->status() === 401, $replay->status());
    $session = null;
} catch (Throwable $error) {
    echo json_encode(['success' => false, 'error_class' => get_class($error)]).PHP_EOL;
    exit(1);
} finally {
    if ($session && isset($http, $base)) { $http->withToken($session)->post($base.'/api/v1/auth/logout'); }
}
