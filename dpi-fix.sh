#!/usr/bin/env bash
# dpi-fix.sh — SNI tabanlı hız kısıtlamasını (DPI) byedpi ile aşar. Linux + macOS.
#
#   ./dpi-fix.sh             menü (1: hız limitini kaldır, 2: orijinal haline dön, ...)
#   ./dpi-fix.sh install     kur, arka planda servis olarak başlat, sistem proxy'sini ayarla
#   ./dpi-fix.sh uninstall   her şeyi eski haline getir
#   ./dpi-fix.sh status      durum
#   ./dpi-fix.sh test        proxyli / proxysiz hız karşılaştırması
#
# Ayarlar ortam değişkeniyle değiştirilebilir:
#   DPI_STRATEGY="--tlsrec 1+s"   DPI_PORT=1080   BYEDPI_VERSION=v0.17.3
#   (Port doluysa sıradaki boş port otomatik seçilir ve kaydedilir.)
#   ör: DPI_STRATEGY="--fake -1 --ttl 8" ./dpi-fix.sh install
set -euo pipefail

VERSION="${BYEDPI_VERSION:-v0.17.3}"
STRATEGY="${DPI_STRATEGY:---tlsrec 1+s}"
read -r -a STRAT <<<"$STRATEGY"

BIN_DIR="$HOME/.local/bin"
BIN="$BIN_DIR/ciadpi"
CONF_DIR="$HOME/.config/dpi-fix"
VER_FILE="$CONF_DIR/byedpi-version"
PORT_FILE="$CONF_DIR/port"
PORT_TRIES=20

# Proxy'ye hiç uğramadan doğrudan açılacak alan adları (alt alan adları dahil).
# Bu sunucular byedpi'nin bölünmüş TLS paketini reddediyor ("illegal parameter"):
#   hacettepe.edu.tr → BİLSİS, posta (web mail) ve diğer tüm Hacettepe siteleri
BYPASS_DOMAINS=(hacettepe.edu.tr)

# Port: DPI_PORT > daha önce kaydedilen > 1080
if [ -n "${DPI_PORT:-}" ]; then PORT="$DPI_PORT"
elif [ -f "$PORT_FILE" ]; then PORT="$(cat "$PORT_FILE")"
else PORT=1080; fi
case "$PORT" in ''|*[!0-9]*) PORT=1080 ;; esac
build_args() { ARGS=(-i 127.0.0.1 -p "$PORT" "${STRAT[@]}"); }
build_args
OS="$(uname -s)"
TMPD="$(mktemp -d)"
trap 'rm -rf "$TMPD"' EXIT

SYSTEMD_UNIT="$HOME/.config/systemd/user/dpi-fix.service"
XDG_AUTOSTART="$HOME/.config/autostart/dpi-fix.desktop"
MAC_PLIST="$HOME/Library/LaunchAgents/com.dpifix.ciadpi.plist"
DO_BACKUP=1
BANNER_SHOWN=0
FAST_API="https://api.fast.com/netflix/speedtest/v2?https=true&token=YXNkZmFzZGxmbnNkYWZoYXNkZmhrYWxm&urlCount=1"

# ---------------------------------------------------------------- görünüm
if [ -t 1 ] && [ -z "${NO_COLOR:-}" ]; then
  R=$'\033[0m'; BO=$'\033[1m'; DIM=$'\033[2m'; RED=$'\033[31m'; GRN=$'\033[32m'
  YLW=$'\033[33m'; CYN=$'\033[36m'; WHT=$'\033[97m'; CLR=$'\r\033[K'
else
  R=''; BO=''; DIM=''; RED=''; GRN=''; YLW=''; CYN=''; WHT=''; CLR=$'\n'
fi

STEP=0; TOTAL=0
step() { STEP=$((STEP + 1)); printf '\n %s[%d/%d]%s %s%s%s\n' "$CYN$BO" "$STEP" "$TOTAL" "$R" "$BO" "$*" "$R"; }
ok()   { printf '   %s✓%s %s\n' "$GRN$BO" "$R" "$*"; }
info() { printf '   %s•%s %s%s%s\n' "$DIM" "$R" "$DIM" "$*" "$R"; }
warn() { printf '   %s!%s %s\n' "$YLW$BO" "$R" "$*" >&2; }
die()  { printf '\n %s✗ %s%s\n\n' "$RED$BO" "$*" "$R" >&2; exit 1; }
need() { command -v "$1" >/dev/null 2>&1 || die "'$1' gerekli ama bulunamadı."; }

