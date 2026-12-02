<#
 dpi-fix.ps1 — Windows için. SNI tabanlı hız kısıtlamasını (DPI) byedpi ile aşar.
 Yönetici yetkisi GEREKMEZ (her şey kullanıcı hesabına kurulur).

 Kullanım:
   powershell -ExecutionPolicy Bypass -File .\dpi-fix.ps1 install
   powershell -ExecutionPolicy Bypass -File .\dpi-fix.ps1 uninstall
   powershell -ExecutionPolicy Bypass -File .\dpi-fix.ps1 status
   powershell -ExecutionPolicy Bypass -File .\dpi-fix.ps1 test
 Strateji değiştirmek için:  ... install -Strategy "--fake -1 --ttl 8"
 (Ya da sadece KUR-windows.cmd / KALDIR-windows.cmd dosyalarına çift tıkla.)
#>
param(
  [ValidateSet('install', 'uninstall', 'status', 'test')]
  [string]$Action = 'install',
  [string]$Strategy = '--tlsrec 1+s',
  [int]$Port = 1080,
  [string]$Version = 'v0.17.3'
)

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

$Dir     = Join-Path $env:LOCALAPPDATA 'dpi-fix'
$Exe     = Join-Path $Dir 'ciadpi.exe'
$Backup  = Join-Path $Dir 'proxy-backup.json'
$RunKey  = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run'
$InetKey = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Internet Settings'
$CiArgs  = "-i 127.0.0.1 -p $Port $Strategy"

function Say([string]$m)  { Write-Host "==> $m" -ForegroundColor Green }
function Warn([string]$m) { Write-Host "[!] $m" -ForegroundColor Yellow }

function Test-ProxyPort {
  try { $c = New-Object Net.Sockets.TcpClient; $c.Connect('127.0.0.1', $Port); $c.Close(); return $true }
  catch { return $false }
}

function Wait-ProxyPort {
  for ($i = 0; $i -lt 30; $i++) { if (Test-ProxyPort) { return $true }; Start-Sleep -Milliseconds 300 }
  return $false
}

function Stop-Ciadpi {
  Get-Process -Name 'ciadpi*' -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
  Start-Sleep -Milliseconds 500
}

# Proxy değişikliğini açık uygulamalara (Edge, Chrome...) hemen bildirir.
function Update-InternetSettings {
  if (-not ('DpiFix.WinInet' -as [type])) {
    Add-Type -Namespace DpiFix -Name WinInet -MemberDefinition @'
[DllImport("wininet.dll", SetLastError = true)]
public static extern bool InternetSetOption(System.IntPtr h, int o, System.IntPtr b, int l);
'@
  }
  [void][DpiFix.WinInet]::InternetSetOption([IntPtr]::Zero, 39, [IntPtr]::Zero, 0)  # SETTINGS_CHANGED
  [void][DpiFix.WinInet]::InternetSetOption([IntPtr]::Zero, 37, [IntPtr]::Zero, 0)  # REFRESH
}

function Install-Binary {
  $arch = if ([Environment]::Is64BitOperatingSystem) { 'x86_64' } else { 'i686' }
  $num  = $Version -replace '^v0\.', ''
  $url  = "https://github.com/hufrea/byedpi/releases/download/$Version/byedpi-$num-$arch-w64.zip"
  $tmp  = Join-Path $env:TEMP ("dpi-fix-" + [guid]::NewGuid())
  New-Item -ItemType Directory -Force -Path $tmp, $Dir | Out-Null
  try {
    Say "byedpi $Version indiriliyor ($arch)..."
    Invoke-WebRequest -UseBasicParsing -Uri $url -OutFile (Join-Path $tmp 'b.zip')
    Expand-Archive -Path (Join-Path $tmp 'b.zip') -DestinationPath $tmp -Force
    $f = Get-ChildItem -Path $tmp -Recurse -Filter 'ciadpi*.exe' | Select-Object -First 1
    if (-not $f) { throw 'Arşivde ciadpi.exe bulunamadı.' }
    Copy-Item $f.FullName $Exe -Force
  }
  finally { Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue }
}

function Set-SystemProxy {
  $cur = Get-ItemProperty -Path $InetKey
  if (-not (Test-Path $Backup)) {
    [pscustomobject]@{
      ProxyEnable   = $cur.ProxyEnable
      ProxyServer   = $cur.ProxyServer
      ProxyOverride = $cur.ProxyOverride
      AutoConfigURL = $cur.AutoConfigURL
    } | ConvertTo-Json | Set-Content -Path $Backup -Encoding UTF8
  }
  $bypass = @('<local>', 'localhost', '127.*', '10.*', '192.168.*', '169.254.*') +
            (16..31  | ForEach-Object { "172.$_.*" }) +
            (64..127 | ForEach-Object { "100.$_.*" })
  Set-ItemProperty -Path $InetKey -Name ProxyEnable   -Value 1 -Type DWord
  Set-ItemProperty -Path $InetKey -Name ProxyServer   -Value "socks=127.0.0.1:$Port"
  Set-ItemProperty -Path $InetKey -Name ProxyOverride -Value ($bypass -join ';')
  Remove-ItemProperty -Path $InetKey -Name AutoConfigURL -ErrorAction SilentlyContinue
  Update-InternetSettings
  Say 'Windows sistem proxy''si ayarlandı.'
}

