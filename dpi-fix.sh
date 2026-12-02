#!/usr/bin/env bash
# dpi-fix.sh — SNI tabanlı hız kısıtlamasını (DPI) byedpi ile aşar. Linux + macOS.
#
#   ./dpi-fix.sh install     kur, arka planda servis olarak başlat, sistem proxy'sini ayarla
#   ./dpi-fix.sh uninstall   her şeyi eski haline getir
#   ./dpi-fix.sh status      durum
#   ./dpi-fix.sh test        proxyli / proxysiz hız karşılaştırması
#
# Ayarlar ortam değişkeniyle değiştirilebilir:
#   DPI_STRATEGY="--tlsrec 1+s"   DPI_PORT=1080   BYEDPI_VERSION=v0.17.3
#   ör: DPI_STRATEGY="--fake -1 --ttl 8" ./dpi-fix.sh install
set -euo pipefail

VERSION="${BYEDPI_VERSION:-v0.17.3}"
PORT="${DPI_PORT:-1080}"
STRATEGY="${DPI_STRATEGY:---tlsrec 1+s}"
read -r -a STRAT <<<"$STRATEGY"
ARGS=(-i 127.0.0.1 -p "$PORT" "${STRAT[@]}")

BIN_DIR="$HOME/.local/bin"
BIN="$BIN_DIR/ciadpi"
CONF_DIR="$HOME/.config/dpi-fix"
OS="$(uname -s)"
TMPD="$(mktemp -d)"
trap 'rm -rf "$TMPD"' EXIT

SYSTEMD_UNIT="$HOME/.config/systemd/user/dpi-fix.service"
XDG_AUTOSTART="$HOME/.config/autostart/dpi-fix.desktop"
MAC_PLIST="$HOME/Library/LaunchAgents/com.dpifix.ciadpi.plist"

say()  { printf '\033[1;32m==>\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m[!]\033[0m %s\n' "$*" >&2; }
die()  { printf '\033[1;31m[x]\033[0m %s\n' "$*" >&2; exit 1; }
need() { command -v "$1" >/dev/null 2>&1 || die "'$1' gerekli ama bulunamadı."; }

port_open() { (exec 3<>"/dev/tcp/127.0.0.1/$PORT") 2>/dev/null; }
wait_port() { local i; for i in $(seq 1 30); do port_open && return 0; sleep 0.3; done; return 1; }
stop_ciadpi() { pkill -u "$(id -u)" -x ciadpi 2>/dev/null || true; sleep 0.5; }

# ---------------------------------------------------------------- binary
install_binary_linux() {
  local arch
  case "$(uname -m)" in
    x86_64|amd64)  arch=x86_64 ;;
    aarch64|arm64) arch=aarch64 ;;
    armv7*)        arch=armv7l ;;
    armv6*)        arch=armv6 ;;
    i?86)          arch=i686 ;;
    *) die "Desteklenmeyen mimari: $(uname -m)" ;;
  esac
  local url="https://github.com/hufrea/byedpi/releases/download/${VERSION}/byedpi-${VERSION#v0.}-${arch}.tar.gz"
  say "byedpi $VERSION indiriliyor ($arch)..."
  curl -fsSL --retry 3 -o "$TMPD/b.tgz" "$url" || die "İndirilemedi: $url"
  tar -xzf "$TMPD/b.tgz" -C "$TMPD"
  local f; f="$(find "$TMPD" -type f -name 'ciadpi*' | head -n1)"
  [ -n "$f" ] || die "Arşivde ciadpi bulunamadı."
  mkdir -p "$BIN_DIR"; cp "$f" "$BIN.new"; chmod 755 "$BIN.new"; mv -f "$BIN.new" "$BIN"
}

install_binary_macos() {
  if ! xcode-select -p >/dev/null 2>&1; then
    xcode-select --install >/dev/null 2>&1 || true
    die "Xcode Command Line Tools gerekli. Açılan pencereden kurulumu bitir, sonra scripti tekrar çalıştır."
  fi
  need make; need cc
  say "byedpi $VERSION kaynak koddan derleniyor..."
  curl -fsSL --retry 3 -o "$TMPD/src.tgz" "https://github.com/hufrea/byedpi/archive/refs/tags/${VERSION}.tar.gz" \
    || die "Kaynak kod indirilemedi."
  tar -xzf "$TMPD/src.tgz" -C "$TMPD"
  local src; src="$(find "$TMPD" -maxdepth 1 -type d -name 'byedpi-*' | head -n1)"
  [ -n "$src" ] || die "Kaynak klasörü bulunamadı."
  make -C "$src" >/dev/null || die "Derleme başarısız."
  mkdir -p "$BIN_DIR"; cp "$src/ciadpi" "$BIN.new"; chmod 755 "$BIN.new"; mv -f "$BIN.new" "$BIN"
}

