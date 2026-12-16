# Writes SHA256SUMS in the repo root: the sha256 of every file in the repo ( the files git tracks or would add, .gitignore is respected ),
# so any download of the repo, a single file or the whole zip, can be checked against it. SHA256SUMS itself is not listed.
# one click: double-click make-sha256sums.bat ( it runs this script ). -Check = only report, change nothing.
# text files are hashed with CRLF read as LF ( the repo stores LF and GitHub serves LF, a Windows checkout may have CRLF ),
# binary files ( a NUL byte in the first 8000 bytes, the same test git uses ) are hashed as they are.
# needs git ( on the PATH, or the one that comes with GitHub Desktop ).
param([switch]$Check)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$out  = Join-Path $root 'SHA256SUMS'

$git = $null
$cmd = Get-Command git -ErrorAction SilentlyContinue
if ($cmd) { $git = $cmd.Source }
if (-not $git) {
    $cand = Get-ChildItem -Path (Join-Path $env:LOCALAPPDATA 'GitHubDesktop\app-*\resources\app\git\cmd\git.exe') -ErrorAction SilentlyContinue | Sort-Object FullName -Descending | Select-Object -First 1
    if ($cand) { $git = $cand.FullName }
}
if (-not $git) { Write-Host 'git was not found ( not on the PATH and no GitHub Desktop install ), nothing was written'; exit 2 }

# tracked files + new files that are not ignored ( what GitHub Desktop would commit ), names are NUL separated so odd characters / spaces are safe
$raw = & $git -C $root -c core.quotepath=off ls-files -z --cached --others --exclude-standard
if ($LASTEXITCODE -ne 0) { Write-Host 'git ls-files failed, nothing was written'; exit 2 }
$files = @(([string]$raw -join "`n").Split([char]0) | Where-Object { $_ -ne '' } | Sort-Object -Unique)

$latin1 = [System.Text.Encoding]::GetEncoding(28591)
$sha    = [System.Security.Cryptography.SHA256]::Create()

function Get-RepoHash([string]$path) {
    $bytes = [System.IO.File]::ReadAllBytes($path)
    $n = [Math]::Min($bytes.Length, 8000)
    $binary = $false
    for ($i = 0; $i -lt $n; $i++) { if ($bytes[$i] -eq 0) { $binary = $true; break } }
    if (-not $binary) {
        $text  = $latin1.GetString($bytes).Replace("`r`n", "`n")
        $bytes = $latin1.GetBytes($text)
    }
    return (($sha.ComputeHash($bytes) | ForEach-Object { $_.ToString('x2') }) -join '')
}

$entries = @{}
foreach ($f in $files) {
    if ($f -eq 'SHA256SUMS') { continue }
    $full = Join-Path $root ($f.Replace('/', '\'))
    if (-not (Test-Path -LiteralPath $full -PathType Leaf)) { continue }
    $entries[$f] = Get-RepoHash $full
}
$names = [string[]]@($entries.Keys)
[System.Array]::Sort($names, [System.StringComparer]::Ordinal)
$lines = @()
foreach ($n in $names) { $lines += ($entries[$n] + '  ' + $n) }
$new = ($lines -join "`n") + "`n"

$old = ''
if (Test-Path -LiteralPath $out) {
    $old = [System.IO.File]::ReadAllText($out).Replace("`r`n", "`n")
}
if ($old -eq $new) {
    Write-Host "SHA256SUMS is up to date ($($names.Count) files)"
    exit 0
}

$oldMap = @{}
foreach ($l in $old.Split("`n")) {
    if ($l.Length -gt 66) { $oldMap[$l.Substring(66)] = $l.Substring(0, 64) }
}
$all = @($oldMap.Keys) + @($names) | Sort-Object -Unique
foreach ($n in $all) {
    if (-not $oldMap.ContainsKey($n))       { Write-Host "added    $n" }
    elseif (-not $entries.ContainsKey($n))  { Write-Host "removed  $n" }
    elseif ($oldMap[$n] -ne $entries[$n])   { Write-Host "changed  $n" }
}

if ($Check) {
    Write-Host 'SHA256SUMS is out of date, run make-sha256sums.bat ( nothing was written )'
    exit 1
}
[System.IO.File]::WriteAllText($out, $new, (New-Object System.Text.UTF8Encoding($false)))
Write-Host "wrote SHA256SUMS ($($names.Count) files)"
exit 0
