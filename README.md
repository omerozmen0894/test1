# 🌀 Wrap Maze

Tek parmakla oynanan bulmaca oyunu: ışık küresinden çizgini çek, **tüm açık karelerden bir kez geç** ve
hedef ışığına **en son** ulaş. Android ve iOS için Flutter ile yazıldı.

---

## ✨ Özellikler

| Bölüm | Neler var |
|-------|-----------|
| Kampanya | 100 bölüm, 10 bölge (her biri kendi adı ve ışık rengiyle); her bölgenin sonunda bir boss bölümü. Tahtalar 4×4'ten 10×10'a büyür. |
| Oynanış | Sürükle, kaydır ya da isteğe bağlı yön tuşları; geri al, baştan başla, ipucu (jetonla). Elmaslar, anahtar, bomba, tuzak, gözcü ve portallar. Çizgi uzadıkça yükselen notalar, kopan kareler için kırmızı uyarı. |
| Ödüller | 3 yıldız, kombo, jeton; günlük görevler ve haftalık yıldız avı. |
| Günlük bulmaca | Her gün herkes için aynı bulmaca, +40 jeton bonus. |
| Seri | Son 4 haftanın takvimi, 6 rozet (3/7/14/30 gün, hafta ve ay rekoru). |
| Sonsuz mod | Bitmeyen, giderek zorlaşan bölümler. |
| Düello | 2–4 oyuncu, 6 haneli oda kodu, canlı ilerleme çubukları (Firebase Realtime Database). |
| Editör | 4×4–8×8 tahta, sürükleyerek duvar çizme, anlık "çözülebilir mi?" kontrolü, test oyunu, kaydet/düzenle/sil, Firebase'de yayınla. |
| Sıralama | Genel, günlük, haftalık, aylık ve sonsuz (Firestore) + internetsiz yerel sıralama. |
| Mağaza | 6 tahta teması: "Bölge Işığı" ve "Okyanus" ücretsiz, diğer 4'ü 250 jetonla açılır. |
| Hesap | E-posta, misafir ya da tamamen çevrimdışı oyun; Türkçe/İngilizce. |

Reklam, uygulama içi satın alma ve Play Games başarımları bu sürümde **yok**
(`ad_service.dart`, `iap_service.dart`, `play_games_service.dart` boş yer tutuculardır).

---

## 📁 Proje yapısı

```
lib/
├── main.dart                     # Firebase + Isar açılışı, giriş akışı
├── core/
│   ├── maze_generator.dart       # Bölüm üretici + MazeSolver (rota arama, analiz)
│   ├── models/                   # Cell, MazeConfig, tema, seri, düello modelleri
│   ├── database/                 # Isar modelleri (+ üretilmiş .g.dart)
│   ├── providers/                # Isar, ayarlar, Firebase durumu
│   ├── services/                 # ilerleme, cüzdan, görevler, seri, sıralama, düello, editör kayıtları…
│   ├── localization/             # TR/EN metinler
│   └── ui/                       # Tasarım sistemi: renkler, bölgeler, yazı stilleri, cam paneller, düğmeler
└── features/
    ├── home/                     # Ana ekran ve bölge haritası
    ├── game/                     # Oyun ekranı, oturum mantığı, tahta, nasıl oynanır
    ├── editor/                   # Labirent editörü
    ├── multiplayer/              # Düello lobisi, bekleme odası, yarış
    ├── leaderboard/              # Çevrimiçi ve yerel sıralama
    ├── streak/ profile/ settings/ auth/ daily/
test/                             # Oyun mantığı, editör ve widget testleri
```

---

## 🚀 Kurulum

Gereken: **Flutter stable 3.50 veya üstü** (Android tarafı AGP 9 / Gradle 9.5 / Kotlin 2.4 / Java 17 kullanır;
güncel Flutter daha eski Gradle sürümlerini reddediyor).

