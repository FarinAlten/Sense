import FoundationModels
import Observation
import SwiftUI

private struct HealthChatMessage: Identifiable {
    enum Role { case assistant, user }
    let id = UUID()
    let role: Role
    let text: String
    var contextDetails: [String] = []
    var contextSummary: String?
}

@MainActor
@Observable
private final class HealthChatModel {
    private(set) var messages: [HealthChatMessage] = [
        HealthChatMessage(role: .assistant, text: "Frag mich zu Schlaf, Bewegung, Training, Essen oder Trinken. Ich nutze deine verfügbaren Apple-Health-Daten und deine Einträge.")
    ]
    private(set) var isSending = false
    private(set) var isLoadingContext = false
    private(set) var activeContextDetails: [String] = []
    private(set) var unavailableMessage: String?
    private var session: LanguageModelSession?
    private var sessionLanguageCode: String?

    private var welcomeMessage: String {
        SenseLanguage.text("Frag mich zu Schlaf, Bewegung, Training, Essen oder Trinken. Ich nutze deine verfügbaren Apple-Health-Daten und deine Einträge.")
    }

    init() {
        messages = [HealthChatMessage(role: .assistant, text: SenseLanguage.text("Frag mich zu Schlaf, Bewegung, Training, Essen oder Trinken. Ich nutze deine verfügbaren Apple-Health-Daten und deine Einträge."))]
        if case .unavailable(let reason) = SystemLanguageModel.default.availability {
            switch reason {
            case .deviceNotEligible:
                unavailableMessage = SenseLanguage.text("Die lokalen KI-Modelle sind auf diesem iPhone nicht verfügbar.")
            case .appleIntelligenceNotEnabled:
                unavailableMessage = SenseLanguage.text("Aktiviere die lokalen KI-Modelle in den iPhone-Einstellungen, um den Gesundheitschat zu nutzen.")
            case .modelNotReady:
                unavailableMessage = SenseLanguage.text("Das lokale KI-Modell ist noch nicht bereit. Versuche es später erneut.")
            @unknown default:
                unavailableMessage = SenseLanguage.text("Die lokalen KI-Modelle sind derzeit nicht verfügbar.")
            }
        }
    }

    func send(_ text: String, feeling: String, health: HealthSnapshot, nutritionContext: String, calendarContext: String) async {
        let question = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !question.isEmpty, !isSending, unavailableMessage == nil else { return }

        messages.append(HealthChatMessage(role: .user, text: question))
        isLoadingContext = true
        await Task.yield()
        let context = Self.healthContext(health, feeling: feeling, question: question)
        let timeContext = Self.timeContext(at: .now)
        let details = Self.contextDetails(health, feeling: feeling, nutrition: nutritionContext,
                                         calendar: calendarContext, question: question)
        activeContextDetails = details
        let nutrition = Self.questionNeedsNutrition(question) ? nutritionContext : ""
        let calendarFacts = Self.questionNeedsCalendar(question) ? calendarContext : ""
        let prompt = "Aktueller Zeitpunkt und Tagesphase: \(timeContext)\nGesundheitskontext:\n\(context)\n\(nutrition)\n\(calendarFacts)\n\nFrage der Person:\n\(question)\n\nBeantworte die Frage anhand des Kontexts. Nutze Termine nur zur praktischen Tages- und Schlafplanung. Sage ausdrücklich, wenn die Daten keine sichere Aussage erlauben."
        isLoadingContext = false
        isSending = true
        defer { isSending = false }

        do {
            if session == nil || sessionLanguageCode != SenseLanguage.selectedCode {
                let outputLanguage = SenseLanguage.languageName
                session = LanguageModelSession(instructions: "You are Sense, a calm, friendly health and reflection assistant. Reply in \(outputLanguage), clearly and concisely. Use only the supplied Apple Health data, workout entries, food diary entries, and check-in. Diary entries are manual and may be incomplete: missing meals do not mean nothing was eaten, and missing workouts do not mean no workout happened. Do not estimate calories or nutrients. State clearly when a value is missing. Never invent measurements or diagnose. Account for time of day: steps, activity, and fluid are in-progress totals during the day and must not be judged as too low or missed before 8 p.m. No personal step goal is available, so never judge steps as insufficient or sufficient. Give a useful outlook in the morning. Compare fluid only with the user’s own goal and without pressure. For medical concerns, recommend a qualified professional; do not give medication or treatment instructions.")
                sessionLanguageCode = SenseLanguage.selectedCode
            }

            let response = try await session?.respond(to: prompt)
            let answer = response?.content.trimmingCharacters(in: .whitespacesAndNewlines)
            if let answer, !answer.isEmpty {
                messages.append(HealthChatMessage(role: .assistant, text: answer, contextDetails: details,
                                                  contextSummary: SenseLanguage.text("Greift auf Gesundheitsdaten zu")))
            } else {
                messages.append(HealthChatMessage(role: .assistant, text: SenseLanguage.text("Dazu kann ich mit den verfügbaren Daten gerade nichts Verlässliches sagen."), contextDetails: details,
                                                  contextSummary: SenseLanguage.text("Greift auf Gesundheitsdaten zu")))
            }
        } catch {
            messages.append(HealthChatMessage(role: .assistant, text: SenseLanguage.text("Ich konnte gerade keine Antwort erstellen. Bitte versuche es noch einmal."), contextDetails: details,
                                              contextSummary: SenseLanguage.text("Greift auf Gesundheitsdaten zu")))
        }
    }

