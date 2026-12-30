import SwiftUI
import X56Core

/// The look that all pages share. The device is black and lit, so it always lies on a dark stage, also when the rest of the window is light.
enum Theme {
    /// Something is pressed.
    static let pressed = Color(.sRGB, red: 1.0, green: 0.62, blue: 0.20)
    /// Where an axis stands.
    static let axis = Color(.sRGB, red: 0.36, green: 0.86, blue: 1.0)
    static let stageTop = Color(.sRGB, red: 0.110, green: 0.165, blue: 0.345)
    static let stageBottom = Color(.sRGB, red: 0.035, green: 0.055, blue: 0.130)
    static let shell = [Color(.sRGB, red: 0.235, green: 0.275, blue: 0.390), Color(.sRGB, red: 0.115, green: 0.140, blue: 0.225)]
    static let shellDark = [Color(.sRGB, red: 0.150, green: 0.180, blue: 0.280), Color(.sRGB, red: 0.075, green: 0.095, blue: 0.165)]
    static let well = Color(.sRGB, red: 0.030, green: 0.045, blue: 0.100)
    static let edge = Color.white.opacity(0.13)
    /// The light of a device whose profile sets no colour.
    static let quietLight = Color(.sRGB, red: 0.30, green: 0.55, blue: 1.0)

    static func gradient(_ colours: [Color]) -> LinearGradient { LinearGradient(colors: colours, startPoint: .top, endPoint: .bottom) }
}

struct StageBackground: View {
    var body: some View { Theme.gradient([Theme.stageTop, Theme.stageBottom]) }
}

extension View {
    /// Dark ground for everything that shows the device.
    func onStage(cornerRadius: CGFloat = 0) -> some View {
        background(StageBackground()).clipShape(.rect(cornerRadius: cornerRadius)).environment(\.colorScheme, .dark)
    }
    func card(padding: CGFloat = 16) -> some View {
        self.padding(padding)
            .background(.background.secondary, in: .rect(cornerRadius: 14))
            .overlay { RoundedRectangle(cornerRadius: 14).strokeBorder(.separator.opacity(0.6)) }
    }
}

/// Keys as they stand on the keyboard, one cap for each.
struct KeyCaps: View {
    let combo: KeyCombo
    var large = false
    var body: some View {
        HStack(spacing: large ? 6 : 4) {
            ForEach(combo.keys, id: \.self) { key in
                Text(KeyCombo(modifiers: [], key: key).label)
                    .font(.system(size: large ? 20 : 12, weight: .semibold, design: .rounded))
                    .padding(.horizontal, large ? 12 : 7).frame(minWidth: large ? 46 : 26, minHeight: large ? 44 : 24)
                    .background {
                        let shape = RoundedRectangle(cornerRadius: large ? 9 : 6)
                        shape.fill(.separator).offset(y: large ? 2 : 1.5)
                        shape.fill(.background)
                        shape.strokeBorder(.separator)
                    }
            }
        }
        .fixedSize()
        .accessibilityElement().accessibilityLabel(combo.label)
    }
}

/// What a control does, as a picture: key caps, or an icon with a word.
struct ActionBadge: View {
    let action: Action
    var body: some View {
        if case .key(let combo) = action { KeyCaps(combo: combo) } else {
            Label(action.label, systemImage: action.icon).font(.callout.weight(.medium)).labelStyle(.titleAndIcon)
                .padding(.horizontal, 9).frame(minHeight: 24).background(.quaternary, in: .rect(cornerRadius: 6)).fixedSize()
        }
    }
}

extension Action {
    var icon: String {
        switch self {
        case .key: "keyboard"
        case .mouseButton: "computermouse"
        case .mouseMove: "cursorarrow.motionlines"
        case .scroll: "arrow.up.and.down.circle"
        }
    }
}

extension Control {
    /// A sign for the kind of thing it is.
    var icon: String {
        let id = id.rawValue
        for (end, icon) in [(".up", "arrowtriangle.up.fill"), (".down", "arrowtriangle.down.fill"), (".left", "arrowtriangle.left.fill"), (".right", "arrowtriangle.right.fill")] where kind == .button && id.hasSuffix(end) { return icon }
        if id.contains("lever") { return "slider.vertical.3" }
        if id.contains("rty") { return "dial.medium" }
        if id.contains("twist") { return "arrow.triangle.2.circlepath" }
        if id.contains("mode") { return "switch.2" }
        return isAxis ? (isVertical ? "arrow.up.and.down" : "arrow.left.and.right") : "circle.circle"
    }
}

/// The sign of a control on a small dark tile, so that lists show at a glance what belongs to the device.
struct ControlTile: View {
    let control: Control?
    var body: some View {
        Image(systemName: control?.icon ?? "questionmark").font(.system(size: 12, weight: .semibold)).foregroundStyle(control?.isAxis == true ? Theme.axis : Theme.pressed)
            .frame(width: 30, height: 30)
            .background(Theme.gradient([Theme.stageTop, Theme.stageBottom]), in: .rect(cornerRadius: 8))
            .accessibilityHidden(true)
    }
}
