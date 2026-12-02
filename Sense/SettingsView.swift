import SwiftUI
import UIKit
import UserNotifications

private enum SettingsCategory: String, CaseIterable, Hashable, Identifiable {
    case personalData
    case sleep
    case general
    case notifications
    case appearance
    case senseAI
    case versionHistory

    var id: Self { self }

    var title: String {
        switch self {
        case .personalData: SenseLanguage.text("Persönliche Daten")
        case .sleep: SenseLanguage.text("Schlaf")
        case .general: SenseLanguage.text("Allgemein")
        case .notifications: SenseLanguage.text("Benachrichtigungen")
        case .appearance: SenseLanguage.text("Darstellung")
        case .senseAI: SenseLanguage.text("Sense AI")
        case .versionHistory: SenseLanguage.text("Versionsverlauf")
        }
    }

    var symbol: String {
        switch self {
        case .personalData: "person.crop.circle"
        case .sleep: "bed.double"
        case .general: "gearshape"
        case .notifications: "bell"
        case .appearance: "circle.lefthalf.filled"
        case .senseAI: "sparkles"
        case .versionHistory: "clock.arrow.circlepath"
        }
    }
}
private struct AccentOption: Identifiable {
    let id: String
    let title: String
    let color: Color
}

struct SettingsView: View {
    @Environment(AppNavigationState.self) private var navigationState
    @Environment(\.dismiss) private var dismiss
    @State private var tabBarVisibilityID = UUID()

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach([SettingsCategory.personalData]) { category in
                        NavigationLink {
                            SettingsCategoryView(category: category)
                        } label: {
                            settingsRow(category)
                        }
                    }
                }

                Section {
                    ForEach([SettingsCategory.general, .notifications, .appearance, .sleep, .senseAI, .versionHistory]) { category in
                        NavigationLink {
                            SettingsCategoryView(category: category)
                        } label: {
                            settingsRow(category)
                        }
                    }
                }

            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .background(.clear)
            .navigationTitle(SenseLanguage.text("Einstellungen"))
            #if os(iOS)
            .navigationBarTitleDisplayMode(.large)
            #endif
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                    }
                    .accessibilityLabel(SenseLanguage.text("Schließen"))
                }
            }
        }
        .tint(SensePalette.accent)
        .onAppear { navigationState.setSettingsScreen(tabBarVisibilityID, visible: true) }
        .onDisappear { navigationState.setSettingsScreen(tabBarVisibilityID, visible: false) }
    }

    private func settingsRow(_ category: SettingsCategory) -> some View {
        HStack(spacing: 13) {
            Label(category.title, systemImage: category.symbol)
                .foregroundStyle(.primary)
                .labelStyle(SettingsCategoryLabelStyle())
        }
        .contentShape(Rectangle())
    }

}

private struct SettingsCategoryLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 12) {
            configuration.icon
                .foregroundStyle(SensePalette.accent)
                .frame(width: 25)
            configuration.title
        }
    }
}

private struct SettingsCategoryView: View {
    @Environment(HealthAccessManager.self) private var health
    @Environment(CalendarAccessManager.self) private var calendar
    @Environment(\.colorScheme) private var colorScheme

    @AppStorage("healthy.appearance") private var appearance = "dark"
    @AppStorage("healthy.accentColor") private var accentColor = "red"
    @AppStorage("healthy.darkModeColorBackgroundEnabled") private var darkModeColorBackgroundEnabled = false
    @AppStorage(SenseLanguage.preferenceKey) private var appLanguage = "system"
    @AppStorage("healthy.reminderEnabled") private var reminderEnabled = false
    @AppStorage("healthy.senseAIEnabled") private var senseAIEnabled = true
    @AppStorage("healthy.calendarContextEnabled") private var calendarContextEnabled = false
    @AppStorage("healthy.sleepBedtimeReminderEnabled") private var bedtimeRemindersEnabled = true
    @AppStorage("healthy.sleepPlanActive") private var sleepPlanActive = false
    @AppStorage("healthy.sleepGoalHours") private var sleepGoalHours = 8.0
    @AppStorage("healthy.wakeLeadMinutes") private var wakeLeadMinutes = 120
    @AppStorage("healthy.defaultWakeTimeMinutes") private var defaultWakeMinutes = 450
    @AppStorage("healthy.dailyFluidGoalML") private var dailyFluidGoalMilliliters = 2_000
    @AppStorage("healthy.profileName") private var profileName = ""
    @AppStorage("healthy.profileBirthDate") private var profileBirthDate = ""
    @AppStorage("healthy.profileGender") private var profileGender = "unspecified"
    @AppStorage("healthy.profileBirthDateManuallyEdited") private var birthDateManuallyEdited = false
    @AppStorage("healthy.profileGenderManuallyEdited") private var genderManuallyEdited = false

