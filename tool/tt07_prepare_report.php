<?php

// Create only a dedicated fictional PDF fixture in the explicitly isolated TT-07 copy.
if (PHP_SAPI !== 'cli') { http_response_code(404); exit(1); }
try {
    $runtime = dirname(__DIR__).'/build/tt07-20261128/runtime';
    require $runtime.'/bootstrap.php';
    [$app, $data] = tt07Pilot();
    if (Illuminate\Support\Facades\DB::getDriverName() !== 'sqlite'
        || basename(Illuminate\Support\Facades\DB::connection()->getDatabaseName()) !== 'lidia_saas_validation_tt07.sqlite') {
        throw new RuntimeException('Dedicated TT-07 copy required.');
    }
    $target = $data.'/tt07-report-fixture.json';
    if (is_file($target)) { echo "TT07 fictional report fixture already prepared.\n"; exit(0); }
    Illuminate\Support\Facades\Queue::fake();
    $factory = new class {
        use Tests\Support\CreatesLaboratory;
        public function create(): array { return $this->laboratory('TT07'); }
    };
    $lab = $factory->create();
    app(App\Services\LegacyAccountMigrator::class)->run();
    $owner = App\Models\CuentaGlobal::create(['nombre' => 'Dueno ficticio TT07', 'correo' => 'tt07-owner@example.test', 'activo' => true]);
    Illuminate\Support\Facades\DB::table('licencia_laboratorio')->insert([
        'id' => (string) Illuminate\Support\Str::uuid(), 'tenant_id' => $lab['tenant']->id,
        'sucursal_id' => $lab['branch']->id, 'dueno_id' => $owner->id,
        'estado' => 'activo', 'created_at' => now(), 'updated_at' => now(),
    ]);
    app(App\Services\TenantContext::class)->run($lab['tenant']->id, function () use ($lab, $target) {
        $version = app(App\Services\ClinicalRecordService::class)->release($lab['order'], $lab['user']);
        (new App\Jobs\GenerateReportPdfJob($lab['order']->id, $lab['tenant']->id, $version->id))->handle();
        $pdf = Illuminate\Support\Facades\Storage::disk('local')->get($version->storagePath());
        if (!str_starts_with($pdf, '%PDF-')) { throw new RuntimeException('Invalid PDF fixture.'); }
        file_put_contents($target, json_encode([
            'tenant' => $lab['tenant']->id, 'order' => $lab['order']->id,
            'report' => $version->id, 'pdf_sha256' => hash('sha256', $pdf),
        ], JSON_PRETTY_PRINT | JSON_THROW_ON_ERROR));
        echo json_encode(['fictional_report_prepared' => true, 'valid_pdf_header' => true]).PHP_EOL;
    });
} catch (Throwable $error) {
    echo json_encode(['success' => false, 'error_class' => get_class($error)]).PHP_EOL;
    exit(1);
}
