# Psikonot Mac uygulaması: tasarım brifi

Bu brif, uygulamanın arayüzünü yeniden tasarlamak için hazırlandı. Uygulama çalışıyor; görünüşü ve deneyimi daha iyi olmalı. Bugünkü ekranlar `ekranlar/` klasöründe (1–9). Bunlar bir başlangıç noktası, uyulması gereken bir şablon değil.

---

## 1. Ürün tek cümlede

**Psikonot, Türk psikologların seanslarını kaydedip Türkçe metne çeviren ve not yazmalarına yardım eden bir Mac uygulamasıdır. Ses Mac'ten hiç çıkmaz.**

- **Kim kullanıyor:** Kendi muayenehanesinde ya da online çalışan psikologlar ve psikolojik danışmanlar.
- **Ne zaman açık:** Seans sırasında. Online seansta Zoom'un yanında; yüz yüze seansta masada, dizüstü bilgisayarda.
- **Ne işe yarıyor:** Seans sonrası not yazma süresini kısaltıyor. Her seans için 10–20 dakikalık iş birkaç dakikaya iniyor.
- **Kesin çizgi:** Uygulama **teşhis koymaz, tedavi önermez, risk puanı vermez.** Yalnızca seansta konuşulanları belgeler. Tasarım da bu sınırı hissettirmeli; "yapay zekâ seni analiz ediyor" havası olmamalı.

## 2. Bugün ne yapıyor? (Akış)

1. **Seans başlat.** Psikolog seans türünü seçer:
   - **Online:** Psikoloğun sesi mikrofondan, danışanın sesi bilgisayardan (Zoom/Meet/Teams) iki ayrı kanala kaydedilir. Kimin konuştuğu kesin bilinir.
   - **Yüz yüze:** Tek mikrofon. Kişiler sonradan seslerinden ayrılır. Psikolog odadaki kişi sayısını seçer (bireysel 2, çift ya da aile terapisi 3–4).

   Danışan adı yerine isteğe bağlı bir **kod** girilir (ör. "AY-03"). Danışandan **açık rıza** alındığı işaretlenmeden kayıt başlamaz; bu onay her seans için yeniden istenir.
2. **Seans sürerken:** Sayaç, iki kanalın canlı ses dalgası ve psikoloğun not alabileceği bir alan görünür. Danışan kanalından 20 saniye ses gelmezse uyarı çıkar (izin kapalı olabilir).
3. **Seansı bitir.** Kayıt bu Mac'te, cihaz üzerindeki bir yapay zekâ modeliyle **Türkçe metne çevrilir**. 50 dakikalık bir seans birkaç dakika sürer.
4. **Seans detayı:** Konuşmacılara ayrılmış metin dökümü ("Siz" / "Danışan" / "Kişi C"), ses kayıtlarını dinleme, psikoloğun notları.
5. **Dosya içe aktarma:** Başka bir yerde (telefon, Zoom kaydı) kaydedilmiş bir ses dosyası da eklenebilir. Konuşmacılar sesten ayrılır.
6. **Yakında, not taslağı:** Metin dökümünden seçilen şablona göre (BDT, şema terapi, EMDR, aile terapisi) not taslağı hazırlanacak. Psikolog düzenleyip onaylayacak. Bugün bu bölüm "Yakında" olarak görünüyor.

## 3. Hissettirmesi gerekenler

- **Güven ve gizlilik:** "Ses Mac'inizden çıkmaz", "Kayıtlar yedeğe girmez" gibi mesajlar ürünün en güçlü satış argümanı. Göz önünde, ama korku yaratmadan.
- **Sakinlik:** Seans sırasında açık duruyor. Dikkat dağıtmamalı, yanıp sönen ya da parlak bir şey olmamalı. Kayıt göstergesi net, ama ajite etmeyen bir şekilde.
- **Profesyonel ama sıcak:** Bir klinik yazılımı soğukluğunda değil; kâğıt, defter, sakin bir oda hissi.
- **"Ses kaydedici" değil, "seans notu asistanı":** Ürünün merkezi metin dökümü ve not. Kayıt bir araç.
- **İstenmeyenler:** Neon renkler, gökkuşağı gradyanlar, cam efekti (glassmorphism), çizgi film boş ekran illüstrasyonları, oyunlaştırma, yapay zekâ parıltısı ✨ simgeleri, "AI" vurgusu.

## 4. Marka

Mac uygulaması Apple'ın tasarım diline uyar. Belge zemini web sitesinin (`src/app/globals.css`) sıcak kâğıt tonudur; Bear ve iA Writer'daki gibi bir defter hissi verir. Metin ve çizgiler macOS'un kendi renkleridir; açık/koyu temaya ve "Kontrastı artır" ayarına kendiliğinden uyar. Marka renkleri vurgu olarak kullanılır.

