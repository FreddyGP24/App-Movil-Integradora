param(
    [string]$BackendPath = '.worktrees/HU-38-HU-30',
    [string]$FlutterPath = 'build/tt07-20261128/flutter-sdk/bin/flutter.bat',
    [string]$PhpPath = 'php',
    [switch]$PlanOnly
)
$ErrorActionPreference = 'Stop'
$mobileRoot = Split-Path -Parent $PSScriptRoot
Push-Location $mobileRoot
try {
    $backend = (Resolve-Path -LiteralPath $BackendPath).Path
    $flutter = (Resolve-Path -LiteralPath $FlutterPath).Path
    [xml]$configuration = Get-Content -LiteralPath (Join-Path $backend 'phpunit.xml') -Raw
    foreach ($setting in @(@('APP_ENV','testing'),@('DB_CONNECTION','sqlite'),@('DB_DATABASE',':memory:'),@('DB_URL',''))) {
        $node = $configuration.SelectSingleNode('/phpunit/php/env[@name="'+$setting[0]+'"]')
        if (!$node -or $node.value -ne $setting[1] -or $node.force -ne 'true') { throw 'Forced isolated PHPUnit configuration required.' }
    }
    $tests = @('test/hu05_test.dart','test/hu16_lookup_test.dart','test/hu16_scanner_test.dart','test/tt07_label_photo_test.dart','test/hu18_draft_test.dart','test/hu18_screen_test.dart','test/hu21_capture_test.dart','test/hu25_reports_test.dart','test/hu25_sharing_test.dart')
    $filter = 'TenantIsolationTest|SampleLabelTest|ResultReleaseTest|OptionalReleaseCorrectionTest|ReportDeliveryIntegrationTest|ApiResultVersionTest'
    if ($PlanOnly) {
        @{flutter_tests=$tests;backend_filter=$filter;database='sqlite_memory';real_cloud_or_device_acceptance=$false} | ConvertTo-Json -Depth 3
        return
    }
    $out = Join-Path $mobileRoot 'build/tt07-20261128/smoke'
    New-Item -ItemType Directory -Path $out -Force | Out-Null
    & $flutter test --no-pub --concurrency=1 --reporter expanded @tests *> (Join-Path $out 'flutter.txt')
    $flutterCode = $LASTEXITCODE
    if ($flutterCode -ne 0) { throw 'Flutter smoke failed; inspect the local log.' }
    Push-Location $backend
    try {
        & $PhpPath -d memory_limit=512M vendor/bin/phpunit --testsuite Unit,Feature --filter $filter *> (Join-Path $out 'backend.txt')
        $backendCode = $LASTEXITCODE
        $backendCommit = (git rev-parse HEAD).Trim()
    } finally { Pop-Location }
    if ($backendCode -ne 0) { throw 'Backend smoke failed; inspect the local log.' }
    [ordered]@{
        task='TT-07';kind='automated_regression_smoke';passed=$true
        mobile_head=(git rev-parse HEAD).Trim();mobile_working_tree=$true
        backend_commit=$backendCommit
        lock_sha256=(Get-FileHash pubspec.lock -Algorithm SHA256).Hash.ToLowerInvariant()
        flutter_exit=$flutterCode;backend_exit=$backendCode
        real_cloud_or_device_acceptance=$false
    } | ConvertTo-Json | Tee-Object -FilePath (Join-Path $out 'result.json')
} finally { Pop-Location }
