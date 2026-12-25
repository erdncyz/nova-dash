# Nova Dash (iOS)

Yerel iPhone oyunu: SwiftUI menüler, SceneKit ile 3B yarış, Firebase ile çevrimiçi yarış, bulut kaydı ve sıralama.

## Çalıştırma

`NovaDash.xcodeproj`, `project.yml` dosyasından üretilir. Dosya ekleyince ya da depoyu yeni kopyalayınca:

    xcodegen generate
    open NovaDash.xcodeproj

## Yapı

- `Packages/NovaKit`: oyun kuralları (`NovaCore`), simge ve logo çizimleri (`NovaArt`), 3B hayvanlar ve dünyalar (`Nova3D`). Test: `cd Packages/NovaKit && swift test`
- `App/Sources`: uygulama (`Race`, `Online`, `UI`, `Audio`, `Model`)
- `database.rules.json`: Realtime Database kuralları. Yayınlama: `firebase deploy --only database`

## 3B modeller

Hayvanlar `Nova3D/Animals.swift` (biçim) ve `Coats.swift` (desen) içinde kodla tanımlıdır; uygulama bunların önceden üretilmiş hâlini kullanır.
Bu dosyaları ya da dünyaları değiştirince modelleri, portreleri, bölüm görsellerini ve simgeyi yeniden üret:

    cd Packages/NovaKit && swift build -c release --product artgen
    .build/release/artgen app ../../App/Resources
    .build/release/artgen icon ../../App/Resources/Models ../../App/Resources/Assets.xcassets/AppIcon.appiconset/icon.png

## Hata ayıklama

Debug derlemesi başlatma parametreleri: `-screen race -level 4 -autopilot 1 -fps 1`
(`screen`: race, tutorial, lobby, create, join, levels, chars, shop, settings)
`-costumes 1` tüm kostümleri giydirir, `-item comet` (bomb, timefreeze, ice, shield) o gücü sürekli kullandırır.
`-hero 5` seçilen karakterle yarıştırır. `-dry 1` ilerlemeyi kaydetmez ve Firebase'e hiç bağlanmaz. `-netlog 1` yarışçıların ekrandaki yerini her karede yazdırır.
