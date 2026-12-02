import SwiftUI

struct FeelingCheckIn: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @Binding var selectedFeeling: Int
    @Binding var lastCheckInTimestamp: Double
    @State private var draftFeeling = 2.0
    @State private var now = Date.now

    private let checkInInterval: TimeInterval = 60 * 60

    private let feelings: [FeelingOption] = [
        FeelingOption(title: "Erschöpft", symbol: "moon.zzz.fill", tint: .indigo),
        FeelingOption(title: "Müde", symbol: "cloud.fill", tint: .cyan),
        FeelingOption(title: "Neutral", symbol: "circle.lefthalf.filled", tint: .secondary),
        FeelingOption(title: "Okay", symbol: "sun.haze.fill", tint: .orange),
        FeelingOption(title: "Sehr gut", symbol: "sun.max.fill", tint: .yellow)
    ]

    private var currentFeeling: FeelingOption {
        feelings[min(max(Int(draftFeeling.rounded()), 0), feelings.count - 1)]
    }

    private var sliderValue: Binding<Double> {
        Binding(
            get: { draftFeeling },
            set: { draftFeeling = $0 }
        )
    }

    private var canCheckIn: Bool {
        lastCheckInTimestamp == 0 || now.timeIntervalSince1970 >= lastCheckInTimestamp + checkInInterval
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .firstTextBaseline) {
                Text("Wie fühlst du dich?")
                    .font(.headline)
                    .foregroundStyle(.primary)
                Spacer()
                Text("\(Int(draftFeeling.rounded()) + 1) \(SenseLanguage.text("von")) 5")
                    .font(.caption.weight(.medium).monospacedDigit())
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .contentTransition(reduceMotion ? .identity : .numericText())
            }

            HStack(spacing: 12) {
                Image(systemName: currentFeeling.symbol)
                    .font(.title3.weight(.medium))
                    .foregroundStyle(currentFeeling.tint)
                    .frame(width: 48, height: 48)
                    .background(currentFeeling.tint.opacity(0.13), in: Circle())
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 3) {
                    Text(SenseLanguage.text(currentFeeling.title))
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(.primary)
                        .contentTransition(reduceMotion ? .identity : .opacity)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.vertical, 2)
            .accessibilityElement(children: .combine)

            ZStack {
                TeslaSlider(label: SenseLanguage.text("Dein Gefühl"), value: sliderValue,
                            range: 0...Double(feelings.count - 1), step: 1, tint: currentFeeling.tint) { isEditing in
                        guard !isEditing, canCheckIn else { return }
                        let newFeeling = Int(draftFeeling.rounded())
                        selectedFeeling = newFeeling
                        lastCheckInTimestamp = Date.now.timeIntervalSince1970
                        now = .now
                }
                .blur(radius: canCheckIn ? 0 : 5)
                .saturation(canCheckIn ? 1 : 0.15)
                .allowsHitTesting(canCheckIn)
                .accessibilityHidden(!canCheckIn)
                .accessibilityValue(SenseLanguage.text(currentFeeling.title))

                if !canCheckIn {
                    let remaining = max(0, Int(ceil(lastCheckInTimestamp + checkInInterval - now.timeIntervalSince1970)))
                    let remainingMinutes = max(1, Int(ceil(Double(remaining) / 60)))
                    Label("\(SenseLanguage.text("Wieder möglich in")) \(remainingMinutes) \(SenseLanguage.text("Min."))",
                          systemImage: "clock")
                        .font(.footnote.weight(.semibold).monospacedDigit())
                        .foregroundStyle(.primary)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 9)
                        .background(.regularMaterial, in: Capsule())
                        .overlay(Capsule().strokeBorder(SensePalette.edge.opacity(0.7), lineWidth: 0.7))
                        .accessibilityElement(children: .combine)
                        .accessibilityLabel(SenseLanguage.text("Check-in vorübergehend gesperrt"))
                }
            }
            .frame(height: 48)

            if canCheckIn && lastCheckInTimestamp > 0 {
                HStack(spacing: 5) {
                    Image(systemName: "checkmark.circle")
                    Text(SenseLanguage.text("Check-in kann jetzt aktualisiert werden."))
                    Spacer()
                }
                .font(.footnote)
                .foregroundStyle(.secondary)
                .contentTransition(.numericText())
            }
        }
        .senseGlassCard()
        .onAppear { draftFeeling = Double(selectedFeeling) }
        .onChange(of: selectedFeeling) { _, newValue in draftFeeling = Double(newValue) }
        .animation(reduceMotion ? nil : .snappy(duration: 0.28), value: draftFeeling)
        .sensoryFeedback(.selection, trigger: selectedFeeling)
        .task(id: "\(lastCheckInTimestamp)-\(scenePhase == .active)") {
            guard scenePhase == .active else { return }
            now = .now
            while !Task.isCancelled && !canCheckIn {
                let seconds = Calendar.current.component(.second, from: .now)
                do {
                    try await Task.sleep(for: .seconds(max(1, 60 - seconds)))
                } catch {
                    return
                }
                now = .now
            }
        }
    }
}

private struct FeelingOption {
    let title: String
    let symbol: String
    let tint: Color
}
