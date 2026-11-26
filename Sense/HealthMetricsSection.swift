import Charts
import SwiftUI

struct HealthMetricsSection: View {
    @Environment(HealthAccessManager.self) private var health
    let isActive: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Text("Schlaf & Erholung")
                    .font(.title3.weight(.semibold))
                Spacer()
                Text("Letzte Nacht")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
            }

            ViewThatFits(in: .horizontal) {
                HStack(alignment: .top, spacing: 12) {
                    sleepCard
                    recoveryCard
                }
                VStack(spacing: 12) {
                    sleepCard
                    recoveryCard
                }
            }
        }
        .task(id: isActive) {
            guard isActive else { return }
            await health.refresh()
        }
    }

    private func chartValues(_ metric: HealthMetric) -> [CGFloat] {
        (health.snapshot.history[metric] ?? []).suffix(12).map { CGFloat($0.value) }
    }

    private var sleepCard: some View {
        NavigationLink {
            HealthCategoryDetailView(category: .sleep)
        } label: {
            HealthMetricCard(
                title: "Schlaf", value: SenseLanguage.sleepDuration(health.snapshot.sleepHours),
                unit: "", symbol: "bed.double.fill",
                accent: SensePalette.accent, bars: chartValues(.sleep)
            )
        }
        .buttonStyle(.plain)
    }

    private var recoveryCard: some View {
        NavigationLink {
            HealthCategoryDetailView(category: .heart)
        } label: {
            HealthMetricCard(
                title: "Erholung", value: health.snapshot.hrvMilliseconds.map { $0.formatted(.number.precision(.fractionLength(0))) } ?? "–",
                unit: "ms", symbol: "waveform.path.ecg",
                accent: SensePalette.accent, bars: chartValues(.hrv)
            )
        }
        .buttonStyle(.plain)
    }
}

private struct HealthMetricCard: View {
    let title: String
    let value: String
    let unit: String
    let symbol: String
    let accent: Color
    let bars: [CGFloat]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Image(systemName: symbol)
                    .font(.body.weight(.medium))
                    .foregroundStyle(accent)
                Text(SenseLanguage.text(title))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                Spacer(minLength: 4)
            }

            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Text(value)
                    .font(.system(.title2, weight: .regular))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.72)
                if !unit.isEmpty {
                    Text(unit)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                }
            }
            .minimumScaleFactor(0.8)

            Group {
                if !bars.isEmpty {
                    Chart {
                        ForEach(bars.indices, id: \.self) { index in
                            BarMark(
                                x: .value("Messung", index),
                                y: .value("Wert", Double(bars[index])),
                                width: .fixed(8)
                            )
                                .foregroundStyle(accent)
                                .cornerRadius(3)
                        }
                    }
                    .chartXAxis(.hidden)
                    .chartYAxis(.hidden)
                    .accessibilityLabel("\(SenseLanguage.text(title)), \(SenseLanguage.text("Verlauf der letzten Messungen"))")
                } else {
                    Label("Noch keine Daten", systemImage: "heart.text.square")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .frame(height: 34, alignment: .center)
        }
        .padding(15)
        .frame(maxWidth: .infinity, minHeight: 164, alignment: .topLeading)
        .frame(maxWidth: .infinity, alignment: .leading)
        .healthCard(cornerRadius: 14)
        .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}
