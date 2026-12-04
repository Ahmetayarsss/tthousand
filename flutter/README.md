# Thousand (Flutter)

Uygulamanın Flutter sürümü: Android ve Windows. `mobile/` (Expo) sürümünün birebir karşılığı; kayıtlar aynı `ox3000_*`
anahtarlarıyla tutulur, eski kullanıcının ilerlemesi ilk açılışta okunur.

## Hazırlık

Kelime verisi ve sesler depoda değil, üretilir (repo kökünden):

```
python scripts/build_all.py
```

## Komutlar (`flutter/` içinde)

```
flutter analyze
TZ=Europe/Istanbul flutter test
flutter build apk --release --target-platform android-arm64 --build-number=<1000 + sayaç>
flutter build windows --release
```

- Windows derlemesi için `nuget.exe` gerekir (`flutter_tts` eklentisi).
- İmzalı APK için `IMZA_DOSYASI` ve `IMZA_PAROLA` ortam değişkenleri (yoksa hata ayıklama anahtarı kullanılır).
- Sürüm kodu (`--build-number`) hiç küçülmemeli.
