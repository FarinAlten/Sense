import Charts
import SwiftUI

struct HealthMetricsSection: View {
    @Environment(HealthAccessManager.self) private var health
    @State private var selectedCategory: HealthCategory?
    let isActive: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Text("Schlaf & Erholung")
                    .font(.title3.weight(.semibold))
            }

            ViewThatFits(in: .horizontal) {
                HStack(alignment: .top, spacing: 12) {
                    metricLink(category: .sleep, title: "Schlaf", context: "Letzte Nacht", value: SenseLanguage.sleepDuration(health.snapshot.sleepHours), unit: "", symbol: "bed.double.fill", metric: .sleep)
                    metricLink(category: .heart, title: "Erholung", context: "Letzte Messung", value: health.snapshot.hrvMilliseconds.map { $0.formatted(.number.precision(.fractionLength(0))) } ?? "–", unit: "ms", symbol: "waveform.path.ecg", metric: .hrv)
                }
                .frame(minWidth: 520, alignment: .top)
                VStack(spacing: 12) {
                    metricLink(category: .sleep, title: "Schlaf", context: "Letzte Nacht", value: SenseLanguage.sleepDuration(health.snapshot.sleepHours), unit: "", symbol: "bed.double.fill", metric: .sleep)
                    metricLink(category: .heart, title: "Erholung", context: "Letzte Messung", value: health.snapshot.hrvMilliseconds.map { $0.formatted(.number.precision(.fractionLength(0))) } ?? "–", unit: "ms", symbol: "waveform.path.ecg", metric: .hrv)
                }
            }
        }
        .task(id: isActive) {
            guard isActive else { return }
            await health.refresh()
            await health.refreshMetricHistories(for: [.sleep, .hrv])
        }
        .sheet(item: $selectedCategory) { category in
            NavigationStack {
                HealthCategoryDetailView(category: category)
            }
            .presentationDetents([.large])
            .presentationDragIndicator(.visible)
            .presentationCornerRadius(30)
            .presentationBackground(.regularMaterial)
        }
    }

    private func chartValues(_ metric: HealthMetric) -> [CGFloat] {
        (health.snapshot.history[metric] ?? []).suffix(12).map { CGFloat($0.value) }
    }

    private func metricLink(category: HealthCategory, title: String, context: String, value: String, unit: String, symbol: String, metric: HealthMetric) -> some View {
        Button {
            selectedCategory = category
        } label: {
            HealthMetricCell(title: title, context: context, value: value, unit: unit, symbol: symbol, bars: chartValues(metric))
                .senseGlassCard(cornerRadius: 18)
        }
        .buttonStyle(.sensePress)
        .accessibilityHint(SenseLanguage.text("Details anzeigen"))
    }
}

private struct HealthMetricCell: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let title: String
    let context: String
    let value: String
    let unit: String
    let symbol: String
    let bars: [CGFloat]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: symbol)
                    .font(.body.weight(.medium))
                    .foregroundStyle(SensePalette.accent)
                Text(SenseLanguage.text(title))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                Spacer(minLength: 4)
            }
            Text(SenseLanguage.text(context))
                .font(.caption2.weight(.medium))
                .foregroundStyle(.secondary)

            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Text(value)
                    .font(.system(.title2, weight: .regular))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.72)
                    .contentTransition(reduceMotion ? .identity : .numericText())
                if !unit.isEmpty {
                    Text(unit)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                }
            }
            .minimumScaleFactor(0.8)

            Group {
                if bars.count > 1 {
                    Chart {
                        let average = bars.map(Double.init).reduce(0, +) / Double(bars.count)
                        RuleMark(y: .value("Durchschnitt", average))
                            .lineStyle(StrokeStyle(lineWidth: 0.8, dash: [2, 3]))
                            .foregroundStyle(SensePalette.accent.opacity(0.18))
                        ForEach(bars.indices, id: \.self) { index in
                            LineMark(x: .value("Messung", index), y: .value("Wert", Double(bars[index])))
                                .interpolationMethod(.catmullRom)
                                .lineStyle(StrokeStyle(lineWidth: 1.35))
                                .foregroundStyle(SensePalette.accent.opacity(0.52))
                        }
                        if let lastIndex = bars.indices.last {
                            PointMark(x: .value("Messung", lastIndex), y: .value("Wert", Double(bars[lastIndex])))
                                .symbolSize(12)
                                .foregroundStyle(SensePalette.accent.opacity(0.7))
                        }
                    }
                    .chartXAxis(.hidden)
                    .chartYAxis(.hidden)
                    .accessibilityLabel("\(SenseLanguage.text(title)), \(SenseLanguage.text("Verlauf der letzten Messungen"))")
                } else {
                    Rectangle()
                        .fill(SensePalette.accent.opacity(0.12))
                        .frame(height: 1)
                }
            }
            .frame(height: 20, alignment: .center)
            .transition(reduceMotion ? .identity : .opacity)
        }
        .padding(.vertical, 2)
        .frame(maxWidth: .infinity, minHeight: 116, alignment: .topLeading)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .animation(reduceMotion ? nil : .snappy(duration: 0.3), value: bars)
    }
}

#Preview("Schlaf & Erholung – Hell") {
    NavigationStack {
        HealthMetricsSection(isActive: false)
            .padding()
            .environment(HealthAccessManager.shared)
    }
    .preferredColorScheme(.light)
}

#Preview("Schlaf & Erholung – Große Schrift") {
    NavigationStack {
        HealthMetricsSection(isActive: false)
            .padding()
            .environment(HealthAccessManager.shared)
            .dynamicTypeSize(.accessibility2)
    }
    .preferredColorScheme(.dark)
}
