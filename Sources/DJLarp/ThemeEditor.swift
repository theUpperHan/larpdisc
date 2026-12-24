import AppKit
import SwiftUI

/// Built from the same table that reads the files, so anything a file can say has a control here.
struct ThemeEditor: View {
    @ObservedObject var themes: ThemeStore
    @State private var note: String?
    private static let sections: [(String, String)] = [("colors", "Colours"), ("fonts", "Type"), ("stage", "Stage"), ("record", "Record"), ("title", "Title"), ("wordmark", "Name"),
                                                       ("bpm", "BPM"), ("keys", "Keys"), ("meters", "EQ"), ("fader", "Crossfader"), ("closeup", "Waveforms")]
    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Picker("Theme", selection: Binding(get: { themes.current }, set: { themes.show($0) })) {
                    ForEach(themes.entries) { Text($0.name).tag($0.id) }
                }
                Button("Import…") { note = themes.choose() ?? note }
            }.padding(12)
            if !themes.problems.isEmpty {
                ScrollView { Text(themes.problems.joined(separator: "\n")).font(.callout).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading) }
                    .frame(maxHeight: 90).padding(10).background(Color.orange.opacity(0.2))
            }
            Form {
                Section {
                    Toggle("Move things around on the stage", isOn: $themes.arranging)
                    TextField("Name", text: Binding(get: { themes.theme.name }, set: { themes.change("name", $0) }))
                    TextField("Made by", text: Binding(get: { themes.theme.author }, set: { themes.change("author", $0) }))
                }
                ForEach(Self.sections, id: \.0) { id, title in
                    Section(title) { ForEach(Theme.settings.filter { $0.path.hasPrefix(id + ".") }, id: \.path) { row($0) } }
                }
            }.formStyle(.grouped)
            Divider()
            HStack {
                Button("Undo") { themes.undoChange() }.disabled(!themes.canUndo).keyboardShortcut("z")
                Button("Discard") { themes.revert() }.disabled(!themes.edited)
                Button("Show file") { themes.reveal() }
                Spacer()
                if let note { Text(note).font(.callout).lineLimit(2) }
                Button(themes.entry?.builtIn == false ? "Save" : "Save as mine") {
                    do { try themes.save(as: nil); note = "Saved" } catch { note = error.localizedDescription }
                }.keyboardShortcut("s").buttonStyle(.borderedProminent)
            }.padding(12)
        }
        .frame(minWidth: 400, idealWidth: 420, minHeight: 500, idealHeight: 760)
        .background(Color(nsColor: .windowBackgroundColor))
        .onDisappear { themes.arranging = false }
    }

    @ViewBuilder private func row(_ s: Setting) -> some View {
        let t = themes.theme
        switch s.kind {
        case .color:
            ColorPicker(s.label, selection: Binding(get: { t.color(String(s.path.dropFirst(7))) }, set: { themes.change(s.path, Self.hex($0)) }))
        case .line: TextField(s.label, text: Binding(get: { t.w(s.path) }, set: { themes.change(s.path, $0) }))
        case .font:
            Picker(s.label, selection: Binding(get: { t.w(s.path) }, set: { themes.change(s.path, $0) })) {
                Text("System").tag("system")
                if t.w(s.path) != "system", !Self.families.contains(t.w(s.path)) { Text("\(t.w(s.path)) (not installed)").tag(t.w(s.path)) }
                ForEach(Self.families, id: \.self) { Text($0).tag($0) }
            }
        case .flag: Toggle(s.label, isOn: Binding(get: { t.f(s.path) }, set: { themes.change(s.path, $0) }))
        case .choice(let o):
            Picker(s.label, selection: Binding(get: { t.w(s.path) }, set: { themes.change(s.path, $0) })) { ForEach(o, id: \.self) { Text($0).tag($0) } }
        case .number(let r):
            HStack {
                Text(s.label); Spacer()
                Slider(value: Binding(get: { Double(t.n(s.path)) }, set: { themes.change(s.path, ($0 * 1000).rounded() / 1000) }), in: r).frame(width: 150)
                TextField("", value: Binding(get: { Double(t.n(s.path)) }, set: { themes.change(s.path, $0) }), format: .number.precision(.fractionLength(0...2))).labelsHidden().frame(width: 56)
            }
        }
    }
    private static let families = NSFontManager.shared.availableFontFamilies.filter { !$0.hasPrefix(".") }
    static func hex(_ c: Color) -> String {
        guard let n = NSColor(c).usingColorSpace(.sRGB) else { return "#000000" }
        let v = [n.redComponent, n.greenComponent, n.blueComponent].map { Int((max(0, min(1, $0)) * 255).rounded()) }
        return String(format: "#%02x%02x%02x", v[0], v[1], v[2]) + (n.alphaComponent < 0.995 ? String(format: "%02x", Int((n.alphaComponent * 255).rounded())) : "")
    }
}