    let category: SettingsCategory

    @State private var reminderTime = Calendar.current.date(from: DateComponents(hour: 20, minute: 0)) ?? .now
    @State private var showingAlert = false
    @State private var alertTitle = ""
    @State private var alertMessage = ""
    @State private var canOpenAppSettings = false
    @State private var isRequestingHealth = false
    @State private var isRequestingCalendar = false
    @State private var isApplyingHealthProfile = false
    @State private var isShowingSleepPlan = false
    @State private var isUpdatingSleepAlarm = false
    @State private var selectedBirthDate = Calendar.current.date(from: DateComponents(year: 2000, month: 1, day: 1)) ?? .now
    @State private var isShowingBirthDatePicker = false
    @State private var iCloudSync = ICloudSettingsSync.shared

    var body: some View {
        Form {
            categoryContent
        }
        .navigationTitle(category.title)
        #if os(iOS)
        .navigationBarTitleDisplayMode(.large)
        #endif
        .tint(SensePalette.accent)
        .task { iCloudSync.start() }
        .sensoryFeedback(.selection, trigger: appLanguage)
        .onAppear(perform: restoreReminderTime)
        .task { await syncHealthProfile() }
        .sheet(isPresented: $isShowingSleepPlan) {
            SleepPlanView()
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
                .presentationCornerRadius(30)
                .presentationBackground(.clear)
        }
        .sheet(isPresented: $isShowingBirthDatePicker) {
            NavigationStack {
                DatePicker(
                    SenseLanguage.text("Geburtsdatum"),
                    selection: $selectedBirthDate,
                    in: Date(timeIntervalSince1970: 0)...Date.now,
                    displayedComponents: .date
                )
                .datePickerStyle(.graphical)
                .padding()
                .navigationTitle(SenseLanguage.text("Geburtsdatum"))
                #if os(iOS)
                .navigationBarTitleDisplayMode(.inline)
                #endif
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Abbrechen") { isShowingBirthDatePicker = false }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Sichern") {
                            profileBirthDate = String(selectedBirthDate.timeIntervalSince1970)
                            birthDateManuallyEdited = true
                            isShowingBirthDatePicker = false
                        }
                    }
                }
            }
            .presentationDetents([.large])
            .presentationDragIndicator(.visible)
        }
        .onChange(of: reminderTime) { _, newTime in
            UserDefaults.standard.set(newTime, forKey: "healthy.reminderTime")
            if reminderEnabled { scheduleReminder() }
        }
        .onChange(of: sleepGoalHours) { _, _ in refreshSleepAlarmsIfActive() }
        .onChange(of: wakeLeadMinutes) { _, _ in refreshSleepAlarmsIfActive() }
        .onChange(of: defaultWakeMinutes) { _, _ in refreshSleepAlarmsIfActive() }
        .onChange(of: bedtimeRemindersEnabled) { _, _ in refreshSleepAlarmsIfActive() }
        .alert(SenseLanguage.text(alertTitle), isPresented: $showingAlert) {
            if canOpenAppSettings {
                Button("Später", role: .cancel) { }
                Button("Einstellungen öffnen") {
                    openSystemSettings()
                }
            } else {
                Button("OK", role: .cancel) { }
            }
        } message: {
            Text(SenseLanguage.text(alertMessage))
        }
    }

    private func openSystemSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        UIApplication.shared.open(url)
    }

    @ViewBuilder
    private var categoryContent: some View {
        switch category {
        case .personalData:
            settingsPanel("Dein Profil") {
                TextField("Dein Name", text: $profileName)
                    .textContentType(.name)
                    .accessibilityLabel(SenseLanguage.text("Name"))
                if Double(profileBirthDate) != nil {
                    DatePicker(
                        "Geburtsdatum",
                        selection: profileBirthDateBinding,
                        in: Date(timeIntervalSince1970: 0)...Date.now,
                        displayedComponents: .date
                    )
                    .datePickerStyle(.compact)
                } else {
                    Button {
                        selectedBirthDate = health.personalDetails.dateOfBirth
                            ?? Calendar.current.date(from: DateComponents(year: 2000, month: 1, day: 1))
                            ?? .now
                        isShowingBirthDatePicker = true
                    } label: {
                        LabeledContent("Geburtsdatum") {
                            Text("Datum auswählen")
                                .foregroundStyle(.secondary)
                        }
                    }
                    .buttonStyle(.plain)
                }
                Picker("Geschlecht", selection: Binding(
                    get: { profileGender },
                    set: { value in
                        profileGender = value
                        if !isApplyingHealthProfile { genderManuallyEdited = true }
                    }
                )) {
                    Text("Weiblich").tag("female")
                    Text("Männlich").tag("male")
                    Text("Divers").tag("diverse")
                    Text("Keine Angabe").tag("unspecified")
                }
            }
            settingsPanel("Apple Health") {
                HStack(spacing: 12) {
                    Image(systemName: "heart.text.square").foregroundStyle(SensePalette.accent)
                    Text("Apple Health").font(.body.weight(.medium))
                    Spacer()
                    Button(action: requestHealthAccess) {
                        if isRequestingHealth { ProgressView().controlSize(.small) }
                        else { Text("Verwalten") }
                    }
                    .buttonStyle(.bordered)
                    .disabled(isRequestingHealth)
                }
            }
            settingsPanel("Trinkziel") {
                Stepper(value: $dailyFluidGoalMilliliters, in: 1_000...4_000, step: 250) {
                    LabeledContent("Grundziel", value: "\((Double(dailyFluidGoalMilliliters) / 1_000).formatted(.number.locale(SenseLanguage.locale).precision(.fractionLength(0...2)))) l")
                }
            }

        case .sleep:
            settingsPanel("Schlafziel") {
                Stepper(value: $sleepGoalHours, in: 6...10, step: 0.25) {
                    LabeledContent("Schlafziel", value: SenseLanguage.sleepDuration(sleepGoalHours))
                }
            }
            settingsPanel("Schlafplan und Wecker") {
                SenseToggleRow(
                    title: "Schlafplan-Wecker",
                    detail: "Geplante Weckzeiten aktivieren",
                    isOn: sleepAlarmBinding
                )
                .disabled(isUpdatingSleepAlarm)
                DatePicker("Aufstehzeit ohne Termin", selection: defaultWakeTimeBinding, displayedComponents: .hourAndMinute)
                SenseToggleRow(title: "Kalender einbeziehen", isOn: calendarBinding)
                    .disabled(isRequestingCalendar)
                if calendarContextEnabled {
                    Stepper(value: $wakeLeadMinutes, in: 0...240, step: 15) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Vor dem ersten Termin aufstehen")
                            Text(wakeLeadText(wakeLeadMinutes))
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                SenseToggleRow(
                    title: "30-Minuten-Erinnerung",
                    detail: "Vor deiner empfohlenen Bettzeit",
                    isOn: $bedtimeRemindersEnabled
                )
                Button {
                    isShowingSleepPlan = true
                } label: {
                    Label("Weckzeiten bearbeiten", systemImage: "alarm")
                }
            }

        case .general:
            settingsPanel("App-Sprache") {
                Picker(SenseLanguage.text("Sprache"), selection: $appLanguage) {
                    Text(SenseLanguage.text("Gerätesprache")).tag("system")
                    Text("Deutsch").tag("de")
                    Text("English").tag("en")
                    Text("Español").tag("es")
                    Text("Français").tag("fr")
                }
                #if os(iOS)
                .pickerStyle(.navigationLink)
                #else
                .pickerStyle(.menu)
                #endif
            }
            settingsPanel("iCloud") {
                LabeledContent {
                    Label(
                        SenseLanguage.text(iCloudSync.isAvailable ? "Aktiv" : "Nicht verfügbar"),
                        systemImage: iCloudSync.isAvailable ? "checkmark.icloud" : "icloud.slash"
                    )
                    .foregroundStyle(.secondary)
                } label: {
                    Text(iCloudSync.statusTitle)
                }
                Text(iCloudSync.statusDetail)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

        case .notifications:
            settingsPanel("Check-in") {
                SenseToggleRow(title: "Tägliche Erinnerung", isOn: reminderBinding)
                if reminderEnabled {
                    DatePicker("Uhrzeit", selection: $reminderTime, displayedComponents: .hourAndMinute)
                        .datePickerStyle(.compact)
                }
            }

        case .appearance:
            settingsPanel("Erscheinungsbild") {
                Picker(SenseLanguage.text("Modus"), selection: $appearance) {
                    Text(SenseLanguage.text("System")).tag("system")
                    Text(SenseLanguage.text("Hell")).tag("hell")
                    Text(SenseLanguage.text("Dunkel")).tag("dark")
                }
                .pickerStyle(.segmented)

                Picker(SenseLanguage.text("Akzentfarbe"), selection: $accentColor) {
                    ForEach(accentOptions) { option in
                        Label {
                            Text(SenseLanguage.text(option.title))
                        } icon: {
                            Circle()
                                .fill(option.color)
                                .frame(width: 14, height: 14)
                        }
                        .tag(option.id)
                    }
                }
                #if os(iOS)
                .pickerStyle(.navigationLink)
                #else
                .pickerStyle(.menu)
                #endif
                .sensoryFeedback(.selection, trigger: accentColor)
                NavigationLink {
                    AppIconGalleryView()
                } label: {
                    Label("App-Icon", systemImage: "app")
                }
                if colorScheme == .dark {
                    SenseToggleRow(
                        title: "Farbiger Hintergrund im Dunkelmodus",
                        detail: "Akzentfarbe im Hintergrund anzeigen",
                        isOn: $darkModeColorBackgroundEnabled
                    )
                }
            }

        case .senseAI:
            settingsPanel("Persönliche Unterstützung") {
                SenseToggleRow(title: "Sense AI", detail: "Tagesübersicht und Gesundheitschat", isOn: $senseAIEnabled)
            }

        case .versionHistory:
            settingsPanel("Versionsverlauf") {
                VersionHistoryContent()
            }
        }
    }

    private var accentOptions: [AccentOption] {
        [AccentOption(id: "red", title: "Rot", color: SensePalette.accent(named: "red")),
         AccentOption(id: "blue", title: "Blau", color: SensePalette.accent(named: "blue")),
         AccentOption(id: "white", title: "Weiß", color: SensePalette.accent(named: "white")),
         AccentOption(id: "teal", title: "Türkis", color: SensePalette.accent(named: "teal")),
         AccentOption(id: "green", title: "Grün", color: SensePalette.accent(named: "green")),
         AccentOption(id: "orange", title: "Orange", color: SensePalette.accent(named: "orange")),
         AccentOption(id: "pink", title: "Rosa", color: SensePalette.accent(named: "pink")),
         AccentOption(id: "purple", title: "Violett", color: SensePalette.accent(named: "purple"))]
    }

    private func settingsPanel<Content: View>(
        _ title: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        Section {
            content()
        } header: {
            Text(SenseLanguage.text(title))
        }
    }

    private var profileBirthDateBinding: Binding<Date> {
        Binding(
            get: {
                Date(timeIntervalSince1970: Double(profileBirthDate) ?? selectedBirthDate.timeIntervalSince1970)
            },
            set: { date in
                profileBirthDate = String(date.timeIntervalSince1970)
                birthDateManuallyEdited = true
            }
        )
    }

    @MainActor
    private func syncHealthProfile() async {
        let defaults = UserDefaults.standard
        if !genderManuallyEdited, defaults.object(forKey: "healthy.profileGenderManuallyEdited") == nil, profileGender != "unspecified" {
            genderManuallyEdited = true
        }

        let health = HealthAccessManager.shared
        health.refreshPersonalDetails()
        let details = health.personalDetails

        isApplyingHealthProfile = true
        defer { isApplyingHealthProfile = false }
        if !birthDateManuallyEdited {
            if let dateOfBirth = details.dateOfBirth {
                profileBirthDate = String(dateOfBirth.timeIntervalSince1970)
                selectedBirthDate = dateOfBirth
            } else if let savedTimestamp = Double(profileBirthDate),
                      Calendar.current.isDate(Date(timeIntervalSince1970: savedTimestamp), inSameDayAs: .now) {
                // Remove a previous placeholder that was accidentally saved as today's date.
                profileBirthDate = ""
            }
        }
        if !genderManuallyEdited, let biologicalSex = details.biologicalSex {
            profileGender = biologicalSex
        }
    }

    private var defaultWakeTimeBinding: Binding<Date> {
        Binding(get: {
            let components = DateComponents(hour: defaultWakeMinutes / 60, minute: defaultWakeMinutes % 60)
            return Calendar.current.date(from: components) ?? .now
        }, set: { date in
            let components = Calendar.current.dateComponents([.hour, .minute], from: date)
            defaultWakeMinutes = (components.hour ?? 7) * 60 + (components.minute ?? 0)
        })
    }

    private var reminderBinding: Binding<Bool> {
        Binding(get: { reminderEnabled }, set: { setReminderEnabled($0) })
    }

    private var calendarBinding: Binding<Bool> {
        Binding(get: { calendarContextEnabled }, set: { setCalendarContextEnabled($0) })
    }

    private var sleepAlarmBinding: Binding<Bool> {
        Binding(get: { sleepPlanActive }, set: { setSleepAlarmEnabled($0) })
    }

    private func wakeLeadText(_ minutes: Int) -> String {
        if minutes == 0 { return SenseLanguage.text("Direkt zum Termin") }
        let hours = minutes / 60
        let remainder = minutes % 60
        if hours == 0 { return "\(remainder) \(SenseLanguage.text("Min."))" }
        if remainder == 0 { return "\(hours) \(SenseLanguage.text("Std."))" }
        return "\(hours) \(SenseLanguage.text("Std.")) \(remainder) \(SenseLanguage.text("Min."))"
    }


    private func setCalendarContextEnabled(_ enabled: Bool) {
        guard enabled != calendarContextEnabled else { return }
        guard enabled else {
            calendarContextEnabled = false
            calendar.clear()
            refreshSleepAlarmsIfActive()
            return
        }

        calendarContextEnabled = true
        isRequestingCalendar = true
        Task { @MainActor in
            do {
                try await calendar.requestAccess()
                refreshSleepAlarmsIfActive()
            } catch {
                calendarContextEnabled = false
                calendar.clear()
                presentAlert(title: "Kalenderzugriff nicht erteilt", message: error.localizedDescription)
            }
            isRequestingCalendar = false
        }
    }

    private func setSleepAlarmEnabled(_ enabled: Bool) {
        guard !isUpdatingSleepAlarm, enabled != sleepPlanActive else { return }
        isUpdatingSleepAlarm = true
        Task { @MainActor in
            defer { isUpdatingSleepAlarm = false }
            do {
                let isActive = try await SleepPlanPreferences.setGlobalAlarmEnabled(
                    enabled,
                    health: health,
                    calendar: calendar,
                    calendarEnabled: calendarContextEnabled,
                    sleepGoalHours: sleepGoalHours,
                    wakeLeadMinutes: wakeLeadMinutes,
                    defaultWakeMinutes: defaultWakeMinutes,
                    bedtimeReminders: bedtimeRemindersEnabled
                )
                sleepPlanActive = isActive
            } catch {
                sleepPlanActive = false
                presentAlert(title: "Wecker konnte nicht gestellt werden", message: error.localizedDescription)
            }
        }
    }

    private func refreshSleepAlarmsIfActive() {
        guard sleepPlanActive, !isUpdatingSleepAlarm else { return }
        isUpdatingSleepAlarm = true
        Task { @MainActor in
            defer { isUpdatingSleepAlarm = false }
            do {
                let remainsActive = try await SleepPlanPreferences.refreshActiveAlarms(
                    health: health,
                    calendar: calendar,
                    calendarEnabled: calendarContextEnabled,
                    sleepGoalHours: sleepGoalHours,
                    wakeLeadMinutes: wakeLeadMinutes,
                    defaultWakeMinutes: defaultWakeMinutes,
                    bedtimeReminders: bedtimeRemindersEnabled
                )
                sleepPlanActive = remainsActive
            } catch {
                presentAlert(title: "Wecker konnte nicht aktualisiert werden", message: error.localizedDescription)
            }
        }
    }

    private func setReminderEnabled(_ enabled: Bool) {
        let center = UNUserNotificationCenter.current()
        if !enabled {
            reminderEnabled = false
            center.removePendingNotificationRequests(withIdentifiers: ["daily-check-in"])
            center.removeDeliveredNotifications(withIdentifiers: ["daily-check-in"])
            return
        }

        Task { @MainActor in
            do {
                let settings = await center.notificationSettings()
                let authorized: Bool
                if settings.authorizationStatus == .notDetermined {
                    authorized = try await center.requestAuthorization(options: [.alert, .sound])
                } else {
                    authorized = settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional
                }

                guard authorized else {
                    reminderEnabled = false
                    presentAlert(
                        title: "Mitteilungen erlauben",
                        message: "Aktiviere Mitteilungen für Sense in den iOS-Einstellungen, damit deine Check-in-Erinnerung erscheinen kann.",
                        canOpenSettings: true
                    )
                    return
                }

                reminderEnabled = true
                scheduleReminder()
            } catch {
                reminderEnabled = false
                presentAlert(title: "Erinnerung nicht eingerichtet", message: "Bitte versuche es später erneut.")
            }
        }
    }

    private func restoreReminderTime() {
        if let savedTime = UserDefaults.standard.object(forKey: "healthy.reminderTime") as? Date {
            reminderTime = savedTime
        }
    }

    private func scheduleReminder() {
        var components = Calendar.current.dateComponents([.hour, .minute], from: reminderTime)
        components.calendar = .current

        let content = UNMutableNotificationContent()
        content.title = SenseLanguage.text("Zeit für deinen Check-in")
        content.body = SenseLanguage.text("Nimm dir einen Moment und halte fest, wie du dich heute fühlst.")
        content.sound = .default

        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: true)
        let request = UNNotificationRequest(identifier: "daily-check-in", content: content, trigger: trigger)

        Task { @MainActor in
            do {
                try await UNUserNotificationCenter.current().add(request)
            } catch {
                reminderEnabled = false
                presentAlert(title: "Erinnerung nicht eingerichtet", message: "Bitte versuche es später erneut.")
            }
        }
    }

    private func presentAlert(title: String, message: String, canOpenSettings: Bool = false) {
        alertTitle = title
        alertMessage = message
        canOpenAppSettings = canOpenSettings
        showingAlert = true
    }

    private func requestHealthAccess() {
        guard !isRequestingHealth else { return }
        isRequestingHealth = true
        Task {
            do {
                try await HealthAccessManager.shared.requestReadAccess()
                await syncHealthProfile()
                presentAlert(
                    title: "Apple Health",
                    message: "Die Anfrage wurde abgeschlossen. Einzelne Datenfreigaben verwaltest du in der Health-App."
                )
            } catch {
                presentAlert(title: "Apple Health nicht verfügbar", message: error.localizedDescription)
            }
            isRequestingHealth = false
        }
    }
}

