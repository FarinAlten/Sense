import SwiftUI
import UIKit

enum SensePalette {
    static let background = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.035, green: 0.039, blue: 0.043, alpha: 1)
            : UIColor(red: 0.94, green: 0.94, blue: 0.92, alpha: 1)
    })
    static let surface = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.085, green: 0.091, blue: 0.098, alpha: 1)
            : UIColor(red: 0.99, green: 0.99, blue: 0.98, alpha: 1)
    })
    static var accent: Color {
        switch UserDefaults.standard.string(forKey: "healthy.accentColor") ?? "blue" {
        case "white": Color(uiColor: UIColor { traits in
            traits.userInterfaceStyle == .dark ? .white : UIColor(white: 0.28, alpha: 1)
        })
        case "teal": .teal
        case "green": .green
        case "orange": .orange
        case "pink": .pink
        case "purple": .purple
        default: Color(uiColor: UIColor { traits in
            traits.userInterfaceStyle == .dark
                ? UIColor(red: 0.40, green: 0.69, blue: 0.98, alpha: 1)
                : UIColor(red: 0.10, green: 0.39, blue: 0.78, alpha: 1)
        })
        }
    }
    static let edge = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor.white.withAlphaComponent(0.075)
            : UIColor.black.withAlphaComponent(0.075)
    })
}

extension View {
    func healthCard(cornerRadius: CGFloat = 14) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        return padding(16)
            .background(SensePalette.surface, in: shape)
            .overlay { shape.strokeBorder(SensePalette.edge, lineWidth: 1) }
    }

    func healthPanel(cornerRadius: CGFloat = 14) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        return background(SensePalette.surface, in: shape)
            .overlay { shape.strokeBorder(SensePalette.edge, lineWidth: 1) }
    }
}

struct TeslaSegmentControl: View {
    let options: [String]
    @Binding var selection: String

    var body: some View {
        HStack(spacing: 4) {
            ForEach(options, id: \.self) { option in
                Button {
                    withAnimation(.snappy(duration: 0.2)) { selection = option }
                } label: {
                    Text(option)
                        .font(.subheadline.weight(selection == option ? .semibold : .medium))
                        .foregroundStyle(selection == option ? .primary : .secondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 11)
                        .background {
                            if selection == option {
                                RoundedRectangle(cornerRadius: 9, style: .continuous)
                                    .fill(SensePalette.surface)
                                    .overlay {
                                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                                            .strokeBorder(SensePalette.edge, lineWidth: 1)
                                    }
                            }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .sensoryFeedback(.selection, trigger: selection)
            }
        }
        .padding(4)
        .background(SensePalette.surface.opacity(0.62), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(SensePalette.edge, lineWidth: 1) }
    }
}

struct TeslaToggleRow: View {
    let title: String
    var detail: String? = nil
    @Binding var isOn: Bool

    var body: some View {
        Button {
            withAnimation(.snappy(duration: 0.2)) { isOn.toggle() }
        } label: {
            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(SenseLanguage.text(title)).font(.body.weight(.medium)).foregroundStyle(.primary)
                    if let detail { Text(SenseLanguage.text(detail)).font(.footnote).foregroundStyle(.secondary) }
                }
                Spacer(minLength: 8)
                Capsule().fill(isOn ? SensePalette.accent : Color.secondary.opacity(0.24))
                    .frame(width: 48, height: 28)
                    .overlay(alignment: isOn ? .trailing : .leading) {
                        Circle().fill(.white).frame(width: 22, height: 22).padding(3)
                    }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement()
        .accessibilityLabel(SenseLanguage.text(title))
        .accessibilityValue(isOn ? "Ein" : "Aus")
        .accessibilityAddTraits(.isButton)
        .sensoryFeedback(.selection, trigger: isOn)
    }
}

struct TeslaAdjuster: View {
    let title: String
    @Binding var value: Int
    let range: ClosedRange<Int>
    let step: Int
    let valueText: (Int) -> String

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(SenseLanguage.text(title)).font(.body.weight(.medium))
                Text(valueText(value)).font(.subheadline.monospacedDigit()).foregroundStyle(.secondary)
            }
            Spacer()
            adjustButton("minus", enabled: value > range.lowerBound) {
                value = max(range.lowerBound, value - step)
            }
            adjustButton("plus", enabled: value < range.upperBound) {
                value = min(range.upperBound, value + step)
            }
        }
    }

    private func adjustButton(_ symbol: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.body.weight(.semibold))
                .frame(width: 48, height: 42)
                .background(SensePalette.surface, in: Circle())
                .overlay { Circle().strokeBorder(SensePalette.edge, lineWidth: 1) }
        }
        .buttonStyle(.plain)
        .foregroundStyle(enabled ? .primary : .tertiary)
        .disabled(!enabled)
        .sensoryFeedback(.selection, trigger: value)
    }
}

