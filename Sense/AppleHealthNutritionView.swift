import SwiftUI

struct AppleHealthNutritionView: View {
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(HealthAccessManager.self) private var health
    @State private var selectedDate = Date.now
    @State private var isPickingDate = false
    @State private var isShowingSettings = false

    private var foods: [HealthFoodEntry] {
        health.snapshot.foods.filter { Calendar.current.isDate($0.date, inSameDayAs: selectedDate) }
    }

    private var values: [(String, String)] {
        let identifiers = [
            "HKQuantityTypeIdentifierDietaryEnergyConsumed",
            "HKQuantityTypeIdentifierDietaryCarbohydrates",
            "HKQuantityTypeIdentifierDietaryProtein",
            "HKQuantityTypeIdentifierDietaryFatTotal",
            "HKQuantityTypeIdentifierDietaryFiber",
            "HKQuantityTypeIdentifierDietarySugar",
            "HKQuantityTypeIdentifierDietaryWater"
        ]
        let metrics = HealthCatalogMetric.metrics(for: .nutrition)
        return identifiers.compactMap { id in
            guard let metric = metrics.first(where: { $0.id == id }) else { return nil }
            let points = health.snapshot.catalogHistory[id, default: []]
                .filter { Calendar.current.isDate($0.date, inSameDayAs: selectedDate) }
            guard !points.isEmpty else { return nil }
            let total = points.reduce(0) { $0 + $1.value }
            let number = total.formatted(.number.precision(.fractionLength(0...1)).locale(SenseLanguage.locale))
            return (SenseLanguage.text(nutritionTitle(for: id)), "\(number) \(metric.unitLabel)")
        }
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 22) {
                HStack(spacing: 12) {
                    dateButton(-1, symbol: "chevron.left")
                    Button { isPickingDate = true } label: {
                        VStack(spacing: 3) {
                            Text(Calendar.current.isDateInToday(selectedDate) ? SenseLanguage.text("HEUTE") : selectedDate.formatted(.dateTime.weekday(.wide).locale(SenseLanguage.locale)).uppercased())
                                .font(.caption2.weight(.semibold)).tracking(1).foregroundStyle(.secondary)
                            Text(SenseLanguage.shortDate(selectedDate)).font(.subheadline.weight(.medium)).foregroundStyle(.primary)
                        }
                        .frame(maxWidth: .infinity).frame(height: 42)
                    }
                    .buttonStyle(.sensePress)
                    dateButton(1, symbol: "chevron.right")
                        .disabled(Calendar.current.isDateInToday(selectedDate))
                }
                .sensoryFeedback(.selection, trigger: selectedDate)

                VStack(alignment: .leading, spacing: 12) {
                    Label("Lebensmittel aus Apple Health", systemImage: "fork.knife")
                        .font(.title3.weight(.semibold))
                    if foods.isEmpty {
                        Text("Keine einzeln protokollierten Lebensmittel in Apple Health für diesen Tag.")
                            .font(.subheadline).foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading).padding(16).healthPanel()
                    } else {
                        VStack(spacing: 0) {
                            ForEach(Array(foods.enumerated()), id: \.element.id) { index, food in
                                HealthFoodEntryRow(food: food).padding(.vertical, 11)
                                if index < foods.count - 1 { Rectangle().fill(SensePalette.edge).frame(height: 1) }
                            }
                        }
                        .padding(.horizontal, 14).healthPanel()
                    }
                }

