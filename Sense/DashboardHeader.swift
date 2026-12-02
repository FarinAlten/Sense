import SwiftUI

struct DashboardHeader: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("healthy.profileName") private var profileName = ""
    var isCompact = false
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
                    .font(isCompact ? .title3.weight(.medium) : .largeTitle.weight(.medium))
                    .foregroundStyle(.primary)
                    .fixedSize(horizontal: false, vertical: true)
                    .contentTransition(.opacity)
                Spacer()
                SettingsGlassButton(action: onSettings)
            }
        }
        .animation(reduceMotion ? nil : .snappy(duration: 0.24), value: isCompact)
    }
}

#Preview("Begrüßung – Hell") {
    DashboardHeader(onSettings: {}).padding().preferredColorScheme(.light)
}

#Preview("Begrüßung – Dunkel") {
    DashboardHeader(onSettings: {}).padding().preferredColorScheme(.dark)
}

#Preview("Begrüßung – Große Schrift") {
    DashboardHeader(isCompact: true, onSettings: {})
        .padding()
        .environment(\.dynamicTypeSize, .accessibility2)
        .preferredColorScheme(.light)
}
