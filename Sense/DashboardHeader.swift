import SwiftUI

struct DashboardHeader: View {
    @AppStorage("healthy.profileName") private var profileName = ""
    let onSettings: () -> Void
    private var greeting: String {
        let key: String
        switch Calendar.current.component(.hour, from: .now) {
        case 5..<12: key = "Guten Morgen."
        case 12..<18: key = "Guten Tag."
        default: key = "Guten Abend."
        }
        let localizedGreeting = SenseLanguage.text(key)
        let name = profileName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return localizedGreeting }
        return "\(localizedGreeting.dropLast()), \(name)."
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top) {
                Text(SenseLanguage.text(greeting))
                    .font(.largeTitle.weight(.medium))
                    .foregroundStyle(.primary)
                Spacer()
                SettingsGlassButton(action: onSettings)
            }
        }
    }
}
