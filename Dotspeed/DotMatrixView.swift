import SwiftUI

/// Nền dot-matrix cam/vàng kiểu màn hình Xiaomi SU7 Ultra.
/// `level` 0…1: càng nhanh càng sáng, sóng càng mạnh.
struct DotMatrixView: View {
    var level: Double

    var body: some View {
        TimelineView(.animation) { context in
            // Lấy phần dư để sin() giữ độ chính xác
            let t = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 3600)
            Canvas { ctx, size in
                DotField.draw(in: &ctx, size: size, time: t, level: level)
            }
        }
    }
}

enum DotField {
    static let spacing: CGFloat = 10
    static let baseRadius: CGFloat = 3.1
    static let buckets = 16

    /// Bảng màu: tối → cam → vàng nóng
    static let palette: [Color] = (0..<buckets).map { b in
        let i = (Double(b) + 0.5) / Double(buckets)
        let dim = (r: 0.10, g: 0.06, b: 0.02)
        let orange = (r: 1.00, g: 0.52, b: 0.04)
        let hot = (r: 1.00, g: 0.88, b: 0.42)
        if i < 0.72 {
            let k = pow(i / 0.72, 1.3)
            return Color(red: dim.r + (orange.r - dim.r) * k,
                         green: dim.g + (orange.g - dim.g) * k,
                         blue: dim.b + (orange.b - dim.b) * k)
        } else {
            let k = (i - 0.72) / 0.28
            return Color(red: orange.r + (hot.r - orange.r) * k,
                         green: orange.g + (hot.g - orange.g) * k,
                         blue: orange.b + (hot.b - orange.b) * k)
        }
    }

    /// smoothstep, chấp nhận e0 > e1 (đảo chiều)
    static func smooth(_ e0: Double, _ e1: Double, _ x: Double) -> Double {
        let t = min(max((x - e0) / (e1 - e0), 0), 1)
        return t * t * (3 - 2 * t)
    }

    static func draw(in ctx: inout GraphicsContext, size: CGSize, time t: Double, level: Double) {
        let w = size.width, h = size.height
        guard w > 0, h > 0 else { return }
        let cx = w / 2, cy = h / 2
        let unit = Double(min(w, h)) * 0.5
        let lv = min(max(level, 0), 1)

        let cols = Int(w / spacing) + 2
        let rows = Int(h / spacing) + 2
        let ox = (w - CGFloat(cols - 1) * spacing) / 2
        let oy = (h - CGFloat(rows - 1) * spacing) / 2

        // Gom chấm theo độ sáng → chỉ ~16 lệnh fill mỗi frame
        var paths = Array(repeating: Path(), count: buckets)

        for j in 0..<rows {
            let y = oy + CGFloat(j) * spacing
            for i in 0..<cols {
                let x = ox + CGFloat(i) * spacing
                let dx = Double(x - cx), dy = Double(y - cy)
                let rn = (dx * dx + dy * dy).squareRoot() / unit
                let ang = atan2(dy, dx)

                let disc = smooth(1.25, 0.45, rn)              // đĩa sáng lớn
                let hole = 1 - 0.6 * smooth(0.55, 0.15, rn)     // tối bớt sau con số
                let slow = 0.5 + 0.5 * sin(rn * 9 - t * 2.2 + sin(ang * 3 + t * 0.7) * 0.6)
                let fast = 0.5 + 0.5 * sin(rn * 16 - t * 9)     // sóng toả ra khi chạy nhanh

                var I = 0.07
                I += disc * hole * (0.22 + 0.58 * lv)
                I += disc * (slow * 0.18 * (0.4 + lv) + fast * 0.35 * lv * lv)
                I = min(max(I, 0), 1)

                let b = min(buckets - 1, Int(I * Double(buckets)))
                let rad = baseRadius * CGFloat(0.7 + 0.4 * (Double(b) + 0.5) / Double(buckets))
                paths[b].addEllipse(in: CGRect(x: x - rad, y: y - rad, width: rad * 2, height: rad * 2))
            }
        }

        // Lớp glow cho các chấm sáng
        if lv > 0.02 {
            ctx.drawLayer { layer in
                layer.addFilter(.blur(radius: 9))
                for b in (buckets * 6 / 10)..<buckets {
                    layer.fill(paths[b], with: .color(palette[b].opacity(0.25 + 0.45 * lv)))
                }
            }
        }

        for b in 0..<buckets {
            ctx.fill(paths[b], with: .color(palette[b]))
        }
    }
}
