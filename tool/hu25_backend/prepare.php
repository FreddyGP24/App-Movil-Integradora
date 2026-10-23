<?php

require __DIR__.'/bootstrap.php';
[$app, $data] = hu25Backend();
if (is_file($data.'/hu25-acceptance.sqlite')) {
    throw new RuntimeException('Use a new disposable database; existing data is preserved.');
}
touch($data.'/hu25-acceptance.sqlite');
if (Illuminate\Support\Facades\Artisan::call('migrate', ['--force' => true]) !== 0) {
    throw new RuntimeException('Could not prepare disposable HU-25 database.');
}
require $app->basePath('tools/hu25-acceptance-fixture.php');
