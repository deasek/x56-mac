import SwiftUI
import X56Core

struct AxesPage: View {
    @Environment(AppModel.self) private var model
    @AppStorage("axis") private var chosen = "stick.x"

    var body: some View {
        HStack(spacing: 0) {
            List(selection: SwiftUI.Binding(get: { chosen }, set: { chosen = $0 ?? chosen })) {
                ForEach(Device.allCases) { device in
                    Section(header: Text(device.title).font(.headline).foregroundStyle(.primary)) {
                        ForEach(Control.all.filter { $0.isAxis && $0.device == device }) { control in
                            let own = model.edited?.axes[control.id]
                            HStack(spacing: 10) {
                                CurveSign(tuning: own ?? .standard(for: control.kind), kind: control.kind, isChanged: own != nil)
                                Text(control.name)
                                Spacer()
                                if own != nil { Text("Changed").font(.caption).foregroundStyle(.secondary) }
                            }
                            .padding(.vertical, 2)
                            .tag(control.id.rawValue)
                        }
                    }
                }
            }
            .frame(width: 290)
            Divider()
            if let control = Control.byID[ControlID(rawValue: chosen)], let profile = model.edited {
                ScrollView { editor(control, profile.tuning(of: control)).padding(20) }.frame(maxWidth: .infinity)
            }
        }
    }

