﻿<#
 dpi-fix.ps1 — Windows için. SNI tabanlı hız kısıtlamasını (DPI) byedpi ile aşar.
 Yönetici yetkisi GEREKMEZ (her şey kullanıcı hesabına kurulur).

 Kullanım:
   DPI-FIX.cmd dosyasına çift tıkla  →  menü açılır
   ya da:
   powershell -ExecutionPolicy Bypass -File .\dpi-fix.ps1            (menü)
   powershell -ExecutionPolicy Bypass -File .\dpi-fix.ps1 install
   powershell -ExecutionPolicy Bypass -File .\dpi-fix.ps1 uninstall
   powershell -ExecutionPolicy Bypass -File .\dpi-fix.ps1 status
   powershell -ExecutionPolicy Bypass -File .\dpi-fix.ps1 test
 Strateji değiştirmek için:  ... install -Strategy "--fake -1 --ttl 8"
#>
param(
  [ValidateSet('menu', 'install', 'uninstall', 'status', 'test')]
  [string]$Action = 'menu',
  [string]$Strategy = '--tlsrec 1+s',
  [int]$Port = 1080,
  [string]$Version = 'v0.17.3'
)

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
try { [Console]::OutputEncoding = [Text.Encoding]::UTF8 } catch { }

$Dir     = Join-Path $env:LOCALAPPDATA 'dpi-fix'
$Exe     = Join-Path $Dir 'ciadpi.exe'
$Backup  = Join-Path $Dir 'proxy-backup.json'
$PortFile = Join-Path $Dir 'port'
$PortTries = 20

# Port: -Port parametresi > daha önce kaydedilen > 1080
$PortGiven = $PSBoundParameters.ContainsKey('Port')
if (-not $PortGiven -and (Test-Path $PortFile)) {
  $saved = 0
  if ([int]::TryParse((Get-Content $PortFile -Raw).Trim(), [ref]$saved)) { $Port = $saved }
}
$RunKey  = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run'
$InetKey = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Internet Settings'
$FastApi = 'https://api.fast.com/netflix/speedtest/v2?https=true&token=YXNkZmFzZGxmbnNkYWZoYXNkZmhrYWxm&urlCount=1'

# ---------------------------------------------------------------- görünüm
$script:StepNo = 0; $script:Total = 0
$script:BannerShown = $false
$script:DoBackup = $true

function Step([string]$m) {
  $script:StepNo++
  Write-Host ''
  Write-Host (' [{0}/{1}] ' -f $script:StepNo, $script:Total) -ForegroundColor Cyan -NoNewline
  Write-Host $m -ForegroundColor White
}
function Ok([string]$m)   { Write-Host '   ✓ ' -ForegroundColor Green -NoNewline; Write-Host $m }
function Info([string]$m) { Write-Host '   • ' -ForegroundColor DarkGray -NoNewline; Write-Host $m -ForegroundColor DarkGray }
function Warn([string]$m) { Write-Host '   ! ' -ForegroundColor Yellow -NoNewline; Write-Host $m }

function Show-Banner {
  if ($script:BannerShown) { return }
  $script:BannerShown = $true
  Write-Host ''
  Write-Host @'
   ____    ____    ___          _____   ___  __  __
  |  _ \  |  _ \  |_ _|        |  ___| |_ _| \ \/ /
  | | | | | |_) |  | |   ____  | |_     | |   \  /
  | |_| | |  __/   | |  |____| |  _|    | |   /  \
  |____/  |_|     |___|        |_|     |___| /_/\_\
'@ -ForegroundColor Red
  Write-Host '  SNI kısıtlamasına son  ' -ForegroundColor White -NoNewline
  Write-Host '·  Netflix · YouTube · Instagram · TikTok · X' -ForegroundColor DarkGray
}

function Show-Finale {
  $b = 'Red'
  Write-Host ''
  Write-Host '  ╭──────────────────────────────────────╮' -ForegroundColor $b
  Write-Host '  │                                      │' -ForegroundColor $b
  Write-Host '  │' -ForegroundColor $b -NoNewline
  Write-Host '    ★  NE MUTLU TÜRKÜM DİYENE!  ★     ' -ForegroundColor White -NoNewline
  Write-Host '│' -ForegroundColor $b
  Write-Host '  │' -ForegroundColor $b -NoNewline
  Write-Host '          — Mustafa Kemal Atatürk     ' -ForegroundColor Gray -NoNewline
  Write-Host '│' -ForegroundColor $b
  Write-Host '  │                                      │' -ForegroundColor $b
  Write-Host '  ╰──────────────────────────────────────╯' -ForegroundColor $b
  Write-Host ''
}

