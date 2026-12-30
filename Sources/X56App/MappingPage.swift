import SwiftUI
import X56Core

private typealias Mapping = X56Core.Binding
private typealias Binding = SwiftUI.Binding

struct MappingPage: View {
    @Environment(AppModel.self) private var model
    @State private var draft: Draft?

    /// What the sheet works on: a new mapping, or one of the list.
    struct Draft: Identifiable {
        let id = UUID()
        var replaces: UUID?
        var control: ControlID?
        var end: End?
        var action: Action?
        var press = PressStyle.hold
        var threshold = X56Core.Binding.standardThreshold
    }

    var body: some View {
        let bindings = model.edited?.bindings ?? []
        VStack(spacing: 0) {
            if bindings.isEmpty {
                ContentUnavailableView {
                    Label("Nothing is mapped", systemImage: "keyboard")
                } description: { Text("Choose what should happen, then move the control that should do it.") } actions: { Button("Add a Mapping…") { draft = Draft() }.buttonStyle(.borderedProminent) }
            } else {
                List {
                    ForEach(Device.allCases) { device in
                        let own = bindings.filter { Control.byID[$0.control]?.device == device }
                        if !own.isEmpty { Section(header: Text(device.title).font(.headline).foregroundStyle(.primary)) { ForEach(own) { row($0) } } }
                    }
                }
                Divider()
                HStack { Text("\(bindings.count) mapped").foregroundStyle(.secondary); Spacer(); Button("Add a Mapping…", systemImage: "plus") { draft = Draft() }.buttonStyle(.borderedProminent).controlSize(.large) }.padding(.horizontal, 16).padding(.vertical, 12)
            }
        }
        #if DEBUG
        .onAppear { if UserDefaults.standard.bool(forKey: "showSheet"), let m = bindings.first(where: { !$0.action.isPress }) { draft = Draft(replaces: m.id, control: m.control, end: m.end, action: m.action) } }
        #endif
        .sheet(item: $draft) { MappingSheet(draft: $0, profile: model.editedName) }
    }

    private func row(_ mapping: Mapping) -> some View {
        let control = Control.byID[mapping.control]
        return HStack(spacing: 12) {
            ControlTile(control: control)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(control?.name ?? mapping.control.rawValue).fontWeight(.medium)
                    if let end = mapping.end { Text("to \(end == .plus ? control?.plus ?? "" : control?.minus ?? "")").foregroundStyle(.secondary) }
                }
                Text(control?.place ?? "").font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            if mapping.action.isPress, mapping.press != .hold { Text(mapping.press.label).font(.caption.weight(.medium)).foregroundStyle(.secondary).padding(.horizontal, 7).padding(.vertical, 2).background(.quaternary, in: .capsule) }
            ActionBadge(action: mapping.action)
            HStack(spacing: 2) {
                Button("Edit", systemImage: "pencil") { edit(mapping) }.help("Change this mapping")
                Button("Remove", systemImage: "trash") { model.update(model.editedName) { $0.bindings.removeAll { $0.id == mapping.id } } }.help("Remove this mapping")
            }
            .labelStyle(.iconOnly).buttonStyle(.borderless).padding(.leading, 6)
        }
        .padding(.vertical, 5)
        .contentShape(.rect)
        .onTapGesture(count: 2) { edit(mapping) }
    }
    private func edit(_ m: Mapping) { draft = Draft(replaces: m.id, control: m.control, end: m.end, action: m.action, press: m.press, threshold: m.threshold) }
}

extension Action {
    var label: String {
        switch self {
        case .key(let combo): combo.label
        case .mouseButton(let button): "\(button.rawValue.capitalized) mouse button"
        case .mouseMove(let way, _): "Pointer \(way.rawValue)"
        case .scroll(let way, _): "Scroll \(way.rawValue)"
        }
    }
}
extension PressStyle {
    var label: String { switch self { case .hold: "Hold"; case .tap: "Tap"; case .toggle: "On/off" } }
}

/// Guided: first what should happen, then the hand shows with what, then the fine points.
private struct MappingSheet: View {
    enum Kind: String, CaseIterable {
        case key = "Key", button = "Mouse button", move = "Pointer", scroll = "Scroll"
        var icon: String { switch self { case .key: "keyboard"; case .button: "computermouse"; case .move: "cursorarrow.motionlines"; case .scroll: "arrow.up.and.down.circle" } }
    }
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State var draft: MappingPage.Draft
    let profile: String
    @State private var kind = Kind.key
    @State private var isListening = false
    @State private var recorder = KeyRecorder()