    private func editor(_ control: Control, _ tuning: AxisTuning) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                ControlTile(control: control)
                VStack(alignment: .leading, spacing: 1) { Text(control.name).font(.title3.weight(.semibold)); Text(control.place).font(.callout).foregroundStyle(.secondary) }
                Spacer()
                Button("Back to Standard") { model.update(model.editedName) { $0.axes[control.id] = nil } }.disabled(model.edited?.axes[control.id] == nil)
            }
            TimelineView(.animation(minimumInterval: 1 / 30)) { _ in
                let raw = model.controls[control.id]
                HStack(spacing: 24) {
                    CurveView(tuning: tuning, kind: control.kind, raw: raw).frame(width: 300, height: 300)
                    VStack(alignment: .leading, spacing: 22) {
                        number("Your hand", raw, .white)
                        number("X56 makes of it", raw.map { tuning.apply($0, kind: control.kind) }, Theme.axis)
                    }
                    Spacer(minLength: 0)
                }
                .padding(20)
            }
            .onStage(cornerRadius: 14)
            Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 16, verticalSpacing: 14) {
                row("Dead zone", tuning.deadZone, 0...0.5, percent) { set(control, AxisTuning(deadZone: $0, full: tuning.full, curve: tuning.curve, invert: tuning.invert)) }
                row("Full at", tuning.full, 0.5...1, percent) { set(control, AxisTuning(deadZone: tuning.deadZone, full: $0, curve: tuning.curve, invert: tuning.invert)) }
                row("Curve", tuning.curve, -1...1, { $0 == 0 ? "straight" : ($0 > 0 ? "gentle start " : "quick start ") + percent(abs($0)) }) {
                    // Zero is easy to miss with a mouse.
                    set(control, AxisTuning(deadZone: tuning.deadZone, full: tuning.full, curve: abs($0) < 0.04 ? 0 : $0, invert: tuning.invert))
                }
                GridRow {
                    Text("Inverted")
                    Toggle("Inverted", isOn: SwiftUI.Binding(get: { tuning.invert }, set: { set(control, AxisTuning(deadZone: tuning.deadZone, full: tuning.full, curve: tuning.curve, invert: $0)) })).labelsHidden().toggleStyle(.switch).controlSize(.small)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .card()
            Text("This changes what X56 makes of the axis. The calibration inside the device is never touched, and games that read the stick themselves see it as before.")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }
    private func number(_ title: String, _ value: Double?, _ colour: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.callout).foregroundStyle(.secondary)
            Text(value.map(percent) ?? "–").font(.system(size: 34, weight: .semibold, design: .rounded).monospacedDigit()).foregroundStyle(colour).fixedSize()
        }
    }
    private func percent(_ v: Double) -> String { "\(Int((v * 100).rounded())) %" }
    private func set(_ control: Control, _ tuning: AxisTuning) { model.update(model.editedName) { $0.axes[control.id] = tuning } }
    private func row(_ title: String, _ value: Double, _ range: ClosedRange<Double>, _ text: (Double) -> String, _ change: @escaping (Double) -> Void) -> some View {
        GridRow {
            Text(title)
            Slider(value: SwiftUI.Binding(get: { value }, set: { change(($0 * 100).rounded() / 100) }), in: range).frame(minWidth: 180, maxWidth: 320).accessibilityLabel(title)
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
            for n in 0...8 {
                let at = Double(n) / 8, isMain = n % 4 == 0
                var line = Path()
                line.move(to: .init(x: at * size.width, y: 0)); line.addLine(to: .init(x: at * size.width, y: size.height))
                line.move(to: .init(x: 0, y: at * size.height)); line.addLine(to: .init(x: size.width, y: at * size.height))
                context.stroke(line, with: .color(.white.opacity(isMain ? 0.16 : 0.06)), lineWidth: 1)
            }
            // A straight answer, to compare with.
            var straight = Path(); straight.move(to: point(low, low)); straight.addLine(to: point(1, 1))
            context.stroke(straight, with: .color(.white.opacity(0.25)), style: .init(lineWidth: 1, dash: [4, 4]))
            var curve = Path()
            curve.addLines((0...160).map { let x = low + (1 - low) * Double($0) / 160; return point(x, tuning.apply(x, kind: kind)) })
            var ground = curve; ground.addLine(to: point(1, low)); ground.addLine(to: point(low, low)); ground.closeSubpath()
            context.fill(ground, with: .linearGradient(Gradient(colors: [Theme.axis.opacity(0.28), Theme.axis.opacity(0.02)]), startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))
            context.stroke(curve, with: .color(Theme.axis), style: .init(lineWidth: 3, lineCap: .round, lineJoin: .round))
            if let raw {
                let at = point(raw, tuning.apply(raw, kind: kind))
                var cross = Path(); cross.move(to: CGPoint(x: at.x, y: size.height)); cross.addLine(to: at); cross.addLine(to: CGPoint(x: 0, y: at.y))
                context.stroke(cross, with: .color(Theme.pressed.opacity(0.7)), style: .init(lineWidth: 1.5, dash: [3, 4]))
                context.fill(Path(ellipseIn: CGRect(x: at.x - 11, y: at.y - 11, width: 22, height: 22)), with: .color(Theme.pressed.opacity(0.3)))
                context.fill(Path(ellipseIn: CGRect(x: at.x - 6, y: at.y - 6, width: 12, height: 12)), with: .color(Theme.pressed))
            }
        }
        .padding(8)
        .background(Theme.well.opacity(0.6), in: .rect(cornerRadius: 12))
        .accessibilityElement().accessibilityLabel("Curve of the axis")
    }
}

/// The curve in small, for the list.
private struct CurveSign: View {
    let tuning: AxisTuning, kind: Control.Kind, isChanged: Bool
    var body: some View {
        Canvas { context, size in
            var curve = Path()
            curve.addLines((0...30).map { n in
                let t = Double(n) / 30, x = kind == .centred ? t * 2 - 1 : t, y = tuning.apply(x, kind: kind), up = kind == .centred ? (y + 1) / 2 : y
                return CGPoint(x: 5 + t * (size.width - 10), y: size.height - 5 - up * (size.height - 10))
            })
            context.stroke(curve, with: .color(isChanged ? Theme.axis : .white.opacity(0.6)), style: .init(lineWidth: 1.8, lineCap: .round, lineJoin: .round))
        }
        .frame(width: 30, height: 24)
        .background(Theme.gradient([Theme.stageTop, Theme.stageBottom]), in: .rect(cornerRadius: 6))
        .accessibilityHidden(true)
    }
}
