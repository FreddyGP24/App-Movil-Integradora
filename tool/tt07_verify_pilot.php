<?php

// Read-only verification of TT-07 actions in the existing fictional local pilot.
if (PHP_SAPI !== 'cli') { http_response_code(404); exit(1); }
try {
    require dirname(__DIR__).'/build/hu21-pilot/bootstrap.php';
    [$app, $data] = hu21Pilot();
    $db = Illuminate\Support\Facades\DB::class;
    if ($db::getDriverName() !== 'sqlite'
        || basename($db::connection()->getDatabaseName()) !== 'lidia_saas_validation_hu21_pilot.sqlite') {
        throw new RuntimeException('Fictional pilot required.');
    }
    $targets = json_decode(file_get_contents($data.'/targets.json'), true, 512, JSON_THROW_ON_ERROR);
    $target = collect($targets)->firstWhere('code', 'FICTICIA-HU21-005');
    if (!$target) { throw new RuntimeException('Missing fictional target.'); }
    $executions = $db::table('ejecucion_ia')->where('tenant_id', $target['tenant'])->where('orden_clinica_id', $target['order'])->get();
    if ($executions->count() !== 1) { throw new RuntimeException('Expected one execution.'); }
    $execution = $executions->first();
    $proposals = $db::table('propuesta_ia')->where('tenant_id', $target['tenant'])->where('ejecucion_id', $execution->id)->get();
    $reviews = $db::table('revision_propuesta_ia')->where('tenant_id', $target['tenant'])->where('ejecucion_id', $execution->id)->get();
    $draft = $db::table('borrador_resultados')->where('tenant_id', $target['tenant'])->where('orden_clinica_id', $target['order'])->first();
    $values = $draft ? json_decode($draft->datos, true, 512, JSON_THROW_ON_ERROR) : [];
    $checks = [
        'single_real_ai_execution_completed' => $execution->estado === 'completado',
        'three_proposals' => $proposals->count() === 3,
        'one_explicit_human_review' => $reviews->count() === 1 && $reviews->first()->revisado_por === $draft?->guardado_por,
        'accepted_rejected_pending' => $proposals->pluck('decision')->sort()->values()->all() === ['aceptada', 'pendiente', 'rechazada'],
        'reviewed_80_persisted' => $proposals->contains(fn ($p) => $p->decision === 'aceptada' && $p->valor_confirmado === '80')
            && in_array('80', Illuminate\Support\Arr::flatten($values), true),
        'draft_revision_two' => (int) $draft?->revision === 2,
        'no_published_results' => $db::table('resultado_estudio')->where('tenant_id', $target['tenant'])->count() === 0,
        'no_signatures' => $db::table('firma_digital')->where('tenant_id', $target['tenant'])->count() === 0,
        'no_released_reports' => $db::table('informe_clinico_version')->where('tenant_id', $target['tenant'])->count() === 0,
    ];
    foreach ($checks as $check => $success) {
        echo json_encode(compact('check', 'success'), JSON_THROW_ON_ERROR).PHP_EOL;
    }
    exit(in_array(false, $checks, true) ? 1 : 0);
} catch (Throwable $error) {
    echo json_encode(['success' => false, 'error_class' => get_class($error)]).PHP_EOL;
    exit(1);
}
