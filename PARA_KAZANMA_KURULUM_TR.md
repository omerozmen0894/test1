# Wrap Maze — Para kazanma kurulumu

Kodda hazır olanlar:
- Google AdMob reklamları:
  - Ödüllü reklamlar (oyuncu isterse izler):
    - İpucu bitince "reklam izle, ücretsiz ipucu" (günde 8). 25 jeton seçeneği de duruyor.
    - Kaybedince "reklam izle, devam et" (günde 5).
    - Kazanınca "2× jeton" (günde 10).
    - Mağazada "ücretsiz jeton" (+40, günde 5).
  - Geçiş reklamı yalnızca "Sonraki bölüm"e geçerken çıkar. Sınırları: 8. bölümden önce yok, en fazla 3 bölümde ve 3 dakikada bir, oturumun ilk 2 dakikasında ve kayıptan sonra yok.
  - Reklam içeriği aile dostu (PG) ile sınırlı. Seçim penceresi açıkken bölüm süresi durur.
- Avrupa / KVKK izin formu (Google UMP) ve Ayarlar > Gizlilik > "Gizlilik seçenekleri".
- iOS takip izni (ATT) penceresi.
- **KVKK (Türkiye):** Google'ın izin formu yalnızca Avrupa'da çıkar. Türkiye'deki oyunculara Android'de bir kez "Kişiselleştirilmiş reklam" izni sorulur ("İzin ver" / "İzin verme" eşit seçenekler). Ayarlar > Gizlilik'teki düğmeyle değiştirilebilir. iOS'ta izin, takip (ATT) penceresidir. İzin yoksa reklamlar kişiselleştirilmeden istenir. Uygulama içi gizlilik metninde KVKK bölümü var; tam metin: `https://innovaciontec.com/mobil-oyunlar/kvkk/`.
- Mağaza ekranı:
  - Ayarlar > Mağaza'dan ya da ana ekrandaki jeton göstergesine dokunarak açılır.
  - İçinde Premium, Reklamsız, ipucu ve jeton paketleri, ücretsiz jeton ve "Satın alımları geri yükle" var.
- Uygulama içi gizlilik politikası (Ayarlar > Gizlilik politikası). Barındırmak için `docs/privacy-policy.html` dosyası hazır.
- **Ekonomi düzeltmesi:**
  - Eskiden 250 jetonla açılan premium temalar sınırsız ipucu da veriyordu. Bu, ücretli ipucu paketlerini tamamen değersiz kılıyordu.
  - Sınırsız ipucu artık yalnızca Premium'da. Temalar 250 jetonla açılmaya devam ediyor.
  - Temaları önceden açmış oyunculara bir kerelik +15 ipucu hediye ediliyor.
- **Codemagic iOS:** Satın alma eklentisi artık iOS derlemesinden sökülmüyor. Eksik kalırsa derleme açık bir mesajla durur. Isar ve Play Games yine sökülüyor.

Senin yapman gerekenler aşağıda. Kimlikleri bana gönderdiğinde koda ben eklerim.

## 1. AdMob (admob.google.com)

1. **Uygulamalar > Uygulama ekle**:
   - **Wrap Maze – Android**: paket `com.wrapmaze.game`.
   - **Wrap Maze – iOS**: App Store'daki uygulamayı seç.
2. Her iki uygulamada iki reklam birimi oluştur: **Ödüllü** (Rewarded) ve **Geçiş** (Interstitial).
3. **Bana gönder:** 2 uygulama kimliği (`ca-app-pub-…~…`) ve 4 reklam birimi kimliği (`ca-app-pub-…/…`). Bunlar girilene kadar mağaza sürümü hiç reklam göstermez.
4. **Gizlilik ve mesajlaşma > GDPR** mesajını oluşturup yayınla.
5. **app-ads.txt** dosyasını geliştirici web sitenin köküne koy.
6. **Ödemeler**: banka ve vergi bilgilerini gir.

## 2. Uygulama içi ürünler (iki mağazada aynı kimliklerle)

