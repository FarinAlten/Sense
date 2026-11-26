import SwiftUI
import UIKit
import UserNotifications
import AlarmKit

struct SleepPlanNight: Identifiable {
    let date: Date
    let bedtime: Date
    let wakeTime: Date
    let sleepOpportunityHours: Double
    let eventTitle: String?
    let recoveryExtensionMinutes: Int

    var id: Date { date }
    var bedtimeHasPassed: Bool { bedtime <= .now }
}

enum SleepPlanBuilder {
    static func makePlan(
        sleepHistory: [HealthSamplePoint],
        events: [CalendarEventContext],
        usesCalendar: Bool,
        sleepGoalHours: Double,
        wakeLeadMinutes: Int,
        defaultWakeMinutes: Int,
        from now: Date = .now,
        nights: Int = 7
    ) -> [SleepPlanNight] {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: now)
        let recentStart = calendar.date(byAdding: .day, value: -6, to: today) ?? today
        let recentNights = sleepHistory.filter { $0.date >= recentStart && $0.date <= today }
        let averageSleep = recentNights.isEmpty
            ? nil
            : recentNights.reduce(0) { $0 + $1.value } / Double(recentNights.count)
        let needsRecoveryOpportunity = averageSleep.map { $0 < sleepGoalHours - 0.25 } ?? false

        guard let todayMorningEnd = calendar.date(byAdding: .hour, value: 12, to: today),
              let tomorrow = calendar.date(byAdding: .day, value: 1, to: today)
        else { return [] }
        let todayEvent = usesCalendar
            ? events.filter { $0.start >= today && $0.start < todayMorningEnd }.min { $0.start < $1.start }
            : nil
        let todayWake = todayEvent.flatMap {
            calendar.date(byAdding: .minute, value: -wakeLeadMinutes, to: $0.start)
        } ?? calendar.date(
            bySettingHour: defaultWakeMinutes / 60,
            minute: defaultWakeMinutes % 60,
            second: 0,
            of: today
        ) ?? today
        let firstWakeDate = todayWake > now ? today : tomorrow

        return (0..<max(0, nights)).compactMap { offset in
            guard let morningDate = calendar.date(byAdding: .day, value: offset, to: firstWakeDate),
                  let nightDate = calendar.date(byAdding: .day, value: -1, to: morningDate),
                  let morningEnd = calendar.date(byAdding: .hour, value: 12, to: morningDate)
            else { return nil }

            let morningEvent = usesCalendar
                ? events.filter { $0.start >= morningDate && $0.start < morningEnd }.min { $0.start < $1.start }
                : nil

            let wakeTime: Date
            if let morningEvent {
                wakeTime = calendar.date(byAdding: .minute, value: -wakeLeadMinutes, to: morningEvent.start) ?? morningEvent.start
            } else {
                wakeTime = calendar.date(
                    bySettingHour: defaultWakeMinutes / 60,
                    minute: defaultWakeMinutes % 60,
                    second: 0,
                    of: morningDate
                ) ?? morningDate
            }

            let baseBedtime = calendar.date(byAdding: .minute, value: -(Int(sleepGoalHours * 60) + 15), to: wakeTime) ?? wakeTime
            let recoveryExtension = needsRecoveryOpportunity && offset < 3 && baseBedtime > now ? 30 : 0
            let opportunity = sleepGoalHours + Double(recoveryExtension) / 60
            let inBedMinutes = Int(opportunity * 60) + 15
            let bedtime = calendar.date(byAdding: .minute, value: -inBedMinutes, to: wakeTime) ?? wakeTime

            return SleepPlanNight(
                date: nightDate,
                bedtime: bedtime,
                wakeTime: wakeTime,
                sleepOpportunityHours: opportunity,
                eventTitle: morningEvent?.title,
                recoveryExtensionMinutes: recoveryExtension
            )
        }
    }
}

struct SleepAlarmActivationResult {
    let alarmCount: Int
    let bedtimeReminderCount: Int
    let nextWakeTime: Date?
}

nonisolated struct SenseAlarmMetadata: AlarmMetadata { }

@MainActor
enum SleepAlarmService {
    private static let planIDsKey = "healthy.alarmKitPlanIDs"
    private static let demoIDKey = "healthy.alarmKitDemoID"
    private static let bedtimeNotificationPrefix = "healthy.sleep-plan-bedtime."
    private static let legacyWakeNotificationPrefix = "healthy.sleep-plan-wake."
    private static let legacyDemoNotificationID = "healthy.sleep-plan-demo"
    private static let alarmManager = AlarmManager.shared

