import Foundation
import CoreLocation
import CoreMotion
import Observation
import simd

/// Hằng số tinh chỉnh bộ lọc. Thấy số "lì" hay "nhảy" quá thì chỉnh ở đây.
enum Tuning {
    static let g = 9.80665
    static let motionHz = 100.0

    /// Nhiễu quá trình (m/s)²/s: khi có IMU / khi chỉ có GPS
    static let qIMU = 0.4
    static let qNoIMU = 6.0

    /// Hằng số thời gian làm mượt số hiển thị (giây)
    static let displayTauIMU = 0.10
    static let displayTauGPS = 0.70

    /// Dưới mức này (km/h) thì hiện 0 cho khỏi nhảy lúc đứng yên
    static let zeroBelowKmh = 1.5
    /// GPS báo dưới mức này (m/s) coi như đứng yên
    static let stillSpeed = 0.4

    /// Bao lâu không có GPS thì báo "đang tìm"
    static let gpsTimeout = 2.5
    /// Khi mất GPS, chỉ chạy bằng IMU tối đa bấy nhiêu giây (tránh trôi số)
    static let imuOnlyLimit = 5.0

    /// Xoay mạnh hơn mức này (rad/s) = đang cầm/xoay máy → không tin IMU
    static let maxRotation = 1.2
    /// Máy nghiêng lệch hơn góc này so với lúc học → học lại trục
    static let remountAngleDeg = 25.0

    /// Học trục "phía trước" của xe trong hệ toạ độ điện thoại
    static let learnDecay = 0.97
    static let minLearnEnergy = 2.0
    static let minCorrelation = 0.45

    /// Học sai số (bias) của gia tốc kế
    static let biasGain = 0.15
    static let maxBias = 0.6
}

/// Đo tốc độ: GPS (~1 Hz, chính xác) + gia tốc kế (100 Hz, nhanh nhưng trôi).
///
/// Cách hoạt động:
/// 1. Gia tốc kế dự đoán tốc độ 100 lần/giây (v += a·dt) → số phản ứng ngay khi đạp ga.
/// 2. Mỗi lần có GPS, bộ lọc Kalman kéo tốc độ về giá trị GPS. So sánh với tốc độ
///    *tại thời điểm của fix GPS* (bù độ trễ GPS) chứ không phải tốc độ hiện tại.
/// 3. Trục "phía trước" của xe được tự học: tương quan giữa vector gia tốc (hệ toạ độ máy)
///    và gia tốc tính từ GPS. Không cần biết bạn kẹp máy dọc, ngang hay nghiêng.
@MainActor
@Observable
final class SpeedEngine: NSObject, CLLocationManagerDelegate {

    enum GPSState: Equatable {
        case needsPermission, denied, searching, weak, good
    }

    // MARK: - UI đọc các giá trị này

    /// Tốc độ thật (km/h), đã fuse và làm mượt. Multiplier áp ở tầng UI.
    private(set) var speedKmh: Double = 0
    private(set) var gpsState: GPSState = .needsPermission
    private(set) var gpsSpeedAccuracyKmh: Double?
    /// true khi đã học xong trục phía trước và đang dùng gia tốc kế
    private(set) var imuActive = false
    private(set) var demoMode = false

    // MARK: - Internals

    @ObservationIgnored private let location = CLLocationManager()
    @ObservationIgnored private let motion = CMMotionManager()
    @ObservationIgnored private var fallbackTimer: Timer?
    @ObservationIgnored private var started = false

    // Trạng thái bộ lọc
    @ObservationIgnored private var v: Double = 0          // m/s
    @ObservationIgnored private var P: Double = 1          // phương sai
    @ObservationIgnored private var bias: Double = 0       // m/s² dọc trục phía trước
    @ObservationIgnored private var smoothed: Double = 0   // km/h, cho hiển thị
    @ObservationIgnored private var lastTick: TimeInterval?
    @ObservationIgnored private var history: [(t: Date, v: Double)] = []

    // GPS
    @ObservationIgnored private var lastGPSArrival: Date?
    @ObservationIgnored private var lastFix: (t: Date, speed: Double)?
    @ObservationIgnored private var gpsTrend: Double = 0   // m/s², gia tốc theo GPS

    // Học trục phía trước
    @ObservationIgnored private var accelSum = SIMD3<Double>.zero
    @ObservationIgnored private var accelCount = 0
    @ObservationIgnored private var mAcc = SIMD3<Double>.zero
    @ObservationIgnored private var sGG: Double = 0
    @ObservationIgnored private var sAA: Double = 0
    @ObservationIgnored private var refGravity: SIMD3<Double>?