| Token | Açık | Koyu | Kullanım |
|---|---|---|---|
| paper | `#FAF8F4` | `#171B1B` | Belge zemini (sıcak kâğıt) |
| fill | `quaternarySystemFill` | sistem | Ses eki, etiket, bilgi kutusu zemini |
| ink / muted / faint | `label` / `secondaryLabel` / `tertiaryLabel` | sistem | Metin hiyerarşisi |
| line | `separatorColor` | sistem | Ayraçlar |
| accent | `#1F5F5B` | `#79C0B5` | Petrol yeşili: ana düğme, seçili öğe, **terapist kanalı** |
| accentSoft | `#E6EFED` | `#1B2C2A` | Vurgulu yumuşak zemin |
| client | `#B0703A` | `#D9A66B` | Bakır: **danışan kanalı** |
| danger | `#C0392B` | `#FF6B5E` | Kayıt göstergesi, hata metni |
| dangerFill | `#C0392B` | `#B8443A` | "Bitir" düğmesinin zemini (koyu temada beyaz yazıyla yeterli kontrast) |
| warning | `#9A5B13` | `#E3A857` | "Yarım kaldı", uyarılar |

- **Tipografi:** Başlıklar Apple'ın serif yazı tipi New York (Kitaplar ve News'teki gibi), okuma metni ve arayüz SF Pro. Dört basamak: belge başlığı 30 pt yarı kalın serif, bölüm başlığı 18 pt yarı kalın serif, okuma metni 14 pt SF (satır aralığı 4), üst bilgi 12 pt SF. Marka adı "Psikonot" da serif. Kalınlık yalnızca başlıklarda; geri kalan hiyerarşi renkle (birincil/ikincil/üçüncül) kurulur. Sayaçlarda sabit genişlikli rakamlar.
- **Biçim:** Kart ve kenarlık yok; ekranlar Notlar, Craft ve Granola'daki gibi tek sütunlu, ortalanmış (en fazla 680 pt) bir belge. Bölümleri boşluk ve başlık ayırır. Yerel kontroller kullanılır (segment, açılır menü, `borderedProminent` düğme). Tek yüzen öğe kayıt çubuğu.
- **Kimlik (Kasım 2026 güncellemesi):** Bugünkü hâl fazla sade bulundu; karakter üç öğeden geliyor, sakinlik kuralı aynen geçerli.
  - **Koyu yeşil kenar çubuğu** (`pkSidebar`: açık `#1D4743`, koyu `#0F2321`). Her iki temada da koyu çizilir; üstte serif "Psikonot" ve bugünün tarihi. Menü çubuğu panelinin üst şeridi de aynı renk.
  - **Danışan monogramı:** Kodun baş harfleri ("AY-03" → AY) yuvarlak rozette. Renk koddan türetilen toprak tonlu sekizli paletten gelir; aynı danışan kenar çubuğunda, sayfa başlığında ve menü panelinde aynı renktedir. Yeni seansta kod yazılırken belirir.
  - **Nefes alan halka:** Canlı seansın sağ üstünde. Ortada süre ve kalan dakika; çevresindeki çizgiler son birkaç saniyenin sesi (sol yarı siz/yeşil, sağ yarı danışan/bakır; yüz yüzede tek kanal tüm halka). Arkadaki daire 5 saniyede bir yavaşça büyüyüp küçülür. "Hareketi azalt" açıkken durur.
  - Yeni seanstaki ayar satırları yumuşak bir zemin (`pkFill`) üstünde gruplanır.
  - **Liquid Glass (macOS 26/27):** Apple'ın sistem camı yalnızca kontrol katmanında: yüzen kayıt çubuğu (durum ve "Seansı bitir" tek cam yüzeyde birleşir), ana düğmeler (`glassProminent`), oynat düğmesi ve takvim kartları. Metin, döküm ve notlar kâğıt zeminde kalır; "İstenmeyenler"deki cam efekti yasağı süs amaçlı cam içindir. Belge sayfasının kenarları araç çubuğu ve kayıt çubuğunun altında yumuşakça kaybolur. macOS 14.4–15'te aynı öğeler eski görünümle çizilir. Dolu düğme zemini `pkAccentFill` (açık `#1F5F5B`, koyu `#2A736C`); koyu temada beyaz yazıyla yeterli kontrast için.
- **Hareket:** Kısa ve amaçlı, süs yok. Yay animasyonu (0,38 sn, sekmesiz) ve 0,2 sn solma. Sayfa bölümleri sırayla hafifçe yükselir, kayıt çubuğu alttan kayar, sayaç rakamları kayarak değişir, durum etiketleri büyüyüp küçülerek değişir, ilerleme çubukları akar. "Hareketi azalt" açıkken hepsi anında olur.
- **Renk kodu:** Terapist yeşil, danışan bakır; bu eşleşme her yerde tutarlı (canlı dalga, döküm, oynatıcı). Üçüncü ve sonraki kişiler nötr.

