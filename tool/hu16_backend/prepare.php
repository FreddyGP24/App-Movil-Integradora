<?php

require __DIR__.'/bootstrap.php';
[$app, $data] = hu16Backend();
if (is_file($data.'/lidia_saas_validation_hu16.sqlite')) {
    throw new RuntimeException('Use a new disposable database; existing data is preserved.');
}
touch($data.'/lidia_saas_validation_hu16.sqlite');
if (Illuminate\Support\Facades\Artisan::call('migrate', ['--force' => true]) !== 0
    || Illuminate\Support\Facades\Artisan::call('db:seed', [
        '--class' => Database\Seeders\SharedApiFixturesSeeder::class, '--force' => true,
    ]) !== 0) {
    throw new RuntimeException('Could not prepare disposable HU-16 fixtures.');
}
// Preserve the explicitly fictitious legacy definitions before scanning.
$fixtures = json_decode(file_get_contents($app->basePath('contracts/api/v1/fixtures.json')), true, 512, JSON_THROW_ON_ERROR);
foreach ($fixtures['laboratorios'] as $lab) {
    app(App\Services\TenantContext::class)->run($lab['tenant']['id'], function () use ($lab) {
        App\Data\OrderSummary::from(App\Models\OrdenClinica::findOrFail($lab['orden']['id']));
    }, $lab['usuarios'][1]['id']);
}
echo "Disposable HU-16 SQLite backend prepared.\n";
