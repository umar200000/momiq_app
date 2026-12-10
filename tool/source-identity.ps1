# Hash actual build inputs, including uncommitted/untracked source files.
# No source contents or credential values are written into evidence.
function Get-MomiqSourceIdentity {
    param([Parameter(Mandatory=$true)][string]$Root)
    $resolvedRoot = [System.IO.Path]::GetFullPath($Root)
    $revision = & git -C $resolvedRoot rev-parse HEAD
    if ($LASTEXITCODE -ne 0 -or $revision -notmatch '^[a-f0-9]{40}$') { throw 'Cannot identify preview source checkout.' }
    $listed = & git -C $resolvedRoot ls-files -z --cached --others --exclude-standard -- lib assets android ios macos linux windows web tool pubspec.yaml pubspec.lock config/local.json .flutter-version
    if ($LASTEXITCODE -ne 0) { throw 'Cannot enumerate preview build inputs.' }
    $names = @(($listed -join "`n").Split([char]0) | Where-Object { $_ })
    # This ignored override is consumed by Flutter and must participate too.
    $names += 'lib/core/config/maps_key.local.dart'
    $names = @($names | Sort-Object -Unique -CaseSensitive)
    $inputText = New-Object System.Text.StringBuilder
    foreach ($name in $names) {
        $path = Join-Path $resolvedRoot $name
        if (Test-Path -LiteralPath $path) {
            $item = Get-Item -LiteralPath $path -Force
            if ($item.PSIsContainer -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
                throw 'Preview source links or submodules require explicit review.'
            }
            $digest = (Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash.ToLowerInvariant()
        } else { $digest = 'missing' }
        [void]$inputText.Append($name.Length).Append(':').Append($name).Append(':').Append($digest).Append("`n")
    }
    $algorithm = [Security.Cryptography.SHA256]::Create()
    try {
        $bytes = [Text.Encoding]::UTF8.GetBytes($inputText.ToString())
        $sourceDigest = ([BitConverter]::ToString($algorithm.ComputeHash($bytes))).Replace('-','').ToLowerInvariant()
    } finally { $algorithm.Dispose() }
    return @{sourceCommit=$revision.Trim();sourceTreeSha256=$sourceDigest;sourceFileCount=$names.Count}
}

function Assert-MomiqPreviewSource {
    param([Parameter(Mandatory=$true)][string]$Root,[Parameter(Mandatory=$true)]$Manifest)
    $current = Get-MomiqSourceIdentity -Root $Root
    if ($Manifest.schemaVersion -ne 2 -or $Manifest.sourceCommit -ne $current.sourceCommit -or
        $Manifest.sourceTreeSha256 -ne $current.sourceTreeSha256) {
        throw 'Preview source changed or its identity is missing; rebuild before installing.'
    }
}
