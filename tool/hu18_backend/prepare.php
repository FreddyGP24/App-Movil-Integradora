<?php

require __DIR__.'/bootstrap.php';
[$app, $data] = hu18Backend();
if (is_file($data.'/lidia_saas_validation_hu18.sqlite')) {
    throw new RuntimeException('Use a new disposable database; existing data is preserved.');
}
touch($data.'/lidia_saas_validation_hu18.sqlite');
if (Illuminate\Support\Facades\Artisan::call('migrate', ['--force' => true]) !== 0
    || Illuminate\Support\Facades\Artisan::call('db:seed', [
        '--class' => Database\Seeders\SharedApiFixturesSeeder::class, '--force' => true,
    ]) !== 0) {
    throw new RuntimeException('Could not prepare disposable HU-18 fixtures.');
}
$fixtures = json_decode(file_get_contents($app->basePath('contracts/api/v1/fixtures.json')), true, 512, JSON_THROW_ON_ERROR);
$lab = $fixtures['laboratorios'][0];
app(App\Services\TenantContext::class)->run($lab['tenant']['id'], function () use ($lab, $data) {
    $study = App\Models\EstudioTenant::findOrFail($lab['estudio']['id']);
    $text = App\Models\ParametroClinico::create(['nombre' => 'Observación ficticia HU18', 'tipo_captura' => 'texto', 'requerido' => true, 'activo' => true]);
    $selection = App\Models\ParametroClinico::create(['nombre' => 'Selección ficticia HU18', 'tipo_captura' => 'seleccion',
        'opciones' => ['Negativo', 'Positivo'], 'requerido' => false, 'activo' => true]);
    $study->parametros()->attach($text->id, ['tenant_id' => $study->tenant_id, 'orden_impresion' => 2]);
    $study->parametros()->attach($selection->id, ['tenant_id' => $study->tenant_id, 'orden_impresion' => 3]);
    App\Models\ValorReferencia::create(['parametro_id' => $lab['parametro']['id'], 'genero_aplica' => 'Ambos',
        'edad_min_dias' => 0, 'edad_max_dias' => 43800, 'valor_min' => 70, 'valor_max' => 100, 'texto_referencia' => '70 a 100']);
    $order = App\Models\OrdenClinica::create(['paciente_id' => $lab['paciente']['id'], 'sucursal_id' => $lab['sucursal']['id'], 'estatus' => 'pendiente']);
    $sample = App\Models\MuestraBiologica::create(['orden_clinica_id' => $order->id, 'codigo_barras' => 'FICTICIA-HU18-001',
        'tipo_muestra' => 'Sangre ficticia', 'recipiente' => 'Tubo ficticio HU18', 'estatus' => 'recibida', 'fecha_recoleccion' => null]);
    $detail = App\Models\DetalleOrden::create(['orden_clinica_id' => $order->id, 'estudio_tenant_id' => $study->id,
        'muestra_id' => $sample->id, 'precio_cobrado' => 100, 'estatus' => 'pendiente']);
    file_put_contents($data.'/target.json', json_encode(['order' => $order->id, 'sample' => $sample->id, 'detail' => $detail->id,
        'number' => $lab['parametro']['id'], 'text' => $text->id, 'selection' => $selection->id], JSON_THROW_ON_ERROR));
}, $lab['usuarios'][1]['id']);
echo "Disposable HU-18 SQLite backend prepared.\n";