struct TeslaSlider: View {
    let label: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let step: Double
    var tint: Color = SensePalette.accent
    var onEditingChanged: (Bool) -> Void = { _ in }
    @State private var isEditing = false

    var body: some View {
        GeometryReader { proxy in
            let width = max(proxy.size.width - 24, 1)
            let progress = min(max((value - range.lowerBound) / (range.upperBound - range.lowerBound), 0), 1)
            ZStack(alignment: .leading) {
                Capsule().fill(Color.secondary.opacity(0.20)).frame(height: 4)
                Capsule().fill(tint).frame(width: width * progress, height: 4)
                Circle().fill(SensePalette.surface)
                    .frame(width: 24, height: 24)
                    .overlay { Circle().strokeBorder(SensePalette.edge, lineWidth: 1) }
                    .shadow(color: .black.opacity(0.18), radius: 3, y: 1)
                    .offset(x: width * progress)
            }
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { gesture in
                    if !isEditing { isEditing = true; onEditingChanged(true) }
                    let fraction = min(max(gesture.location.x / width, 0), 1)
                    let raw = range.lowerBound + fraction * (range.upperBound - range.lowerBound)
                    let snapped = range.lowerBound + ((raw - range.lowerBound) / step).rounded() * step
                    value = min(max(snapped, range.lowerBound), range.upperBound)
                }
                .onEnded { _ in
                    isEditing = false
                    onEditingChanged(false)
                })
            .accessibilityElement()
            .accessibilityLabel(label)
            .accessibilityValue(value.formatted(.number.precision(.fractionLength(0))))
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: value = min(value + step, range.upperBound)
                case .decrement: value = max(value - step, range.lowerBound)
                @unknown default: break
                }
            }
        }
        .frame(height: 44)
        .sensoryFeedback(.selection, trigger: value)
    }
}

struct TeslaProgressTrack: View {
    let value: Double
    let total: Double
    var tint: Color = SensePalette.accent

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.secondary.opacity(0.17))
                Capsule().fill(tint).frame(width: proxy.size.width * min(max(value / max(total, 1), 0), 1))
            }
        }
        .frame(height: 5)
        .accessibilityElement()
        .accessibilityLabel("Fortschritt")
        .accessibilityValue("\(Int(value)) von \(Int(total))")
    }
}

struct TeslaIconButton: View {
    let symbol: String
    let label: String
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 16, weight: .medium))
                .frame(width: 44, height: 44)
                .background(SensePalette.surface, in: Circle())
                .overlay { Circle().strokeBorder(SensePalette.edge, lineWidth: 1) }
        }
        .buttonStyle(.plain)
        .foregroundStyle(SensePalette.accent)
        .accessibilityLabel(label)
    }
}

struct SettingsGlassButton: View {
    var inToolbar = false
    var action: () -> Void

    var body: some View {
        Group {
            if inToolbar {
                button
            } else {
                button.glassEffect(.regular.interactive(true), in: Capsule())
            }
        }
    }

