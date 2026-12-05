import SwiftUI

/// Nền dot-matrix lấy cảm hứng từ màn hình xe điện hiệu năng cao:
/// - Lưới chấm bị "hút" quanh một lỗ đen ở giữa (con số nằm trong lỗ), các hàng chấm cong ôm lấy lỗ.
/// - Xung sáng sinh ra ở tâm rồi lan ra rìa, để lại lỗ tối phía sau. Đạp ga càng mạnh, xung càng dồn dập.
/// - Chạy càng nhanh, chấm càng bị kéo dài theo hướng bán kính (hiệu ứng warp).
/// - Đứng yên: đĩa sáng tĩnh quanh lỗ.
struct DotMatrixView: View {
    /// Tốc độ đang hiển thị (km/h, đã nhân multiplier)
    var speedKmh: Double

    @State private var pulse = PulseState()

    var body: some View {
        TimelineView(.animation) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            Canvas { ctx, size in
                let frame = pulse.step(time: t, speedKmh: speedKmh)
                DotField.draw(in: &ctx, size: size, frame: frame)
            }
        }
    }
}

/// Trạng thái hoạt ảnh giữa các frame: gia tốc (tính từ tốc độ hiển thị), pha và cường độ xung.
/// Chỉ phục vụ hiển thị, không ảnh hưởng tới SpeedEngine.
final class PulseState {
    struct Frame {
        /// 0…1 theo tốc độ
        var level: Double
        /// 0…1: 0 = đĩa tĩnh, 1 = xung mạnh nhất
        var energy: Double
        /// 0…1: vị trí của xung trong chu kỳ
        var phase: Double
    }

    /// Tốc độ (km/h) ứng với độ sáng tối đa
    static let fullSpeed = 200.0
    /// Gia tốc (km/h/s) ứng với xung mạnh nhất (~0→100 trong 8 s)
    static let fullAccel = 12.0
    /// Chu kỳ xung (giây): lúc dịu / lúc tăng tốc mạnh
    static let calmPeriod = 0.85
    static let surgePeriod = 0.33

    private var lastTime: Double?
    private var lastSpeed = 0.0
    private var accel = 0.0
    private var energy = 0.0
    private var phase = 0.0

    func step(time: Double, speedKmh: Double) -> Frame {
        let level = min(max(speedKmh / Self.fullSpeed, 0), 1)
        guard let last = lastTime else {
            lastTime = time
            lastSpeed = speedKmh
            return Frame(level: level, energy: 0, phase: 0)
        }
        // Kẹp dt để quay lại từ background không làm hoạt ảnh nhảy
        let dt = min(max(time - last, 0), 0.1)
        lastTime = time
        guard dt > 0 else { return Frame(level: level, energy: energy, phase: phase) }

        let rawAccel = (speedKmh - lastSpeed) / dt
        lastSpeed = speedKmh
        accel += (rawAccel - accel) * (1 - exp(-dt / 0.35))

        // Chạy đều vẫn có xung nhẹ theo tốc độ; tăng tốc thì xung mạnh lên. Đứng yên: tắt hẳn.
        let target = speedKmh > 1
            ? min(0.2 * level + max(accel, 0) / Self.fullAccel, 1)
            : 0
        let tau = target > energy ? 0.25 : 0.9
        energy += (target - energy) * (1 - exp(-dt / tau))

        let period = Self.calmPeriod + (Self.surgePeriod - Self.calmPeriod) * energy
        phase = (phase + dt / period).truncatingRemainder(dividingBy: 1)
        return Frame(level: level, energy: energy, phase: phase)
    }
}

enum DotField {
    static let spacing: CGFloat = 20
    static let buckets = 16
    /// Bán kính lỗ đen ở giữa, theo đơn vị nửa cạnh ngắn của màn hình (vừa con số)
    static let hole = 0.6

    /// Bảng màu: nâu tối → cam → vàng đặc → vàng nhạt
    static let palette: [Color] = (0..<buckets).map { b in
        let i = (Double(b) + 0.5) / Double(buckets)
        let stops: [(at: Double, r: Double, g: Double, b: Double)] = [
            (0.00, 0.09, 0.05, 0.01),
            (0.45, 0.95, 0.50, 0.05),
            (0.80, 1.00, 0.76, 0.12),
            (1.00, 1.00, 0.90, 0.50),
        ]
        var k = 1
        while k < stops.count - 1 && i > stops[k].at { k += 1 }
        let a = stops[k - 1], c = stops[k]
        let f = min(max((i - a.at) / (c.at - a.at), 0), 1)
        return Color(red: a.r + (c.r - a.r) * f,
                     green: a.g + (c.g - a.g) * f,
                     blue: a.b + (c.b - a.b) * f)
    }

    private static let unitCircle = Path(ellipseIn: CGRect(x: -1, y: -1, width: 2, height: 2))

    /// smoothstep, chấp nhận e0 > e1 (đảo chiều)
    static func smooth(_ e0: Double, _ e1: Double, _ x: Double) -> Double {
        let t = min(max((x - e0) / (e1 - e0), 0), 1)
        return t * t * (3 - 2 * t)
    }

