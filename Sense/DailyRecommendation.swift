import Foundation
import FoundationModels
import SwiftUI

struct DailyRecommendation: View {
    @Environment(HealthAccessManager.self) private var health
    @Environment(CalendarAccessManager.self) private var calendar
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme
    @AppStorage("healthy.senseAIEnabled") private var senseAIEnabled = true
    @AppStorage(SenseLanguage.preferenceKey) private var appLanguage = "system"
    @AppStorage("healthy.calendarContextEnabled") private var calendarContextEnabled = false
    @AppStorage("healthy.sleepGoalHours") private var sleepGoalHours = 8.0
    @AppStorage("healthy.wakeLeadMinutes") private var wakeLeadMinutes = 120
    @AppStorage("healthy.dailyFluidGoalML") private var dailyFluidGoalMilliliters = 2_000
    let selectedFeeling: Int
    let isActive: Bool

    @State private var summary = ""
    @State private var summaryGeneratedAt: Date?
    @State private var isGenerating = true
    @State private var usesSenseAI = false
    @State private var hasAppeared = false
    @State private var summaryIsVisible = false
    @State private var isShowingChat = false
    @State private var generationTask: Task<Void, Never>?
    @State private var generationVersion = 0

    private var accent: Color { SensePalette.accent }
    private let feelingTitles = ["Erschöpft", "Müde", "Neutral", "Okay", "Sehr gut"]
    private var visualAccent: Color { accent }

    private var feelingTitle: String { SenseLanguage.text(feelingTitles[min(max(selectedFeeling, 0), feelingTitles.count - 1)]) }
    private var effectiveFluidGoalMilliliters: Int {
        let movingMinutes = HydrationGoal.movingMinutes(for: .now, snapshot: health.snapshot)
        return HydrationGoal.dailyTarget(baseMilliliters: dailyFluidGoalMilliliters, movingMinutes: movingMinutes)
    }

    var body: some View {
        Button { isShowingChat = true } label: {
            if colorScheme == .light {
                summaryContent.senseGlassCard(cornerRadius: 20)
            } else {
                summaryContent.healthCard()
            }
        }
        .buttonStyle(.sensePress)
        .sheet(isPresented: $isShowingChat) {
            HealthChatView(initialFeeling: feelingTitle)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
                .presentationCornerRadius(30)
                .presentationBackground(.clear)
        }
        .task(id: isActive) {
            guard isActive else { return }
            await health.refresh()
            if calendarContextEnabled { await calendar.refresh() }
            hasAppeared = true
            launchGeneration()
        }
        .task(id: summaryGeneratedAt) {
            guard senseAIEnabled, let summaryGeneratedAt else { return }
            let delay = max(0, summaryGeneratedAt.addingTimeInterval(3 * 60 * 60).timeIntervalSinceNow)
            do {
                try await Task.sleep(for: .seconds(delay))
            } catch {
                return
            }
            guard !Task.isCancelled, hasAppeared else { return }
            launchGeneration()
        }
        .onChange(of: selectedFeeling) { _, _ in if hasAppeared { launchGeneration() } }
        .onChange(of: health.snapshot.lastUpdated) { _, _ in if hasAppeared { launchGeneration() } }
        .onChange(of: senseAIEnabled) { _, _ in if hasAppeared { launchGeneration() } }
        .onChange(of: appLanguage) { _, _ in if hasAppeared { launchGeneration() } }
        .onDisappear { generationTask?.cancel() }
        .animation(reduceMotion ? nil : .snappy(duration: 0.32), value: isGenerating)
    }

