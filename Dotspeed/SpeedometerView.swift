import SwiftUI
import UIKit

struct SpeedometerView: View {
    let engine: SpeedEngine

    @AppStorage("multiplier") private var multiplier: Double = 1.0
    @AppStorage("showBadge") private var showBadge = false
    @AppStorage("didOpenSettings") private var didOpenSettings = false
    @State private var showSettings = false

    /// Số hiện lên màn hình = tốc độ thật × multiplier
    private var shownSpeed: Double { min(engine.speedKmh * multiplier, 999) }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            DotMatrixView(speedKmh: shownSpeed)
                .ignoresSafeArea()

            GeometryReader { geo in
                let side = min(geo.size.width, geo.size.height)
                let value = Int(shownSpeed.rounded())
                // Số nhỏ vừa lỗ đen ở giữa nền chấm; font rộng kiểu đồng hồ kỹ thuật số
                VStack(spacing: side * 0.005) {
                    Text("\(value)")
                        .font(.system(size: side * 0.22, weight: .semibold))
                        .fontWidth(.expanded)
                        .monospacedDigit()
                        .contentTransition(.numericText(value: Double(value)))
                        .animation(.snappy(duration: 0.2), value: value)
                    Text("km/h")
                        .font(.system(size: side * 0.04, weight: .medium))
                        .fontWidth(.expanded)
                        .opacity(0.85)
                }
                .foregroundStyle(.white)
                .shadow(color: .black.opacity(0.9), radius: side * 0.04)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }

            VStack {
                statusBar
                Spacer()
                if !didOpenSettings {
                    Text("Giữ màn hình 1 giây để mở cài đặt")
                        .font(.footnote)
                        .foregroundStyle(.white.opacity(0.6))
                        .padding(.bottom, 8)
                }
            }
            .padding(.horizontal, 16)
        }
        .contentShape(Rectangle())
        .onLongPressGesture(minimumDuration: 0.6) {
            showSettings = true
            didOpenSettings = true
        }
        .sheet(isPresented: $showSettings) {
            SettingsSheet(engine: engine)
                .presentationDetents([.medium, .large])
        }
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
        .onAppear {
            UIApplication.shared.isIdleTimerDisabled = true // không cho màn hình tắt
            engine.start()
        }
    }

    private var statusBar: some View {
        HStack(spacing: 8) {
            Circle()
                .fill(gpsColor)
                .frame(width: 8, height: 8)
            Text(gpsLabel)
            if engine.imuActive {
                Text("IMU")
                    .padding(.horizontal, 5)
                    .background(.white.opacity(0.15), in: Capsule())
            }
            if engine.demoMode {
                Text("DEMO").foregroundStyle(.orange)
            }
            Spacer()
            if showBadge && abs(multiplier - 1) > 0.01 {
                Text("×" + multiplier.formatted(.number.precision(.fractionLength(1))))
                    .bold()
                    .foregroundStyle(.orange)
            }
        }
        .font(.caption.monospacedDigit())
        .foregroundStyle(.white.opacity(0.7))
        .padding(.top, 6)
    }

    private var gpsLabel: String {
        switch engine.gpsState {
        case .needsPermission: return "Cần quyền vị trí"
        case .denied: return "Vị trí bị tắt — bật trong Settings"
        case .searching: return "Đang tìm GPS…"
        case .weak: return "GPS yếu"
        case .good:
            if let acc = engine.gpsSpeedAccuracyKmh {
                return "GPS ±" + acc.formatted(.number.precision(.fractionLength(1))) + " km/h"
            }
            return "GPS"
        }
    }

    private var gpsColor: Color {
        switch engine.gpsState {
        case .good: return .green
        case .weak, .searching: return .yellow
        case .needsPermission, .denied: return .red
        }
    }
}
