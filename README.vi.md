# Dotspeed

[English](README.md) · **Tiếng Việt**

Speedometer cho iPhone viết bằng SwiftUI. Đo tốc độ bằng **GPS + gia tốc kế** (bộ lọc Kalman), hiển thị giữa một nền **dot-matrix** hình phễu, đập xung và sáng rực dần theo tốc độ, có **speed multiplier** để nhân số hiển thị.

<p align="center">
  <img src="docs/demo.gif" width="480" alt="Tăng tốc từ 0 lên 200 km/h, màn hình ngang">
</p>
<p align="center">
  <sub>0 → 200 km/h, màn hình ngang (GPS giả lập trên iOS Simulator)</sub>
</p>

<p align="center">
  <img src="docs/screenshots/idle.png" width="200" alt="Đứng yên">
  <img src="docs/screenshots/driving.png" width="200" alt="Đang chạy 90 km/h">
  <img src="docs/screenshots/multiplier.png" width="200" alt="Multiplier ×2">
  <img src="docs/screenshots/settings.png" width="200" alt="Cài đặt">
</p>
<p align="center">
  <sub>Đứng yên · Đang chạy 90 km/h · Multiplier ×2 (badge góc phải) · Cài đặt</sub>
</p>

> Ảnh chụp trên iOS Simulator (iPhone 17 Pro, iOS 26.4), GPS giả lập chạy 25 m/s dọc đường Võ Nguyên Giáp, Đà Nẵng.
> Simulator không gửi `speedAccuracy` nên status hiện "GPS yếu"; trên iPhone thật sẽ là "GPS ±x km/h".

## Tính năng

- **Phản ứng tức thì**: gia tốc kế 100 Hz dự đoán tốc độ giữa các lần có GPS, số nhảy ngay khi đạp ga thay vì trễ 1 giây như app GPS thuần.
- **Chính xác lâu dài**: mỗi fix GPS kéo tốc độ về đúng, đồng thời học sai số (bias) của gia tốc kế.
- **Kẹp máy kiểu gì cũng được**: tự học trục "phía trước" của xe; gỡ máy ra hoặc xoay lệch > 25° thì tự học lại.
- **Dot-matrix hình phễu**: lưới chấm bị hút vào một lỗ đen quanh con số như phễu trọng lực. Xung sáng sinh ra ở mép lỗ rồi quét ra rìa, để lại vùng tối phía sau; đạp ga càng mạnh xung càng dồn dập (~3 nhịp/giây khi tăng tốc hết cỡ). Chạy nhanh thì chấm kéo thành vệt warp theo hướng bán kính. Đứng yên: đĩa sáng tĩnh.
- **Nhẹ**: ~1.000 chấm vẽ bằng `Canvas`, ~16 lệnh fill mỗi frame.
- **Speed multiplier** ×1–×5 (slider + preset ×1 / ×1.5 / ×2 / ×3), tuỳ chọn hiện badge. Chỉ nhân số hiển thị, tốc độ thật vẫn đo bình thường.
- **Demo mode**: giả lập 0 → 120 km/h → phanh, để xem giao diện khi ngồi một chỗ.
- Màn hình không tự tắt, ẩn status bar, hỗ trợ xoay ngang.

## Dùng

- **Giữ màn hình ~1 giây** để mở cài đặt.
- Nên **kẹp máy cố định** trên giá đỡ, đẹp nhất là nằm ngang. Sau vài lần tăng tốc/phanh, app học xong hướng "phía trước" và hiện chữ **IMU** ở góc trên; từ đó số phản ứng tức thì.
- Status: 🟢 GPS tốt · 🟡 đang tìm / GPS yếu · 🔴 chưa có quyền vị trí.

⚠️ Đừng thao tác app khi đang lái.

## Cách hoạt động

| Nguồn | Tần số | Ưu | Nhược |
|---|---|---|---|
| GPS (Doppler) | ~1 Hz | chính xác ±1–2 km/h | chậm, trễ ~0.5–1 s |
| Gia tốc kế | 100 Hz | phản ứng tức thì | cộng dồn thì trôi |

