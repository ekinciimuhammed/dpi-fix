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

Cihazına uygun komutu terminale yapıştır, açılan menüden **1**'i seç. Bu kadar.

**🐧 Ubuntu / Linux** &nbsp;·&nbsp; **🍎 macOS**

```bash
cd ~ && rm -rf dpi-fix && git clone --depth 1 https://github.com/ekinciimuhammed/dpi-fix.git && cd dpi-fix && ./dpi-fix.sh
```

**🪟 Windows** (PowerShell; git gerekmez)

```powershell
cd ~; Remove-Item dpi-fix-main, dpi-fix.zip -Recurse -Force -ErrorAction SilentlyContinue; iwr https://github.com/ekinciimuhammed/dpi-fix/archive/refs/heads/main.zip -UseBasicParsing -OutFile dpi-fix.zip; Expand-Archive dpi-fix.zip . -Force; cd dpi-fix-main; powershell -ExecutionPolicy Bypass -File .\dpi-fix.ps1
```

> Windows'ta terminal istemiyorsan: [**ZIP'i indir**](https://github.com/ekinciimuhammed/dpi-fix/archive/refs/heads/main.zip),
> klasöre çıkar, **`DPI-FIX.cmd`**'ye çift tıkla.

```
   1  İnternetimi hızlandır   → kurar, arka planda çalıştırır, sistemi ayarlar
   2  Orijinal haline dön     → her şeyi kaldırır, yedeği geri yükler
   3  Hız testi               → proxysiz / proxyli karşılaştırma
   4  Durum
   0  Çıkış
```

- Kurulumda **mevcut ayarlarını yedeklemek isteyip istemediğin** sorulur. **2** ile
  tam olarak o haline dönersin.
- Bilgisayar her açıldığında kendiliğinden çalışır, bir daha uğraşman gerekmez.
- **Tekrar kurmak / güncellemek:** aynı komutu tekrar çalıştır, menüden **1**'i seç.
  Repo GitHub'dan baştan indirilir, eski kurulum sıfırlanır (proxy ayarın yedekten geri
  yüklenir, servis ve dosyalar silinir) ve her şey sıfırdan kurulur.
- Ubuntu'da `git` yoksa: `sudo apt install -y git` · macOS'ta ilk seferde
  "Command Line Tools" kurulum penceresi açılabilir, bitince komutu tekrarla.

---

## 🖥️ Kurulum böyle görünür

```
 [1/6] Eski kurulum sıfırlanıyor
   ✓ Önceki kurulum yok

 [2/6] Yedek
   ? Mevcut proxy ayarlarını yedekleyeyim mi? (geri dönerken bunlar yüklenir) [E/h] e
   ✓ Yedek alınacak → ~/.config/dpi-fix

 [3/6] byedpi indiriliyor
   ✓ Kuruldu → ~/.local/bin/ciadpi

 [4/6] Arka plan servisi
   ✓ systemd servisi kuruldu (dpi-fix.service, açılışta başlar)
   ✓ ciadpi çalışıyor → 127.0.0.1:1080

 [5/6] Sistem proxy'si
   ✓ GNOME sistem proxy'si → SOCKS5 127.0.0.1:1080

 [6/6] Hız testi
                proxysiz      dpi-fix
   Netflix        3.9  →     368.0 Mbit/s  ×94  ████████████████████████
   YouTube        9.1  →      20.4 Mbit/s  ×2   █
   Genel        209.2  →     137.8 Mbit/s        █████████

 ✓ İnternetin hızlandı! Tarayıcıyı yeniden başlat.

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

Menü yerine doğrudan komut da verebilirsin:

| Komut | Menüde | Ne yapar |
|---|:---:|---|
| `install` | 1 | İndirir, açılışta başlayacak şekilde kurar, sistem proxy'sini ayarlar, hız testi yapar |
| `uninstall` | 2 | Her şeyi kaldırır, eski proxy ayarlarını yedekten geri yükler |
| `status` | 4 | Proxy çalışıyor mu, servis ve sistem ayarı ne durumda |
| `test` | 3 | Proxysiz ve proxyli hızı yan yana ölçer |

Linux/macOS: `./dpi-fix.sh <komut>` · Windows: `powershell -ExecutionPolicy Bypass -File dpi-fix.ps1 <komut>`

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
- **Bölünmüş paketi kabul etmeyen siteler:** Bazı siteler (ör. üniversite
  öğrenci sistemleri, kamu siteleri) ikiye bölünmüş ilk paketi reddeder. dpi-fix bunu
  fark edip o siteye otomatik olarak normal bağlanır (`-A ssl_err`); ayar gerekmez.
- **Port:** Varsayılan `1080`. Doluysa sıradaki boş port (`1081`, `1082`…) otomatik
  seçilir ve hatırlanır; hangisinin kullanıldığını `status` gösterir.
- **Firefox:** *Ayarlar → Ağ Ayarları* bölümünde "Sistem proxy ayarlarını kullan"
  seçili olmalı (varsayılan budur).
- **Windows Netflix uygulaması** (Microsoft Store) güvenlik gereği yerel proxy'ye
  bağlanamaz; Netflix'i **tarayıcıdan** izle.
- **Telefon** kapsanmaz. Android'de aynı işi **ByeByeDPI** uygulaması yapar.
- **İnternet tamamen giderse** (ciadpi çöktüyse proxy boşa yönlendirir):
  menüden **2**'yi seç ya da sistem proxy ayarını kapat.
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
