# Чекліст підготовки Production-релізу CitySwim (`city.swim.school`)

Цей документ містить обов'язкові кроки конфігурації ключів та доменів перед публікацією у **Google Play**, **Apple App Store / TestFlight** та деплоєм серверної інфраструктури Firebase.

---

## 1. Android Release Google Sign-In (`SHA-1` та `SHA-256`)

За замовчуванням у `android/app/google-services.json` зареєстровано debug-сертифікат. Щоб вхід через Google на Android працював у підписаному `.aab` / Google Play без помилки `ApiException: 10 (DEVELOPER_ERROR)`:

1. **Отримайте відбитки Upload-ключа (`cityswim_keystore`):**
   ```powershell
   keytool -list -v -keystore path\to\cityswim_keystore.jks -alias <ваш_alias>
   ```
   Скопіюйте значення **SHA1** та **SHA256**.
2. **Отримайте відбитки Google Play App Signing (обов'язково для Play Store!):**
   - Відкрийте **Google Play Console** → ваш додаток (`city.swim.school`) → **Test and release → Setup → App signing**.
   - У блоці **App signing key certificate** скопіюйте **SHA-1 certificate fingerprint** та **SHA-256 certificate fingerprint**.
3. **Додайте обидва набори відбитків у Firebase Console:**
   - Відкрийте **Firebase Console (`city-swim`) → Project settings → General → Your apps → Android (`city.swim.school`)**.
   - Натисніть **Add fingerprint** і додайте SHA-1 та SHA-256 як для Upload-ключа, так і для Play App Signing ключа (загалом 4 відбитки + існуючий debug).
4. **Оновіть конфігурацію в репозиторії:**
   - Завантажте оновлений `google-services.json` із Firebase Console і замініть ним `android/app/google-services.json`.

---

## 2. Верифікація домену `cityswim.app` для App Links (Android) та Universal Links (iOS)

Додаток налаштований на автоматичне відкриття QR-запрошень філій (`https://cityswim.app/register/<branch>`) та повернення після оплати (`https://cityswim.app/payment/return`, а також `cityswim://...`).

1. **Android Digital Asset Links (`web/.well-known/assetlinks.json`):**
   - Замініть `REPLACE_WITH_PLAY_APP_SIGNING_SHA256_FROM_RELEASE_CHECKLIST` у файлі `web/.well-known/assetlinks.json` на ваш реальний **SHA-256** із Play App Signing (у форматі `AA:BB:CC:...`).
2. **Apple Universal Links (`web/.well-known/apple-app-site-association`):**
   - Замініть `REPLACE_WITH_APPLE_TEAM_ID` у файлі `web/.well-known/apple-app-site-association` на ваш 10-символьний **Apple Developer Team ID** (наприклад, `AB12CD34EF.city.swim.school`).
   - В Apple Developer Portal у профілі ідентифікатора `city.swim.school` переконайтесь, що увімкнено capability **Associated Domains**.

---

## 3. Web Push Notifications (VAPID Key)

Фонові сповіщення у браузері обслуговуються через `web/firebase-messaging-sw.js`.
- У **Firebase Console → Project settings → Cloud Messaging → Web configuration** згенеруйте або скопіюйте **Web Push certificate (Key pair / VAPID key)**.
- Передайте його під час Web-збірки через `--dart-define=FIREBASE_VAPID_KEY=<ваш_ключ>` (у `codemagic.yaml` підтримується змінна `STAGING_FIREBASE_VAPID_KEY`).

---

## 4. Повна ізоляція `staging` від бойової бази `city-swim`

Коли ви створите окремий тестовий проєкт у Firebase (наприклад, `city-swim-staging`):
1. Додайте у змінні середовища Codemagic (`flutter-build-workflow`):
   - `STAGING_FIREBASE_PROJECT_ID`
   - `STAGING_FIREBASE_API_KEY`
   - `STAGING_FIREBASE_APP_ID`
   - `STAGING_FIREBASE_MESSAGING_SENDER_ID`
   - `STAGING_FIREBASE_STORAGE_BUCKET`
   - `STAGING_FIREBASE_AUTH_DOMAIN`
2. Встановіть `STRICT_ENV_ISOLATION: "true"`, щоб на рівні коду гарантовано заблокувати будь-яке випадкове підключення не-продакшн білдів до бойової бази `city-swim`.

---

## 5. Деплой Backend-правил, індексів та Cloud Functions

Перед релізом клієнтських додатків виконайте деплой серверної частини:

```powershell
firebase deploy --only functions,firestore:rules,firestore:indexes,storage
```

