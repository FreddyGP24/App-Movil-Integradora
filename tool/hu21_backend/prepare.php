<?php

require __DIR__.'/bootstrap.php';
[$app, $data] = hu21Backend();
set_exception_handler(function (Throwable $error): never {
    fwrite(STDERR, $error->getMessage()."\n"); exit(1);
});
if (is_file($data.'/lidia_saas_validation_hu21.sqlite')) {
    throw new RuntimeException('Use a new disposable database; existing data is preserved.');
}
touch($data.'/lidia_saas_validation_hu21.sqlite');
if (Illuminate\Support\Facades\Artisan::call('migrate', ['--force' => true]) !== 0
    || Illuminate\Support\Facades\Artisan::call('db:seed', [
        '--class' => Database\Seeders\SharedApiFixturesSeeder::class, '--force' => true,
    ]) !== 0) {
    throw new RuntimeException('Could not prepare HU-21 fixtures.');
}
$fixtures = json_decode(file_get_contents($app->basePath('contracts/api/v1/fixtures.json')), true, 512, JSON_THROW_ON_ERROR);
$lab = $fixtures['laboratorios'][0];
app(App\Services\TenantContext::class)->run($lab['tenant']['id'], function () use ($lab, $data) {
    $study = App\Models\EstudioTenant::findOrFail($lab['estudio']['id']);
    $text = App\Models\ParametroClinico::create(['nombre' => 'Observación ficticia HU21', 'tipo_captura' => 'texto', 'requerido' => true, 'activo' => true]);
    $selection = App\Models\ParametroClinico::create(['nombre' => 'Selección ficticia HU21', 'tipo_captura' => 'seleccion',
        'opciones' => ['Negativo', 'Positivo'], 'requerido' => false, 'activo' => true]);
    $study->parametros()->attach($text->id, ['tenant_id' => $study->tenant_id, 'orden_impresion' => 2]);
    $study->parametros()->attach($selection->id, ['tenant_id' => $study->tenant_id, 'orden_impresion' => 3]);
    $order = App\Models\OrdenClinica::create(['paciente_id' => $lab['paciente']['id'], 'sucursal_id' => $lab['sucursal']['id'], 'estatus' => 'pendiente']);
    $sample = App\Models\MuestraBiologica::create(['orden_clinica_id' => $order->id, 'codigo_barras' => 'FICTICIA-HU21-001',
        'tipo_muestra' => 'Sangre ficticia', 'recipiente' => 'Tubo ficticio HU21', 'estatus' => 'recibida']);
    $detail = App\Models\DetalleOrden::create(['orden_clinica_id' => $order->id, 'estudio_tenant_id' => $study->id,
        'muestra_id' => $sample->id, 'precio_cobrado' => 100, 'estatus' => 'pendiente']);
    file_put_contents($data.'/target.json', json_encode(['tenant' => $lab['tenant']['id'], 'actor' => $lab['usuarios'][1]['id'],
        'order' => $order->id, 'sample' => $sample->id, 'detail' => $detail->id], JSON_THROW_ON_ERROR));
}, $lab['usuarios'][1]['id']);
echo "Disposable HU-21 backend prepared; external HTTP is disabled.\n";
