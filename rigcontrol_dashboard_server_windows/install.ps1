# RigControl dashboard server install / update (Windows 10 / 11, fresh PC is fine)
#
# run in an ADMIN PowerShell:
#   curl.exe -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_dashboard_server_windows/install.ps1 -o install.ps1
#   powershell -ExecutionPolicy Bypass -File .\install.ps1 -Ip 10.10.0.10
# update (new files, keeps .env, passwords, databases):
#   powershell -ExecutionPolicy Bypass -File .\install.ps1 -Update
#
# what it does: installs Python 3.11, Mosquitto and Git for Windows (for its openssl) if they are missing,
# downloads the server files into C:\rigcontrol-server, writes .env and creates the python environment.
# the broker password, certificate and mosquitto.conf are the next steps in the README (not done here).
#
# -Ip         this PC's static IPv4 address (workers connect to it)
# -Pass       MQTT password for the workers and the dashboard
# -Dir        install folder (default C:\rigcontrol-server)
# -GmailUser  Gmail address that sends the emails      (optional, all three for email)
# -GmailPass  Gmail App Password (not your normal one) (optional)
# -EmailTo    address(es) that receive the emails      (optional)
# -ViewOnly   true (default) / false
# -Update     update the files, keep your settings and databases
param(
    [string]$Ip = "",
    [string]$Pass = "",
    [string]$Dir = "C:\rigcontrol-server",
    [string]$GmailUser = "",
    [string]$GmailPass = "",
    [string]$EmailTo = "",
    [ValidateSet("", "true", "false")][string]$ViewOnly = "",
    [switch]$Update
)

$ErrorActionPreference = "Stop"
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$ProgressPreference = "SilentlyContinue"

$ZipUrl     = if ($env:RIGCONTROL_ZIP_URL) { $env:RIGCONTROL_ZIP_URL } else { "https://github.com/greenfirn/RigControl-public/archive/refs/heads/main.zip" }
$PythonUrl  = "https://www.python.org/ftp/python/3.11.9/python-3.11.9-amd64.exe"
$MosqUrl    = "https://mosquitto.org/files/binary/win64/mosquitto-2.1.2-install-windows-x64.exe"
$MosqExe    = Join-Path $env:ProgramFiles "mosquitto\mosquitto.exe"
$OpenSsl    = Join-Path $env:ProgramFiles "Git\usr\bin\openssl.exe"
$Utf8       = New-Object System.Text.UTF8Encoding($false)

function Step($t) { Write-Host ""; Write-Host "== $t ==" }
function Fail($t) { Write-Host "error: $t" -ForegroundColor Red; exit 1 }
function ValidIp($s) {
    if ($s -notmatch '^\d{1,3}(\.\d{1,3}){3}$') { return $false }
    foreach ($o in $s.Split('.')) { if ([int]$o -gt 255) { return $false } }
    return $true
}
function ValidPass($s) { return ($s.Length -ge 8 -and $s -match '^[A-Za-z0-9._+=:,@%^*!~?/-]+$') }
$PassRule = "at least 8 characters: letters, digits and . _ - + = : , @ % ^ * ! ~ ? / (no spaces, quotes, `$ or #)"
function ReadSecret($label) {
    while ($true) {
        $a = Read-Host "$label" -AsSecureString
        $p = [Runtime.InteropServices.Marshal]::PtrToStringAuto([Runtime.InteropServices.Marshal]::SecureStringToBSTR($a))
        if (-not (ValidPass $p)) { Write-Host "  must be $PassRule"; continue }
        $b = Read-Host "$label again" -AsSecureString
        $q = [Runtime.InteropServices.Marshal]::PtrToStringAuto([Runtime.InteropServices.Marshal]::SecureStringToBSTR($b))
        if ($p -eq $q) { return $p }
        Write-Host "  they do not match, try again"
    }
}
function Download($url, $out) {
    Write-Host "  downloading $url"
    try { Invoke-WebRequest -UseBasicParsing -Uri $url -OutFile $out } catch { Fail "download failed: $url ($($_.Exception.Message))" }
}
function Find-Python {
    foreach ($p in @("$env:ProgramFiles\Python311\python.exe", "$env:LOCALAPPDATA\Programs\Python\Python311\python.exe")) {
        if (Test-Path $p) { return $p }
    }
    $py = Get-Command py.exe -ErrorAction SilentlyContinue
    if ($py) {
        try {
            $o = & py.exe -3.11 -c "import sys;print(sys.executable)" 2>$null
            if ($LASTEXITCODE -eq 0 -and $o) { return ([string]$o).Trim() }
        } catch { }
    }
    return $null
}
function Set-EnvValue($file, $key, $value) {
    $text = [IO.File]::ReadAllText($file)
    $re = "(?m)^" + [regex]::Escape($key) + "=[^\r\n]*"
    if ($text -match $re) { $text = [regex]::Replace($text, $re, { param($m) "$key=$value" }) }
    else { $text = $text.TrimEnd() + "`r`n$key=$value`r`n" }
    [IO.File]::WriteAllText($file, $text, $Utf8)
}

