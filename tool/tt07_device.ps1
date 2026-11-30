param(
    [ValidateSet('Snapshot', 'Tap', 'Back')][string]$Action = 'Snapshot',
    [string]$Label,
    [string]$Device,
    [ValidateSet('com.lidia.labflow_mobile.hu21local', 'com.lidia.labflow_mobile.hu25qa')]
    [string]$Package = 'com.lidia.labflow_mobile.hu21local',
    [switch]$NoSave
)
$ErrorActionPreference = 'Stop'
$adb = 'C:\Users\gomez\AppData\Local\Android\sdk\platform-tools\adb.exe'
if (!$Device) {
    $devices = @(& $adb devices | Where-Object { $_ -match '^\S+\s+device$' } | ForEach-Object { ($_ -split '\s+')[0] })
    if ($devices.Count -ne 1) { throw 'Connect exactly one authorized Android or pass -Device explicitly.' }
    $Device = $devices[0]
}
$output = Join-Path (Split-Path -Parent $PSScriptRoot) 'build/tt07-20261128/device'
New-Item -ItemType Directory -Path $output -Force | Out-Null
function Read-Screen {
    $remote = '/sdcard/tt07-' + [guid]::NewGuid().ToString('N') + '.xml'
    try {
        $result = & $adb -s $Device shell uiautomator dump $remote 2>&1
        if ($LASTEXITCODE -ne 0 -or "$result" -notmatch 'dumped to:') { throw 'No current UI snapshot available.' }
        [xml]$ui = (& $adb -s $Device shell cat $remote) -join ''
        $nodes = @($ui.SelectNodes('//node') | Where-Object { $_.package -eq $package })
        if (!$nodes.Count) { throw 'The fictional local LIDIA app must be in the foreground.' }
        return $nodes
    } finally { & $adb -s $Device shell rm $remote 2>$null | Out-Null }
}
$nodes = Read-Screen
if ($Action -eq 'Tap') {
    if (!$Label) { throw 'A visible label is required.' }
    $matches = @($nodes | Where-Object { $_.'content-desc' -eq $Label -and $_.enabled -eq 'true' -and $_.clickable -eq 'true' })
    if ($matches.Count -ne 1) { throw 'Expected one enabled control matching the exact visible label.' }
    $coordinates = @([regex]::Matches($matches[0].bounds, '\d+') | ForEach-Object { [int]$_.Value })
    & $adb -s $Device shell input tap ([int](($coordinates[0]+$coordinates[2])/2)) ([int](($coordinates[1]+$coordinates[3])/2)) | Out-Null
    $nodes = Read-Screen
} elseif ($Action -eq 'Back') {
    & $adb -s $Device shell input keyevent 4 | Out-Null
    $nodes = Read-Screen
}
# Export only labels and bounds from the explicitly fictional local app, never input values.
$snapshot = @($nodes | Where-Object { $_.'content-desc' -or $_.hint } | ForEach-Object {
    [ordered]@{package=$Package;label=$_.'content-desc';hint=$_.hint;bounds=$_.bounds;enabled=$_.enabled;checked=$_.checked;clickable=$_.clickable}
})
$json = ConvertTo-Json -InputObject $snapshot -Depth 4
$file = Join-Path $output ((Get-Date -Format 'yyyyMMdd-HHmmss-fff') + '.json')
if (!$NoSave) { $json | Set-Content -LiteralPath $file -Encoding utf8 }
Write-Output $json
