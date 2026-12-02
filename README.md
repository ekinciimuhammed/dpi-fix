<div align="center">

```
   ____    ____    ___          _____   ___  __  __
  |  _ \  |  _ \  |_ _|        |  ___| |_ _| \ \/ /
  | | | | | |_) |  | |   ____  | |_     | |   \  /
  | |_| | |  __/   | |  |____| |  _|    | |   /  \
  |____/  |_|     |___|        |_|     |___| /_/\_\
```

### SNI kısıtlamasına son.

Netflix, YouTube, Instagram, TikTok, X… ağın yavaşlattığı her şey tek komutla tam hızda.

![Linux](https://img.shields.io/badge/Linux-✓-success?logo=linux&logoColor=white)
![macOS](https://img.shields.io/badge/macOS-✓-success?logo=apple&logoColor=white)
![Windows](https://img.shields.io/badge/Windows-✓-success?logo=windows&logoColor=white)
![Yönetici izni](https://img.shields.io/badge/y%C3%B6netici%20izni-gerekmez-blue)

<br>

| | fast.com |
|:---:|:---:|
| **Önce** | 🐌 **1 Mbit/s** |
| **dpi-fix ile** | 🚀 **640 Mbit/s** |

</div>

---

## ⚡ Hızlı başlangıç

**Ubuntu / Linux / macOS** — terminale yapıştır:

```bash
git clone https://github.com/ekinciimuhammed/dpi-fix && cd dpi-fix && ./dpi-fix.sh install
```

**Windows**

1. [**ZIP'i indir**](https://github.com/ekinciimuhammed/dpi-fix/archive/refs/heads/main.zip) ve bir klasöre çıkar
2. **`KUR-windows.cmd`** dosyasına çift tıkla

**Bu kadar.** Tarayıcıyı yeniden başlat, fast.com'u aç. Bilgisayar her açıldığında
kendiliğinden çalışır. Geri almak için `./dpi-fix.sh uninstall` ya da
`KALDIR-windows.cmd`.

---

## 🖥️ Kurulum böyle görünür

```
 [1/4] byedpi kuruluyor
   ✓ Kuruldu → ~/.local/bin/ciadpi

 [2/4] Arka plan servisi
   ✓ systemd servisi kuruldu (dpi-fix.service, açılışta başlar)
   ✓ ciadpi çalışıyor → 127.0.0.1:1080

 [3/4] Sistem proxy'si
   ✓ GNOME sistem proxy'si → SOCKS5 127.0.0.1:1080

 [4/4] Hız testi
                proxysiz      dpi-fix
   Netflix        3.9  →     368.0 Mbit/s  ×94  ████████████████████████
   YouTube        9.1  →      20.4 Mbit/s  ×2   █
   Genel        209.2  →     137.8 Mbit/s        █████████

 ✓ Kurulum tamam. Tarayıcıyı yeniden başlat.

  ╭──────────────────────────────────────╮
  │                                      │
  │    ★  NE MUTLU TÜRKÜM DİYENE!  ★     │
  │          — Mustafa Kemal Atatürk     │
  │                                      │
  ╰──────────────────────────────────────╯
```

---

## 🔍 Nasıl çalışır?

Ağ, trafiği şifreli olsa bile her HTTPS bağlantısının **ilk paketindeki site adını
(SNI)** okuyabilir. Bu isim bir listeyle eşleşirse (`netflix`, `youtube`,
`instagram`…) bağlantıyı ~1 Mbit/s'e kısar.

dpi-fix, [byedpi](https://github.com/hufrea/byedpi)'yi bilgisayarında yerel bir proxy
olarak çalıştırır. byedpi o ilk paketi **site adının tam ortasından ikiye böler**.
Ağın filtresi parçaları birleştirmediği için adı okuyamaz ve bağlantıyı serbest
bırakır. Sunucu ise parçaları sorunsuz birleştirir. VPN yok, uzak sunucu yok,
hız kaybı yok.

```mermaid
flowchart LR
    A["🌐 Tarayıcı / Uygulama"] -->|SOCKS5| B["🛡️ ciadpi<br/>127.0.0.1:1080"]
    B -->|"ilk paket SNI'den<br/>ikiye bölünür"| C{"🔎 Ağın DPI filtresi"}
    C -->|"site adı okunamadı<br/>→ tam hız"| D["🎬 Netflix · YouTube · …"]
```

---

## 📊 Hangi siteler kısılıyor?

Aynı test sunucusuna yalnızca site adı (SNI) değiştirilerek bağlanıldı. Hız düşüyorsa
o isim filtrenin listesinde demektir. *(Tavan ~75 Mbit/s: test sunucusunun sınırı.)*

| Uygulama | Proxysiz | dpi-fix ile |
|---|---:|---:|
| Netflix (site + video sunucusu) | 🔴 0.4 Mbit/s | 🟢 32–63 Mbit/s |
| YouTube (site, video, küçük resimler) | 🔴 0.3–0.6 Mbit/s | 🟢 47–81 Mbit/s |
| Instagram (site + resim/video) | 🔴 0.3–0.4 Mbit/s | 🟢 69–81 Mbit/s |
| Facebook (site + video/resim) | 🔴 0.3–0.4 Mbit/s | 🟢 48–79 Mbit/s |
| TikTok (site + video) | 🔴 0.4–0.6 Mbit/s | 🟢 43–70 Mbit/s |
| X / Twitter | 🔴 0.6 Mbit/s | 🟢 40 Mbit/s |
| Spotify | 🔴 0.5 Mbit/s | 🟢 57 Mbit/s |
| Prime Video | 🔴 0.3 Mbit/s | 🟢 55 Mbit/s |
| HBO Max | 🔴 0.4 Mbit/s | 🟢 46 Mbit/s |

**Kısılmayanlar (zaten hızlı):** WhatsApp, Twitch, Disney+, Reddit, Snapchat,
Telegram, Kick, Steam, Exxen, puhutv, tabii, Gain.

> Liste ağdan ağa değişir. Kendi ağında ölçmek için: `./dpi-fix.sh test`

---

## 🧰 Komutlar

| Komut | Ne yapar |
|---|---|
| `install` | İndirir, açılışta başlayacak şekilde kurar, sistem proxy'sini ayarlar, hız testi yapar |
| `uninstall` | Her şeyi kaldırır, eski proxy ayarlarını yedekten geri yükler |
| `status` | Proxy çalışıyor mu, servis ve sistem ayarı ne durumda |
| `test` | Proxysiz ve proxyli hızı yan yana ölçer |

Windows'ta: `powershell -ExecutionPolicy Bypass -File dpi-fix.ps1 <komut>`

<details>
<summary><b>Platform ayrıntıları</b></summary>

| | Linux | macOS | Windows |
|---|---|---|---|
| byedpi | Hazır binary indirilir | Kaynak koddan derlenir (Xcode CLT) | Hazır `.exe` indirilir |
| Kurulum yeri | `~/.local/bin/ciadpi` | `~/.local/bin/ciadpi` | `%LOCALAPPDATA%\dpi-fix` |
| Otomatik başlatma | systemd kullanıcı servisi | LaunchAgent | Oturum açılışı (gizli pencere) |
| Sistem proxy'si | GNOME / KDE | Ağ ayarları (yönetici şifresi ister) | İnternet Seçenekleri |
| Yönetici izni | Gerekmez | Sadece proxy ayarı için | Gerekmez |

</details>

<details>
<summary><b>Strateji değiştirmek</b> (hız düşerse ya da başka ağdaysan)</summary>

```bash
DPI_STRATEGY="--fake -1 --ttl 8" ./dpi-fix.sh install                                   # Linux / macOS
powershell -ExecutionPolicy Bypass -File dpi-fix.ps1 install -Strategy "--fake -1 --ttl 8"   # Windows
```

| Strateji | Sonuç (test ağında) |
|---|---|
| `--tlsrec 1+s` *(varsayılan)* | ✅ en iyisi |
| `--tlsrec 1+s --split 2+s` | ✅ çalışıyor |
| `--fake -1 --ttl 8` | ✅ çalışıyor |
| `--tlsrec 3+h --disorder 1` | ✅ çalışıyor |
| `--split 1+s`, `--disorder 1+s` | ❌ işe yaramadı |
| `--oob 1+s` | ❌ bağlantıyı kopardı |

</details>

<details>
<summary><b>Bilmen gerekenler</b></summary>

- **Kapsam:** Sistem proxy ayarını dinleyen her şey (Chrome, Edge, Firefox, Safari,
  çoğu masaüstü uygulaması) dpi-fix'ten geçer. Bu ayarı yok sayan programlar
  (bazı oyunlar, terminal araçları) etkilenmez.
- **Firefox:** *Ayarlar → Ağ Ayarları* bölümünde "Sistem proxy ayarlarını kullan"
  seçili olmalı (varsayılan budur).
- **Windows Netflix uygulaması** (Microsoft Store) güvenlik gereği yerel proxy'ye
  bağlanamaz; Netflix'i **tarayıcıdan** izle.
- **Telefon** kapsanmaz. Android'de aynı işi **ByeByeDPI** uygulaması yapar.
- **İnternet tamamen giderse** (ciadpi çöktüyse proxy boşa yönlendirir):
  `uninstall` çalıştır ya da sistem proxy ayarını kapat.
- **Antivirüs** `ciadpi.exe`'yi şüpheli bulabilir. Resmi kaynak:
  [hufrea/byedpi](https://github.com/hufrea/byedpi).

</details>

---

## 🙏 Teşekkür

Bütün ağır iş [**byedpi**](https://github.com/hufrea/byedpi) (hufrea) tarafından yapılıyor.
dpi-fix sadece onu üç platformda tek komutla kurup ayarlayan bir sarmalayıcı.

> ⚠️ Kurum ya da yurt ağlarında kısıtlamayı aşmak kullanım kurallarına aykırı
> olabilir. Sorumluluk kullanıcıya aittir.

<div align="center">
<br>

**★ NE MUTLU TÜRKÜM DİYENE! ★**

</div>
