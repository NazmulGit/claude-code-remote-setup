<#
  unlock.ps1 - restore the plain scripts into src\ from payload\*.enc (needs the CURRENT password).
  Use on a fresh clone before editing the setup or changing the password.
#>
$ErrorActionPreference = 'Stop'
$repo = Split-Path $PSScriptRoot -Parent
. (Join-Path $PSScriptRoot 'crs-crypto.ps1')
$s = Read-Host -AsSecureString 'Current setup password'
$b = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($s)
try { $pw = [Runtime.InteropServices.Marshal]::PtrToStringBSTR($b) } finally { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($b) }
New-Item -ItemType Directory -Force (Join-Path $repo 'src') | Out-Null
foreach ($f in 'install.ps1','install.sh') {
  $plain = Unprotect-CrsText ([IO.File]::ReadAllText((Join-Path $repo "payload\$f.enc"))) $pw
  if ($null -eq $plain) { throw 'Wrong password.' }
  [IO.File]::WriteAllText((Join-Path $repo "src\$f"), $plain, (New-Object Text.UTF8Encoding($false)))
  Write-Host "  restored src\$f" -ForegroundColor Green
}
