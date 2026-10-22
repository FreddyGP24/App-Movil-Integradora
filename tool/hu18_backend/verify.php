<?php

require __DIR__.'/bootstrap.php';
[$app, $data] = hu18Backend();
set_exception_handler(function (Throwable $error): never {
    fwrite(STDERR, $error->getMessage()."\n");
    exit(1);
});
Illuminate\Support\Facades\Http::preventStrayRequests();
$target = json_decode(file_get_contents($data.'/target.json'), true, 512, JSON_THROW_ON_ERROR);
$tenant = '10000000-0000-4000-8000-000000000100';
$actor = App\Models\Usuario::withoutGlobalScopes()->findOrFail('10000000-0000-4000-8000-000000000103');
Illuminate\Support\Facades\Auth::guard('web')->setUser($actor);
request()->setLaravelSession(app('session')->driver());
request()->setUserResolver(fn () => $actor);
app('view')->share('errors', new Illuminate\Support\ViewErrorBag);
app(App\Services\TenantContext::class)->run($tenant, function () use ($target, $actor) {
    $record = Illuminate\Support\Facades\DB::table('borrador_resultados')->where('orden_clinica_id', $target['order'])->first();
    if (! $record || $record->guardado_por !== $actor->id || (int) $record->revision !== 2) {
        throw new RuntimeException('Draft author or revision differs.');
    }
    $values = json_decode($record->datos, true, 512, JSON_THROW_ON_ERROR)[$target['detail']];
    if ($values[$target['number']] !== '80.50' || $values[$target['text']] !== 'Capturado desde móvil HU18'
        || $values[$target['selection']] !== 'Negativo') {
        throw new RuntimeException('Persisted values differ from mobile.');
    }
    $html = app(App\Http\Controllers\CapturaResultadosController::class)->edit($target['order'])->render();
    $dom = new DOMDocument;
    @$dom->loadHTML('<?xml encoding="UTF-8">'.$html);
    $xpath = new DOMXPath($dom);
    $numberName = 'resultados['.$target['detail'].']['.$target['number'].']';
    $textName = 'resultados['.$target['detail'].']['.$target['text'].']';
    $selectionName = 'resultados['.$target['detail'].']['.$target['selection'].']';
    if ($xpath->query('//input[@name="'.$numberName.'" and @value="80.50"]')->length !== 1
        || $xpath->query('//input[@name="'.$textName.'" and @value="Capturado desde móvil HU18"]')->length !== 1
        || $xpath->query('//select[@name="'.$selectionName.'"]/option[@value="Negativo" and @selected]')->length !== 1) {
        throw new RuntimeException('Web form differs from the mobile draft.');
    }
    foreach (['resultado_estudio', 'firma_digital', 'informe_clinico_version', 'archivo_clinico'] as $table) {
        if (Illuminate\Support\Facades\DB::table($table)->count() !== 0) throw new RuntimeException('Saving released clinical data.');
    }
    if (Illuminate\Support\Facades\DB::table('solicitud_borrador_resultados')->where('orden_clinica_id', $target['order'])->count() !== 2
        || App\Models\OrdenClinica::findOrFail($target['order'])->estatus->value !== 'pendiente') {
        throw new RuntimeException('Retry duplicated a write or completed the order.');
    }
}, $actor->id);
echo "HU-18: web values, mobile values, author, revision, receipts and unpublished state match.\n";
