import SwiftUI
#if os(iOS)
import UIKit
#endif
import UserNotifications
#if os(iOS) && canImport(AlarmKit)
import AlarmKit
#endif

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

enum SleepPlanPreferences {
    private static let wakeOverridesKey = "healthy.sleepPlanWakeTimeOverrides"
    private static let disabledNightsKey = "healthy.sleepPlanDisabledNights"

    static func dateKey(for date: Date) -> String {
        String(Int(Calendar.current.startOfDay(for: date).timeIntervalSince1970))
    }

    static func isAlarmEnabled(for night: SleepPlanNight) -> Bool {
        let disabled = Set(UserDefaults.standard.stringArray(forKey: disabledNightsKey) ?? [])
        return !disabled.contains(dateKey(for: night.date))
    }

    static func setAlarmEnabled(_ isEnabled: Bool, for night: SleepPlanNight) {
        let key = dateKey(for: night.date)
        var disabled = Set(UserDefaults.standard.stringArray(forKey: disabledNightsKey) ?? [])
        if isEnabled { disabled.remove(key) }
        else { disabled.insert(key) }
        UserDefaults.standard.set(Array(disabled), forKey: disabledNightsKey)
    }

    static func setWakeTime(_ wakeTime: Date, for night: SleepPlanNight) {
        let components = Calendar.current.dateComponents([.hour, .minute], from: wakeTime)
        let minutes = (components.hour ?? 7) * 60 + (components.minute ?? 0)
        var overrides = UserDefaults.standard.dictionary(forKey: wakeOverridesKey) as? [String: Int] ?? [:]
        overrides[dateKey(for: night.date)] = minutes
        UserDefaults.standard.set(overrides, forKey: wakeOverridesKey)
    }

    static func applyingOverrides(to plan: [SleepPlanNight]) -> [SleepPlanNight] {
        let overrides = UserDefaults.standard.dictionary(forKey: wakeOverridesKey) as? [String: Int] ?? [:]
        return plan.map { night in
            guard let minutes = overrides[dateKey(for: night.date)] else { return night }
            let calendar = Calendar.current
            let wakeTime = calendar.date(
                bySettingHour: minutes / 60,
                minute: minutes % 60,
                second: 0,
                of: night.wakeTime
            ) ?? night.wakeTime
            let shift = wakeTime.timeIntervalSince(night.wakeTime)
            let bedtime = night.bedtime.addingTimeInterval(shift)
            return SleepPlanNight(
                date: night.date,
                bedtime: bedtime,
                wakeTime: wakeTime,
                sleepOpportunityHours: night.sleepOpportunityHours,
                eventTitle: night.eventTitle,
                recoveryExtensionMinutes: night.recoveryExtensionMinutes
            )
        }
    }

    @MainActor
    static func setGlobalAlarmEnabled(
        _ isEnabled: Bool,
        health: HealthAccessManager,
        calendar: CalendarAccessManager,
        calendarEnabled: Bool,
        sleepGoalHours: Double,
        wakeLeadMinutes: Int,
        defaultWakeMinutes: Int,
        bedtimeReminders: Bool
    ) async throws -> Bool {
        guard isEnabled else {
            await SleepAlarmService.deactivate()
            return false
        }

        await health.refresh()
        await health.refreshMetricHistories(for: [.sleep])
        if calendarEnabled { await calendar.refresh() }
        let basePlan = SleepPlanBuilder.makePlan(
            sleepHistory: health.snapshot.history[.sleep] ?? [],
            events: calendar.events,
            usesCalendar: calendarEnabled,
            sleepGoalHours: sleepGoalHours,
            wakeLeadMinutes: wakeLeadMinutes,
            defaultWakeMinutes: defaultWakeMinutes
        )
        let activeNights = applyingOverrides(to: basePlan).filter(isAlarmEnabled(for:))
        guard !activeNights.isEmpty else {
            await SleepAlarmService.deactivate()
            return false
        }
        _ = try await SleepAlarmService.activate(plan: activeNights, bedtimeReminders: bedtimeReminders)
        return true
    }

    @MainActor
    static func refreshActiveAlarms(
        health: HealthAccessManager,
        calendar: CalendarAccessManager,
        calendarEnabled: Bool,
        sleepGoalHours: Double,
        wakeLeadMinutes: Int,
        defaultWakeMinutes: Int,
        bedtimeReminders: Bool
    ) async throws -> Bool {
        guard UserDefaults.standard.bool(forKey: "healthy.sleepPlanActive") else { return false }
        return try await setGlobalAlarmEnabled(
            true,
            health: health,
            calendar: calendar,
            calendarEnabled: calendarEnabled,
            sleepGoalHours: sleepGoalHours,
            wakeLeadMinutes: wakeLeadMinutes,
            defaultWakeMinutes: defaultWakeMinutes,
            bedtimeReminders: bedtimeReminders
        )
    }
}

