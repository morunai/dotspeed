# Speedo

Speedometer cho iPhone viết bằng SwiftUI: GPS + gia tốc kế, nền dot-matrix kiểu Xiaomi SU7 Ultra, có speed multiplier.

## Chạy app

**Cách 1: XcodeGen (nhanh nhất)**
```bash
brew install xcodegen
cd Speedo
xcodegen
open Speedo.xcodeproj
```

**Cách 2: tự tạo project**
1. Xcode → New Project → iOS App, Interface: SwiftUI, tên `Speedo`.
2. Xoá `ContentView.swift`, kéo 5 file trong thư mục `Speedo/` vào project (ghi đè `SpeedoApp.swift`).
3. Target → Info → thêm key `Privacy - Location When In Use Usage Description`.

**Cài lên iPhone:** Signing & Capabilities → chọn Team (Apple ID free cũng được, nhưng app hết hạn sau 7 ngày). Trên iPhone bật Settings → Privacy & Security → Developer Mode. Simulator không có gia tốc kế, chỉ test được GPS (Features → Location → Freeway Drive) hoặc Demo mode.

## Dùng

- **Giữ màn hình 1 giây** để mở cài đặt: multiplier (×1–×5), bật/tắt badge `×2.0`, Demo mode.
- Nên **kẹp máy cố định** trên giá đỡ. Vài lần đầu tăng tốc/phanh, app tự học hướng "phía trước" của xe. Khi học xong, góc trên hiện chữ **IMU**, từ đó số phản ứng ngay khi đạp ga.
- Gỡ máy ra hoặc xoay máy (lệch hơn 25°) thì app tự học lại.

## Cách hoạt động (tóm tắt)

| Nguồn | Tần số | Ưu | Nhược |
|---|---|---|---|
| GPS (Doppler) | ~1 Hz | chính xác ±1–2 km/h | chậm, trễ ~0.5–1s |
| Gia tốc kế | 100 Hz | phản ứng tức thì | cộng dồn thì trôi |

`SpeedEngine` dùng một bộ lọc Kalman 1 chiều:
1. Mỗi 10ms: `v += (gia tốc theo trục phía trước − bias) · dt`
2. Mỗi fix GPS: so với `v` **tại thời điểm của fix** (lưu lịch sử 3s để bù trễ), kéo về GPS theo độ tin cậy `speedAccuracy`, đồng thời học `bias`.
3. Trục phía trước = tương quan giữa vector gia tốc (hệ toạ độ máy) và gia tốc tính từ GPS. Không phụ thuộc cách kẹp máy.
4. Mất GPS: chạy bằng IMU tối đa 5s rồi giữ số.

Muốn chỉnh độ nhạy thì sửa `enum Tuning` trong `SpeedEngine.swift`.

⚠️ Đừng thao tác app khi đang lái.
