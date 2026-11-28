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

Komut `build/Psikonot.app` paketini oluşturur, imzalar ve açar. Uygulama Dock'ta görünür, menü çubuğunda da dalga (〰) simgesi vardır. Psikonot kayıt ya da çeviri yaparken betik onu kapatmaz.

Kodu düzenlemek için `open Package.swift` ile Xcode'da açabilirsiniz. Çalıştırmak için yine betiği kullanın, çünkü izinler (mikrofon, sistem sesi) yalnızca `.app` paketi içinden çalışır.

### Kurulum ve Dock

```bash
scripts/install.sh --dock
```

Derleyip `/Applications/Psikonot.app` olarak kurar ve Dock'a sabitler. Uygulama artık Dock'ta ve ⌘-Tab listesinde görünür; menü çubuğu simgesi de durur. Simge `scripts/make-icon.swift` ile çizilir (`Support/AppIcon.icns`).

### Kod değiştikçe otomatik kurulum

```bash
scripts/auto-install.sh ac      # aç
scripts/auto-install.sh durum   # çalışıyor mu, son kayıtlar
scripts/auto-install.sh kapat   # kapat
```

Bir launchd ajanı `Sources`, `Support` ve `Package.swift` dosyalarını izler. Değişiklik durulduktan 10 saniye sonra `scripts/install.sh` çalışır. Uygulama açıksa kapatılıp arka planda yeniden açılır; pencere öne gelmez.

- **Kayıt bölünmez:** Psikonot seans kaydederken ya da metne çevirirken `~/Library/Application Support/Psikonot/mesgul` dosyasını bırakır. Kurulum bu dosya varken uygulamayı kapatmaz, iş bitene kadar bekler.
- **Derleme hatası:** Derleme başarısız olursa kurulu sürüme dokunulmaz.
- **Kayıtlar:** `~/Library/Logs/Psikonot/otomatik-kurulum.log`

### İzinler

- **Mikrofon:** İlk "Seansı başlat"ta sorulur.
- **Sistem sesi:** İlk online seansta sorulur. Reddedilirse macOS hata vermez, sessiz kaydeder. Uygulama 20 saniye boyunca danışan kanalından ses gelmezse uyarı gösterir. İzni Sistem Ayarları → Gizlilik ve Güvenlik → Ekran ve Sistem Ses Kaydı bölümünden açabilirsiniz.

Betikler, Anahtar Zinciri'nde "Psikonot Yerel Imza" sertifikası varsa onunla imzalar. Bu sertifika yalnızca bu Mac'te geçerli, kendinden imzalı bir kod imzası sertifikasıdır. macOS uygulamayı bu sertifikanın kimliğiyle tanıdığı için izinler güncellemelerden sonra yeniden sorulmaz. Sertifika yoksa yerel (ad-hoc) imza kullanılır; o durumda macOS her derlemeyi farklı bir uygulama sayar ve izinleri yeniden sorabilir. Apple Developer hesabı alındığında:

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
- `PSIKONOT_SNAPSHOT_ACTIVATE=1`: uygulamayı bir saniyeliğine öne alır. macOS 26+'da cam düğmeler uygulama öne gelmediğinde soluk çizildiği için gerçek renkleri görmek için gerekir; odak kısa süre bu sürece geçer.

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

Kenar çubuğundaki "Ses dosyası içe aktar" ile ya da dosyayı pencereye sürükleyerek. Danışan kodu, kişi sayısı ve rıza onayı sorulur. Ses dosyası seans klasörüne kopyalanır; asıl dosyaya dokunulmaz.

