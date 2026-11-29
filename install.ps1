<#
  Claude Code remote setup - PASSWORD-PROTECTED loader (Windows PowerShell 5.1+ / PowerShell 7).

    irm https://raw.githubusercontent.com/NazmulGit/claude-code-remote-setup/main/install.ps1 | iex

  The real setup is encrypted (AES-256 + HMAC, key from PBKDF2-SHA256 600k) in payload/install.ps1.enc.
  This loader asks for the password, decrypts it in memory and runs it. Without the password the
  payload is unreadable. Options: set CRS_* env vars before running (see the README).
#>
& {
  $ErrorActionPreference = 'Stop'
  $base = if ($env:CRS_PAYLOAD_BASE) { $env:CRS_PAYLOAD_BASE } else { 'https://raw.githubusercontent.com/NazmulGit/claude-code-remote-setup/main/payload' }
  Write-Host "Claude Code remote setup (password protected)" -ForegroundColor White
  try {
    if ($base -match '^https?://') { $enc = (Invoke-WebRequest "$base/install.ps1.enc" -UseBasicParsing).Content }
    else { $enc = [IO.File]::ReadAllText((Join-Path $base 'install.ps1.enc')) }
    if ($enc -is [byte[]]) { $enc = [Text.Encoding]::ASCII.GetString($enc) }
  } catch { Write-Host "Could not download the setup: $($_.Exception.Message)" -ForegroundColor Red; return }
  $all = [Convert]::FromBase64String(($enc -replace '\s', ''))
  if ([Text.Encoding]::ASCII.GetString($all, 0, 4) -ne 'CRS1') { Write-Host 'Setup payload is damaged.' -ForegroundColor Red; return }
  $ib = $all[4..7]; if ([BitConverter]::IsLittleEndian) { [Array]::Reverse($ib) }; $iter = [BitConverter]::ToInt32($ib, 0)
  $salt = [byte[]]$all[8..23]; $iv = [byte[]]$all[24..39]
  $body = [byte[]]$all[0..($all.Length - 33)]; $mac = [byte[]]$all[($all.Length - 32)..($all.Length - 1)]
  $plain = $null
  for ($try = 1; $try -le 3 -and $null -eq $plain; $try++) {
    if ($env:CRS_PASSWORD) { $pw = $env:CRS_PASSWORD; $env:CRS_PASSWORD = $null }
    else {
      $s = Read-Host -AsSecureString 'Setup password'
      $b = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($s)
      try { $pw = [Runtime.InteropServices.Marshal]::PtrToStringBSTR($b) } finally { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($b) }
    }
    Write-Host '  checking...' -NoNewline
    $kdf = New-Object Security.Cryptography.Rfc2898DeriveBytes($pw, $salt, $iter, [Security.Cryptography.HashAlgorithmName]::SHA256)
    $k = $kdf.GetBytes(64); $kdf.Dispose(); $pw = $null
    $h = New-Object Security.Cryptography.HMACSHA256(,[byte[]]$k[32..63]); $calc = $h.ComputeHash($body); $h.Dispose()
    $d = 0; for ($i = 0; $i -lt 32; $i++) { $d = $d -bor ($calc[$i] -bxor $mac[$i]) }
    if ($d -ne 0) { Write-Host ' wrong password.' -ForegroundColor Red; continue }
    $aes = [Security.Cryptography.Aes]::Create(); $aes.Mode = 'CBC'; $aes.Padding = 'PKCS7'; $aes.Key = $k[0..31]; $aes.IV = $iv
    $ct = [byte[]]$all[40..($all.Length - 33)]
    $plain = [Text.Encoding]::UTF8.GetString($aes.CreateDecryptor().TransformFinalBlock($ct, 0, $ct.Length)); $aes.Dispose()
    Write-Host ' ok' -ForegroundColor Green
  }
  if ($null -eq $plain) { Write-Host 'Too many wrong passwords - stopped.' -ForegroundColor Red; return }
  $sb = [scriptblock]::Create($plain); $plain = $null
  & $sb @args
} @args
