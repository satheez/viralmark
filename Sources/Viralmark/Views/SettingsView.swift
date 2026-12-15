import AppKit
import SwiftUI
import ViralmarkCore

struct SettingsView: View {
    @Bindable private var model = AppModel.shared
    @State private var confirmClear: Language?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                PageHeader(title: "Settings",
                           subtitle: "Changes take effect straight away in every app.")
                Card {
                    Text("How suggestions appear").font(.title3.bold())
                    Picker("Style", selection: $model.settings.style) {
                        Text("Suggestion bar under the text").tag(ViralmarkSettings.SuggestionStyle.bar)
                        Text("Grey inline text").tag(ViralmarkSettings.SuggestionStyle.inline)
                    }
                    .pickerStyle(.radioGroup)
                    .labelsHidden()
                    Text(model.settings.style == .bar
                         ? "A small bar under your text shows a few words, like a phone keyboard. Space types the "
                           + "highlighted one; Tab, ⌃1…⌃5 or ⌥1…⌥5 take any of them. The last one is always exactly what you typed."
                         : "The rest of the likely word appears in grey right where you type. Tab accepts it; keep "
                           + "typing to ignore it. Some apps show it underlined instead of grey.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    if model.settings.style == .bar {
                        Stepper("Show \(model.settings.suggestionCount) suggestions",
                                value: $model.settings.suggestionCount, in: 1...5)
                    }
                }
                Card {
                    Text("Typing help").font(.title3.bold())
                    Toggle("Autocorrect English", isOn: $model.settings.autocorrectEnglish)
                    Toggle("Autocorrect Tamil", isOn: $model.settings.autocorrectTamil)
                    Toggle("Suggest the next word", isOn: $model.settings.predictNextWord)
                    Toggle("Learn my words", isOn: $model.settings.learnWords)
                    Text("Learning remembers the words and names you type, so they are suggested and never "
                         + "“corrected”. It stays on this Mac.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Card {
                    Text("Learned words").font(.title3.bold())
                    ForEach(Language.allCases, id: \.self) { language in
                        HStack {
                            Text(language == .english ? "English" : "Tamil")
                            Text("\(model.learnedCounts[language] ?? 0) words")
                                .foregroundStyle(.secondary)
                            Spacer()
                            Button("Forget…") { confirmClear = language }
                                .disabled((model.learnedCounts[language] ?? 0) == 0)
                        }
                    }
                }
            }
            .padding(28)
            .frame(maxWidth: 760, alignment: .leading)
        }
        .confirmationDialog("Forget learned words?",
                            isPresented: Binding(get: { confirmClear != nil }, set: { if !$0 { confirmClear = nil } }),
                            presenting: confirmClear) { language in
            Button("Forget", role: .destructive) { model.clearLearned(language) }
        } message: { _ in
            Text("Viralmark forgets the words and word pairs it learned from your typing. This can't be undone.")
        }
    }
}
