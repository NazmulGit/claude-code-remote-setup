# crs-crypto.ps1 - password encryption for the Claude remote setup payloads.
# Format (base64 text):  "CRS1" | iter(4, big-endian) | salt(16) | iv(16) | AES-256-CBC ciphertext | HMAC-SHA256(32)
# Keys: PBKDF2-HMAC-SHA256(password, salt, iter) -> 64 bytes = encKey(32) | macKey(32). Encrypt-then-MAC.
# The same format is decrypted by install.ps1 (.NET) and install.sh (python3 hashlib + openssl).
# Works on Windows PowerShell 5.1 (.NET 4.7.2+) and PowerShell 7.

$script:CrsIter = 600000

function ConvertTo-CrsKeys([string]$Password, [byte[]]$Salt, [int]$Iter) {
  $kdf = New-Object Security.Cryptography.Rfc2898DeriveBytes($Password, $Salt, $Iter, [Security.Cryptography.HashAlgorithmName]::SHA256)
  try { $k = $kdf.GetBytes(64) } finally { $kdf.Dispose() }
  return ,$k
}

function Protect-CrsText([string]$Text, [string]$Password) {
  $rng = [Security.Cryptography.RandomNumberGenerator]::Create()
  $salt = New-Object byte[] 16; $iv = New-Object byte[] 16; $rng.GetBytes($salt); $rng.GetBytes($iv)
  $k = ConvertTo-CrsKeys $Password $salt $script:CrsIter
  $aes = [Security.Cryptography.Aes]::Create(); $aes.Mode = 'CBC'; $aes.Padding = 'PKCS7'
  $aes.Key = $k[0..31]; $aes.IV = $iv
  $plain = [Text.Encoding]::UTF8.GetBytes($Text)
  $ct = $aes.CreateEncryptor().TransformFinalBlock($plain, 0, $plain.Length); $aes.Dispose()
  $iterBytes = [BitConverter]::GetBytes([int]$script:CrsIter); if ([BitConverter]::IsLittleEndian) { [Array]::Reverse($iterBytes) }
  $body = [byte[]]([Text.Encoding]::ASCII.GetBytes('CRS1') + $iterBytes + $salt + $iv + $ct)
  $h = New-Object Security.Cryptography.HMACSHA256(,[byte[]]$k[32..63]); $mac = $h.ComputeHash($body); $h.Dispose()
  return [Convert]::ToBase64String([byte[]]($body + $mac), 'InsertLineBreaks')
}

function Unprotect-CrsText([string]$B64, [string]$Password) {
  $all = [Convert]::FromBase64String(($B64 -replace '\s', ''))
  if ($all.Length -lt 4 + 4 + 16 + 16 + 16 + 32 -or [Text.Encoding]::ASCII.GetString($all, 0, 4) -ne 'CRS1') { throw 'payload is damaged or not a CRS1 file' }
  $iterBytes = $all[4..7]; if ([BitConverter]::IsLittleEndian) { [Array]::Reverse($iterBytes) }
  $iter = [BitConverter]::ToInt32($iterBytes, 0)
  $salt = [byte[]]$all[8..23]; $iv = [byte[]]$all[24..39]
  $body = [byte[]]$all[0..($all.Length - 33)]; $mac = [byte[]]$all[($all.Length - 32)..($all.Length - 1)]
  $k = ConvertTo-CrsKeys $Password $salt $iter
  $h = New-Object Security.Cryptography.HMACSHA256(,[byte[]]$k[32..63]); $calc = $h.ComputeHash($body); $h.Dispose()
  $diff = 0; for ($i = 0; $i -lt 32; $i++) { $diff = $diff -bor ($calc[$i] -bxor $mac[$i]) }
  if ($diff -ne 0) { return $null }   # wrong password (or tampered file)
  $aes = [Security.Cryptography.Aes]::Create(); $aes.Mode = 'CBC'; $aes.Padding = 'PKCS7'; $aes.Key = $k[0..31]; $aes.IV = $iv
  $ct = [byte[]]$all[40..($all.Length - 33)]
  $plain = $aes.CreateDecryptor().TransformFinalBlock($ct, 0, $ct.Length); $aes.Dispose()
  return [Text.Encoding]::UTF8.GetString($plain)
}
