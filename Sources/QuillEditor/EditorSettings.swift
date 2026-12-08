import SwiftUI

struct EditorSettings: View {
    @AppStorage("appearance") private var appearance = "system"
    @AppStorage("editorFont") private var fontName = "System"
    @AppStorage("editorFontSize") private var fontSize = 18.0

    var body: some View {
        Form {
            Picker("Appearance", selection: $appearance) {
                Text("System").tag("system")
                Text("Light").tag("light")
                Text("Dark").tag("dark")
            }
            Picker("Font", selection: $fontName) {
                Text("System").tag("System")
                Text("Serif").tag("Serif")
                Text("Monospaced").tag("Monospaced")
            }
            HStack {
                Slider(value: $fontSize, in: 14...28, step: 1) { Text("Text size") }
                Text("\(Int(fontSize)) pt").monospacedDigit().frame(width: 44)
            }
            Button("Restore Defaults") {
                appearance = "system"
                fontName = "System"
                fontSize = 18
            }
        }
        .formStyle(.grouped)
        .frame(width: 440, height: 260)
    }
}