                VStack(alignment: .leading, spacing: 12) {
                    Label("Ernährungswerte aus Apple Health", systemImage: "heart.text.square")
                        .font(.title3.weight(.semibold))
                    if values.isEmpty {
                        Text("Keine Ernährungswerte aus Apple Health für diesen Tag.")
                            .font(.subheadline).foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading).padding(16).healthPanel()
                    } else {
                        VStack(spacing: 0) {
                            ForEach(Array(values.enumerated()), id: \.offset) { index, row in
                                HStack {
                                    Text(row.0).font(.subheadline)
                                    Spacer(minLength: 12)
                                    Text(row.1).font(.subheadline.weight(.medium).monospacedDigit()).foregroundStyle(.secondary)
                                }
                                .padding(.vertical, 11)
                                if index < values.count - 1 { Rectangle().fill(SensePalette.edge).frame(height: 1) }
                            }
                        }
                        .padding(.horizontal, 14).healthPanel()
                    }
                }
            }
            .animation(reduceMotion ? nil : .snappy(duration: 0.24), value: selectedDate)
            .padding(.horizontal, 20).padding(.top, 18)
            .padding(.bottom, horizontalSizeClass == .regular ? 24 : 40)
            .frame(maxWidth: 760).frame(maxWidth: .infinity)
        }
        .scrollEdgeEffectStyle(.soft, for: .top)
        .scrollEdgeEffectStyle(.soft, for: .bottom)
        .background { TodayNatureBackdrop() }
        .navigationTitle("Ernährung")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.large)
        #endif
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                SettingsGlassButton(inToolbar: true) { isShowingSettings = true }
            }
        }
        .settingsSheet(isPresented: $isShowingSettings)
        .task {
            await health.refresh()
            await health.refreshNutritionCatalog()
            await health.refreshFoodEntries()
        }
        .sheet(isPresented: $isPickingDate) {
            NavigationStack {
                VStack(spacing: 14) {
                    HStack {
                        Text("Tag auswählen").font(.headline)
                        Spacer()
                        SettingsGlassButton { isShowingSettings = true }
                        TeslaIconButton(symbol: "xmark", label: "Schließen") { isPickingDate = false }
                    }
                    DatePicker("Tag", selection: $selectedDate, in: ...Date.now, displayedComponents: .date)
                        .datePickerStyle(.graphical).tint(SensePalette.accent)
                    Spacer(minLength: 0)
                }
                .padding(20).background { TodayNatureBackdrop() }
                .settingsSheet(isPresented: $isShowingSettings)
                #if os(iOS)
                .toolbar(.hidden, for: .navigationBar)
                #endif
            }
            .presentationDetents([.medium, .large])
        }
    }

    private func dateButton(_ offset: Int, symbol: String) -> some View {
        Button {
            if let next = Calendar.current.date(byAdding: .day, value: offset, to: selectedDate), next <= .now {
                withAnimation(reduceMotion ? nil : .snappy(duration: 0.22)) { selectedDate = next }
            }
        } label: {
            Image(systemName: symbol).frame(width: 42, height: 42)
        }
        .buttonStyle(.sensePress).background(SensePalette.surface, in: Circle())
    }

    private func nutritionTitle(for identifier: String) -> String {
        switch identifier {
        case "HKQuantityTypeIdentifierDietaryEnergyConsumed": "Energieaufnahme"
        case "HKQuantityTypeIdentifierDietaryCarbohydrates": "Kohlenhydrate"
        case "HKQuantityTypeIdentifierDietaryProtein": "Eiweiß"
        case "HKQuantityTypeIdentifierDietaryFatTotal": "Fett"
        case "HKQuantityTypeIdentifierDietaryFiber": "Ballaststoffe"
        case "HKQuantityTypeIdentifierDietarySugar": "Zucker"
        default: "Apple-Health-Wasser"
        }
    }
}

private struct HealthFoodEntryRow: View {
    let food: HealthFoodEntry

    private var nutritionSummary: String {
        var values: [String] = []
        if let energy = food.energyKilocalories {
            values.append("\(energy.formatted(.number.precision(.fractionLength(0)).locale(SenseLanguage.locale))) kcal")
        }
        if let carbs = food.carbohydratesGrams {
            values.append("\(carbs.formatted(.number.precision(.fractionLength(0...1)).locale(SenseLanguage.locale))) g \(SenseLanguage.text("Kohlenhydrate"))")
        }
        if let protein = food.proteinGrams {
            values.append("\(protein.formatted(.number.precision(.fractionLength(0...1)).locale(SenseLanguage.locale))) g \(SenseLanguage.text("Eiweiß"))")
        }
        if let fat = food.fatGrams {
            values.append("\(fat.formatted(.number.precision(.fractionLength(0...1)).locale(SenseLanguage.locale))) g \(SenseLanguage.text("Fett"))")
        }
        return values.joined(separator: " · ")
    }

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "fork.knife").foregroundStyle(SensePalette.accent).frame(width: 24).padding(.top, 2)
            VStack(alignment: .leading, spacing: 4) {
                Text(food.name).font(.body.weight(.medium))
                Text(nutritionSummary.isEmpty ? SenseLanguage.time(food.date) : "\(SenseLanguage.time(food.date)) · \(nutritionSummary)")
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }
}