    private var summaryContent: some View {
        VStack(alignment: .leading, spacing: 15) {
            HStack(spacing: 10) {
                Image(systemName: colorScheme == .light ? "leaf.fill" : "sparkles")
                    .font(.body.weight(.medium))
                    .foregroundStyle(visualAccent)
                    .frame(width: 34, height: 34)
                    .background(colorScheme == .light ? Color.white.opacity(0.38) : accent.opacity(0.10), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                    .contentTransition(.symbolEffect(.replace))
                VStack(alignment: .leading, spacing: 2) {
                    Text("Tagesübersicht")
                        .font(.headline)
                }
                Spacer(minLength: 4)
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }

            if isGenerating { generationStatus.transition(.opacity) }

            Text(isGenerating ? "Dein Tag wird eingeordnet …" : summary)
                .font(.body)
                .foregroundStyle(.primary)
                .lineSpacing(4)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .opacity(isGenerating || summaryIsVisible ? 1 : 0)

        }
    }

    private var generationStatus: some View {
        ProgressView()
            .controlSize(.small)
            .tint(visualAccent)
            .accessibilityLabel("Sense AI erstellt eine Zusammenfassung")
    }

    private func launchGeneration() {
        generationTask?.cancel()
        generationVersion += 1
        let version = generationVersion
        generationTask = Task { @MainActor in
            await loadOrGenerateSummary(version: version)
        }
    }

    private func loadOrGenerateSummary(version: Int) async {
        if !senseAIEnabled {
            guard !Task.isCancelled, version == generationVersion else { return }
            SummaryCache.clear()
            await showSummary(fallbackSummary(), generatedAt: .now, usesAI: false, animateText: false)
            return
        }

        if let cached = SummaryCache.load(), cached.isFresh, cached.languageCode == SenseLanguage.selectedCode {
            guard !Task.isCancelled, version == generationVersion else { return }
            await showSummary(cached.summary, generatedAt: cached.generatedAt,
                              usesAI: cached.usedSenseAI, animateText: false)
            return
        }

        await generateSummary(version: version)
    }

    private func generateSummary(version: Int) async {
        withAnimation(reduceMotion ? nil : .snappy(duration: 0.28)) { isGenerating = true }
        let facts = healthFacts()
        let generated: String

        if senseAIEnabled, case .available = SystemLanguageModel.default.availability {
            usesSenseAI = true
            do {
                let responseLanguage = SenseLanguage.languageName
                let session = LanguageModelSession(instructions: "You are Sense, a thoughtful health and reflection app. Write a friendly daily summary in \(responseLanguage), no more than two sentences. Use only the supplied HealthKit values, workout and food diary entries. Never invent information or diagnose. Missing or incomplete manual entries do not mean the person did not eat, drink, or exercise. Do not estimate calories or nutrients. Account for time of day: steps, activity, and drinks are in-progress totals. Before 8 p.m., never call them too low or a missed goal; in the morning, give a useful outlook for the day. No personal step goal is available, so never judge steps as insufficient or sufficient. Compare fluid only with the user's own goal and without pressure.")
                let calendarFacts = calendarContextEnabled ? calendar.context(targetSleepHours: sleepGoalHours, wakeLeadMinutes: wakeLeadMinutes) : ""
                let response = try await session.respond(to: "Today's subjective feeling: \(feelingTitle). \(facts) \(calendarFacts) Use calendar events only for practical sleep planning. Summarize the day in no more than two sentences.")
                generated = response.content.trimmingCharacters(in: .whitespacesAndNewlines)
            } catch {
                usesSenseAI = false
                generated = fallbackSummary()
            }
        } else {
            usesSenseAI = false
            generated = fallbackSummary()
        }

        guard !Task.isCancelled, version == generationVersion else { return }
        let entry = SummaryCache.Entry(summary: generated, generatedAt: .now, feeling: feelingTitle,
                                       usedSenseAI: usesSenseAI, languageCode: SenseLanguage.selectedCode,
                                       formatVersion: 2)
        SummaryCache.save(entry)
        await showSummary(generated, generatedAt: entry.generatedAt, usesAI: usesSenseAI, animateText: true)
    }

    private func showSummary(_ text: String, generatedAt: Date, usesAI: Bool, animateText: Bool) async {
        summaryIsVisible = false
        summary = text
        summaryGeneratedAt = generatedAt
        usesSenseAI = usesAI
        withAnimation(reduceMotion ? nil : .snappy(duration: 0.32)) { isGenerating = false }
        guard animateText else {
            summaryIsVisible = true
            return
        }
        guard !Task.isCancelled else { return }
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.24)) {
            summaryIsVisible = true
        }
    }

    private func healthFacts() -> String {
        let now = Date.now
        let hour = Calendar.current.component(.hour, from: now)
        let dayPhase: String
        switch hour {
        case 5..<11: dayPhase = "Morgen"
        case 11..<17: dayPhase = "Mittag"
        case 17..<22: dayPhase = "Abend"
        default: dayPhase = "Nacht"
        }
        let values: [(String, Double?, String)] = [
            ("Schlaf letzte Nacht", health.snapshot.sleepHours, "Std."),
            ("HRV letzte Messung", health.snapshot.hrvMilliseconds, "ms"),
            ("Ruhepuls", health.snapshot.restingHeartRate, "bpm"),
            ("Schritte heute", health.snapshot.steps, "Schritte"),
            ("Bewegung", health.snapshot.exerciseMinutes, "Min."),
            ("Aktive Energie", health.snapshot.activeEnergyKilocalories, "kcal")
        ]
        let healthValues = values.compactMap { name, value, unit in
            guard let value else { return nil }
            if name == "Schlaf letzte Nacht" {
                return "\(name): \(SenseLanguage.sleepDuration(value))"
            }
            return "\(name): \(value.formatted(.number.precision(.fractionLength(0...1)))) \(unit)"
        }.joined(separator: "; ").ifEmpty("keine freigegebenen Messwerte vorhanden")
        let recentStart = Calendar.current.date(byAdding: .day, value: -7, to: now) ?? .distantPast
        let recentWorkouts = health.snapshot.workouts.filter { $0.startDate >= recentStart }
        let workoutFacts: String
        if recentWorkouts.isEmpty {
            workoutFacts = "In Apple Health sind in den letzten sieben Tagen keine Trainingseinträge verfügbar. Das beweist nicht, dass kein Training stattgefunden hat."
        } else {
            workoutFacts = "Trainingseinträge der letzten sieben Tage: " + recentWorkouts.prefix(5).map { workout in
                let day = Calendar.current.isDateInToday(workout.startDate)
                    ? "heute"
                    : workout.startDate.formatted(.dateTime.weekday(.abbreviated).locale(SenseLanguage.locale))
                return "\(day): \(workout.name), \(workout.durationMinutes.formatted(.number.precision(.fractionLength(0)))) Min."
            }.joined(separator: "; ")
        }
        let timeFacts = "Aktuelle Uhrzeit: \(SenseLanguage.time(now)); Tagesphase: \(dayPhase). Tageswerte sind Zwischenstände. Vor 20 Uhr Schritte, Bewegung und Trinkmenge nicht als Defizit bewerten. Ein persönliches Schrittziel liegt nicht vor."
        let nutritionFacts = NutritionStore.dailyContext(targetMilliliters: effectiveFluidGoalMilliliters, at: now)
        return "\(timeFacts) Apple-Health-Werte: \(healthValues). \(workoutFacts). \(nutritionFacts)"
    }

    private func fallbackSummary() -> String {
        if SenseLanguage.selectedCode == "es" || SenseLanguage.selectedCode == "fr" {
            let spanish = SenseLanguage.selectedCode == "es"
            var highlights: [String] = []
            if let sleep = health.snapshot.sleepHours {
                let hours = sleep.formatted(.number.locale(SenseLanguage.locale).precision(.fractionLength(0...1)))
                highlights.append(spanish ? "Sueño: \(hours) h" : "Sommeil : \(hours) h")
            }
            let workouts = health.snapshot.workouts.filter { Calendar.current.isDateInToday($0.startDate) }
            if let workout = workouts.first {
                let duration = workout.durationMinutes.formatted(.number.locale(SenseLanguage.locale).precision(.fractionLength(0)))
                highlights.append(spanish ? "Entrenamiento: \(workout.name), \(duration) min" : "Entraînement : \(workout.name), \(duration) min")
            }
            if let steps = health.snapshot.steps {
                let count = steps.formatted(.number.locale(SenseLanguage.locale).precision(.fractionLength(0)))
                let beforeEvening = Calendar.current.component(.hour, from: .now) < 20
                let label = spanish
                    ? (beforeEvening ? "Pasos hasta ahora" : "Pasos de hoy")
                    : (beforeEvening ? "Pas jusqu’ici" : "Pas aujourd’hui")
                highlights.append("\(label) : \(count)")
            }
            guard !highlights.isEmpty else {
                return spanish
                    ? "Hoy te sientes \(feelingTitle.lowercased()). Aún no hay datos de sueño, entrenamiento o alimentación para el resumen."
                    : "Vous vous sentez \(feelingTitle.lowercased()) aujourd’hui. Aucune donnée de sommeil, d’entraînement ou d’alimentation n’est encore disponible."
            }
            return spanish
                ? "Hoy te sientes \(feelingTitle.lowercased()). Datos de hoy: \(highlights.joined(separator: " · "))."
                : "Vous vous sentez \(feelingTitle.lowercased()) aujourd’hui. Données du jour : \(highlights.joined(separator: " · "))."
        }
        if SenseLanguage.selectedCode == "en" {
            var highlights: [String] = []
            if let sleep = health.snapshot.sleepHours {
                highlights.append("Sleep \(sleep.formatted(.number.locale(SenseLanguage.locale).precision(.fractionLength(0...1)))) hr")
            }
            let workouts = health.snapshot.workouts.filter { Calendar.current.isDateInToday($0.startDate) }
            if let workout = workouts.first {
                highlights.append("Workout: \(workout.name), \(workout.durationMinutes.formatted(.number.precision(.fractionLength(0)))) min")
            }
            if let steps = health.snapshot.steps {
                let label = Calendar.current.component(.hour, from: .now) < 20 ? "Steps so far" : "Steps today"
                highlights.append("\(label): \(steps.formatted(.number.locale(SenseLanguage.locale).precision(.fractionLength(0))))")
            }
            highlights += NutritionStore.dailySummaryFacts(targetMilliliters: effectiveFluidGoalMilliliters).map { fact in
                if fact.hasPrefix("Essen notiert: ") {
                    return "Food logged: " + fact.replacingOccurrences(of: "Essen notiert: ", with: "")
                }
                if fact.hasPrefix("Getränke: ") {
                    return "Drinks: " + fact.replacingOccurrences(of: "Getränke: ", with: "")
                        .replacingOccurrences(of: " ml von ", with: " ml of ")
                        .replacingOccurrences(of: " ml Ziel", with: " ml goal")
                }
                return fact
            }
            guard !highlights.isEmpty else {
                return "You feel \(feelingTitle.lowercased()) today. There are no sleep, workout, or food entries available for a daily summary yet."
            }
            return "You feel \(feelingTitle.lowercased()) today. Recorded today: \(highlights.joined(separator: " · "))."
        }
        var highlights: [String] = []
        if let sleep = health.snapshot.sleepHours {
            highlights.append("Schlaf \(sleep.formatted(.number.locale(SenseLanguage.locale).precision(.fractionLength(0...1)))) \(SenseLanguage.text("Std."))")
        }
        let todaysWorkouts = health.snapshot.workouts.filter { Calendar.current.isDateInToday($0.startDate) }
        if let workout = todaysWorkouts.first {
            highlights.append("Training: \(workout.name), \(workout.durationMinutes.formatted(.number.precision(.fractionLength(0)))) Min.")
        }
        highlights += NutritionStore.dailySummaryFacts(targetMilliliters: effectiveFluidGoalMilliliters)
        if let steps = health.snapshot.steps {
            let stepLabel = Calendar.current.component(.hour, from: .now) < 20 ? "Schritte bisher" : "Schritte heute"
            highlights.append("\(stepLabel): \(steps.formatted(.number.locale(SenseLanguage.locale).precision(.fractionLength(0))))")
        }
        guard !highlights.isEmpty else {
            return "Du fühlst dich heute \(feelingTitle.lowercased()). Für die Tagesübersicht sind noch keine Schlaf-, Trainings- oder Ernährungseinträge verfügbar."
        }
        return "Du fühlst dich heute \(feelingTitle.lowercased()). Heute erfasst: \(highlights.joined(separator: " · "))."
    }
}

