import SwiftUI
import UIKit

enum SensePalette {
    static let background = adaptiveColor(
        dark: (0.035, 0.039, 0.043, 1),
        light: (0.965, 0.953, 0.925, 1)
    )
    static let surface = adaptiveColor(
        dark: (0.085, 0.091, 0.098, 1),
        light: (0.995, 0.989, 0.970, 1)
    )

    static var accent: Color {
        accent(named: UserDefaults.standard.string(forKey: "healthy.accentColor") ?? "red")
    }

    static func accent(named identifier: String) -> Color {
        let colors: ((Double, Double, Double), (Double, Double, Double))
        switch identifier {
        case "red": colors = ((1.00, 0.42, 0.40), (0.78, 0.16, 0.17))
        case "blue": colors = ((0.42, 0.68, 1.00), (0.10, 0.39, 0.78))
        case "white": colors = ((0.88, 0.89, 0.91), (0.28, 0.29, 0.30))
        case "teal": colors = ((0.36, 0.78, 0.76), (0.04, 0.46, 0.46))
        case "green": colors = ((0.52, 0.78, 0.48), (0.20, 0.46, 0.18))
        case "orange": colors = ((1.00, 0.66, 0.32), (0.64, 0.32, 0.02))
        case "pink": colors = ((1.00, 0.49, 0.67), (0.68, 0.15, 0.36))
        case "purple": colors = ((0.76, 0.61, 1.00), (0.42, 0.24, 0.66))
        default: colors = ((0.42, 0.68, 1.00), (0.10, 0.39, 0.78))
        }
        return adaptiveColor(
            dark: (colors.0.0, colors.0.1, colors.0.2, 1),
            light: (colors.1.0, colors.1.1, colors.1.2, 1)
        )
    }