    static func scheduleDemoAlarm() async throws -> UUID {
        try await requestAlarmAuthorization()
        await cancelDemoAlarm()
        let id = UUID()
        UserDefaults.standard.set(id.uuidString, forKey: demoIDKey)
        do {
            try await scheduleAlarm(id: id, at: Date.now.addingTimeInterval(10), titleKey: "Wecker-Demo")
        } catch {
            UserDefaults.standard.removeObject(forKey: demoIDKey)
            throw error
        }
        return id
    }

    static func cancelDemoAlarm() async {
        guard let idString = UserDefaults.standard.string(forKey: demoIDKey),
              let id = UUID(uuidString: idString)
        else { return }
        cancelAlarm(id: id)
        UserDefaults.standard.removeObject(forKey: demoIDKey)
    }

    static func demoAlarmID() -> UUID? {
        guard let value = UserDefaults.standard.string(forKey: demoIDKey) else { return nil }
        return UUID(uuidString: value)
    }

    static func planAlarmIDs() -> Set<UUID> { Set(loadPlanIDs()) }

    static func clearDemoAlarmID() {
        UserDefaults.standard.removeObject(forKey: demoIDKey)
    }

    static func activate(plan: [SleepPlanNight], bedtimeReminders: Bool) async throws -> SleepAlarmActivationResult {
        let wakeNights = plan.filter { $0.wakeTime > .now }
        guard let nextNight = wakeNights.first else { throw SleepAlarmError.noFutureAlarms }
        try await requestAlarmAuthorization()

        await removeLegacyWakeNotifications()
        cancelPlanAlarms()
        var newIDs: [UUID] = []
        do {
            for night in wakeNights {
                let id = UUID()
                try await scheduleAlarm(id: id, at: night.wakeTime, titleKey: "Zeit zum Aufstehen")
                newIDs.append(id)
            }
        } catch AlarmManager.AlarmError.maximumLimitReached {
            newIDs.forEach { cancelAlarm(id: $0) }
            UserDefaults.standard.removeObject(forKey: planIDsKey)
            UserDefaults.standard.set(false, forKey: "healthy.sleepPlanActive")
            throw SleepAlarmError.alarmLimitReached
        } catch {
            newIDs.forEach { cancelAlarm(id: $0) }
            UserDefaults.standard.removeObject(forKey: planIDsKey)
            UserDefaults.standard.set(false, forKey: "healthy.sleepPlanActive")
            throw SleepAlarmError.schedulingFailed
        }

        savePlanIDs(newIDs)
        UserDefaults.standard.set(true, forKey: "healthy.sleepPlanActive")
        await removeBedtimeNotifications()
        let reminderCount = bedtimeReminders ? await scheduleBedtimeNotifications(for: plan) : 0
        return SleepAlarmActivationResult(
            alarmCount: newIDs.count,
            bedtimeReminderCount: reminderCount,
            nextWakeTime: nextNight.wakeTime
        )
    }

    static func deactivate() async {
        cancelPlanAlarms()
        await removeLegacyWakeNotifications()
        await removeBedtimeNotifications()
        UserDefaults.standard.set(false, forKey: "healthy.sleepPlanActive")
    }

    static func removeLegacyWakeNotifications() async {
        let center = UNUserNotificationCenter.current()
        let oldIdentifiers = await center.pendingNotificationRequests()
            .filter { $0.identifier.hasPrefix(legacyWakeNotificationPrefix) || $0.identifier == legacyDemoNotificationID }
            .map(\.identifier)
        center.removePendingNotificationRequests(withIdentifiers: oldIdentifiers)
        let deliveredIdentifiers = await center.deliveredNotifications()
            .map(\.request.identifier)
            .filter { $0.hasPrefix(legacyWakeNotificationPrefix) || $0 == legacyDemoNotificationID }
        center.removeDeliveredNotifications(withIdentifiers: deliveredIdentifiers)
    }

    static func currentAlarms() -> [Alarm] {
        (try? alarmManager.alarms) ?? []
    }

    static func scheduledAlarmCount() -> Int {
        let planIDs = Set(loadPlanIDs())
        return currentAlarms().filter { planIDs.contains($0.id) }.count
    }

