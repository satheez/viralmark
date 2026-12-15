import AppKit
import SwiftUI
import ViralmarkCore

struct TryView: View {
    @State private var text = ""
    private var model: AppModel { .shared }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                PageHeader(title: "Try it",
                           subtitle: "Pick Viralmark English or Viralmark தமிழ் from the keyboard menu in the menu bar "
                               + "(or with the buttons below), then type in the box.")
                HStack(spacing: 10) {
                    ForEach(Language.allCases, id: \.self) { language in
                        Button("Switch to \(language == .english ? "English" : "Tamil")") {
                            model.switchTo(language)
                        }
                        .disabled(!model.status.isInstalled)
                    }
                    Spacer()
                    Button("Clear") { text = "" }.disabled(text.isEmpty)
                }
                TryTextView(text: $text)
                    .frame(height: 240)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                    .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.primary.opacity(0.15)))
                VStack(alignment: .leading, spacing: 4) {
                    Text("Things to try").font(.headline)
                    Text("English: type “teh ” or “dont ” and watch them fixed, then press Control-Z to put it back. "
                         + "Type “I want ” and see the next word; type “. ” and see how sentences begin.")
                    Text("While typing a word, use the arrow keys to pick another suggestion.")
                    Text("Tamil: type “vanakkam ”, “nandri ” or “amma ”; the right Tamil letters are picked for you.")
                }
                .font(.callout)
                .foregroundStyle(.secondary)
            }
            .padding(28)
            .frame(maxWidth: 760, alignment: .leading)
        }
    }
}