#Preview("Tagesübersicht · Hell") {
    DailyRecommendation(selectedFeeling: 2, isActive: false)
        .padding()
        .environment(HealthAccessManager.shared)
        .environment(CalendarAccessManager.shared)
        .preferredColorScheme(.light)
}

#Preview("Tagesübersicht · Dunkel") {
    DailyRecommendation(selectedFeeling: 2, isActive: false)
        .padding()
        .environment(HealthAccessManager.shared)
        .environment(CalendarAccessManager.shared)
        .preferredColorScheme(.dark)
}

@MainActor
private enum SummaryCache {
    struct Entry: Codable {
        let summary: String
        let generatedAt: Date
        let feeling: String
        let usedSenseAI: Bool
        let languageCode: String
        let formatVersion: Int?

        var isFresh: Bool {
            let age = Date.now.timeIntervalSince(generatedAt)
            return formatVersion == 2 && age >= 0 && age < 3 * 60 * 60
        }
    }

    private static var fileURL: URL? {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
            .appendingPathComponent("Sense", isDirectory: true)
            .appendingPathComponent("daily-summary.json")
    }

    static func load() -> Entry? {
        guard let fileURL, let data = try? Data(contentsOf: fileURL) else { return nil }
        return try? JSONDecoder().decode(Entry.self, from: data)
    }

    static func save(_ entry: Entry) {
        guard let fileURL else { return }
        do {
            try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            let data = try JSONEncoder().encode(entry)
            try data.write(to: fileURL, options: .atomic)
            try FileManager.default.setAttributes([.protectionKey: FileProtectionType.complete], ofItemAtPath: fileURL.path)
        } catch {
            // The summary remains available for this session if protected storage is unavailable.
        }
    }

    static func clear() {
        guard let fileURL else { return }
        try? FileManager.default.removeItem(at: fileURL)
    }
}

private extension String {
    func ifEmpty(_ fallback: String) -> String { isEmpty ? fallback : self }
}