## 5. Platform ve kısıtlar

- **macOS 14.4+**, SwiftUI. Tasarım SwiftUI'ye aktarılabilir olmalı. Yerel macOS kontrolleri (seçim kutusu, açılır menü, segment kontrolü, kenar çubuğu) tercih edilir; her şeyi özel çizmek gerekmez.
- **İki yüzey var:**
  1. **Ana pencere:** Solda kenar çubuğu, sağda içerik. Varsayılan boyut 1000×700, en küçük 820×580. Hedef ekran 13" MacBook Air (1440×900).
  2. **Menü çubuğu paneli:** 300 pt genişliğinde küçük bir panel; seansı hızlıca başlatmak ve bitirmek için. Online seansta Zoom tam ekranken buradan kullanılır.
- **Açık ve koyu tema** ikisi de tam desteklenmeli.
- **Dil:** Bütün arayüz Türkçe. Türkçe kelimeler uzun olabilir ("Konuşmacılar ayrılıyor", "Danışan kanalı çevriliyor"); düzen buna dayanmalı.
- **Erişilebilirlik:** Klavye ile kullanım, VoiceOver etiketleri, "Hareketi azalt" ayarında animasyonsuz kayıt göstergesi, yeterli kontrast.

## 6. Ekranlar ve durumları

Her ekran için tasarlanması gereken durumlar listelendi. Ekran görüntüsü numaraları `ekranlar/` klasörüne karşılık geliyor.

### 6.1 Kenar çubuğu (tüm ana pencere ekranlarında)
- Notlar'daki not listesi gibi. Üstte arama ("Seanslarda ara": kod, not ve döküm içinde arar), araç çubuğunda "İçe aktar" ve "Yeni seans" (⌘N) simgeleri.
- Gruplar: Bugün, Dün, Önceki 7 gün, ay adları.
- Satır üç katman: **danışan kodu** (kalın); **saat** + önizleme (psikoloğun notunun ilk satırı, yoksa dökümün ilk cümlesi); en altta soluk tür ve süre. Durum: çevriliyorsa küçük dönen gösterge, kayıt yarım kaldıysa **Yarım** etiketi.
- Yeni seans açıkken listenin başında "Taslak" satırı; kayıt sürerken kırmızı "Kayıtta" satırı ve akan süre.
- Altta tek satır: "Kayıtlar yalnızca bu Mac'te" ve klasörü açan simge.
- Boş durum: "Henüz seans yok".

### 6.2 Yeni seans (1; takvim bağlanmamış hâl: 11)
- En üstte bugünün takvim etkinlikleri (seçilebilir kartlar) ya da "Takviminizi bağlayın" önerisi. Şu an süren etkinlik kendiliğinden seçilir; tarih satırı "Bugün 14:00–14:50 · Takvimden" olur.
- Boş bir not gibi: tarih satırı, **danışan kodu büyük başlık alanı olarak yazılır** ("Adı değil, kısaltma" notuyla).
- Başlığın altında özellik satırları: Seans türü (segment), Sizin sesiniz (mikrofon adı), Danışanın sesi (online; açılır menü) ya da Konuşan kişi (yüz yüze; 1–4 / Bilmiyorum).
- Rıza kutusu; işaretlenmeden "Kaydı başlat" pasif. Yanında "Ses dosyası içe aktar…" bağlantısı. Hata kutusu (izin yok → "Sistem Ayarları'nı aç").
- Ayraçtan sonra "Seans bitince" adımları (1 kayıt, 2 metne çevirme, 3 not taslağı: yakında) ve model durumu (indirilmedi / indiriliyor / yüklü).

### 6.3 Canlı seans (2, koyu: 9)
- Sayfanın tamamı not almak için: kırmızı "Kayıtta · 14:20'de başladı" satırı, başlık, etiketler (tür, kaynak, rıza alındı), çerçevesiz yazı alanı.
- Altta **yüzen kayıt çubuğu** (Granola gibi): kırmızı nokta ve süre, "Siz" ve "Danışan" küçük ses dalgaları, kırmızı "Bitir" (⌘.).
- Danışan kanalından 20 sn ses gelmezse sayfada uyarı kutusu.