banner() {
  [ "$BANNER_SHOWN" = 1 ] && return 0
  BANNER_SHOWN=1
  printf '%s' "$RED$BO"
  cat <<'EOF'

   ____    ____    ___          _____   ___  __  __
  |  _ \  |  _ \  |_ _|        |  ___| |_ _| \ \/ /
  | | | | | |_) |  | |   ____  | |_     | |   \  /
  | |_| | |  __/   | |  |____| |  _|    | |   /  \
  |____/  |_|     |___|        |_|     |___| /_/\_\
EOF
  printf '%s' "$R"
  printf '  %sSNI kısıtlamasına son%s  %s·  Netflix · YouTube · Instagram · TikTok · X%s\n' "$WHT$BO" "$R" "$DIM" "$R"
}

finale() {
  local c="$RED" t="$WHT$BO"
  printf '\n'
  printf '  %s╭──────────────────────────────────────╮%s\n' "$c" "$R"
  printf '  %s│%s                                      %s│%s\n' "$c" "$R" "$c" "$R"
  printf '  %s│%s%s    ★  NE MUTLU TÜRKÜM DİYENE!  ★     %s%s│%s\n' "$c" "$R" "$t" "$R" "$c" "$R"
  printf '  %s│%s%s          — Mustafa Kemal Atatürk     %s%s│%s\n' "$c" "$R" "$DIM" "$R" "$c" "$R"
  printf '  %s│%s                                      %s│%s\n' "$c" "$R" "$c" "$R"
  printf '  %s╰──────────────────────────────────────╯%s\n\n' "$c" "$R"
}

port_open() { (exec 3<>"/dev/tcp/127.0.0.1/$PORT") 2>/dev/null; }
wait_port() { local i; for i in $(seq 1 30); do port_open && return 0; sleep 0.3; done; return 1; }
# Sadece BİZİM kurduğumuz ciadpi'yi durdur (yolu $BIN olan). Başka bir ciadpi'ye,
# başka programlara ve servislere dokunma.
stop_ciadpi() {
  local re
  re="^$(printf '%s' "$BIN" | sed 's/[][\.*^$()+?{}|]/\\&/g')( |$)"
  pkill -u "$(id -u)" -f "$re" 2>/dev/null || true
  sleep 0.5
}

# Kendi servisimizi (dpi-fix.service / com.dpifix.ciadpi) düzgünce durdur; yoksa
# systemd/launchd hemen yeniden başlatır ve port boşalmamış gibi görünür.
# Portu başka bir program/servis kullanıyorsa ona dokunulmaz; pick_port sıradaki
# boş portu seçer.
stop_service() {
  if [ "$OS" = Darwin ]; then
    launchctl bootout "gui/$(id -u)" "$MAC_PLIST" 2>/dev/null || true
  elif command -v systemctl >/dev/null 2>&1; then
    systemctl --user stop dpi-fix.service 2>/dev/null || true
  fi
  stop_ciadpi
}

# Port doluysa birer artırarak sıradaki boş portu bul ve kaydet.
pick_port() {
  local start="$PORT" p
  for p in $(seq "$start" $((start + PORT_TRIES - 1))); do
    PORT="$p"
    if ! port_open; then
      if [ "$p" != "$start" ]; then
        warn "Port $start dolu (başka bir program kullanıyor), $p kullanılacak"
      fi
      mkdir -p "$CONF_DIR"; printf '%s\n' "$PORT" >"$PORT_FILE"
      build_args
      return 0
    fi
  done
  die "$start–$((start + PORT_TRIES - 1)) arası portların hepsi dolu. DPI_PORT=<port> ile başka bir aralık dene."
}

# ---------------------------------------------------------------- binary
# Aynı sürüm zaten kuruluysa tekrar indirme/derleme yapma.
binary_current() {
  [ -x "$BIN" ] && [ -f "$VER_FILE" ] && [ "$(cat "$VER_FILE")" = "$VERSION" ]
}

