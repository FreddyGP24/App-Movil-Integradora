<?php

/** Isolated, explicitly marked checkout; never loads the user's .env. */
function hu21Backend(): array
{
    $root = realpath(getenv('HU21_BACKEND_ROOT') ?: '');
    if (getenv('HU21_DISPOSABLE_BACKEND') !== 'true' || ! $root
        || is_file($root.'/.env') || ! is_file($root.'/.hu21-disposable')
        || trim(file_get_contents($root.'/.hu21-disposable')) !== 'HU-21-local-only') {
        throw new RuntimeException('HU-21 requires a marked disposable backend without .env.');
    }
    $data = $root.'/storage/app/private/hu21-validation-v2';
    foreach ([$data, $data.'/cache', $data.'/sessions', $data.'/images', $root.'/bootstrap/cache', $root.'/storage/framework/views'] as $directory) {
        if (! is_dir($directory)) mkdir($directory, 0700, true);
    }
    chdir($data);
    foreach ([
        'APP_ENV' => 'testing', 'APP_DEBUG' => 'false',
        'APP_KEY' => 'base64:AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=',
        'APP_URL' => 'http://127.0.0.1:18081', 'DB_CONNECTION' => 'sqlite',
        'DB_DATABASE' => 'lidia_saas_validation_hu21.sqlite', 'DB_URL' => '',
        'CATALOGO_AUTO_PROVISION' => 'false', 'SESSION_DRIVER' => 'file',
        'CACHE_STORE' => 'file', 'QUEUE_CONNECTION' => 'database',
        'OPENAI_API_KEY' => '',
    ] as $name => $value) {
        putenv($name.'='.$value); $_ENV[$name] = $_SERVER[$name] = $value;
    }
    require $root.'/vendor/autoload.php';
    $app = require $root.'/bootstrap/app.php';
    $app->make(Illuminate\Contracts\Console\Kernel::class)->bootstrap();
    config(['cache.stores.file.path' => $data.'/cache', 'session.files' => $data.'/sessions',
        'logging.default' => 'single', 'logging.channels.single.path' => $data.'/laravel.log',
        'filesystems.disks.local.root' => $data.'/images',
        'services.openai.api_key' => 'sk-hu21-fake-never-network']);
    Illuminate\Support\Facades\Http::preventStrayRequests();
    Illuminate\Support\Facades\Http::fake(function ($request) {
        if ($request->url() !== 'https://api.openai.com/v1/responses') {
            throw new RuntimeException('Unexpected fixture HTTP request.');
        }
        $input = $request->data()['input'][1]['content'][0]['text'];
        $parameters = json_decode(substr($input, strlen('Campos permitidos: ')), true, 512, JSON_THROW_ON_ERROR);
        $rows = [];
        foreach ($parameters as $parameter) {
            $number = $parameter['tipo'] === 'numero';
            $rows[] = ['campo_id' => $parameter['campo_id'], 'estado' => $number ? 'legible' : 'ausente',
                'analito' => $number ? $parameter['nombre'] : null,
                'texto_leido' => $number ? $parameter['nombre'].' 80 mg/dL' : null, 'valor' => $number ? '80' : null,
                'unidad' => $number ? 'mg/dL' : null, 'motivo' => $number ? null : 'DATO_AUSENTE'];
        }
        return Illuminate\Support\Facades\Http::response(['id' => 'resp_hu21_fixture', 'status' => 'completed',
            'usage' => ['input_tokens' => 50, 'output_tokens' => 20],
            'output' => [['content' => [['type' => 'output_text', 'text' => json_encode([
                'campos' => $rows, 'lectura' => 'resultados',
                'equipo' => ['tipo' => 'panel', 'marca' => null, 'modelo' => null],
            ])]]]]]);
    });
    return [$app, $data];
}
