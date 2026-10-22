<?php

if (($_SERVER['REMOTE_ADDR'] ?? '') !== '127.0.0.1'
    || ($_SERVER['HTTP_HOST'] ?? '') !== '127.0.0.1:18066') {
    http_response_code(403);
    exit;
}
require __DIR__.'/bootstrap.php';
[$app, $data] = hu06Backend();
$fixture = json_decode(file_get_contents($data.'/fixture.json'), true);
Illuminate\Support\Facades\Http::preventStrayRequests();
Illuminate\Support\Facades\Http::fake([
    'https://www.googleapis.com/oauth2/v3/certs' => Illuminate\Support\Facades\Http::response($fixture['jwks'], 200, ['Cache-Control' => 'public, max-age=600']),
]);
Illuminate\Support\Facades\Mail::fake();
$kernel = $app->make(Illuminate\Contracts\Http\Kernel::class);
$request = Illuminate\Http\Request::capture();
$response = $kernel->handle($request);
$sent = Illuminate\Support\Facades\Mail::sent(App\Mail\PasswordRecoveryMail::class);
if ($sent->isNotEmpty()) {
    $path = $data.'/mail.json';
    $messages = is_file($path) ? json_decode(file_get_contents($path), true) : [];
    foreach ($sent as $mail) {
        $messages[] = ['to' => $mail->to, 'url' => $mail->resetUrl, 'html' => $mail->render()];
    }
    file_put_contents($path, json_encode($messages));
}
$response->send();
$kernel->terminate($request, $response);