    func startNewConversation() {
        session = nil
        sessionLanguageCode = nil
        messages = [HealthChatMessage(role: .assistant, text: welcomeMessage)]
    }

    func clearConversation() {
        session = nil
        sessionLanguageCode = nil
        messages = []
        activeContextDetails = []
    }

    static func historyMetrics(for question: String) -> Set<HealthMetric> {
        guard questionNeedsTrend(question) else { return [] }
        let selected = topics(for: question)
        var metrics = Set<HealthMetric>()
        if selected.contains(.sleep) { metrics.insert(.sleep) }
        if selected.contains(.activity) { metrics.formUnion([.steps, .walkingDistance, .activeEnergy, .exercise, .stand, .flights]) }
        if selected.contains(.heart) { metrics.formUnion([.hrv, .restingHeartRate, .heartRate, .walkingHeartRate, .oxygenSaturation]) }
        return metrics
    }

    private static func contextDetails(_ health: HealthSnapshot, feeling: String, nutrition: String,
                                       calendar: String, question: String) -> [String] {
        let topics = topics(for: question)
        var details: [String] = []
        let needsSleepHistory = Self.questionNeedsTrend(question)
        if topics.contains(.sleep) {
            if health.sleepHours != nil { details.append("Schlafdauer der letzten Nacht") }
            if needsSleepHistory && !(health.history[.sleep] ?? []).isEmpty { details.append("Schlafverlauf der letzten 7 Tage") }
            if topics.contains(.recovery) && health.hrvMilliseconds != nil { details.append("HRV als Erholungswert") }
            if topics.contains(.recovery) && health.restingHeartRate != nil { details.append("Ruhepuls als Erholungswert") }
        }
        if topics.contains(.activity) {
            if health.steps != nil { details.append("Schritte heute") }
            if health.walkingDistanceMeters != nil { details.append("Geh- und Laufstrecke heute") }
            if health.activeEnergyKilocalories != nil { details.append("Aktive Energie heute") }
            if health.exerciseMinutes != nil { details.append("Bewegungsminuten heute") }
            if health.standHours != nil { details.append("Stehzeit heute") }
            if health.flights != nil { details.append("Treppen heute") }
            if Self.questionNeedsTrend(question), !(health.history[.steps] ?? []).isEmpty {
                details.append("Schrittverlauf der letzten 7 Tage")
            }
        }
        if topics.contains(.workouts), !health.workouts.isEmpty { details.append("Trainingseinträge der letzten 14 Tage") }
        if topics.contains(.heart) {
            if health.hrvMilliseconds != nil { details.append("HRV") }
            if health.restingHeartRate != nil { details.append("Ruhepuls") }
            if health.heartRate != nil { details.append("Herzfrequenz") }
            if health.walkingHeartRate != nil { details.append("Gehpuls") }
            if health.oxygenSaturation != nil { details.append("Blutsauerstoff") }
        }
        if topics.contains(.nutrition) {
            if nutrition.contains("Notierte Getränke:") || nutrition.contains("Heute keine Getränke") {
                details.append("Manuell protokollierte Getränke und Tagesziel")
            }
            if nutrition.contains("Notierte Mahlzeiten:") || nutrition.contains("Heute keine Mahlzeiten") {
                details.append("Notierte Mahlzeiten (gegebenenfalls unvollständig)")
            }
        }
        if Self.questionNeedsCalendar(question), !calendar.isEmpty { details.append("Anstehende Kalendertermine und Schlafplanung") }
        if topics.contains(.feeling) { details.append("Dein Check-in: \(feeling)") }
        return details.isEmpty ? ["Keine passenden freigegebenen Messwerte verfügbar"] : details
    }

