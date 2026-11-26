import FoundationModels
import Observation
import SwiftUI

private struct HealthChatMessage: Identifiable {
    enum Role { case assistant, user }
    let id = UUID()
    let role: Role
    let text: String
}

@MainActor
@Observable
private final class HealthChatModel {
    private(set) var messages: [HealthChatMessage] = [
        HealthChatMessage(role: .assistant, text: "Frag mich zu Schlaf, Bewegung, Training, Essen oder Trinken. Ich nutze deine verfügbaren Apple-Health-Daten und deine Einträge.")
    ]
    private(set) var isSending = false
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
        isSending = true
        defer { isSending = false }

        do {
            if session == nil || sessionLanguageCode != SenseLanguage.selectedCode {
                let outputLanguage = SenseLanguage.languageName
                session = LanguageModelSession(instructions: "You are Sense, a calm, friendly health and reflection assistant. Reply in \(outputLanguage), clearly and concisely. Use only the supplied Apple Health data, workout entries, food diary entries, and check-in. Diary entries are manual and may be incomplete: missing meals do not mean nothing was eaten, and missing workouts do not mean no workout happened. Do not estimate calories or nutrients. State clearly when a value is missing. Never invent measurements or diagnose. Account for time of day: steps, activity, and fluid are in-progress totals during the day and must not be judged as too low or missed before 8 p.m. No personal step goal is available, so never judge steps as insufficient or sufficient. Give a useful outlook in the morning. Compare fluid only with the user’s own goal and without pressure. For medical concerns, recommend a qualified professional; do not give medication or treatment instructions.")
                sessionLanguageCode = SenseLanguage.selectedCode
            }

            let context = Self.healthContext(health, feeling: feeling)
            let timeContext = Self.timeContext(at: .now)
            let prompt = "Aktueller Zeitpunkt und Tagesphase: \(timeContext)\nGesundheits- und Trainingskontext:\n\(context)\n\(nutritionContext)\n\(calendarContext)\n\nFrage der Person:\n\(question)\n\nBeantworte die Frage anhand des Kontexts. Nutze Termine nur zur praktischen Tages- und Schlafplanung. Sage ausdrücklich, wenn die Daten keine sichere Aussage erlauben."
            let response = try await session?.respond(to: prompt)
            let answer = response?.content.trimmingCharacters(in: .whitespacesAndNewlines)
            if let answer, !answer.isEmpty {
                messages.append(HealthChatMessage(role: .assistant, text: answer))
            } else {
                messages.append(HealthChatMessage(role: .assistant, text: SenseLanguage.text("Dazu kann ich mit den verfügbaren Daten gerade nichts Verlässliches sagen.")))
            }
        } catch {
            messages.append(HealthChatMessage(role: .assistant, text: SenseLanguage.text("Ich konnte gerade keine Antwort erstellen. Bitte versuche es noch einmal.")))
        }
    }

    func startNewConversation() {
        session = nil
        sessionLanguageCode = nil
        messages = [HealthChatMessage(role: .assistant, text: welcomeMessage)]
    }

    private static func healthContext(_ health: HealthSnapshot, feeling: String) -> String {
        var lines = ["Check-in heute: \(feeling)"]
        let core: [(String, Double?, String)] = [
            ("Schlaf letzte Nacht", health.sleepHours, "Std."),
            ("Herzfrequenzvariabilität", health.hrvMilliseconds, "ms"),
            ("Ruhepuls", health.restingHeartRate, "bpm"),
            ("Letzte Herzfrequenz", health.heartRate, "bpm"),
            ("Gehpuls", health.walkingHeartRate, "bpm"),
            ("Blutsauerstoff", health.oxygenSaturation, "%"),
            ("Schritte heute", health.steps, "Schritte"),
            ("Geh- und Laufstrecke heute", health.walkingDistanceMeters.map { $0 / 1000 }, "km"),
            ("Aktive Energie heute", health.activeEnergyKilocalories, "kcal"),
            ("Trainingszeit heute", health.exerciseMinutes, "Min."),
            ("Stehzeit heute", health.standHours, "Std."),
            ("Treppen heute", health.flights, "Stockwerke"),
            ("Achtsamkeit heute", health.mindfulMinutes, "Min."),
            ("Körpergewicht letzte Messung", health.bodyMassKilograms, "kg"),
            ("Körperfett letzte Messung", health.bodyFatPercentage, "%"),
            ("Körpergröße", health.heightMeters.map { $0 * 100 }, "cm")
        ]
        lines += core.compactMap { name, value, unit in
            guard let value else { return nil }
            if name == "Schlaf letzte Nacht" {
                return "\(name): \(SenseLanguage.sleepDuration(value))"
            }
            return "\(name): \(format(value)) \(unit)"
        }

        let historyMetrics = HealthMetric.allCases
        for metric in historyMetrics {
            let points = (health.history[metric] ?? []).suffix(7)
            guard !points.isEmpty else { continue }
            let values = points.map { "\($0.date.formatted(.dateTime.day().month(.abbreviated).locale(SenseLanguage.locale))) \(format($0.value))" }
            lines.append("Verlauf \(metricName(metric)): \(values.joined(separator: ", "))")
        }

        let catalog = HealthCatalogMetric.all.compactMap { metric -> String? in
            let recent = (health.catalogHistory[metric.id] ?? []).suffix(7)
            guard !recent.isEmpty else { return nil }
            let values = recent.map { "\($0.date.formatted(.dateTime.day().month(.abbreviated).locale(SenseLanguage.locale))) \(format($0.value))" }
            return "\(metric.name) (\(metric.unitLabel)): \(values.joined(separator: ", "))"
        }
        lines += catalog

        let recentDate = Calendar.current.date(byAdding: .day, value: -14, to: .now) ?? .distantPast
        let workouts = health.workouts.filter { $0.startDate >= recentDate }.prefix(15).map { workout in
            var detail = "\(workout.startDate.formatted(.dateTime.day().month(.abbreviated).locale(SenseLanguage.locale))) · \(workout.name), \(format(workout.durationMinutes)) \(SenseLanguage.text("Min."))"
            if let distance = workout.distanceMeters { detail += ", \(format(distance / 1000)) km" }
            if let energy = workout.energyKilocalories { detail += ", \(format(energy)) kcal" }
            return detail
        }
        if !workouts.isEmpty { lines.append("Trainingseinträge der letzten 14 Tage: \(workouts.joined(separator: "; "))") }
        if lines.count == 1 { lines.append("Es liegen aktuell keine freigegebenen Messwerte aus Apple Health vor.") }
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
    @Environment(AppNavigationState.self) private var navigationState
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
    @State private var tabBarVisibilityID = UUID()
    @FocusState private var isInputFocused: Bool

    let initialFeeling: String

    private var effectiveFluidGoalMilliliters: Int {
        let movingMinutes = HydrationGoal.movingMinutes(for: .now, snapshot: health.snapshot)
        return HydrationGoal.dailyTarget(baseMilliliters: dailyFluidGoalMilliliters, movingMinutes: movingMinutes)
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                TeslaIconButton(symbol: "chevron.left", label: "Zurück") { dismiss() }
                VStack(alignment: .leading, spacing: 2) {
                    Text("Sense AI").font(.headline)
                    Text("Gesundheit im Gespräch")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                TeslaIconButton(symbol: "square.and.pencil", label: "Neuen Chat beginnen") { conversation.startNewConversation() }
                SettingsGlassButton { isShowingSettings = true }
            }
            .padding(.horizontal, 18).padding(.vertical, 10)
            Rectangle().fill(SensePalette.edge).frame(height: 1)
            conversationView
        }
        .background {
            SensePalette.background.ignoresSafeArea()
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { composer }
        .toolbar(.hidden, for: .navigationBar)
        .settingsSheet(isPresented: $isShowingSettings)
        .onAppear { navigationState.setChatScreen(tabBarVisibilityID, visible: true) }
        .onDisappear { navigationState.setChatScreen(tabBarVisibilityID, visible: false) }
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

                    if conversation.isSending {
                        HStack(spacing: 9) {
                            Image(systemName: "sparkles").foregroundStyle(.tint)
                            ProgressView().controlSize(.small)
                            Text("Schreibt …")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                        .padding(.horizontal, 13)
                        .padding(.vertical, 10)
                        .background(SensePalette.surface, in: ChatBubbleShape(isOutgoing: false))
                        .id("generating")
                    }
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 20)
                .frame(maxWidth: 640)
                .frame(maxWidth: .infinity)
            }
            .defaultScrollAnchor(.bottom)
            .onChange(of: conversation.messages.count) { _, _ in
                guard let lastMessage = conversation.messages.last else { return }
                withAnimation(.smooth(duration: 0.25)) { proxy.scrollTo(lastMessage.id, anchor: .bottom) }
            }
            .animation(.snappy(duration: 0.32), value: conversation.messages.count)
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
        .padding(.bottom, 8)
        .background(.clear)
    }

    private func sendDraft() {
        let message = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard senseAIEnabled, !message.isEmpty else { return }
        draft = ""
        Task {
            let calendarFacts = calendarContextEnabled ? calendar.context(targetSleepHours: sleepGoalHours, wakeLeadMinutes: wakeLeadMinutes) : ""
            let nutritionFacts = NutritionStore.dailyContext(targetMilliliters: effectiveFluidGoalMilliliters)
            await conversation.send(message, feeling: initialFeeling, health: health.snapshot,
                                    nutritionContext: nutritionFacts, calendarContext: calendarFacts)
        }
    }
}

private struct ChatBubble: View {
    let message: HealthChatMessage

    private var isUser: Bool { message.role == .user }

    var body: some View {
        HStack(alignment: .bottom, spacing: 7) {
            if isUser { Spacer(minLength: 44) }
            Text(message.text)
                .font(.body)
                .foregroundStyle(isUser ? Color.white : Color.primary)
                .lineSpacing(3)
                .textSelection(.enabled)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background {
                    ChatBubbleShape(isOutgoing: isUser)
                        .fill(isUser ? SensePalette.accent : SensePalette.surface)
                }
                .overlay {
                    if !isUser {
                        ChatBubbleShape(isOutgoing: false)
                            .stroke(SensePalette.edge.opacity(0.8), lineWidth: 1)
                    }
                }
            if !isUser { Spacer(minLength: 44) }
        }
        .frame(maxWidth: .infinity, alignment: isUser ? .trailing : .leading)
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