# admin ?
$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $isAdmin) { Fail "run this in an administrator PowerShell (right click PowerShell, Run as administrator)" }

$EnvFile = Join-Path $Dir ".env"
$Stamp = Get-Date -Format "yyyyMMdd-HHmmss"
$Existing = Test-Path $EnvFile
if ($Update -and -not $Existing) { Fail "no existing install found in $Dir (looked for .env), run a new install with -Ip" }
if (-not $Update -and $Existing) {
    Write-Host "an install already exists in $Dir"
    $a = Read-Host "update it (keeps your settings) or replace the settings? (u = update, r = replace, q = quit)"
    if ($a -eq "u") { $Update = $true } elseif ($a -ne "r") { Write-Host "cancelled"; exit 0 }
}

# values for a new install
if (-not $Update) {
    if ($Ip -and -not (ValidIp $Ip)) { Fail "-Ip '$Ip' is not a valid IPv4 address" }
    while (-not $Ip) {
        $Ip = Read-Host "this PC's static IP address (for example 10.10.0.10)"
        if (-not (ValidIp $Ip)) { Write-Host "  not a valid IPv4 address"; $Ip = "" }
    }
    if ($Pass -and -not (ValidPass $Pass)) { Fail "-Pass must be $PassRule" }
    if (-not $Pass) { Write-Host "MQTT password (the workers and the dashboard use it, write it down):"; $Pass = ReadSecret "MQTT password" }
    $GmailPass = $GmailPass -replace ' ', ''
    if ($GmailUser -or $GmailPass -or $EmailTo) {
        if (-not $GmailUser) { Fail "email needs -GmailUser" }
        if (-not $GmailPass) { Fail "email needs -GmailPass" }
        if (-not $EmailTo) { $EmailTo = $GmailUser }
    }
}

# ---------- programs ----------
Step "1/4 programs (Python 3.11, Mosquitto, Git for Windows)"
$Tmp = Join-Path $env:TEMP "rigcontrol-install-$Stamp"
New-Item -ItemType Directory -Force $Tmp | Out-Null

$Py = Find-Python
if (-not $Py) {
    Write-Host "  installing Python 3.11"
    Download $PythonUrl "$Tmp\python.exe"
    $p = Start-Process "$Tmp\python.exe" -ArgumentList "/quiet InstallAllUsers=1 PrependPath=1 Include_launcher=1" -Wait -PassThru
    if ($p.ExitCode -ne 0) { Fail "the Python installer failed (exit $($p.ExitCode))" }
    $Py = Find-Python
    if (-not $Py) { Fail "Python 3.11 was installed but not found, open a new PowerShell and run this again" }
}
Write-Host "  python: $Py"

if (-not (Test-Path $MosqExe)) {
    Write-Host "  installing Mosquitto"
    Download $MosqUrl "$Tmp\mosquitto.exe"
    $p = Start-Process "$Tmp\mosquitto.exe" -ArgumentList "/S" -Wait -PassThru
    if ($p.ExitCode -ne 0 -or -not (Test-Path $MosqExe)) { Fail "the Mosquitto installer failed (exit $($p.ExitCode)), install it by hand from https://mosquitto.org/download/" }
}
Write-Host "  mosquitto: $MosqExe"
# the installer adds a windows service that does not work in user/password mode, the dashboard server starts mosquitto itself
$svc = Get-Service -Name mosquitto -ErrorAction SilentlyContinue
if ($svc) {
    Write-Host "  removing the mosquitto windows service (the dashboard server starts the broker itself)"
    if ($svc.Status -ne "Stopped") { Stop-Service mosquitto -Force -ErrorAction SilentlyContinue }
    & sc.exe delete mosquitto | Out-Null
}

if (-not (Test-Path $OpenSsl)) {
    Write-Host "  installing Git for Windows (provides openssl for the certificates)"
    $gitExe = "$Tmp\git.exe"
    $winget = Get-Command winget.exe -ErrorAction SilentlyContinue
    $done = $false
    if ($winget) {
        & winget.exe install --id Git.Git -e --silent --accept-package-agreements --accept-source-agreements | Out-Null
        $done = (Test-Path $OpenSsl)
    }
    if (-not $done) {
        try {
            $rel = Invoke-RestMethod -UseBasicParsing -Uri "https://api.github.com/repos/git-for-windows/git/releases/latest" -Headers @{ "User-Agent" = "rigcontrol-install" }
            $asset = $rel.assets | Where-Object { $_.name -match '^Git-.*-64-bit\.exe$' } | Select-Object -First 1
            Download $asset.browser_download_url $gitExe
            $p = Start-Process $gitExe -ArgumentList "/VERYSILENT /NORESTART" -Wait -PassThru
        } catch { Write-Host "  could not install Git automatically: $($_.Exception.Message)" }
    }
}
if (Test-Path $OpenSsl) { Write-Host "  openssl: $OpenSsl" } else { Write-Host "  WARNING: openssl not found, install Git for Windows from https://git-scm.com before the certificate step" -ForegroundColor Yellow }

