import Foundation
import SwiftUI

enum NutritionEntryKind: String, Codable {
    case meal
    case drink
}

enum DrinkKind: String, CaseIterable, Identifiable, Codable {
    case water = "Wasser"
    case tea = "Tee"
    case coffee = "Kaffee"
    case juice = "Saft / Softdrink"
    case other = "Anderes Getränk"
    var id: String { rawValue }
    var displayName: String { SenseLanguage.text(rawValue) }
    var shortName: String {
        switch self {
        case .water: SenseLanguage.text("Wasser")
        case .tea: SenseLanguage.text("Tee")
        case .coffee: SenseLanguage.text("Kaffee")
        case .juice: SenseLanguage.text("Saft")
        case .other: SenseLanguage.text("Anderes")
        }
    }
    var symbol: String {
        switch self {
        case .water: "drop.fill"
        case .tea: "cup.and.saucer.fill"
        case .coffee: "cup.and.saucer"
        case .juice: "takeoutbag.and.cup.and.straw.fill"
        case .other: "mug.fill"
        }
    }
}

struct NutritionEntry: Identifiable, Codable {
    var id = UUID()
    let kind: NutritionEntryKind
    let title: String
    let detail: String
    let amountMilliliters: Int?
    let date: Date
}

enum HydrationGoal {
    /// Adds a modest, visible activity adjustment to the user's chosen baseline.
    /// This is an app planning estimate, not a medical hydration prescription.
    static func activityAdjustment(movingMinutes: Int) -> Int {
        min(1_000, max(0, movingMinutes / 30) * 250)
    }

    static func movingMinutes(for date: Date, snapshot: HealthSnapshot) -> Int {
        let calendar = Calendar.current
        let workoutMinutes = snapshot.workouts
            .filter { calendar.isDate($0.startDate, inSameDayAs: date) }
            .reduce(0.0) { $0 + $1.durationMinutes }
        let isToday = calendar.isDateInToday(date)
        let healthMinutes = isToday ? (snapshot.exerciseMinutes ?? 0) : 0
        return Int(max(healthMinutes, workoutMinutes).rounded(.down))
    }

    static func dailyTarget(baseMilliliters: Int, movingMinutes: Int) -> Int {
        baseMilliliters + activityAdjustment(movingMinutes: movingMinutes)
    }
}

enum NutritionStore {
    private static var fileURL: URL? {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
            .appendingPathComponent("Sense", isDirectory: true)
            .appendingPathComponent("nutrition-diary.json")
    }

    static func load() -> [NutritionEntry] {
        let savedEntries: [NutritionEntry]
        if let fileURL, let data = try? Data(contentsOf: fileURL) {
            savedEntries = (try? JSONDecoder().decode([NutritionEntry].self, from: data)) ?? []
        } else {
            savedEntries = []
        }

        var mergedEntries = savedEntries
        let savedIDs = Set(savedEntries.map(\.id))
        for widgetEntry in WidgetWaterInbox.load() where !savedIDs.contains(widgetEntry.id) {
            var entry = NutritionEntry(
                kind: .drink,
                title: DrinkKind.water.rawValue,
                detail: "",
                amountMilliliters: widgetEntry.amountMilliliters,
                date: widgetEntry.date
            )
            entry.id = widgetEntry.id
            mergedEntries.append(entry)
        }
        WidgetWaterInbox.setTodayTotal(
            mergedEntries
                .filter { $0.kind == .drink && Calendar.current.isDateInToday($0.date) }
                .reduce(0) { $0 + ($1.amountMilliliters ?? 0) }
        )
        return mergedEntries.sorted { $0.date > $1.date }
    }

    static func save(_ entries: [NutritionEntry]) {
        guard let fileURL else { return }
        do {
            try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(entries).write(to: fileURL, options: .atomic)
            try FileManager.default.setAttributes([.protectionKey: FileProtectionType.complete], ofItemAtPath: fileURL.path)
            WidgetWaterInbox.setTodayTotal(
                entries
                    .filter { $0.kind == .drink && Calendar.current.isDateInToday($0.date) }
                    .reduce(0) { $0 + ($1.amountMilliliters ?? 0) }
            )
            WidgetWaterInbox.remove(ids: Set(entries.map(\.id)))
        } catch { }
    }

