<?php

if (($_SERVER['REMOTE_ADDR'] ?? '') !== '127.0.0.1'
    || ($_SERVER['HTTP_HOST'] ?? '') !== '127.0.0.1:18081') {
    http_response_code(403); exit;
}
require __DIR__.'/bootstrap.php';
[$app] = hu21Backend();
if (parse_url($_SERVER['REQUEST_URI'], PHP_URL_PATH) === '/__hu21/worker' && $_SERVER['REQUEST_METHOD'] === 'POST') {
    $job = Illuminate\Support\Facades\Queue::connection('database')->pop('ia');
    if (! $job) { http_response_code(409); exit; }
    $job->fire();
    if (! $job->isReleased() && ! $job->isDeleted()) $job->delete();
    header('Content-Type: application/json'); echo '{"fixture_worker":"done"}'; exit;
}
$kernel = $app->make(Illuminate\Contracts\Http\Kernel::class);
$request = Illuminate\Http\Request::capture();
$response = $kernel->handle($request);
$response->send();
$kernel->terminate($request, $response);