    private static func requestAlarmAuthorization() async throws {
        var state = alarmManager.authorizationState
        if state == .notDetermined {
            do {
                state = try await alarmManager.requestAuthorization()
            } catch {
                throw SleepAlarmError.permissionDenied
            }
        }
        guard state == .authorized else { throw SleepAlarmError.permissionDenied }
    }

    private static func scheduleAlarm(id: UUID, at date: Date, titleKey: String) async throws {
        let localizedTitle = LocalizedStringResource(stringLiteral: SenseLanguage.text(titleKey))
        let alert = AlarmPresentation.Alert(title: localizedTitle)
        let attributes = AlarmAttributes(
            presentation: AlarmPresentation(alert: alert),
            metadata: SenseAlarmMetadata(),
            tintColor: SensePalette.accent
        )
        let configuration = AlarmManager.AlarmConfiguration.alarm(
            schedule: .fixed(date),
            attributes: attributes
        )
        _ = try await alarmManager.schedule(id: id, configuration: configuration)
    }

    private static func loadPlanIDs() -> [UUID] {
        (UserDefaults.standard.string(forKey: planIDsKey) ?? "")
            .split(separator: ",")
            .compactMap { UUID(uuidString: String($0)) }
    }

    private static func savePlanIDs(_ ids: [UUID]) {
        UserDefaults.standard.set(ids.map(\.uuidString).joined(separator: ","), forKey: planIDsKey)
    }

    private static func cancelPlanAlarms() {
        loadPlanIDs().forEach(cancelAlarm)
        UserDefaults.standard.removeObject(forKey: planIDsKey)
    }

    private static func cancelAlarm(id: UUID) {
        if currentAlarms().first(where: { $0.id == id })?.state == .alerting {
            try? alarmManager.stop(id: id)
            return
        }
        do {
            try alarmManager.cancel(id: id)
        } catch {
            try? alarmManager.stop(id: id)
        }
    }

    private static func scheduleBedtimeNotifications(for plan: [SleepPlanNight]) async -> Int {
        let center = UNUserNotificationCenter.current()
        do {
            let currentSettings = await center.notificationSettings()
            let allowed: Bool
            if currentSettings.authorizationStatus == .notDetermined {
                allowed = try await center.requestAuthorization(options: [.alert, .sound])
            } else {
                allowed = currentSettings.authorizationStatus == .authorized || currentSettings.authorizationStatus == .provisional
            }
            guard allowed else { return 0 }

            var count = 0
            for night in plan {
                let reminderDate = night.bedtime.addingTimeInterval(-30 * 60)
                guard reminderDate > .now else { continue }
                let components = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: reminderDate)
                let content = UNMutableNotificationContent()
                content.title = SenseLanguage.text("Zeit, zur Ruhe zu kommen")
                content.body = "\(SenseLanguage.text("Dein Schlafplan empfiehlt, heute gegen")) \(SenseLanguage.time(night.bedtime)) \(SenseLanguage.text("ins Bett zu gehen."))"
                content.sound = .default
                let identifier = "\(bedtimeNotificationPrefix)\(Int(night.date.timeIntervalSince1970))"
                let request = UNNotificationRequest(
                    identifier: identifier,
                    content: content,
                    trigger: UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
                )
                try await center.add(request)
                count += 1
            }
            return count
        } catch {
            return 0
        }
    }

    private static func removeBedtimeNotifications() async {
        let center = UNUserNotificationCenter.current()
        let pendingIDs = await center.pendingNotificationRequests()
            .filter { $0.identifier.hasPrefix(bedtimeNotificationPrefix) }
            .map(\.identifier)
        center.removePendingNotificationRequests(withIdentifiers: pendingIDs)
        let deliveredIDs = await center.deliveredNotifications()
            .map(\.request.identifier)
            .filter { $0.hasPrefix(bedtimeNotificationPrefix) }
        center.removeDeliveredNotifications(withIdentifiers: deliveredIDs)
    }
}

private enum SleepAlarmError: LocalizedError {
    case permissionDenied
    case schedulingFailed
    case noFutureAlarms
    case alarmLimitReached

    var errorDescription: String? {
        switch self {
        case .permissionDenied: SenseLanguage.text("Erlaube Sense den Zugriff auf Wecker in den iPhone-Einstellungen.")
        case .schedulingFailed: SenseLanguage.text("Der Wecker konnte nicht gestellt werden. Bitte versuche es erneut.")
        case .noFutureAlarms: SenseLanguage.text("Für diesen Plan gibt es keine zukünftigen Weckzeiten.")
        case .alarmLimitReached: SenseLanguage.text("Es konnten nicht alle Wecker gestellt werden. Entferne einige Wecker und versuche es erneut.")
        }
    }
}

