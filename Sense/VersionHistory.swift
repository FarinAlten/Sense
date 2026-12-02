import SwiftUI

struct SenseRelease: Identifiable {
    let version: String
    let titleKey: String
    let summaryKey: String
    let changeKeys: [String]

    var id: String { version }
}

enum SenseReleaseHistory {
    static let currentVersion = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
    static let currentBuild = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"

    static let releases: [SenseRelease] = [
        SenseRelease(
            version: "1.0",
            titleKey: "Mehr Klarheit in Daten und Einstellungen",
            summaryKey: "Schlafwerte, Zeiträume und Einstellungen sind jetzt übersichtlicher.",
            changeKeys: [
                "Apple-Health-Daten zu Schlaf, Herz und Aktivität im Überblick.",
                "Schlafdauer wird als Stunden und Minuten angezeigt; Details zeigen die in Apple Health gespeicherten Schlafphasen.",
                "Datenübersicht und Detailansichten teilen dieselben Zeiträume: Tag, Woche, Monat und sechs Monate.",
                "Die Datenübersicht konzentriert sich auf Gesundheitswerte; Training, Gesundheitsalter und Diagnosen sind dort ausgeblendet.",
                "Einstellungen öffnen sich als Sheet und gruppieren persönliche Daten, Gesundheit, Allgemein, Mitteilungen, Darstellung, Sense AI und Versionsverlauf.",
                "Akzentfarben lassen sich in der Darstellung auswählen und werden appweit verwendet.",
                "Sprache automatisch vom Gerät übernehmen oder selbst wählen.",
                "Geburtsdatum genau angeben und den eigenen Namen in der Begrüßung sehen.",
                "Sense AI antwortet in der ausgewählten Sprache."
            ]
        )
    ]

}

struct VersionHistoryContent: View {
    var body: some View {
        LabeledContent(
            SenseLanguage.text("Version"),
            value: "\(SenseReleaseHistory.currentVersion) (\(SenseReleaseHistory.currentBuild))"
        )

        ForEach(SenseReleaseHistory.releases) { release in
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Sense · \(SenseLanguage.text("Version")) \(release.version)")
                        .font(.headline.monospacedDigit())
                    Spacer()
                    if release.version == SenseReleaseHistory.currentVersion {
                        Text(SenseLanguage.text("Aktuell"))
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(SensePalette.accent)
                    }
                }
                ReleaseNoteContent(release: release)
            }
            .padding(.vertical, 8)
        }
    }
}

private struct ReleaseNoteContent: View {
    let release: SenseRelease

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(SenseLanguage.text(release.titleKey))
                .font(.title3.weight(.semibold))
            Text(SenseLanguage.text(release.summaryKey))
                .font(.subheadline)
                .foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 9) {
                ForEach(release.changeKeys, id: \.self) { key in
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Circle()
                            .fill(SensePalette.accent)
                            .frame(width: 5, height: 5)
                        Text(SenseLanguage.text(key))
                            .font(.subheadline)
                    }
                }
            }
            .padding(.top, 3)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
