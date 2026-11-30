param(
    [string]$CredentialPath = 'build/tt07-20261128/railway-credential.dpapi',
    [ValidateSet('https://labflow-saas-production.up.railway.app/api/v1')]
    [string]$BaseUrl = 'https://labflow-saas-production.up.railway.app/api/v1',
    [switch]$Clinical,
    [switch]$CreateFictionalCase,
    [switch]$PreviewFictionalCase,
    [switch]$PrepareCaseSamples,
    [switch]$PrepareExistingCase,
    [switch]$VerifyCaseReadOnly,
    [int]$ExpectedRevision = -1,
    [string]$ExpectedValue
)
$ErrorActionPreference = 'Stop'
$tt07Token = $null
$tt07Failed = $false
$tt07Handler = [System.Net.Http.HttpClientHandler]::new()
$tt07Handler.AllowAutoRedirect = $false
$tt07Client = [System.Net.Http.HttpClient]::new($tt07Handler)
$tt07Client.Timeout = [TimeSpan]::FromSeconds(30)
function Request-TT07([string]$Method, [string]$Path, $Body = $null, [string]$Token, [string]$TenantHeader, [string]$IdempotencyKey) {
    $request = [System.Net.Http.HttpRequestMessage]::new([System.Net.Http.HttpMethod]::new($Method), $BaseUrl + $Path)
    $request.Headers.Accept.ParseAdd('application/json')
    if ($Token) { $request.Headers.Authorization = [System.Net.Http.Headers.AuthenticationHeaderValue]::new('Bearer',$Token) }
    if ($TenantHeader) { $request.Headers.Add('X-Tenant-Id',$TenantHeader) }
    if ($IdempotencyKey) { $request.Headers.Add('Idempotency-Key',$IdempotencyKey) }
    if ($null -ne $Body) { $request.Content = [System.Net.Http.StringContent]::new(($Body | ConvertTo-Json -Compress -Depth 8), [Text.Encoding]::UTF8, 'application/json') }
    try {
        $response = $tt07Client.SendAsync($request).GetAwaiter().GetResult()
        try {
            $bytes = $response.Content.ReadAsByteArrayAsync().GetAwaiter().GetResult()
            $json = if ($bytes.Length -gt 0 -and $response.Content.Headers.ContentType.MediaType -eq 'application/json') { [Text.Encoding]::UTF8.GetString($bytes) | ConvertFrom-Json } else { $null }
            return @{status=[int]$response.StatusCode;data=$json;bytes=$bytes;content_type=$response.Content.Headers.ContentType.MediaType}
        } finally { $response.Dispose() }
    } finally { $request.Dispose() }
}
function Check-TT07([string]$Check, [bool]$Success, [int]$Status) {
    @{check=$Check;success=$Success;status=$Status} | ConvertTo-Json -Compress
    if (!$Success) { throw 'Acceptance check failed.' }
}
try {
    if ($PrepareExistingCase -and ($CreateFictionalCase -or $PreviewFictionalCase)) { throw 'Existing-case mode cannot create or preview an order.' }
    $priorState = $null
    if (Test-Path -LiteralPath 'build/tt07-20261128/railway-context.dpapi') {
        $priorProtected = (Get-Content -LiteralPath 'build/tt07-20261128/railway-context.dpapi' -Raw).Trim() | ConvertTo-SecureString
        $priorState = ([System.Net.NetworkCredential]::new('', $priorProtected).Password) | ConvertFrom-Json -AsHashtable
    }
    $tt07Secure = (Get-Content -LiteralPath $CredentialPath -Raw).Trim() | ConvertTo-SecureString
    $tt07Plain = [System.Net.NetworkCredential]::new('', $tt07Secure).Password
    $tt07Credential = $tt07Plain | ConvertFrom-Json
    Remove-Variable tt07Plain,tt07Secure
    $anonymous = Request-TT07 GET '/auth/me'
    Check-TT07 'railway_anonymous_rejected' ($anonymous.status -eq 401) $anonymous.status
    $login = Request-TT07 POST '/auth/login' @{correo=$tt07Credential.email;password=$tt07Credential.password;dispositivo='TT07 acceptance authorized account'}
    $tt07Credential.password = $null
    Check-TT07 'railway_account_login' ($login.status -eq 200) $login.status
    $tt07Token = $login.data.data.token
    $labs = @($login.data.data.laboratorios | Where-Object { $_.rol -eq 'QUIMICO' })
    Check-TT07 'railway_chemist_role_available' ($labs.Count -gt 0) $login.status
    $lab = $labs[0]
    $selected = Request-TT07 POST '/auth/tenant' @{tenant_id=$lab.id} $tt07Token
    Check-TT07 'railway_select_authorized_lab' ($selected.status -eq 200) $selected.status
    $tt07Token = $selected.data.data.token
    $me = Request-TT07 GET '/auth/me' $null $tt07Token
    Check-TT07 'railway_identity_and_lab' ($me.status -eq 200 -and $me.data.data.tenant_activo_id -eq $lab.id -and $me.data.data.cuenta.correo -eq $tt07Credential.email) $me.status
    $foreign = Request-TT07 GET '/ordenes' $null $tt07Token ([guid]::NewGuid().ToString())
    Check-TT07 'railway_foreign_context_rejected' ($foreign.status -eq 403) $foreign.status
    $patients = Request-TT07 GET '/pacientes?q=ficticio&por_pagina=10' $null $tt07Token
    Check-TT07 'railway_fictional_patient_search' ($patients.status -eq 200) $patients.status
    $orders = Request-TT07 GET '/ordenes?q=ficticio&por_pagina=10' $null $tt07Token
    Check-TT07 'railway_fictional_order_search' ($orders.status -eq 200) $orders.status
    # Private context is encrypted, ignored by Git, and contains no saved token.
    $stateData = @{base_url=$BaseUrl;lab=$lab;patients=@($patients.data.data);orders=@($orders.data.data)}
    if ($priorState -and $priorState.base_url -eq $BaseUrl) {
        foreach ($field in @('case','case_samples','report_order','report_version','pdf_sha256')) {
            if ($priorState.ContainsKey($field)) { $stateData[$field] = $priorState[$field] }
        }
    }
    @{check='railway_fictional_data_available';patient_matches=@($patients.data.data).Count;order_matches=@($orders.data.data).Count} | ConvertTo-Json -Compress
    if ($Clinical -or $CreateFictionalCase -or $PreviewFictionalCase) {
        Check-TT07 'railway_explicitly_fictional_lab' ($lab.nombre -match 'fictici') 200
        $fictionalOrders = @($orders.data.data | Where-Object { ($_.paciente | ConvertTo-Json -Compress) -match 'fictici' })
        $completed = $fictionalOrders | Where-Object { $_.estatus -eq 'completado' } | Select-Object -First 1
        Check-TT07 'railway_fictional_completed_order_available' ($null -ne $completed) 200
        $detail = Request-TT07 GET ('/ordenes/'+$completed.id) $null $tt07Token
        Check-TT07 'railway_fictional_order_detail' ($detail.status -eq 200 -and $detail.data.data.id -eq $completed.id) $detail.status
        $catalog = Request-TT07 GET ('/ordenes/'+$completed.id+'/reportes') $null $tt07Token
        Check-TT07 'railway_report_catalog' ($catalog.status -eq 200) $catalog.status
        $version = @($catalog.data.data.versiones | Where-Object { $_.estado_pdf -eq 'listo' }) | Select-Object -First 1
        Check-TT07 'railway_released_pdf_available' ($null -ne $version) $catalog.status
        $pdf = Request-TT07 GET ('/reportes/'+$version.id+'/pdf') $null $tt07Token
        $sha = [Security.Cryptography.SHA256]::Create()
        try { $hash = ([BitConverter]::ToString($sha.ComputeHash($pdf.bytes))).Replace('-','').ToLowerInvariant() } finally { $sha.Dispose() }
        Check-TT07 'railway_pdf_matches_registered_hash' ($pdf.status -eq 200 -and $pdf.content_type -eq 'application/pdf' -and $hash -eq $version.sha256) $pdf.status
        $stateData.report_order = $completed
        $stateData.report_version = $version
        $stateData.pdf_sha256 = $hash
    }
    if ($CreateFictionalCase -or $PreviewFictionalCase) {
        $casePath = 'build/tt07-20261128/railway-case.dpapi'
        if (Test-Path -LiteralPath $casePath) {
            $protectedCase = (Get-Content -LiteralPath $casePath -Raw).Trim() | ConvertTo-SecureString
            $caseBody = ([System.Net.NetworkCredential]::new('', $protectedCase).Password) | ConvertFrom-Json -AsHashtable
        } else {
            $patient = $patients.data.data | Where-Object { ($_.nombres+' '+$_.apellidos) -match 'fictici' } | Select-Object -First 1
            $study = @($fictionalOrders | ForEach-Object { $_.estudios } | Where-Object { $_.nombre -match 'fictici' }) | Select-Object -First 1
            Check-TT07 'railway_fictional_case_inputs' ($null -ne $patient -and $null -ne $study) 200
            $caseBody = @{paciente_id=$patient.id;estudios=@($study.id);medico_referente='TT-07 PRUEBA FICTICIA 2026-11-28'}
            $preview = Request-TT07 POST '/ordenes/preview' $caseBody $tt07Token
            Check-TT07 'railway_fictional_case_preview' ($preview.status -eq 200) $preview.status
            $caseBody.confirmacion_token = $preview.data.data.confirmacion_token
            $caseBody | ConvertTo-Json -Depth 8 -Compress | ConvertTo-SecureString -AsPlainText -Force | ConvertFrom-SecureString | Set-Content -LiteralPath $casePath
        }
        if ($CreateFictionalCase) {
            $created = Request-TT07 POST '/ordenes' $caseBody $tt07Token
            Check-TT07 'railway_dedicated_fictional_case' ($created.status -in @(200,201) -and $created.data.data.medico_referente -eq 'TT-07 PRUEBA FICTICIA 2026-11-28') $created.status
            $stateData.case = $created.data.data
        } else {
            @{check='railway_case_proposal_ready';success=$true;clinical_record_created=$false} | ConvertTo-Json -Compress
        }
    }
    if ($PrepareExistingCase) {
        Check-TT07 'railway_existing_case_fictional_lab' ($lab.nombre -match 'fictici') 200
        if (!$priorState.case.id -or $priorState.case.medico_referente -ne 'TT-07 PRUEBA FICTICIA 2026-11-28') { throw 'The previously created and approved TT07 order is required.' }
        $existing = Request-TT07 GET ('/ordenes/'+$priorState.case.id) $null $tt07Token
        Check-TT07 'railway_existing_case_verified' ($existing.status -eq 200 -and $existing.data.data.medico_referente -eq 'TT-07 PRUEBA FICTICIA 2026-11-28' -and $existing.data.data.laboratorio.id -eq $lab.id -and ($existing.data.data.paciente | ConvertTo-Json -Compress) -match 'fictici') $existing.status
        $stateData.case = $existing.data.data
    }
    if ($PrepareCaseSamples) {
        if ((!$CreateFictionalCase -and !$PrepareExistingCase) -or !$stateData.case -or $stateData.case.medico_referente -ne 'TT-07 PRUEBA FICTICIA 2026-11-28') { throw 'Only the explicitly authorized TT07 case is eligible.' }
        $caseId = $stateData.case.id
        $listing = Request-TT07 GET ('/ordenes/'+$caseId+'/muestras') $null $tt07Token
        Check-TT07 'railway_tt07_sample_listing' ($listing.status -eq 200) $listing.status
        if (@($listing.data.data.muestras).Count -eq 0) {
            $proposal = Request-TT07 GET ('/ordenes/'+$caseId+'/muestras/preparacion') $null $tt07Token
            Check-TT07 'railway_tt07_sample_proposal' ($proposal.status -eq 200) $proposal.status
            $eligible = @($proposal.data.data.estudios | Where-Object { $_.puede_preparar })
            Check-TT07 'railway_tt07_sample_requirements_ready' ($eligible.Count -gt 0) $proposal.status
            $distribution = @()
            for ($i = 0; $i -lt $eligible.Count; $i++) { $distribution += @{detalle_id=$eligible[$i].detalle_id;grupo=($i+1)} }
            $confirmed = Request-TT07 POST ('/ordenes/'+$caseId+'/muestras') @{confirmacion_token=$proposal.data.data.confirmacion_token;compatibilidad_confirmada=$true;distribucion=$distribution} $tt07Token
            Check-TT07 'railway_tt07_sample_prepared' ($confirmed.status -in @(200,201)) $confirmed.status
            $listing = Request-TT07 GET ('/ordenes/'+$caseId+'/muestras') $null $tt07Token
        }
        $samples = @($listing.data.data.muestras)
        Check-TT07 'railway_tt07_sample_exists' ($samples.Count -gt 0) $listing.status
        foreach ($sample in $samples) {
            $sampleState = $sample.estado
            foreach ($action in @('tomar','recibir')) {
                if (($action -eq 'tomar' -and $sampleState -eq 'preparada') -or ($action -eq 'recibir' -and $sampleState -eq 'recolectada')) {
                    $event = Request-TT07 POST ('/muestras/'+$sample.id+'/eventos') @{accion=$action;confirmar=$true} $tt07Token -IdempotencyKey ([guid]::NewGuid().ToString())
                    Check-TT07 ('railway_tt07_sample_'+$action) ($event.status -in @(200,201)) $event.status
                    $sampleState = if ($action -eq 'tomar') { 'recolectada' } else { 'recibida' }
                }
            }
        }
        $received = Request-TT07 GET ('/ordenes/'+$caseId+'/muestras') $null $tt07Token
        $stateData.case_samples = @($received.data.data.muestras)
        Check-TT07 'railway_tt07_samples_received' (@($stateData.case_samples | Where-Object { $_.estado -ne 'recibida' }).Count -eq 0) $received.status
        $draft = Request-TT07 GET ('/ordenes/'+$caseId+'/borrador') $null $tt07Token
        Check-TT07 'railway_tt07_draft_available' ($draft.status -eq 200) $draft.status
    }
    if ($VerifyCaseReadOnly) {
        if (!$PrepareExistingCase -or !$stateData.case.id) { throw 'Verified existing TT07 case required.' }
        $draft = Request-TT07 GET ('/ordenes/'+$stateData.case.id+'/borrador') $null $tt07Token
        Check-TT07 'railway_tt07_draft_readback' ($draft.status -eq 200 -and $draft.data.data.tenant_id -eq $lab.id) $draft.status
        if ($ExpectedRevision -ge 0) { Check-TT07 'railway_tt07_expected_revision' ($draft.data.data.revision -eq $ExpectedRevision) $draft.status }
        $values = @($draft.data.data.resultados | ForEach-Object { $_.resultado.valor })
        if ($ExpectedValue) { Check-TT07 'railway_tt07_expected_fictional_value' ($values.Count -eq 1 -and [string]$values[0] -eq $ExpectedValue) $draft.status }
        $catalog = Request-TT07 GET ('/ordenes/'+$stateData.case.id+'/reportes') $null $tt07Token
        Check-TT07 'railway_tt07_remains_unreleased' ($catalog.status -eq 200 -and $catalog.data.data.estado -eq 'borrador' -and @($catalog.data.data.versiones).Count -eq 0) $catalog.status
        $stateData.case_draft_check = @{revision=$draft.data.data.revision;fictional_values=$values;released=$false}
    }
    $logout = Request-TT07 POST '/auth/logout' @{} $tt07Token
    Check-TT07 'railway_logout' ($logout.status -eq 204) $logout.status
    $replay = Request-TT07 GET '/auth/me' $null $tt07Token
    Check-TT07 'railway_revoked_token_rejected' ($replay.status -eq 401) $replay.status
    $tt07Token = $null
} catch {
    $tt07Failed = $true
    @{success=$false;error_class=$_.Exception.GetType().Name} | ConvertTo-Json -Compress
} finally {
    if ($tt07Token) { try { $null = Request-TT07 POST '/auth/logout' @{} $tt07Token } catch {} }
    $tt07Client.Dispose()
    $tt07Handler.Dispose()
    if ($stateData) { $stateData | ConvertTo-Json -Depth 18 -Compress | ConvertTo-SecureString -AsPlainText -Force | ConvertFrom-SecureString | Set-Content build/tt07-20261128/railway-context.dpapi }
    Remove-Variable tt07Credential,login,selected,stateData -ErrorAction SilentlyContinue
}
if ($tt07Failed) { exit 1 }