struct SleepAlarmActivationResult {
    let alarmCount: Int
    let bedtimeReminderCount: Int
    let nextWakeTime: Date?
}

#if os(iOS) && canImport(AlarmKit)
nonisolated struct SenseAlarmMetadata: AlarmMetadata { }
#endif

@MainActor
enum SleepAlarmService {
    #if os(iOS) && canImport(AlarmKit)
    private static let planIDsKey = "healthy.alarmKitPlanIDs"
    private static let demoIDKey = "healthy.alarmKitDemoID"
    private static let alarmManager = AlarmManager.shared
    #endif
    private static let bedtimeNotificationPrefix = "healthy.sleep-plan-bedtime."
    private static let legacyWakeNotificationPrefix = "healthy.sleep-plan-wake."
    private static let legacyDemoNotificationID = "healthy.sleep-plan-demo"

    static func planAlarmIDs() -> Set<UUID> {
        #if os(iOS) && canImport(AlarmKit)
        Set(loadPlanIDs())
        #else
        []
        #endif
    }

    static func activate(plan: [SleepPlanNight], bedtimeReminders: Bool) async throws -> SleepAlarmActivationResult {
        #if os(iOS) && canImport(AlarmKit)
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
        #else
        throw SleepAlarmError.unsupported
        #endif
    }

    static func deactivate() async {
        #if os(iOS) && canImport(AlarmKit)
        cancelPlanAlarms()
        #endif
        await removeLegacyWakeNotifications()
        await removeBedtimeNotifications()
        UserDefaults.standard.set(false, forKey: "healthy.sleepPlanActive")
    }

    static func removeLegacyWakeNotifications() async {
        #if os(iOS) && canImport(AlarmKit)
        if let idString = UserDefaults.standard.string(forKey: demoIDKey),
           let id = UUID(uuidString: idString) {
            cancelAlarm(id: id)
        }
        UserDefaults.standard.removeObject(forKey: demoIDKey)
        #endif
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

    #if os(iOS) && canImport(AlarmKit)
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
    #else
    static func scheduledAlarmCount() -> Int { 0 }
    #endif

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
    case unsupported

    var errorDescription: String? {
        switch self {
        case .permissionDenied: SenseLanguage.text("Erlaube Sense den Zugriff auf Wecker in den iPhone-Einstellungen.")
        case .schedulingFailed: SenseLanguage.text("Der Wecker konnte nicht gestellt werden. Bitte versuche es erneut.")
        case .noFutureAlarms: SenseLanguage.text("Für diesen Plan gibt es keine zukünftigen Weckzeiten.")
        case .alarmLimitReached: SenseLanguage.text("Es konnten nicht alle Wecker gestellt werden. Entferne einige Wecker und versuche es erneut.")
        case .unsupported: SenseLanguage.text("Wecker sind auf diesem Gerät nicht verfügbar.")
        }
    }
}

struct SleepPlanCard: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(HealthAccessManager.self) private var health
    @Environment(CalendarAccessManager.self) private var calendar
    @AppStorage("healthy.calendarContextEnabled") private var calendarEnabled = false
    @AppStorage("healthy.sleepGoalHours") private var sleepGoalHours = 8.0
    @AppStorage("healthy.wakeLeadMinutes") private var wakeLeadMinutes = 120
    @AppStorage("healthy.defaultWakeTimeMinutes") private var defaultWakeMinutes = 450
    @State private var isShowingPlan = false

    private var plan: [SleepPlanNight] {
        SleepPlanPreferences.applyingOverrides(to: SleepPlanBuilder.makePlan(
            sleepHistory: health.snapshot.history[.sleep] ?? [],
            events: calendar.events,
            usesCalendar: calendarEnabled,
            sleepGoalHours: sleepGoalHours,
            wakeLeadMinutes: wakeLeadMinutes,
            defaultWakeMinutes: defaultWakeMinutes
        ))
    }