    static func dailyContext(targetMilliliters: Int, at date: Date = .now) -> String {
        let calendar = Calendar.current
        let start = calendar.startOfDay(for: date)
        let end = calendar.date(byAdding: .day, value: 1, to: start) ?? start.addingTimeInterval(86_400)
        let todaysEntries = load().filter { $0.date >= start && $0.date < end }
        let meals = todaysEntries.filter { $0.kind == .meal }.sorted { $0.date < $1.date }
        let drinks = todaysEntries.filter { $0.kind == .drink }
        let mealContext = meals.isEmpty
            ? "Heute keine Mahlzeiten notiert; daraus nicht schließen, dass nichts gegessen wurde."
            : "Notierte Mahlzeiten: " + meals.prefix(8).map { entry in
                entry.detail.isEmpty ? entry.title : "\(entry.title) (\(entry.detail))"
            }.joined(separator: "; ")

        let drinkTotal = drinks.reduce(0) { $0 + ($1.amountMilliliters ?? 0) }
        let drinkBreakdown = DrinkKind.allCases.compactMap { kind -> String? in
            let amount = drinks.filter { $0.title == kind.rawValue }.reduce(0) { $0 + ($1.amountMilliliters ?? 0) }
            return amount > 0 ? "\(kind.rawValue) \(amount) ml" : nil
        }.joined(separator: ", ")
        let drinkContext = drinks.isEmpty
            ? "Heute keine Getränke notiert; tatsächliche Trinkmenge unbekannt."
            : "Notierte Getränke: \(drinkBreakdown), zusammen \(drinkTotal) ml von \(targetMilliliters) ml aktuellem Tagesziel."

        return "Ernährungstagebuch heute: \(mealContext) \(drinkContext) Einträge sind manuell und möglicherweise unvollständig. Keine Kalorien oder Nährwerte schätzen."
    }

    static func dailySummaryFacts(targetMilliliters: Int, at date: Date = .now) -> [String] {
        let calendar = Calendar.current
        let start = calendar.startOfDay(for: date)
        let end = calendar.date(byAdding: .day, value: 1, to: start) ?? start.addingTimeInterval(86_400)
        let todaysEntries = load().filter { $0.date >= start && $0.date < end }
        let meals = todaysEntries.filter { $0.kind == .meal }
        let drinks = todaysEntries.filter { $0.kind == .drink }
        var facts: [String] = []
        if !meals.isEmpty {
            let mealSummary = meals.suffix(2).map { meal in
                meal.detail.isEmpty ? meal.title : "\(meal.title) (\(meal.detail))"
            }.joined(separator: "; ")
            facts.append("Essen notiert: \(mealSummary)")
        }
        if !drinks.isEmpty {
            let total = drinks.reduce(0) { $0 + ($1.amountMilliliters ?? 0) }
            facts.append("Getränke: \(total) ml von \(targetMilliliters) ml Ziel")
        }
        return facts
    }
}

struct FoodDiaryView: View {
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @Environment(HealthAccessManager.self) private var health
    @AppStorage("healthy.dailyFluidGoalML") private var fluidGoalMilliliters = 2_000
    @State private var entries = NutritionStore.load()
    @State private var selectedDate = Date.now
    @State private var isAddingDrink = false
    @State private var isPickingDate = false
    @State private var isShowingSettings = false
    @State private var healthSyncMessage: String?

    private var selectedDayEntries: [NutritionEntry] {
        let start = Calendar.current.startOfDay(for: selectedDate)
        let end = Calendar.current.date(byAdding: .day, value: 1, to: start) ?? start.addingTimeInterval(86_400)
        return entries.filter { $0.kind == .drink && $0.date >= start && $0.date < end }
            .sorted { $0.date > $1.date }
    }

