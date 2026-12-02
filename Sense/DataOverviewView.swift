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

    var id: String { rawValue }
    var label: String { SenseLanguage.text(rawValue) }
    func interval(containing date: Date, calendar: Calendar = .current) -> DateInterval {
        let day = calendar.startOfDay(for: date)
        switch self {
        case .day:
            return DateInterval(start: day, end: calendar.date(byAdding: .day, value: 1, to: day) ?? day)
        case .week:
            return calendar.dateInterval(of: .weekOfYear, for: date)
                ?? DateInterval(start: day, end: calendar.date(byAdding: .day, value: 7, to: day) ?? day)
        case .month:
            return calendar.dateInterval(of: .month, for: date)
                ?? DateInterval(start: day, end: calendar.date(byAdding: .month, value: 1, to: day) ?? day)
        }
    }

    func shifted(_ date: Date, direction: Int, calendar: Calendar = .current) -> Date {
        let component: Calendar.Component
        let amount: Int
        let baseDate: Date
        switch self {
        case .day:
            component = .day; amount = 1; baseDate = date
        case .week:
            component = .weekOfYear; amount = 1; baseDate = date
        case .month:
            component = .month; amount = 1; baseDate = calendar.dateInterval(of: .month, for: date)?.start ?? date
        }
        let value = calendar.date(byAdding: component, value: direction * amount, to: baseDate) ?? baseDate
        return min(calendar.startOfDay(for: value), calendar.startOfDay(for: .now))
    }

    func title(for date: Date, locale: Locale = SenseLanguage.locale, calendar: Calendar = .current) -> String {
        let interval = interval(containing: date, calendar: calendar)
        switch self {
        case .day:
            return date.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(locale))
        case .week:
            let last = calendar.date(byAdding: .day, value: -1, to: interval.end) ?? interval.end
            let left = interval.start.formatted(.dateTime.day().month(.abbreviated).locale(locale))
            let right = last.formatted(.dateTime.day().month(.abbreviated).year().locale(locale))
            return "\(left) – \(right)"
        case .month:
            return date.formatted(.dateTime.month(.wide).year().locale(locale))
        }
    }
}

struct DataOverviewView: View {
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(HealthAccessManager.self) private var health
    @AppStorage("healthy.profileGender") private var profileGender = "unspecified"
    let isActive: Bool
    @AppStorage("healthy.dataRange") private var selectedRange = HealthDataRange.week.rawValue
    @AppStorage("healthy.selectedDataDate") private var selectedDataDate = Date.now.timeIntervalSince1970
    @State private var selectedCategory: HealthCategory?
    @State private var isShowingSettings = false