    var body: some View {
        if let nextNight = plan.first {
            Button { isShowingPlan = true } label: {
                VStack(alignment: .center, spacing: 14) {
                    ZStack {
                        HStack(spacing: 8) {
                            Image(systemName: "bed.double.fill")
                                .foregroundStyle(SensePalette.accent)
                            Text("Schlafplan")
                                .font(.headline)
                                .foregroundStyle(.primary)
                        }
                        HStack(spacing: 5) {
                            Spacer(minLength: 0)
                            Text("7 Nächte")
                                .font(.caption.weight(.medium))
                                .foregroundStyle(.secondary)
                            Image(systemName: "chevron.right")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(SensePalette.accent.opacity(0.8))
                        }
                    }

                    HStack(alignment: .firstTextBaseline, spacing: 16) {
                        planTime(nextNight.bedtimeHasPassed ? "Bettzeit" : "Heute ins Bett", time: nextNight.bedtime, symbol: "moon", trailing: false)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        let wakeDay = Calendar.current.startOfDay(for: nextNight.wakeTime)
                        let today = Calendar.current.startOfDay(for: .now)
                        planTime(wakeDay == today ? "Heute aufstehen" : "Morgen aufstehen", time: nextNight.wakeTime, symbol: "sunrise", trailing: true)
                            .frame(maxWidth: .infinity, alignment: .trailing)
                    }
                    .frame(maxWidth: .infinity)

                    if nextNight.bedtimeHasPassed {
                        Text("Die empfohlene Bettzeit ist vorbei. Der Wecker berücksichtigt weiterhin deinen nächsten Termin.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    HStack(spacing: 6) {
                        Spacer(minLength: 0)
                        Text("\(SenseLanguage.sleepDuration(nextNight.sleepOpportunityHours)) \(SenseLanguage.text("Schlafgelegenheit"))")
                        if nextNight.recoveryExtensionMinutes > 0 {
                            Text("· +\(nextNight.recoveryExtensionMinutes) \(SenseLanguage.text("Min.")) \(SenseLanguage.text("Erholung"))")
                        }
                        Spacer(minLength: 0)
                    }
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .center)
                .multilineTextAlignment(.center)
                .senseGlassCard()
                .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .animation(reduceMotion ? nil : .snappy(duration: 0.24), value: nextNight.bedtime)
                .animation(reduceMotion ? nil : .snappy(duration: 0.24), value: nextNight.wakeTime)
            }
            .buttonStyle(.sensePress)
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

    private func planTime(_ title: String, time: Date, symbol: String, trailing: Bool) -> some View {
        VStack(alignment: trailing ? .trailing : .leading, spacing: 4) {
            Label {
                Text(title).foregroundStyle(.secondary)
            } icon: {
                Image(systemName: symbol).foregroundStyle(SensePalette.accent)
            }
            .font(.caption)
            .frame(maxWidth: .infinity, alignment: trailing ? .trailing : .leading)
            Text(SenseLanguage.time(time))
                .font(.system(.title3, weight: .medium))
                .monospacedDigit()
                .foregroundStyle(.primary)
                .contentTransition(reduceMotion ? .identity : .numericText())
                .frame(maxWidth: .infinity, alignment: trailing ? .trailing : .leading)
        }
    }
}

struct SleepPlanView: View {
    @Environment(HealthAccessManager.self) private var health
    @Environment(CalendarAccessManager.self) private var calendar

    @AppStorage("healthy.calendarContextEnabled") private var calendarEnabled = false
    @AppStorage("healthy.sleepGoalHours") private var sleepGoalHours = 8.0
    @AppStorage("healthy.wakeLeadMinutes") private var wakeLeadMinutes = 120
    @AppStorage("healthy.defaultWakeTimeMinutes") private var defaultWakeMinutes = 450
    @State private var selectedNight: SleepPlanNight?

    private var plan: [SleepPlanNight] {
        SleepPlanPreferences.applyingOverrides(to: SleepPlanBuilder.makePlan(
            sleepHistory: health.snapshot.history[.sleep] ?? [],
            events: calendar.events,
            usesCalendar: calendarEnabled,
            sleepGoalHours: sleepGoalHours,
            wakeLeadMinutes: wakeLeadMinutes,
            defaultWakeMinutes: defaultWakeMinutes
        ))
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(plan.prefix(7)) { night in
                        Button { selectedNight = night } label: {
                            nightRow(night)
                        }
                        .buttonStyle(.plain)
                        .accessibilityHint(SenseLanguage.text("Weckzeit und Wecker für diesen Tag bearbeiten"))
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 12)
                .padding(.bottom, 24)
                .frame(maxWidth: 680)
                .frame(maxWidth: .infinity)
            }
            .scrollEdgeEffectStyle(.soft, for: .top)
            .scrollEdgeEffectStyle(.soft, for: .bottom)
            .background { TodayNatureBackdrop() }
            #if os(iOS)
            .toolbar(.hidden, for: .navigationBar)
            #endif
        }
        .tint(SensePalette.accent)
        .sheet(item: $selectedNight) { night in
            SleepAlarmDayEditor(night: night)
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
                .presentationCornerRadius(28)
                .presentationBackground(.regularMaterial)
        }
        .task {
            await health.refresh()
            await health.refreshMetricHistories(for: [.sleep])
            if calendarEnabled { await calendar.refresh() }
            await SleepAlarmService.removeLegacyWakeNotifications()
        }
    }

    private func nightRow(_ night: SleepPlanNight) -> some View {
        let enabled = SleepPlanPreferences.isAlarmEnabled(for: night)
        return HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 3) {
                Text(night.wakeTime.formatted(.dateTime.weekday(.wide).day().month(.abbreviated).locale(SenseLanguage.locale)))
                    .font(.body.weight(.medium))
                Label(enabled ? "Wecker" : "Deaktiviert", systemImage: enabled ? "alarm" : "alarm.waves.left.and.right")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Text(SenseLanguage.time(night.wakeTime))
                .font(.system(.title2, weight: .medium).monospacedDigit())
                .foregroundStyle(enabled ? SensePalette.accent : Color.secondary)
            Image(systemName: "chevron.right")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.tertiary)
        }
        .padding(15)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .healthPanel(cornerRadius: 18)
    }
}

