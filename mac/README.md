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

### Otomatik kayıt testi (geliştirme)

Debug derlemesi gerçek bir online seansı uçtan uca dener. Seansı başlatır, `say` ile Türkçe bir "danışan" konuşması çalar, bir not yazar, seansı bitirir ve iki dosyanın süresini ve ses seviyesini JSON olarak raporlar:

```bash
CONFIG=debug scripts/build-app.sh
open -n --env PSIKONOT_SELFTEST=15 --env PSIKONOT_SELFTEST_REPORT=/tmp/rapor.json build/Psikonot.app
```

Raporda iki dosyanın `seconds` değeri seans süresine yakın olmalı. Danışan dosyası belirgin şekilde kısaysa ses yanlış hızda kaydediliyor demektir.

## Kayıtlar nerede?

`~/Library/Application Support/Psikonot/Seanslar/<tarih_saat>/`

- `seans.json` dosyasında başlangıç, bitiş, seans türü ve rıza onayı bulunur. Danışan adı tutulmaz.
- Klasör yalnızca kullanıcı tarafından okunabilir (700) ve Time Machine yedeğinin dışında tutulur.
- Kayıt başlarken `seans.json` hemen yazılır. Uygulama çökerse seans listede "Yarım kaldı" olarak görünür.

## Metne çevirme (cihaz üzerinde)

Seans bitince kayıt bu Mac'te, [WhisperKit](https://github.com/argmaxinc/argmax-oss-swift) ile Türkçe metne çevrilir. Ses hiçbir sunucuya gönderilmez.

- **Modeller:** Whisper `openai_whisper-large-v3-v20240930_626MB` (627 MB) ve SpeakerKit (~11 MB). Kullanıcı "Modeli indir" düğmesine bastığında `~/Library/Application Support/Psikonot/Modeller` klasörüne iner. Klasör yedek dışında tutulur.
- **Yükleme:** Model, kayıt başlarken arka planda belleğe yüklenir. Seans bitince çeviri beklemeden başlar; kuyruk boşalınca model bellekten bırakılır (~1 GB).
- **İki kanal:** Her kanal ayrı çevrilir, sonra zamana göre birleştirilir. Kanalların başlama farkı `seans.json` dosyasında `clientChannelOffset` olarak tutulur.
- **Uydurma metin filtresi:** Whisper sessiz bölümlerde "Altyazı M.K." gibi kalıplar uydurabiliyor. VAD ile sessizlik atlanır, bilinen kalıplar ve "konuşma yok" olasılığı yüksek parçalar atılır.
- **Döküm:** `metin.json`. Psikolog kopyalayabilir; notta kullanmadan önce kontrol etmesi istenir.

### Tek kaynaklı kayıtlar: konuşmacı ayrımı

Yüz yüze seansta ve içe aktarılan dosyalarda tek ses kaynağı olduğu için konuşmacılar [SpeakerKit](https://github.com/argmaxinc/argmax-oss-swift) ile (pyannote, ~11 MB, cihaz üzerinde) sesten ayrılır.

- Kişi sayısı seansta ya da içe aktarırken seçilir (varsayılan 2; "Bilmiyorum" otomatik bulur).
- Psikoloğun hangi kişi olduğu soru sayısından tahmin edilir; döküm ekranından değiştirilebilir.
- Whisper uzun parçalardaki kısa cümleleri bazen atlıyor. Konuşmacı ayrımının konuşma bulduğu ama metinde karşılığı olmayan anlar ayrıca kesilip çevrilir.
- Her kayıt çevrilmeden önce 16 kHz mono WAV'a dönüştürülür (geçici dosya, iş bitince silinir).

### Ses dosyası içe aktarma

Kenar çubuğundaki "Ses dosyası içe aktar" ile ya da dosyayı pencereye sürükleyerek. Danışan kodu, kişi sayısı ve rıza onayı sorulur. Dosya seans klasörüne kopyalanır; asıl dosyaya dokunulmaz. Deneme:

```bash
open -n --env PSIKONOT_SELFTEST_IMPORT=/yol/kayit.mp3 --env PSIKONOT_SELFTEST_SPEAKERS=2 \
  --env PSIKONOT_SELFTEST_REPORT=/tmp/rapor.json build/Psikonot.app
```

Test sonuçları: [docs/ses-metin-testi.md](../docs/ses-metin-testi.md). Uçtan uca deneme (kayıt + çeviri):

```bash
CONFIG=debug scripts/build-app.sh
open -n --env PSIKONOT_SELFTEST=20 --env PSIKONOT_SELFTEST_TRANSCRIBE=1 \
  --env PSIKONOT_SELFTEST_REPORT=/tmp/rapor.json build/Psikonot.app
```

## Henüz olmayanlar

- [ ] Metin dökümünden not taslağı (Claude API, sunucu üzerinden)
- [ ] Döküm bitince bildirim
- [ ] Döküm bittikten sonra ses dosyasını silme seçeneği
- [ ] Web uygulamasıyla giriş ve danışan eşleştirme
- [ ] Hoparlörle görüşmede yankı engelleme (şimdilik kulaklık önerilir)
- [ ] Notarize edilmiş dağıtım ve otomatik güncelleme
- [ ] Çökme sırasında `.m4a` dosyasının kurtarılması. Şu an çökme anında açık olan dosya okunamayabilir.