function Restore-SystemProxy {
  if (Test-Path $Backup) {
    $b = Get-Content -Path $Backup -Raw | ConvertFrom-Json
    Set-ItemProperty -Path $InetKey -Name ProxyEnable -Value ([int]$b.ProxyEnable) -Type DWord
    foreach ($n in 'ProxyServer', 'ProxyOverride', 'AutoConfigURL') {
      if ($b.$n) { Set-ItemProperty -Path $InetKey -Name $n -Value $b.$n }
      else { Remove-ItemProperty -Path $InetKey -Name $n -ErrorAction SilentlyContinue }
    }
  }
  else {
    Set-ItemProperty -Path $InetKey -Name ProxyEnable -Value 0 -Type DWord
  }
  Update-InternetSettings
  Say 'Windows proxy ayarları geri yüklendi.'
}

function Get-Speed([string]$Url, [string[]]$Extra) {
  if (-not $Url) { return '  alınamadı  ' }
  $out = & curl.exe -s -o NUL --max-time 12 @Extra -w '%{speed_download}' $Url
  $v = 0.0; [void][double]::TryParse("$out", [Globalization.NumberStyles]::Float, [Globalization.CultureInfo]::InvariantCulture, [ref]$v)
  return ('{0,6:N1} Mbit/s' -f ($v * 8 / 1e6))
}

function Invoke-SpeedTest {
  $api = 'https://api.fast.com/netflix/speedtest/v2?https=true&token=YXNkZmFzZGxmbnNkYWZoYXNkZmhrYWxm&urlCount=1'
  foreach ($mode in 'Proxysiz', 'Proxyli') {
    $extra = @()
    if ($mode -eq 'Proxyli') {
      if (-not (Test-ProxyPort)) { Warn 'Proxy kapalı, proxyli test atlandı.'; continue }
      $extra = @('--socks5-hostname', "127.0.0.1:$Port")
    }
    $u = $null
    try {
      $json = (& curl.exe -s --max-time 10 @extra $api) -join ''
      $u = ($json | ConvertFrom-Json).targets[0].url -replace '/speedtest\?', '/speedtest/range/0-26214400?'
    } catch { }
    $nf = Get-Speed $u $extra
    $yt = Get-Speed 'https://www.youtube.com/' $extra
    $cf = Get-Speed 'https://speed.cloudflare.com/__down?bytes=25000000' $extra
    Write-Host ('{0,-8} Netflix: {1} | YouTube: {2} | Genel: {3}' -f $mode, $nf, $yt, $cf)
  }
}

function Invoke-Install {
  Say "Strateji: $Strategy  |  Port: $Port"
  Stop-Ciadpi
  Install-Binary

  # Oturum açılışında gizli pencerede otomatik başlat
  Set-ItemProperty -Path $RunKey -Name 'dpi-fix' -Value "conhost.exe --headless `"$Exe`" $CiArgs"
  Start-Process -FilePath $Exe -ArgumentList $CiArgs -WindowStyle Hidden

  if (-not (Wait-ProxyPort)) {
    throw "ciadpi başlamadı, port $Port açılmadı. Sistem proxy'sine dokunulmadı. (Antivirüs engellemiş olabilir.)"
  }
  Say "ciadpi çalışıyor: 127.0.0.1:$Port"
  Set-SystemProxy
  Write-Host ''
  Invoke-SpeedTest
  Write-Host ''
  Say 'Bitti. Tarayıcıyı yeniden başlat. Geri almak için: KALDIR-windows.cmd'
  Write-Host ''
  Write-Host '   ★  NE MUTLU TÜRKÜM DİYENE!  ★' -ForegroundColor White -BackgroundColor DarkRed
  Write-Host '                    — Mustafa Kemal Atatürk' -ForegroundColor Red
  Write-Host ''
}

function Invoke-Uninstall {
  Restore-SystemProxy
  Remove-ItemProperty -Path $RunKey -Name 'dpi-fix' -ErrorAction SilentlyContinue
  Stop-Ciadpi
  Remove-Item -Path $Dir -Recurse -Force -ErrorAction SilentlyContinue
  Say 'Kaldırıldı, her şey eski haline döndü.'
}

function Show-Status {
  if (Test-ProxyPort) { Say "Proxy çalışıyor: 127.0.0.1:$Port" } else { Warn "Proxy çalışmıyor (port $Port kapalı)." }
  $p = Get-ItemProperty -Path $InetKey
  Write-Host "    ProxyEnable=$($p.ProxyEnable)  ProxyServer=$($p.ProxyServer)"
  $r = (Get-ItemProperty -Path $RunKey -ErrorAction SilentlyContinue).'dpi-fix'
  Write-Host "    Otomatik başlatma: $(if ($r) { 'açık' } else { 'kapalı' })"
}

switch ($Action) {
  'install'   { Invoke-Install }
  'uninstall' { Invoke-Uninstall }
  'status'    { Show-Status }
  'test'      { Invoke-SpeedTest }
}