# ---------------------------------------------------------------- yardımcılar
function Test-ProxyPort {
  try { $c = New-Object Net.Sockets.TcpClient; $c.Connect('127.0.0.1', $Port); $c.Close(); return $true }
  catch { return $false }
}

function Wait-ProxyPort {
  for ($i = 0; $i -lt 30; $i++) { if (Test-ProxyPort) { return $true }; Start-Sleep -Milliseconds 300 }
  return $false
}

# Site bölünmüş TLS kaydını reddederse (ör. bazı üniversite/kamu siteleri "illegal
# parameter" hatası döner) ciadpi o bağlantıyı otomatik olarak dokunmadan yeniden kurar.
$Fallback = '-A ssl_err'
function Get-CiArgs { "-i 127.0.0.1 -p $script:Port $Strategy $Fallback" }

# Port doluysa birer artırarak sıradaki boş portu bul ve kaydet.
function Select-Port {
  $start = $script:Port
  for ($p = $start; $p -lt $start + $PortTries; $p++) {
    $script:Port = $p
    if (-not (Test-ProxyPort)) {
      if ($p -ne $start) { Warn "Port $start dolu (başka bir program kullanıyor), $p kullanılacak" }
      New-Item -ItemType Directory -Force -Path $Dir | Out-Null
      Set-Content -Path $PortFile -Value $p -Encoding ASCII
      return
    }
  }
  throw "$start-$($start + $PortTries - 1) arası portların hepsi dolu. -Port <port> ile başka bir aralık dene."
}

