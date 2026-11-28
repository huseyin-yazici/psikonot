# Not taslağı için yapay zekâ seçimi

**Durum:** Araştırma, 27 Kasım 2026. Karar, aşağıdaki karşılaştırma denemesinden sonra verilecek.

**Not:** Bu belgeyi Anthropic'in modeli Claude hazırladı. Taraflı olma riskine karşı her sayı kaynağıyla verildi ve son kararı kendi denememize bıraktık.

## Görev ne?

Seans bittikten sonra Türkçe döküm (50 dakikalık seans için kabaca 15–25 bin token) sunucumuza gelir. Model bundan şablon başlıklarıyla bir not taslağı çıkarır: getirilen konu, gözlemler, teknikler, ev ödevi, plan. Her madde dökümdeki cümleye bağlanır. Model tanı koymaz, risk puanı vermez. Psikolog onaylamadan hiçbir şey kaydedilmez.

Bu görevde önemli olanlar, önem sırasıyla:

1. **Uydurmamak:** Dökümde olmayan bir şeyi nota yazmamak.
2. **Atlamamak:** Önemli bir şeyi, özellikle risk cümlelerini kaçırmamak.
3. **Türkçe:** Akıcı ve doğru klinik Türkçe.
4. **Veri:** Sağlık verisi olduğu için nerede işlendiği ve saklanıp saklanmadığı.
5. **Hız:** Seans bitince taslak birkaç dakika içinde hazır olmalı. Metne çevirme zaten birkaç dakika sürüyor, yani saniyeler belirleyici değil.
6. **Fiyat:** Seans başına birkaç kuruş ile birkaç lira arası; abonelik fiyatının yanında küçük.

## Raporlanmış ölçümler ne diyor?

### Türkçe