install_binary() {
  if binary_current; then
    ok "byedpi $VERSION zaten kurulu, indirme atlandı → $BIN"
    return 0
  fi
  if [ "$OS" = Darwin ]; then install_binary_macos; else install_binary_linux; fi
  mkdir -p "$CONF_DIR"; printf '%s\n' "$VERSION" >"$VER_FILE"
}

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
  info "byedpi $VERSION indiriliyor ($arch)"
  curl -fsSL --retry 3 -o "$TMPD/b.tgz" "$url" || die "İndirilemedi: $url"
  tar -xzf "$TMPD/b.tgz" -C "$TMPD"
  local f; f="$(find "$TMPD" -type f -name 'ciadpi*' | head -n1)"
  [ -n "$f" ] || die "Arşivde ciadpi bulunamadı."
  mkdir -p "$BIN_DIR"; cp "$f" "$BIN.new"; chmod 755 "$BIN.new"; mv -f "$BIN.new" "$BIN"
  ok "Kuruldu → $BIN"
}

install_binary_macos() {
  if ! xcode-select -p >/dev/null 2>&1; then
    xcode-select --install >/dev/null 2>&1 || true
    die "Xcode Command Line Tools gerekli. Açılan pencereden kurulumu bitir, sonra scripti tekrar çalıştır."
  fi
  need make; need cc
  info "byedpi $VERSION kaynak koddan derleniyor"
  curl -fsSL --retry 3 -o "$TMPD/src.tgz" "https://github.com/hufrea/byedpi/archive/refs/tags/${VERSION}.tar.gz" \
    || die "Kaynak kod indirilemedi."
  tar -xzf "$TMPD/src.tgz" -C "$TMPD"
  local src; src="$(find "$TMPD" -maxdepth 1 -type d -name 'byedpi-*' | head -n1)"
  [ -n "$src" ] || die "Kaynak klasörü bulunamadı."
  # Derleyici uyarılarını (ör. 'daemon' is deprecated) gösterme; sadece hata olursa logu dök.
  if ! make -C "$src" >"$TMPD/build.log" 2>&1; then
    cat "$TMPD/build.log" >&2
    die "Derleme başarısız (yukarıdaki log)."
  fi
  mkdir -p "$BIN_DIR"; cp "$src/ciadpi" "$BIN.new"; chmod 755 "$BIN.new"; mv -f "$BIN.new" "$BIN"
  ok "Derlendi ve kuruldu → $BIN"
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
    ok "systemd servisi kuruldu ${DIM}(dpi-fix.service, açılışta başlar)${R}"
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
    ok "Oturum açılışında başlatılacak ${DIM}(XDG autostart; systemd yok)${R}"
  fi
}

remove_service_linux() {
  if command -v systemctl >/dev/null 2>&1 && [ -f "$SYSTEMD_UNIT" ]; then
    systemctl --user disable --now dpi-fix.service >/dev/null 2>&1 || true
    rm -f "$SYSTEMD_UNIT"
    systemctl --user daemon-reload || true
  fi
  rm -f "$XDG_AUTOSTART"
  ok "Otomatik başlatma kaldırıldı"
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
  ok "LaunchAgent kuruldu ${DIM}(com.dpifix.ciadpi, açılışta başlar)${R}"
}

remove_service_macos() {
  launchctl bootout "gui/$(id -u)" "$MAC_PLIST" 2>/dev/null || true
  rm -f "$MAC_PLIST"
  ok "Otomatik başlatma kaldırıldı"
}

# ---------------------------------------------------------------- sistem proxy'si
has_gnome_proxy() {
  command -v gsettings >/dev/null 2>&1 && gsettings list-schemas 2>/dev/null | grep -qx org.gnome.system.proxy
}
kde_writer() { command -v kwriteconfig6 || command -v kwriteconfig5 || true; }