private struct SleepAlarmDayEditor: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(HealthAccessManager.self) private var health
    @Environment(CalendarAccessManager.self) private var calendar

    @AppStorage("healthy.calendarContextEnabled") private var calendarEnabled = false
    @AppStorage("healthy.sleepGoalHours") private var sleepGoalHours = 8.0
    @AppStorage("healthy.wakeLeadMinutes") private var wakeLeadMinutes = 120
    @AppStorage("healthy.defaultWakeTimeMinutes") private var defaultWakeMinutes = 450
    @AppStorage("healthy.sleepBedtimeReminderEnabled") private var bedtimeRemindersEnabled = true
    @AppStorage("healthy.sleepPlanActive") private var sleepPlanActive = false

    let night: SleepPlanNight
    @State private var wakeTime: Date
    @State private var alarmEnabled: Bool
    @State private var isShowingError = false
    @State private var errorMessage = ""

    init(night: SleepPlanNight) {
        self.night = night
        _wakeTime = State(initialValue: night.wakeTime)
        _alarmEnabled = State(initialValue: SleepPlanPreferences.isAlarmEnabled(for: night))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Weckzeit") {
                    DatePicker("Uhrzeit", selection: $wakeTime, displayedComponents: .hourAndMinute)
                        #if os(iOS)
                        .datePickerStyle(.wheel)
                        #else
                        .datePickerStyle(.compact)
                        #endif
                        .labelsHidden()
                        .frame(maxWidth: .infinity)
                }
                Section {
                    Toggle("Wecker für diesen Tag", isOn: $alarmEnabled)
                        .tint(SensePalette.accent)
                }
            }
            .navigationTitle(night.wakeTime.formatted(.dateTime.weekday(.wide).day().month(.abbreviated).locale(SenseLanguage.locale)))
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Abbrechen") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Sichern", action: save)
                        .tint(SensePalette.accent)
                }
            }
        }
        .tint(SensePalette.accent)
        .alert(SenseLanguage.text("Wecker konnte nicht gestellt werden"), isPresented: $isShowingError) {
            Button("OK", role: .cancel) { }
        } message: {
            Text(SenseLanguage.text(errorMessage))
        }
    }

    private func save() {
        SleepPlanPreferences.setWakeTime(wakeTime, for: night)
        SleepPlanPreferences.setAlarmEnabled(alarmEnabled, for: night)
        dismiss()
        guard sleepPlanActive else { return }
        Task { @MainActor in
            do {
                let remainsActive = try await SleepPlanPreferences.refreshActiveAlarms(
                    health: health,
                    calendar: calendar,
                    calendarEnabled: calendarEnabled,
                    sleepGoalHours: sleepGoalHours,
                    wakeLeadMinutes: wakeLeadMinutes,
                    defaultWakeMinutes: defaultWakeMinutes,
                    bedtimeReminders: bedtimeRemindersEnabled
                )
                sleepPlanActive = remainsActive
            } catch {
                errorMessage = error.localizedDescription
                isShowingError = true
            }
        }
    }
}