- **Kapalı modeller için bağımsız ve güncel bir Türkçe ölçüm yok.**
  - [TurkBench](https://arxiv.org/html/2601.07020v2) (SIGTURK 2026) ve [Cetvel](https://aclanthology.org/2026.eacl-long.46/) (EACL 2026) yalnızca açık modelleri ölçüyor.
  - GPT, Claude ve Gemini'yi birlikte ölçen son akademik sonuç 2024 tarihli [TurkishMMLU](https://arxiv.org/pdf/2407.12402): GPT-4o 83,1, Claude 3 Opus 79,1. Artık çok eski.
- **Açık modeller arasında (TurkBench):**
  - Genel ortalamada en iyisi gpt-oss-120b (78,6), ardından GLM-4.6 (76,9), DeepSeek-V3.1 (75,2) ve Qwen3-80B (75,0).
  - Özetlemede gpt-oss-120b ve Qwen3 modelleri yaklaşık 82 alıyor.
  - Doğruluk ölçümünde (uydurma) en iyiler DeepSeek-V3.1 (77,2) ve Qwen3-235B (77,4).
- **Türkçeye özel küçük modeller zayıf.** Kumru-2B TurkBench ortalamasında 27,3 alıyor. Cetvel de Türkçe odaklı modellerin genel modellerin gerisinde kaldığını bildiriyor.
- Sonuç: Türkçe kalitesini **kendi dökümlerimizle ölçmemiz gerekiyor**. Hazır bir sıralama yok.

### Uydurma (halüsinasyon)

[Vectara uydurma tablosu](https://github.com/vectara/hallucination-leaderboard) (24 Kasım 2026 güncellemesi). Bir metni özetlerken kaynakta olmayan bilgi ekleme oranını ölçüyor:

| Model | Uydurma oranı |
|---|---|
| DeepSeek V4.1 Flash | %4,2 |
| GPT-5.4 mini | %5,5 |
| GPT-6 Sol | %6,5 |
| GPT-5.4 | %7,0 |
| Gemini 2.5 Pro | %7,0 |
| Llama 4 Maverick | %8,2 |
| GPT-6 Astra | %8,7 |
| Qwen3-235B | %9,3 |
| **Claude Opus 5.5** | **%9,9** |
| Gemini 4 Argon | %12,1 |
| gpt-oss-120b | %14,2 |
| Mistral Large 3 | %14,5 |
| Grok 4.1 Fast | %17,8–19,2 |

Bu tabloyu dikkatli okumak gerekiyor:

- **Neyi ölçüyor:** İngilizce, kısa haber özetleri; değerlendirmeyi de bir otomatik model (HHEM) yapıyor. Bizim görevimiz Türkçe, uzun ve konuşma dökümü.
- **Neyi ölçmüyor:**
  - Atlanan bilgiyi. Klinik notta bu en az uydurma kadar önemli.
  - Ayrıca ölçülen modellerin çoğu bizim kullanacağımız sürümler değil: Claude Sonnet 5.5, Haiku 5.5, GPT-6.2 ve Gemini 4 Hydrogen tabloda yok.
- **Fark yaratan ne:** Kendi taslak sürecimizdeki önlemler. Her maddenin dökümdeki cümleye bağlanması ve psikoloğun onayı, model farkından daha çok iş görür.

### Klinik not ve psikoterapi

- **MedHELM** ([makale](https://arxiv.org/html/2505.23802), [site](https://medhelm.org/)): 2025'teki klinik not üretme ölçümünde Claude 3.5/3.7 Sonnet 0,82–0,83, GPT-4o 0,79–0,80, Gemini 2.0 0,74–0,78, DeepSeek R1 ve o3-mini 0,85 aldı. Güncel modellerin kategori sonuçlarını bulamadım.
- **Psychotherapy Research (Eylül 2026):**
  - Klinisyen ve yapay zekâ özetleri körleme karşılaştırıldı: 36 seans, 1.008 özet.
  - Sonuç: Yapay zekâ seansın yapısal içeriğini yakalıyor ama klinisyenin ince anlayışına henüz ulaşmıyor.
  - Önerilen yöntem: **"taslak yaz, klinisyen gözden geçirsin"**. Bizim tasarımımız tam olarak bu.
- **[TN-Eval](https://aclanthology.org/2025.acl-industry.14.pdf) (ACL 2025):** Terapistler yapay zekâ notlarını daha çok beğendi, ama bu notlarda uydurma vardı. Yani "iyi görünen not" ile "doğru not" ayrı şeyler.

## Hız ve fiyat

Varsayım: seans başına 20 bin token girdi, düşünme dahil yaklaşık 4 bin token çıktı. Hızlar [Artificial Analysis](https://artificialanalysis.ai/models) ve model sayfalarından alındı.

| Model | Fiyat (girdi / çıktı, 1M token) | Seans başına | Çıktı hızı | Taslak süresi (tahmini) |
|---|---|---|---|---|
| Claude Opus 5.5 | $4 / $20 | ~$0,16 | ~80 tok/sn ([AA](https://artificialanalysis.ai/ja/models/releases/claude-opus-5-5)) | ~50 sn |
| Claude Opus 5.5, hızlı mod | $8 / $40 | ~$0,32 | ~2,5 kat | ~20 sn |
| Claude Sonnet 5.5 | $2 / $10 | ~$0,08 | ölçüm bulunamadı (AA'da görev süresi Opus'un yarısı) | ~25–35 sn |
| Claude Haiku 5.5 | $0,10 / $0,50 | < $0,01 | — | kısa |
| GPT-6.2 Sol | $2 / $10 ([AA](https://artificialanalysis.ai/models/gpt-6-2-sol)) | ~$0,08 | ~61–64 tok/sn | ~65 sn |
| Gemini 4 Hydrogen | $1,50 / $7,50 ([kaynak](https://www.datastudios.org/post/google-gemini-4-hydrogen-launch-api-pricing-gemini-app-search)) | ~$0,06 | ~170–236 tok/sn (kaynaklar çelişiyor) | ~20 sn |

Bu tablodan çıkanlar:

- **Fiyat belirleyici değil.** Ayda 80 seans yapan bir psikolog için en pahalı seçenek bile ayda 15 $ civarı.
- **Hız da belirleyici değil.** Taslak, metne çevirmenin bitmesinin ardından arka planda hazırlanacak. 20 saniye ile 1 dakika arasındaki fark psikoloğun hissedeceği bir şey değil. Hız gerekirse Opus 5.5'in hızlı modu ya da Gemini 4 Hydrogen var.
- **Tablodaki gecikmeler başka iş için.** Artificial Analysis'teki "ilk cevap" süreleri (Opus 5.5 Max'te 330 sn gibi) uzun, çok adımlı görevlerde ve en yüksek düşünme ayarında ölçülüyor. Tek bir not taslağı için geçerli değil.

## Veri nerede işleniyor?

- **KVKK:** Kurul henüz hiçbir ülke için yeterlilik kararı vermedi, AB için de vermedi. Bu yüzden ABD'ye de AB'ye de aktarımda standart sözleşme ve 5 iş günü içinde Kurul'a bildirim gerekiyor ([özet](https://www.gunespartners.com/makale/yurt-disina-veri-aktarimi-7499-sayili-kanun)). AB'de işlemek KVKK yükünü kaldırmıyor, ama güven ve satış açısından artı. Sağlık verisi için ek kurallar bir hukukçuyla netleşmeli.
- **Claude:**
  - Anthropic'in kendi API'sinde işlem yeri yalnızca "ABD" ya da "küresel" seçilebiliyor.
  - AB'de işlemek için Claude'u Amazon Bedrock'un AB bölgelerinden (Frankfurt vb.) ya da Google Vertex AI'ın AB bölgelerinden kullanmak gerekiyor ([karşılaştırma](https://kontinent.ai/en/blog/claude-in-the-eu-four-ways-compared)). Opus 5.5'in bu bölgelerde olup olmadığı doğrulanmalı.
  - Verinin saklanmaması (zero data retention) için Anthropic ile ayrıca anlaşma yapılabiliyor.
- **OpenAI:** Azure'un AB veri sınırıyla AB'de işlenebildiği söyleniyor; bunu doğrulayamadım.
- **Gemini:** Vertex AI'ın AB bölgeleriyle.
- **Türkiye'de işlemek:** Ancak açık bir modeli (gpt-oss-120b, Qwen3-235B, DeepSeek) Türkiye'deki bir sunucuda kendimiz çalıştırırsak mümkün. Yurt dışına aktarım ortadan kalkar. Ama GPU sunucusu pahalı, işletme yükü bizde, kalitesi de ölçülmeli. Hastane gibi büyük kurumsal müşteriler için ileride düşünülebilir.
- **Bu Mac'te çalıştırmak:** Uygun değil. macOS 27'nin cihaz üstü modelinin Türkçe desteği doğrulanmadı. 8 GB'lık Mac'te Whisper'ın yanında çalışacak küçük modeller de Türkçe klinik not için yetersiz.

## Değerlendirme

| Model | Türkçe | Uydurma (Vectara) | Hız | Fiyat | AB'de işleme | Sonuç |
|---|---|---|---|---|---|---|
| **Claude Opus 5.5** | Ölçülecek; Claude'un Türkçe akıcılığı iyi biliniyor | %9,9 | Orta | En yüksek | Bedrock / Vertex AB | **Başlangıç adayı** |
| **Claude Sonnet 5.5** | Ölçülecek | Ölçülmemiş | İyi | Orta | Bedrock / Vertex AB | **Güçlü aday** |
| **GPT-6.2 Sol** | Ölçülecek | GPT-6 Sol %6,5 (en düşüklerden) | Orta-yavaş | Orta | Azure AB (doğrulanmalı) | **Güçlü aday** |
| **Gemini 4 Hydrogen** | Ölçülecek | Ölçülmemiş; Gemini 4 Argon %12,1 | En hızlı | En düşük | Vertex AB | **Aday** |
| DeepSeek V4 / V4.1 | Açık sürümleri Türkçede iyi | V4.1 Flash %4,2 | — | Düşük | Çin merkezli API; kendimiz kurarsak Türkiye | Kendi sunucumuzda kurulacaksa |
| gpt-oss-120b / Qwen3-235B | TurkBench'te açık modellerin en iyileri | %14,2 / %9,3 | — | Kendi sunucumuz | Türkiye'de mümkün | Kurumsal "Türkiye'de kalsın" seçeneği için |
| Grok | — | %17,8–20,2 | — | — | — | Önerilmez |
| Mistral | Zayıf | %14,5–22,7 | — | — | AB | Önerilmez |
| Türkçe küçük modeller (Kumru vb.) | Zayıf | — | — | — | Türkiye | Önerilmez |
| Cihaz üstü (Apple vb.) | Doğrulanmadı | — | — | Ücretsiz | Mac | Şimdilik uygun değil |

## Öneri

1. **Karar ölçerek verilecek.** Raporlanmış ölçümler bu görevi (Türkçe psikoterapi dökümü → klinik not) doğrudan ölçmüyor. Dört aday kendi denememize girmeli: Claude Opus 5.5, Claude Sonnet 5.5, GPT-6.2 Sol, Gemini 4 Hydrogen.
2. **Deneme düzeni:**
   - 10 kurgu Türkçe seans dökümü hazırlanır (canlandırma kayıtları).
   - Her döküm için "notta mutlaka olması gerekenler" ve "olmaması gerekenler" listesi psikolog tarafından yazılır.
   - Her modelden 3'er taslak alınır ve şunlar ölçülür:
     - uydurulan madde sayısı,
     - atlanan önemli madde sayısı (risk cümleleri ayrıca sayılır),
     - Türkçe kalitesi (psikolog puanı, 1–5),
     - şablona uyum, süre ve maliyet.
   - Değerlendirmeyi kör yapmak, yani psikoloğun taslağı hangi modelin yazdığını bilmemesi, Claude'un bu belgeyi yazmış olmasından kaynaklanabilecek taraflılığı da dengeler.
3. **Deneme sonuçlanana kadar varsayılan:** Claude Opus 5.5, orta düşünme ayarıyla.
   - Gerekçe: Klinik notta yanlış maliyetli, bu yüzden en yetenekli seçenekle başlamak güvenli.
   - Ürünün mimarisi zaten Claude API üzerine planlandı.
   - Sonnet 5.5 ya da GPT-6.2 Sol denemede eşit çıkarsa yarı fiyatına geçilir.
4. **Veri:** Pilot için Claude'u Amazon Bedrock'un AB bölgesinden kullanmak; verinin saklanmaması seçeneğini doğrulamak; KVKK standart sözleşmesini ve Kurul bildirimini bir hukukçuyla hazırlamak. Modeli değiştirilebilir yapacak bir sunucu katmanı kurmak; böylece denemenin sonucuna göre model tek ayarla değişir.
5. **İleride:** "Veri Türkiye'den çıkmasın" diyen kurumsal müşteriler için Türkiye'de barındırılan bir açık model. Bu da aynı deneme setiyle ölçülür.

## Kaynaklar

- Türkçe: [TurkBench](https://arxiv.org/html/2601.07020v2), [Cetvel](https://aclanthology.org/2026.eacl-long.46/), [TurkishMMLU](https://arxiv.org/pdf/2407.12402), [MMLU-Pro-TR](https://github.com/bezir/MMLU-pro-TR)
- Uydurma: [Vectara Hallucination Leaderboard](https://github.com/vectara/hallucination-leaderboard)
- Klinik: [MedHELM](https://arxiv.org/html/2505.23802), [TN-Eval](https://aclanthology.org/2025.acl-industry.14.pdf), [psikoterapi özeti karşılaştırması](https://mail.scholarbro.com/p/188983-a-comparative-evaluation-of-llm-generated-and-clinician-written-psycho), [MI diyalog özetleme](https://arxiv.org/html/2511.22818), [ruh sağlığında LLM'ler sistematik derleme](https://arxiv.org/pdf/2608.18080)
- Hız ve fiyat: [Artificial Analysis modeller](https://artificialanalysis.ai/models), [Claude Opus 5.5](https://artificialanalysis.ai/ja/models/releases/claude-opus-5-5), [GPT-6.2 Sol](https://artificialanalysis.ai/models/gpt-6-2-sol), [Gemini 4 Hydrogen](https://www.datastudios.org/post/google-gemini-4-hydrogen-launch-api-pricing-gemini-app-search)
- Veri: [Claude için AB seçenekleri](https://kontinent.ai/en/blog/claude-in-the-eu-four-ways-compared), [Claude veri konumu](https://lingarogroup.com/insights/claude-data-residency-and-compliance-explained), [KVKK yurt dışı aktarım (7499 sonrası)](https://www.gunespartners.com/makale/yurt-disina-veri-aktarimi-7499-sayili-kanun)
- Cihaz üstü: [macOS 27 Foundation Models](https://developer.apple.com/wwdc26/guides/macos/)

Bazı kaynaklar üçüncü taraf blog ve derleme siteleri. Özellikle fiyat, hız ve AB bölgesi bilgileri karar öncesinde sağlayıcıların kendi sayfalarından doğrulanmalı.