    static func natureBands(named identifier: String, isDark: Bool) -> [Color] {
        if isDark {
            switch identifier {
            case "red": [Color(red: 0.60, green: 0.17, blue: 0.17).opacity(0.42), Color(red: 0.43, green: 0.21, blue: 0.24).opacity(0.32), Color(red: 0.66, green: 0.27, blue: 0.22).opacity(0.33)]
            case "blue": [Color(red: 0.16, green: 0.36, blue: 0.60).opacity(0.44), Color(red: 0.20, green: 0.31, blue: 0.45).opacity(0.33), Color(red: 0.22, green: 0.45, blue: 0.63).opacity(0.32)]
            case "white": [Color(red: 0.43, green: 0.45, blue: 0.47).opacity(0.33), Color(red: 0.31, green: 0.33, blue: 0.35).opacity(0.28), Color(red: 0.50, green: 0.47, blue: 0.43).opacity(0.25)]
            case "teal": [Color(red: 0.10, green: 0.46, blue: 0.41).opacity(0.42), Color(red: 0.18, green: 0.38, blue: 0.35).opacity(0.33), Color(red: 0.22, green: 0.53, blue: 0.43).opacity(0.31)]
            case "green": [Color(red: 0.20, green: 0.43, blue: 0.22).opacity(0.37), Color(red: 0.32, green: 0.37, blue: 0.23).opacity(0.27), Color(red: 0.18, green: 0.39, blue: 0.29).opacity(0.29)]
            case "orange": [Color(red: 0.55, green: 0.31, blue: 0.09).opacity(0.42), Color(red: 0.48, green: 0.32, blue: 0.18).opacity(0.32), Color(red: 0.62, green: 0.39, blue: 0.14).opacity(0.31)]
            case "pink": [Color(red: 0.56, green: 0.18, blue: 0.32).opacity(0.42), Color(red: 0.46, green: 0.23, blue: 0.33).opacity(0.32), Color(red: 0.64, green: 0.26, blue: 0.39).opacity(0.31)]
            case "purple": [Color(red: 0.42, green: 0.23, blue: 0.61).opacity(0.42), Color(red: 0.34, green: 0.24, blue: 0.44).opacity(0.32), Color(red: 0.52, green: 0.28, blue: 0.64).opacity(0.31)]
            default: [Color(red: 0.18, green: 0.35, blue: 0.53).opacity(0.36), Color(red: 0.22, green: 0.31, blue: 0.42).opacity(0.27), Color(red: 0.27, green: 0.43, blue: 0.56).opacity(0.25)]
            }
        } else {
            switch identifier {
            case "red": [Color(red: 0.84, green: 0.28, blue: 0.24).opacity(0.58), Color(red: 0.95, green: 0.69, blue: 0.53).opacity(0.43), Color(red: 0.79, green: 0.39, blue: 0.33).opacity(0.46)]
            case "blue": [Color(red: 0.35, green: 0.58, blue: 0.79).opacity(0.58), Color(red: 0.79, green: 0.79, blue: 0.70).opacity(0.41), Color(red: 0.34, green: 0.59, blue: 0.74).opacity(0.46)]
            case "white": [Color(red: 0.71, green: 0.72, blue: 0.67).opacity(0.50), Color(red: 0.86, green: 0.78, blue: 0.67).opacity(0.40), Color(red: 0.63, green: 0.69, blue: 0.70).opacity(0.42)]
            case "teal": [Color(red: 0.28, green: 0.69, blue: 0.62).opacity(0.56), Color(red: 0.80, green: 0.82, blue: 0.68).opacity(0.40), Color(red: 0.34, green: 0.67, blue: 0.54).opacity(0.46)]
            case "green": [Color(red: 0.42, green: 0.64, blue: 0.31).opacity(0.70), Color(red: 0.85, green: 0.78, blue: 0.57).opacity(0.40), Color(red: 0.60, green: 0.75, blue: 0.57).opacity(0.46)]
            case "orange": [Color(red: 0.83, green: 0.54, blue: 0.20).opacity(0.56), Color(red: 0.92, green: 0.75, blue: 0.48).opacity(0.43), Color(red: 0.60, green: 0.66, blue: 0.31).opacity(0.45)]
            case "pink": [Color(red: 0.84, green: 0.43, blue: 0.55).opacity(0.56), Color(red: 0.93, green: 0.77, blue: 0.70).opacity(0.42), Color(red: 0.79, green: 0.48, blue: 0.64).opacity(0.45)]
            case "purple": [Color(red: 0.59, green: 0.44, blue: 0.78).opacity(0.55), Color(red: 0.86, green: 0.78, blue: 0.69).opacity(0.42), Color(red: 0.54, green: 0.59, blue: 0.76).opacity(0.45)]
            default: [Color(red: 0.46, green: 0.63, blue: 0.78).opacity(0.46), Color(red: 0.83, green: 0.82, blue: 0.75).opacity(0.36), Color(red: 0.49, green: 0.66, blue: 0.73).opacity(0.36)]
            }
        }
    }

    static let edge = adaptiveColor(
        dark: (1, 1, 1, 0.075),
        light: (0, 0, 0, 0.075)
    )

    static var separator: Color {
        #if os(iOS)
        Color(uiColor: .separator)
        #else
        Color.secondary.opacity(0.25)
        #endif
    }

    private static func adaptiveColor(
        dark: (Double, Double, Double, Double),
        light: (Double, Double, Double, Double)
    ) -> Color {
        #if os(iOS)
        Color(uiColor: UIColor { traits in
            let values = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(red: CGFloat(values.0), green: CGFloat(values.1), blue: CGFloat(values.2), alpha: CGFloat(values.3))
        })
        #else
        Color(red: light.0, green: light.1, blue: light.2, opacity: light.3)
        #endif
    }
}

/// A soft, organic color field behind app content, tuned to the selected accent and appearance.
/// Broad, blurred bands keep the backdrop natural while letting glass surfaces pick up its color.
struct TodayNatureBackdrop: View {
    @Environment(\.colorScheme) private var colorScheme
    @AppStorage("healthy.accentColor") private var accentColor = "red"
    @AppStorage("healthy.darkModeColorBackgroundEnabled") private var darkModeColorBackgroundEnabled = false

