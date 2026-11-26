import Charts
import SwiftUI

struct HealthCategoryDetailView: View {
    @Environment(HealthAccessManager.self) private var health
    @AppStorage("healthy.dataRange") private var selectedRange = HealthDataRange.week.rawValue
    @State private var isShowingSettings = false

    let category: HealthCategory

    private var activeRange: HealthDataRange { HealthDataRange(rawValue: selectedRange) ?? .week }

    private var metrics: [(String, String, String, Double?)] {
        let data = health.snapshot
        let sleep = activeRange == .day ? data.sleepHours : average(.sleep)
        let sleepTitle = activeRange == .day
            ? SenseLanguage.text("Schlafdauer letzte Nacht")
            : "\(SenseLanguage.text("Schlafdauer (Ø)")) · \(periodDescription)"
        let core: [(String, String, String, Double?)] = switch category {
        case .sleep: [(sleepTitle, SenseLanguage.sleepDuration(sleep), "", sleep)]
        case .heart:
            [(scopedTitle("Herzfrequenzvariabilität (HRV)"), value(rangeValue(.hrv, fallback: data.hrvMilliseconds)), "ms", rangeValue(.hrv, fallback: data.hrvMilliseconds)),
             (scopedTitle("Ruhepuls"), value(rangeValue(.restingHeartRate, fallback: data.restingHeartRate)), "bpm", rangeValue(.restingHeartRate, fallback: data.restingHeartRate)),
             (scopedTitle("Herzfrequenz"), value(rangeValue(.heartRate, fallback: data.heartRate)), "bpm", rangeValue(.heartRate, fallback: data.heartRate)),
             (scopedTitle("Gehpuls"), value(rangeValue(.walkingHeartRate, fallback: data.walkingHeartRate)), "bpm", rangeValue(.walkingHeartRate, fallback: data.walkingHeartRate)),
             (scopedTitle("Blutsauerstoff"), rangeValue(.oxygenSaturation, fallback: data.oxygenSaturation).map { value($0) + " %" } ?? "–", "", rangeValue(.oxygenSaturation, fallback: data.oxygenSaturation))]
        case .activity:
            [(scopedTitle("Schritte heute"), value(rangeValue(.steps, fallback: data.steps)), "", rangeValue(.steps, fallback: data.steps)),
             (scopedTitle("Gehstrecke"), rangeValue(.walkingDistance, fallback: data.walkingDistanceMeters).map { value($0 / 1000, digits: 1) + " km" } ?? "–", "", rangeValue(.walkingDistance, fallback: data.walkingDistanceMeters)),
             (scopedTitle("Aktive Energie"), value(rangeValue(.activeEnergy, fallback: data.activeEnergyKilocalories)), "kcal", rangeValue(.activeEnergy, fallback: data.activeEnergyKilocalories)),
             (scopedTitle("Trainingszeit"), value(rangeValue(.exercise, fallback: data.exerciseMinutes)), SenseLanguage.text("Min."), rangeValue(.exercise, fallback: data.exerciseMinutes)),
             (scopedTitle("Stehzeit"), rangeValue(.stand, fallback: data.standHours).map { value($0, digits: 1) + " \(SenseLanguage.text("Std."))" } ?? "–", "", rangeValue(.stand, fallback: data.standHours)),
             (scopedTitle("Treppen"), value(rangeValue(.flights, fallback: data.flights)), SenseLanguage.text("Stockwerke"), rangeValue(.flights, fallback: data.flights))]
        case .mindfulness:
            [(scopedTitle("Achtsamkeit heute"), value(rangeValue(.mindfulness, fallback: data.mindfulMinutes)), SenseLanguage.text("Min."), rangeValue(.mindfulness, fallback: data.mindfulMinutes))]
        case .body:
            [(SenseLanguage.text("Körpergewicht"), rangeValue(.bodyMass, fallback: data.bodyMassKilograms).map { value($0, digits: 1) + " kg" } ?? "–", "", rangeValue(.bodyMass, fallback: data.bodyMassKilograms)),
             (SenseLanguage.text("Körperfett"), rangeValue(.bodyFat, fallback: data.bodyFatPercentage).map { value($0, digits: 1) + " %" } ?? "–", "", rangeValue(.bodyFat, fallback: data.bodyFatPercentage)),
             (SenseLanguage.text("Größe"), data.heightMeters.map { value($0 * 100, digits: 0) + " cm" } ?? "–", "", data.heightMeters)]
        default: []
        }
        let additional = HealthCatalogMetric.metrics(for: category).map { metric -> (String, String, String, Double?) in
            let points = filtered(health.snapshot.catalogHistory[metric.id] ?? [])
            guard !points.isEmpty else { return (SenseLanguage.text(metric.name), "–", metric.unitLabel, nil) }
            let aggregate = metric.isCumulative
                ? points.reduce(0) { $0 + $1.value }
                : points.map(\.value).reduce(0, +) / Double(points.count)
            return (SenseLanguage.text(metric.name), value(aggregate, digits: 1), metric.unitLabel, aggregate)
        }
        return core + additional
    }