### 6.4 Seans detayı (4, 3, 5; koyu: 10)
- Tek belge. Tarih satırı, başlık, etiketler: tür, süre (ya da "Yarım kaldı"), kaynak, döküm durumu ("Döküm hazır", "Çevriliyor", "Çevrilemedi").
- **Zaman şeridi:** Oynat/durdur, geçen süre, konuşmacıya göre renklenmiş ses dalgası (siz yeşil, danışan bakır, sessizlik soluk) ve konuşma payı ("Siz %38 · Danışan %62"). Online seansta iki kanal aynı anda, başlama farkı hesaba katılarak çalar. Şeride tıklayınca ses o andan çalar ve döküm o paragrafa kayar.
- **Notlarım:** çerçevesiz, otomatik kaydedilir.
- **Döküm:** senaryo düzeni; zaman etiketine tıklayınca o andan çalar, çalan paragrafın solunda konuşmacı renginde çizgi; aynı kişinin art arda cümleleri tek paragraf; renkli konuşmacı adı ve soluk zaman. "Kopyala". Tek kaynaklı kayıtta üstte "2 kişi sesten ayrıldı · Siz: Kişi B" seçimi (5). Durumlar: sırada, model hazırlanıyor, çevriliyor %62 (3), konuşmacılar ayrılıyor, hata + "Tekrar dene", model indirilmemiş, konuşma bulunamadı.
- **Not taslağı (yakında):** soluk başlık listesi ve "teşhis koymaz" ibaresi.
- Araç çubuğunda "Finder'da göster" ve "Çöp Kutusu'na taşı" (onaylı).

### 6.5 Ses dosyası içe aktarma (6)
- macOS sayfası (sheet): başlık, dosya eki (ad, süre; okunamazsa hata), form satırları (danışan kodu, konuşan kişi, rıza), sağ altta "Vazgeç" ve "İçe aktar ve çevir".
- Dosya pencereye sürüklenip bırakılarak da gelebilir.

### 6.6 Menü çubuğu paneli (7, koyu kayıt hâli: 8)
- Takvimden hazırlanan seans en üstte (kod, saat, uygulama; kaldırılabilir).
- Hazır: seans türü, rıza kutusu, "Kaydı başlat".
- Kayıtta: danışan kodu, sayaç, iki kanalın küçük dalgası, "Seansı bitir".
- Altta "Psikonot'u aç" ve "Çık" (kayıt sürerken pasif).

## 7. Metin ve dil kuralları

- Kısa, sade Türkçe. Düğmeler fiille başlar ("Seansı başlat", "Modeli indir", "İçe aktar ve çevir"); "Tamam", "Gönder" gibi belirsiz düğmeler yok.
- Hata mesajı kullanıcıyı suçlamaz ve bir çıkış yolu gösterir.
- Danışan adı hiçbir yerde istenmez; yalnızca kod.
- Tıbbi iddia yok: "analiz", "tanı", "değerlendirme" gibi kelimeler kullanılmaz; "belgeler", "döküm", "not taslağı" kullanılır.

## 8. Tasarımda yer açılması gerekenler (yakında)

1. **Not taslağı ekranı:** şablon seçimi; taslak bölümleri; düzenleme; döküme referans (hangi cümleden çıkarıldı); "Onayla ve kaydet"; PDF ya da kopyala.
2. **Danışan dosyası:** aynı koda ait seansların listesi, "son 3 seansın özeti".
3. **Hesap ve giriş:** web uygulamasıyla eşleşme (notlar daha sonra web'de de görülecek).
4. **Ayarlar:** model ve depolama, ses dosyasını döküm sonrası otomatik silme, varsayılan seans türü, kulaklık ve ses kaynağı.
5. **Bildirim:** "Metin dökümü hazır."
6. **İlk açılış:** ne yaptığını anlatan, izinleri (mikrofon, sistem sesi) ve model indirmeyi adım adım isteyen kısa bir karşılama.

## 9. Bugünkü tasarımın bilinen zayıflıkları

- Belge içinde arama (⌘F) ve sayfada döküm/not arasında hızlı geçiş yok; uzun seanslarda döküm çok uzar.
- İzin ve model indirme gibi ilk kurulum adımları dağınık; karşılama akışı yok.
- Uygulama genel olarak sade; illüstrasyon yalnızca ilk açılış, boş durumlar ve model indirme için düşünülüyor (tek renk, ince çizgili, soyut). Uygulama simgesi de yok.

## 10. Beklenen çıktı

- Ana pencere: Yeni seans, Canlı seans, Seans detayı (döküm hazır / çevriliyor / model yok), İçe aktarma, Not taslağı (taslak). **Açık ve koyu tema.**
- Menü çubuğu paneli: hazır ve kayıtta.
- İlk açılış akışı (3–4 adım).
- Bileşenler: seans satırı, kanal dalgası, süreç adımları, döküm satırı, durum etiketleri, düğmeler, uyarı kutuları.
- Renk ve yazı tokenları; yukarıdakilerden farklılaşıyorsa gerekçesiyle.
- Uygulama simgesi için 2–3 öneri.
