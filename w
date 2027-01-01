# Windows, in PowerShell:  irm https://wasneak.github.io/rd/w | iex
# Asks for the page password, unlocks the setup files and runs the Windows one
# (it asks for admin itself).
& {
  $ErrorActionPreference = 'Stop'
  $ProgressPreference = 'SilentlyContinue'
  [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
  $base = if ($env:RD_BASE) { $env:RD_BASE } else { 'https://wasneak.github.io/rd' }
  $dir = Join-Path ([IO.Path]::GetTempPath()) 'rustdesk-setup'
  New-Item -ItemType Directory -Force -Path $dir | Out-Null
  $encFile = Join-Path $dir 'setup-win.enc'
  $zipFile = Join-Path $dir 'setup-win.zip'
  Invoke-WebRequest -UseBasicParsing "$base/setup-win.enc" -OutFile $encFile
  $raw = [IO.File]::ReadAllBytes($encFile)   # "Salted__", 8 bytes of salt, then the data
  $salt = [byte[]]$raw[8..15]

  $ok = $false
  for ($try = 0; $try -lt 3 -and -not $ok; $try++) {
    if ($env:RD_PASSWORD) { $pw = $env:RD_PASSWORD; $try = 3 }
    else { $pw = (New-Object Net.NetworkCredential('', (Read-Host 'Setup password' -AsSecureString))).Password }
    Write-Host 'Checking...'
    try {
      $kdf = New-Object Security.Cryptography.Rfc2898DeriveBytes($pw, $salt, 600000, [Security.Cryptography.HashAlgorithmName]::SHA256)
      $aes = [Security.Cryptography.Aes]::Create()   # CBC + PKCS7 by default
      $aes.Key = $kdf.GetBytes(32)
      $aes.IV = $kdf.GetBytes(16)
      $zip = $aes.CreateDecryptor().TransformFinalBlock($raw, 16, $raw.Length - 16)
      $ok = $zip[0] -eq 0x50 -and $zip[1] -eq 0x4B   # "PK": it really is a zip
    } catch {
      if ($_.Exception.GetBaseException() -isnot [Security.Cryptography.CryptographicException]) { throw }
    }
    if (-not $ok) { Write-Host 'Wrong password.' }
  }
  if (-not $ok) { return }
  [IO.File]::WriteAllBytes($zipFile, $zip)
  Expand-Archive -Force -Path $zipFile -DestinationPath $dir
  if ($env:RD_CHECK) { Get-Item (Join-Path $dir 'setup-client-windows.ps1') | ForEach-Object { "unlocked $($_.Name)" }; return }   # used by the tests
  powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $dir 'setup-client-windows.ps1')
}