set_proxy_linux() {
  local done=0 d
  local gnome_ignore="'localhost','127.0.0.0/8','::1','10.0.0.0/8','172.16.0.0/12','192.168.0.0/16','100.64.0.0/10','169.254.0.0/16','*.local'"
  local kde_ignore='localhost,127.0.0.0/8,::1,10.0.0.0/8,172.16.0.0/12,192.168.0.0/16,100.64.0.0/10,169.254.0.0/16'
  for d in "${BYPASS_DOMAINS[@]}"; do
    gnome_ignore="$gnome_ignore,'$d','*.$d'"
    kde_ignore="$kde_ignore,$d,.$d"
  done
  mkdir -p "$CONF_DIR"
  if has_gnome_proxy; then
    if [ "$DO_BACKUP" = 1 ] && [ ! -f "$CONF_DIR/gnome.bak" ]; then
      gsettings list-recursively org.gnome.system.proxy >"$CONF_DIR/gnome.bak"
    fi
    gsettings set org.gnome.system.proxy.http  host ''
    gsettings set org.gnome.system.proxy.https host ''
    gsettings set org.gnome.system.proxy.ftp   host ''
    gsettings set org.gnome.system.proxy.socks host '127.0.0.1'
    gsettings set org.gnome.system.proxy.socks port "$PORT"
    gsettings set org.gnome.system.proxy ignore-hosts "[$gnome_ignore]"
    gsettings set org.gnome.system.proxy mode 'manual'
    ok "GNOME sistem proxy'si → SOCKS5 127.0.0.1:$PORT"; done=1
  fi
  local kw; kw="$(kde_writer)"
  if [ -n "$kw" ] && [[ "${XDG_CURRENT_DESKTOP:-}" == *KDE* ]]; then
    local rc="$HOME/.config/kioslaverc"
    if [ "$DO_BACKUP" = 1 ] && [ ! -f "$CONF_DIR/kioslaverc.bak" ] && [ ! -f "$CONF_DIR/kioslaverc.none" ]; then
      if [ -f "$rc" ]; then cp "$rc" "$CONF_DIR/kioslaverc.bak"; else touch "$CONF_DIR/kioslaverc.none"; fi
    fi
    "$kw" --file kioslaverc --group 'Proxy Settings' --key ProxyType 1
    "$kw" --file kioslaverc --group 'Proxy Settings' --key httpProxy ''
    "$kw" --file kioslaverc --group 'Proxy Settings' --key httpsProxy ''
    "$kw" --file kioslaverc --group 'Proxy Settings' --key socksProxy "socks://127.0.0.1 $PORT"
    "$kw" --file kioslaverc --group 'Proxy Settings' --key NoProxyFor "$kde_ignore"
    dbus-send --type=signal /KIO/Scheduler org.kde.KIO.Scheduler.reparseSlaveConfiguration string:'' 2>/dev/null || true
    ok "KDE sistem proxy'si → SOCKS5 127.0.0.1:$PORT"; done=1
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
    ok "GNOME proxy ayarları yedekten geri yüklendi"
  elif has_gnome_proxy; then
    gsettings set org.gnome.system.proxy mode 'none'
    ok "GNOME proxy kapatıldı"
  fi
  local rc="$HOME/.config/kioslaverc"
  if [ -f "$CONF_DIR/kioslaverc.bak" ]; then
    cp "$CONF_DIR/kioslaverc.bak" "$rc"; ok "KDE proxy ayarları yedekten geri yüklendi"
  elif [[ "${XDG_CURRENT_DESKTOP:-}" == *KDE* ]]; then
    local kw; kw="$(kde_writer)"
    if [ -n "$kw" ]; then "$kw" --file kioslaverc --group 'Proxy Settings' --key ProxyType 0; ok "KDE proxy kapatıldı"; fi
  fi
  dbus-send --type=signal /KIO/Scheduler org.kde.KIO.Scheduler.reparseSlaveConfiguration string:'' 2>/dev/null || true
}

mac_services() { networksetup -listallnetworkservices | tail -n +2 | grep -v '^\*' || true; }

set_proxy_macos() {
  info "Yönetici şifresi istenebilir"
  mkdir -p "$CONF_DIR"
  local svc cur d
  local bypass=(localhost 127.0.0.1 '*.local' 169.254/16 10.0.0.0/8 172.16.0.0/12 192.168.0.0/16 100.64.0.0/10)
  for d in "${BYPASS_DOMAINS[@]}"; do bypass+=("$d" "*.$d"); done
  if [ "$DO_BACKUP" = 1 ] && [ ! -f "$CONF_DIR/mac-bypass.bak" ]; then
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
    sudo networksetup -setproxybypassdomains "$svc" "${bypass[@]}"
    sudo networksetup -setsocksfirewallproxystate "$svc" on
    ok "[$svc] → SOCKS5 127.0.0.1:$PORT"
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
  ok "macOS proxy ayarları geri alındı"
}

