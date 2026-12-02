import SwiftUI

struct HealthTrendsSection: View {
    @Environment(HealthAccessManager.self) private var health
    @State private var waterEntries = NutritionStore.load()
    @State private var hasLoaded = false
    @State private var selectedTrend: Int? = 0
    @State private var selectedCategory: HealthCategory?
    @ScaledMetric(relativeTo: .body) private var trendPageHeight = 116
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let isActive: Bool

    private var items: [TrendItem] {
        [
            healthTrend(title: "Bewegung", symbol: "figure.walk", metric: .steps, category: .activity, unit: "Schritte", format: .integer),
            healthTrend(title: "Schlaf", symbol: "bed.double.fill", metric: .sleep, category: .sleep, unit: "Std.", format: .duration),
            hydrationTrend
        ]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(alignment: .firstTextBaseline) {
                Text("Trends").font(.title3.weight(.semibold))
                Spacer()
                Text("Letzte 7 Tage").font(.caption2.weight(.medium)).foregroundStyle(.tertiary)
            }
            if !items.isEmpty {
                ScrollView(.horizontal) {
                    LazyHStack(spacing: 16) {
                        ForEach(Array(items.enumerated()), id: \.offset) { index, item in
                            Button {
                                selectedCategory = item.category
                            } label: {
                                TrendCard(item: item, contentHeight: trendPageHeight)
                            }
                            .buttonStyle(.plain)
                            .accessibilityHint(SenseLanguage.text("Details anzeigen"))
                            .containerRelativeFrame(.horizontal) { width, _ in
                                width - 12
                            }
                            .background(.clear)
                            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                            .id(index)
                        }
                    }
                    .scrollTargetLayout()
                    .padding(.horizontal, 6)
                    .background(.clear)
                }
                .scrollIndicators(.hidden)
                .scrollContentBackground(.hidden)
                .scrollTargetBehavior(.viewAligned)
                .scrollPosition(id: $selectedTrend, anchor: .center)
                .frame(height: trendPageHeight + 32)
                .background(.clear)
                .accessibilityLabel(SenseLanguage.text("Trends. Wische für weitere Werte."))
                .accessibilityValue(SenseLanguage.text(items[selectedTrend ?? 0].title))

                HStack(spacing: 7) {
                    ForEach(items.indices, id: \.self) { index in
                        Button {
                            withAnimation(reduceMotion ? nil : .snappy(duration: 0.24)) {
                                selectedTrend = index
                            }
                        } label: {
                            Capsule()
                                .fill(selectedTrend == index ? SensePalette.accent : Color.secondary.opacity(0.35))
                                .frame(width: selectedTrend == index ? 16 : 6, height: 6)
                                .contentShape(Rectangle().inset(by: -8))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("\(SenseLanguage.text(items[index].title)), \(index + 1) \(SenseLanguage.text("von")) \(items.count)")
                        .accessibilityAddTraits(selectedTrend == index ? .isSelected : [])
                    }
                }
                .frame(maxWidth: .infinity)
            }
        }
        .task(id: isActive) {
            guard isActive else { return }
            await health.refreshMetricHistories(for: [.steps, .sleep])
            waterEntries = NutritionStore.load()
            hasLoaded = true
        }
        .onChange(of: isActive) { _, active in
            if active { waterEntries = NutritionStore.load() }
        }
        .sensoryFeedback(.selection, trigger: selectedTrend)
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

    private func healthTrend(title: String, symbol: String, metric: HealthMetric, category: HealthCategory, unit: String, format: TrendValueFormat) -> TrendItem {
        let points = health.snapshot.history[metric] ?? []
        let comparison = compare(points: points.map { ($0.date, $0.value) })
        return TrendItem(title: title, symbol: symbol, category: category, current: comparison.current, previous: comparison.previous,
                         unit: unit, format: format, detail: nil, isAvailable: hasLoaded && comparison.current != nil && comparison.previous != nil)
    }

    private var hydrationTrend: TrendItem {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)
        let recentStart = calendar.date(byAdding: .day, value: -7, to: today) ?? today
        let priorStart = calendar.date(byAdding: .day, value: -14, to: today) ?? today
        let drinks = waterEntries.filter { $0.kind == .drink && $0.amountMilliliters != nil }
        let byDay = Dictionary(grouping: drinks) { calendar.startOfDay(for: $0.date) }
            .mapValues { $0.reduce(0.0) { $0 + Double($1.amountMilliliters ?? 0) } }
        let recent = byDay.filter { $0.key >= recentStart && $0.key < today }.map(\.value)
        let prior = byDay.filter { $0.key >= priorStart && $0.key < recentStart }.map(\.value)
        let enoughData = recent.count >= 3 && prior.count >= 3
        let recentAverage = enoughData ? recent.reduce(0, +) / Double(recent.count) : nil
        let priorAverage = enoughData ? prior.reduce(0, +) / Double(prior.count) : nil
        return TrendItem(title: "Trinken", symbol: "drop.fill", category: .nutrition, current: recentAverage, previous: priorAverage,
                         unit: "ml", format: .integer, detail: "Ø pro protokolliertem Tag", isAvailable: enoughData)
    }