    private var chartData: [HealthSamplePoint] {
        if ![HealthCategory.sleep, .heart, .activity, .mindfulness, .body].contains(category) {
            guard let selectedMetric = HealthCatalogMetric.metrics(for: category).first(where: { !(health.snapshot.catalogHistory[$0.id] ?? []).isEmpty }) else {
                return []
            }
            return filtered(health.snapshot.catalogHistory[selectedMetric.id] ?? [])
        }
        let points = health.snapshot.history[healthMetric] ?? []
        return filtered(points)
    }

    private func filtered(_ points: [HealthSamplePoint]) -> [HealthSamplePoint] {
        let start = category == .sleep ? activeRange.sleepStartDate : activeRange.startDate
        return points.filter { $0.date >= start }
    }

    private var healthMetric: HealthMetric {
        switch category {
        case .sleep: .sleep
        case .heart: .hrv
        case .activity: .steps
        case .mindfulness: .mindfulness
        case .body: .bodyMass
        default: .steps
        }
    }

    private func rangeValue(_ metric: HealthMetric, fallback: Double?) -> Double? {
        guard activeRange != .day else { return fallback }
        let points = filtered(health.snapshot.history[metric] ?? [])
        guard !points.isEmpty else { return nil }
        return points.map(\.value).reduce(0, +) / Double(points.count)
    }

    private func scopedTitle(_ key: String) -> String {
        guard activeRange != .day else { return SenseLanguage.text(key) }
        let averageKey: String
        switch key {
        case "Schritte heute": averageKey = "Schritte"
        case "Achtsamkeit heute": averageKey = "Achtsamkeit"
        default: averageKey = key
        }
        return "\(SenseLanguage.text(averageKey)) · Ø"
    }

