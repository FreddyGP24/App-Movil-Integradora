<?php

require __DIR__.'/bootstrap.php';
[$app, $data] = hu15Backend();
if (is_file($data.'/lidia_saas_validation_hu15.sqlite')) {
    throw new RuntimeException('Use a new disposable database; existing data is preserved.');
}
touch($data.'/lidia_saas_validation_hu15.sqlite');
if (Illuminate\Support\Facades\Artisan::call('migrate', ['--force' => true]) !== 0
    || Illuminate\Support\Facades\Artisan::call('db:seed', [
        '--class' => Database\Seeders\SharedApiFixturesSeeder::class, '--force' => true,
    ]) !== 0) {
    throw new RuntimeException('Could not prepare disposable HU-15 fixtures.');
}
echo "Disposable HU-15 SQLite backend prepared.\n";