    // Demo
    @ObservationIgnored private var demoT: Double = 0

    override init() {
        super.init()
        location.delegate = self
        location.desiredAccuracy = kCLLocationAccuracyBestForNavigation
        location.distanceFilter = kCLDistanceFilterNone
        location.activityType = .automotiveNavigation
        location.pausesLocationUpdatesAutomatically = false
    }

    func start() {
        guard !started else { return }
        started = true
        handleAuthorization(location.authorizationStatus)
        startMotion()
    }

    func setDemo(_ on: Bool) {
        demoMode = on
        demoT = 0
        v = 0
        smoothed = 0
        P = 1
        history.removeAll()
    }

    // MARK: - Permission

    private func handleAuthorization(_ status: CLAuthorizationStatus) {
        switch status {
        case .notDetermined:
            setGPS(.needsPermission)
            location.requestWhenInUseAuthorization()
        case .denied, .restricted:
            setGPS(.denied)
        default:
            if gpsState == .needsPermission || gpsState == .denied { setGPS(.searching) }
            location.startUpdatingLocation()
        }
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        MainActor.assumeIsolated { self.handleAuthorization(status) }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {}

    // MARK: - GPS

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let loc = locations.last else { return }
        let speed = loc.speed
        let speedAcc = loc.speedAccuracy
        let hAcc = loc.horizontalAccuracy
        let ts = loc.timestamp
        MainActor.assumeIsolated {
            self.ingestGPS(speed: speed, speedAccuracy: speedAcc, horizontalAccuracy: hAcc, timestamp: ts)
        }
    }

    private func ingestGPS(speed: Double, speedAccuracy: Double, horizontalAccuracy: Double, timestamp: Date) {
        lastGPSArrival = Date()
        guard !demoMode else { return }

        let good = horizontalAccuracy >= 0 && horizontalAccuracy <= 20
            && speedAccuracy >= 0 && speedAccuracy <= 2
        setGPS(good ? .good : .weak)
        let accKmh: Double? = speedAccuracy > 0 ? speedAccuracy * 3.6 : nil
        if gpsSpeedAccuracyKmh != accKmh { gpsSpeedAccuracyKmh = accKmh }

        // iOS trả -1 khi chưa có tốc độ hợp lệ
        guard speed >= 0 else { return }
        let z = speed < Tuning.stillSpeed ? 0 : speed

        // Kalman update, có bù trễ: so với tốc độ ước lượng tại thời điểm của fix
        let r = speedAccuracy > 0 ? max(speedAccuracy, 0.25) : 1.0
        let R = r * r
        let vAtFix = value(at: timestamp) ?? v
        let innovation = z - vAtFix
        let K = P / (P + R)
        v = max(0, v + K * innovation)
        P = (1 - K) * P

        // Đứng yên → chốt về 0
        if z == 0 && v < 0.6 {
            v = 0
            P = min(P, 0.05)
        }

        if let prev = lastFix {
            let dtG = timestamp.timeIntervalSince(prev.t)
            if dtG > 0.2 && dtG < 3 {
                let gAcc = (z - prev.speed) / dtG
                gpsTrend = 0.5 * gpsTrend + 0.5 * gAcc

                // IMU đếm thiếu (innovation > 0) → bias đang quá lớn → giảm, và ngược lại
                if imuActive {
                    bias = min(max(bias - Tuning.biasGain * innovation / dtG, -Tuning.maxBias), Tuning.maxBias)
                }

                // Học trục phía trước: gia tốc trung bình (hệ máy) × gia tốc GPS
                if accelCount >= 10 {
                    let mean = accelSum / Double(accelCount)
                    mAcc = mAcc * Tuning.learnDecay + mean * gAcc
                    sGG = sGG * Tuning.learnDecay + gAcc * gAcc
                    sAA = sAA * Tuning.learnDecay + simd_length_squared(mean)
                }
            }
        }
        accelSum = .zero
        accelCount = 0
        lastFix = (timestamp, z)
    }

    // MARK: - Motion (100 Hz)