struct SleepPlanCard: View {
    @Environment(HealthAccessManager.self) private var health
    @Environment(CalendarAccessManager.self) private var calendar
    @AppStorage("healthy.calendarContextEnabled") private var calendarEnabled = false
    @AppStorage("healthy.sleepGoalHours") private var sleepGoalHours = 8.0
    @AppStorage("healthy.wakeLeadMinutes") private var wakeLeadMinutes = 120
    @AppStorage("healthy.defaultWakeTimeMinutes") private var defaultWakeMinutes = 450
    @State private var isShowingPlan = false

    private var plan: [SleepPlanNight] {
        SleepPlanBuilder.makePlan(
            sleepHistory: health.snapshot.history[.sleep] ?? [],
            events: calendar.events,
            usesCalendar: calendarEnabled,
            sleepGoalHours: sleepGoalHours,
            wakeLeadMinutes: wakeLeadMinutes,
            defaultWakeMinutes: defaultWakeMinutes
        )
    }

    var body: some View {
        if let nextNight = plan.first {
            Button { isShowingPlan = true } label: {
                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        Label("Schlafplan", systemImage: "bed.double.fill")
                            .font(.headline)
                            .foregroundStyle(.primary)
                        Spacer()
                        Text("7 Nächte")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.secondary)
                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.tertiary)
                    }

                    HStack(alignment: .firstTextBaseline, spacing: 22) {
                        planTime(nextNight.bedtimeHasPassed ? "Bettzeit" : "Heute ins Bett", time: nextNight.bedtime, symbol: "moon")
                        let wakeDay = Calendar.current.startOfDay(for: nextNight.wakeTime)
                        let today = Calendar.current.startOfDay(for: .now)
                        planTime(wakeDay == today ? "Heute aufstehen" : "Morgen aufstehen", time: nextNight.wakeTime, symbol: "sunrise")
                    }

                    if nextNight.bedtimeHasPassed {
                        Text("Die empfohlene Bettzeit ist vorbei. Der Wecker berücksichtigt weiterhin deinen nächsten Termin.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    HStack(spacing: 6) {
                        Text("\(nextNight.sleepOpportunityHours.formatted(.number.locale(SenseLanguage.locale).precision(.fractionLength(1)))) \(SenseLanguage.text("Std.")) \(SenseLanguage.text("Schlafgelegenheit"))")
                        if nextNight.recoveryExtensionMinutes > 0 {
                            Text("· +\(nextNight.recoveryExtensionMinutes) \(SenseLanguage.text("Min.")) \(SenseLanguage.text("Erholung"))")
                        }
                    }
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .healthCard()
                .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .buttonStyle(.plain)
            .sheet(isPresented: $isShowingPlan) {
                SleepPlanView()
                    .presentationDetents([.large])
                    .presentationDragIndicator(.visible)
            }
            .task(id: calendarEnabled) {
                if calendarEnabled { await calendar.refresh() }
            }
        }
    }

    private func planTime(_ title: String, time: Date, symbol: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Label(title, systemImage: symbol)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(SenseLanguage.time(time))
                .font(.system(.title3, weight: .medium))
                .monospacedDigit()
                .foregroundStyle(.primary)
        }
    }
}

