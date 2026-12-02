import SwiftUI
#if os(iOS)
import UIKit
#endif

struct IntroductionView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let onFinish: () -> Void

    @State private var page = 0
    @State private var isRequestingHealth = false
    @State private var isApplyingAppearance = false
    @State private var selectedIconName: String? = "SenseRed"
    @AppStorage("healthy.accentColor") private var accentColor = "red"
    @AppStorage("healthy.profileName") private var profileName = ""
    @AppStorage("healthy.profileBirthDate") private var profileBirthDate = ""
    @AppStorage("healthy.profileGender") private var profileGender = "unspecified"
    @State private var selectedBirthDate = Date()
    @State private var showingBirthDatePicker = false
    @State private var isApplyingHealthProfile = false
    @State private var alertMessage: String?

    var body: some View {
        GeometryReader { geometry in
            VStack(spacing: 0) {
                HStack {
                    Text("SENSE")
                        .font(.system(.caption, weight: .bold))
                        .tracking(2.4)
                        .foregroundStyle(.secondary)
                    Spacer()
                    if page > 0 {
                        Button("Überspringen", action: skipCurrentStep)
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.horizontal, 24)
                .padding(.top, 18)

                ZStack {
                    if page == 0 {
                        welcomePage.transition(.opacity.combined(with: .move(edge: .leading)))
                    } else if page == 1 {
                        healthPage.transition(.opacity.combined(with: .move(edge: .trailing)))
                    } else if page == 2 {
                        personalDetailsPage.transition(.opacity.combined(with: .move(edge: .trailing)))
                    } else {
                        appearancePage.transition(.opacity.combined(with: .move(edge: .trailing)))
                    }
                }
                .frame(maxHeight: .infinity)
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 35).onEnded { gesture in
                    guard abs(gesture.translation.width) > abs(gesture.translation.height) else { return }
                    withAnimation(reduceMotion ? nil : .smooth(duration: 0.3)) {
                        page = min(max(page + (gesture.translation.width < 0 ? 1 : -1), 0), 3)
                        if page == 2 { loadHealthProfileIfAvailable() }
                    }
                })

                HStack(spacing: 7) {
                    ForEach(0..<4, id: \.self) { index in
                        Capsule().fill(page == index ? SensePalette.accent : Color.secondary.opacity(0.25))
                            .frame(width: page == index ? 20 : 6, height: 6)
                    }
                }
                .padding(.bottom, 13)

                VStack(spacing: 12) {
                    Button {
                        if page == 1 {
                            requestHealthAccess()
                        } else if page < 3 {
                            withAnimation(reduceMotion ? nil : .smooth(duration: 0.35)) { page += 1 }
                            if page == 2 { loadHealthProfileIfAvailable() }
                        } else {
                            finishSetup()
                        }
                    } label: {
                        HStack(spacing: 9) {
                            if isRequestingHealth || isApplyingAppearance { ProgressView().tint(.white) }
                            Text(primaryButtonTitle)
                                .font(.headline)
                                .frame(maxWidth: .infinity)
                        }
                    }
                    .buttonStyle(.teslaPrimary)
                    .controlSize(.large)
                    .disabled(isRequestingHealth || isApplyingAppearance)

                }
                .padding(.horizontal, 24)
                .padding(.bottom, max(geometry.safeAreaInsets.bottom == 0 ? 20 : 12, 12))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background { TodayNatureBackdrop() }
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
                #if os(iOS)
                .navigationBarTitleDisplayMode(.inline)
                #endif
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Abbrechen") { showingBirthDatePicker = false }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Sichern") {
                            profileBirthDate = String(selectedBirthDate.timeIntervalSince1970)
                            UserDefaults.standard.set(true, forKey: "healthy.profileBirthDateManuallyEdited")
                            showingBirthDatePicker = false
                        }
                    }
                }
            }
            .presentationDetents([.large])
            .presentationDragIndicator(.visible)
            .presentationBackground(.regularMaterial)
        }
        .alert("Apple Health", isPresented: Binding(
            get: { alertMessage != nil },
            set: { if !$0 { alertMessage = nil } }
        )) {
            Button("Weiter", action: skipCurrentStep)
            Button("Erneut versuchen", action: requestHealthAccess)
        } message: {
            Text(alertMessage ?? "")
        }
        .sensoryFeedback(.selection, trigger: page)
    }

    private var welcomePage: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Image(systemName: "heart.text.square.fill")
                    .font(.largeTitle)
                    .symbolRenderingMode(.hierarchical)
                    .foregroundStyle(SensePalette.accent)
                    .padding(.bottom, 32)
                Text("Gesundheit\nbesser verstehen.")
                    .font(.system(.largeTitle, weight: .semibold))
                    .fixedSize(horizontal: false, vertical: true)
                Text("Ein klarer Blick auf deine Erholung, deine Gewohnheiten und dein tägliches Gefühl.")
                    .font(.title3)
                    .foregroundStyle(.secondary)
                    .padding(.top, 16)
            }
            .padding(.horizontal, 28)
            .padding(.vertical, 24)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var primaryButtonTitle: String {
        switch page {
        case 0: return SenseLanguage.text("Los geht’s")
        case 1: return SenseLanguage.text("Apple Health verbinden")
        case 2: return SenseLanguage.text("Weiter")
        default: return SenseLanguage.text("Einrichtung abschließen")
        }
    }

    private var healthPage: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Image(systemName: "heart.text.square")
                    .font(.largeTitle)
                    .symbolRenderingMode(.hierarchical)
                    .foregroundStyle(SensePalette.accent)
                    .padding(.bottom, 28)
                Text(SenseLanguage.text("Deine Daten.\nDeine Entscheidung."))
                    .font(.system(.largeTitle, weight: .semibold))
                    .fixedSize(horizontal: false, vertical: true)
                Text(SenseLanguage.text("Erlaube Sense, ausgewählte Messwerte aus Apple Health zu lesen. So können Schlaf, Herz, Bewegung und Körperwerte in deiner Übersicht erscheinen."))
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .padding(.top, 14)

                VStack(alignment: .leading, spacing: 13) {
                        permissionRow("moon.zzz", "Schlaf und Achtsamkeit")
                        permissionRow("heart", "Herz, Kreislauf und Vitalwerte")
                        permissionRow("figure.walk", "Aktivität, Mobilität und Trainings")
                        permissionRow("fork.knife", "Ernährung und Flüssigkeit")
                        permissionRow("lungs", "Atmung und Hörbelastung")
                        permissionRow("figure.stand", "Körper- und weitere Messwerte")
                }
                .padding(18)
                .senseGlassPanel(cornerRadius: 18)
                .padding(.top, 24)

                Text("Sense liest nur die Daten, die du freigibst. Trainings werden nur mit deiner Erlaubnis in Apple Health gespeichert.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .padding(.top, 16)
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 24)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var personalDetailsPage: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Image(systemName: "person.crop.circle")
                    .font(.largeTitle)
                    .symbolRenderingMode(.hierarchical)
                    .foregroundStyle(SensePalette.accent)
                VStack(alignment: .leading, spacing: 8) {
                    Text(SenseLanguage.text("Dein persönliches Profil"))
                        .font(.system(.largeTitle, weight: .semibold))
                }

                VStack(spacing: 0) {
                    profileRow("Name") {
                        TextField(SenseLanguage.text("Dein Name"), text: $profileName)
                            .textContentType(.name)
                            .textFieldStyle(.plain)
                            .multilineTextAlignment(.trailing)
                            .accessibilityLabel(SenseLanguage.text("Name"))
                    }
                    profileDivider
                    profileRow("Geburtsdatum") {
                        Button {
                            if let timestamp = Double(profileBirthDate) {
                                selectedBirthDate = Date(timeIntervalSince1970: timestamp)
                            } else {
                                selectedBirthDate = HealthAccessManager.shared.personalDetails.dateOfBirth
                                    ?? Calendar.current.date(from: DateComponents(year: 2000, month: 1, day: 1))
                                    ?? .now
                            }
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
                        .buttonStyle(.sensePress)
                    }
                    profileDivider
                    profileRow("Geschlecht") {
                        Picker(SenseLanguage.text("Geschlecht"), selection: Binding(
                            get: { profileGender },
                            set: { value in
                                profileGender = value
                                if !isApplyingHealthProfile {
                                    UserDefaults.standard.set(true, forKey: "healthy.profileGenderManuallyEdited")
                                }
                            }
                        )) {
                            Text(SenseLanguage.text("Weiblich")).tag("female")
                            Text(SenseLanguage.text("Männlich")).tag("male")
                            Text(SenseLanguage.text("Divers")).tag("diverse")
                            Text(SenseLanguage.text("Keine Angabe")).tag("unspecified")
                        }
                        .labelsHidden()
                        .pickerStyle(.menu)
                    }
                }
                .padding(18)
                .senseGlassPanel(cornerRadius: 18)
            }
            .padding(.horizontal, 28)
            .padding(.vertical, 24)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity, alignment: .leading)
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
        .frame(minHeight: 50)
    }

    private var formattedBirthDate: String {
        guard let timestamp = Double(profileBirthDate) else { return SenseLanguage.text("Datum auswählen") }
        return Date(timeIntervalSince1970: timestamp)
            .formatted(.dateTime.day().month(.wide).year().locale(SenseLanguage.locale))
    }

    private func loadHealthProfileIfAvailable() {
        let health = HealthAccessManager.shared
        health.refreshPersonalDetails()
        let details = health.personalDetails
        isApplyingHealthProfile = true
        defer { isApplyingHealthProfile = false }
        let defaults = UserDefaults.standard
        let genderOverrideExists = defaults.object(forKey: "healthy.profileGenderManuallyEdited") != nil
        let mayUseHealthDate = !defaults.bool(forKey: "healthy.profileBirthDateManuallyEdited")
        let mayUseHealthSex = genderOverrideExists ? !defaults.bool(forKey: "healthy.profileGenderManuallyEdited") : profileGender == "unspecified"

        if mayUseHealthDate, let dateOfBirth = details.dateOfBirth {
            profileBirthDate = String(dateOfBirth.timeIntervalSince1970)
            selectedBirthDate = dateOfBirth
            defaults.set(false, forKey: "healthy.profileBirthDateManuallyEdited")
        }
        if mayUseHealthSex, let biologicalSex = details.biologicalSex {
            profileGender = biologicalSex
            defaults.set(false, forKey: "healthy.profileGenderManuallyEdited")
        }
    }

    private var appearancePage: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                Image(systemName: "paintpalette.fill")
                    .font(.largeTitle)
                    .symbolRenderingMode(.hierarchical)
                    .foregroundStyle(SensePalette.accent)
                VStack(alignment: .leading, spacing: 8) {
                    Text(SenseLanguage.text("Gestalte Sense"))
                        .font(.system(.largeTitle, weight: .semibold))
                    Text(SenseLanguage.text("Wähle dein App-Icon und eine Akzentfarbe. Beides kannst du später in den Einstellungen ändern."))
                        .font(.body)
                        .foregroundStyle(.secondary)
                }

                VStack(alignment: .leading, spacing: 12) {
                    Text("Akzentfarbe")
                        .font(.headline)
                    HStack(spacing: 0) {
                        ForEach(accentOptions.indices, id: \.self) { index in
                            let option = accentOptions[index]
                            Button {
                                withAnimation(reduceMotion ? nil : .snappy(duration: 0.2)) { accentColor = option.id }
                            } label: {
                                Circle()
                                    .fill(option.color)
                                    .frame(width: 34, height: 34)
                                    .overlay {
                                        Circle().strokeBorder(
                                            accentColor == option.id ? Color.primary.opacity(0.9) : Color.clear,
                                            lineWidth: 2
                                        ).padding(3)
                                    }
                                    .overlay {
                                        if accentColor == option.id {
                                            Image(systemName: "checkmark")
                                                .font(.system(size: 11, weight: .bold))
                                                .foregroundStyle(option.id == "white" ? .black : .white)
                                        }
                                    }
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 44)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.sensePress)
                            .accessibilityLabel(SenseLanguage.text(option.title))
                            .accessibilityAddTraits(accentColor == option.id ? .isSelected : [])
                        }
                    }
                    .padding(16)
                    .senseGlassPanel(cornerRadius: 18)
                }

                VStack(alignment: .leading, spacing: 12) {
                    Text("App-Icon")
                        .font(.headline)
                    HStack(spacing: 12) {
                        iconChoice(title: "Rot", name: "SenseRed")
                        iconChoice(title: "Weiß", name: nil)
                    }
                }
            }
            .padding(.horizontal, 28)
            .padding(.vertical, 24)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var accentOptions: [(id: String, title: String, color: Color)] {
        [
            ("red", "Rot", SensePalette.accent(named: "red")),
            ("blue", "Blau", SensePalette.accent(named: "blue")),
            ("white", "Weiß", SensePalette.accent(named: "white")),
            ("teal", "Türkis", SensePalette.accent(named: "teal")),
            ("green", "Grün", SensePalette.accent(named: "green")),
            ("orange", "Orange", SensePalette.accent(named: "orange")),
            ("pink", "Rosa", SensePalette.accent(named: "pink")),
            ("purple", "Violett", SensePalette.accent(named: "purple"))
        ]
    }

    private func iconChoice(title: String, name: String?) -> some View {
        let isSelected = selectedIconName == name
        return Button {
            withAnimation(reduceMotion ? nil : .snappy(duration: 0.2)) { selectedIconName = name }
        } label: {
            VStack(spacing: 10) {
                Image(name == "SenseRed" ? "AppIconPreviewRed" : "AppIconPreviewWhite")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 72, height: 72)
                    .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                HStack(spacing: 5) {
                    Text(SenseLanguage.text(title))
                    if isSelected { Image(systemName: "checkmark.circle.fill") }
                }
                .font(.subheadline.weight(.medium))
                .foregroundStyle(isSelected ? SensePalette.accent : Color.primary)
            }
            .frame(maxWidth: .infinity)
            .padding(14)
            .padding(14)
            .senseGlassCard(cornerRadius: 18)
            .overlay {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(isSelected ? SensePalette.accent.opacity(0.8) : Color.clear, lineWidth: 1.5)
            }
            .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(.sensePress)
        .accessibilityLabel(SenseLanguage.text(title))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func permissionRow(_ symbol: String, _ title: String) -> some View {
        Label(SenseLanguage.text(title), systemImage: symbol)
            .font(.body.weight(.medium))
            .foregroundStyle(.primary)
    }

    private func skipCurrentStep() {
        if page == 1 {
            withAnimation(reduceMotion ? nil : .smooth(duration: 0.3)) { page = 2 }
            loadHealthProfileIfAvailable()
        } else if page == 2 {
            withAnimation(reduceMotion ? nil : .smooth(duration: 0.3)) { page = 3 }
        } else {
            finishSetup()
        }
    }

    private func requestHealthAccess() {
        guard !isRequestingHealth else { return }
        if case .unavailable = HealthAccessManager.shared.state {
            withAnimation(reduceMotion ? nil : .smooth(duration: 0.3)) { page = 2 }
            return
        }
        isRequestingHealth = true
        Task {
            do {
                try await HealthAccessManager.shared.requestReadAccess()
                loadHealthProfileIfAvailable()
                withAnimation(reduceMotion ? nil : .smooth(duration: 0.3)) { page = 2 }
            } catch {
                alertMessage = error.localizedDescription
            }
            isRequestingHealth = false
        }
    }

    private func finishSetup() {
        guard !isApplyingAppearance else { return }
        #if os(iOS)
        guard UIApplication.shared.supportsAlternateIcons,
              UIApplication.shared.alternateIconName != selectedIconName else {
            onFinish()
            return
        }

        isApplyingAppearance = true
        UIApplication.shared.setAlternateIconName(selectedIconName) { error in
            isApplyingAppearance = false
            if let error { alertMessage = error.localizedDescription }
            onFinish()
        }
        #endif
    }
}