    private var showsAccentBackdrop: Bool {
        colorScheme == .light || darkModeColorBackgroundEnabled
    }

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                SensePalette.background
                if showsAccentBackdrop {
                    Canvas { context, size in
                        let bandHeight = size.height * 0.58
                        let colors = SensePalette.natureBands(named: accentColor, isDark: colorScheme == .dark)
                        for index in colors.indices {
                            var path = Path()
                            let y = size.height * CGFloat(index) * 0.34 - bandHeight * 0.18
                            path.move(to: CGPoint(x: -size.width * 0.2, y: y + bandHeight * 0.25))
                            path.addCurve(
                                to: CGPoint(x: size.width * 1.2, y: y + bandHeight * 0.42),
                                control1: CGPoint(x: size.width * 0.22, y: y - bandHeight * 0.15),
                                control2: CGPoint(x: size.width * 0.72, y: y + bandHeight * 0.88)
                            )
                            path.addLine(to: CGPoint(x: size.width * 1.2, y: y + bandHeight))
                            path.addCurve(
                                to: CGPoint(x: -size.width * 0.2, y: y + bandHeight * 0.82),
                                control1: CGPoint(x: size.width * 0.72, y: y + bandHeight * 1.12),
                                control2: CGPoint(x: size.width * 0.22, y: y + bandHeight * 0.08)
                            )
                            path.closeSubpath()
                            context.fill(path, with: .color(colors[index]))
                        }
                    }
                    .frame(width: proxy.size.width, height: proxy.size.height)
                    .blur(radius: colorScheme == .dark ? 96 : 72)
                    .overlay {
                        LinearGradient(
                            colors: [
                                SensePalette.accent.opacity(colorScheme == .dark ? 0.08 : 0.13),
                                .clear,
                                SensePalette.accent.opacity(colorScheme == .dark ? 0.025 : 0.04)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    }
                }
            }
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }
}

struct DuoAdaptiveColumns<Leading: View, Trailing: View>: View {
    var spacing: CGFloat = 18
    @ViewBuilder let leading: () -> Leading
    @ViewBuilder let trailing: () -> Trailing

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: spacing) {
                leading().frame(minWidth: 300, maxWidth: .infinity, alignment: .topLeading)
                trailing().frame(minWidth: 300, maxWidth: .infinity, alignment: .topLeading)
            }
            VStack(alignment: .leading, spacing: spacing) {
                leading()
                trailing()
            }
        }
    }
}

struct SensePressScaleButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.92 : 1)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.975 : 1)
            .animation(reduceMotion ? nil : .snappy(duration: 0.16), value: configuration.isPressed)
    }
}

extension ButtonStyle where Self == SensePressScaleButtonStyle {
    static var sensePress: SensePressScaleButtonStyle { SensePressScaleButtonStyle() }
}

extension View {
    func healthCard(cornerRadius: CGFloat = 14) -> some View {
        modifier(SenseLightGlassSurface(cornerRadius: cornerRadius, includesPadding: true, interactive: false))
    }

    func healthPanel(cornerRadius: CGFloat = 14) -> some View {
        modifier(SenseLightGlassSurface(cornerRadius: cornerRadius, includesPadding: false, interactive: false))
    }

    func senseGlassCard(cornerRadius: CGFloat = 18) -> some View {
        modifier(SenseLightGlassSurface(cornerRadius: cornerRadius, includesPadding: true, interactive: true))
    }

    func senseGlassPanel(cornerRadius: CGFloat = 18) -> some View {
        modifier(SenseLightGlassSurface(cornerRadius: cornerRadius, includesPadding: false, interactive: false))
    }
}