# ---------------------------------------------------------------- servis
setup_service_linux() {
  if command -v systemctl >/dev/null 2>&1 && systemctl --user show-environment >/dev/null 2>&1; then
    mkdir -p "$(dirname "$SYSTEMD_UNIT")"
    cat >"$SYSTEMD_UNIT" <<EOF
[Unit]
Description=dpi-fix (byedpi SOCKS proxy)
After=network-online.target

[Service]
ExecStart=$BIN ${ARGS[*]}
Restart=always
RestartSec=3

[Install]
WantedBy=default.target
EOF
    systemctl --user daemon-reload
    systemctl --user enable dpi-fix.service >/dev/null 2>&1
    systemctl --user restart dpi-fix.service
    say "systemd kullanıcı servisi kuruldu (dpi-fix.service)."
  else
    mkdir -p "$(dirname "$XDG_AUTOSTART")"
    cat >"$XDG_AUTOSTART" <<EOF
[Desktop Entry]
Type=Application
Name=dpi-fix
Exec=$BIN ${ARGS[*]}
X-GNOME-Autostart-enabled=true
NoDisplay=true
EOF
    nohup "$BIN" "${ARGS[@]}" >/dev/null 2>&1 &
    say "systemd yok; oturum açılışında başlatılacak (XDG autostart)."
  fi
}

remove_service_linux() {
  if command -v systemctl >/dev/null 2>&1 && [ -f "$SYSTEMD_UNIT" ]; then
    systemctl --user disable --now dpi-fix.service >/dev/null 2>&1 || true
    rm -f "$SYSTEMD_UNIT"
    systemctl --user daemon-reload || true
  fi
  rm -f "$XDG_AUTOSTART"
}

setup_service_macos() {
  mkdir -p "$(dirname "$MAC_PLIST")"
  {
    echo '<?xml version="1.0" encoding="UTF-8"?>'
    echo '<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">'
    echo '<plist version="1.0"><dict>'
    echo '  <key>Label</key><string>com.dpifix.ciadpi</string>'
    echo '  <key>ProgramArguments</key><array>'
    echo "    <string>$BIN</string>"
    local a; for a in "${ARGS[@]}"; do echo "    <string>$a</string>"; done
    echo '  </array>'
    echo '  <key>RunAtLoad</key><true/>'
    echo '  <key>KeepAlive</key><true/>'
    echo '</dict></plist>'
  } >"$MAC_PLIST"
  launchctl bootout "gui/$(id -u)" "$MAC_PLIST" 2>/dev/null || true
  launchctl bootstrap "gui/$(id -u)" "$MAC_PLIST"
  say "LaunchAgent kuruldu (com.dpifix.ciadpi)."
}

remove_service_macos() {
  launchctl bootout "gui/$(id -u)" "$MAC_PLIST" 2>/dev/null || true
  rm -f "$MAC_PLIST"
}

# ---------------------------------------------------------------- sistem proxy'si
has_gnome_proxy() {
  command -v gsettings >/dev/null 2>&1 && gsettings list-schemas 2>/dev/null | grep -qx org.gnome.system.proxy
}
kde_writer() { command -v kwriteconfig6 || command -v kwriteconfig5 || true; }

