import SwiftUI
import UIKit
import UserNotifications

private enum SettingsCategory: String, CaseIterable, Hashable, Identifiable {
    case personalData
    case general
    case notifications
    case appearance
    case senseAI
    case versionHistory

    var id: Self { self }

    var title: String {
        switch self {
        case .personalData: SenseLanguage.text("Persönliche Daten")
        case .general: SenseLanguage.text("Allgemein")
        case .notifications: SenseLanguage.text("Benachrichtigungen")
        case .appearance: SenseLanguage.text("Darstellung")
        case .senseAI: SenseLanguage.text("Sense AI")
        case .versionHistory: SenseLanguage.text("Versionsverlauf")
        }
    }

    var subtitle: String {
        switch self {
        case .personalData: SenseLanguage.text("Persönliche Angaben und Health-Daten")
        case .general: SenseLanguage.text("Sprache und App-Einstellungen")
        case .notifications: SenseLanguage.text("Erinnerungen verwalten")
        case .appearance: SenseLanguage.text("Erscheinungsbild der App")
        case .senseAI: SenseLanguage.text("Tagesübersicht und Gesundheitschat")
        case .versionHistory: SenseLanguage.text("Neuigkeiten zu App-Updates")
        }
    }

    var symbol: String {
        switch self {
        case .personalData: "person.crop.circle"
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
    @State private var tabBarVisibilityID = UUID()

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    categoryGroup([.personalData])
                    categoryGroup(Array(SettingsCategory.allCases.dropFirst()))
                    Text("\(SenseLanguage.text("Version")) \(SenseReleaseHistory.currentVersion)")
                        .font(.footnote.monospaced())
                        .foregroundStyle(.tertiary)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.top, 2)
                }
                .navigationTitle(SenseLanguage.text("Einstellungen"))
                .navigationBarTitleDisplayMode(.large)
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 32)
            .frame(maxWidth: 680)
            .frame(maxWidth: .infinity)
        }
        .background(SensePalette.background)
        .tint(SensePalette.accent)
        .onAppear { navigationState.setSettingsScreen(tabBarVisibilityID, visible: true) }
        .onDisappear { navigationState.setSettingsScreen(tabBarVisibilityID, visible: false) }
    }

    private func settingsRow(_ category: SettingsCategory) -> some View {
        HStack(spacing: 13) {
            Image(systemName: category.symbol)
                .font(.body.weight(.medium))
                .foregroundStyle(SensePalette.accent)
                .frame(width: 25)
            VStack(alignment: .leading, spacing: 3) {
                Text(category.title).font(.body.weight(.medium)).foregroundStyle(.primary)
                Text(category.subtitle).font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            Image(systemName: "chevron.right")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.tertiary)
        }
        .padding(.vertical, 14)
        .contentShape(Rectangle())
    }

    private func categoryGroup(_ categories: [SettingsCategory]) -> some View {
        VStack(spacing: 0) {
            ForEach(Array(categories.enumerated()), id: \.element.id) { index, category in
                NavigationLink {
                    SettingsCategoryView(category: category)
                } label: {
                    settingsRow(category)
                }
                .buttonStyle(.plain)
                if index < categories.count - 1 {
                    Rectangle().fill(SensePalette.edge).frame(height: 1)
                }
            }
        }
        .padding(.horizontal, 15)
        .healthPanel()
    }
}

private struct SettingsCategoryView: View {
    @Environment(CalendarAccessManager.self) private var calendar

    @AppStorage("healthy.appearance") private var appearance = "dark"
    @AppStorage("healthy.accentColor") private var accentColor = "blue"
    @AppStorage(SenseLanguage.preferenceKey) private var appLanguage = "system"
    @AppStorage("healthy.reminderEnabled") private var reminderEnabled = false
    @AppStorage("healthy.senseAIEnabled") private var senseAIEnabled = true
    @AppStorage("healthy.calendarContextEnabled") private var calendarContextEnabled = false
    @AppStorage("healthy.sleepGoalHours") private var sleepGoalHours = 8.0
    @AppStorage("healthy.wakeLeadMinutes") private var wakeLeadMinutes = 120
    @AppStorage("healthy.defaultWakeTimeMinutes") private var defaultWakeMinutes = 450
    @AppStorage("healthy.dailyFluidGoalML") private var dailyFluidGoalMilliliters = 2_000
    @AppStorage("healthy.profileName") private var profileName = ""
    @AppStorage("healthy.profileBirthDate") private var profileBirthDate = ""
    @AppStorage("healthy.profileGender") private var profileGender = "unspecified"

