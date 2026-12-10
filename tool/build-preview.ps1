param([ValidateRange(1,65535)][int]$Port = 8081)
$ErrorActionPreference = 'Stop'
$appRoot = Split-Path $PSScriptRoot -Parent
. (Join-Path $PSScriptRoot 'source-identity.ps1')
$previewUrl = "http://127.0.0.1:$Port"
$health = Invoke-RestMethod "$previewUrl/api/health" -TimeoutSec 5
if ($health.mode -ne 'local' -or -not $health.instanceId) {
    throw 'Preview requires the running local Momiq instance; build was not started.'
}
$previewConfig = Get-Content (Join-Path $appRoot 'config/local.json') -Raw | ConvertFrom-Json
$previewConfig.MOMIQ_API_URL = "$previewUrl/api"
$previewConfig.MOMIQ_ENV = 'local'
$previewBuildId = "$(git -C $appRoot rev-parse --short HEAD)-local-$([DateTime]::UtcNow.ToString('yyyyMMdd-HHmmss'))"
$previewConfig | Add-Member -NotePropertyName MOMIQ_BUILD_ID -NotePropertyValue $previewBuildId -Force
$configPath = Join-Path $appRoot '.local/preview-build-config.json'
New-Item -ItemType Directory -Force (Split-Path $configPath -Parent) | Out-Null
$previewConfig | ConvertTo-Json | Set-Content -LiteralPath $configPath -Encoding utf8
$sourceIdentity = Get-MomiqSourceIdentity -Root $appRoot
$configDigest = (Get-FileHash -LiteralPath $configPath -Algorithm SHA256).Hash
Write-Host "Building Android x64 preview for $previewUrl/api"
Push-Location $appRoot
try {
    & ./tool/flutter.ps1 build apk --debug --target-platform android-x64 "--dart-define-from-file=$configPath"
    if ($LASTEXITCODE -ne 0) { throw 'Preview build failed; do not install an older APK.' }
    Assert-MomiqPreviewSource -Root $appRoot -Manifest (@{schemaVersion=2} + $sourceIdentity)
    if ((Get-FileHash -LiteralPath $configPath -Algorithm SHA256).Hash -ne $configDigest) {
        throw 'Preview build configuration changed during compilation; rebuild.'
    }
    $apk = Join-Path $appRoot 'build/app/outputs/flutter-apk/app-debug.apk'
    (@{schemaVersion=2;apiUrl="$previewUrl/api";instanceId=$health.instanceId;buildId=$previewBuildId;configSha256=$configDigest;sha256=(Get-FileHash -LiteralPath $apk -Algorithm SHA256).Hash} + $sourceIdentity) |
        ConvertTo-Json | Set-Content -LiteralPath (Join-Path $appRoot '.local/preview-apk.json') -Encoding utf8
} finally { Pop-Location }