    private var selectedDayDrinks: [NutritionEntry] { selectedDayEntries }
    private var fluidTotal: Int { selectedDayDrinks.reduce(0) { $0 + ($1.amountMilliliters ?? 0) } }
    private var activityAdjustment: Int {
        HydrationGoal.activityAdjustment(movingMinutes: HydrationGoal.movingMinutes(for: selectedDate, snapshot: health.snapshot))
    }
    private var effectiveFluidGoalMilliliters: Int { fluidGoalMilliliters + activityAdjustment }
    private var selectedDayTitle: String { SenseLanguage.shortDate(selectedDate) }

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 20) {
                    HStack(spacing: 12) {
                        Button {
                            withAnimation(reduceMotion ? nil : .snappy(duration: 0.22)) {
                                selectedDate = Calendar.current.date(byAdding: .day, value: -1, to: selectedDate) ?? selectedDate
                            }
                        } label: { Image(systemName: "chevron.left").frame(width: 42, height: 42) }
                        .buttonStyle(.sensePress).background(SensePalette.surface, in: Circle())
                        Button { isPickingDate = true } label: {
                            VStack(spacing: 3) {
                                Text(Calendar.current.isDateInToday(selectedDate) ? SenseLanguage.text("HEUTE") : selectedDate.formatted(.dateTime.weekday(.wide).locale(SenseLanguage.locale)).uppercased())
                                    .font(.caption2.weight(.semibold)).tracking(1).foregroundStyle(.secondary)
                                Text(selectedDayTitle).font(.subheadline.weight(.medium)).foregroundStyle(.primary)
                            }
                            .frame(maxWidth: .infinity).frame(height: 42)
                        }
                        .buttonStyle(.sensePress)
                        Button {
                            let next = Calendar.current.date(byAdding: .day, value: 1, to: selectedDate) ?? selectedDate
                            if next <= .now {
                                withAnimation(reduceMotion ? nil : .snappy(duration: 0.22)) { selectedDate = next }
                            }
                        } label: { Image(systemName: "chevron.right").frame(width: 42, height: 42) }
                        .buttonStyle(.sensePress).background(SensePalette.surface, in: Circle())
                        .disabled(Calendar.current.isDateInToday(selectedDate))
                    }
                    .sensoryFeedback(.selection, trigger: selectedDate)

                    VStack(alignment: .leading, spacing: 22) {
                        VStack(alignment: .leading, spacing: 17) {
                            HStack(alignment: .firstTextBaseline) {
                                Text(fluidTotal.formatted(.number.locale(SenseLanguage.locale)))
                                    .font(.system(size: 46, weight: .regular))
                                    .monospacedDigit()
                                    .contentTransition(reduceMotion ? .identity : .numericText())
                                Text("ml").font(.title3).foregroundStyle(.secondary)
                                Spacer()
                                VStack(alignment: .trailing, spacing: 3) {
                                    Text("TAGESZIEL").font(.caption2.weight(.semibold)).tracking(1).foregroundStyle(.secondary)
                                    Text("\(effectiveFluidGoalMilliliters.formatted(.number.locale(SenseLanguage.locale))) ml")
                                        .font(.subheadline.monospacedDigit()).foregroundStyle(.secondary)
                                    if activityAdjustment > 0 {
                                        Text("\(fluidGoalMilliliters.formatted(.number.locale(SenseLanguage.locale))) ml \(SenseLanguage.text("Basis")) + \(activityAdjustment.formatted(.number.locale(SenseLanguage.locale))) ml \(SenseLanguage.text("Aktivität"))")
                                            .font(.caption2).foregroundStyle(.tertiary)
                                    }
                                }
                            }
                            TeslaProgressTrack(value: Double(fluidTotal), total: Double(effectiveFluidGoalMilliliters), tint: SensePalette.accent)
                            HStack {
                                Text(fluidTotal >= effectiveFluidGoalMilliliters ? SenseLanguage.text("Tagesziel erreicht") : "\(SenseLanguage.text("Noch")) \((effectiveFluidGoalMilliliters - fluidTotal).formatted(.number.locale(SenseLanguage.locale))) ml")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                                    .contentTransition(reduceMotion ? .identity : .numericText())
                                Spacer()
                                quickWaterButton(250)
                                quickWaterButton(500)
                            }
                        }
                        .healthCard(cornerRadius: 18)
                        .animation(reduceMotion ? nil : .snappy(duration: 0.3), value: fluidTotal)
                        .sensoryFeedback(.selection, trigger: fluidTotal)
                        drinkEntriesCard
                        }
                }
                .animation(reduceMotion ? nil : .snappy(duration: 0.24), value: selectedDate)
                .padding(.horizontal, 20).padding(.top, 18)
                .padding(.bottom, horizontalSizeClass == .regular ? 24 : 112)
                .frame(maxWidth: horizontalSizeClass == .regular ? 760 : 680).frame(maxWidth: .infinity)
            }
            .scrollEdgeEffectStyle(.soft, for: .top)
            .scrollEdgeEffectStyle(.soft, for: .bottom)
            .background { TodayNatureBackdrop() }
            .settingsSheet(isPresented: $isShowingSettings)
            .navigationTitle("Trinken")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.large)
            #endif
            .toolbar {
                ToolbarItemGroup(placement: .primaryAction) {
                    NavigationLink {
                        AppleHealthNutritionView()
                    } label: { Image(systemName: "fork.knife") }
                        .accessibilityLabel(SenseLanguage.text("Lebensmittel aus Apple Health"))
                    SettingsGlassButton(inToolbar: true) { isShowingSettings = true }
                }
            }
            .task {
                await health.refresh()
                await health.refreshNutritionCatalog()
                await health.refreshFoodEntries()
                await syncWidgetWaterEntries()
                await syncHealthWaterEntries(for: selectedDate)
            }
            .onChange(of: scenePhase) { _, phase in
                guard phase == .active else { return }
                Task {
                    await syncWidgetWaterEntries()
                    await syncHealthWaterEntries(for: selectedDate)
                }
            }
            .onChange(of: selectedDate) { _, date in
                Task { await syncHealthWaterEntries(for: date) }
            }
            .sheet(isPresented: $isAddingDrink) {
                DrinkEntryForm(initialDate: selectedDate) { entry in add(entry) }
            }
            .alert(SenseLanguage.text("Apple Health"), isPresented: Binding(
                get: { healthSyncMessage != nil },
                set: { if !$0 { healthSyncMessage = nil } }
            )) {
                Button(SenseLanguage.text("OK"), role: .cancel) { healthSyncMessage = nil }
            } message: {
                Text(healthSyncMessage ?? "")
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
    }

    private var drinkEntriesCard: some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack {
                Text("Wasser-Einträge").font(.title3.weight(.semibold))
                Spacer()
                Text("\(selectedDayEntries.count)")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .contentTransition(reduceMotion ? .identity : .numericText())
            }
            if selectedDayEntries.isEmpty {
                Text("Noch keine Einträge")
                    .font(.subheadline).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(18)
                    .healthPanel()
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(selectedDayEntries.enumerated()), id: \.element.id) { index, entry in
                        NutritionEntryRow(entry: entry)
                            .padding(.vertical, 10)
                            .contextMenu {
                                Button("Eintrag löschen", systemImage: "trash", role: .destructive) { delete(entry) }
                            }
                            .transition(reduceMotion ? .identity : .opacity.combined(with: .move(edge: .top)))
                        if index < selectedDayEntries.count - 1 {
                            Rectangle().fill(SensePalette.edge).frame(height: 1)
                        }
                    }
                }
                .padding(.horizontal, 14)
                .healthPanel()
            }
            Button { isAddingDrink = true } label: {
                Label("Menge eintragen", systemImage: "plus")
                    .font(.subheadline.weight(.medium))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.sensePress)
            .foregroundStyle(SensePalette.accent)
        }
        .animation(reduceMotion ? nil : .snappy(duration: 0.26), value: selectedDayEntries.count)
    }

    private func roundAction(_ symbol: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 17, weight: .medium))
                .frame(width: 44, height: 44)
                .background(SensePalette.surface, in: Circle())
                .overlay { Circle().strokeBorder(SensePalette.edge, lineWidth: 1) }
        }
        .buttonStyle(.sensePress).foregroundStyle(.primary).accessibilityLabel(label)
    }

    private func quickWaterButton(_ amount: Int) -> some View {
        Button { addDrink(.water, milliliters: amount) } label: {
            Text("+\(amount)").font(.caption.weight(.semibold).monospacedDigit())
                .padding(.horizontal, 11).frame(height: 34)
                .background(Color.cyan.opacity(0.10), in: Capsule())
        }
        .buttonStyle(.sensePress).foregroundStyle(.cyan).accessibilityLabel("\(amount) Milliliter Wasser hinzufügen")
    }

    private func add(_ entry: NutritionEntry) {
        withAnimation(reduceMotion ? nil : .snappy(duration: 0.26)) {
            entries.insert(entry, at: 0)
        }
        NutritionStore.save(entries)
        guard entry.kind == .drink, entry.title == DrinkKind.water.rawValue else { return }
        Task {
            do {
                try await health.saveWaterEntry(entry)
            } catch {
                healthSyncMessage = SenseLanguage.text("Wasser wurde in Sense gespeichert, konnte aber nicht in Apple Health gesichert werden. Prüfe die Health-Berechtigung in den Einstellungen.")
            }
        }
    }

    private func addDrink(_ kind: DrinkKind, milliliters: Int) {
        let calendar = Calendar.current
        let date = calendar.isDateInToday(selectedDate)
            ? Date.now
            : calendar.date(bySettingHour: 12, minute: 0, second: 0, of: selectedDate) ?? selectedDate
        add(NutritionEntry(kind: .drink, title: kind.rawValue, detail: "", amountMilliliters: milliliters, date: date))
    }

    private func delete(_ entry: NutritionEntry) {
        guard entry.kind == .drink, entry.title == DrinkKind.water.rawValue else { return }
        Task {
            do {
                try await health.deleteSenseWaterEntry(entry)
                removeLocally(entry)
            } catch {
                healthSyncMessage = SenseLanguage.text("Der Wasser-Eintrag konnte nicht aus Apple Health gelöscht werden.")
            }
        }
    }

    private func removeLocally(_ entry: NutritionEntry) {
        withAnimation(reduceMotion ? nil : .snappy(duration: 0.24)) {
            entries.removeAll { $0.id == entry.id }
        }
        WidgetWaterInbox.remove(ids: Set([entry.id]))
        NutritionStore.save(entries)
    }

    @MainActor
    private func syncHealthWaterEntries(for date: Date) async {
        do {
            let healthEntries = try await health.senseWaterEntries(on: date)
            guard !healthEntries.isEmpty else { return }
            var combined = NutritionStore.load()
            let ids = Set(healthEntries.map(\.id))
            combined.removeAll { ids.contains($0.id) }
            combined.append(contentsOf: healthEntries)
            combined.sort { $0.date > $1.date }
            entries = combined
            NutritionStore.save(combined)
        } catch {
            // Health read access may be disabled; keep the local diary usable.
        }
    }

    @MainActor
    private func syncWidgetWaterEntries() async {
        let widgetEntries = WidgetWaterInbox.load()
        guard !widgetEntries.isEmpty else { return }

        let updatedEntries = NutritionStore.load()
        withAnimation(reduceMotion ? nil : .snappy(duration: 0.24)) {
            entries = updatedEntries
        }
        NutritionStore.save(updatedEntries)

        for widgetEntry in widgetEntries {
            var entry = NutritionEntry(
                kind: .drink,
                title: DrinkKind.water.rawValue,
                detail: "",
                amountMilliliters: widgetEntry.amountMilliliters,
                date: widgetEntry.date
            )
            entry.id = widgetEntry.id
            try? await health.saveWaterEntry(entry)
        }
    }
}

