import AppKit
import SwiftUI
import X56Core

struct LightsPage: View {
    @Environment(AppModel.self) private var model
    private static let presets = ["#FF8000", "#FFFFFF", "#0000FF", "#00FF00", "#8000FF", "#FF0000", "#000000"].compactMap(LightColour.init(hex:))

    var body: some View {
        VStack(spacing: 0) {
            DeviceView(lights: model.edited?.lights ?? Lights()).onStage().frame(minHeight: 240)
            VStack(alignment: .leading, spacing: 12) {
                // In the order in which they stand above.
                HStack(alignment: .top, spacing: 16) { card(.throttle); card(.stick) }
                Text("A colour belongs to the profile and is shown when the profile comes into use. It is not saved in the device: after unplugging, the device starts with its own colour. A game that sets the lights itself may change them again.")
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            .padding(20)
        }
    }

    private func card(_ device: Device) -> some View {
        let colour = model.edited?.lights[device]
        return VStack(alignment: .leading, spacing: 14) {
            Toggle(isOn: SwiftUI.Binding(get: { colour != nil }, set: { model.setLight($0 ? Self.presets[0] : nil, on: device, in: model.editedName) })) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(device.title).font(.headline)
                    Text(colour == nil ? "Keeps the colour it has" : "Set by this profile").font(.callout).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .toggleStyle(.switch)
            HStack(spacing: 9) {
                ForEach(Self.presets, id: \.self) { preset in
                    let name = preset == Self.presets.last ? "Off" : preset.hex
                    Button { model.setLight(preset, on: device, in: model.editedName) } label: {
                        Circle().fill(Color(preset)).strokeBorder(.primary.opacity(0.25)).frame(width: 26, height: 26)
                            .padding(3).overlay { Circle().strokeBorder(.tint, lineWidth: colour == preset ? 2 : 0) }
                    }
                    .buttonStyle(.plain).accessibilityLabel(name).accessibilityAddTraits(colour == preset ? .isSelected : []).help(name)
                }
                Spacer()
                Text(colour?.hex ?? "").font(.callout.monospaced()).foregroundStyle(.secondary)
                ColorPicker("Colour", selection: SwiftUI.Binding(get: { Color(colour ?? Self.presets[0]) }, set: { model.setLight(LightColour($0), on: device, in: model.editedName) }), supportsOpacity: false).labelsHidden()
            }
            .disabled(colour == nil).opacity(colour == nil ? 0.35 : 1)
        }
        .card()
    }
}

extension Color {
    init(_ c: LightColour) { self.init(.sRGB, red: Double(c.red) / 255, green: Double(c.green) / 255, blue: Double(c.blue) / 255) }
}
extension LightColour {
    init(_ colour: Color) {
        let c = NSColor(colour).usingColorSpace(.sRGB) ?? .black
        let byte = { (v: CGFloat) in UInt8((Double(v).clamped(0, 1) * 255).rounded()) }
        self.init(red: byte(c.redComponent), green: byte(c.greenComponent), blue: byte(c.blueComponent))
    }
}
