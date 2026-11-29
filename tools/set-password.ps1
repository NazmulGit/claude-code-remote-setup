<#
  set-password.ps1 - set or CHANGE the password of the Claude remote setup.

  Re-encrypts src\install.ps1 and src\install.sh into payload\*.enc with a new password, then
  (unless -NoPush) commits and pushes to GitHub. From then on only the new password works.
  The plain scripts in src\ are local-only (git-ignored) and never leave this PC.

  Usage (PowerShell, from anywhere):
    D:\Code_Dev\Scripts\Claude-Remote-Setup\tools\set-password.ps1            # asks twice, hidden
    ...\set-password.ps1 -NoPush                                               # encrypt only
  If src\ is missing (e.g. a fresh clone), run tools\unlock.ps1 first to restore it with the CURRENT password.
#>
param([switch]$NoPush, [string]$PasswordFile)
$ErrorActionPreference = 'Stop'
$repo = Split-Path $PSScriptRoot -Parent
. (Join-Path $PSScriptRoot 'crs-crypto.ps1')

function Read-Plain($prompt) {
  $s = Read-Host -AsSecureString $prompt
  $b = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($s)
  try { [Runtime.InteropServices.Marshal]::PtrToStringBSTR($b) } finally { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($b) }
}

foreach ($f in 'install.ps1','install.sh') { if (-not (Test-Path (Join-Path $repo "src\$f"))) { throw "src\$f missing - run tools\unlock.ps1 first" } }

if ($PasswordFile) { $pw = (Get-Content $PasswordFile -Raw).Trim() }
else {
  $pw = Read-Plain 'New setup password'
  $pw2 = Read-Plain 'Repeat new password'
  if ($pw -cne $pw2) { throw 'Passwords do not match - nothing changed.' }
}
if ($pw.Length -lt 10) { throw 'Use at least 10 characters (a short phrase is best).' }

# Secrets/code filled into the payload at encryption time (src\ keeps placeholders only)
$lanKeyFile = 'D:\Agent\hermes\secrets\claude_remote_setup_lan_key.txt'   # Dario LAN key 'claude-remote-setup'
if (-not (Test-Path $lanKeyFile)) { throw "LAN key file missing: $lanKeyFile" }
$lanKey = (Get-Content $lanKeyFile -Raw).Trim()
if ($lanKey -notmatch '^dlk_[A-Za-z0-9_-]{20,}$') { throw 'LAN key file does not look like a dlk_ key' }
$relayB64 = [Convert]::ToBase64String([IO.File]::ReadAllBytes((Join-Path $repo 'src\relay.js')))

New-Item -ItemType Directory -Force (Join-Path $repo 'payload') | Out-Null
foreach ($f in 'install.ps1','install.sh') {
  $plain = [IO.File]::ReadAllText((Join-Path $repo "src\$f"), [Text.Encoding]::UTF8)
  if ($plain[0] -eq [char]0xFEFF) { $plain = $plain.Substring(1) }
  foreach ($ph in '__CRS_LAN_KEY__','__CRS_RELAY_JS_B64__') { if ($plain.IndexOf($ph) -lt 0) { throw "placeholder $ph missing in src\$f" } }
  $plain = $plain.Replace('__CRS_LAN_KEY__', $lanKey).Replace('__CRS_RELAY_JS_B64__', $relayB64)
  $enc = Protect-CrsText $plain $pw
  if ((Unprotect-CrsText $enc $pw) -cne $plain) { throw "self-check failed for $f" }
  [IO.File]::WriteAllText((Join-Path $repo "payload\$f.enc"), $enc + "`n", (New-Object Text.UTF8Encoding($false)))
  Write-Host "  encrypted src\$f -> payload\$f.enc" -ForegroundColor Green
}
$pw = $null; $pw2 = $null

if (-not $NoPush) {
  Push-Location $repo
  try {
    git add payload/install.ps1.enc payload/install.sh.enc
    git commit -q -m "Rotate setup password / update encrypted payload ($(Get-Date -Format 'yyyy-MM-dd HH:mm'))"
    git push -q -u origin HEAD:main
    if ($LASTEXITCODE -ne 0) { throw 'git push failed - the new password is NOT live yet' }
    if ((git rev-parse HEAD) -ne ((git ls-remote origin refs/heads/main) -split '\s')[0]) { throw 'push did not land on origin/main' }
    Write-Host "  pushed. New password is live (GitHub raw cache can take up to ~5 min)." -ForegroundColor Green
  } finally { Pop-Location }
}
