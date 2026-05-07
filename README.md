# SmartBin

This repository contains the Flutter dashboard app and Raspberry Pi robot code for SmartBin — a robot that detects when a bin is full and travels to a pickup point, notifying mobile devices via Firebase Cloud Messaging (FCM).

## Contents
- `lib/` — Flutter app. Main entry: `lib/main.dart` (initializes Firebase + FCM and subscribes to topic `smartbin_pickup`).
- `raspi/` — Raspberry Pi scripts:
  - `send_fcm.py` — small helper to send FCM to a token or topic using a service account JSON.
  - `final_output5.py` — robot control script (sensors, motors, Firestore updates, sends topic notifications when pickup reached).

## Flutter (mobile) setup
1. Ensure you have Flutter SDK installed and Android/iOS toolchains configured.
2. From project root run:
   ```bash
   flutter pub get
   flutter run  # or run from Android Studio
   ```
3. Permissions and platform notes
   - Android 13+ requires runtime `POST_NOTIFICATIONS`; the app requests this on first run.
   - Ensure `android/app/google-services.json` belongs to the same Firebase project as your Pi's service account.
   - For FCM testing, use a physical Android device or an AVD with Google Play support. iOS push requires a real device and proper APNs setup.

## Raspberry Pi setup (RasPi 5)
1. Copy the repository (or just `raspi/`) to the Pi.
2. Install Python dependencies:
   ```bash
   sudo apt update
   sudo apt install -y python3-pip
   pip3 install firebase-admin RPi.GPIO hx711
   ```
3. Place a Firebase service account JSON (download from Firebase Console → Project Settings → Service accounts) next to the scripts.
   - The robot script expects `smartbin-key.json` by default. The sender script defaults to `serviceAccountKey.json` — rename or edit the top of the script to match.

## Pi wiring (summary)
- Line sensors: `LEFT_SENSOR` (BCM 4), `RIGHT_SENSOR` (BCM 23)
- Motor driver pins: `ENA`/`IN1`/`IN2`, `ENB`/`IN3`/`IN4` as in `raspi/final_output5.py`.
- HX711 (weight): `HX_DOUT=20`, `HX_SCK=21` (BCM)
- Ultrasonic sensors:
  - TOP sensor (bin level): `TOP_TRIG=5`, `TOP_ECHO=6` (BCM)
  - FRONT sensor (obstacle): `FRONT_TRIG=17`, `FRONT_ECHO=18` (BCM)
  - Physical pin mapping: FRONT TRIG=physical 11, FRONT ECHO=physical 12, VCC=physical 2, GND=physical 6.

Adjust pins if your wiring differs.

## Running the robot script
```bash
# on the Pi
python3 raspi/final_output5.py
```
- Script behavior:
  - Publishes live status to Firestore `smartbin/status` (fields: `status`, `weight`, `distance`).
  - When top sensor triggers (weight or top ultrasonic), robot follows line to pickup, stops, sends FCM topic `smartbin_pickup` and waits for `smartbin/command.action` to be set to `TRASH_COLLECTED` from the mobile app to return.
  - Front ultrasonic prevents movement while an obstacle is present (blocks until cleared). Tune `OBSTACLE_THRESHOLD` in the script.

## Sending test notifications from the Pi
- Use the helper script (adjust service account filename if needed):
  ```bash
  python3 raspi/send_fcm.py topic:smartbin_pickup "Pickup ready" "Bin is ready for pickup"
  ```

## Debugging & common issues
- If mobile app doesn't receive notifications:
  - Verify the app prints an `FCM token:` and `Subscribed to topic: smartbin_pickup` in the `flutter run` log.
  - Ensure Pi's service account/project matches the app's Firebase project.
  - On Android, ensure notification permission is allowed.
- If `adb` is not found when installing the app, install Android Platform Tools and add `platform-tools` to your PATH.
- Firestore costs: the Pi writes status frequently — consider batching or using Cloud Functions to reduce writes.

## Next / optional enhancements
- Upload device FCM tokens to Firestore so the Pi can target a specific device.
- Implement obstacle avoidance (non-blocking) instead of waiting until the path clears.
- Add debounce for ultrasonic readings (require several consecutive clear readings before resuming).

If you want, I can add a short section with exact `adb` PATH steps for Windows, or implement one of the optional enhancements — which would you like next?
# smartbin_app

A new Flutter project.

## Getting Started

This project is a starting point for a Flutter application.

A few resources to get you started if this is your first Flutter project:

- [Learn Flutter](https://docs.flutter.dev/get-started/learn-flutter)
- [Write your first Flutter app](https://docs.flutter.dev/get-started/codelab)
- [Flutter learning resources](https://docs.flutter.dev/reference/learning-resources)

For help getting started with Flutter development, view the
[online documentation](https://docs.flutter.dev/), which offers tutorials,
samples, guidance on mobile development, and a full API reference.