set_proxy_linux() {
  local done=0
  mkdir -p "$CONF_DIR"
  if has_gnome_proxy; then
    [ -f "$CONF_DIR/gnome.bak" ] || gsettings list-recursively org.gnome.system.proxy >"$CONF_DIR/gnome.bak"
    gsettings set org.gnome.system.proxy.http  host ''
    gsettings set org.gnome.system.proxy.https host ''
    gsettings set org.gnome.system.proxy.ftp   host ''
    gsettings set org.gnome.system.proxy.socks host '127.0.0.1'
    gsettings set org.gnome.system.proxy.socks port "$PORT"
    gsettings set org.gnome.system.proxy ignore-hosts \
      "['localhost','127.0.0.0/8','::1','10.0.0.0/8','172.16.0.0/12','192.168.0.0/16','100.64.0.0/10','169.254.0.0/16','*.local']"
    gsettings set org.gnome.system.proxy mode 'manual'
    say "GNOME sistem proxy'si ayarlandı."; done=1
  fi
  local kw; kw="$(kde_writer)"
  if [ -n "$kw" ] && [[ "${XDG_CURRENT_DESKTOP:-}" == *KDE* ]]; then
    local rc="$HOME/.config/kioslaverc"
    if [ ! -f "$CONF_DIR/kioslaverc.bak" ] && [ ! -f "$CONF_DIR/kioslaverc.none" ]; then
      if [ -f "$rc" ]; then cp "$rc" "$CONF_DIR/kioslaverc.bak"; else touch "$CONF_DIR/kioslaverc.none"; fi
    fi
    "$kw" --file kioslaverc --group 'Proxy Settings' --key ProxyType 1
    "$kw" --file kioslaverc --group 'Proxy Settings' --key httpProxy ''
    "$kw" --file kioslaverc --group 'Proxy Settings' --key httpsProxy ''
    "$kw" --file kioslaverc --group 'Proxy Settings' --key socksProxy "socks://127.0.0.1 $PORT"
    "$kw" --file kioslaverc --group 'Proxy Settings' --key NoProxyFor \
      'localhost,127.0.0.0/8,::1,10.0.0.0/8,172.16.0.0/12,192.168.0.0/16,100.64.0.0/10,169.254.0.0/16'
    dbus-send --type=signal /KIO/Scheduler org.kde.KIO.Scheduler.reparseSlaveConfiguration string:'' 2>/dev/null || true
    say "KDE sistem proxy'si ayarlandı."; done=1
  fi
  if [ "$done" = 0 ]; then
    warn "Masaüstü proxy ayarı bulunamadı (GNOME/KDE değil). Tarayıcıda elle SOCKS5 127.0.0.1:$PORT gir."
  fi
}

restore_proxy_linux() {
  if [ -f "$CONF_DIR/gnome.bak" ] && command -v gsettings >/dev/null 2>&1; then
    local schema key value
    while read -r schema key value; do
      gsettings set "$schema" "$key" "$value" 2>/dev/null || true
    done <"$CONF_DIR/gnome.bak"
    say "GNOME proxy ayarları geri yüklendi."
  elif has_gnome_proxy; then
    gsettings set org.gnome.system.proxy mode 'none'
  fi
  local rc="$HOME/.config/kioslaverc"
  if [ -f "$CONF_DIR/kioslaverc.bak" ]; then
    cp "$CONF_DIR/kioslaverc.bak" "$rc"; say "KDE proxy ayarları geri yüklendi."
  elif [ -f "$CONF_DIR/kioslaverc.none" ]; then
    local kw; kw="$(kde_writer)"
    [ -n "$kw" ] && "$kw" --file kioslaverc --group 'Proxy Settings' --key ProxyType 0
  fi
  dbus-send --type=signal /KIO/Scheduler org.kde.KIO.Scheduler.reparseSlaveConfiguration string:'' 2>/dev/null || true
}

mac_services() { networksetup -listallnetworkservices | tail -n +2 | grep -v '^\*' || true; }

set_proxy_macos() {
  say "macOS sistem proxy'si ayarlanıyor (yönetici şifresi istenebilir)..."
  mkdir -p "$CONF_DIR"
  local svc cur
  if [ ! -f "$CONF_DIR/mac-bypass.bak" ]; then
    while IFS= read -r svc; do
      [ -n "$svc" ] || continue
      cur="$(networksetup -getproxybypassdomains "$svc" 2>/dev/null | tr '\n' ' ')"
      case "$cur" in "There aren't"*|"") cur="Empty" ;; esac
      printf '%s\t%s\n' "$svc" "$cur"
    done < <(mac_services) >"$CONF_DIR/mac-bypass.bak"
  fi
  while IFS= read -r svc; do
    [ -n "$svc" ] || continue
    sudo networksetup -setsocksfirewallproxy "$svc" 127.0.0.1 "$PORT"
    sudo networksetup -setproxybypassdomains "$svc" localhost 127.0.0.1 '*.local' 169.254/16 \
      10.0.0.0/8 172.16.0.0/12 192.168.0.0/16 100.64.0.0/10
    sudo networksetup -setsocksfirewallproxystate "$svc" on
  done < <(mac_services)
}

restore_proxy_macos() {
  local svc doms
  while IFS= read -r svc; do
    [ -n "$svc" ] || continue
    sudo networksetup -setsocksfirewallproxystate "$svc" off || true
  done < <(mac_services)
  if [ -f "$CONF_DIR/mac-bypass.bak" ]; then
    while IFS=$'\t' read -r svc doms; do
      [ -n "$svc" ] || continue
      # shellcheck disable=SC2086
      sudo networksetup -setproxybypassdomains "$svc" $doms || true
    done <"$CONF_DIR/mac-bypass.bak"
  fi
  say "macOS proxy ayarları geri alındı."
}