    var body: some View {
        ZStack {
            SensePalette.background.ignoresSafeArea()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 18) {
                    HealthDataRangePicker(selection: $selectedRange)
                    summaryCard
                    chartCard
                    if category == .sleep { sleepPhasesSection }
                    detailRows
                }
                .padding(.horizontal, 20)
                .padding(.top, 12)
                .padding(.bottom, 24)
                .frame(maxWidth: 680)
                .frame(maxWidth: .infinity)
            }
        }
        .navigationTitle(category.title)
        .navigationBarTitleDisplayMode(.large)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                SettingsGlassButton(inToolbar: true) { isShowingSettings = true }
            }
        }
        .settingsSheet(isPresented: $isShowingSettings)
        .task {
            await health.refresh()
            await health.refreshCatalog()
        }
    }

    private var summaryCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 7) {
                Image(systemName: category.symbol).foregroundStyle(category.color)
                Text(category.title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            Text(metrics.first(where: { $0.1 != "–" })?.1 ?? "–")
                .font(.system(.largeTitle, weight: .regular))
                .monospacedDigit()
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .healthPanel()
    }

    private var chartCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Verlauf").font(.headline)
                Spacer()
                Text(activeRange.label).font(.caption).foregroundStyle(.secondary)
            }
            if chartData.isEmpty {
                ContentUnavailableView("Keine Messungen", systemImage: "chart.xyaxis.line",
                                       description: Text("Für diesen Zeitraum sind in Apple Health keine Werte vorhanden."))
                    .frame(height: 130)
            } else {
                Chart(chartData) { point in
                    LineMark(x: .value("Datum", point.date, unit: .day), y: .value("Messwert", point.value))
                        .interpolationMethod(.catmullRom)
                        .foregroundStyle(category.color)
                    PointMark(x: .value("Datum", point.date, unit: .day), y: .value("Messwert", point.value))
                        .foregroundStyle(category.color)
                }
                .chartXAxis { AxisMarks(values: .automatic(desiredCount: 5)) }
                .chartYAxis { AxisMarks(position: .leading) }
                .frame(height: 130)
                .accessibilityLabel("\(SenseLanguage.text("Verlauf von")) \(category.title) \(SenseLanguage.text("für")) \(activeRange.label)")
            }
        }
        .padding(16)
        .healthPanel()
    }

    private var sleepPhasesSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text("Schlafphasen").font(.headline)
                Spacer()
                Text("Letzte Nacht").font(.caption).foregroundStyle(.secondary)
            }
            if health.snapshot.sleepPhases.isEmpty {
                ContentUnavailableView("Keine Schlafphasen", systemImage: "bed.double",
                                       description: Text("Für diese Nacht liegen in Apple Health keine Schlafphasen vor."))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(health.snapshot.sleepPhases.enumerated()), id: \.element.id) { index, phase in
                        HStack(spacing: 12) {
                            Capsule()
                                .fill(sleepStageColor(phase.stage))
                                .frame(width: 4, height: 34)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(SenseLanguage.text(phase.stage.title)).font(.subheadline.weight(.medium))
                                Text("\(SenseLanguage.time(phase.startDate)) – \(SenseLanguage.time(phase.endDate))")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer(minLength: 8)
                            Text("\(phase.durationMinutes.formatted(.number.precision(.fractionLength(0)))) \(SenseLanguage.text("Min."))")
                                .font(.subheadline.monospacedDigit()).foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 10)
                        if index < health.snapshot.sleepPhases.count - 1 {
                            Rectangle().fill(SensePalette.edge).frame(height: 1)
                        }
                    }
                }
            }
        }
        .padding(16)
        .healthPanel()
    }

    private func sleepStageColor(_ stage: HealthSleepStage) -> Color {
        switch stage {
        case .awake: .orange
        case .deep: .indigo
        case .rem: .purple
        case .core, .unspecified: SensePalette.accent
        case .inBed, .other: .secondary
        }
    }

    private var detailRows: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("MESSWERTE")
                .font(.headline)
                .foregroundStyle(.primary)
            VStack(spacing: 0) {
                ForEach(Array(metrics.enumerated()), id: \.offset) { index, metric in
                    HStack {
                        Text(metric.0).font(.body).foregroundStyle(.primary)
                        Spacer()
                        Text(metric.1).font(.body.weight(.medium)).monospacedDigit()
                    }
                    .padding(.vertical, 12)
                    if index < metrics.count - 1 { Rectangle().fill(.primary.opacity(0.09)).frame(height: 0.6) }
                }
            }
            .padding(.horizontal, 16)
            .healthPanel()
        }
    }

    private var periodDescription: String {
        activeRange.periodLabel
    }

    private func average(_ metric: HealthMetric) -> Double? {
        let points = filtered(health.snapshot.history[metric] ?? [])
        guard !points.isEmpty else { return nil }
        return points.map(\.value).reduce(0, +) / Double(points.count)
    }

    private func value(_ value: Double?, digits: Int = 0) -> String {
        guard let value else { return "–" }
        return value.formatted(.number.locale(SenseLanguage.locale).precision(.fractionLength(digits)))
    }
}
