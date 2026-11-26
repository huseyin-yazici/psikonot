# Psikonot Mac kayıt uygulaması

Psikologlar için seans kayıt uygulaması. İki bölümü var:

- **Ana pencere:** Solda seans geçmişi var. Sağda yeni seans başlatma, kayıt sırasında canlı ses göstergesi ile not alanı, seans bittikten sonra da seansın ayrıntıları (kayıtları dinleme, notları düzenleme) görünür.
- **Menü çubuğu paneli:** Seansı hızlıca başlatıp bitirmek için.

Seans iki ayrı kanalda kaydedilir:

| Kanal | Kaynak | Dosya |
|---|---|---|
| Terapist | Mikrofon | `terapist-mikrofon.m4a` (mono) |
| Danışan (online seans) | Görüşme uygulamasının bilgisayardan çaldığı ses | `danisan-bilgisayar-sesi.m4a` |

Sesler hiç karışmadığı için konuşmacı ayrımını yapay zekâya bırakmamız gerekmez. Yüz yüze seansta yalnızca mikrofon kaydedilir.

Bilgisayar sesi macOS 14.4 ile gelen Core Audio "process tap" ile alınır. Ekran kaydı izni gerekmez, yalnızca **"Yalnızca sistem sesi kaydı"** izni istenir.

## Gereksinimler

- macOS 14.4 veya sonrası
- Xcode (Swift 6 araç zinciri)

## Derleme ve çalıştırma

```bash
cd mac
scripts/build-app.sh --open
```

Komut `build/Psikonot.app` paketini oluşturur, imzalar ve açar. Simge menü çubuğunda dalga (〰) olarak görünür. Dock'ta görünmez.

Kodu düzenlemek için `open Package.swift` ile Xcode'da açabilirsiniz. Çalıştırmak için yine betiği kullanın, çünkü izinler (mikrofon, sistem sesi) yalnızca `.app` paketi içinden çalışır.

### İzinler

- **Mikrofon:** İlk "Seansı başlat"ta sorulur.
- **Sistem sesi:** İlk online seansta sorulur. Reddedilirse macOS hata vermez, sessiz kaydeder. Uygulama 20 saniye boyunca danışan kanalından ses gelmezse uyarı gösterir. İzni Sistem Ayarları → Gizlilik ve Güvenlik → Ekran ve Sistem Ses Kaydı bölümünden açabilirsiniz.

Şu an yerel (ad-hoc) imza kullanılıyor. macOS her yeni derlemeyi farklı bir uygulama gibi görebilir ve izinleri yeniden sorabilir. Apple Developer hesabı alındığında:

```bash
SIGN_IDENTITY="Developer ID Application: Ad Soyad (TAKIMID)" scripts/build-app.sh
```

### Arayüz görüntüsü (geliştirme)

Debug derlemesi pencereleri örnek verilerle PNG'ye çizebilir. Gerçek kayıt başlatmaz:

```bash
BIN="$(swift build --show-bin-path)/Psikonot"
PSIKONOT_SNAPSHOT=/tmp/ekran.png PSIKONOT_SNAPSHOT_VIEW=main PSIKONOT_SNAPSHOT_STATE=recording "$BIN"
```

- `PSIKONOT_SNAPSHOT_VIEW`: `main` (ana pencere) ya da `menu` (menü çubuğu paneli)
- `PSIKONOT_SNAPSHOT_STATE`: `new`, `recording` ya da `detail`
- `PSIKONOT_SNAPSHOT_DARK=1`: koyu tema

## Kayıtlar nerede?

`~/Library/Application Support/Psikonot/Seanslar/<tarih_saat>/`

- `seans.json` dosyasında başlangıç, bitiş, seans türü ve rıza onayı bulunur. Danışan adı tutulmaz.
- Klasör yalnızca kullanıcı tarafından okunabilir (700) ve Time Machine yedeğinin dışında tutulur.
- Kayıt başlarken `seans.json` hemen yazılır. Uygulama çökerse seans listede "Yarım kaldı" olarak görünür.

## Henüz olmayanlar

- [ ] Kaydı şifreleyip sunucuya yükleme, ardından yereldeki dosyayı silme
- [ ] Not taslağı hazır olunca bildirim
- [ ] Web uygulamasıyla giriş ve danışan eşleştirme
- [ ] Hoparlörle görüşmede yankı engelleme (şimdilik kulaklık önerilir)
- [ ] Notarize edilmiş dağıtım ve otomatik güncelleme
- [ ] Çökme sırasında `.m4a` dosyasının kurtarılması. Şu an çökme anında açık olan dosya okunamayabilir.