    private func compare(points: [(Date, Double)]) -> (current: Double?, previous: Double?) {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)
        let recentStart = calendar.date(byAdding: .day, value: -7, to: today) ?? today
        let priorStart = calendar.date(byAdding: .day, value: -14, to: today) ?? today
        let recent = points.filter { $0.0 >= recentStart && $0.0 < today }.map(\.1)
        let prior = points.filter { $0.0 >= priorStart && $0.0 < recentStart }.map(\.1)
        guard recent.count >= 3, prior.count >= 3 else { return (nil, nil) }
        return (recent.reduce(0, +) / Double(recent.count), prior.reduce(0, +) / Double(prior.count))
    }
}

private enum TrendValueFormat { case integer, duration }

private struct TrendItem: Identifiable {
    let id = UUID()
    let title: String
    let symbol: String
    let category: HealthCategory
    let current: Double?
    let previous: Double?
    let unit: String
    let format: TrendValueFormat
    let detail: String?
    let isAvailable: Bool

    var change: Double? {
        guard let current, let previous, previous > 0 else { return nil }
        return (current - previous) / previous * 100
    }

    var valueText: String {
        guard let current else { return "–" }
        if format == .duration { return SenseLanguage.sleepDuration(current) }
        return current.formatted(.number.precision(.fractionLength(0)).locale(SenseLanguage.locale))
    }

    var changeText: String {
        guard let change else { return SenseLanguage.text("Noch nicht genug Daten") }
        let amount = abs(change).formatted(.number.precision(.fractionLength(0)).locale(SenseLanguage.locale))
        if abs(change) < 3 { return SenseLanguage.text("Ähnlich wie zuvor") }
        return "\(change > 0 ? "↑" : "↓") \(amount) % \(SenseLanguage.text("zur Vorwoche"))"
    }
}

private struct TrendCard: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let item: TrendItem
    let contentHeight: CGFloat

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: item.symbol)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(SensePalette.accent)
                    .frame(width: 32, height: 32)
                    .background(SensePalette.accent.opacity(0.09), in: Circle())
                VStack(alignment: .leading, spacing: 2) {
                    Text(SenseLanguage.text(item.title))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                    if let detail = item.detail {
                        Text(SenseLanguage.text(detail))
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 4)
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(item.valueText)
                        .font(.title3.weight(.medium).monospacedDigit())
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                        .contentTransition(reduceMotion ? .identity : .numericText())
                    if item.current != nil && item.format == .integer {
                        Text(item.unit).font(.caption).foregroundStyle(.secondary)
                    }
                }
            }

            HStack(spacing: 6) {
                Image(systemName: changeSymbol)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(SensePalette.accent)
                Text(item.isAvailable ? item.changeText : SenseLanguage.text("Noch nicht genug Daten"))
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(SensePalette.edge.opacity(0.42), in: Capsule())
        }
        .frame(maxWidth: .infinity, minHeight: contentHeight, alignment: .leading)
        .senseGlassCard(cornerRadius: 18)
        .accessibilityElement(children: .combine)
        .animation(reduceMotion ? nil : .snappy(duration: 0.28), value: item.current)
    }

    private var changeSymbol: String {
        guard item.isAvailable else { return "ellipsis" }
        guard let change = item.change, abs(change) >= 3 else { return "equal" }
        return change > 0 ? "arrow.up.right" : "arrow.down.right"
    }
}
