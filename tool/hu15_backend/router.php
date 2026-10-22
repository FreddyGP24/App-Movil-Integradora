<?php

if (($_SERVER['REMOTE_ADDR'] ?? '') !== '127.0.0.1'
    || ($_SERVER['HTTP_HOST'] ?? '') !== '127.0.0.1:18065') {
    http_response_code(403);
    exit;
}
require __DIR__.'/bootstrap.php';
[$app] = hu15Backend();
Illuminate\Support\Facades\Http::preventStrayRequests();
$kernel = $app->make(Illuminate\Contracts\Http\Kernel::class);
$request = Illuminate\Http\Request::capture();
$response = $kernel->handle($request);
$response->send();
$kernel->terminate($request, $response);
