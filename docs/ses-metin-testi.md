# Türkçe ses-metin testi

## 1. Tur: cihaz üzerinde Whisper (26 Kasım 2026)

**Amaç:** Sesi Mac'ten hiç çıkarmadan Türkçe seans kaydını metne çevirmek mümkün mü?

**Ortam:** MacBook Air M2, 8 GB RAM, macOS 26.5. WhisperKit 1.1.1 (Core ML, Neural Engine).

**Test kaydı:** Canlandırma bir BDT seansı. Terapist 107 kelime (55 sn), danışan 85 kelime (49 sn). İçerikte otomatik düşünce, panik atak, düşünce kaydı ve ev ödevi gibi terimler var. Metinler `tools/stt-test/` klasöründe. Ses, macOS'un Türkçe sesi Yelda ile üretildi.

> **Önemli:** Sentetik ses en kolay durumdur. Gerçek konuşmada aksan, yarım cümleler, üst üste konuşma, ağlama ve Zoom sıkıştırması olur; hata oranı mutlaka artar. Bu tur yalnızca yöntemin çalıştığını gösterir, kaliteyi kanıtlamaz.

### Sonuçlar

| Model | Boyut | Terapist WER | Danışan WER | Çeviri hızı (RTF) |
|---|---|---|---|---|
| large-v3-turbo, sıkıştırılmış | 627 MB | %0 | %2,4 | 0,09 |
| large-v3-turbo, tam | 1.638 MB | %0 | %3,5 | 0,07 |

WER: kelime hata oranı. RTF: işlem süresinin ses süresine oranı (0,09 ≈ 1 dakikalık ses 5,4 saniyede çevrilir).

**Hatalar (danışan kanalı):**
- "iş yeri" → "işi yeri"
- "övmüştü" → "ölmüştü". Anlamı tamamen değiştiren bir hata. Notun psikolog onayı olmadan kaydedilmemesi bu yüzden şart.
- Yalnızca tam modelde: "konuştuğumda" → "konuştuğunda"

Sayılar rakamla yazılıyor ("gece 3'te", "80, 85"). Bu not için sorun değil.

### Süre

| Durum | Model yükleme | 50 dk seans (2 kanal, ~100 dk ses) |
|---|---|---|
| İlk kurulum (indirme + Neural Engine derlemesi) | 4–8 dk, bir kez | — |
| Model önbellekteyken | 1–9 sn | ~7–9 dk |
| macOS önbelleği boşalttıysa | 1,5–2,5 dk | +1,5–2,5 dk |

Sessiz bölümleri atlarsak (her kanalda konuşma süresi seansın kabaca yarısı) çeviri süresi yaklaşık yarıya iner.

### Çıkarımlar

1. **Cihaz üzerinde çeviri uygulanabilir.** Bu, "ses Mac'inizden hiç çıkmaz" vaadini mümkün kılıyor. KVKK açısından yurt dışına ses aktarımı da ortadan kalkıyor.
2. **Sıkıştırılmış model (627 MB) yeterli.** Kalite tam modelle aynı, boyutu üçte bir, 8 GB'lık Mac'ler için daha uygun.
3. **Model seans sırasında yüklenmeli.** Psikolog "Seansı bitir"e bastığında model hazır olmalı; yoksa yükleme 2,5 dakikayı bulabilir.
4. **Proje dosyasındaki "2 dakika içinde not" hedefi cihaz üzerinde tutmaz.** Sessizlik atlansa da 50 dakikalık seans için 4–5 dakika gerçekçi. Seans sırasında parça parça çevirmek (kayıt sürerken) bu süreyi neredeyse sıfıra indirebilir; bu ayrıca denenmeli.

## 2. Tur: gerçek kayıt, tek kaynak, konuşmacı ayrımı (26 Kasım 2026)

**Kayıt:** İki kişinin canlandırma seansı, 2 dk 38 sn, tek kanal MP3. Gerçek insan sesi; bir taraf psikolog rolünde.

**Yöntem:** Uygulamaya "Ses dosyası içe aktar" ile eklendi. Önce Whisper ile metne çevrildi, ardından SpeakerKit (pyannote, ~11 MB, cihaz üzerinde) ile konuşmacılar sesten ayrıldı.

### Sonuçlar

- **Konuşmacı ayrımı:** 2 kişi doğru bulundu. Satırların neredeyse hepsi doğru kişiye atandı. Psikoloğun kim olduğu soru sayısından doğru tahmin edildi; yanlışsa psikolog tek tıkla değiştirebiliyor.
- **Kelime hataları:** Az. "bıraktığı his" → "fiş", "kaçacak alan" → "alay", "küçük bir adım" → "adam".
- **Süre:** 2,5 dakikalık kayıt için 21 saniye (metne çevirme + konuşmacı ayrımı).
- **En önemli bulgu, kısa cümlelerin atlanması:** Whisper, uzun bir parçanın içindeki kısa soruları bazen hiç yazmadı (bu kayıtta psikoloğun 3 sorusu). Hangilerinin atlandığı, sesin nasıl dönüştürüldüğüne göre 0 ile 3 arasında değişti; yani güvenilir değil.
  - Her konuşma sırasını ayrı çevirmek soruları geri getirdi, ama bağlamsız kısa parçalarda uydurma metin çıktı ("İstas, İntek") ve süre 5 katına çıktı.
  - **Uygulamada seçilen yol:** Kayıt bütün hâlinde çevrilir. Konuşmacı ayrımının "biri konuşuyor" dediği ama metinde karşılığı olmayan anlar ayrıca kesilip çevrilir. Yalnızca emin olunan sonuçlar eklenir. Bu kayıtta 3 sorudan 1'i geri geldi, süre değişmedi.
- **"Altyazı M.K." uydurması:** Whisper'ın bilinen Türkçe uydurması gerçek kayıtta da çıktı. "altyazı" geçen parçalar atılıyor.

### Çıkarımlar

1. **Tek kaynaktan konuşmacı ayrımı uygulanabilir.** Yüz yüze seans ve dışarıdan kayıt için yeterli.
2. **Atlanan kısa cümleler gerçek bir risk.** Psikoloğun sorusu kaybolursa not eksik çıkar. Psikolog onayı şart; ileride Türkçe için daha uygun bir model ya da bulut servisiyle karşılaştırılmalı.
3. **Online seansta iki ayrı kanal hâlâ en güvenilir yol.** Orada konuşmacı tahmini hiç gerekmiyor.

### Sıradaki tur

- **Gerçek insan sesiyle canlandırma:** İki kişi, Zoom üzerinden, 5–10 dakika, Psikonot ile kaydedilecek. Doğru metin kayıttan sonra elle yazılacak.
- **Karşılaştırma için 1–2 bulut servisi:** Fark büyük değilse cihaz üzerinde kalmak gizlilik açısından açık ara üstün.

### Tekrar çalıştırma

```bash
brew install whisperkit-cli
tools/stt-test/run-whisperkit.sh                         # örnek kayıtla
tools/stt-test/run-whisperkit.sh kayit.wav dogru-metin.txt  # kendi kaydınızla
```