    private func startMotion() {
        if motion.isDeviceMotionAvailable {
            motion.deviceMotionUpdateInterval = 1.0 / Tuning.motionHz
            motion.startDeviceMotionUpdates(to: .main) { [weak self] data, _ in
                guard let data else { return }
                MainActor.assumeIsolated {
                    self?.onMotion(data)
                }
            }
        } else {
            // Simulator không có IMU → tick 60 Hz, chỉ dựa vào GPS
            fallbackTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 60.0, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.tick(now: ProcessInfo.processInfo.systemUptime, accel: nil, gravity: nil, rotation: 0)
                }
            }
        }
    }

    private func onMotion(_ m: CMDeviceMotion) {
        // userAcceleration đã bỏ trọng lực, đơn vị g → đổi sang m/s²
        let a = SIMD3(m.userAcceleration.x, m.userAcceleration.y, m.userAcceleration.z) * Tuning.g
        let gdir = SIMD3(m.gravity.x, m.gravity.y, m.gravity.z)
        let rot = simd_length(SIMD3(m.rotationRate.x, m.rotationRate.y, m.rotationRate.z))
        tick(now: m.timestamp, accel: a, gravity: gdir, rotation: rot)
    }

    private func tick(now: TimeInterval, accel: SIMD3<Double>?, gravity: SIMD3<Double>?, rotation: Double) {
        defer { lastTick = now }
        guard let last = lastTick else { return }
        let dt = now - last
        guard dt > 0, dt < 0.5 else { return }
        let wall = Date()

        if demoMode {
            demoT += dt
            v = Self.demoSpeed(at: demoT)
            setIMU(false)
            publish(dt: dt)
            return
        }

        // Máy bị xoay/gắn lại → quên trục cũ, học lại
        if let g = gravity {
            if let ref = refGravity {
                let cosAngle = simd_dot(simd_normalize(g), simd_normalize(ref))
                if cosAngle < cos(Tuning.remountAngleDeg * .pi / 180) {
                    resetAxis()
                    refGravity = g
                }
            } else {
                refGravity = g
            }
        }

        let sinceGPS = lastGPSArrival.map { wall.timeIntervalSince($0) } ?? .infinity
        let gpsStale = sinceGPS > Tuning.gpsTimeout

        var a = 0.0
        var useIMU = false
        if let acc = accel, let f = forwardAxis, rotation < Tuning.maxRotation {
            a = simd_dot(f, acc) - bias
            useIMU = true
        } else if !gpsStale {
            a = gpsTrend * 0.6 // ngoại suy nhẹ theo xu hướng GPS
        }
        if sinceGPS > Tuning.imuOnlyLimit { a = 0 } // mất GPS lâu → giữ số, không trôi

        v = max(0, v + a * dt)
        P += (useIMU ? Tuning.qIMU : Tuning.qNoIMU) * dt

        if let acc = accel {
            accelSum += acc
            accelCount += 1
        }

        history.append((wall, v))
        while let first = history.first, wall.timeIntervalSince(first.t) > 3 {
            history.removeFirst()
        }

        setIMU(useIMU)
        if gpsStale, gpsState == .good || gpsState == .weak { setGPS(.searching) }
        publish(dt: dt)
    }

    // MARK: - Helpers

    private var forwardAxis: SIMD3<Double>? {
        guard sGG > Tuning.minLearnEnergy else { return nil }
        let len = simd_length(mAcc)
        guard len > 1e-6, sAA > 1e-9 else { return nil }
        let corr = len / sqrt(sGG * sAA)
        guard corr > Tuning.minCorrelation else { return nil }
        return mAcc / len
    }

    private func value(at date: Date) -> Double? {
        for entry in history.reversed() where entry.t <= date {
            return entry.v
        }
        return history.first?.v
    }

    private func publish(dt: Double) {
        let tau = imuActive || demoMode ? Tuning.displayTauIMU : Tuning.displayTauGPS
        let alpha = 1 - exp(-dt / tau)
        smoothed += (v * 3.6 - smoothed) * alpha
        speedKmh = smoothed < Tuning.zeroBelowKmh ? 0 : smoothed
    }

    private func resetAxis() {
        mAcc = .zero
        sGG = 0
        sAA = 0
        bias = 0
    }

    private func setGPS(_ s: GPSState) {
        if gpsState != s { gpsState = s }
    }

    private func setIMU(_ on: Bool) {
        if imuActive != on { imuActive = on }
    }

    /// Vòng lặp 18s: đứng → tăng tốc 0→~120 km/h → chạy đều → phanh → đứng
    private static func demoSpeed(at t: Double) -> Double {
        let c = t.truncatingRemainder(dividingBy: 18)
        let top = 33.0
        let cruise = top * (1 - exp(-6.0 / 2.4))
        switch c {
        case ..<1.0: return 0
        case ..<7.0: return top * (1 - exp(-(c - 1) / 2.4))
        case ..<11.0: return cruise + sin((c - 7) * 2) * 0.3
        case ..<15.5: return cruise * (1 - (c - 11) / 4.5)
        default: return 0
        }
    }
}