private struct SleepPlanView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(HealthAccessManager.self) private var health
    @Environment(CalendarAccessManager.self) private var calendar

    @AppStorage("healthy.calendarContextEnabled") private var calendarEnabled = false
    @AppStorage("healthy.sleepGoalHours") private var sleepGoalHours = 8.0
    @AppStorage("healthy.wakeLeadMinutes") private var wakeLeadMinutes = 120
    @AppStorage("healthy.defaultWakeTimeMinutes") private var defaultWakeMinutes = 450
    @AppStorage("healthy.sleepBedtimeReminderEnabled") private var bedtimeRemindersEnabled = true
    @AppStorage("healthy.sleepPlanActive") private var sleepPlanActive = false

    @State private var isScheduling = false
    @State private var showingError = false
    @State private var errorMessage = ""
    @State private var statusMessage: String?
    @State private var trackedAlarmCount = 0
    @State private var isDemoAlarmScheduled = false
    @State private var isDemoAlarmRinging = false

    private var plan: [SleepPlanNight] {
        SleepPlanBuilder.makePlan(
            sleepHistory: health.snapshot.history[.sleep] ?? [],
            events: calendar.events,
            usesCalendar: calendarEnabled,
            sleepGoalHours: sleepGoalHours,
            wakeLeadMinutes: wakeLeadMinutes,
            defaultWakeMinutes: defaultWakeMinutes
        )
    }

    private var recentSleepAverage: Double? {
        let today = Calendar.current.startOfDay(for: .now)
        let start = Calendar.current.date(byAdding: .day, value: -6, to: today) ?? .distantPast
        let values = (health.snapshot.history[.sleep] ?? []).filter { $0.date >= start && $0.date <= today }
        guard !values.isEmpty else { return nil }
        return values.reduce(0) { $0 + $1.value } / Double(values.count)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack {
                    VStack(alignment: .leading, spacing: 5) {
                        Text("SCHLAF").font(.caption.weight(.semibold)).tracking(1.4).foregroundStyle(SensePalette.accent)
                        Text("Dein Wochenplan").font(.largeTitle.weight(.semibold))
                    }
                    Spacer()
                    TeslaIconButton(symbol: "xmark", label: "Schließen") { dismiss() }
                }

                summaryCard
                ForEach(plan) { night in nightRow(night) }

                TeslaToggleRow(
                    title: "30-Minuten-Erinnerung",
                    detail: "Vor deiner empfohlenen Bettzeit",
                    isOn: $bedtimeRemindersEnabled
                )
                .padding(16)
                .healthPanel()

                Button(action: activatePlan) {
                    HStack(spacing: 9) {
                        if isScheduling { ProgressView().tint(.white) }
                        Text(sleepPlanActive ? "Wecker aktualisieren" : "Plan übernehmen & Wecker stellen")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                    }
                }
                .buttonStyle(.teslaPrimary)
                .disabled(isScheduling || plan.isEmpty)

                Button(action: toggleDemoAlarm) {
                    Label {
                        Text(SenseLanguage.text(isDemoAlarmRinging ? "Testwecker stoppen" : (isDemoAlarmScheduled ? "Testwecker abbrechen" : "Wecker in 10 Sekunden testen")))
                            .frame(maxWidth: .infinity)
                    } icon: {
                        Image(systemName: isDemoAlarmRinging ? "stop.circle" : (isDemoAlarmScheduled ? "xmark.circle" : "bell.badge"))
                    }
                }
                .buttonStyle(.teslaSecondary)
                .disabled(isScheduling)

                if sleepPlanActive {
                    Button("Wecker deaktivieren", role: .destructive) { deactivatePlan() }
                        .font(.subheadline.weight(.medium))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                }

                if let statusMessage {
                    Text(statusMessage)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .center)
                }

                Text("Der Wecker wird direkt von iOS gestellt und klingelt auch bei gesperrtem iPhone. Bettzeiterinnerungen kommen als Mitteilungen.")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                    .frame(maxWidth: .infinity, alignment: .leading)

                Text("Der Plan ist eine Orientierung und nutzt die verfügbaren Schlafmessungen sowie deine Termine.")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                    .frame(maxWidth: .infinity, alignment: .center)
            }
            .padding(.horizontal, 20)
            .padding(.top, 18)
            .padding(.bottom, 32)
            .frame(maxWidth: 680)
            .frame(maxWidth: .infinity)
        }
        .background(SensePalette.background)
        .toolbar(.hidden, for: .navigationBar)
        .task {
            await health.refresh()
            if calendarEnabled { await calendar.refresh() }
            await SleepAlarmService.removeLegacyWakeNotifications()
            updateAlarmState(SleepAlarmService.currentAlarms())
            for await alarms in AlarmManager.shared.alarmUpdates {
                guard !Task.isCancelled else { break }
                updateAlarmState(alarms)
            }
        }
        .alert(SenseLanguage.text("Wecker konnte nicht gestellt werden"), isPresented: $showingError) {
            Button("Einstellungen öffnen") {
                guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
                UIApplication.shared.open(url)
            }
            Button("OK", role: .cancel) { }
        } message: {
            Text(SenseLanguage.text(errorMessage))
        }
    }

    private var summaryCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text("Schlafziel").font(.subheadline.weight(.medium)).foregroundStyle(.secondary)
                Spacer()
                Text("\(sleepGoalHours.formatted(.number.locale(SenseLanguage.locale).precision(.fractionLength(1)))) \(SenseLanguage.text("Std."))")
                    .font(.title3.weight(.semibold).monospacedDigit())
            }
            if let recentSleepAverage {
                Text("Ø \(recentSleepAverage.formatted(.number.locale(SenseLanguage.locale).precision(.fractionLength(1)))) \(SenseLanguage.text("Std. in den letzten Nächten"))")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } else {
                Text("Noch keine Schlafmessungen für einen persönlichen Rückblick.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(16)
        .healthPanel()
    }

    private func nightRow(_ night: SleepPlanNight) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(night.wakeTime.formatted(.dateTime.weekday(.wide).day().month(.abbreviated).locale(SenseLanguage.locale)))
                    .font(.headline)
                Spacer()
                if night.recoveryExtensionMinutes > 0 {
                    Text("+30 Min.")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(SensePalette.accent)
                }
            }
            HStack(alignment: .top, spacing: 16) {
                planTime("Ins Bett", time: night.bedtime, symbol: "moon")
                planTime("Aufstehen", time: night.wakeTime, symbol: "sunrise")
                Spacer(minLength: 0)
            }
            if let eventTitle = night.eventTitle {
                Label(eventTitle, systemImage: "calendar")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
            if night.bedtimeHasPassed {
                Text("Bettzeit bereits vorbei")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(15)
        .frame(maxWidth: .infinity, alignment: .leading)
        .healthPanel()
    }

    private func planTime(_ title: String, time: Date, symbol: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Label(title, systemImage: symbol).font(.caption).foregroundStyle(.secondary)
            Text(SenseLanguage.time(time))
                .font(.system(.title3, weight: .medium))
                .monospacedDigit()
        }
    }

    private func activatePlan() {
        guard !isScheduling else { return }
        isScheduling = true
        statusMessage = nil
        Task { @MainActor in
            defer { isScheduling = false }
            do {
                let result = try await SleepAlarmService.activate(plan: plan, bedtimeReminders: bedtimeRemindersEnabled)
                trackedAlarmCount = result.alarmCount
                sleepPlanActive = true
                if bedtimeRemindersEnabled && result.bedtimeReminderCount == 0 {
                    statusMessage = SenseLanguage.text("Schlafplan-Wecker gestellt. Bettzeiterinnerungen sind in den iPhone-Einstellungen nicht erlaubt.")
                } else {
                    statusMessage = SenseLanguage.text("Schlafplan-Wecker für die nächsten Nächte gestellt.")
                }
            } catch {
                errorMessage = error.localizedDescription
                showingError = true
            }
        }
    }

    private func toggleDemoAlarm() {
        if isDemoAlarmScheduled || isDemoAlarmRinging {
            let wasRinging = isDemoAlarmRinging
            Task { @MainActor in await SleepAlarmService.cancelDemoAlarm() }
            isDemoAlarmScheduled = false
            isDemoAlarmRinging = false
            statusMessage = SenseLanguage.text(wasRinging ? "Testwecker gestoppt." : "Testwecker abgebrochen.")
            return
        }

        Task { @MainActor in
            do {
                _ = try await SleepAlarmService.scheduleDemoAlarm()
                isDemoAlarmScheduled = true
                statusMessage = SenseLanguage.text("Testwecker klingelt in 10 Sekunden.")
            } catch {
                errorMessage = error.localizedDescription
                showingError = true
            }
        }
    }

    private func deactivatePlan() {
        Task { @MainActor in
            await SleepAlarmService.deactivate()
            trackedAlarmCount = 0
            sleepPlanActive = false
            statusMessage = "Weck- und Bettzeithinweise deaktiviert."
        }
    }

    private func updateAlarmState(_ alarms: [Alarm]) {
        let planIDs = SleepAlarmService.planAlarmIDs()
        trackedAlarmCount = alarms.filter { planIDs.contains($0.id) }.count
        sleepPlanActive = trackedAlarmCount > 0

        if let demoID = SleepAlarmService.demoAlarmID(), let alarm = alarms.first(where: { $0.id == demoID }) {
            isDemoAlarmScheduled = true
            isDemoAlarmRinging = alarm.state == .alerting
        } else {
            if isDemoAlarmRinging {
                statusMessage = SenseLanguage.text("Testwecker gestoppt.")
            }
            isDemoAlarmScheduled = false
            isDemoAlarmRinging = false
            SleepAlarmService.clearDemoAlarmID()
        }
    }
}
