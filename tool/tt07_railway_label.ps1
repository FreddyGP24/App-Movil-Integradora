param([string]$CredentialPath = 'build/tt07-20261128/railway-credential.dpapi')
$ErrorActionPreference = 'Stop'
$handler = [System.Net.Http.HttpClientHandler]::new()
$handler.AllowAutoRedirect = $false
$handler.CookieContainer = [System.Net.CookieContainer]::new()
$client = [System.Net.Http.HttpClient]::new($handler)
$client.Timeout = [TimeSpan]::FromSeconds(40)
$root = [uri]'https://lidiamx.com'
$csrf = $null
$authenticated = $false
$failed = $false
function Web-TT07([string]$Method, [string]$Path, [hashtable]$Form) {
    $uri = [uri]::new($root, $Path)
    if ($uri.Scheme -ne 'https' -or $uri.Host -ne $root.Host) { throw 'Same HTTPS origin required.' }
    $request = [System.Net.Http.HttpRequestMessage]::new([System.Net.Http.HttpMethod]::new($Method), $uri)
    if ($Form) {
        $pairs = [System.Collections.Generic.List[System.Collections.Generic.KeyValuePair[string,string]]]::new()
        foreach ($key in $Form.Keys) { $pairs.Add([System.Collections.Generic.KeyValuePair[string,string]]::new($key, [string]$Form[$key])) }
        $request.Content = [System.Net.Http.FormUrlEncodedContent]::new($pairs)
    }
    try {
        $response = $client.SendAsync($request).GetAwaiter().GetResult()
        try {
            $bytes = $response.Content.ReadAsByteArrayAsync().GetAwaiter().GetResult()
            return @{status=[int]$response.StatusCode; bytes=$bytes; html=[Text.Encoding]::UTF8.GetString($bytes); location=[string]$response.Headers.Location; type=$response.Content.Headers.ContentType.MediaType}
        } finally { $response.Dispose() }
    } finally { $request.Dispose() }
}
function Csrf-TT07([string]$Html) {
    $match = [regex]::Match($Html, 'name="_token"\s+value="([^"]+)"')
    if (!$match.Success) { throw 'CSRF field required.' }
    return [System.Net.WebUtility]::HtmlDecode($match.Groups[1].Value)
}
function Check-Label([string]$Name, [bool]$Success, [int]$Status) {
    @{check=$Name;success=$Success;status=$Status} | ConvertTo-Json -Compress
    if (!$Success) { throw 'TT07 label check failed.' }
}
try {
    $protected = (Get-Content build/tt07-20261128/railway-context.dpapi -Raw).Trim() | ConvertTo-SecureString
    $context = [System.Net.NetworkCredential]::new('', $protected).Password | ConvertFrom-Json
    if ($context.lab.nombre -ne 'Laboratorio ficticio TT-03 A' -or $context.case.folio -ne 'ORD-000005') { throw 'Known fictional TT07 case required.' }
    $sample = @($context.case_samples)
    if ($sample.Count -ne 1 -or $sample[0].codigo -notmatch '^M-[A-F0-9]{32}$') { throw 'One verified fictional sample required.' }
    $secret = (Get-Content $CredentialPath -Raw).Trim() | ConvertTo-SecureString
    $credential = [System.Net.NetworkCredential]::new('', $secret).Password | ConvertFrom-Json
    $login = Web-TT07 GET '/login'
    $csrf = Csrf-TT07 $login.html
    $signed = Web-TT07 POST '/login' @{_token=$csrf;correo=$credential.email;password=$credential.password}
    $credential.password = $null
    Check-Label 'web_login_redirects_to_authorized_area' ($signed.status -eq 302 -and $signed.location -match '/(?:laboratories|dashboard)$') $signed.status
    $authenticated = $true
    $labs = Web-TT07 GET '/laboratories'
    $csrf = Csrf-TT07 $labs.html
    Check-Label 'web_fictional_lab_available' ($labs.status -eq 200 -and $labs.html.Contains($context.lab.id)) $labs.status
    $selected = Web-TT07 POST '/laboratories' @{_token=$csrf;tenant_id=$context.lab.id}
    Check-Label 'web_select_fictional_lab' ($selected.status -eq 302) $selected.status
    $orderPath = '/orders/' + $context.case.id
    $detail = Web-TT07 GET $orderPath
    $csrf = Csrf-TT07 $detail.html
    Check-Label 'web_existing_tt07_marker' ($detail.status -eq 200 -and $detail.html.Contains('TT-07 PRUEBA FICTICIA 2026-11-28') -and $detail.html.Contains('Paciente Ficticio Aceptacion TT A')) $detail.status
    $labels = Web-TT07 GET ($orderPath + '/labels')
    $csrf = Csrf-TT07 $labels.html
    Check-Label 'web_sample_identity_before_print' ($labels.status -eq 200 -and $labels.html.Contains($sample[0].codigo) -and $labels.html.Contains($sample[0].id)) $labels.status
    $receiptPath = 'build/tt07-20261128/railway-label-request.json'
    if (Test-Path $receiptPath) { $receipt = Get-Content $receiptPath -Raw | ConvertFrom-Json }
    else {
        $receipt = @{request=[guid]::NewGuid().ToString();order=$context.case.id;sample=$sample[0].id}
        $receipt | ConvertTo-Json | Set-Content $receiptPath
    }
    if ($receipt.order -ne $context.case.id -or $receipt.sample -ne $sample[0].id) { throw 'Print receipt does not match the known case.' }
    $printed = Web-TT07 POST ($orderPath + '/labels/print') @{_token=$csrf;'muestras[]'=$sample[0].id;solicitud_id=$receipt.request;ancho_mm=100;alto_mm=50;margen_mm=3;resolucion_dpi=300}
    Check-Label 'railway_label_pdf_generated' ($printed.status -eq 200 -and $printed.type -eq 'application/pdf' -and $printed.html.StartsWith('%PDF-')) $printed.status
    [IO.File]::WriteAllBytes((Join-Path $PWD 'build/tt07-20261128/railway-label-original.pdf'), $printed.bytes)
    @{check='fictional_label_saved';sample_code=$sample[0].codigo;physical_print_confirmed=$false} | ConvertTo-Json -Compress
} catch {
    $failed = $true
    @{success=$false;error_class=$_.Exception.GetType().Name} | ConvertTo-Json -Compress
} finally {
    if ($authenticated) {
        try {
            $page = Web-TT07 GET '/laboratories'
            $csrf = Csrf-TT07 $page.html
            $closed = Web-TT07 POST '/account/logout' @{_token=$csrf}
            Check-Label 'web_session_closed' ($closed.status -eq 302 -and $closed.location -match '/login$') $closed.status
        } catch { $failed=$true; @{check='web_session_closed';success=$false} | ConvertTo-Json -Compress }
    }
    $client.Dispose()
    $handler.Dispose()
    Remove-Variable credential,secret,protected,context -ErrorAction SilentlyContinue
}
if ($failed) { exit 1 }
