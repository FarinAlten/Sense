import Charts
import SwiftUI

enum HealthCategory: String, CaseIterable, Identifiable {
    case sleep = "Schlaf"
    case heart = "Herz"
    case activity = "Aktivität"
    case mindfulness = "Achtsamkeit"
    case body = "Körper"
    case mobility = "Mobilität"
    case nutrition = "Ernährung"
    case respiratory = "Atmung"
    case hearing = "Hören"
    case reproductive = "Zyklus & Temperatur"
    case vitals = "Vitalwerte"
    case other = "Weitere Werte"

    var id: String { rawValue }
    var title: String { SenseLanguage.text(rawValue) }
    var symbol: String {
        switch self {
        case .sleep: "bed.double.fill"
        case .heart: "heart.fill"
        case .activity: "figure.walk"
        case .mindfulness: "brain.head.profile"
        case .body: "scalemass.fill"
        case .mobility: "figure.walk.motion"
        case .nutrition: "fork.knife"
        case .respiratory: "lungs.fill"
        case .hearing: "ear"
        case .reproductive: "thermometer.medium"
        case .vitals: "waveform.path.ecg"
        case .other: "chart.bar.xaxis"
        }
    }
    var color: Color {
        SensePalette.accent
    }
}

enum HealthDataRange: String, CaseIterable, Identifiable {
    case day = "Tag"
    case week = "Woche"
    case month = "Monat"
    case sixMonths = "6 Monate"

    var id: String { rawValue }
    var label: String { SenseLanguage.text(rawValue) }
    var days: Int {
        switch self {
        case .day: 1
        case .week: 7
        case .month: 30
        case .sixMonths: 180
        }
    }
    var periodLabel: String {
        switch self {
        case .day: SenseLanguage.text("Heute")
        case .week: SenseLanguage.text("Diese Woche")
        case .month: SenseLanguage.text("Dieser Monat")
        case .sixMonths: SenseLanguage.text("Letzte 6 Monate")
        }
    }
    var startDate: Date {
        let today = Calendar.current.startOfDay(for: .now)
        return Calendar.current.date(byAdding: .day, value: -(days - 1), to: today) ?? today
    }
    var sleepStartDate: Date {
        guard self == .day else { return startDate }
        return Calendar.current.date(byAdding: .day, value: -1, to: startDate) ?? startDate
    }
}

struct DataOverviewView: View {
    @Environment(HealthAccessManager.self) private var health
    @AppStorage("healthy.profileGender") private var profileGender = "unspecified"
    let isActive: Bool
    @AppStorage("healthy.dataRange") private var selectedRange = HealthDataRange.week.rawValue
    @State private var selectedCategory: HealthCategory?
    @State private var isShowingSettings = false

