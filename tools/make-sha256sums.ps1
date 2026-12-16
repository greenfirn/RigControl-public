# Writes SHA256SUMS in the repo root: the sha256 of the scripts the install / update commands download from GitHub.
# one click: double-click make-sha256sums.bat ( it runs this script ). -Check = only report, change nothing.
# text files are hashed with CRLF read as LF, the repo stores LF and GitHub serves LF, a Windows checkout may have CRLF.
param([switch]$Check)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$out  = Join-Path $root 'SHA256SUMS'

# folder|file filter, files directly in the folder ( sub folders have their own line )
$sources = @(
    'rigcontrol_agent|*.sh',
    'rigcontrol_agent/ubuntu|*.sh',
    'rigcontrol_agent/ubuntu|*.py',
    'rigcontrol_agent/rasp|*.sh',
    'rigcontrol_agent/windows|*.py',
    'rigcontrol_agent/windows|*.txt',
    'rigcontrol_agent/windows|*.conf',
    'rigcontrol_dashboard_server_pi|*.sh',
    'rigcontrol_dashboard_server_pi/scripts|*.sh',
    'Miner-scripts|*.sh',
    'Miner-scripts/Miner-control|*.sh',
    'Miner-scripts/Miner-control/service-files|*.sh',
    'Miner-scripts/lib|*.sh',
    'watchdog|*.sh',
    'py-nvtool|*.py',
    'Fan-control/py-nvtool|*.sh',
    'static|*',
    'static/config|*',
    'static/css|*',
    'static/js|*',
    'rigcontrol_dashboard_server_pi/rigcontrol-ws|*.py',
    'rigcontrol_dashboard_server_pi/rigcontrol-ws|*.sh',
    'rigcontrol_dashboard_server_pi/rigcontrol-ws|Dockerfile',
    'rigcontrol_dashboard_server_pi/rigcontrol-ws|requirements.txt',
    'rigcontrol_dashboard_server_pi/rigcontrol-ws|rigcontrol_config.json',
    'rigcontrol_dashboard_server_pi|docker-compose.yml',
    'rigcontrol_dashboard_server_pi|.env.example',
    'rigcontrol_dashboard_server_pi/scripts|*.py',
    'rigcontrol_dashboard_server_pi/caddy|Caddyfile',
    'rigcontrol_dashboard_server_pi/mosquitto/config|mosquitto.conf'
)

$latin1 = [System.Text.Encoding]::GetEncoding(28591)
$sha    = [System.Security.Cryptography.SHA256]::Create()

# binary files ( .ico / .png ) are hashed as they are, the text files with CRLF read as LF
$binaryExt = @('.ico', '.png', '.jpg', '.gif', '.zip')

function Get-LfHash([string]$path) {
    $bytes = [System.IO.File]::ReadAllBytes($path)
    if ($binaryExt -contains [System.IO.Path]::GetExtension($path).ToLower()) {
        return ((($sha.ComputeHash($bytes)) | ForEach-Object { $_.ToString('x2') }) -join '')
    }
    $text  = $latin1.GetString($bytes).Replace("`r`n", "`n")
    $hash  = $sha.ComputeHash($latin1.GetBytes($text))
    return (($hash | ForEach-Object { $_.ToString('x2') }) -join '')
}

$entries = @{}
foreach ($src in $sources) {
    $parts  = $src.Split('|')
    $folder = Join-Path $root ($parts[0].Replace('/', '\'))
    if (-not (Test-Path -LiteralPath $folder)) { continue }
    foreach ($f in (Get-ChildItem -LiteralPath $folder -File -Filter $parts[1])) {
        $rel = $parts[0] + '/' + $f.Name
        $entries[$rel] = Get-LfHash $f.FullName
    }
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