# ---------- download ----------
Step "2/4 downloading the files"
Download $ZipUrl "$Tmp\rc.zip"
Expand-Archive -Path "$Tmp\rc.zip" -DestinationPath "$Tmp\rc" -Force
$Top = (Get-ChildItem "$Tmp\rc" -Directory | Select-Object -First 1).FullName
$Src = Join-Path $Top "rigcontrol_dashboard_server_windows"
if (-not (Test-Path $Src) -or -not (Test-Path (Join-Path $Top "static"))) { Fail "the download does not contain the server files" }

New-Item -ItemType Directory -Force $Dir | Out-Null
$Keep = @(".env", "rigcontrol_config.json", "accessKeys.csv", "notification_settings.json")
foreach ($f in Get-ChildItem $Src -File) {
    $dest = Join-Path $Dir $f.Name
    if ((Test-Path $dest) -and ($Keep -contains $f.Name -or $f.Extension -eq ".db")) { continue }
    Copy-Item $f.FullName $dest -Force
}
Copy-Item (Join-Path $Top "static") $Dir -Recurse -Force
if (-not (Test-Path (Join-Path $Dir "accessKeys.csv")) -and (Test-Path (Join-Path $Dir "accessKeys.csv.example"))) {
    Copy-Item (Join-Path $Dir "accessKeys.csv.example") (Join-Path $Dir "accessKeys.csv")
}
Write-Host "  files in $Dir"

# ---------- settings ----------
Step "3/4 settings (.env)"
if ($Update) {
    Copy-Item $EnvFile "$EnvFile.bak-$Stamp"
    $text = [IO.File]::ReadAllText($EnvFile)
    $added = @()
    foreach ($line in [IO.File]::ReadAllLines((Join-Path $Dir ".env.example"))) {
        if ($line -match '^([A-Z][A-Z0-9_]*)=') {
            $k = $Matches[1]
            if ($text -notmatch "(?m)^#?\s*$k=") { $text = $text.TrimEnd() + "`r`n$line`r`n"; $added += $k }
        }
    }
    if ($added.Count -gt 0) { [IO.File]::WriteAllText($EnvFile, $text, $Utf8); Write-Host "  added: $($added -join ' ') (backup: .env.bak-$Stamp)" }
    else { Remove-Item "$EnvFile.bak-$Stamp"; Write-Host "  nothing to add" }
} else {
    if (Test-Path $EnvFile) { Copy-Item $EnvFile "$EnvFile.bak-$Stamp"; Write-Host "  old .env kept as .env.bak-$Stamp" }
    Copy-Item (Join-Path $Dir ".env.example") $EnvFile -Force
    Set-EnvValue $EnvFile "MQTT_HOST" $Ip
    Set-EnvValue $EnvFile "MQTT_PASS" $Pass
    if ($ViewOnly) { Set-EnvValue $EnvFile "VIEW_ONLY_MODE" $ViewOnly }
    if ($GmailUser) {
        Set-EnvValue $EnvFile "EMAIL_ENABLED" "true"
        Set-EnvValue $EnvFile "GMAIL_USERNAME" $GmailUser
        Set-EnvValue $EnvFile "GMAIL_PASSWORD" $GmailPass
        Set-EnvValue $EnvFile "EMAIL_RECIPIENTS" $EmailTo
    }
    Write-Host "  .env written"
}

# ---------- python environment ----------
Step "4/4 python environment"
$Venv = Join-Path $Dir ".venv"
if (-not (Test-Path (Join-Path $Venv "Scripts\python.exe"))) {
    & $Py -m venv $Venv
    if ($LASTEXITCODE -ne 0) { Fail "could not create the python environment" }
}
$VenvPy = Join-Path $Venv "Scripts\python.exe"
& $VenvPy -m pip install --upgrade pip --quiet
& $VenvPy -m pip install -r (Join-Path $Dir "requirements.txt") --quiet
if ($LASTEXITCODE -ne 0) { Fail "could not install the python packages (see the output above)" }
Write-Host "  packages installed"
Remove-Item $Tmp -Recurse -Force -ErrorAction SilentlyContinue

Write-Host ""
if ($Update) {
    Write-Host "== updated =="
    Write-Host "your .env, rigcontrol_config.json, mosquitto settings and databases were not touched. restart the server (close it and run run.bat again)"
} else {
    Write-Host "== files installed =="
    Write-Host "next: the broker password, certificate and mosquitto.conf, then start the server with run.bat (README steps 2 to 5)"
    Write-Host "folder: $Dir"
}