    private enum Topic: Hashable { case sleep, activity, workouts, heart, recovery, nutrition, calendar, feeling }

    private static func topics(for question: String) -> Set<Topic> {
        let q = question.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: SenseLanguage.locale)
        var result = Set<Topic>()
        if ["schlaf", "geschlafen", "schlafen", "bett", "nacht", "muede", "mude", "sleep", "slept", "sleeping", "bedtime", "nuit", "sommeil", "dormi", "sueno", "dormir", "descanso"].contains(where: q.contains) { result.insert(.sleep) }
        if ["erholt", "erholung", "regeneration", "hrv", "ruhepuls", "recovery", "resting heart", "recuperation", "recuperacion"].contains(where: q.contains) { result.insert(.recovery); result.insert(.sleep) }
        if ["schritt", "beweg", "aktiv", "spazier", "gegangen", "strecke", "energie", "stehen", "step", "walk", "activity", "move", "paso", "caminar", "actividad", "marche", "activite"].contains(where: q.contains) { result.insert(.activity) }
        if ["training", "workout", "sport", "laufen", "schwimm", "gym", "uebung", "ubung", "exercise", "run", "swim", "entrenamiento", "ejercicio", "course", "natation"].contains(where: q.contains) { result.insert(.workouts); result.insert(.activity) }
        if ["puls", "herz", "hrv", "blutdruck", "sauerstoff", "vital", "heart", "pulse", "blood pressure", "corazon", "pulso", "coeur", "pouls"].contains(where: q.contains) { result.insert(.heart) }
        if ["essen", "gegessen", "mahlzeit", "kalorie", "naehr", "nahr", "trink", "wasser", "getraenk", "getrank", "food", "ate", "meal", "nutrition", "drink", "water", "comida", "alimento", "beber", "agua", "manger", "repas", "boire", "eau"].contains(where: q.contains) { result.insert(.nutrition) }
        if ["termin", "kalender", "meeting", "morgen", "aufstehen", "wecker", "bettzeit", "calendar", "appointment", "tomorrow", "agenda", "cita", "calendario", "demain", "rendez-vous", "agenda"].contains(where: q.contains) { result.insert(.calendar) }
        if ["gefuehl", "fuehle", "fuehl", "stimmung", "check-in", "checkin", "feel", "mood", "sentir", "sentimiento", "ressenti", "humeur"].contains(where: q.contains) { result.insert(.feeling) }
        if result.isEmpty { result.formUnion([.sleep, .activity, .workouts, .heart, .feeling]) }
        return result
    }

    private static func questionNeedsNutrition(_ question: String) -> Bool { topics(for: question).contains(.nutrition) }
    private static func questionNeedsCalendar(_ question: String) -> Bool {
        let q = question.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: SenseLanguage.locale)
        return ["termin", "kalender", "meeting", "morgen", "aufstehen", "wecker", "bettzeit", "ins bett", "schlafplan", "schlafen gehen", "calendar", "appointment", "tomorrow", "wake up", "bedtime", "demain", "agenda", "cita", "calendario"]
            .contains(where: q.contains)
    }
    private static func questionNeedsTrend(_ question: String) -> Bool {
        let q = question.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: SenseLanguage.locale)
        return ["trend", "verlauf", "vergleich", "woche", "zuletzt", "entwicklung", "durchschnitt"].contains(where: q.contains)
    }

    private static func healthContext(_ health: HealthSnapshot, feeling: String, question: String) -> String {
        let selected = topics(for: question)
        var lines: [String] = []
        if selected.contains(.feeling) { lines.append("Check-in heute: \(feeling)") }
        var core: [(String, Double?, String)] = []
        if selected.contains(.sleep) {
            core += [("Schlaf letzte Nacht", health.sleepHours, "Std.")]
            if selected.contains(.recovery) {
                core += [("Herzfrequenzvariabilität", health.hrvMilliseconds, "ms"), ("Ruhepuls", health.restingHeartRate, "bpm")]
            }
        }
        if selected.contains(.heart) {
            core += [("Ruhepuls", health.restingHeartRate, "bpm"), ("Letzte Herzfrequenz", health.heartRate, "bpm"),
                     ("Gehpuls", health.walkingHeartRate, "bpm"), ("Blutsauerstoff", health.oxygenSaturation, "%"),
                     ("Herzfrequenzvariabilität", health.hrvMilliseconds, "ms")]
        }
        if selected.contains(.activity) {
            core += [("Schritte heute", health.steps, "Schritte"), ("Geh- und Laufstrecke heute", health.walkingDistanceMeters.map { $0 / 1000 }, "km"),
                     ("Aktive Energie heute", health.activeEnergyKilocalories, "kcal"), ("Trainingszeit heute", health.exerciseMinutes, "Min."),
                     ("Stehzeit heute", health.standHours, "Std."), ("Treppen heute", health.flights, "Stockwerke")]
        }
        lines += core.compactMap { name, value, unit in
            guard let value else { return nil }
            return name == "Schlaf letzte Nacht" ? "\(name): \(SenseLanguage.sleepDuration(value))" : "\(name): \(format(value)) \(unit)"
        }
        if selected.contains(.sleep) || selected.contains(.activity) || selected.contains(.heart) {
            let relevant: [HealthMetric] = (selected.contains(.sleep) && questionNeedsTrend(question) ? [.sleep] : []) +
                (selected.contains(.activity) && questionNeedsTrend(question) ? [.steps, .walkingDistance, .activeEnergy, .exercise, .stand, .flights] : []) +
                (selected.contains(.heart) && questionNeedsTrend(question) ? [.hrv, .restingHeartRate, .heartRate, .walkingHeartRate, .oxygenSaturation] : [])
            for metric in relevant {
                let points = (health.history[metric] ?? []).suffix(7)
                guard !points.isEmpty else { continue }
                let values = points.map { "\($0.date.formatted(.dateTime.day().month(.abbreviated).locale(SenseLanguage.locale))) \(format($0.value))" }
                lines.append("Verlauf \(metricName(metric)): \(values.joined(separator: ", "))")
            }
        }
        if selected.contains(.workouts) {
            let since = Calendar.current.date(byAdding: .day, value: -14, to: .now) ?? .distantPast
            let workouts = health.workouts.filter { $0.startDate >= since }.prefix(15).map { workout in
                "\(workout.startDate.formatted(.dateTime.day().month(.abbreviated).locale(SenseLanguage.locale))) · \(workout.name), \(format(workout.durationMinutes)) Min."
            }
            if !workouts.isEmpty { lines.append("Trainingseinträge der letzten 14 Tage: \(workouts.joined(separator: "; "))") }
        }
        if lines.isEmpty { lines.append("Für dieses Thema sind aktuell keine freigegebenen Messwerte verfügbar.") }
        return lines.joined(separator: "\n")
    }

    private static func timeContext(at date: Date) -> String {
        let hour = Calendar.current.component(.hour, from: date)
        let phase: String
        switch hour {
        case 5..<11: phase = "Morgen"
        case 11..<17: phase = "Mittag"
        case 17..<22: phase = "Abend"
        default: phase = "Nacht"
        }
        let guidance = (hour >= 5 && hour < 20)
            ? "Der Tag läuft: niedrige Schritt-, Bewegungs- oder Trink-Zwischenstände nicht als Mangel bewerten. Ein persönliches Schrittziel liegt nicht vor."
            : (hour < 5
                ? "Der neue Tag hat gerade begonnen; keine Tagesziele als verfehlt bezeichnen."
                : "Ordne Tageswerte nur anhand der vorhandenen Einträge und des persönlichen Ziels ein.")
        return "\(SenseLanguage.time(date)), \(phase). \(guidance)"
    }

    private static func metricName(_ metric: HealthMetric) -> String {
        switch metric {
        case .sleep: "Schlaf"
        case .hrv: "HRV"
        case .restingHeartRate: "Ruhepuls"
        case .heartRate: "Herzfrequenz"
        case .walkingHeartRate: "Gehpuls"
        case .oxygenSaturation: "Blutsauerstoff"
        case .steps: "Schritte"
        case .walkingDistance: "Geh- und Laufstrecke"
        case .activeEnergy: "Aktive Energie"
        case .exercise: "Trainingszeit"
        case .stand: "Stehzeit"
        case .flights: "Treppen"
        case .mindfulness: "Achtsamkeit"
        case .bodyMass: "Körpergewicht"
        case .bodyFat: "Körperfett"
        case .height: "Körpergröße"
        }
    }

    private static func format(_ value: Double) -> String {
        value.formatted(.number.locale(SenseLanguage.locale).precision(.fractionLength(0...1)))
    }
}