    private var control: Control? { draft.control.flatMap { Control.byID[$0] } }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            step(1, "What should happen?") {
                HStack(spacing: 8) { ForEach(Kind.allCases, id: \.self) { tile($0) } }
                actionEditor.frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
            }
            step(2, "Which control should do it?") { controlEditor }
                .opacity(draft.action == nil ? 0.4 : 1).disabled(draft.action == nil)
            if let action = draft.action, let control { step(3, "How?") { details(action, control) } }
            Spacer(minLength: 0)
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }.keyboardShortcut(recorder.isRecording ? nil : .cancelAction)
                Button("Save") { save() }.buttonStyle(.borderedProminent).disabled(draft.action == nil || draft.control == nil)
            }
            .controlSize(.large)
        }
        .padding(24)
        .frame(width: 560, height: 560)
        .onAppear {
            switch draft.action { case .mouseButton: kind = .button; case .mouseMove: kind = .move; case .scroll: kind = .scroll; case .key, nil: kind = .key }
            if draft.action == nil { recorder.start { set(.key($0)) } }
        }
        .onDisappear { recorder.stop(); model.stopLearning() }
        .onChange(of: kind) { old, new in
            guard old != new else { return }
            recorder.stop()
            // Opening an existing mapping sets the kind as well; its action stays.
            switch (new, draft.action) {
            case (.key, .key), (.button, .mouseButton), (.move, .mouseMove), (.scroll, .scroll): break
            case (.key, _): draft.action = nil; recorder.start { set(.key($0)) }
            case (.button, _): set(.mouseButton(.left))
            case (.move, _): set(.mouseMove(control?.isVertical == true ? .down : .right, speed: 900))
            case (.scroll, _): set(.scroll(.down, speed: 15))
            }
        }
    }

    private func step(_ n: Int, _ title: String, @ViewBuilder _ content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Text("\(n)").font(.system(size: 12, weight: .bold, design: .rounded)).foregroundStyle(.white).frame(width: 22, height: 22).background(.tint, in: .circle)
                Text(title).font(.headline)
            }
            content().padding(.leading, 30)
        }
    }
    private func tile(_ k: Kind) -> some View {
        Button { kind = k } label: {
            VStack(spacing: 6) { Image(systemName: k.icon).font(.system(size: 18)); Text(k.rawValue).font(.callout) }
                .frame(maxWidth: .infinity, minHeight: 62)
                .foregroundStyle(kind == k ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary))
                .background(kind == k ? AnyShapeStyle(.tint.opacity(0.14)) : AnyShapeStyle(.quinary), in: .rect(cornerRadius: 10))
                .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(kind == k ? AnyShapeStyle(.tint) : AnyShapeStyle(.separator), lineWidth: kind == k ? 1.5 : 1) }
                .contentShape(.rect)
        }
        .buttonStyle(.plain).accessibilityAddTraits(kind == k ? .isSelected : [])
    }

    private func set(_ action: Action) {
        draft.action = action
        if draft.control == nil { listen() }
    }
    private func listen() {
        isListening = true
        model.learn { found in
            isListening = false
            draft.control = found.control
            draft.end = found.end
            guard let control = Control.byID[found.control], control.isAxis else { return }
            // Pointer and wheel follow the whole axis, in the direction the hand would expect.
            if case .mouseMove(_, let speed) = draft.action { draft.end = nil; draft.action = .mouseMove(control.isVertical ? .down : .right, speed: speed) }
            if case .scroll(_, let speed) = draft.action { draft.end = nil; draft.action = .scroll(control.isVertical || control.kind == .resting ? .down : .right, speed: speed) }
        }
    }

    @ViewBuilder private var actionEditor: some View {
        switch kind {
        case .key:
            HStack(spacing: 14) {
                Button { recorder.isRecording ? recorder.stop() : recorder.start { set(.key($0)) } } label: {
                    Group {
                        if recorder.isRecording { Text("Press a key or a combination…").foregroundStyle(.secondary) }
                        else if case .key(let combo) = draft.action { KeyCaps(combo: combo, large: true) } else { Text("Record a key") }
                    }
                    .frame(width: 236, height: 62)
                    .background(.quinary, in: .rect(cornerRadius: 10))
                    .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(recorder.isRecording ? AnyShapeStyle(.tint) : AnyShapeStyle(.separator), lineWidth: recorder.isRecording ? 2 : 1) }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain).help("Click, then press the key")
                KeyText(action: draft.action) { recorder.stop(); set(.key($0)) }
            }
        case .button:
            Picker("Button", selection: Binding(get: { if case .mouseButton(let b) = draft.action { b } else { MouseButton.left } }, set: { set(.mouseButton($0)) })) {
                ForEach(MouseButton.allCases, id: \.self) { Text($0.rawValue.capitalized) }
            }
            .frame(width: 220)
        case .move: Text("The pointer moves while the control is moved, faster the further it goes.").foregroundStyle(.secondary)
        case .scroll: Text("The wheel turns while the control is held; a dial scrolls as far as it is turned.").foregroundStyle(.secondary)
        }
    }

    @ViewBuilder private var controlEditor: some View {
        HStack {
            if isListening {
                ProgressView().controlSize(.small)
                Text("Move or press it now…")
            } else if let control {
                ControlTile(control: control)
                VStack(alignment: .leading, spacing: 1) { Text(control.fullName).fontWeight(.medium); Text(control.place).font(.caption).foregroundStyle(.secondary) }
            }
            Spacer()
            if !isListening, draft.action != nil { Button(control == nil ? "Listen" : "Another One") { listen() } }
            Menu("From the List") {
                ForEach(Device.allCases) { device in
                    Menu(device.title) { ForEach(Control.all.filter { $0.device == device }) { c in Button(c.name) { model.stopLearning(); isListening = false; draft.control = c.id; draft.end = nil } } }
                }
            }
            .fixedSize()
        }
        .frame(minHeight: 32)
    }

    @ViewBuilder private func details(_ action: Action, _ control: Control) -> some View {
        Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 14, verticalSpacing: 12) {
            if control.isAxis {
                GridRow {
                    Text("Side")
                    Picker("Side", selection: $draft.end) {
                        if !action.isPress { Text("Both").tag(End?.none) }
                        Text(control.minus.capitalized).tag(End?.some(.minus))
                        Text(control.plus.capitalized).tag(End?.some(.plus))
                    }.labelsHidden().pickerStyle(.segmented).fixedSize()
                }
                .onAppear { if action.isPress, draft.end == nil { draft.end = .plus } }
            }
            if action.isPress {
                GridRow {
                    Text("Press")
                    Picker("Press", selection: $draft.press) { ForEach(PressStyle.allCases, id: \.self) { Text($0.label) } }.labelsHidden().pickerStyle(.segmented).fixedSize()
                }
                if control.isAxis { GridRow { Text("Presses at"); slider($draft.threshold, 0.1...1) { "\(Int(($0 * 100).rounded())) %" } } }
            } else {
                GridRow {
                    Text(control.isAxis && draft.end == nil ? "Towards \(control.plus)" : "Direction")
                    Picker("Direction", selection: way) { ForEach(Direction.allCases, id: \.self) { Text($0.rawValue.capitalized) } }.labelsHidden().pickerStyle(.segmented).fixedSize()
                }
                let isMove = if case .mouseMove = action { true } else { false }
                GridRow { Text("Speed"); slider(speed, isMove ? 50...4000 : 1...100) { "\(Int($0)) \(isMove ? "points" : "lines")\(control.kind == .resting ? " in all" : "/s")" } }
            }
        }
    }

    private func slider(_ value: Binding<Double>, _ range: ClosedRange<Double>, _ text: (Double) -> String) -> some View {
        HStack { Slider(value: value, in: range).frame(width: 220); Text(text(value.wrappedValue)).monospacedDigit().foregroundStyle(.secondary).fixedSize() }
    }
    private var way: Binding<Direction> {
        Binding { switch draft.action { case .mouseMove(let w, _), .scroll(let w, _): w; default: .right } }
        set: { new in switch draft.action { case .mouseMove(_, let s): draft.action = .mouseMove(new, speed: s); case .scroll(_, let s): draft.action = .scroll(new, speed: s); default: break } }
    }
    private var speed: Binding<Double> {
        Binding { switch draft.action { case .mouseMove(_, let s), .scroll(_, let s): s; default: 0 } }
        set: { new in switch draft.action { case .mouseMove(let w, _): draft.action = .mouseMove(w, speed: new.rounded()); case .scroll(let w, _): draft.action = .scroll(w, speed: new.rounded()); default: break } }
    }

    private func save() {
        guard let action = draft.action, let control = draft.control else { return }
        let new = Mapping(control: control, end: draft.end, action: action, press: draft.press, threshold: draft.threshold)
        model.update(profile) { profile in
            if let n = profile.bindings.firstIndex(where: { $0.id == draft.replaces }) { profile.bindings[n] = new } else { profile.bindings.append(new) }
        }
        dismiss()
    }
}