private struct SenseLightGlassSurface: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme
    let cornerRadius: CGFloat
    let includesPadding: Bool
    let interactive: Bool

    @ViewBuilder
    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        let glass = interactive ? Glass.regular.interactive(true) : Glass.regular

        if includesPadding {
            if colorScheme == .light {
                content
                    .padding(16)
                    .glassEffect(glass, in: shape)
                    .overlay { shape.strokeBorder(Color.white.opacity(0.62), lineWidth: 0.8) }
            } else {
                content
                    .padding(16)
                    .glassEffect(glass, in: shape)
            }
        } else if colorScheme == .light {
            content
                .glassEffect(glass, in: shape)
                .overlay { shape.strokeBorder(Color.white.opacity(0.62), lineWidth: 0.8) }
        } else {
            content
                .glassEffect(glass, in: shape)
        }
    }
}

struct TeslaSegmentControl: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let options: [String]
    @Binding var selection: String

    var body: some View {
        HStack(spacing: 4) {
            ForEach(options, id: \.self) { option in
                Button {
                    withAnimation(reduceMotion ? nil : .snappy(duration: 0.2)) { selection = option }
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
                .buttonStyle(.sensePress)
            }
        }
        .sensoryFeedback(.selection, trigger: selection)
        .padding(4)
        .background(SensePalette.surface.opacity(0.62), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(SensePalette.edge, lineWidth: 1) }
    }
}

struct SenseToggleRow: View {
    let title: String
    var detail: String? = nil
    @Binding var isOn: Bool

    var body: some View {
        Toggle(isOn: $isOn) {
            VStack(alignment: .leading, spacing: 4) {
                Text(SenseLanguage.text(title))
                    .font(.body.weight(.medium))
                    .foregroundStyle(.primary)
                if let detail {
                    Text(SenseLanguage.text(detail))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .tint(SensePalette.accent)
        .sensoryFeedback(.selection, trigger: isOn)
    }
}

struct TeslaAdjuster: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let title: String
    @Binding var value: Int
    let range: ClosedRange<Int>
    let step: Int
    let valueText: (Int) -> String

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(SenseLanguage.text(title)).font(.body.weight(.medium))
                Text(valueText(value))
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .contentTransition(reduceMotion ? .identity : .numericText())
            }
            Spacer()
            adjustButton("minus", enabled: value > range.lowerBound) {
                value = max(range.lowerBound, value - step)
            }
            adjustButton("plus", enabled: value < range.upperBound) {
                value = min(range.upperBound, value + step)
            }
        }
        .animation(reduceMotion ? nil : .snappy(duration: 0.2), value: value)
        .sensoryFeedback(.selection, trigger: value)
    }

    private func adjustButton(_ symbol: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.body.weight(.semibold))
                .frame(width: 48, height: 42)
                .background(SensePalette.surface, in: Circle())
                .overlay { Circle().strokeBorder(SensePalette.edge, lineWidth: 1) }
        }
        .buttonStyle(.sensePress)
        .foregroundStyle(enabled ? .primary : .tertiary)
        .disabled(!enabled)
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
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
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
        .animation(reduceMotion ? nil : .snappy(duration: 0.35), value: value)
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
        .buttonStyle(.sensePress)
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
        .buttonStyle(.sensePress)
        .foregroundStyle(SensePalette.accent)
        .accessibilityLabel(SenseLanguage.text("Einstellungen"))
    }
}

struct TeslaButtonStyle: ButtonStyle {
    enum Tone { case primary, secondary, destructive }
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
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
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.985 : 1)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.15), value: configuration.isPressed)
    }
}

extension ButtonStyle where Self == TeslaButtonStyle {
    static var teslaPrimary: TeslaButtonStyle { TeslaButtonStyle(tone: .primary) }
    static var teslaSecondary: TeslaButtonStyle { TeslaButtonStyle(tone: .secondary) }
    static var teslaDestructive: TeslaButtonStyle { TeslaButtonStyle(tone: .destructive) }
}

struct TeslaCircleButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 16, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: 46, height: 46)
            .background(SensePalette.accent.opacity(configuration.isPressed ? 0.8 : 1), in: Circle())
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.94 : 1)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: configuration.isPressed)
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