    static func draw(in ctx: inout GraphicsContext, size: CGSize, frame f: PulseState.Frame) {
        let w = size.width, h = size.height
        guard w > 0, h > 0 else { return }
        let cx = w / 2, cy = h / 2
        let unit = Double(min(w, h)) * 0.5
        let maxR = Double(hypot(w, h)) * 0.5 / unit
        let lv = f.level, en = f.energy

        // Xung là một dải sáng dày chạy từ tâm ra ngoài. Xung trước còn ở rìa khi xung mới sinh ra.
        // Xung sinh ra ngay ở mép lỗ (đĩa sáng nhỏ ôm con số) rồi nở ra.
        let start = hole * 0.9
        let band = 0.55 * (maxR - hole) + 0.25
        let span = (maxR - start) + 0.4 * band
        let fronts = [start + f.phase * span, start + (f.phase + 1) * span]
        let warp = pow(lv, 1.3) * en
        let sp = Double(spacing)

        let cols = Int(w / spacing) + 3
        let rows = Int(h / spacing) + 3
        // Lệch nửa ô để không có hàng/cột nào nằm đúng trục giữa (tránh vệt thẳng qua con số)
        let ox = (w - CGFloat(cols - 1) * spacing) / 2 + spacing / 2
        let oy = (h - CGFloat(rows - 1) * spacing) / 2 + spacing / 2

        // Gom chấm theo độ sáng → chỉ ~16 lệnh fill mỗi frame
        var paths = Array(repeating: Path(), count: buckets)

        for j in 0..<rows {
            let by = Double(oy + CGFloat(j) * spacing - cy)
            for i in 0..<cols {
                let bx = Double(ox + CGFloat(i) * spacing - cx)
                let r0 = (bx * bx + by * by).squareRoot() / unit

                // Lỗ đen: đẩy các điểm gần tâm ra ngoài (mạnh nhất ở tâm, tắt dần ở xa),
                // các hàng chấm cong ôm lấy lỗ như lưới bị hút xuống phễu.
                var rn = r0 + hole * 0.5 * exp(-(r0 / hole) * (r0 / hole))

                var pulse = 0.0
                var push = 0.0
                for front in fronts {
                    let x = (front - rn) / band // 0 ở mép trước của xung, 1 ở mép sau
                    if x > 0 && x < 1 {
                        pulse = max(pulse, smooth(0, 0.08, x) * (1 - smooth(0.7, 1, x)) * (1 - 0.3 * x))
                    }
                    let d = (rn - front) / 0.22
                    push += exp(-d * d)
                }
                // Mép xung đi qua thì đẩy chấm ra ngoài một chút → lưới gợn sóng
                rn += 0.06 * en * push

                let depth = smooth(hole, hole + 1.0, rn) // 0 sát lỗ (sâu), 1 ở xa
                let rim = smooth(hole * 0.9, hole * 1.35, rn) // chấm mờ dần khi rơi vào lỗ
                if rim < 0.05 { continue }
                let disc = smooth(1.9, 0.8, rn)          // đĩa tĩnh lúc đứng yên

                var I = 0.045
                I += disc * (0.55 + 0.25 * lv) * (1 - en)
                I += pulse * (0.55 + 0.45 * lv) * en
                I = min(max(I, 0), 1)
                let b = min(buckets - 1, Int(I * Double(buckets)))

                let ang = atan2(by, bx)
                let c = cos(ang), s = sin(ang)
                let px = Double(cx) + c * rn * unit
                let py = Double(cy) + s * rn * unit
                if px < -sp || px > Double(w) + sp || py < -sp || py > Double(h) + sp { continue }

                // Chấm nhỏ dần khi vào sâu trong lỗ, sáng thì to hơn;
                // kéo dài theo hướng bán kính khi chạy nhanh.
                let rad = sp * 0.42 * rim * (0.25 + 0.75 * depth) * (0.75 + 0.25 * Double(b) / Double(buckets - 1))
                let stretch = 1 + 0.9 * (1 - depth) + 2.6 * warp * (0.3 + 0.7 * I)
                let len = min(rad * stretch, sp * 1.5)
                let wid = rad * (1 - 0.2 * min(stretch - 1, 1))
                let t = CGAffineTransform(a: c * len, b: s * len, c: -s * wid, d: c * wid, tx: px, ty: py)
                paths[b].addPath(unitCircle, transform: t)
            }
        }

        // Lớp glow cho các chấm sáng
        let glow = max(lv, en)
        if glow > 0.02 {
            ctx.drawLayer { layer in
                layer.addFilter(.blur(radius: 8))
                for b in (buckets * 6 / 10)..<buckets {
                    layer.fill(paths[b], with: .color(palette[b].opacity(0.2 + 0.4 * glow)))
                }
            }
        }

        for b in 0..<buckets {
            ctx.fill(paths[b], with: .color(palette[b]))
        }
    }
}