**Video kayıtları** (Zoom'un `.mp4` kaydı, iPhone `.mov`) da içe aktarılabilir. Videodan yalnızca ses izi alınır ve `ice-aktarilan.m4a` olarak yazılır; görüntü Psikonot'a hiç kopyalanmaz. Zoom kaydı tek kanallı olduğu için konuşmacılar sesten ayrılır. Deneme:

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

## Takvim (isteğe bağlı)

Psikolog "Takvimi bağla" derse, Psikonot bu Mac'teki takvimi okur (EventKit, yalnızca okuma). Takvim uygulamasına eklenmiş iCloud, Google ve Exchange hesapları dahildir.

- **Sıradaki seans:** Bugünün etkinlikleri yeni seans sayfasında ve kenar çubuğunda görünür. Şu an süren ya da 15 dakika içinde başlayacak etkinlik kendiliğinden hazırlanır. Psikolog kaldırırsa o etkinlik bir daha kendiliğinden gelmez.
- **Seans türü:** Etkinlikte Zoom, Meet ya da Teams bağlantısı varsa seans online olur. Zoom ve Teams açıksa danışan sesi doğrudan o uygulamadan alınır. Bağlantı yoksa seans yüz yüze olur.
- **Danışan kodu:** Başlıkta "AY-03" gibi bir kod varsa o kullanılır. Yoksa psikoloğun ilk seferde yazdığı kod hatırlanır. Eşleştirme `takvim-kodlari.json` dosyasında başlığın SHA-256 özetiyle tutulur; başlık (danışanın adı) diske yazılmaz.
- **Planlanan bitiş:** Etkinliğin bitişi kullanılır (bitişe 5 dakikadan az kaldıysa seçilen süre). Ayrıntılar: [Seans süresi](#seans-süresi-ve-unutulan-kayıt).
- Gün boyu etkinlikler, iptal edilenler ve 3 saatten uzun bloklar seans sayılmaz.
- Takvime hiçbir şey yazılmaz. Ekran görüntüsünde takvim bağlanmamış hâli görmek için: `PSIKONOT_SNAPSHOT_STATE=new-nocal`.

## Danışanlar

Kenar çubuğunun üstündeki **Seanslar / Danışanlar** düğmesiyle danışan listesine geçilir.

- **Kimlik kodudur** ("AY-03"). "AY-03", "ay 03" ve "AY03" aynı danışan sayılır.
- **İsim etiketi** isteğe bağlıdır ve yalnızca bu Mac'te, ana pencerede görünür: danışan listesi, danışan sayfası, seans sayfası ve yeni seans sayfası. Kayıt sırasındaki ekrana (ekran paylaşımı riski), menü çubuğu paneline, bildirimlere ve seans klasörlerine hiç yazılmaz.
- **Yeni seans:** Kodu yazın ya da yanındaki menüden danışan seçin. Kod tanınırsa isim etiketi, seans sayısı ve son seans tarihi görünür; tanınmazsa kayıt başlarken yeni danışan olarak eklenir (isterseniz isim etiketiyle). İçe aktarmada da aynıdır.
- **Varsayılanlar:** Her seansta seçilen tür, süre ve kişi sayısı danışana kaydedilir. Bir sonraki seansta kendiliğinden seçilir. Takvimden gelen seansta etkinliğin türü öncelikli kalır.
- **Kayıt sırasında:** Danışan kartı bunun kaçıncı seans olduğunu, geçen seansın tarihini ve geçen seansta alınan notu gösterir.
- **Danışan sayfası:** Kod ve isim etiketi, varsayılan ayarlar, yazılı rıza formu tarihi, genel notlar ve tüm seanslar. Kod değiştirilirse bağlı seansların kodu da güncellenir.
- **Listeden kaldırma:** Seanslar silinmez; seans listesinde kalır. İsim etiketi ve genel notlar silinir.
- **Dosya:** `~/Library/Application Support/Psikonot/danisanlar.json` (izin 600, yedek dışı). Seans dosyasında `clientID` ve kod tutulur, isim etiketi tutulmaz.
- **İlk açılış:** Kodlu eski seanslar kodlarına göre danışanlara bağlanır; eksik danışanlar bir kez oluşturulur. Sonra listeden kaldırılan danışan kendiliğinden geri gelmez.
- Ekran görüntüsü: `PSIKONOT_SNAPSHOT_STATE=client`. Uzun sayfalar için `PSIKONOT_SNAPSHOT_HEIGHT=1150`.

## Seans süresi ve unutulan kayıt

Bireysel seanslar çoğunlukla 45–50 dakika sürer. Çocuk seansları 40–45 dakika; çift, aile, EMDR ve ilk görüşmeler 60–90 dakika sürer. Uygulama 50 dakikayı varsayar, 90 dakikaya kadar sorunsuz çalışır.

- **Süre seçimi:** Yeni seans sayfasında ve menü panelinde 30 / 45 / **50** / 60 / 90 dakika seçilir. Son seçim hatırlanır. Takvimden gelen seansta etkinliğin süresi kullanılır.
- **Kalan süre:** Kayıt sırasında halkanın ortasında görünür; süre dolunca "Süre doldu" yazar. Seans kendiliğinden bitmez.
- **Hatırlatmalar** (uygulamada ve macOS bildirimi olarak; bildirimde danışan kodu yer almaz):
  - Planlanan bitişin üzerinden 15 dakika geçince, sonra her 30 dakikada bir: "Kayıt hâlâ sürüyor".
  - İki kanalda da 10 dakika ses yoksa (yaklaşık -40 dB altı).
  - 2 saat 45 dakikada: "Kayıt 15 dakika sonra duracak".
- **3 saat sınırı:** Kayıt 3 saatte kendiliğinden durur, notlar ve ses saklanır. `seans.json` dosyasında `stoppedAtLimit: true` olarak işaretlenir. Takvimde de 3 saatten uzun bloklar seans sayılmaz.
- **Bildirim izni:** İlk "Kaydı başlat"ta sorulur. Reddedilirse uyarılar yalnızca uygulamada görünür.
- **Ardışık seanslar:** 50 dakikalık bir seansın çevirisi 4–9 dakika, 90 dakikalık bir seansınki 8–16 dakika sürer. Seanslar arasındaki 10 dakikalık ara her zaman yetmez. Kayıt sürerken başlayan çeviriler tek iş parçacığıyla, düşük öncelikte çalışır; zaten başlamış bir çeviri olduğu hızda devam eder.

Deneme (debug; süreler 60'a bölünür, 3 saat sınırı 3 dakikaya iner):

```bash
CONFIG=debug scripts/build-app.sh
open -n --env PSIKONOT_SELFTEST=240 --env PSIKONOT_GUARD_SCALE=60 \
  --env PSIKONOT_SELFTEST_REPORT=/tmp/rapor.json build/Psikonot.app
```

Raporda `stoppedAtLimit: true` ve `recordedSeconds` ≈ 180 olmalı. Uyarı görünümünün ekran görüntüsü: `PSIKONOT_SNAPSHOT_STATE=recording-warning`.

## Henüz olmayanlar

- [ ] Metin dökümünden not taslağı (Claude API, sunucu üzerinden)
- [ ] Döküm bitince bildirim
- [ ] Döküm bittikten sonra ses dosyasını silme seçeneği
- [ ] Web uygulamasıyla giriş ve danışan eşleştirme (Mac'teki danışan kimlikleri UUID; eşleştirmeye hazır)
- [ ] Hoparlörle görüşmede yankı engelleme (şimdilik kulaklık önerilir)
- [ ] Notarize edilmiş dağıtım ve otomatik güncelleme
- [ ] Çökme sırasında `.m4a` dosyasının kurtarılması. Şu an çökme anında açık olan dosya okunamayabilir.
