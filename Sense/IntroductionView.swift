import SwiftUI

struct IntroductionView: View {
    let onFinish: () -> Void

    @State private var page = 0
    @State private var isRequestingHealth = false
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
                    if page == 1 {
                        Button("Überspringen", action: onFinish)
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.horizontal, 24)
                .padding(.top, 18)

                ZStack {
                    if page == 0 {
                        welcomePage.transition(.opacity.combined(with: .move(edge: .leading)))
                    } else {
                        healthPage.transition(.opacity.combined(with: .move(edge: .trailing)))
                    }
                }
                .frame(maxHeight: .infinity)
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 35).onEnded { gesture in
                    guard abs(gesture.translation.width) > abs(gesture.translation.height) else { return }
                    withAnimation(.smooth(duration: 0.3)) {
                        page = gesture.translation.width < 0 ? 1 : 0
                    }
                })

                HStack(spacing: 7) {
                    ForEach(0..<2, id: \.self) { index in
                        Capsule().fill(page == index ? SensePalette.accent : Color.secondary.opacity(0.25))
                            .frame(width: page == index ? 20 : 6, height: 6)
                    }
                }
                .padding(.bottom, 13)

                VStack(spacing: 12) {
                    Button {
                        if page == 0 {
                            withAnimation(.smooth(duration: 0.35)) { page = 1 }
                        } else {
                            requestHealthAccess()
                        }
                    } label: {
                        HStack(spacing: 9) {
                            if isRequestingHealth { ProgressView().tint(.white) }
                            Text(page == 0 ? "Los geht’s" : "Apple Health verbinden")
                                .font(.headline)
                                .frame(maxWidth: .infinity)
                        }
                    }
                    .buttonStyle(.teslaPrimary)
                    .controlSize(.large)
                    .disabled(isRequestingHealth)

                    if page == 1 {
                        Button("Ohne Apple Health fortfahren", action: onFinish)
                            .buttonStyle(.teslaQuiet)
                    }
                }
                .padding(.horizontal, 24)
                .padding(.bottom, max(geometry.safeAreaInsets.bottom == 0 ? 20 : 12, 12))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(SensePalette.background.ignoresSafeArea())
        }
        .alert("Apple Health", isPresented: Binding(
            get: { alertMessage != nil },
            set: { if !$0 { alertMessage = nil } }
        )) {
            Button("Weiter", action: onFinish)
            Button("Erneut versuchen", action: requestHealthAccess)
        } message: {
            Text(alertMessage ?? "")
        }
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

    private var healthPage: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Image(systemName: "heart.text.square")
                    .font(.largeTitle)
                    .symbolRenderingMode(.hierarchical)
                    .foregroundStyle(SensePalette.accent)
                    .padding(.bottom, 28)
                Text("Deine Daten.\nDeine Entscheidung.")
                    .font(.system(.largeTitle, weight: .semibold))
                    .fixedSize(horizontal: false, vertical: true)
                Text("Erlaube Sense, ausgewählte Messwerte aus Apple Health zu lesen. So können Schlaf, Herz, Bewegung und Körperwerte in deiner Übersicht erscheinen.")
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
                .background(SensePalette.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay { RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(SensePalette.edge, lineWidth: 1) }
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

    private func permissionRow(_ symbol: String, _ title: String) -> some View {
        Label(SenseLanguage.text(title), systemImage: symbol)
            .font(.body.weight(.medium))
            .foregroundStyle(.primary)
    }

    private func requestHealthAccess() {
        guard !isRequestingHealth else { return }
        isRequestingHealth = true
        Task {
            do {
                try await HealthAccessManager.shared.requestReadAccess()
                onFinish()
            } catch {
                alertMessage = error.localizedDescription
            }
            isRequestingHealth = false
        }
    }
}
