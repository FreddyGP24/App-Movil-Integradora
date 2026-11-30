param([string]$CredentialPath = 'build/tt07-20261128/railway-credential.dpapi')
$ErrorActionPreference = 'Stop'
$tt07Adb = 'C:\Users\gomez\AppData\Local\Android\sdk\platform-tools\adb.exe'
$tt07Package = 'com.lidia.labflow_mobile.hu25qa'
function Invoke-TT07Adb([string[]]$Arguments) {
    $output = & $tt07Adb @Arguments 2>&1
    if ($LASTEXITCODE -ne 0) { throw 'Android operation failed.' }
    return $output
}
function Read-TT07Login {
    $remote = '/sdcard/tt07-login-' + [guid]::NewGuid().ToString('N') + '.xml'
    try {
        $null = Invoke-TT07Adb @('-s',$tt07Device,'shell','uiautomator','dump',$remote)
        [xml]$ui = (Invoke-TT07Adb @('-s',$tt07Device,'shell','cat',$remote)) -join ''
        $nodes = @($ui.SelectNodes('//node') | Where-Object { $_.package -eq $tt07Package })
        if (!$nodes.Count) { throw 'Keep the cloud QA login in the foreground and unlock normally.' }
        return $nodes
    } finally { $null = & $tt07Adb -s $tt07Device shell rm $remote 2>$null }
}
function Tap-TT07Node($Node) {
    $xy = @([regex]::Matches($Node.bounds,'\d+') | ForEach-Object { [int]$_.Value })
    $null = Invoke-TT07Adb @('-s',$tt07Device,'shell','input','tap',([string][int](($xy[0]+$xy[2])/2)),([string][int](($xy[1]+$xy[3])/2)))
    Start-Sleep -Milliseconds 350
}
function Type-TT07Private([string]$Value) {
    foreach ($character in $Value.ToCharArray()) {
        if ("$character" -notmatch '^[A-Za-z0-9@._#!+~-]$') { throw 'Unsupported input character; no credential was printed.' }
        $null = Invoke-TT07Adb @('-s',$tt07Device,'shell','input','text',("'"+$character+"'"))
        Start-Sleep -Milliseconds 90
    }
}
try {
    $devices = @(& $tt07Adb devices | Where-Object { $_ -match '^\S+\s+device$' } | ForEach-Object { ($_ -split '\s+')[0] })
    if ($devices.Count -ne 1) { throw 'Exactly one authorized Android is required.' }
    $tt07Device = $devices[0]
    $packageInfo = (Invoke-TT07Adb @('-s',$tt07Device,'shell','dumpsys','package',$tt07Package)) -join "`n"
    if ($packageInfo -notmatch 'versionName=1\.0\.0-tt07\.railway\.(?:20261128(?:\.[12])?|20261129\.[34])-hu25qa') { throw 'The verified cloud QA APK is required.' }
    $nodes = Read-TT07Login
    if (!($nodes | Where-Object { $_.'content-desc' -eq 'Iniciar sesión' })) { throw 'Expected the QA login form.' }
    $email = @($nodes | Where-Object { $_.hint -eq 'Correo' })
    if ($email.Count -ne 1 -or $email[0].text) { throw 'Expected one empty email field.' }
    $protected = (Get-Content -LiteralPath $CredentialPath -Raw).Trim() | ConvertTo-SecureString
    $credential = ([System.Net.NetworkCredential]::new('', $protected).Password) | ConvertFrom-Json
    Tap-TT07Node $email[0]
    Type-TT07Private $credential.email
    $null = Invoke-TT07Adb @('-s',$tt07Device,'shell','input','keyevent','61')
    Start-Sleep -Milliseconds 350
    $password = @(Read-TT07Login | Where-Object { $_.hint -like 'Contraseña*' -and $_.class -eq 'android.widget.EditText' })
    if ($password.Count -ne 1 -or $password[0].focused -ne 'true') { throw 'Password field not focused; input stopped.' }
    Type-TT07Private $credential.password
    $null = Invoke-TT07Adb @('-s',$tt07Device,'shell','input','keyevent','66')
    @{check='cloud_qa_login_submitted';success=$true;credential_in_apk=$false} | ConvertTo-Json -Compress
} catch {
    @{success=$false;error_class=$_.Exception.GetType().Name} | ConvertTo-Json -Compress
    exit 1
} finally { Remove-Variable credential,protected,password,nodes,email -ErrorAction SilentlyContinue }