    var body: some View {
        NavigationStack {
            ZStack {
                TodayNatureBackdrop()
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 22) {
                        HealthDataRangePicker(selection: $selectedRange)
                        HealthDataPeriodNavigator(selection: $selectedRange, date: selectedDateBinding)
                        if health.isLoadingCatalog { catalogLoading }
                        favoritesSection
                        categorySection
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 12)
                    .padding(.bottom, horizontalSizeClass == .regular ? 24 : 112)
                    .frame(maxWidth: horizontalSizeClass == .regular ? 820 : 680)
                    .frame(maxWidth: .infinity)
                }
                .animation(reduceMotion ? nil : .snappy(duration: 0.24), value: selectedRange)
                .animation(reduceMotion ? nil : .snappy(duration: 0.24), value: selectedDataDate)
                .scrollEdgeEffectStyle(.soft, for: .top)
                .scrollEdgeEffectStyle(.soft, for: .bottom)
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
            .settingsSheet(isPresented: $isShowingSettings)
            .navigationTitle("Übersicht")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.large)
            #endif
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    SettingsGlassButton(inToolbar: true) { isShowingSettings = true }
                }
            }
        }
        .tint(SensePalette.accent)
        .task(id: isActive) {
            guard isActive else { return }
            if HealthDataRange(rawValue: selectedRange) == nil { selectedRange = HealthDataRange.week.rawValue }
            await health.refresh()
            await health.refreshMetricHistories(for: [.sleep, .hrv, .steps, .mindfulness, .bodyMass])
            await health.refreshCatalog()
        }
    }

    private var selectedDateBinding: Binding<Date> {
        Binding(
            get: { Date(timeIntervalSince1970: selectedDataDate) },
            set: { selectedDataDate = $0.timeIntervalSince1970 }
        )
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
            VStack(spacing: 10) {
                favoriteRow(.sleep, value: SenseLanguage.sleepDuration(average(.sleep)), unit: "", detail: "\(SenseLanguage.text("Schlafdauer (Ø)")) · \(activeRange.title(for: selectedDateBinding.wrappedValue))")
                favoriteRow(.heart, value: format(average(.hrv)), unit: "ms", detail: "\(SenseLanguage.text("Herzfrequenzvariabilität (HRV)")) · \(activeRange.title(for: selectedDateBinding.wrappedValue))")
                favoriteRow(.activity, value: format(average(.steps)), unit: "Schritte", detail: "\(SenseLanguage.text("Schritte")) · \(activeRange.title(for: selectedDateBinding.wrappedValue))")
            }
        }
    }

    private func favoriteRow(_ category: HealthCategory, value: String, unit: String, detail: String) -> some View {
        Button { selectedCategory = category } label: {
            FavoriteDataRow(category: category, value: value, unit: unit, detail: detail,
                            chart: normalizedHistory(metric(for: category)))
                .senseGlassCard(cornerRadius: 18)
        }
        .buttonStyle(.sensePress)
    }

    private var categorySection: some View {
        VStack(alignment: .leading, spacing: 13) {
            sectionTitle("Kategorien")
            VStack(spacing: 10) {
                ForEach(visibleCategories) { category in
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
                        .contentShape(Rectangle())
                        .senseGlassCard(cornerRadius: 18)
                    }
                    .buttonStyle(.sensePress)
                }
            }
        }
    }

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
        let interval = activeRange.interval(containing: selectedDateBinding.wrappedValue)
        return all.filter { $0.date >= interval.start && $0.date < interval.end }
    }

    private var activeRange: HealthDataRange { HealthDataRange(rawValue: selectedRange) ?? .week }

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
        case .body:
            let value = history(.bodyMass).last?.value
                ?? (Calendar.current.isDateInToday(selectedDateBinding.wrappedValue) ? health.snapshot.bodyMassKilograms : nil)
            return "\(format(value)) kg"
        case .mobility, .nutrition, .respiratory, .hearing, .reproductive, .vitals, .other:
            let interval = activeRange.interval(containing: selectedDateBinding.wrappedValue)
            let latest = HealthCatalogMetric.metrics(for: category).compactMap { metric in
                (health.snapshot.catalogHistory[metric.id] ?? [])
                    .filter { $0.date >= interval.start && $0.date < interval.end }
                    .last
                    .map { (metric, $0) }
            }.sorted { $0.1.date > $1.1.date }.first
            guard let latest else { return "–" }
            return "\(format(latest.1.value)) \(latest.0.unitLabel)"
        }
    }
}

struct HealthDataPeriodNavigator: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Binding var selection: String
    @Binding var date: Date

    private var range: HealthDataRange { HealthDataRange(rawValue: selection) ?? .week }
    private var isAtCurrentPeriod: Bool {
        range.interval(containing: date) == range.interval(containing: .now)
    }

    var body: some View {
        HStack(spacing: 12) {
            Button {
                withAnimation(reduceMotion ? nil : .snappy(duration: 0.22)) { date = range.shifted(date, direction: -1) }
            } label: {
                Image(systemName: "chevron.left")
                    .font(.subheadline.weight(.semibold))
                    .frame(width: 40, height: 40)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.sensePress)
            .accessibilityLabel(SenseLanguage.text("Vorheriger Zeitraum"))

            Spacer(minLength: 0)
            Text(range.title(for: date))
                .font(.subheadline.weight(.medium))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .contentTransition(reduceMotion ? .identity : .opacity)
            Spacer(minLength: 0)

            Button {
                withAnimation(reduceMotion ? nil : .snappy(duration: 0.22)) { date = range.shifted(date, direction: 1) }
            } label: {
                Image(systemName: "chevron.right")
                    .font(.subheadline.weight(.semibold))
                    .frame(width: 40, height: 40)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.sensePress)
            .disabled(isAtCurrentPeriod)
            .accessibilityLabel(SenseLanguage.text("Nächster Zeitraum"))
        }
        .foregroundStyle(.primary)
        .sensoryFeedback(.selection, trigger: date)
    }
}

struct HealthDataRangePicker: View {
    @Binding var selection: String

    var body: some View {
        Picker(SenseLanguage.text("Zeitraum"), selection: $selection) {
            ForEach(HealthDataRange.allCases) { range in
                Text(range.label).tag(range.rawValue)
            }
        }
        .pickerStyle(.segmented)
        .tint(SensePalette.accent)
        .padding(4)
        .background(.regularMaterial, in: Capsule())
        .overlay(Capsule().strokeBorder(SensePalette.edge.opacity(0.55), lineWidth: 0.7))
        .sensoryFeedback(.selection, trigger: selection)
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
                Text(detail).font(.caption).foregroundStyle(.secondary).lineLimit(2)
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