    var body: some View {
        NavigationStack {
            ZStack {
                SensePalette.background.ignoresSafeArea()
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 22) {
                        rangePicker
                        if health.isLoadingCatalog { catalogLoading }
                        favoritesSection
                        categorySection
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 12)
                    .padding(.bottom, 112)
                    .frame(maxWidth: 680)
                    .frame(maxWidth: .infinity)
                }
            }
            .navigationDestination(item: $selectedCategory) { category in
                HealthCategoryDetailView(category: category)
            }
            .settingsSheet(isPresented: $isShowingSettings)
            .navigationTitle("Übersicht")
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    SettingsGlassButton(inToolbar: true) { isShowingSettings = true }
                }
            }
        }
        .tint(SensePalette.accent)
        .task(id: isActive) {
            guard isActive else { return }
            await health.refresh()
            await health.refreshCatalog()
        }
    }

    private var rangePicker: some View {
        HealthDataRangePicker(selection: $selectedRange)
    }

    private var catalogLoading: some View {
        HStack(spacing: 8) {
            ProgressView().controlSize(.small)
            Text("Health-Daten werden aktualisiert …")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private var favoritesSection: some View {
        VStack(alignment: .leading, spacing: 13) {
            sectionTitle("Favoriten")
            VStack(spacing: 0) {
                favoriteRow(.sleep, value: SenseLanguage.sleepDuration(average(.sleep)), unit: "", detail: "Schlafdauer · \(HealthDataRange(rawValue: selectedRange)?.periodLabel ?? HealthDataRange.week.periodLabel)")
                rowDivider
                favoriteRow(.heart, value: format(average(.hrv)), unit: "ms", detail: "Herzfrequenzvariabilität · \(HealthDataRange(rawValue: selectedRange)?.periodLabel ?? HealthDataRange.week.periodLabel)")
                rowDivider
                favoriteRow(.activity, value: format(average(.steps)), unit: "Schritte", detail: "Pro Tag · \(HealthDataRange(rawValue: selectedRange)?.periodLabel ?? HealthDataRange.week.periodLabel)")
            }
            .healthPanel()
        }
    }

    private func favoriteRow(_ category: HealthCategory, value: String, unit: String, detail: String) -> some View {
        Button { selectedCategory = category } label: {
            FavoriteDataRow(category: category, value: value, unit: unit, detail: detail,
                            chart: normalizedHistory(metric(for: category)))
        }
        .buttonStyle(.plain)
    }

    private var categorySection: some View {
        VStack(alignment: .leading, spacing: 13) {
            sectionTitle("Kategorien")
            VStack(spacing: 0) {
                ForEach(Array(visibleCategories.enumerated()), id: \.element.id) { index, category in
                    Button { selectedCategory = category } label: {
                        ViewThatFits(in: .horizontal) {
                            HStack(spacing: 13) {
                                categoryIcon(category)
                                Text(category.title).font(.body).foregroundStyle(.primary)
                                Spacer(minLength: 6)
                                Text(categorySummary(category)).font(.footnote).foregroundStyle(.secondary)
                                categoryChevron
                            }
                            VStack(alignment: .leading, spacing: 5) {
                                HStack(spacing: 13) {
                                    categoryIcon(category)
                                    Text(category.title).font(.body).foregroundStyle(.primary)
                                    Spacer()
                                    categoryChevron
                                }
                                Text(categorySummary(category))
                                    .font(.footnote)
                                    .foregroundStyle(.secondary)
                                    .padding(.leading, 38)
                            }
                        }
                        .padding(.horizontal, 15)
                        .padding(.vertical, 15)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    if index < visibleCategories.count - 1 { rowDivider.padding(.leading, 53) }
                }
            }
            .healthPanel()
        }
    }

    private var rowDivider: some View { Rectangle().fill(.primary.opacity(0.1)).frame(height: 0.6) }

    private var visibleCategories: [HealthCategory] {
        HealthCategory.allCases.filter { category in
            if category == .reproductive && profileGender == "male" { return false }
            if category == .vitals {
                return HealthCatalogMetric.metrics(for: .vitals).contains {
                    !(health.snapshot.catalogHistory[$0.id] ?? []).isEmpty
                }
            }
            return true
        }
    }

    private func categoryIcon(_ category: HealthCategory) -> some View {
        Image(systemName: category.symbol)
            .font(.body.weight(.semibold))
            .foregroundStyle(category.color)
            .frame(width: 25)
    }

    private var categoryChevron: some View {
        Image(systemName: "chevron.right")
            .font(.caption.weight(.semibold))
            .foregroundStyle(.tertiary)
    }

    private func sectionTitle(_ title: String) -> some View {
        Text(SenseLanguage.text(title)).font(.title3.weight(.bold)).foregroundStyle(.primary)
    }

    private func average(_ metric: HealthMetric) -> Double? {
        let points = history(metric)
        guard !points.isEmpty else { return nil }
        return points.reduce(0) { $0 + $1.value } / Double(points.count)
    }

    private func history(_ metric: HealthMetric) -> [HealthSamplePoint] {
        let all = health.snapshot.history[metric] ?? []
        let range = HealthDataRange(rawValue: selectedRange) ?? .week
        let startDate = metric == .sleep ? range.sleepStartDate : range.startDate
        return all.filter { $0.date >= startDate }
    }

    private func normalizedHistory(_ metric: HealthMetric) -> [CGFloat] {
        history(metric).suffix(12).map { CGFloat($0.value) }
    }

    private func format(_ value: Double?) -> String {
        guard let value else { return "–" }
        return value.formatted(.number.locale(SenseLanguage.locale).precision(.fractionLength(0...1)))
    }

    private func metric(for category: HealthCategory) -> HealthMetric {
        switch category {
        case .sleep: .sleep
        case .heart: .hrv
        case .activity: .steps
        case .mindfulness: .mindfulness
        case .body: .bodyMass
        default: .steps
        }
    }

    private func categorySummary(_ category: HealthCategory) -> String {
        switch category {
        case .sleep: return SenseLanguage.sleepDuration(average(.sleep))
        case .heart: return "\(format(average(.hrv))) ms"
        case .activity: return "\(format(average(.steps))) Schritte"
        case .mindfulness: return "\(format(average(.mindfulness))) Min."
        case .body: return "\(format(health.snapshot.bodyMassKilograms)) kg"
        case .mobility, .nutrition, .respiratory, .hearing, .reproductive, .vitals, .other:
            let latest = HealthCatalogMetric.metrics(for: category).compactMap { metric in
                health.snapshot.catalogHistory[metric.id]?.last.map { (metric, $0) }
            }.sorted { $0.1.date > $1.1.date }.first
            guard let latest else { return "–" }
            return "\(format(latest.1.value)) \(latest.0.unitLabel)"
        }
    }
}

struct HealthDataRangePicker: View {
    @Binding var selection: String

    var body: some View {
        HStack(spacing: 4) {
            ForEach(HealthDataRange.allCases) { range in
                Button {
                    withAnimation(.snappy(duration: 0.2)) { selection = range.rawValue }
                } label: {
                    Text(range.label)
                        .font(.subheadline.weight(selection == range.rawValue ? .semibold : .medium))
                        .foregroundStyle(selection == range.rawValue ? .primary : .secondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background {
                            if selection == range.rawValue {
                                RoundedRectangle(cornerRadius: 9, style: .continuous)
                                    .fill(SensePalette.surface)
                                    .overlay { RoundedRectangle(cornerRadius: 9).strokeBorder(SensePalette.edge, lineWidth: 1) }
                            }
                        }
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selection == range.rawValue ? .isSelected : [])
            }
        }
        .padding(4)
        .background(SensePalette.surface.opacity(0.55), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(SensePalette.edge, lineWidth: 1) }
    }
}


private struct FavoriteDataRow: View {
    let category: HealthCategory
    let value: String
    let unit: String
    let detail: String
    let chart: [CGFloat]

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: category.symbol)
                .font(.body.weight(.semibold))
                .foregroundStyle(category.color)
                .frame(width: 22)
            VStack(alignment: .leading, spacing: 5) {
                HStack(alignment: .firstTextBaseline, spacing: 5) {
                    Text(value)
                        .font(.title3.weight(.semibold))
                        .monospacedDigit()
                    Text(unit).font(.footnote).foregroundStyle(.secondary)
                }
                Text(SenseLanguage.text(detail)).font(.caption).foregroundStyle(.secondary).lineLimit(2)
            }
            Spacer(minLength: 4)
            if !chart.isEmpty {
                MiniTrend(values: chart, color: category.color).frame(width: 62, height: 30)
            } else {
                Image(systemName: "chart.xyaxis.line").foregroundStyle(.tertiary)
            }
            Image(systemName: "chevron.right")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.tertiary)
        }
        .padding(.horizontal, 15)
        .padding(.vertical, 14)
        .contentShape(Rectangle())
    }
}

private struct MiniTrend: View {
    let values: [CGFloat]
    let color: Color
    var body: some View {
        Chart {
            ForEach(values.indices, id: \.self) { index in
                LineMark(x: .value("Messpunkt", index), y: .value("Wert", Double(values[index])))
                    .interpolationMethod(.catmullRom)
                    .foregroundStyle(color)
            }
        }
        .chartXAxis(.hidden)
        .chartYAxis(.hidden)
        .accessibilityLabel("Messwertverlauf")
    }
}

extension HealthCategory: Hashable { }
