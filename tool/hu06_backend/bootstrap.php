<?php

// Only for a disposable exported backend, never a development checkout.
function hu06Backend(): array
{
    $root = realpath(getenv('HU06_BACKEND_ROOT') ?: '');
    if (getenv('HU06_DISPOSABLE_BACKEND') !== 'true' || ! $root
        || is_file($root.'/.env') || ! is_file($root.'/.hu06-disposable')
        || trim(file_get_contents($root.'/.hu06-disposable')) !== 'HU-06-local-only') {
        throw new RuntimeException('HU-06 requires a marked disposable backend without .env.');
    }
    $data = $root.'/storage/app/private/hu06-validation';
    if (! is_dir($data)) mkdir($data, 0700, true);
    chdir($data);
    foreach ([
        'APP_ENV' => 'testing', 'APP_DEBUG' => 'false',
        'APP_KEY' => 'base64:AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=',
        'APP_URL' => 'http://127.0.0.1:18066',
        'DB_CONNECTION' => 'sqlite', 'DB_DATABASE' => 'lidia_saas_validation_hu06.sqlite',
        'DB_URL' => '', 'CATALOGO_AUTO_PROVISION' => 'false',
        'SESSION_DRIVER' => 'file', 'CACHE_STORE' => 'file', 'QUEUE_CONNECTION' => 'sync',
    ] as $name => $value) {
        putenv($name.'='.$value);
        $_ENV[$name] = $_SERVER[$name] = $value;
    }
    require $root.'/vendor/autoload.php';
    $app = require $root.'/bootstrap/app.php';
    $app->make(Illuminate\Contracts\Console\Kernel::class)->bootstrap();
    $app['config']->set('database.connections.sqlite.database', 'lidia_saas_validation_hu06.sqlite');
    $app['config']->set('cache.stores.file.path', $data.'/cache');
    $app['config']->set('session.files', $data.'/sessions');
    $app['config']->set('logging.default', 'single');
    $app['config']->set('logging.channels.single.path', $data.'/laravel.log');
    $app['config']->set('password_recovery.url', 'http://127.0.0.1:18066');
    $app['config']->set('password_recovery.mailer', 'smtp');
    $app['config']->set('mail.mailers.smtp.transport', 'smtp');
    $app['config']->set('services.google.mobile_client_id', 'web-fixture.apps.googleusercontent.com');
    $app['config']->set('services.google.mobile_presenters', ['android-fixture.apps.googleusercontent.com']);
    foreach (['cache', 'sessions'] as $directory) {
        if (! is_dir($data.'/'.$directory)) mkdir($data.'/'.$directory, 0700, true);
    }
    return [$app, $data];
}
