---
name: mobile-visual-qa
description: Autonomous human-like visual QA and UI/UX walkthrough of the CitySwim mobile app on Android Emulator (Pixel 10 Pro) using Android CLI, ADB, and Dart/Flutter MCP Server. Activate whenever the user asks to visually inspect, click through, test screens like a human, audit UI/UX on emulator, or polish mobile visuals.
---

# CitySwim Mobile Visual QA & Autonomous Walkthrough Skill

Use this skill whenever the user asks you to **"see"**, **click through**, **audit**, or **visually improve** the CitySwim mobile application on an Android Emulator (e.g. `Pixel 10 Pro` / `emulator-5554`).

> [!IMPORTANT]
> Always obey `.agents/AGENTS.md`:
> - Never start an emulator or `flutter run` without an explicit user command.
> - Never run `git commit` / `git push` or bump `pubspec.yaml` version without an explicit user command.
> - Zero `TextOverflow.ellipsis` in `lib/`, all `lib/*.dart <= 2000` lines, 100% 4-locale key parity (`uk`, `en`, `de`, `ru`), zero Cyrillic in `en.json` and `de.json`.

---

## 1. Environment & Tooling on Windows

- **ADB**: `C:\Users\sanya\AppData\Local\Android\Sdk\platform-tools\adb.exe`
- **Emulator**: `C:\Users\sanya\AppData\Local\Android\Sdk\emulator\emulator.exe`
- **Android CLI**: `C:\Users\sanya\AppData\AndroidCLI\android-cli.exe` (and `android.exe`)
- **Dart MCP / Driver Entrypoint**: `test_driver/main_driver.dart` (`enableFlutterDriverExtension()`)

In fresh PowerShell subshells, ensure SDK paths and `NO_PROXY` for localhost WebSockets (`flutter test` / `flutter run`) are set:
```powershell
$env:ANDROID_HOME = "$env:LOCALAPPDATA\Android\Sdk"
$env:Path = "$env:USERPROFILE\AppData\AndroidCLI;$env:LOCALAPPDATA\Android\Sdk\platform-tools;$env:LOCALAPPDATA\Android\Sdk\emulator;$env:Path"
$env:NO_PROXY = "localhost,127.0.0.1"
$env:no_proxy = "localhost,127.0.0.1"
```

---

## 2. Launching & Attaching to the App (When User Requests It)

1. **Check running devices**:
   ```powershell
   adb devices
   ```
   If no emulator is online and the user asked you to open one:
   - List AVDs: `emulator -list-avds` (e.g. `Pixel_10_Pro`)
   - Launch as daemon (`IsDaemon: true`) or via `android-cli emulator start <avd>` and wait for boot:
     ```powershell
     adb -s emulator-5554 wait-for-device
     while ((adb -s emulator-5554 shell getprop sys.boot_completed).Trim() -ne '1') { Start-Sleep -Seconds 2 }
     ```
2. **Build, install, and launch CitySwim cleanly** (recommended rock-solid mode that never drops connection):
   ```powershell
   flutter build apk --debug --no-pub
   adb -s emulator-5554 install -r build\app\outputs\flutter-apk\app-debug.apk
   adb -s emulator-5554 shell am start -n city.swim.school/.MainActivity
   ```
   *(Or for rapid Hot Reload sessions, run `flutter run --no-pub -d emulator-5554` as `IsDaemon: true`, and send `r` / `R` via `manage_task` `send_input`).*

---

## 3. "Eyes + Hands" Inspection Loop (Every Screen)

For every screen, bottom sheet, and dialog you visit:

### Step A — Capture Pixels ("Eyes")
Capture a lossless PNG screenshot into `<artifactDir>/scratch/screen_<step>.png`:
- **Option 1 (Annotated boxes `#1`, `#2`... via Android CLI)**:
  ```powershell
  android-cli screen capture --device emulator-5554 --annotate --output "<artifactDir>/scratch/screen_01_annotated.png"
  ```
- **Option 2 (Clean pixel-perfect screenshot via ADB)**:
  ```powershell
  adb -s emulator-5554 exec-out screencap -p > "<artifactDir>/scratch/screen_01.png"
  ```
  *(Note: in Windows PowerShell 5.1, avoid `>` binary redirection corruption by using `adb -s emulator-5554 shell screencap -p /sdcard/screen.png; adb -s emulator-5554 pull /sdcard/screen.png "<path>"`!)*

**ALWAYS call `read_file` on the saved `.png` immediately** so you visually inspect the actual rendered UI with multimodal vision!

