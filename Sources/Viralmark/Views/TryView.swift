import AppKit
import SwiftUI
import ViralmarkCore

struct TryView: View {
    @State private var text = ""
    private var model: AppModel { .shared }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            PageHeader(title: "Try it",
                       subtitle: "Pick Viralmark English or Viralmark தமிழ் from the keyboard menu in the menu bar, "
                           + "then type below.")
            HStack(spacing: 10) {
                ForEach(Language.allCases, id: \.self) { language in
                    Button("Switch to \(language == .english ? "English" : "Tamil")") {
                        Installer.select(language)
                    }
                    .disabled(!model.status.enabled.contains(language))
                }
                Spacer()
                Button("Clear") { text = "" }.disabled(text.isEmpty)
            }
            TextEditor(text: $text)
                .font(.system(size: 17))
                .padding(8)
                .background(RoundedRectangle(cornerRadius: 10).fill(Color(nsColor: .textBackgroundColor)))
                .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.primary.opacity(0.12)))
            VStack(alignment: .leading, spacing: 4) {
                Text("Things to try").font(.headline)
                Text("English: type “teh ” or “dont ” and watch them fixed; type “Thank ” and see the next word.")
                Text("Tamil: type “vanakkam ”, “nandri ” or “tamil ” — the right Tamil letters are picked for you.")
            }
            .font(.callout)
            .foregroundStyle(.secondary)
        }
        .padding(28)
    }
}
