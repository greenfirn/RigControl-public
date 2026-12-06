# sets the signed commands options in rigcontrol_agent.conf on this Windows worker (the agent reads the conf for every command, no restart needed)
#   & ([scriptblock]::Create((irm https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_agent/windows/command-signing-set.ps1))) -Key PASTE_KEY
#   ... -Require     refuse every unsigned command (COMMAND_SIGN_REQUIRE=1)
#   ... -Optional    run unsigned commands again (COMMAND_SIGN_REQUIRE=0)
# run it from the rigcontrol folder (cd C:\rigcontrol), it edits rigcontrol_agent.conf there (or another one with -Conf path)
param(
    [string]$Key,
    [switch]$Require,
    [switch]$Optional,
    [string]$Conf = ""
)
$ErrorActionPreference = "Stop"
if (-not $Conf) { $Conf = if (Test-Path ".\rigcontrol_agent.conf") { (Resolve-Path ".\rigcontrol_agent.conf").Path } else { "C:\rigcontrol\rigcontrol_agent.conf" } }
if (-not (Test-Path $Conf)) { throw "$Conf not found, install the windows agent first (or use -Conf path)" }
if (-not $Key -and -not $Require -and -not $Optional) { throw "use -Key PASTE_KEY, -Require or -Optional" }
if ($Key -and $Key -notmatch '^[A-Za-z0-9+/=]+$') { throw "that does not look like a public key" }
$utf8 = New-Object System.Text.UTF8Encoding($false)
$text = [IO.File]::ReadAllText($Conf)
function Set-Option($text, $name, $value) {
    $line = "$name=$value"
    if ($text -match "(?m)^#?$name=") {
        $text = [regex]::Replace($text, "(?m)^#?$name=[^\r\n]*", { param($m) $line })
    } else {
        $text = $text.TrimEnd() + "`r`n$line`r`n"
    }
    Write-Host $line
    return $text
}
if ($Key)      { $text = Set-Option $text "COMMAND_SIGN_PUBKEY" $Key }
if ($Require)  { $text = Set-Option $text "COMMAND_SIGN_REQUIRE" "1" }
if ($Optional) { $text = Set-Option $text "COMMAND_SIGN_REQUIRE" "0" }
[IO.File]::WriteAllText($Conf, $text, $utf8)