# ---------------------------------------------------------------- hız testi
# curl zaman aşımında (kısıtlı bağlantıda olağan) hata koduyla çıkar; testi durdurmasın.
mbps() { { curl -s -o /dev/null --max-time 12 -w '%{speed_download}' ${1+"$@"} || true; } | awk '{printf "%.1f", $1*8/1000000}'; }

# Çıktı: "netflix youtube genel" (Mbit/s). Argümanlar curl'e eklenir (ör. proxy).
measure() {
  local u nf=0.0
  u="$(curl -s --max-time 10 ${1+"$@"} "$FAST_API" | grep -o '"url":"[^"]*"' | head -n1 | cut -d'"' -f4 || true)"
  u="$(printf '%s' "$u" | sed 's#/speedtest?#/speedtest/range/0-26214400?#')"
  [ -n "$u" ] && nf="$(mbps ${1+"$@"} "$u")"
  echo "$nf $(mbps ${1+"$@"} https://www.youtube.com/) $(mbps ${1+"$@"} 'https://speed.cloudflare.com/__down?bytes=25000000')"
}

row() { # isim önce sonra en_yüksek
  awk -v n="$1" -v b="$2" -v a="$3" -v m="$4" -v G="$GRN" -v BO="$BO" -v D="$DIM" -v R="$R" 'BEGIN {
    w = (m > 0) ? int(a / m * 24 + 0.5) : 0; bar = ""; for (i = 0; i < w; i++) bar = bar "█"
    x = (b > 0.05) ? a / b : 0; k = (x >= 1.5) ? sprintf("×%d", x + 0.5) : ""
    printf "   %-9s %s%8.1f%s  →  %s%8.1f%s Mbit/s  %s%-5s%s %s%s%s\n", n, D, b, R, G BO, a, R, G BO, k, R, G, bar, R
  }'
}

cmd_test() {
  need curl
  local before after
  printf '   %sölçülüyor... (~30 sn)%s' "$DIM" "$R"
  read -r -a before <<<"$(measure)"
  if port_open; then
    read -r -a after <<<"$(measure --socks5-hostname "127.0.0.1:$PORT")"
  else
    printf '%s' "$CLR"; warn "Proxy kapalı; yalnızca proxysiz ölçüm yapıldı."
    printf '   Netflix: %s  YouTube: %s  Genel: %s  (Mbit/s)\n' "${before[@]}"
    return 0
  fi
  printf '%s' "$CLR"
  local max; max="$(printf '%s\n' "${after[@]}" | sort -g | tail -n1)"
  printf '   %s%-9s %8s     %8s%s\n' "$DIM" "" "proxysiz" "dpi-fix" "$R"
  row Netflix "${before[0]}" "${after[0]}" "$max"
  row YouTube "${before[1]}" "${after[1]}" "$max"
  row Genel   "${before[2]}" "${after[2]}" "$max"
}

# ---------------------------------------------------------------- yedek
has_backup() {
  [ -f "$CONF_DIR/gnome.bak" ] || [ -f "$CONF_DIR/kioslaverc.bak" ] ||
    [ -f "$CONF_DIR/kioslaverc.none" ] || [ -f "$CONF_DIR/mac-bypass.bak" ]
}

ask_backup() {
  if has_backup; then
    DO_BACKUP=1; ok "Önceki yedeğin duruyor, korunuyor → $CONF_DIR"; return 0
  fi
  if [ -t 0 ]; then
    local a=""
    printf '   %s?%s Mevcut proxy ayarlarını yedekleyeyim mi? %s(geri dönerken bunlar yüklenir)%s %s[E/h]%s ' \
      "$CYN$BO" "$R" "$DIM" "$R" "$BO" "$R"
    read -r a || a=""
    case "$a" in h|H|hayır|Hayır|HAYIR|n|N|no) DO_BACKUP=0 ;; *) DO_BACKUP=1 ;; esac
  fi
  if [ "$DO_BACKUP" = 1 ]; then
    ok "Yedek alınacak → $CONF_DIR"
  else
    info "Yedek alınmayacak; geri dönerken proxy sadece kapatılır"
  fi
}