    let category: SettingsCategory

    @State private var reminderTime = Calendar.current.date(from: DateComponents(hour: 20, minute: 0)) ?? .now
    @State private var showingAlert = false
    @State private var alertTitle = ""
    @State private var alertMessage = ""
    @State private var canOpenAppSettings = false
    @State private var isRequestingHealth = false
    @State private var isRequestingCalendar = false
    @State private var selectedBirthDate = Date()
    @State private var showingBirthDatePicker = false

    var body: some View {
        ScrollView {
            categoryContent
            .padding(.horizontal, 20)
            .padding(.top, 12)
            .padding(.bottom, 32)
            .frame(maxWidth: 680)
            .frame(maxWidth: .infinity)
            .navigationTitle(category.title)
            .navigationBarTitleDisplayMode(.large)
        }
        .background(SensePalette.background)
        .onAppear(perform: restoreReminderTime)
        .onChange(of: reminderTime) { _, newTime in
            UserDefaults.standard.set(newTime, forKey: "healthy.reminderTime")
            if reminderEnabled { scheduleReminder() }
        }
        .alert(SenseLanguage.text(alertTitle), isPresented: $showingAlert) {
            if canOpenAppSettings {
                Button("Später", role: .cancel) { }
                Button("Einstellungen öffnen") {
                    guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
                    UIApplication.shared.open(url)
                }
            } else {
                Button("OK", role: .cancel) { }
            }
        } message: {
            Text(SenseLanguage.text(alertMessage))
        }
        .sheet(isPresented: $showingBirthDatePicker) {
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
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(SenseLanguage.text("Abbrechen")) { showingBirthDatePicker = false }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button(SenseLanguage.text("Sichern")) {
                            profileBirthDate = String(selectedBirthDate.timeIntervalSince1970)
                            showingBirthDatePicker = false
                        }
                    }
                }
            }
            .presentationDetents([.large])
        }
    }

    @ViewBuilder
    private var categoryContent: some View {
        switch category {
        case .personalData:
            VStack(spacing: 18) {
                settingsPanel("Dein Profil") {
                    VStack(spacing: 0) {
                        profileRow("Name") {
                            TextField("Dein Name", text: $profileName)
                                .textContentType(.name)
                                .textFieldStyle(.plain)
                                .multilineTextAlignment(.trailing)
                                .accessibilityLabel("Name")
                        }
                        profileDivider
                        profileRow("Geburtsdatum") {
                            Button {
                                selectedBirthDate = Date(timeIntervalSince1970: Double(profileBirthDate) ?? Date.now.timeIntervalSince1970)
                                showingBirthDatePicker = true
                            } label: {
                                HStack(spacing: 7) {
                                    Text(profileBirthDate.isEmpty ? SenseLanguage.text("Datum auswählen") : formattedBirthDate)
                                        .foregroundStyle(profileBirthDate.isEmpty ? .secondary : .primary)
                                    Image(systemName: "calendar").foregroundStyle(SensePalette.accent)
                                }
                                .font(.body)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                        profileDivider
                        profileRow("Geschlecht") {
                            Picker("Geschlecht", selection: $profileGender) {
                                Text("Weiblich").tag("female")
                                Text("Männlich").tag("male")
                                Text("Divers").tag("diverse")
                                Text("Keine Angabe").tag("unspecified")
                            }
                            .labelsHidden()
                            .pickerStyle(.menu)
                        }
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
                        .buttonStyle(.teslaSecondary)
                        .disabled(isRequestingHealth)
                    }
                }
                settingsPanel("Tagesplanung") {
                    TeslaToggleRow(title: "Kalender einbeziehen", isOn: calendarBinding)
                        .disabled(isRequestingCalendar)
                    profileDivider
                    TeslaAdjuster(title: "Schlafziel", value: sleepGoalBinding, range: 6...10, step: 1) { "\($0) Std." }
                    profileDivider
                    TeslaAdjuster(title: "Aufstehzeit ohne Termin", value: $defaultWakeMinutes, range: 300...720, step: 15, valueText: wakeTimeText)
                    profileDivider
                    TeslaAdjuster(title: "Vor dem ersten Termin aufstehen", value: $wakeLeadMinutes, range: 0...240, step: 15, valueText: wakeLeadText)
                }
                settingsPanel("Trinkziel") {
                    TeslaAdjuster(title: "Grundziel", value: $dailyFluidGoalMilliliters, range: 1_000...4_000, step: 250) {
                        "\((Double($0) / 1_000).formatted(.number.locale(SenseLanguage.locale).precision(.fractionLength(0...2)))) l"
                    }
                }
            }
        case .general:
            settingsPanel("App-Sprache") {
                VStack(spacing: 0) {
                    languageRow(code: "system", title: SenseLanguage.text("Gerätesprache"), detail: "Gerätesprache automatisch verwenden")
                    profileDivider
                    languageRow(code: "de", title: "Deutsch")
                    profileDivider
                    languageRow(code: "en", title: "English")
                    profileDivider
                    languageRow(code: "es", title: "Español")
                    profileDivider
                    languageRow(code: "fr", title: "Français")
                }
            }
        case .notifications:
            settingsPanel("Check-in") {
                TeslaToggleRow(title: "Tägliche Erinnerung", isOn: reminderBinding)
                if reminderEnabled {
                    profileDivider
                    DatePicker("Uhrzeit", selection: $reminderTime, displayedComponents: .hourAndMinute)
                        .datePickerStyle(.compact)
                }
            }
        case .appearance:
            settingsPanel("Erscheinungsbild") {
                VStack(alignment: .leading, spacing: 16) {
                    TeslaSegmentControl(options: appearanceOptions, selection: appearanceSelection)
                    profileDivider
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Akzentfarbe").font(.body.weight(.medium))
                        HStack(spacing: 14) {
                            ForEach(accentOptions, id: \.id) { option in
                                Button {
                                    withAnimation(.snappy(duration: 0.2)) { accentColor = option.id }
                                } label: {
                                    Circle().fill(option.color)
                                        .frame(width: 34, height: 34)
                                        .overlay {
                                            let selected = accentColor == option.id
                                            Circle().strokeBorder(selected ? (option.id == "white" ? Color.gray : Color.white.opacity(0.9)) : .clear, lineWidth: 2).padding(3)
                                        }
                                        .overlay {
                                            if accentColor == option.id {
                                                Image(systemName: "checkmark")
                                                    .font(.caption.weight(.bold))
                                                    .foregroundStyle(option.id == "white" ? .black : .white)
                                            }
                                        }
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel(SenseLanguage.text(option.title))
                                .accessibilityAddTraits(accentColor == option.id ? .isSelected : [])
                            }
                        }
                    }
                }
            }
        case .senseAI:
            settingsPanel("Persönliche Unterstützung") {
                TeslaToggleRow(title: "Sense AI", detail: "Tagesübersicht und Gesundheitschat", isOn: $senseAIEnabled)
            }
        case .versionHistory:
            VersionHistoryContent()
        }
    }

    private var accentOptions: [AccentOption] {
        [AccentOption(id: "blue", title: "Blau", color: Color(red: 0.22, green: 0.55, blue: 0.95)),
         AccentOption(id: "white", title: "Weiß", color: .white),
         AccentOption(id: "teal", title: "Türkis", color: .teal),
         AccentOption(id: "green", title: "Grün", color: .green),
         AccentOption(id: "orange", title: "Orange", color: .orange),
         AccentOption(id: "pink", title: "Rosa", color: .pink),
         AccentOption(id: "purple", title: "Violett", color: .purple)]
    }

    private func settingsPanel<Content: View>(
        _ title: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(SenseLanguage.text(title).uppercased())
                .font(.caption.weight(.semibold))
                .tracking(1.1)
                .foregroundStyle(.secondary)
                .padding(.leading, 3)
            VStack(alignment: .leading, spacing: 15, content: content)
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .healthPanel()
        }
    }

    private var profileDivider: some View {
        Rectangle().fill(SensePalette.edge).frame(height: 1)
    }

    private func profileRow<Control: View>(
        _ title: String,
        @ViewBuilder control: () -> Control
    ) -> some View {
        HStack(spacing: 12) {
            Text(SenseLanguage.text(title)).font(.body.weight(.medium))
            Spacer(minLength: 8)
            control()
        }
        .frame(minHeight: 48)
    }

    private func languageRow(code: String, title: String, detail: String? = nil) -> some View {
        Button {
            withAnimation(.snappy(duration: 0.2)) { appLanguage = code }
        } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(.body.weight(.medium)).foregroundStyle(.primary)
                    if let detail {
                        Text(SenseLanguage.text(detail)).font(.caption).foregroundStyle(.secondary)
                    }
                }
                Spacer()
                if appLanguage == code {
                    Image(systemName: "checkmark")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(SensePalette.accent)
                }
            }
            .frame(minHeight: detail == nil ? 52 : 60)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .sensoryFeedback(.selection, trigger: appLanguage)
    }

    private var formattedBirthDate: String {
        let date = Date(timeIntervalSince1970: Double(profileBirthDate) ?? Date.now.timeIntervalSince1970)
        return date.formatted(.dateTime.day().month(.wide).year().locale(SenseLanguage.locale))
    }

    private var appearanceSelection: Binding<String> {
        Binding(get: {
            switch appearance {
            case "hell": SenseLanguage.text("Hell")
            case "dark": SenseLanguage.text("Dunkel")
            default: SenseLanguage.text("System")
            }
        }, set: { value in
            if value == SenseLanguage.text("Hell") { appearance = "hell" }
            else if value == SenseLanguage.text("Dunkel") { appearance = "dark" }
            else { appearance = "system" }
        })
    }

    private var appearanceOptions: [String] {
        [SenseLanguage.text("System"), SenseLanguage.text("Hell"), SenseLanguage.text("Dunkel")]
    }

    private var sleepGoalBinding: Binding<Int> {
        Binding(get: { Int(sleepGoalHours) }, set: { sleepGoalHours = Double($0) })
    }

    private var reminderBinding: Binding<Bool> {
        Binding(get: { reminderEnabled }, set: { setReminderEnabled($0) })
    }

    private var calendarBinding: Binding<Bool> {
        Binding(get: { calendarContextEnabled }, set: { setCalendarContextEnabled($0) })
    }

    private func wakeLeadText(_ minutes: Int) -> String {
        if minutes == 0 { return SenseLanguage.text("Direkt zum Termin") }
        let hours = minutes / 60
        let remainder = minutes % 60
        if hours == 0 { return "\(remainder) \(SenseLanguage.text("Min."))" }
        if remainder == 0 { return "\(hours) \(SenseLanguage.text("Std."))" }
        return "\(hours) \(SenseLanguage.text("Std.")) \(remainder) \(SenseLanguage.text("Min."))"
    }

    private func wakeTimeText(_ minutes: Int) -> String {
        let components = DateComponents(hour: minutes / 60, minute: minutes % 60)
        let time = Calendar.current.date(from: components) ?? .now
        return SenseLanguage.time(time)
    }

    private func setCalendarContextEnabled(_ enabled: Bool) {
        guard enabled != calendarContextEnabled else { return }
        guard enabled else {
            calendarContextEnabled = false
            calendar.clear()
            return
        }

        calendarContextEnabled = true
        isRequestingCalendar = true
        Task { @MainActor in
            do {
                try await calendar.requestAccess()
            } catch {
                calendarContextEnabled = false
                calendar.clear()
                presentAlert(title: "Kalenderzugriff nicht erteilt", message: error.localizedDescription)
            }
            isRequestingCalendar = false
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

extension View {
    func settingsSheet(isPresented: Binding<Bool>) -> some View {
        sheet(isPresented: isPresented) {
            SettingsView()
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
                .presentationCornerRadius(30)
                .presentationBackground(SensePalette.background)
        }
    }
}
