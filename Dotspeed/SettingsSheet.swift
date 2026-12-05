import SwiftUI

struct SettingsSheet: View {
    let engine: SpeedEngine

    @AppStorage("multiplier") private var multiplier: Double = 1.0
    @AppStorage("showBadge") private var showBadge = false
    @Environment(\.dismiss) private var dismiss

    private let presets: [Double] = [1, 1.5, 2, 3]

    /// Làm tròn 0.1 để preset khớp với slider
    private var multiplierBinding: Binding<Double> {
        Binding(
            get: { multiplier },
            set: { multiplier = ($0 * 10).rounded() / 10 }
        )
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack(alignment: .firstTextBaseline) {
                        Text("×" + multiplier.formatted(.number.precision(.fractionLength(1))))
                            .font(.system(.largeTitle, design: .rounded).bold().monospacedDigit())
                        Spacer()
                        Text("50 km/h → \(Int((50 * multiplier).rounded())) km/h")
                            .foregroundStyle(.secondary)
                    }
                    Slider(value: multiplierBinding, in: 1...5, step: 0.1)
                    Picker("Preset", selection: multiplierBinding) {
                        ForEach(presets, id: \.self) { p in
                            Text("×" + p.formatted()).tag(p)
                        }
                    }
                    .pickerStyle(.segmented)
                    Toggle("Hiện badge ×… trên màn hình", isOn: $showBadge)
                } header: {
                    Text("Speed multiplier")
                } footer: {
                    Text("Chỉ nhân số hiển thị. Tốc độ thật vẫn được đo bình thường.")
                }

                Section("Trạng thái") {
                    LabeledContent("Tốc độ thật", value: "\(Int(engine.speedKmh.rounded())) km/h")
                    LabeledContent("Hiển thị", value: "\(Int((engine.speedKmh * multiplier).rounded())) km/h")
                    LabeledContent("Gia tốc kế", value: engine.imuActive ? "Đang dùng" : "Đang học…")
                }

                Section {
                    Toggle("Demo mode", isOn: Binding(
                        get: { engine.demoMode },
                        set: { engine.setDemo($0) }
                    ))
                } footer: {
                    Text("Giả lập tăng tốc 0→120 km/h rồi phanh, để test giao diện khi ngồi một chỗ.")
                }
            }
            .navigationTitle("Cài đặt")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Xong") { dismiss() }
                }
            }
        }
    }
}
