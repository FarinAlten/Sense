import FoundationModels
import SwiftUI

struct AppleIntelligenceRequiredView: View {
    let availability: SystemLanguageModel.Availability
    let onCheckAgain: () -> Void

    private var message: String {
        guard case .unavailable(let reason) = availability else { return "" }
        switch reason {
        case .deviceNotEligible:
            return SenseLanguage.text("Dieses Gerät unterstützt Apple Intelligence nicht. Sense benötigt ein kompatibles iPhone oder iPad, um fortzufahren.")
        case .appleIntelligenceNotEnabled:
            return SenseLanguage.text("Aktiviere Apple Intelligence unter Einstellungen > Apple Intelligence & Siri. Kehre danach zu Sense zurück.")
        case .modelNotReady:
            return SenseLanguage.text("Apple Intelligence wird noch eingerichtet. Verbinde das Gerät mit WLAN und Strom und prüfe erneut, sobald das Modell geladen ist.")
        @unknown default:
            return SenseLanguage.text("Apple Intelligence ist derzeit nicht verfügbar. Prüfe die Geräteeinstellungen und versuche es erneut.")
        }
    }

    private var needsDeviceChange: Bool {
        if case .unavailable(.deviceNotEligible) = availability { return true }
        return false
    }

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 32)

            Image(systemName: "apple.intelligence")
                .font(.system(size: 50, weight: .regular))
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(SensePalette.accent)
                .padding(.bottom, 28)
                .accessibilityHidden(true)

            Text("Apple Intelligence erforderlich")
                .font(.largeTitle.weight(.semibold))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 28)

            Text(message)
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: 480)
                .padding(.horizontal, 28)
                .padding(.top, 14)

            if needsDeviceChange {
                Label("Wechsle zu einem kompatiblen Gerät, um Sense zu verwenden.", systemImage: "iphone.gen3")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 22)
                    .padding(.horizontal, 28)
            } else {
                Button(action: onCheckAgain) {
                    Text("Erneut prüfen")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.teslaPrimary)
                .controlSize(.large)
                .frame(maxWidth: 420)
                .padding(.horizontal, 28)
                .padding(.top, 28)
            }

            Spacer(minLength: 32)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background { TodayNatureBackdrop() }
        .accessibilityAddTraits(.isModal)
    }
}
