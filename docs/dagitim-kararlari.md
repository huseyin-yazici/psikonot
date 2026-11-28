# Mac uygulamasını dağıtmadan önce verilecek kararlar

**Durum:** Taslak, 26 Kasım 2026. Kararlar verildikçe "Karar" satırları doldurulacak.

## Bugünkü durum (ölçüldü)

| Parça | Boyut | Ne zaman iner | Nereden |
|---|---|---|---|
| `Psikonot.app` | 5,5 MB | Kurulumda | — |
| Whisper large-v3 turbo, sıkıştırılmış (`openai_whisper-large-v3-v20240930_626MB`) | 598 MB | "Modeli indir" düğmesiyle | Hugging Face `argmaxinc/whisperkit-coreml` |
| Konuşmacı ayrımı (SpeakerKit, pyannote) | 11 MB | Whisper ile birlikte | Hugging Face `argmaxinc/speakerkit-coreml` |
| **Toplam** | **~615 MB** | | |

- İndirmeden sonra macOS modeli Neural Engine için bir kez derler: 4–8 dakika.
- Çeviri sırasında ~1 GB bellek kullanılır; kuyruk boşalınca bırakılır. MacBook Air M2 8 GB'ta denendi.

## 1. Modeller nereden inecek?

**Sorun:** Bugün modeller Hugging Face'teki Argmax depolarından iniyor. Bunun üç riski var:
- Depo silinir ya da içeriği değişirse uygulama çeviri yapamaz, ya da beklenmedik bir model iner.
- İndirme hızını ve erişilebilirliği biz kontrol etmiyoruz.
- "Ses Mac'inizden çıkmaz" diyen bir ürün, kurulumda yabancı bir sunucuya bağlanıyor. Bu bağlantıda ses gitmiyor, ama gizlilik metninde açıkça yazılmalı.

**Seçenekler:**

| | Artı | Eksi |
|---|---|---|
| A. Hugging Face'ten devam | Hiç iş yok | Yukarıdaki riskler |
| B. Kendi depolamamız (ör. Cloudflare R2), sabit sürüm ve checksum | Kontrol bizde; model güncellemesi bizim kararımız; Türkiye'den hızlı | Küçük bir kurulum ve depolama maliyeti (R2'de çıkış trafiği ücretsiz) |
| C. Modeli uygulamaya gömmek | İnternet gerekmez | Uygulama ~620 MB olur; her güncellemede yeniden iner |

**Öneri:** B. Uygulama, modeli bizim adresimizden ve sabit bir sürümle indirir, dosyanın özetini (SHA-256) doğrular. Hugging Face yalnızca yedek kaynak olur.

**Karar:** —

## 2. Lisanslar

Hugging Face API'sinden ve depolardaki lisans notlarından kontrol edildi (26 Kasım 2026):

| Parça | Lisans | Ticari kullanım | Yapılacak |
|---|---|---|---|
| WhisperKit (Swift kütüphanesi) | MIT | Serbest | Uygulamada lisans metni |
| `argmaxinc/whisperkit-coreml` (Whisper'ın Core ML dönüşümü) | MIT | Serbest | Uygulamada lisans metni |
| Whisper model ağırlıkları (OpenAI) | MIT | Serbest | Uygulamada lisans metni |
| `argmaxinc/speakerkit-coreml` (konuşmacı ayrımı dönüşümü) | **CC BY 4.0** | Serbest, **atıf zorunlu** | "Hakkında / Lisanslar" ekranında Argmax'a atıf |
| ↳ Konuşma bölütleyici: pyannote `segmentation-3.0` | MIT | Serbest | Lisans metni |
| ↳ Ses kimliği çıkarıcı: WeSpeaker ön eğitimli modeli | WeSpeaker'ın model lisansı | **Kontrol edilecek** | Lisans sayfası okunmalı |
| ↳ Kümeleyici: BUT VBx | VBx lisansı | **Kontrol edilecek** | Lisans sayfası okunmalı |

Notlar:
- Argmax'ın ücretli "Pro" modelleri (`whisperkit-pro`, `speakerkit-pro`) ayrı ve kapalı lisanslı. Biz açık depoları kullanıyoruz; yanlışlıkla Pro'ya geçilmemeli.
- WeSpeaker ve VBx satırları, ürün satışa çıkmadan önce bir hukukçuyla birlikte netleştirilmeli.

**Karar:** —

## 3. İlk açılış deneyimi

**Sorun:** Bugün model indirme düğmesi yeni seans ekranının altında duruyor. Psikolog ilk seansını yapıp sonra fark ederse, seans bitince 600 MB indirme ve birkaç dakikalık hazırlık bekler.

**Öneri:** İlk açılışta kısa bir karşılama akışı:
1. Psikonot ne yapar (tek ekran)
2. Mikrofon izni
3. Sistem sesi izni (online seans için)
4. Model indirme, hemen başlar ve arka planda sürer. Ardından Neural Engine hazırlığı da arka planda yapılır.

İlk seansa gelene kadar her şey hazır olur.

**Karar:** —

## 4. Model gömülü mü, ayrı mı?

**Öneri:** Ayrı indirme (madde 1, seçenek B).
- Uygulama küçük kalır.
- Uygulama güncellemelerinde model yeniden inmez.
- Daha iyi bir Türkçe model çıkarsa yalnızca model değişir.

**Karar:** —

## 5. Dağıtım yolu

| | Artı | Eksi |
|---|---|---|
| Kendi sitemizden, Developer ID imzalı ve notarize | Hızlı başlar; sistem sesi kaydı ve dosya erişimi kısıtsız; güncellemeler bizde (Sparkle) | Ödeme ve lisans sistemi bizde |
| Mac App Store | Güven, kolay ödeme | Sandbox altında sistem sesi kaydı ayrıca denenmeli; inceleme süreci; %15–30 komisyon |

**Öneri:** Önce kendi sitemizden imzalı indirme. App Store'u ikinci aşamada, sandbox denemesinden sonra değerlendirmek.

**Gerekli:** Apple Developer hesabı (yıllık 99 $). Bugün uygulama yerel imzalı, bu yüzden macOS her derlemede izinleri yeniden sorabiliyor.

**Karar:** —

## 6. Donanım şartı

- **Yalnızca Apple Silicon (M1 ve sonrası) ve macOS 14.4+.**
  - Intel Mac'lerde Neural Engine yok; çeviri çok yavaşlar.
  - macOS 14.4 öncesinde sistem sesi kaydı yok.
- **En az 8 GB RAM, ~1 GB boş disk.**
- Bu şartlar satış sayfasında ve indirme sayfasında açıkça yazılmalı. Uygulama da açılışta kontrol edip anlaşılır bir mesaj göstermeli.

**Karar:** —

## Kaynaklar

- [argmaxinc/whisperkit-coreml](https://huggingface.co/argmaxinc/whisperkit-coreml), Hugging Face (MIT)
- [argmaxinc/speakerkit-coreml](https://huggingface.co/argmaxinc/speakerkit-coreml), Hugging Face (CC BY 4.0, alt modellerin lisans notlarıyla)
- [pyannote/segmentation-3.0 lisansı](https://huggingface.co/pyannote/segmentation-3.0/blob/main/LICENSE)
- [WeSpeaker model lisansı](https://github.com/wenet-e2e/wespeaker/blob/master/docs/pretrained.md#model-license)
- [BUT VBx lisansı](https://github.com/BUTSpeechFIT/VBx?tab=readme-ov-file#license)
- [argmaxinc/speakerkit-pro](https://huggingface.co/argmaxinc/speakerkit-pro): ücretli, kapalı lisans; kullanmıyoruz
