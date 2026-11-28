# Radar (LiveMap) — «Do'stim qayerda»

Foydalanuvchilar rozilik asosida bir-birining joylashuvini real vaqtda ko'radigan ilova.

- `backend/`: Django 5 + DRF + Channels (WebSocket) + PostGIS + Redis + Celery
- `mobile/`: Flutter (Android, keyinchalik iOS)
- `.github/workflows/`: barcha build va testlar GitHub Actions'da ishlaydi. Kompyuterda Flutter o'rnatish shart emas.

## APK'ni yuklab olish

Har bir `main` push'dan keyin GitHub Actions APK yasaydi va uni
**Releases → `android-latest`** sahifasiga joylaydi:
<https://github.com/akobirmarupov/radar/releases/tag/android-latest>

Telefoningizda shu havolani ochib, `radar.apk` faylini yuklab oling va o'rnating.
Telefon "noma'lum manbalardan o'rnatish"ga ruxsat so'rasa, ruxsat bering.

## GitHub sozlamalari (Settings → Secrets and variables → Actions)

| Nomi | Turi | Vazifasi |
|---|---|---|
| `API_URL` | Variable | Backend manzili, masalan `https://api.domen.uz`. Berilmasa `http://10.0.2.2:8000` (emulyator) ishlatiladi. Manzilni ilova ichidan ham o'zgartirish mumkin: login ekrani yoki Sozlamalar → «Server manzili». |
| `MAPS_API_KEY` | Secret | Google Maps Android API kaliti. Berilmasa ilova OpenStreetMap xaritasini ishlatadi. |

## Backend

```bash
cd backend
cp .env.example .env          # qiymatlarni to'ldiring
docker compose up -d --build  # db (PostGIS), redis, web (daphne), celery worker/beat
docker compose exec web python manage.py createsuperuser
```

- API hujjatlari (Swagger): `/api/docs/`
- Admin panel: `/admin/`
- WebSocket: `wss://<domen>/ws/location/?token=<JWT>`

SMS yuborish `SMS_BACKEND` orqali sozlanadi. `console` qiymatida kod server logiga yoziladi,
`eskiz` qiymatida Eskiz.uz orqali yuboriladi. Demo/sinov uchun `OTP_TEST_CODE=111111` qo'yish mumkin.
**Production'da `OTP_TEST_CODE` bo'sh bo'lishi shart.**

## Mobil ilova

`mobile/` papkasida faqat `lib/`, `test/`, `pubspec.yaml` va `tool/` saqlanadi. `android/` va `ios/`
papkalarini CI har safar `flutter create` bilan yaratadi, keyin ularga
`tool/patch_android.py` va `tool/patch_ios.py` ruxsatlar, fon servisi, deep link va
Google Maps kalitini qo'shadi.

Tarjimalar `tool/gen_l10n.py` faylida turadi. O'zgartirgandan keyin `python3 tool/gen_l10n.py` ni ishga tushiring.

## CI loglari

Har bir workflow o'z logini `ci-logs/backend` va `ci-logs/mobile` branch'lariga yozadi:

```bash
git fetch origin 'refs/heads/ci-logs/*:refs/remotes/origin/ci-logs/*'
git show origin/ci-logs/mobile:mobile.log | less
```

## Holat (TZ 12-bo'lim bo'yicha)

MVP'da qilinganlar:
- OTP + JWT (refresh rotatsiyasi), profil, qurilmalar
- Do'st taklifi (telefon, kod, deep link), qabul/rad/bloklash
- Joylashuvni fonda yuborish (Android foreground service, adaptiv chastota, offline bufer)
- WebSocket orqali jonli xarita, presence, batareya
- Ulashishni to'xtatish, taxminiy joy rejimi

V1'dan oldindan qilinganlar: marshrut tarixi, geofence, SOS, circle'lar, ilova ichidagi bildirishnomalar, admin panel.

Hali qilinmaganlar:
- FCM push (Firebase loyihasi va `google-services.json` kerak)
- Yandex MapKit
- PIN/biometrik qulf
- Play Market'ga chiqarish uchun imzo (keystore)
- iOS build