# ---------------------------------------------------------------- komutlar
cmd_install() {
  need curl; need tar
  say "Strateji: ${STRAT[*]}  |  Port: $PORT"
  stop_ciadpi
  case "$OS" in
    Linux)  install_binary_linux; setup_service_linux ;;
    Darwin) install_binary_macos; setup_service_macos ;;
    *) die "Bu script Linux ve macOS içindir. Windows'ta dpi-fix.ps1 / KUR-windows.cmd kullan." ;;
  esac
  wait_port || die "ciadpi başlamadı, port $PORT açılmadı. Sistem proxy'sine dokunulmadı."
  say "ciadpi çalışıyor: 127.0.0.1:$PORT"
  case "$OS" in
    Linux)  set_proxy_linux ;;
    Darwin) set_proxy_macos ;;
  esac
  echo
  cmd_test
  echo
  say "Bitti. Tarayıcıyı yeniden başlat. Geri almak için: $0 uninstall"
  echo
  printf '\033[1;97;41m   ★  NE MUTLU TÜRKÜM DİYENE!  ★   \033[0m\n'
  printf '\033[31m                    — Mustafa Kemal Atatürk\033[0m\n'
  echo
}

cmd_uninstall() {
  case "$OS" in
    Linux)  restore_proxy_linux; remove_service_linux ;;
    Darwin) restore_proxy_macos; remove_service_macos ;;
  esac
  stop_ciadpi
  rm -f "$BIN"
  rm -rf "$CONF_DIR"
  say "Kaldırıldı, her şey eski haline döndü."
}

cmd_status() {
  if port_open; then say "Proxy çalışıyor: 127.0.0.1:$PORT"; else warn "Proxy çalışmıyor (port $PORT kapalı)."; fi
  [ -x "$BIN" ] && echo "    binary: $BIN" || echo "    binary: kurulu değil"
  case "$OS" in
    Linux)
      [ -f "$SYSTEMD_UNIT" ] && echo "    servis: $(systemctl --user is-active dpi-fix.service 2>/dev/null || true)"
      has_gnome_proxy && echo "    GNOME proxy modu: $(gsettings get org.gnome.system.proxy mode)"
      ;;
    Darwin)
      local svc
      while IFS= read -r svc; do
        [ -n "$svc" ] || continue
        echo "    [$svc] $(networksetup -getsocksfirewallproxy "$svc" | tr '\n' ' ')"
      done < <(mac_services)
      ;;
  esac
  return 0
}

# curl zaman aşımında (kısıtlı bağlantıda olağan) hata koduyla çıkar; testi durdurmasın.
speed() { { curl -s -o /dev/null --max-time 12 -w '%{speed_download}' "$@" || true; } | awk '{printf "%6.1f Mbit/s", $1*8/1000000}'; }

cmd_test() {
  need curl
  local api="https://api.fast.com/netflix/speedtest/v2?https=true&token=YXNkZmFzZGxmbnNkYWZoYXNkZmhrYWxm&urlCount=1"
  local mode u nf px
  for mode in direct proxy; do
    px=()
    if [ "$mode" = proxy ]; then
      port_open || { warn "Proxy kapalı, proxyli test atlandı."; continue; }
      px=(--socks5-hostname "127.0.0.1:$PORT")
    fi
    u="$(curl -s --max-time 10 ${px[@]+"${px[@]}"} "$api" | grep -o '"url":"[^"]*"' | head -n1 | cut -d'"' -f4 || true)"
    u="$(printf '%s' "$u" | sed 's#/speedtest?#/speedtest/range/0-26214400?#')"
    if [ -n "$u" ]; then nf="$(speed ${px[@]+"${px[@]}"} "$u")"; else nf="  alınamadı  "; fi
    printf '%-8s Netflix: %s | YouTube: %s | Genel: %s\n' \
      "$([ "$mode" = proxy ] && echo Proxyli || echo Proxysiz)" "$nf" \
      "$(speed ${px[@]+"${px[@]}"} https://www.youtube.com/)" \
      "$(speed ${px[@]+"${px[@]}"} 'https://speed.cloudflare.com/__down?bytes=25000000')"
  done
}

case "${1:-}" in
  install)   cmd_install ;;
  uninstall) cmd_uninstall ;;
  status)    cmd_status ;;
  test)      cmd_test ;;
  *) echo "Kullanım: $0 {install|uninstall|status|test}"; exit 1 ;;
esac