struct HealthChatView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(HealthAccessManager.self) private var health
    @Environment(CalendarAccessManager.self) private var calendar
    @AppStorage("healthy.senseAIEnabled") private var senseAIEnabled = true
    @AppStorage("healthy.calendarContextEnabled") private var calendarContextEnabled = false
    @AppStorage("healthy.sleepGoalHours") private var sleepGoalHours = 8.0
    @AppStorage("healthy.wakeLeadMinutes") private var wakeLeadMinutes = 120
    @AppStorage("healthy.dailyFluidGoalML") private var dailyFluidGoalMilliliters = 2_000
    @State private var conversation = HealthChatModel()
    @State private var draft = ""
    @State private var isPreparingContext = true
    @State private var isShowingSettings = false
    @FocusState private var isInputFocused: Bool

    let initialFeeling: String

    private var effectiveFluidGoalMilliliters: Int {
        let movingMinutes = HydrationGoal.movingMinutes(for: .now, snapshot: health.snapshot)
        return HydrationGoal.dailyTarget(baseMilliliters: dailyFluidGoalMilliliters, movingMinutes: movingMinutes)
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Button { dismiss() } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 16, weight: .semibold))
                        .frame(width: 44, height: 44)
                        .contentShape(Circle())
                }
                .buttonStyle(.sensePress)
                .foregroundStyle(SensePalette.accent)
                .glassEffect(.regular.interactive(true), in: Circle())
                .accessibilityLabel(SenseLanguage.text("Zurück"))
                VStack(alignment: .leading, spacing: 2) {
                    Text("Sense AI").font(.headline)
                }
                Spacer()
                SettingsGlassButton { isShowingSettings = true }
            }
            .padding(.horizontal, 18).padding(.vertical, 10)
            .background(.ultraThinMaterial)
            .overlay(alignment: .bottom) {
                Rectangle()
                    .fill(.ultraThinMaterial)
                    .frame(height: 24)
                    .mask {
                        LinearGradient(
                            colors: [.black, .clear],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    }
                    .offset(y: 24)
                    .allowsHitTesting(false)
            }
            conversationView
        }
        .background {
            TodayNatureBackdrop()
                .ignoresSafeArea()
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { composer }
        #if os(iOS)
        .toolbar(.hidden, for: .navigationBar)
        #endif
        .settingsSheet(isPresented: $isShowingSettings)
        .onDisappear { conversation.clearConversation() }
        .task {
            await health.refresh()
            await health.refreshCatalog()
            if calendarContextEnabled { await calendar.refresh() }
            isPreparingContext = false
        }
    }

    private var conversationView: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 12) {
                    if !senseAIEnabled {
                        ContentUnavailableView("Sense AI ist ausgeschaltet", systemImage: "sparkles",
                                               description: Text("Aktiviere Sense AI in den Einstellungen, um den Gesundheitschat zu verwenden."))
                            .padding(.top, 30)
                    } else if let unavailableMessage = conversation.unavailableMessage {
                        ContentUnavailableView("Sense AI nicht verfügbar", systemImage: "sparkles",
                                               description: Text(unavailableMessage))
                            .padding(.top, 30)
                    }

                    if senseAIEnabled {
                        ForEach(conversation.messages) { message in
                            ChatBubble(message: message)
                                .id(message.id)
                                .transition(.asymmetric(
                                    insertion: .opacity.combined(with: .move(edge: .bottom)),
                                    removal: .opacity
                                ))
                        }
                    }

                    if conversation.isLoadingContext || conversation.isSending {
                        ChatProgressStatus(details: conversation.activeContextDetails,
                                           isGenerating: conversation.isSending)
                            .id("chat-progress")
                    }
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 20)
                .frame(maxWidth: 640)
                .frame(maxWidth: .infinity)
            }
            .defaultScrollAnchor(.bottom)
            .scrollEdgeEffectStyle(.soft, for: .top)
            .scrollEdgeEffectStyle(.soft, for: .bottom)
            .simultaneousGesture(
                DragGesture(minimumDistance: 12)
                    .onChanged { value in
                        if value.translation.height < -8, isInputFocused {
                            isInputFocused = false
                        }
                    }
            )
            .onChange(of: conversation.messages.count) { _, _ in
                guard let lastMessage = conversation.messages.last else { return }
                withAnimation(reduceMotion ? nil : .smooth(duration: 0.25)) { proxy.scrollTo(lastMessage.id, anchor: .bottom) }
            }
            .animation(reduceMotion ? nil : .snappy(duration: 0.32), value: conversation.messages.count)
        }
    }

    private var composer: some View {
        HStack(alignment: .bottom, spacing: 9) {
            TextField("Nachricht", text: $draft, axis: .vertical)
                .lineLimit(1...5)
                .focused($isInputFocused)
                .submitLabel(.send)
                .onSubmit { sendDraft() }
                .disabled(!senseAIEnabled || isPreparingContext || conversation.unavailableMessage != nil || conversation.isSending)
                .padding(.leading, 13)
                .padding(.vertical, 10)

            Button(action: sendDraft) {
                Image(systemName: "arrow.up")
                    .font(.body.weight(.bold))
            }
            .buttonStyle(.teslaCircle)
            .disabled(!senseAIEnabled || isPreparingContext || draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || conversation.isSending || conversation.unavailableMessage != nil)
            .accessibilityLabel("Nachricht senden")
        }
        .padding(.leading, 4)
        .padding(.trailing, 5)
        .padding(.vertical, 4)
        .frame(maxWidth: 640)
        .frame(maxWidth: .infinity)
        .glassEffect(.regular.interactive(true), in: Capsule())
        .padding(.horizontal, 16)
        .padding(.top, 9)
        .padding(.bottom, 10)
        .background { Rectangle().fill(.ultraThinMaterial).ignoresSafeArea(edges: .bottom) }
        .overlay(alignment: .top) {
            Rectangle()
                .fill(.ultraThinMaterial)
                .frame(height: 26)
                .mask {
                    LinearGradient(
                        colors: [.clear, .black],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                }
                .offset(y: -26)
                .allowsHitTesting(false)
        }
    }

    private func sendDraft() {
        let message = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard senseAIEnabled, !message.isEmpty else { return }
        draft = ""
        Task {
            let historyMetrics = HealthChatModel.historyMetrics(for: message)
            if !historyMetrics.isEmpty {
                await health.refreshMetricHistories(for: historyMetrics)
            }
            let calendarFacts = calendarContextEnabled ? calendar.context(targetSleepHours: sleepGoalHours, wakeLeadMinutes: wakeLeadMinutes) : ""
            let nutritionFacts = NutritionStore.dailyContext(targetMilliliters: effectiveFluidGoalMilliliters)
            await conversation.send(message, feeling: initialFeeling, health: health.snapshot,
                                    nutritionContext: nutritionFacts, calendarContext: calendarFacts)
        }
    }
}