| Ürün kimliği | Tür | İçerik | Önerilen fiyat |
|---|---|---|---|
| `wrap_maze_premium_bundle` | Tüketilmeyen (Non-consumable) | Geçiş reklamları kapanır, sınırsız ipucu, tüm premium temalar | 4,99 $ |
| `wrap_maze_remove_ads` | Tüketilmeyen | Geçiş reklamları kalıcı kapanır | 2,99 $ |
| `wrap_maze_hints_5` | Tüketilebilir (Consumable) | 5 ipucu | 0,99 $ |
| `wrap_maze_hints_20` | Tüketilebilir | 20 ipucu | 2,99 $ |
| `wrap_maze_coins_600` | Tüketilebilir | 600 jeton | 0,99 $ |
| `wrap_maze_coins_3000` | Tüketilebilir | 3.000 jeton | 3,99 $ |

- **Google Play Console**: ödeme profilini tamamla. Bu sürümü (1.4.0, kod 68) önce **Dahili test**e yükle. Sonra **Para kazanma > Ürünler > Uygulama içi ürünler** altında 6 ürünü oluşturup etkinleştir.
- **App Store Connect**: **Paid Apps** sözleşmesini, banka ve vergi formlarını tamamla, **Small Business Program**'a başvur. Sonra 6 ürünü oluştur (ad, açıklama, fiyat, inceleme ekran görüntüsü) ve yeni sürümle birlikte incelemeye gönder.

## 3. Mağaza beyanları

**Google Play Console > Uygulama içeriği**:
- **Reklamlar**: Evet.
- **Reklam kimliği**: Evet (Reklam veya pazarlama).
- **Hedef kitle**: 13+.
- **İçerik derecelendirmesi**: anketi güncelle.
- **Veri güvenliği** (Google AdMob için):
  - Yaklaşık konum.
  - Uygulama etkileşimleri.
  - Kilitlenme günlükleri ve tanılama.
  - Cihaz veya diğer kimlikler.
  - Hepsi "toplanır ve paylaşılır". Amaçlar: reklam, analiz, dolandırıcılık önleme.
  - Son hali için Google'ın AdMob veri güvenliği yardım sayfasıyla karşılaştır.

**App Store Connect > Uygulama Gizliliği**:
- **Takip: Evet.**
- Aygıt Kimliği, Reklam Verileri ve Yaklaşık Konum: üçüncü taraf reklamcılık.
- Çökme ve Performans Verileri: uygulama işlevselliği.

**Web sitesi (innovaciontec.com)**:
- Sayfalar "Innovaciontec Mobil Oyunlar" WordPress eklentisiyle gelir (Araçlar > Mobil Oyunlar).
- Gizlilik politikası URL'si: `https://innovaciontec.com/mobil-oyunlar/wrap-maze-gizlilik-politikasi/`
- Hesap silme URL'si (Play > Veri güvenliği): `https://innovaciontec.com/mobil-oyunlar/wrap-maze-hesap-silme/`
- KVKK aydınlatma metni: `https://innovaciontec.com/mobil-oyunlar/kvkk/`
- Web sitesi / pazarlama URL'si: `https://innovaciontec.com` (AdMob app-ads.txt'yi buradan okur: `https://innovaciontec.com/app-ads.txt`).
- `docs/privacy-policy.html` yalnızca yedek kopyadır.

## 4. iOS için SKAdNetwork

`ios/Runner/Info.plist` dosyasında Google'ın kendi kimliği (`cstr6suwn9.skadnetwork`) var. Üçüncü taraf listesi developers.google.com/admob/ios/3p-skadnetworks sayfasında; bu ortamdan erişilemedi. Listeyi gönderirsen eklerim.

## 5. Test

- Önizleme APK'sı `--dart-define=ADS_TEST=true` ile derlenir ve Google'ın **test reklamlarını** gösterir.
- Mağaza ürünleri yalnızca Play'den (dahili test kanalı) yüklenen sürümde görünür.
- Gerçek reklamlara kendi telefonundan tıklama. Cihazını AdMob > Ayarlar > Test cihazları'na ekle.