```bash
flutter pub get
flutter test
flutter run
```

### Firebase

`lib/firebase_options.dart` ve `android/app/google-services.json` depoda. Projeyi değiştirmek için:

```bash
dart pub global activate flutterfire_cli
flutterfire configure
```

Authentication (E-posta + Anonim), Firestore ve Realtime Database açık olmalı.
Firebase yoksa ya da açılamazsa uygulama çevrimdışı modda çalışmaya devam eder.

**Firestore kuralları (öneri):**
```
rules_version = '2';
service cloud.firestore {
  match /databases/{database}/documents {
    match /leaderboard/{uid} {
      allow read;
      allow write: if request.auth != null && request.auth.uid == uid;
    }
    match /endless_leaderboard/{uid} {
      allow read;
      allow write: if request.auth != null && request.auth.uid == uid;
    }
    match /leaderboard_periods/{period}/level/{uid} {
      allow read;
      allow write: if request.auth != null && request.auth.uid == uid;
    }
    match /level_scores/{docId} {
      allow read;
      allow create: if request.auth != null && request.resource.data.uid == request.auth.uid;
    }
    match /custom_levels/{docId} {
      allow read;
      allow create: if request.auth != null && request.resource.data.uid == request.auth.uid;
      allow update, delete: if request.auth != null && request.auth.uid == resource.data.uid;
    }
  }
}
```

**Realtime Database kuralları:**
```json
{
  "rules": {
    "rooms": {
      "$roomCode": {
        ".read": "auth != null",
        ".write": "auth != null"
      }
    }
  }
}
```

### Isar kod üretimi

`isar_community_generator 3.2.1`, güncel Dart SDK'da artık olmayan `_macros` paketine bağlı;
bu yüzden `dev_dependencies` içinde değil ve üretilmiş `lib/core/database/progress_model.g.dart` depoda tutuluyor.
Isar modelini değiştirirsen `isar_community`, `isar_community_flutter_libs` ve
`isar_community_generator` paketlerini birlikte 3.4.x'e yükselt, `build_runner`'ı ekle ve:

```bash
dart run build_runner build --delete-conflicting-outputs
```

iOS'ta Isar kullanılmaz; ilerleme SharedPreferences'ta tutulur.

---

## 📦 Yayın

Sürüm ve build numarası **yalnızca `pubspec.yaml`** içindeki `version: x.y.z+N` satırından gelir.
Her mağaza yüklemesinden önce `N`'yi artır.

### Android

`android/key.properties` (depoya eklenmez) imzalama bilgilerini içermeli:

```
storePassword=...
keyPassword=...
keyAlias=...
storeFile=/tam/yol/upload-keystore.jks
```

```bash
flutter build appbundle --release
```

### iOS (Codemagic)

`codemagic.yaml` içindeki `ios-appstore` iş akışı IPA'yı imzalayıp App Store Connect'e yükler.
Isar ve Play Games'in yerel kütüphaneleri iOS derlemesinden çıkarılır, Firebase ve gRPC için gerekli yamalar uygulanır.

---

## 🧪 Testler

```bash
flutter analyze
flutter test
```

`test/game_logic_test.dart` bölüm üretimi ve oyun kurallarını, `test/editor_test.dart` editör doğrulamasını,
çizim davranışını ve kayıtları test eder.

---

## 🎨 Görsel dil

Koyu "uzay" arka planı, cam paneller ve her bölgenin kendi ışık rengi (`lib/core/ui/game_theme.dart` içindeki
`GameRegion.all`). Tahta `maze_painter.dart` ile çizilir: çizgi parlayan bir enerji ışını, karolar geçildikçe
içeriden aydınlanır. Ses efektleri `assets/audio/` altında; çizginin notaları `note_00`–`note_11` dosyalarıdır.

Yazı tipi: Sora (SIL Open Font License 1.1, `assets/fonts/OFL-Sora.txt`).