# ---------------------------------------------------------------- menü
menu() {
  banner
  printf '\n'
  printf '   %s1%s  İnternetimi hızlandır   %s→ kurar, arka planda çalıştırır, sistemi ayarlar%s\n' "$GRN$BO" "$R" "$DIM" "$R"
  printf '   %s2%s  Orijinal haline dön     %s→ her şeyi kaldırır, yedeği geri yükler%s\n'        "$YLW$BO" "$R" "$DIM" "$R"
  printf '   %s3%s  Hız testi               %s→ proxysiz / proxyli karşılaştırma%s\n'             "$CYN$BO" "$R" "$DIM" "$R"
  printf '   %s4%s  Durum%s\n'                                                                       "$CYN$BO" "$R" "$R"
  printf '   %s0%s  Çıkış%s\n\n'                                                                    "$DIM" "$R" "$R"
  local c=""
  printf '   Seçimin %s[1]%s: ' "$BO" "$R"
  read -r c || { echo; exit 0; }
  case "${c:-1}" in
    1) cmd_install ;;
    2) cmd_uninstall ;;
    3) echo; cmd_test; echo ;;
    4) cmd_status ;;
    0|q|Q) echo ;;
    *) die "Geçersiz seçim: $c" ;;
  esac
}

# ---------------------------------------------------------------- komutlar
cmd_install() {
  need curl; need tar
  case "$OS" in Linux|Darwin) ;; *) die "Bu script Linux ve macOS içindir. Windows'ta DPI-FIX.cmd kullan." ;; esac
  banner
  TOTAL=5
  info "Strateji: ${STRAT[*]}"

  step "Yedek"
  ask_backup

  step "byedpi kuruluyor"
  stop_service
  install_binary

  step "Arka plan servisi"
  pick_port
  if [ "$OS" = Darwin ]; then setup_service_macos; else setup_service_linux; fi
  wait_port || die "ciadpi başlamadı, port $PORT açılmadı. Sistem proxy'sine dokunulmadı."
  ok "ciadpi çalışıyor → 127.0.0.1:$PORT"

  step "Sistem proxy'si"
  if [ "$OS" = Darwin ]; then set_proxy_macos; else set_proxy_linux; fi

  step "Hız testi"
  cmd_test

  printf '\n %s✓ İnternetin hızlandı!%s Tarayıcıyı yeniden başlat.  %sGeri almak için: %s → 2%s\n' \
    "$GRN$BO" "$R" "$DIM" "$0" "$R"
  finale
}

cmd_uninstall() {
  banner
  TOTAL=3
  step "Sistem proxy'si geri alınıyor"
  if [ "$OS" = Darwin ]; then restore_proxy_macos; else restore_proxy_linux; fi
  step "Servis kaldırılıyor"
  if [ "$OS" = Darwin ]; then remove_service_macos; else remove_service_linux; fi
  stop_ciadpi
  step "Dosyalar siliniyor"
  rm -f "$BIN"; rm -rf "$CONF_DIR"
  ok "Silindi"
  printf '\n %s✓ Kaldırıldı, her şey eski haline döndü.%s\n\n' "$GRN$BO" "$R"
}

cmd_status() {
  banner; echo
  if port_open; then ok "Proxy çalışıyor → 127.0.0.1:$PORT"; else warn "Proxy çalışmıyor (port $PORT kapalı)"; fi
  if [ -x "$BIN" ]; then ok "Binary → $BIN"; else warn "Binary kurulu değil"; fi
  case "$OS" in
    Linux)
      [ -f "$SYSTEMD_UNIT" ] && info "Servis: $(systemctl --user is-active dpi-fix.service 2>/dev/null || true)"
      has_gnome_proxy && info "GNOME proxy modu: $(gsettings get org.gnome.system.proxy mode)"
      ;;
    Darwin)
      local svc
      while IFS= read -r svc; do
        [ -n "$svc" ] || continue
        info "[$svc] $(networksetup -getsocksfirewallproxy "$svc" | tr '\n' ' ')"
      done < <(mac_services)
      ;;
  esac
  echo
  return 0
}

case "${1:-}" in
  "")        menu ;;
  install)   cmd_install ;;
  uninstall) cmd_uninstall ;;
  status)    cmd_status ;;
  test)      banner; echo; cmd_test; echo ;;
  *)
    banner
    printf '\n  Kullanım: %s%s%s [install|uninstall|status|test]   %s(argümansız: menü)%s\n\n' "$BO" "$0" "$R" "$DIM" "$R"
    exit 1 ;;
esac
