import SwiftUI

struct FeelingCheckIn: View {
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
        FeelingOption(title: "Leicht", symbol: "sun.max.fill", tint: .yellow)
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
                    .contentTransition(.numericText())
            }

            HStack(spacing: 12) {
                Image(systemName: currentFeeling.symbol)
                    .font(.title3.weight(.medium))
                    .symbolEffect(.bounce, value: selectedFeeling)
                    .foregroundStyle(currentFeeling.tint)
                    .frame(width: 48, height: 48)
                    .background(currentFeeling.tint.opacity(0.13), in: Circle())
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 3) {
                    Text(SenseLanguage.text(currentFeeling.title))
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(.primary)
                        .contentTransition(.numericText())
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.vertical, 2)
            .accessibilityElement(children: .combine)

            TeslaSlider(label: SenseLanguage.text("Dein Gefühl"), value: sliderValue,
                        range: 0...Double(feelings.count - 1), step: 1, tint: currentFeeling.tint) { isEditing in
                    guard !isEditing, canCheckIn else { return }
                    let newFeeling = Int(draftFeeling.rounded())
                    selectedFeeling = newFeeling
                    lastCheckInTimestamp = Date.now.timeIntervalSince1970
                    now = .now
            }
            .disabled(!canCheckIn)
            .accessibilityValue(SenseLanguage.text(currentFeeling.title))

            if lastCheckInTimestamp > 0 {
                let remaining = max(0, Int(ceil(lastCheckInTimestamp + checkInInterval - now.timeIntervalSince1970)))
                let remainingMinutes = max(1, Int(ceil(Double(remaining) / 60)))
                HStack(spacing: 5) {
                    Image(systemName: canCheckIn ? "checkmark.circle" : "clock")
                    Text(canCheckIn
                         ? SenseLanguage.text("Check-in kann jetzt aktualisiert werden.")
                         : "\(SenseLanguage.text("Erneut möglich in")) \(remainingMinutes) \(SenseLanguage.text("Min."))")
                    Spacer()
                }
                .font(.footnote)
                .foregroundStyle(.secondary)
                .contentTransition(.numericText())
            }
        }
        .healthCard()
        .onAppear { draftFeeling = Double(selectedFeeling) }
        .onChange(of: selectedFeeling) { _, newValue in draftFeeling = Double(newValue) }
        .animation(.snappy(duration: 0.28), value: draftFeeling)
        .sensoryFeedback(.selection, trigger: selectedFeeling)
        .task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(60))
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