    private var button: some View {
        Button(action: action) {
            Image(systemName: "gearshape")
                .font(.system(size: 16, weight: .medium))
                .frame(width: 48, height: 42)
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .foregroundStyle(SensePalette.accent)
        .accessibilityLabel(SenseLanguage.text("Einstellungen"))
    }
}

struct TeslaButtonStyle: ButtonStyle {
    enum Tone { case primary, secondary, destructive }
    @Environment(\.isEnabled) private var isEnabled
    let tone: Tone

    func makeBody(configuration: Configuration) -> some View {
        let fill: Color = switch tone {
        case .primary: SensePalette.accent
        case .secondary: SensePalette.surface
        case .destructive: Color.red
        }
        let foreground: Color = tone == .primary || tone == .destructive ? .white : .primary
        return configuration.label
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(foreground)
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity)
            .background(fill.opacity(configuration.isPressed ? 0.82 : 1), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay {
                if tone == .secondary {
                    RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(SensePalette.edge, lineWidth: 1)
                }
            }
            .opacity(isEnabled ? 1 : 0.45)
            .scaleEffect(configuration.isPressed ? 0.985 : 1)
            .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
    }
}

extension ButtonStyle where Self == TeslaButtonStyle {
    static var teslaPrimary: TeslaButtonStyle { TeslaButtonStyle(tone: .primary) }
    static var teslaSecondary: TeslaButtonStyle { TeslaButtonStyle(tone: .secondary) }
    static var teslaDestructive: TeslaButtonStyle { TeslaButtonStyle(tone: .destructive) }
}

struct TeslaCircleButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 16, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: 46, height: 46)
            .background(SensePalette.accent.opacity(configuration.isPressed ? 0.8 : 1), in: Circle())
            .scaleEffect(configuration.isPressed ? 0.94 : 1)
            .animation(.easeOut(duration: 0.14), value: configuration.isPressed)
    }
}

struct TeslaQuietButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.medium))
            .foregroundStyle(configuration.isPressed ? SensePalette.accent : Color.secondary)
            .padding(.vertical, 12)
            .contentShape(Rectangle())
    }
}

extension ButtonStyle where Self == TeslaCircleButtonStyle {
    static var teslaCircle: TeslaCircleButtonStyle { TeslaCircleButtonStyle() }
}

extension ButtonStyle where Self == TeslaQuietButtonStyle {
    static var teslaQuiet: TeslaQuietButtonStyle { TeslaQuietButtonStyle() }
}

struct TeslaBottomNavigation: View {
    @Binding var selection: AppTab

    private let tabs: [(AppTab, String, String)] = [
        (.today, "Heute", "sun.max"),
        (.data, "Daten", "chart.xyaxis.line"),
        (.training, "Training", "figure.run"),
        (.nutrition, "Essen", "fork.knife")
    ]

    var body: some View {
        HStack(spacing: 0) {
            ForEach(tabs.indices, id: \.self) { index in
                let tab = tabs[index].0
                let symbol = tabs[index].2
                Button {
                    withAnimation(.snappy(duration: 0.22)) { selection = tab }
                } label: {
                    Image(systemName: symbol)
                        .font(.system(size: 24, weight: selection == tab ? .semibold : .medium))
                        .foregroundStyle(selection == tab ? SensePalette.accent : Color.white.opacity(0.68))
                        .frame(maxWidth: .infinity).frame(height: 54)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(SenseLanguage.text(tabs[index].1))
                .accessibilityAddTraits(selection == tab ? .isSelected : [])
            }
        }
        .padding(.horizontal, 12)
        .padding(.top, 5)
        .background {
            Rectangle()
                .fill(.ultraThinMaterial)
                .overlay(SensePalette.background.opacity(0.58))
                .ignoresSafeArea(edges: .bottom)
                .overlay(alignment: .top) { Rectangle().fill(SensePalette.edge).frame(height: 1) }
        }
    }
}