### Step B — Inspect UI Hierarchy & Logs ("X-Ray")
- Dump interactive element bounds & text:
  ```powershell
  android-cli layout --device emulator-5554 --pretty
  ```
  *(Fallback if Flutter semantics tree isn't active yet: tap or run `uiautomator dump /sdcard/ui.xml; adb pull /sdcard/ui.xml` or use `dart-mcp-server` `get_widget_tree`).*
- Check live Flutter logs / `RenderFlex overflowed` / `PERMISSION_DENIED`:
  - Check `manage_task` `status` on the running `flutter run` daemon task, or `adb -s emulator-5554 logcat -d -t 80 flutter:V *:S`.

### Step C — Act Like a Real Human ("Hands")
- **Tap**: `adb -s emulator-5554 shell input tap <x> <y>`
- **Slow Smooth Scroll**: `adb -s emulator-5554 shell input swipe 540 1700 540 650 450`
- **Enter Text (ASCII)**: ensure input field is focused first, then `adb -s emulator-5554 shell input text "text%shere"` (`%s` = space)
- **Dismiss Keyboard / Back**: `adb -s emulator-5554 shell input keyevent 4` (`KEYCODE_BACK`)
- **Test Narrow Viewport (`360dp`) if checking compact phones**:
  - `adb -s emulator-5554 shell wm size 1080x2340` / `adb -s emulator-5554 shell wm density 480` (remember to reset with `wm size reset; wm density reset` afterward!).

### Step D — Visual & UX Critique Checklist
On every screenshot, check with a strict designer's eye:
1. **No text clipping / awkward wrapping**: buttons, badges, prices (`₴` / `€`), dates, names.
2. **Visual hierarchy & breathing room**: consistent padding, card borders, glassmorphism contrast in both **Dark** and **Light** themes.
3. **Bottom sheets & keyboard**: action buttons (`Зберегти`, `Оплатити`, `Записатись`) remain accessible and never collide with the system gesture bar (`SafeArea`).
4. **Language purity**: zero untranslated keys (`foo.bar`), zero Cyrillic leaks when `DE` or `EN` is selected.
5. **Interactive states**: empty states look intentional and premium, loading indicators don't spin infinitely.

### Step E — Fix → Hot Reload → Verify "Before / After"
When you spot an issue:
1. Edit the Dart/JSON file cleanly.
2. Send `"r\n"` (Hot Reload) or `"R\n"` (Hot Restart if translations/state initializers changed) to the `flutter run` daemon via `manage_task` `send_input`.
3. Wait 1–2 seconds, capture a new screenshot, and call `read_file` on the PNG to confirm the fix looks top-tier!

---

## 4. Complete CitySwim Screen Walkthrough Matrix

Walk through these portals systematically when doing a full app review:

1. **Auth & Onboarding (`/`)**:
   - Main Role Selection Screen: logo framing, Google/Apple/Login buttons, `PremiumLanguageSwitcher` (`UA` / `DE` / `EN` / `RU`), bottom `Вхід для персоналу` pill + harmonious Privacy Policy & Terms footer.
   - Open **Privacy Policy / Terms Sheet**: verify `ТОВ «СІТІСВІМ»` card + regional `СК «Драгоманова»` / `HappyLand Klosterneuburg` card + tab switch.
   - Open **Client Login / Registration Modal** (Login tab + Registration tab + Country phone selector).
   - Open **Staff Login Modal**.

2. **Parent / Client Portal (`/parent`)**:
   - **Home Tab**: active subscription cards, remaining passes counter, QR code pass modal, package catalog (`Придбати абонемент`) -> **Payment Modal** (`Онлайн LiqPay` | `Реквізити IBAN` for Kyiv `₴`; `SEPA / GiroCode` for Vienna `€`).
   - **Schedule / Booking Tab**: date strip, filter chips, class cards, booking confirmation & cancellation rules.
   - **Family / Children Tab**: child profile cards, add/edit child dialog, family code & partner linking.
   - **Support Chat Tab**: message bubbles, input bar, attachment preview.
   - **Profile Tab**: Dark/Light theme switch, language switch, notifications bell, legal links, logout.

3. **Coach Portal (`/coach`)**:
   - **Schedule Tab**: daily/weekly classes, tap class -> **Attendees Sheet** (mark attendance, walk-in).
   - **Journal Tab**: attendance history & notes.
   - **QR Scanner**: camera / manual check-in UI.
   - **Salary / Analytics & Profile**.

4. **Admin Portal (`/admin`)**:
   - **Dashboard**: KPI cards, Quick Actions (`Додати клієнта`, `Створити заняття`, `QR рецепції`, `Журнал дій`), Branch Requisites sheet (`LiqPay` ↔ `IBAN` / `SEPA`).
   - **Schedule Tab**: create/edit class sheet (audience, pool, lane, coach, recurring series).
   - **Clients CRM Tab**: search, filters, `EditClientSheet` (assign subscription, +/- lessons, personal discounts, book into class).
   - **Coaches & Support Chat Inbox**.

5. **Owner / SuperAdmin Portal (`/owner`, `/superadmin`)**:
   - Branch switcher (`Усі філії` / `Київ` / `Відень`).
   - Financial analytics, staff & salary management (`OwnerEditSalarySheet`), White-Label & Organization settings.