private struct AppIconGalleryView: View {
    @State private var selectedIconName: String? = "SenseRed"
    @State private var errorMessage: String?

    private let columns = [GridItem(.adaptive(minimum: 132), spacing: 16)]

    var body: some View {
        Form {
            Section {
                LazyVGrid(columns: columns, spacing: 18) {
                    iconTile(title: "Weiß", iconName: nil, previewName: "AppIconPreviewWhite")
                    iconTile(title: "Rot", iconName: "SenseRed", previewName: "AppIconPreviewRed")
                }
                .padding(.vertical, 8)
            } header: {
                Text("App-Icon")
            } footer: {
                if let errorMessage {
                    Text(errorMessage)
                }
            }
        }
        .navigationTitle(SenseLanguage.text("App-Icon"))
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .tint(SensePalette.accent)
        .task {
            #if os(iOS)
            selectedIconName = UIApplication.shared.alternateIconName
            #endif
        }
    }

    private func iconTile(title: String, iconName: String?, previewName: String) -> some View {
        let isSelected = selectedIconName == iconName
        return Button {
            #if os(iOS)
            guard UIApplication.shared.supportsAlternateIcons else { return }
            UIApplication.shared.setAlternateIconName(iconName) { error in
                if let error {
                    errorMessage = error.localizedDescription
                } else {
                    selectedIconName = iconName
                    errorMessage = nil
                }
            }
            #endif
        } label: {
            VStack(spacing: 10) {
                Image(previewName)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 88, height: 88)
                    .background(.black, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                Text(SenseLanguage.text(title))
                    .font(.body)
                    .foregroundStyle(.primary)
                if isSelected {
                    Label(SenseLanguage.text("Ausgewählt"), systemImage: "checkmark.circle.fill")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(SensePalette.accent)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(12)
            .background(.background, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(isSelected ? SensePalette.accent : SensePalette.separator.opacity(0.35), lineWidth: isSelected ? 2 : 1)
            }
            .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

extension View {
    func settingsSheet(isPresented: Binding<Bool>) -> some View {
        sheet(isPresented: isPresented) {
            SettingsView()
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
                .presentationBackground(.regularMaterial)
        }
    }
}
