<?php
if (PHP_SAPI !== 'cli') { http_response_code(404); exit(1); }
try {
    require dirname(__DIR__).'/build/tt07-20261128/runtime/bootstrap.php';
    [$app, $data] = tt07Pilot();
    if (basename(Illuminate\Support\Facades\DB::connection()->getDatabaseName()) !== 'lidia_saas_validation_tt07.sqlite') {
        throw new RuntimeException('Dedicated TT07 database required.');
    }
    $file = $data.'/tt07-scan-fixture.json';
    if (is_file($file)) {
        $sample = json_decode(file_get_contents($file), true, 512, JSON_THROW_ON_ERROR);
    } else {
        $target = json_decode(file_get_contents($data.'/tt07-report-fixture.json'), true, 512, JSON_THROW_ON_ERROR);
        $actor = App\Models\Usuario::withoutGlobalScopes()->where('tenant_id', $target['tenant'])->where('correo', 'tt07@example.test')->firstOrFail();
        $sample = app(App\Services\TenantContext::class)->run($actor->tenant_id, function () use ($target, $actor) {
            $original = App\Models\OrdenClinica::with('detalles')->findOrFail($target['order']);
            $order = Tests\Support\SamplePreparationFixture::create($actor, $original->paciente_id, $original->detalles->first()->estudio_tenant_id, 1);
            $service = app(App\Services\SamplePreparationService::class);
            $proposal = $service->proposal($order->id, $actor);
            $confirmed = $service->confirm($order->id, [
                'confirmacion_token' => $proposal['confirmacion_token'], 'compatibilidad_confirmada' => true,
                'distribucion' => collect($proposal['estudios'])->values()->map(fn ($s, $i) => ['detalle_id' => $s['detalle_id'], 'grupo' => $i + 1])->all(),
            ], $actor);
            $result = $confirmed['data']['muestras'][0];
            return ['code' => $result['codigo'], 'sample' => $result['id'], 'order' => $order->id, 'tenant' => $actor->tenant_id];
        }, $actor->id);
        file_put_contents($file, json_encode($sample, JSON_PRETTY_PRINT | JSON_THROW_ON_ERROR));
    }
    $barcode = (new Picqer\Barcode\Types\TypeCode128)->getBarcode($sample['code']);
    $renderer = new Picqer\Barcode\Renderers\PngRenderer;
    $bars = imagecreatefromstring($renderer->render($barcode, $barcode->getWidth() * 3, 160));
    $image = imagecreatetruecolor(imagesx($bars) + 100, 260);
    $white = imagecolorallocate($image, 255, 255, 255);
    imagefill($image, 0, 0, $white);
    imagecopy($image, $bars, 50, 40, 0, 0, imagesx($bars), imagesy($bars));
    imagestring($image, 4, 50, 218, 'TT-07 FICTICIA: '.$sample['code'], imagecolorallocate($image, 0, 0, 0));
    imagepng($image, dirname(__DIR__).'/docs/evidence/tt07-2026-11-28/etiqueta-ficticia.png');
    echo json_encode(['fictional_scan_fixture' => true, 'code' => $sample['code'], 'barcode_png' => true]).PHP_EOL;
} catch (Throwable $error) {
    echo json_encode(['success' => false, 'error_class' => get_class($error)]).PHP_EOL;
    exit(1);
}