/// For combinations the system takes for itself before a window can hear them, such as cmd+space.
private struct KeyText: View {
    let action: Action?
    let done: (KeyCombo) -> Void
    @State private var text = ""
    @State private var problem = ""
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            TextField("or write it: cmd+space", text: $text).textFieldStyle(.roundedBorder).onSubmit {
                do throws(KeyCombo.Problem) { done(try KeyCombo(text)); problem = "" } catch { problem = error.description }
            }
            if !problem.isEmpty { Text(problem).font(.caption).foregroundStyle(.red) }
        }
        .onChange(of: action, initial: true) { if case .key(let combo) = action { text = combo.text } }
    }
}

/// Hears the keyboard while the window is in front.
@Observable final class KeyRecorder {
    private(set) var isRecording = false
    @ObservationIgnored private var monitor: Any?
    @ObservationIgnored private var modifiers: [Key] = []

    func start(_ done: @escaping (KeyCombo) -> Void) {
        stop()
        isRecording = true
        modifiers = []
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .flagsChanged]) { [unowned self] event in
            let key = Key(code: event.keyCode)
            if event.type == .keyDown {
                let combo = KeyCombo(modifiers: modifiers, key: key)
                stop()
                done(combo)
            } else if let n = modifiers.firstIndex(of: key) {
                // A modifier went up and no other key came: it is meant by itself.
                let rest = modifiers.enumerated().filter { $0.offset != n }.map(\.element)
                stop()
                done(KeyCombo(modifiers: rest, key: key))
            } else if key.isModifier { modifiers.append(key) }
            return nil
        }
    }
    func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        isRecording = false
    }
}