private struct ChatBubble: View {
    let message: HealthChatMessage
    @State private var isShowingContext = false

    private var isUser: Bool { message.role == .user }

    var body: some View {
        VStack(alignment: isUser ? .trailing : .leading, spacing: 8) {
            HStack {
                if isUser { Spacer(minLength: 42) }
                Text(message.text)
                    .font(.body)
                    .foregroundStyle(.primary)
                    .lineSpacing(3)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 15)
                    .padding(.vertical, 12)
                    .frame(maxWidth: isUser ? 390 : 500, alignment: .leading)
                    .glassEffect(
                        .regular.tint(SensePalette.accent.opacity(isUser ? 0.34 : 0.14)),
                        in: ChatBubbleShape(isOutgoing: isUser)
                    )
                if !isUser { Spacer(minLength: 42) }
            }
            if !isUser && !message.contextDetails.isEmpty {
                DisclosureGroup(isExpanded: $isShowingContext) {
                    VStack(alignment: .leading, spacing: 7) {
                        ForEach(message.contextDetails, id: \.self) { item in
                            Label(item, systemImage: "checkmark.circle")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    .padding(.top, 7)
                } label: {
                    Label(message.contextSummary ?? SenseLanguage.text("Greift auf Gesundheitsdaten zu"), systemImage: "waveform.path.ecg")
                        .font(.caption.weight(.medium)).foregroundStyle(SensePalette.accent)
                }
                .tint(.secondary)
                .frame(maxWidth: 310, alignment: .leading)
                .padding(.top, 3)
            }
        }
        .frame(maxWidth: .infinity, alignment: isUser ? .trailing : .leading)
    }
}

private struct ChatProgressStatus: View {
    let details: [String]
    let isGenerating: Bool
    @State private var isExpanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            DisclosureGroup(isExpanded: $isExpanded) {
                VStack(alignment: .leading, spacing: 7) {
                    ForEach(details, id: \.self) { detail in
                        Label(detail, systemImage: "checkmark.circle")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                .padding(.top, 6)
            } label: {
                Label("Greift auf Gesundheitsdaten zu", systemImage: "waveform.path.ecg")
                    .font(.caption.weight(.medium)).foregroundStyle(SensePalette.accent)
            }
            .tint(.secondary)

            if isGenerating {
                BouncingChatDots()
                    .frame(width: 46, height: 30)
                    .glassEffect(.regular.tint(SensePalette.accent.opacity(0.12)), in: Capsule())
                    .accessibilityLabel(SenseLanguage.text("Antwort wird generiert"))
            }
        }
        .frame(maxWidth: 320, alignment: .leading)
        .padding(12)
        .glassEffect(
            .regular.tint(SensePalette.accent.opacity(0.10)),
            in: RoundedRectangle(cornerRadius: 18, style: .continuous)
        )
    }
}

private struct BouncingChatDots: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isAnimating = false

    var body: some View {
        HStack(spacing: 4) {
            ForEach(0..<3, id: \.self) { index in
                Circle()
                    .fill(SensePalette.accent)
                    .frame(width: 5, height: 5)
                    .offset(y: reduceMotion ? 0 : (isAnimating ? -4 : 2))
                    .animation(reduceMotion ? nil : .easeInOut(duration: 0.42).repeatForever().delay(Double(index) * 0.12), value: isAnimating)
            }
        }
        .frame(height: 12)
        .onAppear { isAnimating = !reduceMotion }
        .accessibilityHidden(true)
    }
}

private struct ChatBubbleShape: Shape {
    let isOutgoing: Bool

    func path(in rect: CGRect) -> Path {
        UnevenRoundedRectangle(
            topLeadingRadius: 20,
            bottomLeadingRadius: isOutgoing ? 20 : 5,
            bottomTrailingRadius: isOutgoing ? 5 : 20,
            topTrailingRadius: 20,
            style: .continuous
        ).path(in: rect)
    }
}
