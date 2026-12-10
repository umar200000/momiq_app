param(
    [ValidateRange(1,65535)][int]$Port = 8081,
    [ValidatePattern('^emulator-[0-9]+$')][string]$Device = 'emulator-5554'
)
$ErrorActionPreference = 'Stop'
$appRoot = Split-Path $PSScriptRoot -Parent
. (Join-Path $PSScriptRoot 'source-identity.ps1')
$adb = Join-Path $env:LOCALAPPDATA 'Android/Sdk/platform-tools/adb.exe'
if (-not (Test-Path -LiteralPath $adb)) { throw 'Android SDK adb was not found.' }
$deviceState = & $adb -s $Device get-state
if ($LASTEXITCODE -ne 0 -or $deviceState -ne 'device') { throw 'The selected emulator is not ready.' }

# Always build this working tree. A failed build must never install an older APK.
& (Join-Path $PSScriptRoot 'build-preview.ps1') -Port $Port
if ($LASTEXITCODE -ne 0) { throw 'Preview build failed.' }
$manifest = Get-Content (Join-Path $appRoot '.local/preview-apk.json') -Raw | ConvertFrom-Json
Assert-MomiqPreviewSource -Root $appRoot -Manifest $manifest
$apk = Join-Path $appRoot 'build/app/outputs/flutter-apk/app-debug.apk'
if ((Get-FileHash -LiteralPath $apk -Algorithm SHA256).Hash -ne $manifest.sha256) {
    throw 'Preview APK does not match its build manifest.'
}
$health = Invoke-RestMethod "http://127.0.0.1:$Port/api/health" -TimeoutSec 5
if ($health.mode -ne 'local' -or $health.instanceId -ne $manifest.instanceId -or
    $manifest.apiUrl -ne "http://127.0.0.1:$Port/api") { throw 'Preview environment changed during build.' }

& $adb -s $Device reverse "tcp:$Port" "tcp:$Port"
if ($LASTEXITCODE -ne 0) { throw 'Could not forward the local API port.' }
# Updating a resumed Android activity starts PackageUpdateActivity. Stop first
# and cold-start after installation so that window cannot count as app startup.
& $adb -s $Device shell am force-stop net.momiq.app
if ($LASTEXITCODE -ne 0) { throw 'Could not stop the old preview.' }
$installed = & $adb -s $Device install -r $apk
if ($LASTEXITCODE -ne 0 -or ($installed -join "`n") -notmatch '(?m)^Success\s*$') {
    throw 'APK installation failed; preview was not opened.'
}
$launch = & $adb -s $Device shell am start -S -W -n net.momiq.app/.MainActivity
$launchText = $launch -join "`n"
if ($LASTEXITCODE -ne 0 -or $launchText -notmatch '(?m)^Status: (ok|timeout)\s*$' -or
    $launchText -notmatch '(?m)^Activity: net\.momiq\.app/\.MainActivity\s*$' -or
    $launchText -match 'PackageUpdateActivity|Warning:') {
    throw "Expected a fresh Momiq activity, but received: $launchText"
}
# Android's short am-start wait can expire while a debug build is compiling.
# Never treat that timeout as success: require this new process's Flutter frame.
$previewPid = (& $adb -s $Device shell pidof net.momiq.app).Trim()
if ($LASTEXITCODE -ne 0 -or $previewPid -notmatch '^[0-9]+$') { throw 'Preview process was not started.' }
$frameDeadline = [DateTime]::UtcNow.AddSeconds(60)
$firstFrame = $null
do {
    $frameLog = & $adb -s $Device logcat -d "--pid=$previewPid" -s 'flutter:I' '*:S'
    if ($LASTEXITCODE -ne 0) { throw 'Could not read preview startup diagnostics.' }
    $firstFrame = $frameLog | Select-String 'Momiq startup: first-frame [0-9]+ms' | Select-Object -Last 1
    if ($firstFrame) { break }
    Start-Sleep -Milliseconds 500
} while ([DateTime]::UtcNow -lt $frameDeadline)
if (-not $firstFrame) { throw 'No Flutter first-frame evidence within 60 seconds; inspect the emulator.' }
$currentPreviewPid = (& $adb -s $Device shell pidof net.momiq.app).Trim()
if ($LASTEXITCODE -ne 0 -or $currentPreviewPid -ne $previewPid) { throw 'Preview process changed during startup.' }
$installedPath = (& $adb -s $Device shell pm path net.momiq.app) -replace '^package:', ''
if ($LASTEXITCODE -ne 0 -or @($installedPath).Count -ne 1 -or
    $installedPath -notmatch '^/data/app/[A-Za-z0-9_~/+=.-]+/base\.apk$') {
    throw 'Cannot verify the installed preview path.'
}
$installedDigest = & $adb -s $Device shell sha256sum $installedPath
if ($LASTEXITCODE -ne 0 -or ($installedDigest -split '\s+')[0] -ne $manifest.sha256) {
    throw 'Installed APK digest does not match the new build.'
}
@{ buildId=$manifest.buildId; sha256=$manifest.sha256; device=$Device; sourceCommit=$manifest.sourceCommit; sourceTreeSha256=$manifest.sourceTreeSha256;
   instanceId=$manifest.instanceId; launch=$launchText; firstFrame=$firstFrame.Line; visualCheckRequired=$true } |
    ConvertTo-Json | Set-Content (Join-Path $appRoot '.local/preview-launch.json') -Encoding utf8
Write-Host "Installed $($manifest.buildId). Momiq cold start verified; inspect the emulator screen."