# Sadece BİZİM kurduğumuz ciadpi.exe'yi durdur (yolu $Exe olan). Başka bir ciadpi'ye,
# başka programlara ve servislere dokunma.
function Stop-Ciadpi {
  Get-Process -Name 'ciadpi*' -ErrorAction SilentlyContinue |
    Where-Object { $_.Path -and ($_.Path -ieq $Exe) } |
    Stop-Process -Force -ErrorAction SilentlyContinue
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

# ---------------------------------------------------------------- adımlar
function Install-Binary {
  $arch = if ([Environment]::Is64BitOperatingSystem) { 'x86_64' } else { 'i686' }
  $num  = $Version -replace '^v0\.', ''
  $url  = "https://github.com/hufrea/byedpi/releases/download/$Version/byedpi-$num-$arch-w64.zip"
  $tmp  = Join-Path $env:TEMP ("dpi-fix-" + [guid]::NewGuid())
  New-Item -ItemType Directory -Force -Path $tmp, $Dir | Out-Null
  try {
    Info "byedpi $Version indiriliyor ($arch)"
    Invoke-WebRequest -UseBasicParsing -Uri $url -OutFile (Join-Path $tmp 'b.zip')
    Expand-Archive -Path (Join-Path $tmp 'b.zip') -DestinationPath $tmp -Force
    $f = Get-ChildItem -Path $tmp -Recurse -Filter 'ciadpi*.exe' | Select-Object -First 1
    if (-not $f) { throw 'Arşivde ciadpi.exe bulunamadı.' }
    Copy-Item $f.FullName $Exe -Force
    Ok "Kuruldu → $Exe"
  }
  finally { Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue }
}

function Set-SystemProxy {
  $cur = Get-ItemProperty -Path $InetKey
  if ($script:DoBackup -and -not (Test-Path $Backup)) {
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
  Ok "Windows sistem proxy'si → SOCKS 127.0.0.1:$Port"
}

function Restore-SystemProxy {
  if (Test-Path $Backup) {
    $b = Get-Content -Path $Backup -Raw | ConvertFrom-Json
    Set-ItemProperty -Path $InetKey -Name ProxyEnable -Value ([int]$b.ProxyEnable) -Type DWord
    foreach ($n in 'ProxyServer', 'ProxyOverride', 'AutoConfigURL') {
      if ($b.$n) { Set-ItemProperty -Path $InetKey -Name $n -Value $b.$n }
      else { Remove-ItemProperty -Path $InetKey -Name $n -ErrorAction SilentlyContinue }
    }
    Ok 'Proxy ayarları yedekten geri yüklendi'
  }
  else {
    Set-ItemProperty -Path $InetKey -Name ProxyEnable -Value 0 -Type DWord
    Ok 'Proxy kapatıldı'
  }
  Update-InternetSettings
}

# ---------------------------------------------------------------- hız testi
function Get-Mbps([string]$Url, [string[]]$Extra) {
  if (-not $Url) { return 0.0 }
  $out = & curl.exe -s -o NUL --max-time 12 @Extra -w '%{speed_download}' $Url
  $v = 0.0
  [void][double]::TryParse("$out", [Globalization.NumberStyles]::Float, [Globalization.CultureInfo]::InvariantCulture, [ref]$v)
  return [math]::Round($v * 8 / 1e6, 1)
}

function Measure-Speeds([string[]]$Extra) {
  $u = $null
  try {
    $json = (& curl.exe -s --max-time 10 @Extra $FastApi) -join ''
    $u = ($json | ConvertFrom-Json).targets[0].url -replace '/speedtest\?', '/speedtest/range/0-26214400?'
  } catch { }
  return @(
    (Get-Mbps $u $Extra),
    (Get-Mbps 'https://www.youtube.com/' $Extra),
    (Get-Mbps 'https://speed.cloudflare.com/__down?bytes=25000000' $Extra)
  )
}

function Write-SpeedRow([string]$Name, [double]$Before, [double]$After, [double]$Max) {
  $w = if ($Max -gt 0) { [int][math]::Round($After / $Max * 24) } else { 0 }
  $x = if ($Before -gt 0.05) { $After / $Before } else { 0 }
  $k = if ($x -ge 1.5) { '×' + [int][math]::Round($x) } else { '' }
  Write-Host ('   {0,-9} ' -f $Name) -NoNewline
  Write-Host ('{0,8:N1}' -f $Before) -ForegroundColor DarkGray -NoNewline
  Write-Host '  →  ' -NoNewline
  Write-Host ('{0,8:N1}' -f $After) -ForegroundColor Green -NoNewline
  Write-Host ' Mbit/s  ' -NoNewline
  Write-Host ('{0,-5} ' -f $k) -ForegroundColor Green -NoNewline
  Write-Host ('█' * $w) -ForegroundColor Green
}

function Invoke-SpeedTest {
  Write-Host '   ölçülüyor... (~30 sn)' -ForegroundColor DarkGray
  $before = Measure-Speeds @()
  if (-not (Test-ProxyPort)) {
    Warn 'Proxy kapalı; yalnızca proxysiz ölçüm yapıldı.'
    Write-Host ('   Netflix: {0}  YouTube: {1}  Genel: {2}  (Mbit/s)' -f $before[0], $before[1], $before[2])
    return
  }
  $after = Measure-Speeds @('--socks5-hostname', "127.0.0.1:$Port")
  $max = ($after | Measure-Object -Maximum).Maximum
  Write-Host ('   {0,-9} {1,8}     {2,8}' -f '', 'proxysiz', 'dpi-fix') -ForegroundColor DarkGray
  Write-SpeedRow 'Netflix' $before[0] $after[0] $max
  Write-SpeedRow 'YouTube' $before[1] $after[1] $max
  Write-SpeedRow 'Genel'   $before[2] $after[2] $max
}

# ---------------------------------------------------------------- yedek
function Request-Backup {
  if (Test-Path $Backup) {
    $script:DoBackup = $true; Ok "Önceki yedeğin duruyor, korunuyor → $Backup"; return
  }
  if (-not [Console]::IsInputRedirected) {
    Write-Host '   ? ' -ForegroundColor Cyan -NoNewline
    Write-Host 'Mevcut proxy ayarlarını yedekleyeyim mi? ' -NoNewline
    Write-Host '(geri dönerken bunlar yüklenir) ' -ForegroundColor DarkGray -NoNewline
    $a = Read-Host '[E/h]'
    $script:DoBackup = -not ($a -match '^(h|hayır|n|no)$')
  }
  if ($script:DoBackup) { Ok "Yedek alınacak → $Backup" }
  else { Info 'Yedek alınmayacak; geri dönerken proxy sadece kapatılır' }
}

# ---------------------------------------------------------------- menü
function Write-MenuItem([string]$Key, [string]$Color, [string]$Label, [string]$Hint) {
  Write-Host ('   {0}  ' -f $Key) -ForegroundColor $Color -NoNewline
  Write-Host ('{0,-24}' -f $Label) -NoNewline
  Write-Host $Hint -ForegroundColor DarkGray
}

function Show-Menu {
  Show-Banner
  Write-Host ''
  Write-MenuItem '1' 'Green'    'İnternetimi hızlandır' '→ kurar, arka planda çalıştırır, sistemi ayarlar'
  Write-MenuItem '2' 'Yellow'   'Orijinal haline dön'  '→ her şeyi kaldırır, yedeği geri yükler'
  Write-MenuItem '3' 'Cyan'     'Hız testi'            '→ proxysiz / proxyli karşılaştırma'
  Write-MenuItem '4' 'Cyan'     'Durum'                ''
  Write-MenuItem '0' 'DarkGray' 'Çıkış'                ''
  Write-Host ''
  $c = Read-Host '   Seçimin [1]'
  if (-not $c) { $c = '1' }
  switch ($c.Trim()) {
    '1' { Invoke-Install }
    '2' { Invoke-Uninstall }
    '3' { Write-Host ''; Invoke-SpeedTest; Write-Host '' }
    '4' { Show-Status }
    '0' { }
    default { throw "Geçersiz seçim: $c" }
  }
}

# ---------------------------------------------------------------- kaldırma / sıfırlama
function Test-Installed {
  (Test-Path $Dir) -or [bool](Get-ItemProperty -Path $RunKey -ErrorAction SilentlyContinue).'dpi-fix'
}
function Remove-Autostart {
  Remove-ItemProperty -Path $RunKey -Name 'dpi-fix' -ErrorAction SilentlyContinue
  Stop-Ciadpi
  Ok 'Otomatik başlatma kaldırıldı'
}
function Remove-Files {
  Remove-Item -Path $Dir -Recurse -Force -ErrorAction SilentlyContinue
  Ok 'Dosyalar silindi'
}

# Tekrar kurulumda eski kurulum tamamen kaldırılır (proxy yedekten geri yüklenir,
# otomatik başlatma ve dosyalar silinir), sonra her şey sıfırdan kurulur.
function Reset-Previous {
  if (-not (Test-Installed)) { Ok 'Önceki kurulum yok'; return }
  Restore-SystemProxy
  Remove-Autostart
  Remove-Files
  if (-not $PortGiven) { $script:Port = 1080 }
  Ok 'Eski kurulum kaldırıldı, sıfırdan kurulacak'
}

# ---------------------------------------------------------------- komutlar
function Invoke-Install {
  Show-Banner
  $script:Total = 6
  Info "Strateji: $Strategy"

  Step 'Eski kurulum sıfırlanıyor'
  Reset-Previous

  Step 'Yedek'
  Request-Backup

  Step 'byedpi indiriliyor'
  Install-Binary

  Step 'Arka plan servisi'
  Select-Port
  $ciArgs = Get-CiArgs
  # Oturum açılışında gizli pencerede otomatik başlat
  Set-ItemProperty -Path $RunKey -Name 'dpi-fix' -Value "conhost.exe --headless `"$Exe`" $ciArgs"
  Start-Process -FilePath $Exe -ArgumentList $ciArgs -WindowStyle Hidden
  if (-not (Wait-ProxyPort)) {
    throw "ciadpi başlamadı, port $Port açılmadı. Sistem proxy'sine dokunulmadı. (Antivirüs engellemiş olabilir.)"
  }
  Ok 'Oturum açılışında otomatik başlayacak'
  Ok "ciadpi çalışıyor → 127.0.0.1:$Port"

  Step "Sistem proxy'si"
  Set-SystemProxy

  Step 'Hız testi'
  Invoke-SpeedTest

  Write-Host ''
  Write-Host ' ✓ İnternetin hızlandı! ' -ForegroundColor Green -NoNewline
  Write-Host 'Tarayıcıyı yeniden başlat.  ' -NoNewline
  Write-Host 'Geri almak için: DPI-FIX.cmd → 2' -ForegroundColor DarkGray
  Show-Finale
}

function Invoke-Uninstall {
  Show-Banner
  $script:Total = 3
  Step "Sistem proxy'si geri alınıyor"
  Restore-SystemProxy
  Step 'Servis kaldırılıyor'
  Remove-Autostart
  Step 'Dosyalar siliniyor'
  Remove-Files
  Write-Host ''
  Write-Host ' ✓ Kaldırıldı, her şey eski haline döndü.' -ForegroundColor Green
  Write-Host ''
}

function Show-Status {
  Show-Banner
  Write-Host ''
  if (Test-ProxyPort) { Ok "Proxy çalışıyor → 127.0.0.1:$Port" } else { Warn "Proxy çalışmıyor (port $Port kapalı)" }
  if (Test-Path $Exe) { Ok "Binary → $Exe" } else { Warn 'Binary kurulu değil' }
  $p = Get-ItemProperty -Path $InetKey
  Info "ProxyEnable=$($p.ProxyEnable)  ProxyServer=$($p.ProxyServer)"
  $r = (Get-ItemProperty -Path $RunKey -ErrorAction SilentlyContinue).'dpi-fix'
  Info "Otomatik başlatma: $(if ($r) { 'açık' } else { 'kapalı' })"
  Write-Host ''
}

try {
  switch ($Action) {
    'menu'      { Show-Menu }
    'install'   { Invoke-Install }
    'uninstall' { Invoke-Uninstall }
    'status'    { Show-Status }
    'test'      { Show-Banner; Write-Host ''; Invoke-SpeedTest; Write-Host '' }
  }
}
catch {
  Write-Host ''
  Write-Host " ✗ $($_.Exception.Message)" -ForegroundColor Red
  Write-Host ''
  exit 1
}
