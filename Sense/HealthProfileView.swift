import Foundation
import SwiftUI

private struct HealthCondition: Identifiable, Codable {
    var id = UUID()
    var name: String
    var note: String
    var date: Date
}

private struct HealthProfile: Codable {
    var healthAge: Double?
    var healthAgeSource = ""
    var healthAgeDate = Date.now
    var conditions: [HealthCondition] = []
}

private enum HealthProfileStore {
    private static var url: URL? {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
            .appendingPathComponent("Sense", isDirectory: true).appendingPathComponent("health-profile.json")
    }
    static func load() -> HealthProfile {
        guard let url, let data = try? Data(contentsOf: url) else { return HealthProfile() }
        return (try? JSONDecoder().decode(HealthProfile.self, from: data)) ?? HealthProfile()
    }
    static func save(_ profile: HealthProfile) {
        guard let url else { return }
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(profile).write(to: url, options: .atomic)
            try FileManager.default.setAttributes([.protectionKey: FileProtectionType.complete], ofItemAtPath: url.path)
        } catch { }
    }
}

struct HealthProfileView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var profile = HealthProfileStore.load()
    @State private var isShowingSettings = false
    @State private var healthAgeText = ""
    @State private var source = ""
    @State private var newCondition = ""
    @State private var newNote = ""
    @State private var conditionDate = Date.now

    private var parsedHealthAge: Double? {
        guard let value = Double(healthAgeText.replacingOccurrences(of: ",", with: ".")), (0...120).contains(value) else { return nil }
        return value
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                HStack {
                    TeslaIconButton(symbol: "chevron.left", label: "Zurück") { dismiss() }
                    Text("Gesundheitsprofil").font(.title2.weight(.semibold))
                    Spacer()
                    SettingsGlassButton { isShowingSettings = true }
                }
                VStack(alignment: .leading, spacing: 14) {
                    Text("GESUNDHEITSALTER").font(.caption.weight(.semibold)).tracking(1.2).foregroundStyle(.secondary)
                    Text("Manuell erfasster Wert").font(.footnote).foregroundStyle(.secondary)
                    HStack(alignment: .firstTextBaseline) {
                        TextField("—", text: $healthAgeText)
                            #if os(iOS)
                            .keyboardType(.decimalPad)
                            #endif
                            .font(.system(size: 44, weight: .regular, design: .default)).monospacedDigit().frame(width: 150)
                        Text("Jahre").foregroundStyle(.secondary)
                    }
                    profileTextField("Quelle (optional)", text: $source)
                    DatePicker("Ermittelt am", selection: $profile.healthAgeDate, in: ...Date.now, displayedComponents: .date)
                    if let value = profile.healthAge {
                        Rectangle().fill(SensePalette.edge).frame(height: 1)
                        profileStat("Gespeicherter Wert", value: "\(value.formatted(.number.precision(.fractionLength(0...1)))) Jahre")
                    profileStat("Ermittelt am", value: SenseLanguage.shortDate(profile.healthAgeDate))
                        if !profile.healthAgeSource.isEmpty { profileStat("Quelle", value: profile.healthAgeSource) }
                    }
                    Button("Wert speichern") { saveHealthAge() }
                        .buttonStyle(.teslaPrimary).disabled(parsedHealthAge == nil)
                }
                .padding(16).healthPanel()

                VStack(alignment: .leading, spacing: 13) {
                    Text("DIAGNOSEN & HINWEISE").font(.caption.weight(.semibold)).tracking(1.2).foregroundStyle(.secondary)
                    profileTextField("Diagnose oder Hinweis", text: $newCondition)
                    TextField("Eigene Notiz (optional)", text: $newNote, axis: .vertical).lineLimit(2...4)
                        .textFieldStyle(.plain).padding(12).background(SensePalette.background, in: RoundedRectangle(cornerRadius: 10))
                    DatePicker("Datum", selection: $conditionDate, in: ...Date.now, displayedComponents: .date)
                    Button { addCondition() } label: { Label("Eintrag hinzufügen", systemImage: "plus") }
                        .buttonStyle(.teslaPrimary)
                        .disabled(newCondition.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                .padding(16).healthPanel()

                if !profile.conditions.isEmpty {
                    VStack(alignment: .leading, spacing: 11) {
                        Text("EINTRÄGE").font(.caption.weight(.semibold)).tracking(1.2).foregroundStyle(.secondary)
                        VStack(spacing: 0) {
                            ForEach(Array(profile.conditions.enumerated()), id: \.element.id) { index, condition in
                                VStack(alignment: .leading, spacing: 5) {
                                    Text(condition.name).font(.body.weight(.medium))
                                    if !condition.note.isEmpty { Text(condition.note).font(.subheadline).foregroundStyle(.secondary) }
                                    Text(SenseLanguage.shortDate(condition.date)).font(.caption).foregroundStyle(.secondary)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 13)
                                .contextMenu {
                                    Button("Eintrag löschen", systemImage: "trash", role: .destructive) {
                                        withAnimation(reduceMotion ? nil : .snappy(duration: 0.24)) {
                                            profile.conditions.removeAll { $0.id == condition.id }
                                        }
                                        HealthProfileStore.save(profile)
                                    }
                                }
                                .transition(reduceMotion ? .identity : .opacity.combined(with: .move(edge: .top)))
                                if index < profile.conditions.count - 1 { Rectangle().fill(SensePalette.edge).frame(height: 1) }
                            }
                        }
                        .padding(.horizontal, 15).healthPanel()
                    }
                }
            }
            .padding(20).frame(maxWidth: 680).frame(maxWidth: .infinity)
            .animation(reduceMotion ? nil : .snappy(duration: 0.24), value: profile.conditions.count)
        }
        .scrollEdgeEffectStyle(.soft, for: .top)
        .scrollEdgeEffectStyle(.soft, for: .bottom)
        .background { TodayNatureBackdrop() }
        #if os(iOS)
        .toolbar(.hidden, for: .navigationBar)
        #endif
        .onAppear {
            if healthAgeText.isEmpty, let healthAge = profile.healthAge {
                healthAgeText = healthAge.formatted(.number.locale(SenseLanguage.locale))
                source = profile.healthAgeSource
            }
        }
        .settingsSheet(isPresented: $isShowingSettings)
    }

    private func profileTextField(_ title: String, text: Binding<String>) -> some View {
        TextField(title, text: text).textFieldStyle(.plain)
            .padding(12).background(SensePalette.background, in: RoundedRectangle(cornerRadius: 10))
    }

    private func profileStat(_ title: String, value: String) -> some View {
        HStack {
            Text(SenseLanguage.text(title)).foregroundStyle(.secondary)
            Spacer()
            Text(value).fontWeight(.medium).monospacedDigit()
        }
        .font(.subheadline)
    }

    private func saveHealthAge() {
        guard let parsedHealthAge else { return }
        withAnimation(reduceMotion ? nil : .snappy(duration: 0.24)) { profile.healthAge = parsedHealthAge }
        profile.healthAgeSource = source.trimmingCharacters(in: .whitespacesAndNewlines)
        HealthProfileStore.save(profile)
    }

    private func addCondition() {
        let name = newCondition.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        withAnimation(reduceMotion ? nil : .snappy(duration: 0.24)) {
            profile.conditions.insert(HealthCondition(name: name, note: newNote.trimmingCharacters(in: .whitespacesAndNewlines), date: conditionDate), at: 0)
        }
        newCondition = ""
        newNote = ""
        conditionDate = .now
        HealthProfileStore.save(profile)
    }
}
