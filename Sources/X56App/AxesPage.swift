import SwiftUI
import X56Core

struct AxesPage: View {
    @Environment(AppModel.self) private var model
    @AppStorage("axis") private var chosen = "stick.x"

    var body: some View {
        HStack(spacing: 0) {
            List(selection: SwiftUI.Binding(get: { chosen }, set: { chosen = $0 ?? chosen })) {
                ForEach(Device.allCases) { device in
                    Section(device.title) {
                        ForEach(Control.all.filter { $0.isAxis && $0.device == device }) { control in
                            HStack {
                                Text(control.name)
                                Spacer()
                                if model.edited?.axes[control.id] != nil { Image(systemName: "slider.horizontal.3").foregroundStyle(.secondary).help("Changed in this profile") }
                            }
                            .tag(control.id.rawValue)
                        }
                    }
                }
            }
            .frame(width: 280)
            Divider()
            if let control = Control.byID[ControlID(rawValue: chosen)], let profile = model.edited {
                editor(control, profile.tuning(of: control)).padding(24).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
        }
    }

    private func editor(_ control: Control, _ tuning: AxisTuning) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(control.name).font(.title3.weight(.semibold))
            TimelineView(.animation(minimumInterval: 1 / 30)) { _ in CurveView(tuning: tuning, kind: control.kind, raw: model.controls[control.id]) }
                .frame(width: 260, height: 260)
            Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 14, verticalSpacing: 12) {
                row("Dead zone", tuning.deadZone, 0...0.5, percent) { set(control, AxisTuning(deadZone: $0, full: tuning.full, curve: tuning.curve, invert: tuning.invert)) }
                row("Full at", tuning.full, 0.5...1, percent) { set(control, AxisTuning(deadZone: tuning.deadZone, full: $0, curve: tuning.curve, invert: tuning.invert)) }
                row("Curve", tuning.curve, -1...1, { $0 == 0 ? "straight" : ($0 > 0 ? "gentle start " : "quick start ") + percent(abs($0)) }) {
                    // Zero is easy to miss with a mouse.
                    set(control, AxisTuning(deadZone: tuning.deadZone, full: tuning.full, curve: abs($0) < 0.04 ? 0 : $0, invert: tuning.invert))
                }
                GridRow {
                    Text("Inverted")
                    Toggle("Inverted", isOn: SwiftUI.Binding(get: { tuning.invert }, set: { set(control, AxisTuning(deadZone: tuning.deadZone, full: tuning.full, curve: tuning.curve, invert: $0)) })).labelsHidden()
                }
            }
            Button("Back to Standard") { model.update(model.editedName) { $0.axes[control.id] = nil } }.disabled(model.edited?.axes[control.id] == nil)
            Text("This changes what X56 makes of the axis. The calibration inside the device is never touched, and games that read the stick themselves see it as before.")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }
    private func percent(_ v: Double) -> String { "\(Int((v * 100).rounded())) %" }
    private func set(_ control: Control, _ tuning: AxisTuning) { model.update(model.editedName) { $0.axes[control.id] = tuning } }
    private func row(_ title: String, _ value: Double, _ range: ClosedRange<Double>, _ text: (Double) -> String, _ change: @escaping (Double) -> Void) -> some View {
        GridRow {
            Text(title)
            Slider(value: SwiftUI.Binding(get: { value }, set: { change(($0 * 100).rounded() / 100) }), in: range).frame(width: 220).accessibilityLabel(title)
            Text(text(value)).monospacedDigit().foregroundStyle(.secondary).fixedSize()
        }
    }
}

/// The answer of an axis: the hand to the right, what comes out upwards, and where it stands now.
private struct CurveView: View {
    let tuning: AxisTuning, kind: Control.Kind, raw: Double?
    var body: some View {
        Canvas { context, size in
            let low = kind == .centred ? -1.0 : 0.0
            let point = { (x: Double, y: Double) in CGPoint(x: (x - low) / (1 - low) * size.width, y: size.height - (y - low) / (1 - low) * size.height) }
            var grid = Path()
            for n in 1..<4 {
                let at = Double(n) / 4
                grid.move(to: .init(x: at * size.width, y: 0)); grid.addLine(to: .init(x: at * size.width, y: size.height))
                grid.move(to: .init(x: 0, y: at * size.height)); grid.addLine(to: .init(x: size.width, y: at * size.height))
            }
            context.stroke(grid, with: .style(.separator), lineWidth: 1)
            var curve = Path()
            curve.addLines((0...120).map { let x = low + (1 - low) * Double($0) / 120; return point(x, tuning.apply(x, kind: kind)) })
            context.stroke(curve, with: .style(.tint), style: .init(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
            if let raw {
                let at = point(raw, tuning.apply(raw, kind: kind))
                context.fill(Path(ellipseIn: CGRect(x: at.x - 6, y: at.y - 6, width: 12, height: 12)), with: .style(.primary))
            }
        }
        .padding(6)
        .background(.quinary, in: .rect(cornerRadius: 10))
        .accessibilityLabel("Curve of the axis")
    }
}
