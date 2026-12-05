# Dotspeed

**English** · [Tiếng Việt](README.vi.md)

A SwiftUI speedometer for iPhone. It fuses **GPS and the accelerometer** with a Kalman filter and shows your speed inside a funnel-shaped **dot-matrix** that pulses and glows harder the faster you go. A **speed multiplier** can scale the displayed number.

<p align="center">
  <img src="docs/demo.gif" width="480" alt="Accelerating from 0 to 200 km/h in landscape">
</p>
<p align="center">
  <sub>0 → 200 km/h in landscape (simulated GPS in the iOS Simulator)</sub>
</p>

<p align="center">
  <img src="docs/screenshots/idle.png" width="200" alt="Standing still">
  <img src="docs/screenshots/driving.png" width="200" alt="Driving at 90 km/h">
  <img src="docs/screenshots/multiplier.png" width="200" alt="Multiplier ×2">
  <img src="docs/screenshots/settings.png" width="200" alt="Settings">
</p>
<p align="center">
  <sub>Standing still · Driving at 90 km/h · ×2 multiplier (badge top-right) · Settings</sub>
</p>

> Screenshots are from the iOS Simulator (iPhone 17 Pro, iOS 26.4) with simulated GPS at 25 m/s along Võ Nguyên Giáp, Da Nang.
> The simulator doesn't report `speedAccuracy`, so the status reads "GPS yếu" (weak GPS); on a real iPhone it shows "GPS ±x km/h".
> The app UI is in Vietnamese.

## Features

- **Instant response.** The 100 Hz accelerometer predicts speed between GPS fixes, so the number moves the moment you hit the throttle instead of lagging a second behind like a GPS-only app.
- **Accurate over time.** Every GPS fix pulls the estimate back to truth and also learns the accelerometer's bias.
- **Mount it any way.** The phone learns the car's "forward" axis by itself, and re-learns it if you remount or rotate the phone more than 25°.
- **Funnel dot-matrix.** The dot grid is pulled into a dark well around the number, like a gravity funnel. Light pulses are born at the rim and sweep outward, leaving the center dark behind them; the harder you accelerate, the faster they come (about 3 per second at full throttle). At speed the dots stretch into radial warp streaks. Standing still shows a calm glowing disc.
- **Light on the GPU.** About 1,000 dots drawn with `Canvas` in roughly 16 fill calls per frame.
- **Speed multiplier** from ×1 to ×5 (slider plus ×1 / ×1.5 / ×2 / ×3 presets), with an optional on-screen badge. It only scales the display; the real speed is still measured normally.
- **Demo mode** loops 0 → 120 km/h → braking so you can see the UI without moving.
- Keeps the screen awake, hides the status bar, supports landscape.

## Usage

- **Long-press the screen (~1 s)** to open settings.
- **Mount the phone firmly**, ideally in landscape. After a few accelerations and stops it learns which way is forward and shows **IMU** at the top; from then on the number reacts instantly.
- Status dot: 🟢 good GPS · 🟡 searching / weak GPS · 🔴 no location permission.

⚠️ Don't operate the app while driving.

## How it works

| Source | Rate | Pros | Cons |
|---|---|---|---|
| GPS (Doppler) | ~1 Hz | accurate to ±1–2 km/h | slow, ~0.5–1 s lag |
| Accelerometer | 100 Hz | instant | drifts when integrated |

`SpeedEngine` is a one-dimensional Kalman filter:

1. **Predict** (every 10 ms): `v += (acceleration along the forward axis − bias) · dt`.
2. **Update** (every GPS fix): compare GPS against `v` **at the fix's timestamp**, using a 3 s history to compensate for GPS latency. Blend by `speedAccuracy` and update `bias`.
3. **Forward axis** comes from correlating the acceleration vector (in phone coordinates) with GPS-derived acceleration, so it doesn't matter how the phone is mounted.
4. **GPS lost:** dead-reckon on the IMU for at most 5 s, then hold the number to avoid drift.

To tune responsiveness, edit `enum Tuning` in [`SpeedEngine.swift`](Dotspeed/SpeedEngine.swift).

## Build

Requirements: iOS 17+, an Xcode with Swift 5.9+ (built with Xcode 26.4.1), [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```bash
brew install xcodegen
git clone https://github.com/morunai/dotspeed.git
cd dotspeed
xcodegen generate
open Dotspeed.xcodeproj
```

`Dotspeed.xcodeproj` is generated from `project.yml` and isn't committed. Change settings in `project.yml` and re-run `xcodegen generate`.

### Run in the Simulator

The simulator has no accelerometer, so only the GPS path (or Demo mode) can be tested there. To simulate a drive from the command line:

```bash
xcodebuild -project Dotspeed.xcodeproj -scheme Dotspeed \
  -destination 'generic/platform=iOS Simulator' -derivedDataPath build build

DEV="iPhone 17 Pro"
xcrun simctl boot "$DEV"
xcrun simctl install "$DEV" build/Build/Products/Debug-iphonesimulator/Dotspeed.app
xcrun simctl privacy "$DEV" grant location com.morunai.dotspeed
xcrun simctl launch "$DEV" com.morunai.dotspeed

# 25 m/s ≈ 90 km/h along Võ Nguyên Giáp, Da Nang
xcrun simctl location "$DEV" start --speed=25 --interval=1 \
  16.0790,108.2465 16.0650,108.2468 16.0500,108.2478 16.0350,108.2495 16.0200,108.2520
```

Or use **Features → Location → Freeway Drive** in the Simulator menu.

### Install on an iPhone

1. Xcode → Settings → Accounts: sign in with your Apple ID. A free account works, but the app expires after 7 days.
2. Create `Config/Local.xcconfig` (git-ignored) with `DEVELOPMENT_TEAM = <your Team ID>`, then re-run `xcodegen generate`. If the bundle id is taken, change `PRODUCT_BUNDLE_IDENTIFIER` in `project.yml`.
3. On the iPhone: **Settings → Privacy & Security → Developer Mode** → on, then restart.
4. Build and run from Xcode, or:
   ```bash
   # <udid>: `xcrun devicectl device info details --device <id>` → udid. Free accounts need a specific device here, not generic/platform=iOS.
   xcodebuild -project Dotspeed.xcodeproj -scheme Dotspeed -destination 'platform=iOS,id=<udid>' \
     -derivedDataPath build -allowProvisioningUpdates -allowProvisioningDeviceRegistration build
   xcrun devicectl device install app --device <id> build/Build/Products/Debug-iphoneos/Dotspeed.app
   ```

## Project layout

```
Dotspeed/
├── DotspeedApp.swift       entry point
├── SpeedEngine.swift       GPS + IMU fusion (Kalman, latency compensation, axis & bias learning)
├── SpeedometerView.swift   main screen, applies the multiplier, status bar
├── DotMatrixView.swift     funnel dot-matrix, pulses driven by acceleration (Canvas + TimelineView)
└── SettingsSheet.swift     multiplier, badge, demo mode
```
