# dpi-fix

Ağın Netflix/YouTube gibi siteleri SNI'ye bakarak yavaşlatmasını, byedpi
(ciadpi) ile TLS paketini bölerek aşar. Arka planda yerel bir SOCKS5 proxy
(`127.0.0.1:1080`) çalıştırır, işletim sisteminin proxy ayarını ona yönlendirir
ve açılışta otomatik başlar.

Bu ağda yapılan ölçüm (`--tlsrec 1+s`): Netflix **2–3 Mbit/s → 85–273 Mbit/s**.

## Kurulum

| Sistem | Kur | Kaldır |
|---|---|---|
| **Ubuntu / Linux** | `./dpi-fix.sh install` | `./dpi-fix.sh uninstall` |
| **macOS** | `./dpi-fix.sh install` | `./dpi-fix.sh uninstall` |
| **Windows** | `KUR-windows.cmd` dosyasına çift tıkla | `KALDIR-windows.cmd` |

Durum: `status` · Hız testi: `test` (Windows: `powershell -ExecutionPolicy Bypass -File dpi-fix.ps1 test`)

- **Linux**: Hazır binary indirilir → `~/.local/bin/ciadpi`, systemd kullanıcı servisi
  (`dpi-fix.service`). GNOME ve KDE proxy ayarı otomatik yapılır. sudo gerekmez.
- **macOS**: Hazır binary yok; kaynak koddan derlenir (Xcode Command Line Tools ister,
  yoksa kurulum penceresi açılır). LaunchAgent ile başlar. Proxy ayarı için
  **yönetici şifresi** sorulur.
- **Windows**: Yönetici yetkisi gerekmez. `%LOCALAPPDATA%\dpi-fix` içine kurulur,
  oturum açılışında gizli pencerede başlar.

Kaldırınca eski proxy ayarların yedekten geri yüklenir.

## Strateji değiştirmek

Ağ değişirse ya da hız düşerse başka bir strateji dene:

```bash
DPI_STRATEGY="--fake -1 --ttl 8" ./dpi-fix.sh install                # Linux/macOS
powershell -ExecutionPolicy Bypass -File dpi-fix.ps1 install -Strategy "--split 1+s --disorder 3+s"   # Windows
```

Bu ağda test edilenler: `--tlsrec 1+s` (en iyi) · `--tlsrec 1+s --split 2+s` ·
`--fake -1 --ttl 8` · `--tlsrec 3+h --disorder 1` çalıştı; `--split 1+s`,
`--disorder 1+s` işe yaramadı, `--oob 1+s` bağlantıyı kopardı.

## Hangi siteler kısılıyor? (ölçüm)

Aynı test sunucusuna yalnızca TLS'teki site adı (SNI) değiştirilerek bağlanıldı.
Hız düşüyorsa o isim ağın kısıtlama listesinde demektir. Tavan ~75 Mbit/s
(test sunucusunun sınırı).

| Uygulama | Proxysiz | dpi-fix ile |
|---|---|---|
| Netflix (site + video sunucusu) | 0.4 Mbit/s | 32–63 Mbit/s |
| YouTube (site, video, küçük resimler) | 0.3–0.6 Mbit/s | 47–81 Mbit/s |
| Instagram (site + resim/video) | 0.3–0.4 Mbit/s | 69–81 Mbit/s |
| Facebook (site + video/resim) | 0.3–0.4 Mbit/s | 48–79 Mbit/s |
| TikTok (site + video) | 0.4–0.6 Mbit/s | 43–70 Mbit/s |
| X / Twitter | 0.6 Mbit/s | 40 Mbit/s |
| Spotify | 0.5 Mbit/s | 57 Mbit/s |
| Prime Video | 0.3 Mbit/s | 55 Mbit/s |
| HBO Max | 0.4 Mbit/s | 46 Mbit/s |

Kısılmayanlar (zaten hızlı): WhatsApp, Twitch, Disney+, Reddit, Snapchat,
Telegram, Kick, Steam, Exxen, puhutv, tabii, Gain.

Ağdan ağa liste değişebilir; kendi ağında `test` komutuyla ölçebilirsin.

## Bilmen gerekenler

- **Telefon** kapsanmaz; Android'de aynı işi **ByeByeDPI** uygulaması yapar.

- **Kapsam**: Sistem proxy ayarını dinleyen her şey (Chrome, Edge, Firefox, Safari,
  çoğu uygulama) bu yoldan geçer. Proxy ayarını yok sayan programlar (bazı oyunlar,
  terminal araçları) etkilenmez. Firefox'ta *Ayarlar → Ağ Ayarları* kısmının
  "Sistem proxy ayarlarını kullan" olması lazım; daha önce elle 127.0.0.1:1080
  girdiysen o da çalışır.
- **Windows Netflix uygulaması** (Microsoft Store) güvenlik gereği 127.0.0.1'e
  bağlanamaz → Netflix'i **tarayıcıdan** izle.
- **İnternet tamamen giderse** (ciadpi çöktüyse proxy boşa yönlendirir):
  `uninstall` çalıştır ya da sistem proxy ayarını kapat.
- Antivirüs `ciadpi.exe`'yi şüpheli bulabilir; resmi kaynak:
  <https://github.com/hufrea/byedpi>
- Kurum ağında kısıtlamayı aşmak kullanım kurallarına aykırı olabilir; risk sende.