private struct NutritionEntryRow: View {
    let entry: NutritionEntry

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: entry.kind == .meal ? "fork.knife" : drinkSymbol)
                .foregroundStyle(entry.kind == .meal ? Color.secondary : Color.cyan)
                .frame(width: 26)
            VStack(alignment: .leading, spacing: 3) {
            Text(entry.kind == .drink ? SenseLanguage.text(entry.title) : entry.title).font(.body.weight(.medium))
                HStack(spacing: 6) {
                    if !entry.detail.isEmpty { Text(entry.detail) }
                    Text(SenseLanguage.time(entry.date))
                }
                .font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            if let amount = entry.amountMilliliters {
                Text("\(amount) ml").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
            }
        }
    }

    private var drinkSymbol: String {
        DrinkKind.allCases.first(where: { $0.rawValue == entry.title })?.symbol ?? "drop.fill"
    }
}

private struct HealthFoodEntryRow: View {
    let food: HealthFoodEntry

    private var nutritionSummary: String {
        var values: [String] = []
        if let energy = food.energyKilocalories {
            values.append("\(energy.formatted(.number.precision(.fractionLength(0)).locale(SenseLanguage.locale))) kcal")
        }
        if let carbohydrates = food.carbohydratesGrams {
            values.append("\(carbohydrates.formatted(.number.precision(.fractionLength(0...1)).locale(SenseLanguage.locale))) g \(SenseLanguage.text("Kohlenhydrate"))")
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
            Image(systemName: "fork.knife")
                .foregroundStyle(SensePalette.accent)
                .frame(width: 24)
                .padding(.top, 2)
            VStack(alignment: .leading, spacing: 4) {
                Text(food.name).font(.body.weight(.medium))
                Text(nutritionSummary.isEmpty ? SenseLanguage.time(food.date) : "\(SenseLanguage.time(food.date)) · \(nutritionSummary)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }
}

private struct DrinkEntryForm: View {
    @Environment(\.dismiss) private var dismiss
    @State private var milliliters = 250
    @State private var date: Date
    @State private var isShowingSettings = false
    let onSave: (NutritionEntry) -> Void

    init(initialDate: Date, onSave: @escaping (NutritionEntry) -> Void) {
        _date = State(initialValue: initialDate)
        self.onSave = onSave
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                HStack {
                    Text("Wasser eintragen").font(.headline)
                    Spacer()
                    SettingsGlassButton { isShowingSettings = true }
                    TeslaIconButton(symbol: "xmark", label: "Schließen") { dismiss() }
                }
                .padding(.horizontal, 20).padding(.vertical, 10)
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        VStack(spacing: 12) {
                            TeslaAdjuster(title: "Menge", value: $milliliters, range: 50...2_000, step: 50) { "\($0) ml" }
                            Rectangle().fill(SensePalette.edge).frame(height: 1)
                            DatePicker("Zeitpunkt", selection: $date, in: ...Date.now, displayedComponents: [.date, .hourAndMinute])
                        }
                        .padding(16).healthPanel()
                    }
                    .padding(20).frame(maxWidth: 680).frame(maxWidth: .infinity)
                }
                HStack(spacing: 12) {
                    Button("Abbrechen") { dismiss() }.buttonStyle(.teslaSecondary)
                    Button("Sichern") {
                        onSave(NutritionEntry(kind: .drink, title: DrinkKind.water.rawValue, detail: "", amountMilliliters: milliliters, date: date))
                        dismiss()
                    }
                    .buttonStyle(.teslaPrimary)
                }
                .padding(16)
            }
            .background { TodayNatureBackdrop() }
            .settingsSheet(isPresented: $isShowingSettings)
                    #if os(iOS)
                    .toolbar(.hidden, for: .navigationBar)
                    #endif
        }
    }
}
