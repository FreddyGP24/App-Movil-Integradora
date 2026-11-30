<?php

function hu25Backend(): array
{
    $root = realpath(getenv('HU25_BACKEND_ROOT') ?: '');
    if (getenv('HU25_DISPOSABLE_BACKEND') !== 'true' || ! $root
        || is_file($root.'/.env') || ! is_file($root.'/.tt04-disposable')
        || trim(file_get_contents($root.'/.tt04-disposable')) !== 'TT-04-local-only') {
        throw new RuntimeException('HU-25 requires a marked disposable backend without .env.');
    }
    $data = $root.'/storage/app/private/hu25-validation';
    if (! is_dir($data)) mkdir($data, 0700, true);
    foreach ([
        'APP_ENV' => 'testing', 'APP_DEBUG' => 'false',
        'APP_KEY' => 'base64:AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=',
        'APP_URL' => 'http://127.0.0.1:18025',
        'DB_CONNECTION' => 'sqlite', 'DB_DATABASE' => $data.'/hu25-acceptance.sqlite',
        'DB_URL' => '', 'CATALOGO_AUTO_PROVISION' => 'false',
        'SESSION_DRIVER' => 'file', 'CACHE_STORE' => 'file',
        'QUEUE_CONNECTION' => 'database', 'MAIL_MAILER' => 'array',
        'HU25_API_ACCEPTANCE' => '1',
    ] as $name => $value) {
        putenv($name.'='.$value);
        $_ENV[$name] = $_SERVER[$name] = $value;
    }
    require $root.'/vendor/autoload.php';
    $app = require $root.'/bootstrap/app.php';
    $app->make(Illuminate\Contracts\Console\Kernel::class)->bootstrap();
    $app['config']->set('cache.stores.file.path', $data.'/cache');
    $app['config']->set('session.files', $data.'/sessions');
    $app['config']->set('logging.channels.single.path', $data.'/laravel.log');
    foreach (['cache', 'sessions'] as $directory) {
        if (! is_dir($data.'/'.$directory)) mkdir($data.'/'.$directory, 0700, true);
    }
    return [$app, $data];
}