`SpeedEngine` là một bộ lọc Kalman 1 chiều:

1. **Predict** (mỗi 10 ms): `v += (gia tốc theo trục phía trước − bias) · dt`.
2. **Update** (mỗi fix GPS): so GPS với `v` **tại thời điểm của fix** (lưu lịch sử 3 s để bù trễ GPS), kéo về theo độ tin cậy `speedAccuracy`, đồng thời học `bias`.
3. **Trục phía trước** = tương quan giữa vector gia tốc (hệ toạ độ máy) và gia tốc tính từ GPS, nên không phụ thuộc cách kẹp máy.
4. **Mất GPS**: chạy bằng IMU tối đa 5 s rồi giữ số, tránh trôi.

Muốn chỉnh độ nhạy thì sửa `enum Tuning` trong [`SpeedEngine.swift`](Dotspeed/SpeedEngine.swift).

## Build

Yêu cầu: iOS 17+, Xcode hỗ trợ Swift 5.9+ (đã build với Xcode 26.4.1), [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```bash
brew install xcodegen
git clone https://github.com/morunai/dotspeed.git
cd dotspeed
xcodegen generate
open Dotspeed.xcodeproj
```

`Dotspeed.xcodeproj` được sinh từ `project.yml` nên không commit; sửa cấu hình thì sửa `project.yml` rồi chạy lại `xcodegen generate`.

### Chạy trên Simulator

Simulator không có gia tốc kế nên chỉ test được phần GPS (hoặc bật Demo mode). Giả lập xe chạy từ dòng lệnh:

```bash
xcodebuild -project Dotspeed.xcodeproj -scheme Dotspeed \
  -destination 'generic/platform=iOS Simulator' -derivedDataPath build build

DEV="iPhone 17 Pro"
xcrun simctl boot "$DEV"
xcrun simctl install "$DEV" build/Build/Products/Debug-iphonesimulator/Dotspeed.app
xcrun simctl privacy "$DEV" grant location com.morunai.dotspeed
xcrun simctl launch "$DEV" com.morunai.dotspeed

# 25 m/s ≈ 90 km/h, dọc Võ Nguyên Giáp, Đà Nẵng
xcrun simctl location "$DEV" start --speed=25 --interval=1 \
  16.0790,108.2465 16.0650,108.2468 16.0500,108.2478 16.0350,108.2495 16.0200,108.2520
```

Hoặc trong Simulator: **Features → Location → Freeway Drive**.

### Cài lên iPhone

1. Xcode → Settings → Accounts: đăng nhập Apple ID (tài khoản free được, nhưng app hết hạn sau 7 ngày).
2. Tạo file `Config/Local.xcconfig` (đã gitignore) với nội dung `DEVELOPMENT_TEAM = <Team ID>`, rồi chạy lại `xcodegen generate`. Nếu bundle id bị trùng thì đổi `PRODUCT_BUNDLE_IDENTIFIER` trong `project.yml`.
3. Trên iPhone: **Settings → Privacy & Security → Developer Mode** → bật, khởi động lại.
4. Build & run từ Xcode, hoặc:
   ```bash
   # <udid>: lấy từ `xcrun devicectl device info details --device <id>`. Tài khoản free phải build nhắm đúng máy, không dùng generic/platform=iOS.
   xcodebuild -project Dotspeed.xcodeproj -scheme Dotspeed -destination 'platform=iOS,id=<udid>' \
     -derivedDataPath build -allowProvisioningUpdates -allowProvisioningDeviceRegistration build
   xcrun devicectl device install app --device <id> build/Build/Products/Debug-iphoneos/Dotspeed.app
   ```

## Cấu trúc

```
Dotspeed/
├── DotspeedApp.swift       entry point
├── SpeedEngine.swift       GPS + IMU fusion (Kalman, bù trễ, học trục & bias)
├── SpeedometerView.swift   màn hình chính, áp multiplier, status bar
├── DotMatrixView.swift     nền dot-matrix hình phễu, xung theo gia tốc (Canvas + TimelineView)
└── SettingsSheet.swift     multiplier, badge, demo mode
```
