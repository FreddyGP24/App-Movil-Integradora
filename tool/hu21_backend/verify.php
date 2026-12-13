<?php

require __DIR__.'/bootstrap.php';
[$app, $data] = hu21Backend();
set_exception_handler(function (Throwable $error): never {
    fwrite(STDERR, $error->getMessage()."\n"); exit(1);
});
$target = json_decode(file_get_contents($data.'/target.json'), true, 512, JSON_THROW_ON_ERROR);
$actor = App\Models\Usuario::withoutGlobalScopes()->findOrFail($target['actor']);
Illuminate\Support\Facades\Auth::guard('web')->setUser($actor);
request()->setLaravelSession(app('session')->driver()); request()->setUserResolver(fn () => $actor);
app('view')->share('errors', new Illuminate\Support\ViewErrorBag);
app(App\Services\TenantContext::class)->run($target['tenant'], function () use ($target, $actor) {
    $db = Illuminate\Support\Facades\DB::class;
    $execution = $db::table('ejecucion_ia')->where('orden_clinica_id', $target['order'])->get();
    $reviews = $db::table('revision_propuesta_ia')->where('orden_clinica_id', $target['order'])->get();
    if ($execution->count() !== 1 || $reviews->count() !== 1 || (int) $execution[0]->revision_propuestas !== 1) {
        throw new RuntimeException('Retries duplicated an execution or review.');
    }
    $review = $reviews[0];
    $events = collect(json_decode($review->decisiones, true, 512, JSON_THROW_ON_ERROR));
    if ($review->revisado_por !== $actor->id || ! $review->revisado_at
        || (int) $review->revision_borrador !== 1
        || $events->pluck('procedencia')->all() !== ['ia_corregida']
        || array_column(json_decode($execution[0]->parametros_snapshot, true, 512, JSON_THROW_ON_ERROR), 'tipo_captura') !== ['numero']) {
        throw new RuntimeException('Human review, provenance or revision differs.');
    }
    $html = app(App\Http\Controllers\AiProposalReviewController::class)
        ->edit(request(), $target['order'], $execution[0]->id)->getContent();
    if (! str_contains($html, '85') || ! str_contains($html, 'valor_confirmado') || ! str_contains($html, $actor->id)) {
        throw new RuntimeException('The web review does not expose the mobile value and provenance.');
    }
    $capture = app(App\Http\Controllers\CapturaResultadosController::class)->edit($target['order'])->render();
    $dom = new DOMDocument; @$dom->loadHTML('<?xml encoding="UTF-8">'.$capture);
    $xpath = new DOMXPath($dom);
    $number = $events->firstWhere('decision', 'aceptada')['parametro_id'];
    $name = 'resultados['.$target['detail'].']['.$number.']';
    if ($xpath->query('//input[@name="'.$name.'" and @value="85"]')->length !== 1) {
        throw new RuntimeException('The web capture form differs from the mobile result.');
    }
    foreach (['resultado_estudio', 'firma_digital', 'informe_clinico_version', 'archivo_clinico'] as $table) {
        if ($db::table($table)->count() !== 0) throw new RuntimeException('Unexpected released results or report.');
    }
    if ($db::table('jobs')->count() !== 0 || App\Models\OrdenClinica::findOrFail($target['order'])->estatus->value !== 'pendiente') {
        throw new RuntimeException('Worker did not finish or order was completed.');
    }
}, $actor->id);
echo "HU-21: web and mobile value, human author, IA provenance, single receipt and unpublished order verified.\n";
